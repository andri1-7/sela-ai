import Foundation

package struct MonitorOptions: Equatable {
    package var microphone = false
    package var summarize = true
    package var useAssistant = false
    package init() {}

    // The manual source picker must never narrow an all-system session.
    package var sources: (mic: Bool, system: Bool, bundle: String) { (microphone, true, "") }
}

/// Capture times are monotonic seconds from the start of monitoring. Never
/// measure inactivity from wall time or from completion of a slow decode.
package struct ConversationClock {
    package static let timeout: TimeInterval = 180
    package private(set) var first: Double?
    package private(set) var last: Double?
    package init() {}

    package var active: Bool { first != nil }
    package func expired(at time: Double) -> Bool {
        guard let last else { return false }
        return time - last >= Self.timeout
    }

    package mutating func record(start: Double, end: Double) -> Int {
        if first == nil { first = start }
        last = max(last ?? start, start, end)
        return elapsed(at: start)
    }

    package func elapsed(at time: Double) -> Int {
        guard let first else { return 0 }
        return max(0, Int(time - first))
    }

    package mutating func finish() -> Int? {
        guard let first, let last else { return nil }
        self = ConversationClock()
        return max(1, Int(ceil(last - first)))
    }
}

/// Only veto recognizable non-speech. Unknown sounds and classifier failures
/// fall through to Whisper so quiet voices are not discarded by default.
package struct AcousticEvidence {
    private var speech = false
    private var nonSpeech = false
    package init() {}
    package var reject: Bool { nonSpeech && !speech }

    package mutating func observe(_ label: String, confidence: Double) {
        switch label {
        case "speech", "conversation", "narration_or_monologue", "whispering", "child_speech":
            if confidence >= 0.15 { speech = true }
        case "music", "musical_instrument", "singing", "bell", "chime", "ding", "ding_dong",
             "alarm", "ringtone", "telephone_bell_ringing", "beep", "beep_bleep", "notification":
            if confidence >= 0.65 { nonSpeech = true }
        default: break
        }
    }
}

package enum SpeechFilter {
    /// Combine Whisper confidence with suppression of non-verbal captions.
    /// Only used by background monitoring, never by manual capture or import.
    package static func accepts(_ text: String, silence: Float, logProbability: Float, compression: Float) -> Bool {
        guard silence < 0.6, logProbability >= -1.0, compression <= 2.4 else { return false }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.contains(where: { $0.isLetter || $0.isNumber }),
              !trimmed.contains(where: { "♪♫♬🎵🎶".contains($0) }) else { return false }
        if trimmed.hasPrefix("[") && trimmed.hasSuffix("]") ||
            trimmed.hasPrefix("(") && trimmed.hasSuffix(")") { return false }
        let label = trimmed.lowercased().trimmingCharacters(in: .punctuationCharacters)
        return !["music", "musik", "notification", "notifikasi", "beep", "applause", "silence", "laughter"].contains(label)
    }
}

extension Meeting {
    /// An extractive summary keeps the original language and speaker attribution.
    /// Prefer decisions, next steps and questions, then restore chronological order.
    package var localHighlights: String {
        var seen = Set<String>()
        var choices: [(index: Int, score: Int)] = []
        let cues = ["sepakat", "keputusan", "setuju", "tenggat", "harus", "akan ", "tolong ",
                    "tindak lanjut", "besok", "deadline", "decided", "agreed", "need to", "will ", "next step"]
        for (index, line) in lines.enumerated() {
            let text = line.text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !text.isEmpty, seen.insert(text).inserted else { continue }
            var score = min(text.count, 100)
            if cues.contains(where: text.contains) { score += 130 }
            if text.contains(where: { $0.isNumber }) { score += 40 }
            if text.contains("?") { score += 35 }
            if index == 0 || index == lines.count - 1 { score += 30 }
            choices.append((index, score))
        }
        let best = choices.sorted { $0.score == $1.score ? $0.index < $1.index : $0.score > $1.score }
            .prefix(5).map(\.index).sorted()
        guard !best.isEmpty else { return "" }
        let bullets = best.map { index in
            let line = lines[index]
            let quote = line.text.count > 280 ? String(line.text.prefix(280)) + "…" : line.text
            return "• [\(timestamp(line.seconds))] \(line.speaker) — \(quote)"
        }
        return (["Sorotan lokal"] + bullets).joined(separator: "\n")
    }

    /// Late AI results may only upgrade the matching, unchanged local summary.
    package mutating func applySummary(_ text: String, for snapshot: Meeting) -> Bool {
        guard id == snapshot.id, summary == snapshot.summary, lines == snapshot.lines,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        summary = text
        return true
    }
}
