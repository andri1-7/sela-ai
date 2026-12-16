import Combine
import Foundation
import Security
import SelaCore

@MainActor
final class ChatGPTAccount: ObservableObject {
    static let usage = URL(string: "https://chatgpt.com/settings/usage")!
    private let bridge = ChatGPTBridge()
    @Published private(set) var connected = false
    @Published private(set) var sharing = false
    @Published private(set) var label = ""
    @Published private(set) var models: [ChatGPTModel] = []
    @Published private(set) var error = ""
    @Published private(set) var busy = false
    @Published private(set) var authorizing = false
    @Published var confirmed = false
    @Published var selected = ""
    private var work: Task<Void, Never>?
    var ready: Bool { !busy && sharing && confirmed && models.contains { $0.slug == selected } }

    func assistant() -> Assistant { Assistant(chat: bridge, model: selected, confirmed: ready) }

    func invalidate(_ message: String = "") {
        confirmed = false
        models = []
        error = message
    }

    func cancel() { work?.cancel() }

    func update(_ action: ChatGPTCommand) {
        guard !busy else { return }
        busy = true
        authorizing = action == .login || action == .consent
        invalidate()
        work = Task {
            defer { busy = false; authorizing = false; work = nil }
            do {
                guard try startIfNeeded(login: action == .login) else { return }
                let response = try await bridge.request(action)
                try Task.checkCancellation()
                apply(response)
                if sharing {
                    let catalog = try await bridge.request(.models)
                    apply(catalog)
                    models = catalog.models ?? []
                    if !models.contains(where: { $0.slug == selected }) {
                        selected = models.first?.slug ?? ""
                    }
                }
            } catch {
                if let state = try? await bridge.request(.status) { apply(state) }
                invalidate(Task.isCancelled ? "Login dibatalkan." : error.localizedDescription)
            }
        }
    }

    private func apply(_ response: ChatGPTReply) {
        connected = response.connected == true
        sharing = connected && response.sharing == true
        label = response.label ?? "ChatGPT"
    }

    private func startIfNeeded(login: Bool) throws -> Bool {
        if bridge.running { return true }
        let home = FileManager.default.homeDirectoryForCurrentUser
        let auth = home.appendingPathComponent("Library/Application Support/Sela/ChatGPT/chatgpt-auth.json")
        let existing = FileManager.default.fileExists(atPath: auth.path)
        guard existing || login else { return false }
        let bundle = Bundle.main
        guard let script = bundle.url(forResource: "sela-chatgpt", withExtension: "cjs"),
              let node = bundle.url(forAuxiliaryExecutable: "sela-node") else {
            throw SelaError("Buka Sela.app dari ZIP rilis untuk menggunakan ChatGPT.")
        }
        var code: SecStaticCode?
        let flags = SecCSFlags(rawValue: kSecCSCheckNestedCode | kSecCSStrictValidate)
        guard SecStaticCodeCreateWithPath(bundle.bundleURL as CFURL, [], &code) == errSecSuccess,
              let code, SecStaticCodeCheckValidity(code, flags, nil) == errSecSuccess else {
            throw SelaError("Verifikasi Sela.app gagal. Unduh ulang ZIP rilis dari GitHub.")
        }
        let key = try Keychain.encryptionKey(create: login && !existing)
        try bridge.launch(node: node, script: script, home: home, key: key)
        return true
    }
}
