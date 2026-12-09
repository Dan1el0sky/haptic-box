import CoreHaptics
import SwiftUI

struct RateResult: Identifiable { let id = UUID(); let rate: Double; let score: Float; let pitch: Double? }

@MainActor
final class Model: ObservableObject {
    @Published var status = "Put the phone on the box, then tap Calibrate."
    @Published var results: [RateResult] = []
    @Published var busy = false
    @Published var playing = false
    @Published var rhythmOnly = false
    @Published var lo = 30.0
    @Published var hi = 70.0

    private let haptics = HapticPlayer()
    private let listener = Listener()
    private var playTask: Task<Void, Never>?

    var calibrated: Bool { !results.isEmpty }

    func calibrate() {
        guard !busy else { return }
        busy = true; results = []
        Task {
            defer { busy = false }
            do {
                guard haptics.supported else { status = "This device has no haptic engine (need iPhone 8 or newer)."; return }
                guard await listener.requestPermission() else { status = "Microphone permission denied."; return }
                try listener.start()
                try haptics.start()
                status = "Listening to the room... keep quiet."
                let base = await listener.measure(seconds: 0.6).rms

                var out: [RateResult] = []
                for rate in stride(from: 10.0, through: 100.0, by: 5.0) {
                    status = "Testing \(Int(rate)) taps/sec"
                    try haptics.play(HapticPlayer.pulseTrain(rate: rate, duration: 0.8))
                    try? await Task.sleep(nanoseconds: 250_000_000)
                    let m = await listener.measure(seconds: 0.4)
                    try? await Task.sleep(nanoseconds: 300_000_000)
                    out.append(RateResult(rate: rate, score: max(0, m.rms - base), pitch: m.pitch))
                    results = out
                }
                listener.stop()
                pickRange(out)
            } catch { status = "Error: \(error.localizedDescription)" }
        }
    }

    private func pickRange(_ r: [RateResult]) {
        let maxScore = r.map(\.score).max() ?? 0
        guard maxScore > 0.0005 else {
            rhythmOnly = true; status = "The mic barely heard anything. Songs will play as rhythm."; return
        }
        let good = r.map { $0.score >= maxScore * 0.5 }
        var bestStart = 0, bestLen = 0, i = 0
        while i < good.count {
            if good[i] { var j = i; while j < good.count && good[j] { j += 1 }
                if j - i > bestLen { bestLen = j - i; bestStart = i }; i = j } else { i += 1 }
        }
        lo = r[bestStart].rate; hi = r[bestStart + bestLen - 1].rate
        rhythmOnly = bestLen < 3
        status = rhythmOnly ? "Only a narrow range worked, so songs will play as rhythm."
                            : "Calibrated: using \(Int(lo))–\(Int(hi)) taps/sec."
    }

    func play(_ song: Song) {
        stop()
        playing = true
        playTask = Task {
            do {
                try haptics.start()
                let beat = 60.0 / song.bpm
                let lowN = song.notes.map(\.midi).min() ?? 60
                let highN = song.notes.map(\.midi).max() ?? 72
                var events: [CHHapticEvent] = []
                var t = 0.0
                for note in song.notes {
                    let dur = note.beats * beat
                    let frac = highN == lowN ? 0.5 : Double(note.midi - lowN) / Double(highN - lowN)
                    if rhythmOnly {
                        events.append(HapticPlayer.tap(at: t, sharpness: Float(0.3 + 0.7 * frac)))
                    } else {
                        let rate = lo * pow(hi / lo, frac)   // log mapping across usable range
                        events += HapticPlayer.pulseTrain(rate: rate, duration: dur * 0.85, offset: t)
                    }
                    t += dur
                }
                status = "Playing \(song.title)"
                try haptics.play(events)
                try? await Task.sleep(nanoseconds: UInt64((t + 0.3) * 1_000_000_000))
            } catch { status = "Error: \(error.localizedDescription)" }
            playing = false
        }
    }

    func stop() { playTask?.cancel(); haptics.stop(); playing = false }
}
