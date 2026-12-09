import AVFoundation

/// Listens through the mic: loudness (RMS), a rough pitch, and optional WAV recording.
final class Listener: @unchecked Sendable {
    private let engine = AVAudioEngine()
    private let lock = NSLock()
    private var rmsValues: [Float] = []
    private var pitches: [Double] = []
    private var running = false
    private var file: AVAudioFile?
    private var t0: Double = 0
    private(set) var sampleRate: Double = 0

    /// Seconds since recording started (matches positions in the WAV).
    var clock: Double { ProcessInfo.processInfo.systemUptime - t0 }

    func requestPermission() async -> Bool { await AVAudioApplication.requestRecordPermission() }

    func start() throws {
        guard !running else { return }
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker])
        // Without this iOS mutes haptics while the mic is recording.
        try session.setAllowHapticsAndSystemSoundsDuringRecording(true)
        try session.setActive(true)

        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        let rate = format.sampleRate
        sampleRate = rate
        input.installTap(onBus: 0, bufferSize: 4096, format: format) { [weak self] buffer, _ in
            guard let self, let data = buffer.floatChannelData?[0] else { return }
            let n = Int(buffer.frameLength)
            let samples = Array(UnsafeBufferPointer(start: data, count: n))
            var sum: Float = 0
            for s in samples { sum += s * s }
            let rms = (sum / Float(max(n, 1))).squareRoot()
            let pitch = Listener.pitch(samples, sampleRate: rate)
            self.lock.lock()
            self.rmsValues.append(rms)
            if let pitch { self.pitches.append(pitch) }
            if let f = self.file { try? f.write(from: buffer) }
            self.lock.unlock()
        }
        engine.prepare()
        try engine.start()
        running = true
    }

    func stop() {
        guard running else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        running = false
    }

    func startRecording(to url: URL) throws {
        let format = engine.inputNode.outputFormat(forBus: 0)
        let f = try AVAudioFile(forWriting: url, settings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: format.sampleRate,
            AVNumberOfChannelsKey: format.channelCount,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
        ], commonFormat: .pcmFormatFloat32, interleaved: false)
        lock.lock(); file = f; t0 = ProcessInfo.processInfo.systemUptime; lock.unlock()
    }

    func stopRecording() { lock.lock(); file = nil; lock.unlock() }

    /// Average loudness and median pitch over the next `seconds`.
    func measure(seconds: Double) async -> (rms: Float, pitch: Double?) {
        lock.lock(); rmsValues.removeAll(); pitches.removeAll(); lock.unlock()
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
        lock.lock(); defer { lock.unlock() }
        let rms = rmsValues.isEmpty ? 0 : rmsValues.reduce(0, +) / Float(rmsValues.count)
        let p = pitches.sorted()
        return (rms, p.isEmpty ? nil : p[p.count / 2])
    }

    /// Simple autocorrelation pitch estimate between 25 and 400 Hz.
    static func pitch(_ x: [Float], sampleRate: Double) -> Double? {
        let minLag = Int(sampleRate / 400), maxLag = min(Int(sampleRate / 25), x.count / 2)
        guard maxLag > minLag else { return nil }
        var energy: Float = 0
        for s in x { energy += s * s }
        guard energy > 1e-8 else { return nil }
        var best = 0, bestVal: Float = 0
        for lag in minLag..<maxLag {
            var c: Float = 0
            var i = 0
            while i < x.count - lag { c += x[i] * x[i + lag]; i += 2 }
            if c > bestVal { bestVal = c; best = lag }
        }
        guard best > 0, bestVal > 0.3 * energy / 2 else { return nil }
        return sampleRate / Double(best)
    }
}
