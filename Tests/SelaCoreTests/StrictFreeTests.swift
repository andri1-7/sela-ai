import XCTest
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import SelaCore

final class StrictFreeTests: XCTestCase {
    private let model = "qwen3:1.7b"

    private final class Fixture {
        var requests: [URLRequest] = []
        var status = #"{"cloud":{"disabled":true}}"#
        var tags = #"{"models":[{"name":"qwen3:1.7b","model":"qwen3:1.7b","size":100,"digest":"abc"}]}"#
        var reply = #"{"done":true,"message":{"content":"Halo"}}"#
        var code = 200
        var redirected = false
        var enableCloudAfterChat = false

        func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
            requests.append(request)
            let url = try XCTUnwrap(request.url)
            XCTAssertEqual(url.scheme, "http")
            XCTAssertEqual(url.host, "127.0.0.1")
            XCTAssertEqual(url.port, 11434)
            XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
            let body: String
            switch url.path {
            case "/api/status": body = status
            case "/api/tags": body = tags
            case "/api/chat":
                body = reply
                if enableCloudAfterChat { status = #"{"cloud":{"disabled":false}}"# }
            default: throw SelaError("Unexpected route")
            }
            let target = redirected ? URL(string: "https://example.invalid/")! : url
            return (Data(body.utf8), HTTPURLResponse(url: target, statusCode: code, httpVersion: nil, headerFields: nil)!)
        }
    }

    func testUpgradeIgnoresStoredProviderAndKeys() {
        for saved in ["Gemini", "OpenAI", "Ollama", "ChatGPT", "other"] {
            for allowed in [nil, false] as [Bool?] {
                let provider = Provider.active(saved: saved, allowCloud: allowed)
                XCTAssertEqual(provider, .strictFree)
                XCTAssertTrue(provider.localDetection)
                XCTAssertNil(provider.endpoint)
                let assistant = Assistant(provider, model: "", key: "old-key")
                XCTAssertThrowsError(try assistant.chatRequest(instruction: "", text: "test"))
            }
        }
        XCTAssertEqual(Provider.active(saved: "ChatGPT", allowCloud: true), .chatGPT)
        XCTAssertEqual(Provider.active(saved: "unknown", allowCloud: true), .strictFree)
    }

    private func assertBlocked(_ fixture: Fixture, requested: String = "qwen3:1.7b") async {
        let assistant = Assistant(local: StrictFree(send: fixture.send), model: requested)
        do {
            _ = try await assistant.generate("Translate", text: "private")
            XCTFail("Expected Strict Free to block generation")
        } catch { XCTAssertTrue(error is SelaError) }
        XCTAssertTrue(fixture.requests.allSatisfy { $0.httpMethod == "GET" && $0.httpBody == nil })
    }

    func testBlockedBeforeSendingContentWhenCloudIsEnabledOrUnknown() async {
        for status in [#"{"cloud":{"disabled":false}}"#, "{}", "not JSON", #"{"cloud":{"disabled":"true"}}"#] {
            let fixture = Fixture()
            fixture.status = status
            await assertBlocked(fixture)
            XCTAssertEqual(fixture.requests.count, 1)
        }
        for status in [302, 401, 404, 500] {
            let fixture = Fixture()
            fixture.code = status
            await assertBlocked(fixture)
        }
        let redirected = Fixture()
        redirected.redirected = true
        await assertBlocked(redirected)
    }

    func testMissingRemoteAndAmbiguousModelsAreBlocked() async {
        for field in ["remote_model", "remote_host"] {
            let fixture = Fixture()
            fixture.tags = fixture.tags.replacingOccurrences(of: #""size":100"#, with: "\"\(field)\":\"remote\",\"size\":100")
            await assertBlocked(fixture)
        }
        for name in ["qwen3:cloud", "qwen3:1.7b-CLOUD", "foo:local", "a:b:cloud", "qwen3"] {
            let fixture = Fixture()
            fixture.tags = fixture.tags.replacingOccurrences(of: model, with: name)
            await assertBlocked(fixture, requested: name)
        }
        for catalog in [#"{"models":[]}"#, "{}", #"{"models":[{"name":"qwen3:1.7b"}]}"#] {
            let fixture = Fixture()
            fixture.tags = catalog
            await assertBlocked(fixture)
        }
        await assertBlocked(Fixture(), requested: "missing:latest")
    }

    func testLocalOnlyGenerationAndSummary() async throws {
        let fixture = Fixture()
        let assistant = Assistant(local: StrictFree(send: fixture.send), model: model)
        let result = try await assistant.generate("Translate", text: "Hello")
        XCTAssertEqual(result, "Halo")
        let summary = try await assistant.summarize([Line("Hi", speaker: "Saya", language: "en", seconds: 1)], language: "id")
        XCTAssertEqual(summary, "Halo")
        let sequence = ["/api/status", "/api/tags", "/api/chat"]
        XCTAssertEqual(fixture.requests.compactMap { $0.url?.path }, sequence + sequence)
        for post in fixture.requests.filter({ $0.httpMethod == "POST" }) {
            let json = try JSONSerialization.jsonObject(with: XCTUnwrap(post.httpBody)) as? [String: Any]
            XCTAssertEqual(json?["model"] as? String, "qwen3:1.7b:local")
            XCTAssertEqual(json?["stream"] as? Bool, false)
        }
    }

    func testCloudChangeStopsLongSummaryBeforeSecondBatch() async {
        let fixture = Fixture()
        fixture.enableCloudAfterChat = true
        let assistant = Assistant(local: StrictFree(send: fixture.send), model: model)
        let line = Line(String(repeating: "a", count: 7000), speaker: "Saya", language: "id", seconds: 0)
        do {
            _ = try await assistant.summarize([line, line], language: "id")
            XCTFail("Summary must stop")
        } catch { XCTAssertTrue(error is SelaError) }
        XCTAssertEqual(fixture.requests.compactMap { $0.url?.path }, ["/api/status", "/api/tags", "/api/chat", "/api/status"])
    }

    func testRealLocalOllama() async throws {
        guard ProcessInfo.processInfo.environment["SELA_TEST_LOCAL_OLLAMA"] == "1" else {
            throw XCTSkip("Requires a local-only Ollama server with qwen3:1.7b.")
        }
        let client = Assistant(.strictFree, model: model, key: "")
        let result = try await client.generate("Reply with a single word.", text: "What color is grass?")
        XCTAssertFalse(result.isEmpty)
    }
}
