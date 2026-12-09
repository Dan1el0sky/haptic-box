import CoreHaptics
import AVFoundation

/// Wraps CHHapticEngine. Pitch is faked with pulse trains: taps fired at `rate` Hz.
final class HapticPlayer {
    private var engine: CHHapticEngine?
    private var current: CHHapticPatternPlayer?

    var supported: Bool { CHHapticEngine.capabilitiesForHardware().supportsHaptics }

    func start() throws {
        guard supported else { return }
        if engine == nil {
            let e = try CHHapticEngine()
            e.isAutoShutdownEnabled = false
            e.resetHandler = { [weak self] in try? self?.engine?.start() }
            engine = e
        }
        try engine?.start()
    }

    func play(_ events: [CHHapticEvent]) throws {
        guard let engine, !events.isEmpty else { return }
        let pattern = try CHHapticPattern(events: events, parameters: [])
        let player = try engine.makePlayer(with: pattern)
        current = player
        try player.start(atTime: CHHapticTimeImmediate)
    }

    func stop() { try? current?.stop(atTime: CHHapticTimeImmediate) }

    static func tap(at t: Double, intensity: Float = 1, sharpness: Float = 0.6) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticTransient,
                      parameters: [CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                                   CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness)],
                      relativeTime: t)
    }

    static func pulseTrain(rate: Double, duration: Double, offset: Double = 0, sharpness: Float = 0.6) -> [CHHapticEvent] {
        var events: [CHHapticEvent] = []
        var t = 0.0
        while t < duration { events.append(tap(at: offset + t, sharpness: sharpness)); t += 1.0 / rate }
        return events
    }
}
