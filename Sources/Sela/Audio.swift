import AVFoundation
import ScreenCaptureKit
import SelaCore
import WhisperKit

struct AudioChunk {
    let source: String
    let start: Double
    let samples: [Float]
    var end: Double = 0
}

enum CaptureEvent {
    case audio(AudioChunk)
    case tick(Double)
}

/// One producer on the capture queue and one serial decoder. Only queue one
/// heartbeat while the decoder is busy, keeping its position relative to audio.
final class CaptureBuffer {
    private let channel = AsyncStream<CaptureEvent>.makeStream(bufferingPolicy: .bufferingOldest(64))
    private let lock = NSLock()
    private var pendingTick = false

    var events: AsyncStream<CaptureEvent> { channel.stream }

    func send(_ event: CaptureEvent) -> Bool {
        switch event {
        case .tick:
            lock.withLock {
                if !pendingTick, case .enqueued = channel.continuation.yield(event) {
                    pendingTick = true
                }
            }
            // A later heartbeat will retry after the decoder catches up.
            return true
        case .audio:
            if case .dropped = channel.continuation.yield(event) { return false }
            return true
        }
    }

    func consumedTick() { lock.withLock { pendingTick = false } }
    func finish() { channel.continuation.finish() }
}

private let pcmSettings: [String: Any] = [
    AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16000,
    AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 32,
    AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: false,
    AVLinearPCMIsBigEndianKey: false
]

// CMSampleBuffer may contain non-contiguous audio. Both capture outputs
// negotiate 16 kHz mono, but some devices return their native format.
private final class PCMReader {
    private var converter: AVAudioConverter?
    private let mono = AVAudioFormat(standardFormatWithSampleRate: 16000, channels: 1)!

    func read(_ buffer: CMSampleBuffer) throws -> [Float] {
        let count = CMSampleBufferGetNumSamples(buffer)
        guard count > 0 else { return [] }
        guard let description = CMSampleBufferGetFormatDescription(buffer),
              let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(description),
              let format = AVAudioFormat(streamDescription: asbd),
              let input = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)) else {
            throw SelaError("Format audio tidak didukung.")
        }
        input.frameLength = AVAudioFrameCount(count)
        let result = CMSampleBufferCopyPCMDataIntoAudioBufferList(
            buffer, at: 0, frameCount: Int32(count), into: input.mutableAudioBufferList)
        guard result == noErr else { throw SelaError("Gagal membaca audio (\(result)).") }

        if format.sampleRate == 16000, format.channelCount == 1, let ptr = input.floatChannelData {
            return Array(UnsafeBufferPointer(start: ptr[0], count: count))
        }
        if converter?.inputFormat != format { converter = AVAudioConverter(from: format, to: mono) }
        let capacity = AVAudioFrameCount(ceil(Double(count) * 16000 / format.sampleRate)) + 128
        guard let converter, let out = AVAudioPCMBuffer(pcmFormat: mono, frameCapacity: capacity) else {
            throw SelaError("Konversi audio tidak tersedia.")
        }
        var consumed = false
        var error: NSError?
        let status = converter.convert(to: out, error: &error) { _, state in
            if consumed { state.pointee = .noDataNow; return nil }
            consumed = true
            state.pointee = .haveData
            return input
        }
        if let error { throw error }
        guard status != .error, let ptr = out.floatChannelData else { throw SelaError("Konversi audio gagal.") }
        return Array(UnsafeBufferPointer(start: ptr[0], count: Int(out.frameLength)))
    }
}

final class AudioCapture: NSObject, SCStreamOutput, SCStreamDelegate, AVCaptureAudioDataOutputSampleBufferDelegate {
    private let queue = DispatchQueue(label: "Sela.capture")
    private let microphone = AVCaptureSession()
    private var stream: SCStream?
    private var readers = [PCMReader(), PCMReader()]
    private var segments = [Segmenter(), Segmenter(systemAudio: true)]
    private var running = false
    private var origin: TimeInterval = 0
    private var lastLevel: TimeInterval = 0
    private var remoteName = "Sistem"
    private var timer: DispatchSourceTimer?
    private var lastBuffer: [Double?] = [nil, nil]
    private let monitor: Bool
    private let deliver: (CaptureEvent) -> Void
    private let level: (Float) -> Void
    private let failed: (Error) -> Void

    init(monitor: Bool, deliver: @escaping (CaptureEvent) -> Void, level: @escaping (Float) -> Void,
         failed: @escaping (Error) -> Void) {
        self.monitor = monitor
        self.deliver = deliver
        self.level = level
        self.failed = failed
    }

    func start(mic: Bool, system: Bool, bundle: String, offset: Double) async throws -> TimeInterval {
        guard mic || system else { throw SelaError("Pilih setidaknya satu sumber audio.") }
        if mic {
            guard await AVCaptureDevice.requestAccess(for: .audio),
                  let device = AVCaptureDevice.default(for: .audio) else {
                throw SelaError("Izinkan Mikrofon di Privasi & Keamanan atau pilih audio sistem saja.")
            }
            let input = try AVCaptureDeviceInput(device: device)
            let output = AVCaptureAudioDataOutput()
            guard microphone.canAddInput(input) else { throw SelaError("Mikrofon tidak tersedia.") }
            microphone.addInput(input)
            guard microphone.canAddOutput(output) else { throw SelaError("Tidak ada saluran mikrofon.") }
            microphone.addOutput(output)
            output.audioSettings = pcmSettings
            output.setSampleBufferDelegate(self, queue: queue)
        }
        if system {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
            guard let display = content.displays.first else { throw SelaError("Layar tidak tersedia.") }
            let filter: SCContentFilter
            if bundle.isEmpty {
                filter = SCContentFilter(display: display, excludingWindows: [])
            } else {
                let apps = content.applications.filter { $0.bundleIdentifier == bundle }
                guard let first = apps.first else { throw SelaError("Buka aplikasi yang dipilih atau pilih Seluruh sistem.") }
                remoteName = first.applicationName
                filter = SCContentFilter(display: display, including: apps, exceptingWindows: [])
            }
            let config = SCStreamConfiguration()
            config.capturesAudio = true
            config.excludesCurrentProcessAudio = true
            config.sampleRate = 16000
            config.channelCount = 1
            config.width = 2
            config.height = 2
            config.minimumFrameInterval = CMTime(value: 1, timescale: 1)
            let capture = SCStream(filter: filter, configuration: config, delegate: self)
            try capture.addStreamOutput(self, type: .audio, sampleHandlerQueue: queue)
            stream = capture
            try await capture.startCapture()
        }
        if mic {
            microphone.startRunning()
            guard microphone.isRunning else { throw SelaError("Mikrofon gagal dimulai.") }
        }
        return queue.sync {
            origin = ProcessInfo.processInfo.systemUptime - offset
            running = true
            let clock = DispatchSource.makeTimerSource(queue: queue)
            clock.schedule(deadline: .now() + 1, repeating: 1)
            clock.setEventHandler { [weak self] in self?.heartbeat() }
            timer = clock
            clock.resume()
            return origin
        }
    }

    func stop() async {
        queue.sync {
            running = false
            timer?.cancel()
            timer = nil
            for i in 0...1 {
                if let chunk = segments[i].flush() { emit(chunk, channel: i) }
            }
        }
        if microphone.isRunning { microphone.stopRunning() }
        try? await stream?.stopCapture()
        stream = nil
    }

    private func emit(_ chunk: SpeechChunk, channel: Int) {
        deliver(.audio(AudioChunk(source: channel == 0 ? "Saya" : remoteName, start: chunk.start,
                                  samples: chunk.samples, end: chunk.end)))
    }

    // Some system sources stop delivering buffers entirely when playback ends.
    private func flushGap(_ channel: Int, at now: Double) {
        guard let last = lastBuffer[channel], now - last > 0.6 else { return }
        lastBuffer[channel] = nil
        if let chunk = segments[channel].flush() { emit(chunk, channel: channel) }
    }

    private func heartbeat() {
        guard running else { return }
        let now = ProcessInfo.processInfo.systemUptime - origin
        for channel in 0...1 { flushGap(channel, at: now) }
        guard monitor else { return }
        // Feed the timeout through the same ordered queue as audio. A pending
        // utterance or a slow decoder cannot be overtaken by a timer callback.
        deliver(.tick(segments.compactMap(\.pendingStart).min() ?? now))
    }

    private func accept(_ buffer: CMSampleBuffer, channel: Int) {
        guard running, CMSampleBufferDataIsReady(buffer) else { return }
        do {
            let samples = try readers[channel].read(buffer)
            let now = ProcessInfo.processInfo.systemUptime - origin
            flushGap(channel, at: now)
            lastBuffer[channel] = now
            if now - lastLevel > 0.08 {
                lastLevel = now
                level(samples.reduce(0) { max($0, abs($1)) })
            }
            if let chunk = segments[channel].push(samples, at: now) { emit(chunk, channel: channel) }
        } catch {
            running = false
            failed(error)
        }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        if type == .audio { accept(sampleBuffer, channel: 1) }
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        queue.async { if self.running { self.failed(error) } }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        accept(sampleBuffer, channel: 0)
    }
}

final class Transcriber {
    private(set) var engine: WhisperKit?
    private var model = ""

    func load(_ name: String) async throws {
        if engine != nil && name == model { return }
        engine = nil
        let key = "modelFolder." + name
        var folder = UserDefaults.standard.string(forKey: key)
        if !FileManager.default.fileExists(atPath: folder ?? "") {
            folder = try await WhisperKit.download(variant: "openai_whisper-" + name).path
            UserDefaults.standard.set(folder, forKey: key)
        }
        do {
            // On macOS 15 the GPU-backed mel transform can produce garbled
            // recognition. Keep the encoder and decoder on their usual devices.
            let compute: ModelComputeOptions?
            if #available(macOS 26, *) {
                compute = nil
            } else {
                compute = ModelComputeOptions(melCompute: .cpuOnly)
            }
            engine = try await WhisperKit(WhisperKitConfig(modelFolder: folder, computeOptions: compute,
                                                           verbose: false, load: true, download: false))
            model = name
        } catch {
            UserDefaults.standard.removeObject(forKey: key)
            throw error
        }
    }

    static func decodingOptions(language: String, sampleCount: Int) -> DecodingOptions {
        let automatic = language == "auto"
        // WhisperKit skips the whole first window if its length is at or
        // below windowClipTime. Keep the usual tail guard on longer audio.
        let shortClip = sampleCount <= 16_000
        return DecodingOptions(language: automatic ? nil : language, temperatureFallbackCount: 1,
                               detectLanguage: automatic, skipSpecialTokens: true,
                               withoutTimestamps: shortClip,
                               windowClipTime: shortClip ? Float(sampleCount) / 32_000 : 1)
    }

    func decode(_ chunk: AudioChunk, language: String, monitor: Bool = false) async throws -> Line? {
        guard let engine else { throw SelaError("Model belum siap.") }
        let evidence = monitor ? await SoundFilter.classify(chunk.samples) : nil
        if evidence?.reject == true { return nil }
        var options = Self.decodingOptions(language: language, sampleCount: chunk.samples.count)
        let speechDetected = evidence?.speech == true
        var results = try await engine.transcribe(audioArray: chunk.samples, decodeOptions: options)
        var text = transcript(results, monitor: monitor, speechDetected: speechDetected)
        // Retry locally once when the classifier heard speech but timestamped
        // decoding produced no usable words. Never append both attempts.
        if text.isEmpty && speechDetected && !options.withoutTimestamps {
            try Task.checkCancellation()
            options.withoutTimestamps = true
            results = try await engine.transcribe(audioArray: chunk.samples, decodeOptions: options)
            text = transcript(results, monitor: monitor, speechDetected: speechDetected)
        }
        guard !text.isEmpty else { return nil }
        return Line(text, speaker: chunk.source, language: language == "auto" ? (results.first?.language ?? "?") : language,
                    seconds: max(0, Int(chunk.start)))
    }

    private func transcript(_ results: [TranscriptionResult], monitor: Bool, speechDetected: Bool) -> String {
        let pieces: [String]
        if monitor {
            pieces = results.flatMap { $0.segments }.filter {
                SpeechFilter.accepts($0.text, silence: $0.noSpeechProb,
                                     logProbability: $0.avgLogprob, compression: $0.compressionRatio,
                                     speechDetected: speechDetected)
            }.map(\.text)
        } else { pieces = results.map(\.text) }
        return pieces.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // Stream the first audio track in bounded blocks, including audio from video files.
    func readFile(_ url: URL, language: String, onLine: @escaping @MainActor (Line) -> Void) async throws -> Int {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else {
            throw SelaError("File ini tidak memiliki audio.")
        }
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: pcmSettings)
        guard reader.canAdd(output) else { throw SelaError("Format file tidak didukung.") }
        reader.add(output)
        guard reader.startReading() else { throw SelaError("Tidak dapat membuka file.") }
        let pcm = PCMReader()
        var pending = [Float]()
        var offset = 0
        while reader.status == .reading {
            try Task.checkCancellation()
            let sample = output.copyNextSampleBuffer()
            if let sample { pending += try pcm.read(sample) }
            if pending.count >= 16000 * 24 || (sample == nil && !pending.isEmpty) {
                let chunk = AudioChunk(source: "File", start: Double(offset) / 16000, samples: pending)
                if let line = try await decode(chunk, language: language) { await onLine(line) }
                offset += pending.count
                pending.removeAll(keepingCapacity: true)
            }
            if sample == nil { break }
        }
        if let error = reader.error { throw error }
        return (offset + 15999) / 16000
    }
}
