import AppKit
import SwiftUI
import UniformTypeIdentifiers
import SelaCore

@MainActor
final class Workspace: ObservableObject {
    enum Phase: String {
        case idle = "Siap", loading = "Memuat model…", live = "Aktif", paused = "Dijeda"
        case finishing = "Menyelesaikan…", importing = "Mengimpor…"
    }

    let chatGPT = ChatGPTAccount()
    @Published var prefs = Preferences.load() {
        didSet {
            if prefs.provider != oldValue.provider || prefs.localModel != oldValue.localModel {
                if prefs.provider != .chatGPT { chatGPT.cancel() }
                ai = false
                chatGPT.confirmed = false
            } else if prefs.detector != oldValue.detector {
                automatic = false
            }
            prefs.save()
        }
    }
    @Published var meeting = Meeting() { didSet { scheduleSave() } }
    @Published var history: [Meeting] = []
    @Published var phase = Phase.idle
    @Published var levels = Array(repeating: CGFloat(0.05), count: 36)
    @Published var message = ""
    @Published var dbError = ""
    @Published var panel = 0
    @Published private(set) var checkingLocal = false
    private var verification: Task<Void, Never>?
    @Published var ai = false {
        didSet {
            cancelAI()
            if !ai { automatic = false; translation = "" }
        }
    }
    @Published var automatic = false { didSet { resetAuto() } }
    @Published var translation = "" { didSet { resetTranslation() } }
    @Published var reply = ""
    @Published var busy = ""
    @Published var context = ""
    @Published var showSettings = false
    @Published var showHistory = false
    @Published var confirmStart = false
    private var archive: Archive?
    private var autosave: Task<Void, Never>?
    private let transcriber = Transcriber()
    private var capture: AudioCapture?
    private var streamEnd: AsyncStream<AudioChunk>.Continuation?
    private var worker: Task<Void, Never>?
    private var startTime: TimeInterval?
    private var operation: Task<Void, Never>?
    private var sessionID = UUID()
    private var aiJobs: [UUID: Task<Void, Never>] = [:]
    private var suggestionID: UUID?
    private var sharing = LiveSharing()
    private var questions = QuestionOrder()
    private var jobKinds: [UUID: String] = [:]

    var idle: Bool { phase == .idle }
    var configurable: Bool { idle || phase == .paused }
    var elapsed: Int {
        guard let startTime else { return meeting.duration }
        return max(0, Int(ProcessInfo.processInfo.systemUptime - startTime))
    }

    init() {
        do {
            let folder = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                     appropriateFor: nil, create: true)
                .appendingPathComponent("Sela", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                                                    attributes: [.posixPermissions: 0o700])
            archive = try Archive(path: folder.appendingPathComponent("meetings.sqlite").path)
            history = try archive?.all() ?? []
        } catch { dbError = "Riwayat tidak tersedia. Ekspor catatan. \(error.localizedDescription)" }
    }

    private func scheduleSave() {
        autosave?.cancel()
        autosave = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 450_000_000)
            if !Task.isCancelled { self?.save() }
        }
    }

    @discardableResult func save() -> Bool {
        guard let archive else { return !meeting.hasContent }
        guard meeting.hasContent || history.contains(where: { $0.id == meeting.id }) else { return true }
        do {
            try archive.save(meeting)
            history.removeAll { $0.id == meeting.id }
            history.insert(meeting, at: 0)
            dbError = ""
            return true
        } catch { dbError = "Gagal menyimpan. \(error.localizedDescription)"; return false }
    }

    func open(_ item: Meeting = Meeting()) {
        guard idle, save() else { return }
        ai = false
        context = ""
        meeting = history.first(where: { $0.id == item.id }) ?? item
        panel = 0
        message = ""
        showHistory = false
    }

    func delete(_ id: UUID) {
        guard idle, let archive else { return }
        do {
            try archive.delete(id)
            history.removeAll { $0.id == id }
            if meeting.id == id {
                ai = false
                context = ""
                meeting = Meeting()
                panel = 0
            }
        } catch { dbError = error.localizedDescription }
    }

    func export(transcriptOnly: Bool = false) {
        let dialog = NSSavePanel()
        dialog.nameFieldStringValue = transcriptOnly ? "Transkrip-Sela.txt" : "Catatan-Sela.md"
        guard dialog.runModal() == .OK, let url = dialog.url else { return }
        do {
            try (transcriptOnly ? meeting.transcript : meeting.markdown).write(to: url, atomically: true, encoding: .utf8)
        } catch { message = error.localizedDescription }
    }

    func start() {
        guard configurable else { return }
        let resume = phase == .paused
        resetAuto()
        resetTranslation()
        let settings = prefs
        phase = .loading
        message = ""
        operation = Task {
            do {
                try await transcriber.load(settings.model)
                try Task.checkCancellation()
                let id = UUID()
                sessionID = id
                let (chunks, end) = AsyncStream<AudioChunk>.makeStream(bufferingPolicy: .bufferingOldest(32))
                let audio = AudioCapture(deliver: { chunk in
                    if case .dropped = end.yield(chunk) {
                        Task { @MainActor in
                            if self.sessionID == id { self.message = "Audio tertinggal. Sebagian audio terlewat. Coba model Tiny." }
                        }
                    }
                }, level: { volume in
                    Task { @MainActor in
                        guard self.sessionID == id else { return }
                        self.levels.removeFirst()
                        self.levels.append(min(1, CGFloat(volume) * 5))
                    }
                }, failed: { error in
                    Task { @MainActor in
                        guard self.sessionID == id else { return }
                        self.message = error.localizedDescription
                        self.stop()
                    }
                })
                let offset = Double(meeting.duration)
                let origin: TimeInterval
                do {
                    origin = try await audio.start(mic: settings.mic, system: settings.system, bundle: settings.bundle, offset: offset)
                    try Task.checkCancellation()
                } catch {
                    await audio.stop()
                    end.finish()
                    throw error
                }
                capture = audio
                streamEnd = end
                startTime = origin
                phase = .live
                worker = Task {
                    for await chunk in chunks {
                        do {
                            if let line = try await transcriber.decode(chunk, language: settings.language) {
                                append(line, start: chunk.start)
                            }
                        } catch { message = "Transkripsi: \(error.localizedDescription)" }
                    }
                }
            } catch {
                phase = resume ? .paused : .idle
                if !Task.isCancelled {
                    message = "\(error.localizedDescription) Periksa jaringan saat unduhan pertama dan izin audio macOS."
                }
            }
            operation = nil
        }
    }

    func stop(pause: Bool = false) {
        if phase == .loading || phase == .importing { operation?.cancel(); return }
        if phase == .paused { phase = .idle; save(); return }
        guard phase == .live else { return }
        meeting.duration = elapsed
        startTime = nil
        phase = .finishing
        Task {
            await capture?.stop()
            streamEnd?.finish()
            await worker?.value
            capture = nil
            worker = nil
            streamEnd = nil
            sessionID = UUID()
            levels = Array(repeating: 0.05, count: 36)
            phase = pause ? .paused : .idle
            save()
        }
    }

    func importFile() {
        guard idle else { return }
        let dialog = NSOpenPanel()
        dialog.allowedContentTypes = [.audio, .movie]
        guard dialog.runModal() == .OK, let url = dialog.url, save() else { return }
        open()
        meeting.title = url.deletingPathExtension().lastPathComponent
        phase = .loading
        operation = Task {
            defer { phase = .idle; operation = nil; save() }
            do {
                try await transcriber.load(prefs.model)
                try Task.checkCancellation()
                phase = .importing
                let duration = try await transcriber.readFile(url, language: prefs.language) { line in
                    self.meeting.insert(line)
                    self.meeting.duration = line.seconds
                }
                meeting.duration = duration
                if meeting.lines.isEmpty { message = "Tidak ada ucapan yang terbaca." }
            } catch {
                message = Task.isCancelled ? "Impor dibatalkan." : error.localizedDescription
            }
        }
    }

    private var boundary: Double {
        if phase == .finishing { return .infinity }
        guard let startTime else { return Double(meeting.duration) }
        return ProcessInfo.processInfo.systemUptime - startTime
    }

    func enableJev() {
        guard ai, prefs.detector == .jev else { return }
        guard !Keychain.get("Jev").isEmpty else {
            message = "Simpan kunci Jev dulu, lalu aktifkan deteksi otomatis."
            showSettings = true
            return
        }
        automatic = true
    }

    private func resetAuto() {
        questions.discardPending()
        sharing.detect(enabled: ai && automatic, from: boundary)
        for (id, kind) in jobKinds where kind == "auto" || kind == "detection" {
            aiJobs[id]?.cancel()
            if id == suggestionID { busy = ""; suggestionID = nil }
        }
    }

    private func resetTranslation() {
        sharing.translate(enabled: ai && !translation.isEmpty, from: boundary)
        for (id, kind) in jobKinds where kind == "translation" { aiJobs[id]?.cancel() }
    }

    func cancelAI() {
        verification?.cancel()
        verification = nil
        checkingLocal = false
        aiJobs.values.forEach { $0.cancel() }
        aiJobs.removeAll()
        jobKinds.removeAll()
        suggestionID = nil
        reply = ""
        busy = ""
        resetAuto()
        resetTranslation()
    }

    var needsChatGPTSetup: Bool { prefs.provider == .chatGPT && !chatGPT.ready }

    func enableAI() {
        if needsChatGPTSetup { showSettings = true; return }
        guard prefs.strictFree else { ai = true; return }
        guard !checkingLocal else { return }
        checkingLocal = true
        let model = prefs.localModel
        verification = Task {
            do {
                try await StrictFree().verify(model)
                guard !Task.isCancelled, prefs.strictFree, prefs.localModel == model else { return }
                ai = true
            } catch {
                guard !Task.isCancelled else { return }
                checkingLocal = false
                verification = nil
                message = error.localizedDescription
                showSettings = true
            }
        }
    }

    private func assistant() -> Assistant {
        if prefs.strictFree { return Assistant(.strictFree, model: prefs.localModel, key: "") }
        if prefs.provider == .chatGPT { return chatGPT.assistant() }
        let name = prefs.providerName
        return Assistant(prefs.provider, model: prefs.models[name] ?? "", key: Keychain.get(name))
    }

    private func job(_ kind: String, perform: @escaping @MainActor (UUID) async throws -> Void) {
        guard ai else { return }
        if aiJobs.count >= 8 {
            message = "Antrean AI penuh. Coba lagi setelah beberapa saat."
            return
        }
        let id = UUID()
        jobKinds[id] = kind
        if kind == "manual" || kind == "summary" {
            questions.discardPending()
            for (jobID, type) in jobKinds where type == "detection" { aiJobs[jobID]?.cancel() }
        }
        if kind != "translation" && kind != "detection" {
            if let previous = suggestionID { aiJobs[previous]?.cancel() }
            suggestionID = id
            busy = kind == "summary" ? "Meringkas…" : "Menyusun saran…"
        }
        aiJobs[id] = Task {
            defer {
                aiJobs[id] = nil
                jobKinds[id] = nil
                if suggestionID == id { busy = ""; suggestionID = nil }
            }
            guard ai, !Task.isCancelled else { return }
            do { try await perform(id) }
            catch {
                guard !Task.isCancelled else { return }
                message = error.localizedDescription
                if kind == "detection" {
                    automatic = false
                    message = "Deteksi Jev dihentikan. " + error.localizedDescription + " Tanya manual tetap tersedia."
                } else if prefs.strictFree {
                    ai = false
                } else if prefs.provider == .chatGPT {
                    ai = false
                    chatGPT.invalidate(message)
                }
            }
        }
    }

    private func append(_ line: Line, start: Double) {
        meeting.insert(line)
        guard ai else { return }
        let route = sharing.accept(line, start: start, target: translation)
        if route.translate { translate(line) }
        if route.detect { detectQuestion(line) }
    }

    func translate(_ line: Line) {
        guard ai, !translation.isEmpty else { return }
        let target = translation
        job("translation") { _ in
            let text = try await self.assistant().generate("Translate into language code \(target). Only output the translation.", text: line.text)
            guard self.ai, !Task.isCancelled, self.translation == target,
                  let i = self.meeting.lines.firstIndex(where: { $0.id == line.id }) else { return }
            self.meeting.lines[i].target = target
            self.meeting.lines[i].translated = text
        }
    }

    private func detectQuestion(_ line: Line) {
        guard ai, automatic, !jobKinds.values.contains("summary"), !jobKinds.values.contains("manual") else { return }
        let detector = prefs.detector
        let sequence = questions.begin()
        let dialogue = sharing.dialogue(meeting.lines, automatic: true)
        let reference = String(context.prefix(5000))
        job("detection") { _ in
            guard try await detector.matches(line.text, key: Keychain.get("Jev")) else { return }
            guard !Task.isCancelled, self.ai, self.automatic, self.prefs.detector == detector,
                  self.questions.accept(sequence) else { return }
            self.draft(line, dialogue: dialogue, reference: reference, automatic: true, concise: false)
        }
    }

    func suggest(_ line: Line, concise: Bool = false) {
        guard ai else { return }
        draft(line, dialogue: sharing.dialogue(meeting.lines, automatic: false),
              reference: String(context.prefix(5000)), automatic: false, concise: concise)
    }

    private func draft(_ line: Line, dialogue: String, reference: String, automatic: Bool, concise: Bool) {
        let language = prefs.replyLanguage == "auto" ? "the language of the question" : "language code \(prefs.replyLanguage)"
        let prompt = "Draft a spoken reply in \(language), \(concise ? "one short sentence" : "at most three sentences"). Use only the supplied facts. Acknowledge missing details. No preamble."
        job(automatic ? "auto" : "manual") { id in
            let input = "Reference: \(reference)\nRecent dialogue: \(dialogue)\nQuestion: \(line.text)"
            let result = try await self.assistant().generate(prompt, text: input)
            guard !Task.isCancelled, self.ai, self.suggestionID == id else { return }
            self.reply = result
        }
    }

    func summarize() {
        let lines = meeting.lines
        job("summary") { id in
            let result = try await self.assistant().summarize(lines, language: self.prefs.summaryLanguage)
            guard !Task.isCancelled, self.ai, self.suggestionID == id else { return }
            self.meeting.summary = result
            self.panel = 2
        }
    }
}
