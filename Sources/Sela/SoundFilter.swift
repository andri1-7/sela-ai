import AVFoundation
import SelaCore
import SoundAnalysis

/// Analyze bounded 16 kHz chunks off both the UI and capture queues. Wait for
/// the last observation so that speech after a chime can rescue the chunk.
final class SoundFilter: NSObject, SNResultsObserving {
    private static let queue = DispatchQueue(label: "sela.sound-filter", qos: .userInitiated)
    private let done = DispatchSemaphore(value: 0)
    private let lock = NSLock()
    private var evidence = AcousticEvidence()
    private var completed = false

    static func classify(_ samples: [Float]) async -> AcousticEvidence? {
        await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: SoundFilter().analyze(samples)) }
        }
    }

    private func analyze(_ samples: [Float]) -> AcousticEvidence? {
        let frames = AVAudioFrameCount(max(16000, samples.count))
        guard !samples.isEmpty,
              let format = AVAudioFormat(standardFormatWithSampleRate: 16000, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let channel = buffer.floatChannelData?[0],
              let request = try? SNClassifySoundRequest(classifierIdentifier: .version1) else { return nil }
        buffer.frameLength = frames
        samples.withUnsafeBufferPointer { channel.update(from: $0.baseAddress!, count: samples.count) }
        (channel + samples.count).update(repeating: 0, count: Int(frames) - samples.count)
        let analyzer = SNAudioStreamAnalyzer(format: format)
        do { try analyzer.add(request, withObserver: self) } catch { return nil }
        defer { analyzer.removeAllRequests() }
        analyzer.analyze(buffer, atAudioFramePosition: 0)
        analyzer.completeAnalysis()
        guard done.wait(timeout: .now() + 2) == .success else { return nil }
        return lock.withLock { completed ? evidence : nil }
    }

    func request(_ request: SNRequest, didProduce result: SNResult) {
        guard let result = result as? SNClassificationResult else { return }
        lock.withLock {
            for sound in result.classifications where sound.confidence >= 0.15 {
                evidence.observe(sound.identifier, confidence: sound.confidence)
            }
        }
    }

    func requestDidComplete(_ request: SNRequest) {
        lock.withLock { completed = true }
        done.signal()
    }

    func request(_ request: SNRequest, didFailWithError error: Error) { done.signal() }
}
