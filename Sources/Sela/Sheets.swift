import SwiftUI
import AppKit
import SelaCore

struct LanguageChoices: View {
    var prefix = ""
    var body: some View {
        ForEach(languages, id: \.0) { lang in Text(prefix + lang.1).tag(lang.0) }
    }
}

struct SettingsView: View {
    @EnvironmentObject var app: Workspace
    @State private var applications: [String: String] = [:]
    @State private var key = ""
    @State private var jevKey = ""
    @State private var status = ""

    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Text("Pengaturan Sela").font(.title2.bold())
                Spacer()
                Button("Selesai") { app.showSettings = false }
            }.padding(.horizontal, 20).padding(.top, 20)
            Form {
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
                    Picker("Penyedia", selection: $app.prefs.providerName) {
                        ForEach(Provider.allCases, id: \.rawValue) { p in Text(p.rawValue).tag(p.rawValue) }
                    }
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
                    HStack {
                        SecureField("Kunci Jev (opsional)", text: $jevKey)
                        Button("Simpan") { store(jevKey, account: "Jev"); jevKey = "" }.disabled(jevKey.isEmpty)
                        Button("Hapus") { store("", account: "Jev"); jevKey = "" }
                    }
                    if !status.isEmpty { Text(status).font(.caption) }
                    Text("Kunci disimpan di Keychain. Mengganti penyedia atau kunci mematikan AI sampai diaktifkan kembali.").font(.caption).foregroundStyle(.secondary)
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
        .onChange(of: app.prefs.providerName) { _, _ in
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

    private func store(_ text: String, account: String) {
        app.ai = false
        do {
            try Keychain.store(text, as: account)
            status = "Kunci \(account) " + (text.isEmpty ? "dihapus." : "disimpan.")
        } catch { status = error.localizedDescription }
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
