import AVFoundation
import XCTest
import WhisperKit
import SelaCore
@testable import Sela

final class AudioCoverageTests: XCTestCase {
    func testShortClipsEnterWhisperDecodeLoop() {
        for size in [2400, 3200, 8000, 15999, 16000, 16001, 128000] {
            let options = Transcriber.decodingOptions(language: "id", sampleCount: size)
            XCTAssertLessThan(Int(options.windowClipTime * 16_000), size)
            XCTAssertEqual(options.withoutTimestamps, size <= 16_000)
            XCTAssertEqual(options.language, "id")
        }
    }

    func testSlowDecoderKeepsSpeechAheadOfRepeatedTimers() async {
        let buffer = CaptureBuffer()
        for i in 0..<60 {
            let time = Double(i)
            XCTAssertTrue(buffer.send(.tick(time)))
            let audio = Sela.AudioChunk(source: "Sistem", start: time, samples: [], end: time + 0.25)
            XCTAssertTrue(buffer.send(.audio(audio)))
        }
        buffer.finish()
        var times: [Double] = []
        var ticks: [Double] = []
        for await event in buffer.events {
            switch event {
            case .audio(let audio): times.append(audio.start)
            case .tick(let time): ticks.append(time)
            }
        }
        XCTAssertEqual(times, (0..<60).map { Double($0) })
        XCTAssertEqual(ticks, [0])
    }

    // Optional integration test using the bundled example in WhisperKit's checkout.
    func testWhisperSpeechAcrossChunkBoundaries() async throws {
        guard let path = ProcessInfo.processInfo.environment["SELA_SPEECH_FIXTURE"] else {
            throw XCTSkip("Set SELA_SPEECH_FIXTURE to the WhisperKit jfk.wav example.")
        }
        let file = try AVAudioFile(forReading: URL(fileURLWithPath: path))
        XCTAssertEqual(file.processingFormat.sampleRate, 16_000)
        let pcm = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: file.processingFormat,
                                               frameCapacity: AVAudioFrameCount(file.length)))
        try file.read(into: pcm)
        let channel = try XCTUnwrap(pcm.floatChannelData?[0])
        let samples = UnsafeBufferPointer(start: channel, count: Int(pcm.frameLength))
        var segmenter = Segmenter(systemAudio: true)
        var chunks: [SpeechChunk] = []
        for offset in stride(from: 0, to: samples.count, by: 160) {
            let block = Array(samples[offset..<min(offset + 160, samples.count)])
            if let chunk = segmenter.push(block, at: Double(offset) / 16000) { chunks.append(chunk) }
        }
        if let tail = segmenter.flush() { chunks.append(tail) }
        XCTAssertGreaterThan(chunks.count, 1)
        XCTAssertEqual(chunks.flatMap(\.samples), Array(samples))
        let decoder = Transcriber()
        try await decoder.load(ProcessInfo.processInfo.environment["SELA_SPEECH_MODEL"] ?? "base")
        var lines: [String] = []
        for chunk in chunks {
            let audio = Sela.AudioChunk(source: "Sistem", start: chunk.start, samples: chunk.samples, end: chunk.end)
            let line = try await decoder.decode(audio, language: "en", monitor: true)
            if line == nil { try await diagnose(audio, using: decoder) }
            XCTAssertNotNil(line, "Dropped speech starting at \(chunk.start)")
            lines.append(line?.text.lowercased() ?? "")
        }
        let words = lines.joined(separator: " ").split { !$0.isLetter }
        print("WhisperKit speech fixture · \(lines)")
        XCTAssertTrue(words.contains("americans"), "\(lines)")
        XCTAssertEqual(words.filter { $0 == "country" }.count, 2, "\(lines)")
        // The old 1-second seek guard skipped this entire word at shutdown.
        let tail = Sela.AudioChunk(source: "Sistem", start: 10, samples: Array(samples.suffix(16_000)), end: 11)
        let finalWord = try await decoder.decode(tail, language: "en", monitor: true)
        if finalWord == nil { try await diagnose(tail, using: decoder) }
        print("WhisperKit final second · \(finalWord?.text ?? "")")
        XCTAssertTrue(finalWord?.text.lowercased().contains("country") == true)
    }

    // Only run for the public test fixture, never for a user's recording.
    private func diagnose(_ audio: Sela.AudioChunk, using decoder: Transcriber) async throws {
        let engine = try XCTUnwrap(decoder.engine)
        let evidence = await SoundFilter.classify(audio.samples)
        print("Fixture time \(audio.start), evidence \(String(describing: evidence))")
        for timestamps in [true, false] {
            var options = Transcriber.decodingOptions(language: "en", sampleCount: audio.samples.count)
            options.withoutTimestamps = !timestamps
            let results = try await engine.transcribe(audioArray: audio.samples, decodeOptions: options)
            print("Fixture timestamps \(timestamps), text \(results.map(\.text).joined().prefix(160))")
            for segment in results.flatMap(\.segments).prefix(2) {
                print("Fixture scores \(segment.avgLogprob) \(segment.compressionRatio) \(segment.noSpeechProb) · \(segment.text.prefix(160))")
            }
        }
    }
}
