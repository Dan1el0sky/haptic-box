import Foundation

struct Note { let midi: Int; let beats: Double }
struct Song: Identifiable {
    let id = UUID()
    let title: String
    let bpm: Double
    let notes: [Note]
}

private func n(_ m: Int, _ b: Double) -> Note { Note(midi: m, beats: b) }

let allSongs: [Song] = [
    Song(title: "Happy Birthday", bpm: 100, notes: [
        n(67,0.75), n(67,0.25), n(69,1), n(67,1), n(72,1), n(71,2),
        n(67,0.75), n(67,0.25), n(69,1), n(67,1), n(74,1), n(72,2),
        n(67,0.75), n(67,0.25), n(79,1), n(76,1), n(72,1), n(71,1), n(69,1),
        n(77,0.75), n(77,0.25), n(76,1), n(72,1), n(74,1), n(72,2)]),
    Song(title: "Jingle Bells", bpm: 130, notes: [
        n(76,1), n(76,1), n(76,2), n(76,1), n(76,1), n(76,2),
        n(76,1), n(79,1), n(72,1.5), n(74,0.5), n(76,4),
        n(77,1), n(77,1), n(77,1.5), n(77,0.5),
        n(77,1), n(76,1), n(76,1), n(76,0.5), n(76,0.5),
        n(76,1), n(74,1), n(74,1), n(76,1), n(74,2), n(79,2)]),
    Song(title: "Twinkle Twinkle Little Star", bpm: 100, notes: [
        n(72,1), n(72,1), n(79,1), n(79,1), n(81,1), n(81,1), n(79,2),
        n(77,1), n(77,1), n(76,1), n(76,1), n(74,1), n(74,1), n(72,2)]),
    Song(title: "Ode to Joy", bpm: 110, notes: [
        n(64,1), n(64,1), n(65,1), n(67,1), n(67,1), n(65,1), n(64,1), n(62,1),
        n(60,1), n(60,1), n(62,1), n(64,1), n(64,1.5), n(62,0.5), n(62,2)]),
    Song(title: "Mary Had a Little Lamb", bpm: 110, notes: [
        n(64,1), n(62,1), n(60,1), n(62,1), n(64,1), n(64,1), n(64,2),
        n(62,1), n(62,1), n(62,2), n(64,1), n(67,1), n(67,2)]),
]
