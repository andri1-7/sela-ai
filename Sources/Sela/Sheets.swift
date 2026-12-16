import SwiftUI
import AppKit
import SelaCore

struct LanguageChoices: View {
    var prefix = ""
    var body: some View {
        ForEach(languages, id: \.0) { lang in Text(prefix + lang.1).tag(lang.0) }
    }
}

struct MonitorSetup: View {
    @EnvironmentObject var app: Workspace
    @State private var options = MonitorOptions()
    @State private var consent = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("Sela ON", systemImage: "waveform.circle.fill")
                .font(.title2.bold()).foregroundStyle(Color.sea)
            Text("Sela memantau seluruh audio Mac, termasuk aplikasi lain dan semua tab browser. Pemantauan tetap berjalan saat jendela ditutup. Matikan dari menu bar untuk berhenti.")
            Text("Ucapan memulai sesi baru. Setelah 3 menit tanpa ucapan, Sela menyimpan sesi dan kembali menunggu. Musik dan notifikasi disaring sebisanya. Suara dari video juga bisa tercatat.")
                .font(.callout).foregroundStyle(.secondary)
            Divider()
            Toggle("Sertakan mikrofon saya", isOn: $options.microphone)
            Toggle("Ringkas otomatis setelah sesi", isOn: $options.summarize)
            if options.summarize {
                Text("Sela menyimpan sorotan dari transkrip di Mac, termasuk saat AI mati.")
                    .font(.caption).foregroundStyle(.secondary)
                if app.ai {
                    Toggle("Tambahkan ringkasan AI · \(app.prefs.strictFree ? "Ollama lokal" : app.prefs.providerName)", isOn: $options.useAssistant)
                    Text(app.prefs.strictFree ? "Transkrip setiap sesi diproses oleh model lokal." : "Jika dipilih, seluruh transkrip setiap sesi dikirim otomatis ke penyedia AI. Kuota atau biaya dapat berlaku.")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("Untuk ringkasan AI, aktifkan Asisten AI sebelum menyalakan Sela.").font(.caption)
                }
            }
            Text("Audio mentah tidak disimpan. Riwayat teks tersimpan di Mac. Deteksi pertanyaan dan terjemahan dimulai dalam keadaan mati.")
                .font(.caption).foregroundStyle(.secondary)
            Divider()
            Toggle("Saya memiliki izin untuk memproses percakapan yang tertangkap.", isOn: $consent)
            HStack {
                Spacer()
                Button("Batal") { app.showMonitor = false }.keyboardShortcut(.cancelAction)
                Button("Nyalakan Sela") {
                    app.showMonitor = false
                    app.start(monitoring: options)
                }.buttonStyle(.borderedProminent).disabled(!consent || !app.idle)
            }
        }.padding(24).frame(width: 500).fixedSize(horizontal: false, vertical: true)
    }
}

struct SettingsView: View {
    @EnvironmentObject var app: Workspace
    @State private var applications: [String: String] = [:]
    @State private var key = ""
    @State private var status = ""
    @State private var confirmCloud = false

    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Text("Pengaturan Sela").font(.title2.bold())
                Spacer()
                Button("Selesai") { app.showSettings = false }
            }.padding(.horizontal, 20).padding(.top, 20)
            Form {
                if app.monitoring {
                    Section("Sela ON") {
                        Text("Pemantauan memakai seluruh audio sistem. Pilihan sumber di bawah hanya berlaku untuk rapat manual. Matikan Sela sebelum mengubah sumber.")
                    }
                }
                Section("Transkripsi di Mac") {
                    Picker("Model Whisper", selection: $app.prefs.model) {
                        Text("Tiny · ringan").tag("tiny")
                        Text("Base · seimbang").tag("base")
                        Text("Small · lebih berat").tag("small")
                    }
                    Picker("Sumber audio sistem", selection: $app.prefs.bundle) {
                        Text("Seluruh sistem").tag("")
                        ForEach(applications.keys.sorted(), id: \.self) { id in
                            Text(applications[id] ?? id).tag(id)
                        }
                    }
                    Text("Jeda sebelum mengganti sumber. Memilih browser mencakup audio semua tab yang tersedia. Gunakan headphone agar suara tidak ganda.")
                        .font(.caption).foregroundStyle(.secondary)
                }.disabled(!app.configurable)
                Section("Asisten") {
                    LabeledContent("Mode aktif", value: app.prefs.modeLabel)
                    Toggle(isOn: Binding(get: { app.prefs.strictFree }, set: { enabled in
                        if enabled { app.prefs.allowCloud = false }
                        else { confirmCloud = true }
                    })) {
                        Label("Strict Free", systemImage: "lock.shield.fill")
                    }
                    if app.prefs.strictFree {
                        StrictFreeSettings()
                    } else {
                        standardProviders
                    }
                    Picker("Bahasa jawaban", selection: $app.prefs.replyLanguage) {
                        Text("Ikuti pertanyaan").tag("auto")
                        LanguageChoices()
                    }
                    Picker("Bahasa ringkasan", selection: $app.prefs.summaryLanguage) { LanguageChoices() }
                }
                Section("Referensi sesi") {
                    Text("Tambahkan konteks proyek atau pengalaman untuk saran jawaban. Maksimal 5.000 karakter pertama dikirim bersama pertanyaan. Referensi tidak disimpan di riwayat.").font(.caption)
                    TextEditor(text: $app.context).frame(height: 80)
                }
            }.formStyle(.grouped)
        }
        .frame(width: 550, height: 610)
        .alert("Matikan Strict Free?", isPresented: $confirmCloud) {
            Button("Batal", role: .cancel) {}
            Button("Matikan Strict Free") { app.prefs.allowCloud = true }
        } message: {
            Text("Mode standar mengizinkan layanan cloud dan kredit atau API berbayar. AI tetap mati sampai kamu mengaktifkannya kembali.")
        }
        .onChange(of: app.prefs.provider) { _, _ in
            app.ai = false
            key = ""
            status = ""
        }
        .onAppear {
            if !app.prefs.bundle.isEmpty { applications[app.prefs.bundle] = app.prefs.bundle }
            for item in NSWorkspace.shared.runningApplications where item.activationPolicy == .regular {
                if let id = item.bundleIdentifier, id != Bundle.main.bundleIdentifier {
                    applications[id] = item.localizedName ?? id
                }
            }
        }
    }

    @ViewBuilder private var standardProviders: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Penyedia jawaban")
            Picker("Penyedia jawaban", selection: $app.prefs.providerName) {
                ForEach(Provider.allCases.filter { $0 != .strictFree }, id: \.rawValue) { p in
                    Text(p.rawValue).tag(p.rawValue)
                }
            }.labelsHidden().pickerStyle(.segmented).frame(maxWidth: .infinity)
        }
        if app.prefs.provider == .chatGPT {
            ChatGPTSettings(account: app.chatGPT)
        } else if app.prefs.provider == .openRouter {
            OpenRouterSettings()
        } else {
            Text("Mode terpisah. Kunci API dan Jev dapat menimbulkan biaya.").font(.caption).foregroundStyle(.orange)
            TextField("Nama model", text: Binding(
                get: { app.prefs.models[app.prefs.providerName] ?? app.prefs.provider.defaultModel },
                set: { app.prefs.models[app.prefs.providerName] = $0 }
            ))
            if app.prefs.provider == .ollama {
                Text("Jalankan Ollama di 127.0.0.1:11434 dengan model yang dipilih. Jev tetap memakai internet jika diaktifkan.").font(.caption)
            } else {
                HStack {
                    SecureField("Kunci \(app.prefs.providerName)", text: $key)
                    Button("Simpan") { store(key, account: app.prefs.providerName); key = "" }.disabled(key.isEmpty)
                    Button("Hapus") { store("", account: app.prefs.providerName); key = "" }
                }
            }
            if !status.isEmpty { Text(status).font(.caption) }
            Text("Kunci disimpan di Keychain. Mengganti penyedia atau kunci jawaban mematikan AI sampai diaktifkan kembali.").font(.caption).foregroundStyle(.secondary)
        }
        if app.prefs.provider == .chatGPT || app.prefs.provider == .openRouter {
            Picker("Deteksi pertanyaan", selection: Binding(
                get: { app.prefs.detector == .local },
                set: {
                    if app.prefs.provider == .openRouter { app.prefs.routerLocalDetector = $0 }
                    else { app.prefs.preferLocalDetector = $0 }
                }
            )) {
                Text("Jev · TypeSafe").tag(false)
                Text("Lokal · di Mac").tag(true)
            }
        }
        if app.prefs.detector == .jev {
            JevSettings()
        } else {
            Text("Deteksi berjalan di Mac. Untuk saran otomatis, pertanyaan yang terdeteksi dan konteksnya dikirim ke \(app.prefs.providerName).").font(.caption)
        }
    }

    private func store(_ text: String, account: String) {
        app.ai = false
        do {
            try Keychain.store(text, as: account)
            status = "Kunci \(account) " + (text.isEmpty ? "dihapus." : "disimpan.")
        } catch { status = error.localizedDescription }
    }
}

private struct OpenRouterSettings: View {
    @EnvironmentObject var app: Workspace
    @State private var key = ""
    @State private var saved = false
    @State private var status = ""
    @State private var checking: Task<Void, Never>?
    private let account = Provider.openRouter.rawValue

    var body: some View {
        Picker("Model OpenRouter", selection: $app.prefs.routerModel) {
            ForEach(RouterModel.allCases, id: \.self) { model in
                Text(model.title).tag(model)
            }
        }.disabled(checking != nil)
        Text(app.prefs.routerModel.pricing).font(.caption)
        HStack {
            SecureField(saved ? "Kunci OpenRouter tersimpan" : "Kunci API OpenRouter", text: $key)
            Button("Simpan") { save(key) }.disabled(key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button("Hapus") { save("") }.disabled(!saved)
        }.disabled(checking != nil)
        HStack {
            Link("Kunci OpenRouter ↗", destination: URL(string: "https://openrouter.ai/settings/keys")!)
            Spacer()
            if checking != nil { ProgressView().controlSize(.small) }
            Button("Uji koneksi") { testConnection() }
                .disabled(checking != nil || !saved || !key.isEmpty)
        }
        Text("Kunci tersimpan di Keychain. Uji koneksi mengirim satu pesan contoh sesuai tarif model. Mengganti model atau kunci mematikan AI.")
            .font(.caption).foregroundStyle(.secondary)
            .onAppear { saved = Keychain.contains(account) }
            .onChange(of: app.prefs.routerModel) { _, _ in status = "" }
            .onDisappear { checking?.cancel(); checking = nil }
        if !status.isEmpty { Text(status).font(.caption) }
    }

    private func save(_ value: String) {
        app.ai = false
        do {
            try Keychain.store(value, as: account)
            saved = !value.isEmpty
            key = ""
            status = saved ? "Kunci OpenRouter disimpan." : "Kunci OpenRouter dihapus."
        } catch { status = error.localizedDescription }
    }

    private func testConnection() {
        let model = app.prefs.routerModel
        let client = Assistant(.openRouter, model: model.rawValue, key: Keychain.get(account))
        status = ""
        checking = Task { @MainActor in
            defer { if !Task.isCancelled { checking = nil } }
            do {
                _ = try await client.generate("Reply with only OK.", text: "Hello")
                if !Task.isCancelled { status = "Terhubung · \(model.title)" }
            } catch {
                if !Task.isCancelled { status = error.localizedDescription }
            }
        }
    }
}

private struct JevSettings: View {
    @EnvironmentObject var app: Workspace
    @State private var key = ""
    @State private var saved = false
    @State private var status = ""

    var body: some View {
        HStack {
            SecureField(saved ? "Kunci Jev tersimpan" : "Kunci API Jev", text: $key)
            Button("Simpan") { store(key) }
                .disabled(key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button("Hapus") { store("") }.disabled(!saved)
        }
        .onAppear { saved = Keychain.contains("Jev") }
        if !status.isEmpty { Text(status).font(.caption) }
        Text("Jev memakai kunci TypeSafe terpisah yang disimpan di Keychain. Aktifkan Deteksi otomatis di panel Asisten untuk mengirim teks audio sistem baru ke Jev. Biaya TypeSafe dapat berlaku. Tanya manual tidak memerlukan Jev.")
            .font(.caption).foregroundStyle(.secondary)
        Link("Panduan TypeSafe ↗", destination: URL(string: "https://docs.typesafe.ai/")!)
    }

    private func store(_ value: String) {
        app.automatic = false
        do {
            try Keychain.store(value, as: "Jev")
            saved = !value.isEmpty
            key = ""
            status = saved ? "Kunci Jev disimpan. Deteksi otomatis masih mati." : "Kunci Jev dihapus."
        } catch { status = error.localizedDescription }
    }
}

private struct StrictFreeSettings: View {
    @EnvironmentObject var app: Workspace
    @State private var models: [String] = []
    @State private var problem = ""
    @State private var refresh = UUID()
    @State private var loading = true

    var body: some View {
        Text("Kuota paket ChatGPT belum dapat diverifikasi. Sela hanya memakai Ollama lokal. ChatGPT, Jev, dan API berbayar diblokir.").font(.caption)
        if !models.isEmpty {
            Picker("Model lokal", selection: $app.prefs.localModel) {
                if !models.contains(app.prefs.localModel) {
                    Text("Pilih model terpasang").tag(app.prefs.localModel)
                }
                ForEach(models, id: \.self) { model in Text(model).tag(model) }
            }
        }
        HStack {
            if loading {
                ProgressView().controlSize(.small)
                Text("Memeriksa Ollama…")
            } else if models.contains(app.prefs.localModel) {
                Label("Model lokal siap", systemImage: "checkmark.circle.fill").foregroundStyle(Color.sea)
            } else {
                Text(problem.isEmpty ? "Pilih model lokal." : problem).font(.caption)
            }
            Spacer()
            Button("Periksa ulang") { refresh = UUID() }.disabled(loading)
        }
        .task(id: refresh) {
            loading = true
            models = []
            problem = ""
            do {
                let available = try await StrictFree().models()
                guard !Task.isCancelled else { return }
                models = available
                if available.isEmpty { problem = "Belum ada model lokal. Unduh model terlebih dahulu." }
            } catch {
                guard !Task.isCancelled else { return }
                problem = error.localizedDescription
            }
            loading = false
        }
        DisclosureGroup("Cara menyiapkan Ollama") {
            VStack(alignment: .leading, spacing: 6) {
                Link("Unduh Ollama untuk Mac ↗", destination: URL(string: "https://ollama.com/download/mac")!)
                Text("Tutup Ollama yang sedang berjalan. Di Terminal, jalankan perintah ini dan biarkan jendelanya terbuka.")
                Text("OLLAMA_NO_CLOUD=1 ollama serve").font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                Text("Di tab Terminal lain, unduh satu model lokal. Lalu klik Periksa ulang.")
                Text("ollama pull qwen3:1.7b").font(.system(.caption, design: .monospaced)).textSelection(.enabled)
            }.font(.caption).frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct ChatGPTSettings: View {
    @EnvironmentObject var app: Workspace
    @ObservedObject var account: ChatGPTAccount

    private func change(_ action: ChatGPTCommand) {
        app.ai = false
        account.update(action)
    }

    var body: some View {
        if account.busy {
            HStack {
                ProgressView().controlSize(.small)
                Text(account.authorizing ? "Selesaikan login di browser…" : "Memeriksa akun…")
                Spacer()
                if account.authorizing { Button("Batal") { account.cancel() } }
            }
        } else if account.connected {
            HStack {
                Label(account.label, systemImage: "person.crop.circle.fill").lineLimit(1)
                Spacer()
                Button("Keluar") { change(.logout) }
            }
            if !account.sharing {
                Text("Akun terhubung. Beri izin berbagi paket agar Sela dapat menggunakan ChatGPT.")
                Button("Izinkan akses paket…") { change(.consent) }
            } else if !account.models.isEmpty {
                Picker("Model ChatGPT", selection: $account.selected) {
                    ForEach(account.models, id: \.slug) { model in
                        Text(model.displayName).tag(model.slug)
                    }
                }.disabled(app.ai)
            }
            Button("Periksa ulang akun dan model") { change(.status) }.disabled(app.ai)
        } else {
            Button("Sign in with ChatGPT") { change(.login) }
                .buttonStyle(.borderedProminent).tint(.black).controlSize(.large)
            Text("Masuk lewat browser dengan akun ChatGPT Pro. Akses memerlukan persetujuan dan dukungan OpenAI untuk akun serta aplikasi ini.").font(.caption)
        }
        if !account.error.isEmpty {
            Text(account.error).foregroundStyle(.red).font(.caption)
        }
        Link("Kelola pemakaian ChatGPT ↗", destination: ChatGPTAccount.usage)
        Text("Login ChatGPT tidak memerlukan kunci API OpenAI. Sela tidak bisa membedakan kuota paket dan kredit ChatGPT. Periksa pemakaian dan nonaktifkan biaya ekstra di akun. Jika tidak bisa dipastikan, biarkan AI mati.").font(.caption)
        if !account.models.isEmpty {
            Toggle("Saya sudah memastikan kredit berbayar tidak akan digunakan", isOn: $account.confirmed)
                .onChange(of: account.confirmed) { _, enabled in if !enabled { app.ai = false } }
        }
        Text("DevKit khusus eksperimen pribadi nonkomersial.").font(.caption).foregroundStyle(.secondary)
            .onAppear {
                if !account.connected && !account.busy && account.error.isEmpty { account.update(.status) }
            }
    }
}

struct HistoryView: View {
    @EnvironmentObject var app: Workspace
    @State private var search = ""
    @State private var pending: Meeting?

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Text("Riwayat di Mac").font(.title2.bold())
                Spacer()
                Button("Tutup") { app.showHistory = false }
            }
            TextField("Cari judul atau isi rapat", text: $search)
            List(app.history.filter { search.isEmpty || $0.markdown.localizedCaseInsensitiveContains(search) }) { item in
                HStack {
                    Button { app.open(item) } label: {
                        VStack(alignment: .leading) {
                            Text(item.title).font(.headline)
                            Text(item.date.formatted() + " · " + timestamp(item.duration)).foregroundStyle(.secondary)
                        }.padding(.vertical, 5)
                    }.buttonStyle(.plain)
                    Spacer()
                    Button(role: .destructive) { pending = item } label: { Image(systemName: "trash") }
                }
            }.overlay { if app.history.isEmpty { Text("Belum ada rapat tersimpan.") } }
        }
        .padding(22).frame(width: 510, height: 460)
        .alert("Hapus rapat dan transkrip dari Mac?", isPresented: Binding(
            get: { pending != nil }, set: { if !$0 { pending = nil } }
        ), presenting: pending) { item in
            Button("Hapus", role: .destructive) { app.delete(item.id) }
            Button("Batal", role: .cancel) {}
        }
    }
}
