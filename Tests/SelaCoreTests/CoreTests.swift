import XCTest
@testable import SelaCore

final class CoreTests: XCTestCase {
    func testOrderingExportAndHistory() throws {
        let db = try Archive(path: ":memory:")
        var m = Meeting()
        XCTAssertFalse(m.hasContent)
        m.title = "Rilis 'Jumat' 🎙"
        m.notes = "catatan"
        m.insert(Line("siap?", speaker: "Saya", language: "id", seconds: 3601))
        m.insert(Line("Hi", speaker: "Teams", language: "en", seconds: 30))
        m.lines[0].translated = "Halo"
        m.lines[0].target = "id"
        try db.save(m)
        m.tasks = [ActionItem("Kirim email")]
        m.tasks[0].done = true
        try db.save(m)
        XCTAssertEqual(try db.all(), [m])
        XCTAssertTrue(m.transcript.hasPrefix("[00:30] Teams (EN)\nHi\n↳ ID · Halo"))
        XCTAssertTrue(m.markdown.contains("[01:00:01] Saya"))
        XCTAssertTrue(m.markdown.contains("[x] Kirim email"))
        try db.delete(m.id)
        XCTAssertTrue(try db.all().isEmpty)
    }

    func testSegmentation() {
        var s = Segmenter()
        let voice = [Float](repeating: 0.1, count: 1600)
        let quiet = [Float](repeating: 0, count: 1600)
        for _ in 0..<150 { XCTAssertNil(s.push(quiet, at: 0)) }
        XCTAssertNil(s.flush())
        for _ in 0..<3 { XCTAssertNil(s.push(voice, at: 4)) }
        for _ in 0..<4 { XCTAssertNil(s.push(quiet, at: 4)) }
        XCTAssertEqual(s.push(quiet, at: 4)?.start, 4)
        for _ in 0..<79 { XCTAssertNil(s.push(voice, at: 6)) }
        XCTAssertEqual(s.push(voice, at: 6)?.samples.count, 128000)
        for _ in 0..<2 { _ = s.push(voice, at: 16) }
        XCTAssertNotNil(s.flush())
        XCTAssertNil(s.flush())
    }

    func testJev() throws {
        let r = try Assistant.jevRequest("Siap?", key: "test")
        XCTAssertEqual(r.url?.path, "/v1/systemone")
        XCTAssertTrue(String(decoding: r.httpBody!, as: UTF8.self).contains("noul"))
        XCTAssertThrowsError(try Assistant.jevRequest("hi", key: ""))
        XCTAssertTrue(try Assistant.isQuestion(Data(#"{"answers":{"question":{"noul":0.9}}}"#.utf8)))
        XCTAssertFalse(try Assistant.isQuestion(Data(#"{"answers":{"question":{"noul":0.2}}}"#.utf8)))
        XCTAssertThrowsError(try Assistant.isQuestion(Data(#"{"answers":{}}"#.utf8)))
    }

    func testProviderIsolationAndBatches() throws {
        let local = Assistant(.ollama, model: "", key: "dummy")
        let r = try local.chatRequest(instruction: "test", text: "hello")
        XCTAssertNil(r.value(forHTTPHeaderField: "Authorization"))
        XCTAssertEqual(r.url?.host, "127.0.0.1")
        for p in [Provider.gemini, .openAI, .openRouter] {
            XCTAssertThrowsError(try Assistant(p, model: "", key: "").chatRequest(instruction: "", text: ""))
            let req = try Assistant(p, model: "", key: "dummy").chatRequest(instruction: "x", text: "y")
            XCTAssertEqual(req.url?.scheme, "https")
            XCTAssertEqual(req.value(forHTTPHeaderField: "Authorization"), "Bearer dummy")
            XCTAssertFalse(String(decoding: req.httpBody!, as: UTF8.self).contains("dummy"))
        }
        let batches = Assistant.batches([String(repeating: "a", count: 11000), String(repeating: "b", count: 2000)])
        XCTAssertEqual(batches.count, 2)
    }
}

extension CoreTests {
    func testLateDecodeAndOffOnBoundaries() {
        var gate = LiveSharing()
        let early = Line("private", speaker: "Sistem", language: "en", seconds: 4)
        let mine = Line("context", speaker: "Saya", language: "id", seconds: 8)
        let now = Line("question?", speaker: "Sistem", language: "en", seconds: 9)
        let all = [early, mine, now]
        XCTAssertFalse(gate.accept(early, start: 4, target: "id").detect)
        gate.detect(enabled: true, from: 4.2)
        gate.translate(enabled: true, from: 4.2)
        let delayed = gate.accept(early, start: 4.1, target: "id")
        XCTAssertFalse(delayed.detect)
        XCTAssertFalse(delayed.translate)
        let mic = gate.accept(mine, start: 8, target: "id")
        XCTAssertFalse(mic.detect)
        XCTAssertFalse(mic.translate)
        let latest = gate.accept(now, start: 9, target: "id")
        XCTAssertTrue(latest.detect)
        XCTAssertTrue(latest.translate)
        XCTAssertEqual(gate.dialogue(all, automatic: true), "Saya: context\nSistem: question?")
        gate.detect(enabled: false, from: 10)
        gate.translate(enabled: false, from: 10)
        XCTAssertTrue(gate.dialogue(all, automatic: true).isEmpty)
        XCTAssertFalse(gate.accept(now, start: 11, target: "id").translate)
        gate.detect(enabled: true, from: 14)
        XCTAssertFalse(gate.accept(now, start: 12, target: "id").detect)
        XCTAssertTrue(gate.dialogue(all, automatic: true).isEmpty)
    }
}

extension CoreTests {
    func testChatGPTIsolatedFromAPIKeys() async {
        XCTAssertNil(Provider.chatGPT.endpoint)
        let client = Assistant(.chatGPT, model: "test", key: "old-key")
        XCTAssertThrowsError(try client.chatRequest(instruction: "test", text: "hi"))
        do {
            _ = try await client.generate("test", text: "hi")
            XCTFail("A saved API key must never authorize ChatGPT")
        } catch { XCTAssertTrue(error is SelaError) }
    }

    func testLocalQuestion() {
        XCTAssertTrue(Assistant.localQuestion("Kapan bisa mulai"))
        XCTAssertTrue(Assistant.localQuestion("Could you explain this"))
        XCTAssertTrue(Assistant.localQuestion("準備はいいですか？"))
        XCTAssertFalse(Assistant.localQuestion("Pekerjaan selesai kemarin."))
        XCTAssertFalse(Assistant.localQuestion("We are ready"))
        XCTAssertFalse(Assistant.localQuestion("I can present the demo"))
        XCTAssertTrue(Assistant.localQuestion("Oke, bisa tolong jelaskan"))
        XCTAssertFalse(Assistant.localQuestion(""))
    }

    @MainActor
    func testBundledDevKitWithoutCredentials() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let node = env["SELA_TEST_NODE"], let script = env["SELA_TEST_SCRIPT"] else {
            throw XCTSkip("Run with the bundled Node and bridge in the packaging step.")
        }
        let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let client = ChatGPTBridge()
        try client.launch(node: URL(fileURLWithPath: node), script: URL(fileURLWithPath: script),
                          home: home, key: Data(repeating: 123, count: 32))
        let status = try await client.request(.status)
        XCTAssertEqual(status.connected, false)
        XCTAssertEqual(status.sharing, false)
        XCTAssertNil(status.label)
        do {
            _ = try await client.request(.generate, model: "test", input: "test", confirmed: true)
            XCTFail("Unauthenticated generation must fail")
        } catch { XCTAssertTrue(error.localizedDescription.contains("Masuk kembali")) }
        let logout = try await client.request(.logout)
        XCTAssertEqual(logout.connected, false)
    }
}
