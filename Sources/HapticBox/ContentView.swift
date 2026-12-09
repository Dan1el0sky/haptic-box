import SwiftUI

@main
struct HapticBoxApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}

struct ContentView: View {
    @StateObject private var model = Model()

    var body: some View {
        NavigationStack {
            List {
                Section("1. Tune to your box") {
                    Text(model.status).font(.callout)
                    Button(model.busy ? "Calibrating..." : "Calibrate") { model.calibrate() }
                        .disabled(model.busy)
                    if model.calibrated { chart }
                    Toggle("Rhythm only (no pitch)", isOn: $model.rhythmOnly)
                }
                Section("2. Songs") {
                    ForEach(allSongs) { song in
                        Button(song.title) { model.play(song) }.disabled(model.busy)
                    }
                    if model.playing { Button("Stop", role: .destructive) { model.stop() } }
                }
            }
            .navigationTitle("Haptic Box")
        }
    }

    private var chart: some View {
        let top = max(model.results.map(\.score).max() ?? 1, 0.0001)
        return HStack(alignment: .bottom, spacing: 2) {
            ForEach(model.results) { r in
                VStack(spacing: 2) {
                    Rectangle().fill(r.rate >= model.lo && r.rate <= model.hi ? Color.green : Color.gray)
                        .frame(height: max(2, CGFloat(r.score / top) * 60))
                    Text("\(Int(r.rate))").font(.system(size: 7))
                }
            }
        }.frame(height: 76)
    }
}
