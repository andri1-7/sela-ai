import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

package enum QuestionDetector {
    case jev, local

    package func matches(_ text: String, key: @autoclosure () -> String) async throws -> Bool {
        try await matches(text, key: key, send: Assistant.send)
    }

    func matches(_ text: String, key: () -> String,
                 send: (URLRequest) async throws -> Data) async throws -> Bool {
        try Task.checkCancellation()
        if self == .local { return Assistant.localQuestion(text) }
        let request = try Assistant.jevRequest(text, key: key())
        let data = try await send(request)
        try Task.checkCancellation()
        return try Assistant.isQuestion(data)
    }
}

/// A later statement must not interrupt a reply. Only confirmed questions
/// supersede older questions, even when detection requests finish out of order.
package struct QuestionOrder {
    private var next = 0
    private var accepted = 0

    package init() {}

    package mutating func begin() -> Int {
        next += 1
        return next
    }

    package mutating func accept(_ id: Int) -> Bool {
        guard id > accepted && id <= next else { return false }
        accepted = id
        return true
    }

    package mutating func discardPending() { accepted = next }
}

/// Decide from capture time, not the time the local decoder finished.
/// A chunk straddling an opt-in boundary stays local in its entirety.
package struct LiveSharing {
    private var detectFrom: Double = .infinity
    private var translateFrom: Double = .infinity
    private var allowedContext: Set<UUID> = []

    package init() {}

    package mutating func detect(enabled: Bool, from time: Double) {
        detectFrom = enabled ? time : .infinity
        allowedContext.removeAll()
    }

    package mutating func clearContext() { allowedContext.removeAll() }

    package mutating func translate(enabled: Bool, from time: Double) {
        translateFrom = enabled ? time : .infinity
    }

    package mutating func accept(_ line: Line, start: Double, target: String) -> (detect: Bool, translate: Bool) {
        let active = start >= detectFrom
        if active { allowedContext.insert(line.id) }
        return (active && line.speaker != "Saya",
                start >= translateFrom && !target.isEmpty && line.language != target)
    }

    package func dialogue(_ lines: [Line], automatic: Bool) -> String {
        lines.suffix(8).filter { !automatic || allowedContext.contains($0.id) }
            .map { "\($0.speaker): \($0.text)" }.joined(separator: "\n")
    }
}
