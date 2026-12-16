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
    var providerName = Provider.gemini.rawValue
    var provider: Provider { Provider(rawValue: providerName) ?? .gemini }
    var models: [String: String] = [:]
    var replyLanguage = "auto"
    var summaryLanguage = "id"

    static func load() -> Preferences {
        guard let data = UserDefaults.standard.data(forKey: "preferences"),
              let prefs = try? JSONDecoder().decode(Self.self, from: data) else { return Preferences() }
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
