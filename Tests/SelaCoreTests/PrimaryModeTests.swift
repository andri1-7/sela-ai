import XCTest
@testable import SelaCore

final class PrimaryModeTests: XCTestCase {
    func testDefaultRoutesAndExplicitChoices() {
        for old in ["OpenAI", "Gemini", "Ollama", "ChatGPT"] {
            let provider = Provider.active(saved: old, allowCloud: nil)
            XCTAssertEqual(provider, .chatGPT)
            XCTAssertEqual(provider.detector(preferLocal: nil), .jev)
            XCTAssertEqual(provider.detector(preferLocal: true), .local)
            XCTAssertEqual(Provider.active(saved: old, allowCloud: true).rawValue, old)
        }
    }

    func testLocalDetectionDoesNotAccessJev() async throws {
        for provider in [Provider.chatGPT, .strictFree, .openRouter] {
            let detector = provider.detector(preferLocal: true)
            let result = try await detector.matches("Siapa yang bertanggung jawab?", key: {
                XCTFail("Read Jev credentials")
                return ""
            }, send: { _ in
                XCTFail("Sent text to Jev")
                return Data()
            })
            XCTAssertTrue(result)
        }
    }

    func testNoJevRequestWithoutKey() async {
        do {
            _ = try await QuestionDetector.jev.matches("Hello?", key: { "   " }, send: { _ in
                XCTFail("Sent request without key")
                return Data()
            })
            XCTFail("Expected missing key error")
        } catch { XCTAssertTrue(error is SelaError) }
    }

    func testOnlyNewSystemTextReachesJev() async throws {
        var gate = LiveSharing()
        gate.detect(enabled: true, from: 20)
        let lines = [
            Line("Earlier", speaker: "Sistem", language: "en", seconds: 19),
            Line("Mic", speaker: "Saya", language: "en", seconds: 20),
            Line("Kapan kita mulai", speaker: "Sistem", language: "id", seconds: 22)
        ]
        var count = 0
        for line in lines {
            guard gate.accept(line, start: Double(line.seconds), target: "").detect else { continue }
            let matched = try await QuestionDetector.jev.matches(line.text, key: { "test-jev" }) { request in
                count += 1
                XCTAssertEqual(request.url?.absoluteString, "https://api.typesafe.ai/v1/systemone")
                XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer test-jev")
                let body = try JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? [String: Any]
                XCTAssertEqual(body?["state"] as? String, "Kapan kita mulai")
                XCTAssertEqual(body?["model"] as? String, "jev-latest")
                return Data(#"{"answers":{"question":{"noul":0.75}}}"#.utf8)
            }
            XCTAssertTrue(matched)
        }
        XCTAssertEqual(count, 1)
        XCTAssertFalse(gate.dialogue(lines, automatic: true).contains("Earlier"))
    }

    func testLaterStatementsAndOutOfOrderQuestions() {
        var order = QuestionOrder()
        let first = order.begin()
        _ = order.begin() // A statement finishes first, so it never calls accept.
        XCTAssertTrue(order.accept(first))
        let late = order.begin()
        let current = order.begin()
        XCTAssertTrue(order.accept(current))
        XCTAssertFalse(order.accept(late))
        let stale = order.begin()
        order.discardPending()
        XCTAssertFalse(order.accept(stale))
    }

    @MainActor
    func testJevToChatGPTWithSyntheticServices() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let node = env["SELA_TEST_NODE"], let script = env["SELA_TEST_SCRIPT"] else {
            throw XCTSkip("Requires the bundled DevKit and Node from the packaging step.")
        }
        let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let fixture = root.appendingPathComponent("Bridge/test/provider.cjs")
        // The test process replaces browser and service calls before loading the actual bundle.
        try FileManager.default.copyItem(at: fixture, to: home.appendingPathComponent("provider.cjs"))
        try FileManager.default.copyItem(atPath: script, toPath: home.appendingPathComponent("bundle.cjs").path)
        let entry = home.appendingPathComponent("test.cjs")
        try "require('./provider.cjs'); require('./bundle.cjs')".write(to: entry, atomically: true, encoding: .utf8)
        let bridge = ChatGPTBridge()
        try bridge.launch(node: URL(fileURLWithPath: node), script: entry, home: home, key: Data(repeating: 4, count: 32))
        let login = try await bridge.request(.login)
        XCTAssertTrue(login.sharing == true)
        let models = try await bridge.request(.models)
        let assistant = Assistant(chat: bridge, model: try XCTUnwrap(models.models?.first?.slug), confirmed: true)
        var replies: [String] = []
        for (line, score) in [("Pagi semua", 0.1), ("Bagaimana kabarnya", 0.95)] {
            let detected = try await assistant.provider.detector(preferLocal: nil).matches(line, key: { "test" }) { _ in
                try JSONSerialization.data(withJSONObject: ["answers": ["question": ["noul": score]]])
            }
            if detected { replies.append(try await assistant.generate("Draft a reply", text: line)) }
        }
        XCTAssertEqual(replies, ["Halo!"])
        _ = try await bridge.request(.logout)
    }
}
