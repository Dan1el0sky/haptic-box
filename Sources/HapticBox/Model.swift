import SwiftUI
import CoreHaptics
import UIKit

enum Style: String, CaseIterable, Identifiable {
    case clicks = "Clicks"
    case gated = "Buzz pulses"
    case steady = "Steady buzz"
    case mix = "Mix (buzz + pulses)"
    case rhythm = "Rhythm only"
    var id: String { rawValue }
}

struct TestResult: Identifiable {
    let id = UUID()
    let style: Style
    let param: Double
    let score: Float
    let pitch: Double?
}

struct NoteViz { let midi: Int; let beats: Double; let kind: Style }

@MainActor
final class Model: ObservableObject {
    @Published var status = "Put the phone on the box, then calibrate"
    @Published var results: [TestResult] = []
    @Published var busy = false
    @Published var playing = false
    @Published var style: Style = .gated { didSet { refreshRange() } }
    @Published var lo = 30.0
    @Published var hi = 70.0
    @Published var shareItem: ShareItem?
    @Published var lastExport: URL?
    @Published var noteStrip: [NoteViz] = []
    @Published var currentNote = -1
    @Published var nowTitle: String?

    private let haptics = HapticPlayer()
    private let listener = Listener()
    private var playTask: Task<Void, Never>?
    private var baseline: Float = 0
    /// Measured pitch of the steady buzz at each sharpness (the phone's real pitch range on this box).
    private var curve: [(sharp: Double, hz: Double)] = []
    /// Lowest steady-buzz pitch that is still loud and clean. Below it, notes switch to pulses.
    @Published private(set) var goodHz: Double = 0

    var calibrated: Bool { !results.isEmpty }

    // MARK: Events

    private func events(style: Style, param: Double, duration: Double, offset: Double = 0) -> [CHHapticEvent] {
        switch style {
        case .clicks: return HapticPlayer.pulseTrain(rate: param, duration: duration, offset: offset)
        case .gated:  return HapticPlayer.gatedTrain(rate: param, duration: duration, offset: offset)
        case .steady, .mix: return [HapticPlayer.buzz(at: offset, duration: duration, sharpness: Float(param))]
        case .rhythm: return [HapticPlayer.tap(at: offset, sharpness: Float(param))]
        }
    }

    // MARK: Recording and export

    private func prepare() async -> Bool {
        guard haptics.supported else { status = "This device has no haptic engine (need iPhone 8 or newer)"; return false }
        guard await listener.requestPermission() else { status = "Microphone permission denied"; return false }
        do { try listener.start(); try haptics.start(); return true }
        catch { status = "Error: \(error.localizedDescription)"; return false }
    }

    private func beginRecording(_ name: String) -> URL? {
        let f = DateFormatter(); f.dateFormat = "yyyyMMdd-HHmmss"
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("HapticBox-\(name)-\(f.string(from: Date()))")
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try listener.startRecording(to: dir.appendingPathComponent("recording.wav"))
            return dir
        } catch { status = "Could not start recording: \(error.localizedDescription)"; return nil }
    }

    private func finishExport(dir: URL?, kind: String, song: String?, segments: [Segment]) {
        listener.stopRecording()
        guard let dir else { return }
        do {
            let report = Report(
                kind: kind, song: song, created: ISO8601DateFormatter().string(from: Date()),
                device: UIDevice.current.model, osVersion: UIDevice.current.systemVersion,
                sampleRate: listener.sampleRate, style: style.rawValue, lo: lo, hi: hi, baselineRms: baseline,
                explanation: "Segment start/end are seconds from the start of recording.wav. For calibration, rms and pitchHz were measured 0.25-0.65 s after each start. param is taps or buzz pulses per second for clicks/gated, or sharpness 0-1 for steady buzz. For songs, label is the MIDI note and param the rate or sharpness used.",
                segments: segments)
            let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
            try enc.encode(report).write(to: dir.appendingPathComponent("labels.json"))
            let zip = try Exporter.zip(folder: dir)
            lastExport = zip
            shareItem = ShareItem(url: zip)
        } catch { status = "Export failed: \(error.localizedDescription)" }
    }

    // MARK: Calibration

    func calibrate() {
        guard !busy else { return }
        busy = true; results = []
        Task {
            defer { busy = false }
            guard await prepare() else { return }
            let dir = beginRecording("calibration")
            var segments: [Segment] = []
            do {
                status = "Listening to the room... keep quiet"
                let t = listener.clock
                baseline = await listener.measure(seconds: 0.6).rms
                segments.append(Segment(label: "baseline silence", style: "none", param: 0, start: t, end: listener.clock, rms: baseline, pitchHz: nil))

                var tests: [(Style, Double)] = []
                for r in stride(from: 20.0, through: 100.0, by: 20.0) { tests.append((.clicks, r)) }
                for r in stride(from: 20.0, through: 100.0, by: 20.0) { tests.append((.gated, r)) }
                for i in 0...10 { tests.append((.steady, Double(i) / 10.0)) }

                var out: [TestResult] = []
                for (i, test) in tests.enumerated() {
                    let (st, p) = test
                    status = "Test \(i + 1)/\(tests.count): \(st.rawValue) \(st == .steady ? "sharpness \(p)" : "\(Int(p))/sec")"
                    let start = listener.clock
                    try haptics.play(events(style: st, param: p, duration: 0.8))
                    try? await Task.sleep(nanoseconds: 250_000_000)
                    let m = await listener.measure(seconds: 0.4)
                    try? await Task.sleep(nanoseconds: 300_000_000)
                    segments.append(Segment(label: "\(st.rawValue) \(p)", style: st.rawValue, param: p, start: start, end: start + 0.8, rms: m.rms, pitchHz: m.pitch))
                    out.append(TestResult(style: st, param: p, score: max(0, m.rms - baseline), pitch: m.pitch))
                    results = out
                }
                chooseBest()
                try? await Task.sleep(nanoseconds: 500_000_000)
                finishExport(dir: dir, kind: "calibration", song: nil, segments: segments)
            } catch {
                listener.stopRecording()
                status = "Error: \(error.localizedDescription)"
            }
        }
    }

    private func buildCurve() {
        var pts: [(sharp: Double, hz: Double)] = []
        for r in results where r.style == .steady {
            guard let hz = r.pitch, hz > 40, hz < 400, r.score > 0.0005 else { continue }
            if let last = pts.last, hz <= last.hz { continue }   // keep it strictly rising
            pts.append((r.param, hz))
        }
        curve = pts
        let steady = results.filter { $0.style == .steady }
        let top = steady.map(\.score).max() ?? 0
        let good = pts.first { p in steady.first { $0.param == p.sharp }.map { $0.score >= 0.6 * top } ?? false }
        goodHz = good?.hz ?? pts.first?.hz ?? 0
    }

    /// Sharpness that makes the steady buzz sound at `hz`, by interpolating the measured curve.
    private func sharpness(forHz hz: Double) -> Double {
        guard let first = curve.first, let last = curve.last else { return 0.5 }
        if hz <= first.hz { return first.sharp }
        if hz >= last.hz { return last.sharp }
        for i in 1..<curve.count where hz <= curve[i].hz {
            let a = curve[i - 1], b = curve[i]
            let f = log(hz / a.hz) / log(b.hz / a.hz)
            return a.sharp + f * (b.sharp - a.sharp)
        }
        return last.sharp
    }

    /// Maps a song note to (sharpness, target Hz) so the melody keeps its real intervals.
    private func steadyParam(midi: Int, low: Int, high: Int) -> (Double, Double?) {
        guard curve.count >= 3, let fmin = curve.first?.hz, let fmax = curve.last?.hz else {
            let frac = high == low ? 0.5 : Double(midi - low) / Double(high - low)
            return (0.1 + 0.9 * frac, nil)
        }
        let avail = 12 * log2(fmax / fmin)                 // semitones the phone can reach
        let span = Double(max(high - low, 1))
        let scale = min(1.0, avail / span)                 // squeeze only if the song is too wide
        let f0 = fmax / pow(2, span * scale / 12)          // put the top note at the loudest pitch
        let hz = f0 * pow(2, Double(midi - low) * scale / 12)
        return (sharpness(forHz: hz), hz)
    }

    private func chooseBest() {
        buildCurve()
        if curve.count >= 4 {
            style = .mix
            status = "Tuned to your box. Buzz covers \(Int(curve.first!.hz))–\(Int(curve.last!.hz)) Hz, clean above \(Int(goodHz)) Hz"
            return
        }
        let usable: [Style] = [.clicks, .gated, .steady]
        let best = usable.map { s in (s, results.filter { $0.style == s }.map(\.score).max() ?? 0) }.max { $0.1 < $1.1 }
        guard let best, best.1 > 0.0005 else { style = .rhythm; status = "The mic barely heard anything. Songs will play as rhythm"; return }
        style = best.0
        status = "Best sounding: \(style.rawValue). You can switch style below."
    }

    func refreshRange() {
        guard style == .clicks || style == .gated else { return }
        let r = results.filter { $0.style == style }
        guard let maxScore = r.map(\.score).max(), maxScore > 0.0005 else { return }
        let good = r.map { $0.score >= maxScore * 0.5 }
        var bestStart = 0, bestLen = 0, i = 0
        while i < good.count {
            if good[i] { var j = i; while j < good.count && good[j] { j += 1 }
                if j - i > bestLen { bestLen = j - i; bestStart = i }; i = j } else { i += 1 }
        }
        guard bestLen > 0 else { return }
        lo = r[bestStart].param
        hi = r[bestStart + bestLen - 1].param
        if hi <= lo { hi = lo + 10 }
    }

    // MARK: Songs

    func play(_ song: Song) {
        stop()
        playing = true
        let chosen = style
        playTask = Task {
            let micOK = await prepare()
            let dir = micOK ? beginRecording("song") : nil
            var segments: [Segment] = []
            var evs: [CHHapticEvent] = []
            let beat = 60.0 / song.bpm
            let lowN = song.notes.map(\.midi).min() ?? 60
            let highN = song.notes.map(\.midi).max() ?? 72
            var t = 0.0
            let base = micOK ? listener.clock : 0
            var viz: [NoteViz] = []
            for note in song.notes {
                let dur = note.beats * beat
                let frac = highN == lowN ? 0.5 : Double(note.midi - lowN) / Double(highN - lowN)
                var param: Double
                var targetHz: Double? = nil
                var used = chosen
                switch chosen {
                case .clicks, .gated:
                    param = lo * pow(hi / lo, frac)
                    evs += events(style: chosen, param: param, duration: dur * 0.85, offset: t)
                case .steady:
                    let m = steadyParam(midi: note.midi, low: lowN, high: highN)
                    param = m.0
                    targetHz = m.1
                    evs += events(style: .steady, param: param, duration: dur * 0.9, offset: t)
                case .mix:
                    let m = steadyParam(midi: note.midi, low: lowN, high: highN)
                    targetHz = m.1
                    if let hz = m.1, hz < goodHz, let fmin = curve.first?.hz {
                        // Weak, rough buzz range: use short buzz pulses (30-50/sec) instead.
                        param = 30 + 20 * (hz - fmin) / max(goodHz - fmin, 1)
                        used = .gated
                        evs += events(style: .gated, param: param, duration: dur * 0.85, offset: t)
                    } else {
                        param = m.0
                        used = .steady
                        evs += events(style: .steady, param: param, duration: dur * 0.9, offset: t)
                    }
                case .rhythm:
                    param = 0.3 + 0.7 * frac
                    evs += events(style: .rhythm, param: param, duration: dur, offset: t)
                }
                viz.append(NoteViz(midi: note.midi, beats: note.beats, kind: used))
                segments.append(Segment(label: "midi \(note.midi)" + (targetHz.map { " target \(Int($0))Hz" } ?? ""), style: used.rawValue, param: param, start: base + t, end: base + t + dur, rms: nil, pitchHz: nil))
                t += dur
            }
            noteStrip = viz; nowTitle = song.title; currentNote = -1
            status = "Playing \(song.title)"
            do {
                try haptics.start()
                try haptics.play(evs)
                for (i, note) in song.notes.enumerated() {
                    currentNote = i
                    try await Task.sleep(nanoseconds: UInt64(note.beats * beat * 1_000_000_000))
                }
                currentNote = -1
                try await Task.sleep(nanoseconds: 600_000_000)
                if micOK { finishExport(dir: dir, kind: "song", song: song.title, segments: segments) }
                status = "Done: \(song.title)"
            } catch is CancellationError {
                listener.stopRecording()
            } catch { listener.stopRecording(); status = "Error: \(error.localizedDescription)" }
            playing = false
            clearNow()
        }
    }

    private func clearNow() { noteStrip = []; currentNote = -1; nowTitle = nil }

    func stop() { playTask?.cancel(); haptics.stop(); playing = false; clearNow() }
}
