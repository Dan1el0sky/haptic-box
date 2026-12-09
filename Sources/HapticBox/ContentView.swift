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
                    if !shown.isEmpty { chart }
                    Picker("Style", selection: $model.style) {
                        ForEach(Style.allCases) { Text($0.rawValue).tag($0) }
                    }
                }
                Section("2. Songs") {
                    ForEach(allSongs) { song in
                        Button(song.title) { model.play(song) }.disabled(model.busy)
                    }
                    if model.playing { Button("Stop", role: .destructive) { model.stop() } }
                }
                if let url = model.lastExport {
                    Section("3. Share with Claude") {
                        Button("Share last recording (zip)") { model.shareItem = ShareItem(url: url) }
                    }
                }
            }
            .navigationTitle("Haptic Box")
            .sheet(item: $model.shareItem) { ShareSheet(url: $0.url) }
        }
    }

    private var shown: [TestResult] { model.results.filter { $0.style == model.style } }

    private var chart: some View {
        let top = max(shown.map(\.score).max() ?? 1, 0.0001)
        return HStack(alignment: .bottom, spacing: 2) {
            ForEach(shown) { r in
                VStack(spacing: 2) {
                    Rectangle()
                        .fill(model.style != .steady && r.param >= model.lo && r.param <= model.hi ? Color.green : Color.gray)
                        .frame(height: max(2, CGFloat(r.score / top) * 60))
                    Text(model.style == .steady ? "\(Int(r.param * 100))" : "\(Int(r.param))").font(.system(size: 7))
                }
            }
        }.frame(height: 76)
    }
}
