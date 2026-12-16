import AppKit
import SwiftUI
import UniformTypeIdentifiers
import SelaCore

@MainActor
final class Workspace: ObservableObject {
    enum Phase: String {
        case standby = "Menunggu percakapan"
        case idle = "Siap", loading = "Memuat model…", live = "Aktif", paused = "Dijeda"
        case finishing = "Menyelesaikan…", importing = "Mengimpor…"
    }

    let chatGPT = ChatGPTAccount()
    @Published var prefs = Preferences.load() {
        didSet {
            if prefs.provider != oldValue.provider || prefs.localModel != oldValue.localModel ||
                prefs.routerModel != oldValue.routerModel {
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
            if !ai {
                automatic = false
                translation = ""
                monitor?.useAssistant = false
            }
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
    @Published var showMonitor = false
    @Published private(set) var monitor: MonitorOptions?
    @Published private(set) var pendingSummaries: Set<UUID> = []
    private var summaries: [UUID: Task<Void, Never>] = [:]
    private var clock = ConversationClock()
    private var finishing: Task<Void, Never>?
    var monitoring: Bool { monitor != nil }
    var monitorStatus: String {
        guard monitoring else { return "Sela OFF" }
        if phase == .loading { return "Menyiapkan audio…" }
        let state = phase == .live ? "Mencatat" : phase.rawValue
        return "Sela ON · " + state
    }
    private var archive: Archive?
    private var autosave: Task<Void, Never>?
    private let transcriber = Transcriber()
    private var capture: AudioCapture?
    private var captureBuffer: CaptureBuffer?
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
        let time = ProcessInfo.processInfo.systemUptime - startTime
        if monitoring { return clock.active ? clock.elapsed(at: time) : 0 }
        return max(0, Int(time))
    }

    init(store: Archive? = nil) {
        do {
            if let store {
                archive = store
                history = try store.all()
                return
            }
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

    func prepareMonitor(_ options: MonitorOptions) -> Bool {
        guard idle, archive != nil, save() else {
            message = "Riwayat tidak tersedia. Periksa penyimpanan sebelum menyalakan Sela."
            return false
        }
        cancelAI()
        automatic = false
        translation = ""
        context = ""
        clock = ConversationClock()
        monitor = options
        if !ai || !options.summarize { monitor?.useAssistant = false }
        return true
    }

    func start(monitoring options: MonitorOptions? = nil) {
        guard configurable else { return }
        if let options, !prepareMonitor(options) { return }
        let resume = phase == .paused
        resetAuto()
        resetTranslation()
        var settings = prefs
        if let sources = options?.sources {
            settings.mic = sources.mic
            settings.system = sources.system
            settings.bundle = sources.bundle
        }
        phase = .loading
        message = ""
        operation = Task {
            do {
                try await transcriber.load(settings.model)
                try Task.checkCancellation()
                let id = UUID()
                sessionID = id
                let buffer = CaptureBuffer()
                let audio = AudioCapture(monitor: options != nil, deliver: { chunk in
                    if !buffer.send(chunk) {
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
                let offset = options == nil ? Double(meeting.duration) : 0
                let origin: TimeInterval
                do {
                    origin = try await audio.start(mic: settings.mic, system: settings.system, bundle: settings.bundle, offset: offset)
                    try Task.checkCancellation()
                } catch {
                    await audio.stop()
                    buffer.finish()
                    throw error
                }
                capture = audio
                captureBuffer = buffer
                startTime = origin
                phase = monitoring ? .standby : .live
                worker = Task {
                    for await event in buffer.events {
                        switch event {
                        case .tick(let time):
                            buffer.consumedTick()
                            checkForSilence(at: time)
                        case .audio(let chunk):
                            do {
                                guard let line = try await transcriber.decode(chunk, language: settings.language,
                                                                              monitor: options != nil) else { continue }
                                if options != nil { receiveSpeech(line, chunk: chunk) }
                                else { append(line, start: chunk.start) }
                            } catch { message = "Transkripsi: \(error.localizedDescription)" }
                        }
                    }
                }
            } catch {
                monitor = nil
                phase = resume ? .paused : .idle
                if !Task.isCancelled {
                    message = "\(error.localizedDescription) Periksa jaringan saat unduhan pertama dan izin audio macOS."
                }
            }
            operation = nil
        }
    }

    func checkForSilence(at time: Double) {
        if clock.expired(at: time) { finishConversation() }
    }

    func receiveSpeech(_ raw: Line, chunk: AudioChunk) {
        guard monitoring else { return }
        checkForSilence(at: chunk.start)
        if !clock.active {
            guard save() else { stop(); return }
            clearConversationJobs()
            var fresh = Meeting()
            if let startTime {
                let delay = ProcessInfo.processInfo.systemUptime - startTime - chunk.start
                fresh.date = Date().addingTimeInterval(-max(0, delay))
            }
            fresh.title = "Percakapan " + fresh.date.formatted(date: .abbreviated, time: .shortened)
            meeting = fresh
            panel = 0
            if phase == .standby { phase = .live }
        }
        var line = raw
        line.seconds = clock.record(start: chunk.start, end: chunk.end)
        meeting.duration = clock.elapsed(at: clock.last ?? chunk.end)
        append(line, start: chunk.start)
    }

    private func finishConversation() {
        guard let options = monitor, let duration = clock.finish() else { return }
        clearConversationJobs()
        context = ""
        meeting.duration = duration
        if phase != .finishing { phase = .standby }
        let summarize = options.summarize && meeting.summary.isEmpty
        if summarize {
            meeting.summary = meeting.localHighlights
            panel = 2
        }
        guard save() else { stop(); return }
        guard summarize, ai, options.useAssistant, phase == .standby else { return }
        improveSummary(meeting)
    }

    // The next conversation can begin during generation. Keep the local result
    // durable, and never replace a later session or restore a deleted record.
    private func improveSummary(_ snapshot: Meeting) {
        let id = snapshot.id
        let client = assistant()
        let language = prefs.summaryLanguage
        pendingSummaries.insert(id)
        summaries[id] = Task {
            defer { summaries[id] = nil; pendingSummaries.remove(id) }
            do {
                try Task.checkCancellation()
                let result = try await client.summarize(snapshot.lines, language: language)
                guard !Task.isCancelled, ai, monitor?.useAssistant == true else { return }
                if meeting.id == id {
                    if meeting.applySummary(result, for: snapshot) { save() }
                } else if let index = history.firstIndex(where: { $0.id == id }), let archive {
                    var previous = history[index]
                    guard previous.applySummary(result, for: snapshot) else { return }
                    try archive.save(previous)
                    history[index] = previous
                }
            } catch {
                guard !Task.isCancelled else { return }
                message = "Ringkasan AI gagal. Sorotan lokal tetap tersimpan. " + error.localizedDescription
                ai = false
                if prefs.provider == .chatGPT { chatGPT.invalidate(message) }
            }
        }
    }

    func stop(pause: Bool = false) {
        if phase == .loading || phase == .importing {
            if monitoring { ai = false }
            operation?.cancel()
            return
        }
        if phase == .paused { phase = .idle; save(); return }
        guard phase == .live || phase == .standby else { return }
        let wasMonitoring = monitoring
        if wasMonitoring {
            ai = false
        } else {
            meeting.duration = elapsed
            startTime = nil
        }
        phase = .finishing
        finishing = Task {
            await capture?.stop()
            captureBuffer?.finish()
            await worker?.value
            if wasMonitoring { finishConversation() }
            monitor = nil
            startTime = nil
            capture = nil
            worker = nil
            captureBuffer = nil
            sessionID = UUID()
            levels = Array(repeating: 0.05, count: 36)
            phase = pause && !wasMonitoring ? .paused : .idle
            save()
            finishing = nil
        }
    }

    func finishBeforeQuit() async {
        ai = false
        stop()
        await finishing?.value
        save()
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
        summaries.values.forEach { $0.cancel() }
        summaries.removeAll()
        pendingSummaries.removeAll()
        clearConversationJobs()
        resetAuto()
        resetTranslation()
    }

    private func clearConversationJobs() {
        questions.discardPending()
        sharing.clearContext()
        aiJobs.values.forEach { $0.cancel() }
        aiJobs.removeAll()
        jobKinds.removeAll()
        suggestionID = nil
        reply = ""
        busy = ""
    }

    var needsChatGPTSetup: Bool { prefs.provider == .chatGPT && !chatGPT.ready }

    func enableAI() {
        guard phase != .finishing else { return }
        if needsChatGPTSetup { showSettings = true; return }
        if prefs.provider == .openRouter && Keychain.get(Provider.openRouter.rawValue).isEmpty {
            message = "Simpan kunci OpenRouter di Pengaturan."
            showSettings = true
            return
        }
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
                } else if prefs.strictFree || prefs.provider == .openRouter {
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
