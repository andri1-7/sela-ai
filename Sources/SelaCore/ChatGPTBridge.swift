import Foundation

package struct ChatGPTModel: Codable, Hashable {
    package let slug: String
    package let displayName: String
}

package struct ChatGPTReply: Decodable {
    let id: UUID
    package let connected: Bool?
    package let sharing: Bool?
    package let label: String?
    package let models: [ChatGPTModel]?
    package let text: String?
    let error: String?
}

package enum ChatGPTCommand: String, Encodable {
    case login, consent, models, status, logout, generate, cancel
}

private struct Request: Encodable {
    let id: UUID
    let action: ChatGPTCommand
    var model: String?
    var instructions: String?
    var input: String?
    var confirmed: Bool?
}

private func failure(_ code: String) -> SelaError {
    switch code {
    case "usage_limit", "subscription_sharing_usage_limit_exceeded":
        return SelaError("Batas ChatGPT tercapai. Periksa pemakaian sebelum mencoba lagi.")
    case "subscription_sharing_v2_client_not_enabled":
        return SelaError("OpenAI belum mengizinkan Sela menggunakan paket ChatGPT.")
    case "subscription_sharing_user_not_eligible", "subscription_sharing_v2_user_not_eligible":
        return SelaError("Akun atau ruang kerja ini belum memenuhi syarat berbagi paket ChatGPT.")
    case "storage_error", "storage_unavailable", "storage_invalid", "encryption_unavailable":
        return SelaError("Sesi ChatGPT tidak terbaca. Periksa akses Keychain di Mac ini.")
    case "model_not_found": return SelaError("Model ChatGPT tidak tersedia. Perbarui daftar model.")
    case "revocation_failed":
        return SelaError("Sesi lokal dihapus. Putuskan akses Sela juga di pengaturan ChatGPT.")
    case "check_usage": return SelaError("Periksa akun, model, dan pemakaian ChatGPT di Pengaturan.")
    case "cancelled", "access_denied": return SelaError("Login atau permintaan ChatGPT dibatalkan.")
    case "sharing_not_enabled", "sign_in_required", "invalid_grant", "invalid_token", "invalid_refresh_token":
        return SelaError("Masuk kembali dan izinkan akses ke paket ChatGPT di Pengaturan.")
    default:
        return SelaError("ChatGPT tidak tersedia. Periksa jaringan dan izin berbagi paket di Pengaturan.")
    }
}

/// One local client per app. Secret material and meeting text travel only over private pipes.
@MainActor
package final class ChatGPTBridge {
    private var process: Process?
    private var input: FileHandle?
    private var pending: [UUID: CheckedContinuation<ChatGPTReply, Error>] = [:]
    private let writer = DispatchQueue(label: "Sela.ChatGPT.write")

    package init() {}
    package var running: Bool { process?.isRunning == true }

    package func launch(node: URL, script: URL, home: URL, key: Data) throws {
        guard key.count == 32 else { throw failure("storage_error") }
        guard !running else { return }
        if let process { closed(process) }
        let child = Process()
        let stdin = Pipe(), stdout = Pipe()
        child.executableURL = node
        child.arguments = ["--no-addons", "--no-global-search-paths", script.path]
        child.currentDirectoryURL = script.deletingLastPathComponent()
        child.environment = ["PATH": "/usr/bin:/bin", "HOME": home.path]
        child.standardInput = stdin
        child.standardOutput = stdout
        child.standardError = FileHandle.nullDevice
        let sink = stdin.fileHandleForWriting
        #if os(macOS)
        _ = fcntl(sink.fileDescriptor, F_SETNOSIGPIPE, 1)
        #endif
        try child.run()
        process = child
        input = sink
        let source = stdout.fileHandleForReading
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var buffer = Data()
            while true {
                let part = source.availableData
                if part.isEmpty { break }
                buffer.append(part)
                while let newline = buffer.firstIndex(of: 10) {
                    guard let reply = try? JSONDecoder().decode(ChatGPTReply.self, from: buffer[..<newline]) else {
                        Task { @MainActor in self?.closed(child) }
                        return
                    }
                    buffer.removeSubrange(...newline)
                    Task { @MainActor in self?.receive(reply, from: child) }
                }
                if buffer.count > 24 * 1024 * 1024 { break }
            }
            Task { @MainActor in self?.closed(child) }
        }
        try write(["key": key.base64EncodedString()])
    }

    private func write<T: Encodable>(_ value: T) throws {
        guard let input, let process, process.isRunning else { throw failure("closed") }
        var bytes = try JSONEncoder().encode(value)
        bytes.append(10)
        writer.async { [weak self, bytes] in
            do { try input.write(contentsOf: bytes) }
            catch { Task { @MainActor in self?.closed(process) } }
        }
    }

    private func receive(_ reply: ChatGPTReply, from child: Process) {
        guard child === process, let waiter = pending.removeValue(forKey: reply.id) else { return }
        if let error = reply.error { waiter.resume(throwing: failure(error)) }
        else { waiter.resume(returning: reply) }
    }

    private func closed(_ child: Process) {
        guard child === process else { return }
        if child.isRunning { child.terminate() }
        process = nil
        input = nil
        for waiter in pending.values { waiter.resume(throwing: failure("closed")) }
        pending.removeAll()
    }

    private func cancel(_ id: UUID) {
        guard let waiter = pending.removeValue(forKey: id) else { return }
        try? write(Request(id: id, action: .cancel))
        waiter.resume(throwing: CancellationError())
    }

    package func request(_ action: ChatGPTCommand, model: String? = nil, instructions: String? = nil,
                         input: String? = nil, confirmed: Bool = false) async throws -> ChatGPTReply {
        let id = UUID()
        let request = Request(id: id, action: action, model: model, instructions: instructions,
                              input: input, confirmed: confirmed)
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { continuation in
                do {
                    try write(request)
                    pending[id] = continuation
                } catch { continuation.resume(throwing: error) }
            }
        } onCancel: {
            Task { @MainActor in self.cancel(id) }
        }
    }
}
