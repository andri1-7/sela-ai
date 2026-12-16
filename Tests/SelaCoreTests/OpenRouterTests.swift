import XCTest
@testable import SelaCore

final class OpenRouterTests: XCTestCase {
    func testFreeByDefaultAndNoPaidFallback() throws {
        let provider = Provider.active(saved: "OpenRouter", allowCloud: true)
        XCTAssertEqual(provider, .openRouter)
        XCTAssertEqual(provider.detector(preferLocal: nil), .local)
        XCTAssertEqual(provider.detector(preferLocal: false), .jev)
        for (selection, expected, input, output) in [
            ("", "openrouter/free", "0", "0"),
            ("openai/gpt-oss-20b", "openai/gpt-oss-20b", "0.05", "0.20"),
            ("qwen/qwen3-30b-a3b-instruct-2507", "qwen/qwen3-30b-a3b-instruct-2507", "0.10", "0.30")
        ] {
            let client = Assistant(provider, model: selection, key: " test-router ")
            let request = try client.chatRequest(instruction: "Answer", text: "Hello")
            XCTAssertEqual(request.url?.absoluteString, "https://openrouter.ai/api/v1/chat/completions")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer test-router")
            let body = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? [String: Any])
            XCTAssertEqual(body["model"] as? String, expected)
            XCTAssertNil(body["models"])
            XCTAssertEqual(body["max_tokens"] as? Int, 1536)
            let routing = try XCTUnwrap(body["provider"] as? [String: [String: String]])
            XCTAssertEqual(routing["max_price"], ["prompt": input, "completion": output, "request": "0"])
        }
        let invalid = Assistant(provider, model: "openrouter/auto", key: "test")
        XCTAssertThrowsError(try invalid.chatRequest(instruction: "Answer", text: "Hello"))
    }

    func testRejectsErrorsAndPartialSummariesEvenOnSuccessfulHTTP() throws {
        let client = Assistant(.openRouter, model: "", key: "test")
        let complete = #"{"choices":[{"message":{"content":" Halo "},"finish_reason":"stop"}]}"#
        XCTAssertEqual(try client.decodeReply(Data(complete.utf8)), "Halo")
        for response in [
            #"{"error":{"code":429,"message":"private details"}}"#,
            #"{"choices":[{"message":{"content":"partial"},"finish_reason":"length"}]}"#,
            #"{"choices":[{"error":{"code":503},"message":{"content":"partial"}}]}"#
        ] {
            XCTAssertThrowsError(try client.decodeReply(Data(response.utf8))) { error in
                XCTAssertTrue(error is SelaError)
                XCTAssertFalse(error.localizedDescription.contains("private details"))
            }
        }
    }
}
