import SwiftUI

@main
struct HapticBoxApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}

// MARK: - Screen

struct ContentView: View {
    @StateObject private var model = Model()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header
                tuneCard
                songsCard
                if let url = model.lastExport { shareCard(url) }
            }
            .padding(.horizontal, 24)
            .padding(.top, 24)
            .padding(.bottom, 48)
        }
        .background(Theme.bg.ignoresSafeArea())
        .sheet(item: $model.shareItem) { ShareSheet(url: $0.url) }
        .animation(Theme.ease, value: model.noteStrip.count)
        .animation(Theme.ease, value: model.results.count)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Haptic Box")
                .font(.system(size: 28, weight: .medium))
                .foregroundStyle(Theme.text)
            HStack(alignment: .top, spacing: 8) {
                LiveDot(live: model.busy || model.playing).padding(.top, 6)
                Text(model.status)
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: Tune

    private var curvePts: [(hz: Double, score: Float)] {
        model.results.filter { $0.style == .steady }
            .compactMap { r in r.pitch.map { (hz: $0, score: r.score) } }
            .sorted { $0.hz < $1.hz }
    }

    private var tuneCard: some View {
        let pts = curvePts
        return Card("Tune") {
            if pts.count > 1, let lo = pts.first?.hz, let hi = pts.last?.hz {
                VStack(spacing: 8) {
                    PitchChart(pts: pts, goodHz: model.goodHz).frame(height: 120)
                    HStack {
                        Text("\(Int(lo)) Hz"); Spacer(); Text("\(Int(hi)) Hz")
                    }
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(Theme.muted)
                }
                HStack(alignment: .top, spacing: 24) {
                    Stat(label: "Range", value: "\(Int(lo))–\(Int(hi)) Hz")
                    Stat(label: "Clean above", value: "\(Int(model.goodHz)) Hz", accent: true)
                }
            }
            Button(model.busy ? "Calibrating" : "Calibrate") { model.calibrate() }
                .buttonStyle(PrimaryButton())
                .disabled(model.busy)
            styleMenu
        }
    }

    private var styleMenu: some View {
        Menu {
            Picker("Style", selection: $model.style) {
                ForEach(Style.allCases) { Text($0.rawValue).tag($0) }
            }
        } label: {
            HStack(spacing: 8) {
                Text("Style").foregroundStyle(Theme.text2)
                Spacer()
                Text(model.style.rawValue).foregroundStyle(Theme.text)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.muted)
            }
            .font(.system(size: 14))
            .padding(.horizontal, 12)
            .frame(height: 44)
            .background(Theme.raised, in: RoundedRectangle(cornerRadius: 10))
        }
    }

    // MARK: Songs

    private var songsCard: some View {
        Card("Songs") {
            if !model.noteStrip.isEmpty { nowPlaying }
            VStack(spacing: 0) {
                ForEach(Array(allSongs.enumerated()), id: \.element.id) { i, song in
                    if i > 0 { Rectangle().fill(Theme.hairline).frame(height: 1) }
                    songRow(song)
                }
            }
        }
    }

    private var nowPlaying: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(model.nowTitle ?? "")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Theme.text)
                Spacer()
                Legend()
            }
            NoteStrip(notes: model.noteStrip, current: model.currentNote)
                .frame(height: 64)
        }
        .padding(16)
        .background(Theme.raised, in: RoundedRectangle(cornerRadius: 12))
    }

    private func songRow(_ song: Song) -> some View {
        let active = model.nowTitle == song.title
        return Button {
            active ? model.stop() : model.play(song)
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title)
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.text)
                    Text(song.meta)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
                Image(systemName: active ? "stop.fill" : "play.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(active ? Theme.accent : Theme.text2)
                    .frame(width: 24)
            }
            .frame(height: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .disabled(model.busy)
    }

    // MARK: Share

    private func shareCard(_ url: URL) -> some View {
        Card("Share") {
            Button { model.shareItem = ShareItem(url: url) } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Last recording").font(.system(size: 15)).foregroundStyle(Theme.text)
                        Text("recording.wav and labels.json")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(Theme.muted)
                    }
                    Spacer()
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.text2)
                        .frame(width: 24)
                }
                .frame(height: 48)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
        }
    }
}

// MARK: - Pieces

private extension Song {
    var meta: String {
        let secs = Int((notes.reduce(0) { $0 + $1.beats } * 60 / bpm).rounded())
        return "\(notes.count) notes · \(secs / 60):" + String(format: "%02d", secs % 60)
    }
}

struct Card<Content: View>: View {
    let title: String
    let content: Content
    init(_ title: String, @ViewBuilder content: () -> Content) { self.title = title; self.content = content() }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title).font(.system(size: 13)).foregroundStyle(Theme.text2)
            content
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.hairline, lineWidth: 1))
    }
}

struct Stat: View {
    let label: String
    let value: String
    var accent = false
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.system(size: 12)).foregroundStyle(Theme.muted)
            Text(value)
                .font(.system(size: 20, weight: .medium, design: .monospaced))
                .foregroundStyle(accent ? Theme.accent : Theme.text)
        }
    }
}

/// Pulses only while the phone is actually vibrating or listening.
struct LiveDot: View {
    let live: Bool
    @State private var on = false
    var body: some View {
        Circle()
            .fill(live ? Theme.accent : Theme.muted)
            .frame(width: 8, height: 8)
            .opacity(live && !on ? 0.35 : 1)
            .animation(live ? .easeInOut(duration: 0.6).repeatForever(autoreverses: true) : Theme.ease, value: on)
            .onChange(of: live) { _, isLive in on = isLive }
    }
}

struct Legend: View {
    var body: some View {
        HStack(spacing: 12) {
            item(solid: true, "buzz")
            item(solid: false, "pulse")
        }
        .font(.system(size: 12, design: .monospaced))
        .foregroundStyle(Theme.muted)
    }
    private func item(solid: Bool, _ text: String) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 2)
                .strokeBorder(Theme.text2, lineWidth: 1.5)
                .background(RoundedRectangle(cornerRadius: 2).fill(solid ? Theme.text2 : .clear))
                .frame(width: 12, height: 8)
            Text(text)
        }
    }
}

struct PrimaryButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .medium))
            .foregroundStyle(Theme.bg)
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(Theme.text, in: RoundedRectangle(cornerRadius: 10))
            .opacity(enabled ? 1 : 0.5)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.15), value: configuration.isPressed)
    }
}

struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1)
            .animation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.15), value: configuration.isPressed)
    }
}

// MARK: - Drawn moments

/// Measured pitch against loudness. The clean range is drawn in the accent, the rest stays neutral.
struct PitchChart: View {
    let pts: [(hz: Double, score: Float)]
    let goodHz: Double

    var body: some View {
        Canvas { ctx, size in
            guard pts.count > 1, let lo = pts.first?.hz, let hi = pts.last?.hz, hi > lo else { return }
            let top = max(Double(pts.map(\.score).max() ?? 1), 1e-6)
            let pad: CGFloat = 6

            for i in 1...3 {
                let y = size.height * CGFloat(i) / 4
                var grid = Path(); grid.move(to: CGPoint(x: 0, y: y)); grid.addLine(to: CGPoint(x: size.width, y: y))
                ctx.stroke(grid, with: .color(Theme.hairline), lineWidth: 1)
            }

            func point(_ p: (hz: Double, score: Float)) -> CGPoint {
                CGPoint(x: pad + CGFloat((p.hz - lo) / (hi - lo)) * (size.width - 2 * pad),
                        y: size.height - pad - CGFloat(Double(p.score) / top) * (size.height - 2 * pad))
            }

            for i in 1..<pts.count {
                let clean = pts[i - 1].hz >= goodHz
                var seg = Path(); seg.move(to: point(pts[i - 1])); seg.addLine(to: point(pts[i]))
                ctx.stroke(seg, with: .color(clean ? Theme.accent : Theme.text2),
                           style: StrokeStyle(lineWidth: 2, lineCap: .round))
            }
            for p in pts {
                let c = point(p)
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - 3, y: c.y - 3, width: 6, height: 6)),
                         with: .color(p.hz >= goodHz ? Theme.accent : Theme.text2))
            }
        }
    }
}

/// One bar per note: length is duration, height is pitch. Solid is buzz, hollow is pulse.
struct NoteStrip: View {
    let notes: [NoteViz]
    let current: Int

    var body: some View {
        Canvas { ctx, size in
            guard let lo = notes.map(\.midi).min(), let hi = notes.map(\.midi).max() else { return }
            let total = notes.reduce(0.0) { $0 + $1.beats }
            let barH: CGFloat = 8
            var x: CGFloat = 0
            for (i, n) in notes.enumerated() {
                let w = CGFloat(n.beats / total) * size.width
                let frac = hi == lo ? 0.5 : CGFloat(n.midi - lo) / CGFloat(hi - lo)
                let rect = CGRect(x: x, y: (size.height - barH) * (1 - frac), width: max(w - 2, 3), height: barH)
                let path = Path(roundedRect: rect, cornerRadius: 2)
                let color = i == current ? Theme.accent : Theme.text2.opacity(0.55)
                if n.kind == .steady {
                    ctx.fill(path, with: .color(color))
                } else {
                    ctx.stroke(path.strokedPath(StrokeStyle(lineWidth: 1.5)), with: .color(color))
                }
                x += w
            }
        }
    }
}
