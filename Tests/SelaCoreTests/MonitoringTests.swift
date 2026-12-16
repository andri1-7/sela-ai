import XCTest
@testable import SelaCore

final class MonitoringTests: XCTestCase {
    func testAllSystemAndOptInMicrophone() {
        var settings = MonitorOptions()
        XCTAssertTrue(settings.sources.system)
        XCTAssertEqual(settings.sources.bundle, "")
        XCTAssertFalse(settings.sources.mic)
        XCTAssertTrue(settings.summarize)
        XCTAssertFalse(settings.useAssistant)
        settings.microphone = true
        XCTAssertTrue(settings.sources.mic)
        XCTAssertTrue(settings.sources.system)
    }

    func testSessionTimelineAndOverlappingSources() {
        var clock = ConversationClock()
        XCTAssertFalse(clock.expired(at: 900))
        XCTAssertNil(clock.finish())
        XCTAssertEqual(clock.record(start: 900, end: 904), 0)
        XCTAssertEqual(clock.record(start: 902, end: 903), 2)
        XCTAssertFalse(clock.expired(at: 1083.99))
        XCTAssertTrue(clock.expired(at: 1084))
        XCTAssertEqual(clock.finish(), 4)
        XCTAssertFalse(clock.active)
        XCTAssertNil(clock.finish())
        XCTAssertEqual(clock.record(start: 10000, end: 10002), 0)
        XCTAssertEqual(clock.finish(), 2)
    }

    func testMixedSpeechOverridesMusicOrAlert() {
        for label in ["music", "singing", "ding", "ringtone", "bell"] {
            var evidence = AcousticEvidence()
            evidence.observe("unknown", confidence: 1)
            evidence.observe(label, confidence: 0.5)
            XCTAssertFalse(evidence.reject)
            evidence.observe(label, confidence: 0.89)
            XCTAssertTrue(evidence.reject)
            evidence.observe("speech", confidence: 0.21)
            evidence.observe(label, confidence: 0.99)
            XCTAssertFalse(evidence.reject)
        }
    }

    func testNoiseGateAndLanguageCoverage() {
        for noise in ["", "♪", "🎵 song 🎵", "[Music]", "(notifikasi)", "Applause.", "..."] {
            XCTAssertFalse(SpeechFilter.accepts(noise, silence: 0, logProbability: -0.1, compression: 1))
        }
        for words in ["Bagaimana kabarnya?", "I'm ready.", "大丈夫です。", "هل أنت مستعد؟"] {
            XCTAssertTrue(SpeechFilter.accepts(words, silence: 0.15, logProbability: -0.3, compression: 1))
        }
        XCTAssertFalse(SpeechFilter.accepts("Hi", silence: 0.99, logProbability: -0.1, compression: 1))
        XCTAssertFalse(SpeechFilter.accepts("Hi", silence: 0, logProbability: -1.2, compression: 1))
        XCTAssertFalse(SpeechFilter.accepts("Hi", silence: 0, logProbability: -0.1, compression: 3))
    }

    func testPendingSpeechAndTrailingSilence() throws {
        var segmenter = Segmenter()
        let sound = [Float](repeating: 0.03, count: 8000)
        XCTAssertNil(segmenter.push(sound, at: 30))
        XCTAssertEqual(segmenter.pendingStart, 30)
        let chunk = try XCTUnwrap(segmenter.push([Float](repeating: 0, count: 8000), at: 30.5))
        XCTAssertEqual(chunk.end, 30.5)
        XCTAssertEqual(chunk.voicedSeconds, 0.5)
        XCTAssertNil(segmenter.pendingStart)
        XCTAssertNil(segmenter.flush())
    }

    func testLocalSummaryAndStaleResults() {
        var m = Meeting()
        XCTAssertTrue(m.localHighlights.isEmpty)
        for (time, text) in ["Halo", "Halo", "A", "B", "Kita sepakat besok", "C", "D", "E"].enumerated() {
            m.insert(Line(text, speaker: "Sistem", language: "id", seconds: time))
        }
        m.summary = m.localHighlights
        XCTAssertTrue(m.summary.contains("sepakat"))
        XCTAssertLessThanOrEqual(m.summary.components(separatedBy: "Halo").count, 2)
        XCTAssertEqual(m.summary.split(separator: "\n").count, 6)
        let snapshot = m
        var next = Meeting()
        XCTAssertFalse(next.applySummary("Wrong meeting", for: snapshot))
        m.notes = "Keep this"
        XCTAssertTrue(m.applySummary("AI", for: snapshot))
        XCTAssertEqual(m.notes, "Keep this")
        XCTAssertFalse(m.applySummary("Overwrite", for: snapshot))
        m = snapshot
        m.lines.removeLast()
        XCTAssertFalse(m.applySummary("Stale", for: snapshot))
    }
}
