import Foundation
import Security
import SelaCore

let languages = [
    ("id","Indonesia"), ("en","Inggris"), ("ja","Jepang"), ("zh","Mandarin"),
    ("ko","Korea"), ("es","Spanyol"), ("ms","Melayu"), ("fr","Prancis"), ("de","Jerman")
]

struct Preferences: Codable {
    var mic = true
    var system = true
    var bundle = ""
    var model = "base"
    var language = "auto"
    var providerName = Provider.chatGPT.rawValue
    // nil selects the primary ChatGPT + Jev mode. Explicit mode choices survive upgrades.
    var allowCloud: Bool? = true
    var preferLocalDetector: Bool?
    var routerLocalDetector: Bool?
    var detector: QuestionDetector {
        provider.detector(preferLocal: provider == .openRouter ? routerLocalDetector : preferLocalDetector)
    }
    var routerModel: RouterModel {
        get { RouterModel(rawValue: models[Provider.openRouter.rawValue] ?? "") ?? .free }
        set { models[Provider.openRouter.rawValue] = newValue.rawValue }
    }
    var modeLabel: String {
        if provider == .openRouter { return "OpenRouter · " + routerModel.title }
        guard provider == .chatGPT else { return provider.rawValue }
        return detector == .jev ? "ChatGPT + Jev" : "ChatGPT + deteksi lokal"
    }
    var provider: Provider { Provider.active(saved: providerName, allowCloud: allowCloud) }
    var strictFree: Bool { provider == .strictFree }
    var localModel: String {
        get { models[Provider.strictFree.rawValue] ?? Provider.strictFree.defaultModel }
        set { models[Provider.strictFree.rawValue] = newValue }
    }
    var chatGPTVersion: Int? = 2
    var models: [String: String] = [:]
    var replyLanguage = "auto"
    var summaryLanguage = "id"

    static func load() -> Preferences {
        guard let data = UserDefaults.standard.data(forKey: "preferences"),
              var prefs = try? JSONDecoder().decode(Self.self, from: data) else { return Preferences() }
        if prefs.allowCloud == nil || prefs.chatGPTVersion == nil || Provider(rawValue: prefs.providerName) == nil {
            if prefs.allowCloud == nil { prefs.allowCloud = true }
            prefs.providerName = Provider.chatGPT.rawValue
            prefs.chatGPTVersion = 2
            prefs.save()
        }
        return prefs
    }

    func save() {
        UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: "preferences")
    }
}

enum Keychain {
    private static func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "io.github.andri1-7.sela",
         kSecAttrAccount as String: account]
    }

    static func encryptionKey(create: Bool) throws -> Data {
        let record = query("chatgpt-encryption-v1")
        var lookup = record
        lookup[kSecReturnData as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(lookup as CFDictionary, &result)
        if status == errSecSuccess, let data = result as? Data, data.count == 32 { return data }
        guard create, status == errSecItemNotFound else {
            throw SelaError("Kunci sesi tidak tersedia. Periksa akses Keychain. Sesi lama tidak ditimpa.")
        }
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, 32, &bytes) == errSecSuccess else {
            throw SelaError("Tidak dapat membuat kunci sesi.")
        }
        var add = record
        let key = Data(bytes)
        add[kSecValueData as String] = key
        add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        guard SecItemAdd(add as CFDictionary, nil) == errSecSuccess else {
            throw SelaError("Tidak dapat menyimpan kunci sesi ke Keychain.")
        }
        return key
    }

    static func contains(_ account: String) -> Bool {
        SecItemCopyMatching(query(account) as CFDictionary, nil) == errSecSuccess
    }

    static func get(_ account: String) -> String {
        if account == Provider.ollama.rawValue { return "" }
        var q = query(account)
        q[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    static func store(_ text: String, as account: String) throws {
        let q = query(account)
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let status: OSStatus
        if value.isEmpty {
            status = SecItemDelete(q as CFDictionary)
            if status == errSecItemNotFound { return }
        } else {
            let attr = [kSecValueData as String: Data(value.utf8)]
            let update = SecItemUpdate(q as CFDictionary, attr as CFDictionary)
            if update == errSecItemNotFound {
                var add = q
                add[kSecValueData as String] = Data(value.utf8)
                status = SecItemAdd(add as CFDictionary, nil)
            } else { status = update }
        }
        guard status == errSecSuccess else { throw SelaError("Gagal menyimpan ke Keychain (\(status)).") }
    }
}
