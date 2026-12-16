import SwiftUI
import AppKit
import SelaCore

@MainActor
final class Lifecycle: NSObject, NSApplicationDelegate {
    weak var workspace: Workspace?

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let workspace else { return .terminateNow }
        guard workspace.monitoring || workspace.phase == .live || workspace.phase == .finishing else {
            workspace.save()
            return .terminateNow
        }
        Task {
            await workspace.finishBeforeQuit()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}

@main
struct SelaApp: App {
    @NSApplicationDelegateAdaptor(Lifecycle.self) private var lifecycle
    @StateObject private var app = Workspace()

    var body: some Scene {
        Window("Sela", id: "workspace") {
            WorkspaceView()
                .environmentObject(app)
                .frame(minWidth: 980, minHeight: 650)
                .preferredColorScheme(.light)
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                    app.save()
                }
                .onAppear { lifecycle.workspace = app }
                .onDisappear {
                    guard !app.monitoring else { return }
                    app.ai = false
                    app.stop()
                    app.save()
                }
        }
        .defaultSize(width: 1080, height: 715)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Rapat baru") { app.open() }.disabled(!app.idle).keyboardShortcut("n")
                Button("Impor audio atau video…") { app.importFile() }.disabled(!app.idle).keyboardShortcut("o")
                Button("Ekspor catatan…") { app.export() }.keyboardShortcut("e")
                Button("Pengaturan…") { app.showSettings = true }.keyboardShortcut(",")
            }
        }
        MenuBarExtra {
            Tray().environmentObject(app)
        } label: {
            if app.monitoring {
                Text(app.phase == .loading ? "Sela …" : (app.phase == .live ? "Sela ON • REC" : "Sela ON"))
            } else {
                Label("Sela", systemImage: app.phase == .live ? "waveform.circle.fill" : "waveform")
            }
        }
    }
}

struct Tray: View {
    @EnvironmentObject var app: Workspace
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Buka Sela") {
            openWindow(id: "workspace")
            NSApp.activate(ignoringOtherApps: true)
        }
        if app.monitoring {
            Text(app.monitorStatus)
            Text(app.monitor?.microphone == true ? "Seluruh sistem + mikrofon" : "Seluruh audio sistem")
            Button("Matikan Sela") { app.stop() }.disabled(app.phase == .finishing)
        } else if app.idle {
            Button("Nyalakan Sela…") {
                openWindow(id: "workspace")
                NSApp.activate(ignoringOtherApps: true)
                app.showMonitor = true
            }.disabled(app.showSettings || app.showHistory)
        } else {
            if app.phase == .live {
                Button("Jeda transkripsi") { app.stop(pause: true) }
            }
            Button("Hentikan") { app.stop() }
        }
        if app.ai { Button("Matikan AI") { app.ai = false } }
        Divider()
        Button("Keluar dari Sela") { app.save(); NSApp.terminate(nil) }
    }
}

extension Color {
    static let pine = Color(red: 0.07, green: 0.22, blue: 0.21)
    static let sea = Color(red: 0.02, green: 0.46, blue: 0.40)
    static let wash = Color(red: 0.92, green: 0.97, blue: 0.95)
    static let mist = Color(red: 0.956, green: 0.973, blue: 0.968)
    static let ink = Color(red: 0.08, green: 0.18, blue: 0.17)
    static let quiet = Color(red: 0.34, green: 0.43, blue: 0.42)
}

struct Chip: ButtonStyle {
    var filled = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .padding(.vertical, 9).padding(.horizontal, 12)
            .foregroundStyle(filled ? Color.white : Color.pine)
            .background(filled ? Color.pine : Color.wash, in: RoundedRectangle(cornerRadius: 9))
            .opacity(configuration.isPressed ? 0.65 : 1)
    }
}

struct WorkspaceView: View {
    @EnvironmentObject var app: Workspace
    @State private var consentAI = false
    @State private var consentJev = false
    @State private var confirmSummary = false
    @State private var input = ""
    @State private var task = ""
    @State private var manual = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                rail
                VStack(spacing: 0) {
                    header
                    if !app.dbError.isEmpty {
                        Text(app.dbError).foregroundStyle(.red).padding(8).textSelection(.enabled)
                    }
                    if !app.message.isEmpty {
                        HStack {
                            Image(systemName: "info.circle")
                            Text(app.message).textSelection(.enabled).lineLimit(4)
                            Spacer()
                            Button { app.message = "" } label: { Image(systemName: "xmark") }.buttonStyle(.plain)
                        }.padding(10).background(.orange.opacity(0.12))
                    }
                    Divider()
                    GeometryReader { geo in
                        HStack(spacing: 0) {
                            transcript.frame(width: geo.size.width * 0.54)
                            Divider()
                            rightPanel
                        }
                    }
                    Divider()
                    controls
                }
            }
        }
        .foregroundStyle(Color.ink)
        .background(Color.white)
        .tint(.sea)
        .sheet(isPresented: $app.showMonitor) { MonitorSetup() }
        .sheet(isPresented: $app.showHistory) { HistoryView() }
        .sheet(isPresented: $app.showSettings) { SettingsView() }
        .onChange(of: app.meeting.id) { _, _ in manual = ""; task = ""; input = "" }
        .alert("Mulai transkripsi?", isPresented: $app.confirmStart) {
            Button("Batal", role: .cancel) {}
            Button("Mulai") { app.start() }
        } message: {
            Text("Pastikan peserta setuju. Audio diproses di Mac tanpa menyimpan rekaman. Teks tersimpan di Mac. Model diunduh saat pertama digunakan. Jika audio sistem dipilih, suara aplikasi lain mungkin ikut terbaca.")
        }
        .alert("Aktifkan asisten AI?", isPresented: $consentAI) {
            Button("Batal", role: .cancel) {}
            Button("Aktifkan") { app.enableAI() }
        } message: {
            if app.prefs.strictFree {
                Text("Strict Free memakai Ollama lokal (\(app.prefs.localModel)) untuk saran, terjemahan, dan ringkasan. Deteksi pertanyaan berjalan di Mac. Jika pemeriksaan lokal gagal, AI tetap mati. Pastikan peserta mengizinkan pemrosesan teks.")
            } else if app.prefs.provider == .openRouter {
                Text("\(app.prefs.routerModel.title). \(app.prefs.routerModel.pricing)\n\nOpenRouter dan penyedia model menerima pertanyaan, hingga 8 potongan percakapan dan referensi untuk saran, teks baru untuk terjemahan, atau seluruh transkrip untuk ringkasan. Pastikan peserta setuju.")
            } else {
                Text("Untuk saran, \(app.prefs.providerName) menerima pertanyaan, hingga 8 potongan percakapan, dan referensi sesi. Terjemahan mengirim teks baru. Ringkasan menggunakan seluruh transkrip. \(app.prefs.provider == .chatGPT ? "Periksa batas dan kredit ChatGPT. Deteksi otomatis diaktifkan terpisah." : "Jev opsional menerima teks sistem baru. Layanan API dapat dikenai biaya.") Pastikan kamu punya izin membagikan teks.")
            }
        }
        .alert("Aktifkan deteksi Jev?", isPresented: $consentJev) {
            Button("Batal", role: .cancel) {}
            Button("Aktifkan Jev") { app.enableJev() }
        } message: {
            Text("Teks baru dari audio sistem dikirim ke TypeSafe untuk mendeteksi pertanyaan. Penggunaan Jev dapat dikenai biaya terpisah. Jika pertanyaan terdeteksi, \(app.prefs.providerName) menerima pertanyaan, konteks percakapan, dan referensi sesi untuk menyusun saran. Pastikan peserta setuju.")
        }
        .alert("Buat ringkasan?", isPresented: $confirmSummary) {
            Button("Batal", role: .cancel) {}
            Button("Ringkas") { app.summarize() }
        } message: {
            Text("Seluruh transkrip akan diproses oleh \(app.prefs.strictFree ? "Ollama lokal" : app.prefs.providerName), termasuk bagian saat AI mati. Ringkasan sebelumnya akan diganti.")
        }
    }

    private func railButton(_ icon: String, _ hint: String, active: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 19, weight: .medium))
                .frame(width: 44, height: 44)
                .foregroundStyle(active ? Color.pine : Color.white.opacity(0.85))
                .background(active ? Color(red: 0.68, green: 0.92, blue: 0.83) : .clear,
                            in: RoundedRectangle(cornerRadius: 13))
        }.buttonStyle(.plain).help(hint).accessibilityLabel(hint)
    }

    private var rail: some View {
        VStack(spacing: 15) {
            Image(systemName: "waveform").font(.system(size: 21, weight: .bold))
                .foregroundStyle(Color.pine).frame(width: 38, height: 38)
                .background(Color.wash, in: RoundedRectangle(cornerRadius: 12)).padding(.top, 29)
            Text("Sela").font(.headline).foregroundStyle(.white).padding(.top, -10).padding(.bottom, 12)
            railButton("rectangle.split.2x1", "Ruang rapat", active: true) { app.panel = 0 }
            railButton("plus", "Rapat baru") { app.open() }.disabled(!app.idle)
            railButton("archivebox", "Riwayat") { app.save(); app.showHistory = true }.disabled(!app.idle)
            railButton("square.and.arrow.down", "Impor audio atau video") { app.importFile() }.disabled(!app.idle)
            Spacer()
            railButton("slider.horizontal.3", "Pengaturan") { app.showSettings = true }
        }.padding(.bottom, 18).frame(width: 76).background(Color.pine)
    }

    private var header: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                TextField("Judul rapat", text: $app.meeting.title).textFieldStyle(.plain)
                    .font(.system(size: 24, weight: .bold))
                Label(app.meeting.date.formatted(date: .long, time: .shortened), systemImage: "calendar")
                    .foregroundStyle(Color.quiet)
            }
            Spacer()
            Toggle(isOn: Binding(get: { app.monitoring }, set: { enabled in
                if enabled { app.showMonitor = true } else { app.stop() }
            })) {
                Text(app.monitoring ? app.monitorStatus : "Sela OFF")
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.sea)
            }
            .toggleStyle(.switch)
            .disabled((!app.idle && !app.monitoring) || app.phase == .finishing)
            .help("Mulai sesi otomatis untuk seluruh audio Mac")
            Button { app.export(transcriptOnly: true) } label: { Image(systemName: "arrow.down.to.line") }
                .help("Unduh transkrip dan terjemahan").disabled(app.meeting.lines.isEmpty)
        }.padding(.horizontal, 28).padding(.vertical, 19)
    }

    private var transcript: some View {
        VStack(spacing: 15) {
            HStack {
                Text("Transkrip").font(.system(size: 17, weight: .semibold))
                Spacer()
                Picker("Bahasa percakapan", selection: $app.prefs.language) {
                    Text("Otomatis").tag("auto")
                    LanguageChoices()
                }.labelsHidden().frame(width: 115).disabled(!app.configurable).help("Bahasa percakapan. Jeda untuk mengganti.")
                Picker("Terjemahan", selection: $app.translation) {
                    Text("Tanpa terjemahan").tag("")
                    LanguageChoices(prefix: "Ke ")
                }.labelsHidden().frame(width: 149).disabled(!app.ai).help("Terjemahkan teks baru dengan penyedia AI")
            }
            if app.phase == .loading && app.monitoring {
                Label("Audio belum dicatat. Mulai putar setelah muncul “Menunggu percakapan”.", systemImage: "clock")
                    .font(.callout).foregroundStyle(Color.quiet)
            }
            if app.meeting.lines.isEmpty {
                Spacer()
                VStack(spacing: 13) {
                    Image(systemName: "waveform").font(.system(size: 34)).foregroundStyle(Color.sea)
                    Text(app.idle ? "Siap mencatat" : app.phase.rawValue).font(.title3.bold())
                    Text(transcriptHint)
                        .foregroundStyle(Color.quiet).multilineTextAlignment(.center)
                    if app.idle {
                        Button("Impor audio atau video…") { app.importFile() }.buttonStyle(Chip())
                    }
                }
                Spacer()
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 9) {
                            ForEach(app.meeting.lines) { line in
                                TranscriptRow(line: line, latest: line.id == app.meeting.lines.last?.id)
                                    .id(line.id)
                            }
                        }
                    }.onChange(of: app.meeting.lines.count) { _, _ in
                        if let id = app.meeting.lines.last?.id { proxy.scrollTo(id, anchor: .bottom) }
                    }
                }
            }
            HStack {
                TextField("Tambahkan kutipan manual…", text: $manual).textFieldStyle(.plain).onSubmit(addLine)
                Button(action: addLine) { Image(systemName: "plus.circle.fill") }.buttonStyle(.plain)
            }.padding(10).background(Color.mist, in: RoundedRectangle(cornerRadius: 10))
        }.padding(22)
    }

    private var transcriptHint: String {
        switch app.phase {
        case .loading: return "Unduhan pertama model transkripsi memerlukan internet."
        case .standby: return "Siap menerima audio. Kamu bisa mulai memutar video."
        case .idle: return "Nyalakan Sela untuk sesi otomatis atau mulai rapat manual."
        default: return "Audio diproses dalam potongan pendek."
        }
    }

    private func addLine() {
        let text = manual.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        app.meeting.insert(Line(text, speaker: "Manual", language: app.prefs.language == "auto" ? "–" : app.prefs.language, seconds: app.elapsed))
        manual = ""
    }

    private var rightPanel: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 19) {
                HStack {
                    Label("Asisten AI", systemImage: "sparkles").font(.system(size: 17, weight: .semibold)).foregroundStyle(Color.sea)
                    Spacer()
                    if app.checkingLocal {
                        ProgressView().controlSize(.small)
                    }
                    Toggle("Asisten AI", isOn: Binding(get: { app.ai }, set: { enable in
                        if !enable { app.ai = false }
                        else if app.needsChatGPTSetup { app.showSettings = true }
                        else { consentAI = true }
                    })).labelsHidden().toggleStyle(.switch).disabled(app.checkingLocal)
                }
                if app.prefs.strictFree {
                    HStack {
                        Label("Strict Free", systemImage: "lock.shield.fill").fontWeight(.semibold)
                        Spacer()
                        Button(app.checkingLocal ? "Memeriksa…" : app.prefs.localModel) {
                            app.showSettings = true
                        }.buttonStyle(.link)
                    }.font(.caption).foregroundStyle(Color.sea)
                } else if app.prefs.provider == .chatGPT || app.prefs.provider == .openRouter {
                    HStack {
                        Label(app.prefs.modeLabel, systemImage: "bubble.left.and.text.bubble.right")
                            .fontWeight(.semibold)
                        Spacer()
                        Button("Pengaturan") { app.showSettings = true }.buttonStyle(.link)
                    }.font(.caption).foregroundStyle(Color.sea)
                }
                if app.ai { assistant }
                else {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("AI nonaktif").font(.headline)
                        Text("Transkrip dan catatan tetap tersedia. Saran, terjemahan baru, dan ringkasan dijeda.").foregroundStyle(Color.quiet)
                        if app.prefs.provider != .chatGPT && app.prefs.provider != .openRouter {
                            Button(app.prefs.strictFree ? "Atur Ollama lokal…" : "Atur penyedia AI…") { app.showSettings = true }.buttonStyle(.link)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(18)
                        .background(.white, in: RoundedRectangle(cornerRadius: 14))
                }
                HStack(spacing: 17) {
                    tab(0, "Tindak lanjut", "checklist")
                    tab(1, "Catatan", "square.and.pencil")
                    tab(2, "Ringkasan", "text.alignleft")
                    Spacer(minLength: 0)
                }.overlay(alignment: .bottom) { Divider() }
                switch app.panel {
                case 1:
                    TextEditor(text: $app.meeting.notes).font(.body).frame(minHeight: 175)
                        .padding(9).background(.white, in: RoundedRectangle(cornerRadius: 12))
                case 2:
                    if app.pendingSummaries.contains(app.meeting.id) {
                        HStack { ProgressView().controlSize(.small); Text("Menyusun ringkasan AI…") }
                    }
                    Text(app.meeting.summary.isEmpty ? "Belum ada ringkasan." : app.meeting.summary).textSelection(.enabled)
                    Button("Buat ringkasan…") { confirmSummary = true }
                        .disabled(!app.ai || app.meeting.lines.isEmpty || !app.busy.isEmpty || app.pendingSummaries.contains(app.meeting.id))
                default:
                    ForEach($app.meeting.tasks) { $item in
                        HStack {
                            Toggle("", isOn: $item.done).labelsHidden()
                            Text(item.text).strikethrough(item.done).foregroundStyle(item.done ? Color.quiet : Color.ink)
                            Spacer()
                            Button { app.meeting.tasks.removeAll { $0.id == item.id } } label: {
                                Image(systemName: "xmark").foregroundStyle(Color.quiet)
                            }.buttonStyle(.plain)
                        }
                    }
                    HStack {
                        TextField("Tambahkan tugas…", text: $task).textFieldStyle(.plain).onSubmit(addTask)
                        Button(action: addTask) { Image(systemName: "plus") }.buttonStyle(.plain)
                    }.padding(12).background(.white, in: RoundedRectangle(cornerRadius: 10))
                }
            }.padding(23)
        }.background(Color.mist)
    }

    private func tab(_ index: Int, _ text: String, _ icon: String) -> some View {
        Button { app.panel = index } label: {
            Label(text, systemImage: icon).font(.system(size: 12, weight: .medium)).padding(.bottom, 12)
                .foregroundStyle(app.panel == index ? Color.sea : Color.quiet)
                .overlay(alignment: .bottom) { if app.panel == index { Rectangle().fill(Color.sea).frame(height: 2) } }
        }.buttonStyle(.plain)
    }

    private func addTask() {
        let value = task.trimmingCharacters(in: .whitespacesAndNewlines)
        if !value.isEmpty { app.meeting.tasks.append(ActionItem(value)); task = "" }
    }

    private var assistant: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("SARAN JAWABAN").tracking(1).font(.caption.bold()).foregroundStyle(Color.sea)
                Spacer()
                if app.prefs.strictFree {
                    Text("Ollama lokal").font(.caption).foregroundStyle(Color.quiet)
                } else if app.prefs.provider == .chatGPT {
                    Link("ChatGPT · Pemakaian ↗", destination: ChatGPTAccount.usage).font(.caption)
                } else {
                    Text(app.prefs.providerName).font(.caption).foregroundStyle(Color.quiet)
                }
            }
            if !app.busy.isEmpty {
                HStack { ProgressView().controlSize(.small); Text(app.busy) }
            }
            if !app.reply.isEmpty {
                Text(app.reply).font(.system(size: 16, weight: .medium)).lineSpacing(4).textSelection(.enabled)
                HStack {
                    Button("Salin") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(app.reply, forType: .string)
                    }
                    Button("+ Ke catatan") {
                        app.meeting.notes += (app.meeting.notes.isEmpty ? "" : "\n") + app.reply
                        app.panel = 1
                    }
                }.buttonStyle(Chip())
            }
            TextField("Tanya tentang percakapan…", text: $input).onSubmit(ask)
            Button(input.isEmpty ? "Jawab pertanyaan terakhir" : "Tanya AI", action: ask)
                .keyboardShortcut(.return, modifiers: .command)
                .disabled((input.isEmpty && app.meeting.lines.isEmpty) || !app.busy.isEmpty)
            if app.prefs.detector == .local {
                Toggle("Deteksi otomatis · lokal", isOn: $app.automatic)
                    .help(app.prefs.strictFree ? "Deteksi dan jawaban diproses di Mac." : "Pertanyaan terdeteksi dan konteks dikirim ke \(app.prefs.providerName).")
            } else {
                Toggle("Deteksi otomatis · Jev", isOn: Binding(get: { app.automatic }, set: { enabled in
                    if enabled { consentJev = true } else { app.automatic = false }
                }))
                    .help("Kirim setiap potongan audio sistem yang sudah menjadi teks ke Jev")
            }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(17).background(.white, in: RoundedRectangle(cornerRadius: 15))
    }

    private func ask() {
        if !input.isEmpty {
            app.suggest(Line(input, speaker: "Saya", language: "auto", seconds: app.elapsed))
            input = ""
        } else if let last = app.meeting.lines.last { app.suggest(last) }
    }

    private var controls: some View {
        HStack(spacing: 13) {
            Circle().fill(app.phase == .live ? Color.red : Color.quiet).frame(width: 8, height: 8)
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                Text(timestamp(app.elapsed)).monospacedDigit().fontWeight(.medium)
            }
            HStack(spacing: 3) {
                ForEach(app.levels.indices, id: \.self) { i in
                    Capsule().fill(Color.sea).frame(width: 2.5, height: 3 + 23 * app.levels[i])
                }
            }.frame(height: 28)
            Spacer()
            if let options = app.monitor {
                VStack(alignment: .trailing, spacing: 4) {
                    Text(options.microphone ? "Seluruh sistem + mikrofon" : "Seluruh audio sistem")
                    Text(options.summarize ? (options.useAssistant ? "Ringkasan AI · 3 menit hening" : "Sorotan lokal · 3 menit hening") : "Tanpa ringkasan · 3 menit hening")
                        .font(.caption).foregroundStyle(Color.quiet)
                }
                Button("Matikan Sela") { app.stop() }.buttonStyle(Chip()).disabled(app.phase == .finishing)
            } else if app.configurable {
                Toggle("Mikrofon", isOn: $app.prefs.mic)
                Toggle("Sistem", isOn: $app.prefs.system)
                Button(app.idle ? "Mulai rapat" : "Lanjutkan") { app.confirmStart = true }
                    .buttonStyle(Chip(filled: true)).disabled(!app.prefs.mic && !app.prefs.system)
            } else if app.phase == .live {
                Text([app.prefs.mic ? "Mikrofon" : "", app.prefs.system ? "Audio aplikasi" : ""]
                    .filter { !$0.isEmpty }.joined(separator: " + ")).foregroundStyle(Color.quiet)
                Button("Jeda") { app.stop(pause: true) }.buttonStyle(Chip())
            } else {
                ProgressView().controlSize(.small)
                Text(app.phase.rawValue)
            }
            if !app.monitoring && !app.idle && app.phase != .finishing {
                Button(app.phase == .loading || app.phase == .importing ? "Batalkan" : "Selesai") { app.stop() }
                    .buttonStyle(Chip())
            }
            Button("Ekspor catatan") { app.export() }.buttonStyle(Chip(filled: true))
        }.padding(.horizontal, 24).frame(height: 72)
    }
}

struct TranscriptRow: View {
    @EnvironmentObject var app: Workspace
    let line: Line
    let latest: Bool
    var body: some View {
        HStack(alignment: .top, spacing: 11) {
            Text(String(line.speaker.prefix(2)).uppercased()).font(.caption.bold())
                .frame(width: 33, height: 33)
                .background(line.speaker == "Saya" ? Color.purple.opacity(0.16) : Color.orange.opacity(0.21), in: Circle())
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(line.speaker).fontWeight(.semibold)
                    Text(timestamp(line.seconds)).foregroundStyle(Color.quiet)
                    Text(line.language.uppercased()).font(.caption2.bold()).padding(3)
                        .background(Color.pine.opacity(0.06), in: RoundedRectangle(cornerRadius: 4))
                    Spacer()
                    if app.ai {
                        Menu {
                            Button("Sarankan jawaban") { app.suggest(line) }
                            Button("Jawaban singkat") { app.suggest(line, concise: true) }
                            if !app.translation.isEmpty {
                                Button("Terjemahkan") { app.translate(line) }
                            }
                        } label: { Image(systemName: "ellipsis") }.menuStyle(.borderlessButton).fixedSize()
                    }
                }
                Text(line.text).font(.system(size: 15)).textSelection(.enabled).lineSpacing(3)
                if let text = line.translated, let target = line.target {
                    Text("↳ \(target.uppercased()) · \(text)").foregroundStyle(Color.sea).textSelection(.enabled)
                }
            }
        }.padding(11).background(latest ? Color.wash : Color.clear, in: RoundedRectangle(cornerRadius: 12))
    }
}
