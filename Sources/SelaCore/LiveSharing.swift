import Foundation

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
