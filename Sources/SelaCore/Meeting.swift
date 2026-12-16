import Foundation

package struct Line: Codable, Identifiable, Equatable {
    package let id: UUID
    package var seconds: Int
    package var speaker: String
    package var language: String
    package var text: String
    package var translated: String?
    package var target: String?

    package init(_ text: String, speaker: String, language: String, seconds: Int) {
        id = UUID()
        self.text = text
        self.speaker = speaker
        self.language = language
        self.seconds = seconds
    }

    package var formatted: String {
        var s = "[\(timestamp(seconds))] \(speaker) (\(language.uppercased()))\n\(text)"
        if let target, let translated { s += "\n↳ \(target.uppercased()) · \(translated)" }
        return s
    }
}

package struct ActionItem: Codable, Identifiable, Equatable {
    package var id = UUID()
    package var text: String
    package var done = false
    package init(_ text: String) { self.text = text }
}

package func timestamp(_ seconds: Int) -> String {
    let t = max(0, seconds)
    let mins = String(format: "%02d:%02d", (t / 60) % 60, t % 60)
    return t < 3600 ? mins : String(format: "%02d:", t / 3600) + mins
}

package struct Meeting: Identifiable, Codable, Equatable {
    package var id = UUID()
    package var date = Date()
    package var title = "Rapat baru"
    package var lines: [Line] = []
    package var notes = ""
    package var summary = ""
    package var tasks: [ActionItem] = []
    package var duration = 0
    package init() {}

    package var hasContent: Bool {
        !lines.isEmpty || !notes.isEmpty || !summary.isEmpty || !tasks.isEmpty || title != "Rapat baru"
    }

    package var transcript: String { lines.map(\.formatted).joined(separator: "\n\n") }

    package var markdown: String {
        let todo = tasks.map { "- [\($0.done ? "x" : " ")] \($0.text)" }.joined(separator: "\n")
        return "# \(title)\n\(date.formatted()) · \(timestamp(duration))\n\n## Ringkasan\n\(summary)\n\n## Catatan\n\(notes)\n\n## Tindak lanjut\n\(todo)\n\n## Transkrip\n\(transcript)\n"
    }

    package mutating func insert(_ line: Line) {
        let index = lines.lastIndex { $0.seconds <= line.seconds }.map { $0 + 1 } ?? 0
        lines.insert(line, at: index)
    }
}

package struct SpeechChunk {
    package let samples: [Float]
    package let start: Double
    package let end: Double
    package let voicedSeconds: Double
}

// 16 kHz mono. Keep a short lead-in, prefer sentence breaks and cap memory
// even on long stretches without a pause. Use one segmenter per audio source.
package struct Segmenter {
    private var samples: [Float] = []
    private var silence = 0
    private var pause = 0
    private var peakPower: Float = 0
    private var voiced = 0
    private var beginning: Double = 0
    private let hz = 16_000
    private let threshold: Float

    // Digital playback has a lower noise floor than an open microphone.
    package init(systemAudio: Bool = false) {
        threshold = systemAudio ? 0.000001 : 0.000006
    }

    package var pendingStart: Double? { voiced > 0 ? beginning : nil }

    package mutating func push(_ pcm: [Float], at time: Double) -> SpeechChunk? {
        guard !pcm.isEmpty else { return nil }
        if samples.isEmpty { beginning = time }
        let power = pcm.reduce(Float.zero) { $0 + $1 * $1 } / Float(pcm.count)
        samples.append(contentsOf: pcm)
        if power > threshold {
            voiced += pcm.count
            silence = 0
        } else {
            silence += pcm.count
        }
        if voiced == 0 && samples.count > 3200 {
            samples = Array(samples.suffix(3200))
            beginning = max(0, time + Double(pcm.count - 3200) / Double(hz))
        }
        // Prefer a short dip in volume near the length limit. A narrator
        // speaking over background audio may never reach digital silence.
        peakPower = max(peakPower, power)
        if power <= max(threshold, peakPower * 0.005) {
            pause += pcm.count
        } else {
            pause = 0
        }
        let naturalBreak = samples.count >= 6 * hz && pause >= hz / 8
        if samples.count >= 8 * hz || naturalBreak || (voiced > 0 && silence >= hz / 2) {
            return flush()
        }
        return nil
    }

    package mutating func flush() -> SpeechChunk? {
        defer {
            samples = []
            silence = 0
            voiced = 0
            peakPower = 0
            pause = 0
        }
        guard voiced >= 2400 else { return nil }
        return SpeechChunk(samples: samples, start: beginning,
                           end: beginning + Double(samples.count - silence) / Double(hz),
                           voicedSeconds: Double(voiced) / Double(hz))
    }
}
