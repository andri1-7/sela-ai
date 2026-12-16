import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The pinned DevKit cannot commit a request to subscription quota alone.
/// Never use sign-in, a model listing or a user's checkbox as proof of billing.
/// Strict Free therefore has just one transport, to a local-only Ollama server.
package struct StrictFree {
    private struct Status: Decodable {
        struct Cloud: Decodable { let disabled: Bool }
        let cloud: Cloud
    }
    private struct Catalog: Decodable {
        struct Model: Decodable {
            let name: String
            let model: String
            let size: Int64
            let digest: String
            let remote_host: String?
            let remote_model: String?

            var local: Bool {
                guard name == model, !digest.isEmpty, size > 0,
                      remote_host == nil, remote_model == nil else { return false }
                let lower = name.lowercased()
                guard !lower.hasSuffix(":cloud"), !lower.hasSuffix("-cloud"),
                      !lower.hasSuffix(":local") else { return false }
                return name.range(of: #"\A[a-zA-Z0-9_.-]+(/[a-zA-Z0-9_.-]+)*:[a-zA-Z0-9_.-]+\z"#,
                                  options: .regularExpression) != nil
            }
        }
        let models: [Model]
    }
    private struct Reply: Decodable {
        struct Message: Decodable { let content: String }
        let done: Bool
        let message: Message
    }

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.urlCredentialStorage = nil
        config.httpCookieStorage = nil
        config.connectionProxyDictionary = [:]
        return URLSession(configuration: config, delegate: NoRedirects(), delegateQueue: nil)
    }()

    private let send: (URLRequest) async throws -> (Data, URLResponse)

    package init() {
        send = { try await Self.session.data(for: $0) }
    }

    init(send: @escaping (URLRequest) async throws -> (Data, URLResponse)) {
        self.send = send
    }

    private enum Route: String { case status, tags, chat }

    private func fetch<T: Decodable>(_ route: Route, payload: [String: Any]? = nil) async throws -> T {
        let url = URL(string: "http://127.0.0.1:11434/api/" + route.rawValue)!
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData,
                                 timeoutInterval: route == .chat ? 120 : 5)
        if let payload {
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        }
        try Task.checkCancellation()
        let (data, response): (Data, URLResponse)
        do { (data, response) = try await send(request) }
        catch {
            try Task.checkCancellation()
            throw SelaError("Ollama lokal tidak merespons. Jalankan Ollama di Mac dan periksa Pengaturan → Strict Free.")
        }
        try Task.checkCancellation()
        guard let http = response as? HTTPURLResponse, http.url == url, http.statusCode == 200,
              let result = try? JSONDecoder().decode(T.self, from: data) else {
            if route == .chat { throw SelaError("Jawaban Ollama gagal. Periksa model lokal dan memori Mac.") }
            throw SelaError("Status lokal tidak dapat diverifikasi. Perbarui Ollama dan matikan fitur cloud.")
        }
        return result
    }

    package func models() async throws -> [String] {
        let status: Status = try await fetch(.status)
        guard status.cloud.disabled else {
            throw SelaError("Cloud Ollama masih aktif. Matikan fitur cloud lalu mulai ulang Ollama.")
        }
        let catalog: Catalog = try await fetch(.tags)
        let groups = Dictionary(grouping: catalog.models, by: { $0.name.lowercased() })
        return groups.values.compactMap { entries in
            guard entries.count == 1, let item = entries.first, item.local else { return nil }
            return item.name
        }.sorted()
    }

    package func verify(_ model: String) async throws {
        guard try await models().contains(model) else {
            throw SelaError("Model lokal tidak tersedia. Pilih model terpasang di Pengaturan → Strict Free.")
        }
    }

    func generate(model: String, instruction: String, text: String) async throws -> String {
        // Check again on every request, including each batch of a long summary.
        try await verify(model)
        let reply: Reply = try await fetch(.chat, payload: [
            "model": model + ":local", "stream": false, "think": false,
            "messages": [["role": "system", "content": instruction], ["role": "user", "content": text]]
        ])
        let answer = reply.message.content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard reply.done, !answer.isEmpty else { throw SelaError("Jawaban model lokal belum lengkap.") }
        return answer
    }
}
