// The movie maker's window: the view with its timeline under it, and the map with the settings under it.

import NativeForest
import SwiftUI
import simd

struct CinemaView: View {
    @ObservedObject var cinema: Cinema

    var body: some View {
        HSplitView {
            VSplitView {
                VStack(spacing: 0) {
                    Drawing { cinema.view }
                        .aspectRatio(CGFloat(cinema.shot.output.width) / CGFloat(cinema.shot.output.height), contentMode: .fit)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(.black)
                    Transport(cinema: cinema, playhead: cinema.playhead)
                }
                .frame(minHeight: 320, maxHeight: .infinity)
                .layoutPriority(1)
                Drawing { CinemaTimeline(cinema) }.frame(minHeight: 90, idealHeight: 150, maxHeight: 260)
            }
            .frame(minWidth: 560, maxWidth: .infinity, maxHeight: .infinity)
            .layoutPriority(1)
            VSplitView {
                Drawing { CinemaMap(cinema) }.frame(minHeight: 240, idealHeight: 460)
                Settings(cinema: cinema).frame(minHeight: 240, maxHeight: .infinity)
            }
            .frame(minWidth: 400, idealWidth: 480, maxWidth: 700, maxHeight: .infinity)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

/// Play, the time, and how the film is coming along.
private struct Transport: View {
    @ObservedObject var cinema: Cinema
    @ObservedObject var playhead: Playhead

    var body: some View {
        HStack(spacing: 12) {
            if let f = cinema.filming {
                ProgressView(value: Double(f.done), total: Double(f.frames)).frame(maxWidth: 360)
                Text("Frame \(f.done) of \(f.frames)\(left(f))").monospacedDigit().lineLimit(1)
                Spacer()
                Button("Stop", role: .cancel) { cinema.stopFilming() }.disabled(f.cancelled)
            } else {
                Button { cinema.seek(0) } label: { Image(systemName: "backward.end.fill") }.help("Back to the start")
                Button { cinema.togglePlay() } label: { Image(systemName: cinema.playing ? "pause.fill" : "play.fill").frame(width: 14) }
                    .help("Play the path (P)").disabled(cinema.shot.points.isEmpty)
                Text(String(format: "%.2f of %.1f s", playhead.time, cinema.shot.duration)).monospacedDigit()
                Text(cinema.onPath ? "On the path" : "Flying free: W A S D, E and Q, drag to look").foregroundStyle(.secondary).lineLimit(1)
                Spacer()
                Button(cinema.addTitle(at: playhead.time)) { cinema.addView() }
                    .help("Puts the view's place, height, direction and field of view into the path at the playhead (Return)")
                if let last = cinema.lastFilm {
                    Button("Open Movie") { NSWorkspace.shared.open(last) }.help(last.path)
                    Button { NSWorkspace.shared.activateFileViewerSelecting([last]) } label: { Image(systemName: "folder") }.help("Show the movie in the Finder")
                }
                Button("Film…") { cinema.film() }.buttonStyle(.borderedProminent).disabled(cinema.shot.points.isEmpty)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
    }

    private func left(_ f: Cinema.Filming) -> String {
        guard f.done > 2 else { return "" }
        let s = Int(Date().timeIntervalSince(f.start) / Double(f.done) * Double(f.frames - f.done))
        return s >= 90 ? ", \((s + 30) / 60) minutes left" : ", \(s) seconds left"
    }
}

private struct Settings: View {
    @ObservedObject var cinema: Cinema
    private enum Tab: String, CaseIterable { case path = "Path", forest = "Forest", movie = "Movie" }
    @State private var tab = Tab.path

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $tab) { ForEach(Tab.allCases, id: \.self) { Text($0.rawValue) } }
                .pickerStyle(.segmented).labelsHidden().padding(10)
            Form {
                switch tab {
                case .path: PathTab(cinema: cinema)
                case .forest: ForestTab(cinema: cinema)
                case .movie: MovieTab(cinema: cinema)
                }
            }
            .formStyle(.grouped)
        }
        .disabled(cinema.filming != nil)
    }
}

/// A slider with its value in words beside it.
private struct Dial: View {
    let name: String
    @Binding var value: Float
    let range: ClosedRange<Float>
    /// Even steps of the value's root, or its logarithm, where small values matter more.
    var curve = Curve.even
    let words: (Float) -> String
    enum Curve { case even, root, log }

    init(_ name: String, _ value: Binding<Float>, _ range: ClosedRange<Float>, _ curve: Curve = .even, words: @escaping (Float) -> String) {
        (self.name, _value, self.range, self.curve, self.words) = (name, value, range, curve, words)
    }

    private func to(_ v: Float) -> Float { curve == .even ? v : curve == .root ? sqrtf(max(0, v)) : logf(v) }
    private func from(_ v: Float) -> Float { curve == .even ? v : curve == .root ? v * v : expf(v) }

    var body: some View {
        LabeledContent(name) {
            HStack {
                Slider(value: Binding(get: { to(min(range.upperBound, max(range.lowerBound, value))) }, set: { value = from($0) }), in: to(range.lowerBound)...to(range.upperBound))
                Text(words(value)).monospacedDigit().frame(width: 74, alignment: .trailing)
            }
        }
    }
}

private struct PathTab: View {
    @ObservedObject var cinema: Cinema

    var body: some View {
        Section {
            Menu("Ready-made Path") {
                ForEach(cinema.places.paths, id: \.name) { p in
                    Button(p.name) { p.make(&cinema.shot); cinema.picked = nil; cinema.seek(0) }
                }
                Divider()
                Button("Stay Where the View Is") { cinema.stay() }
            }
            Dial("Length", $cinema.shot.duration, 1...180, .log) { String(format: "%.1f s", $0) }
            Toggle("Loop: fly on from the last point to the first", isOn: $cinema.shot.loop)
            if !cinema.shot.loop { Dial("Ease in and out", $cinema.shot.ease, 0...10, .root) { String(format: "%.1f s", $0) } }
            Dial("Looks ahead", $cinema.shot.lead, 1...60, .log) { String(format: "%.0f m", $0) }
            LabeledContent("All \(cinema.shot.points.count) points") {
                Button("Turn Around") { cinema.shot.reverse(); cinema.picked = nil }
                Button("Remove All") { cinema.shot.points = [] }
            }
            .disabled(cinema.shot.points.isEmpty)
        } footer: {
            if let f = cinema.flight, f.length > 0.1 {
                Text(String(format: "%.0f m, %.1f m a second on average", f.length, f.length / cinema.shot.duration)).foregroundStyle(.secondary)
            }
        }
        if let i = cinema.picked, cinema.shot.points.indices.contains(i) {
            PointSection(cinema: cinema, index: i, point: Binding(
                // The last look at a point just removed finds it gone.
                get: { cinema.shot.points.indices.contains(i) ? cinema.shot.points[i] : Shot.Point() },
                set: { if cinema.shot.points.indices.contains(i) { cinema.shot.points[i] = $0 } }))
        } else {
            Text("Pick a point on the map to set its height, where it looks and its speed.").foregroundStyle(.secondary)
        }
    }
}

private struct PointSection: View {
    @ObservedObject var cinema: Cinema
    let index: Int
    @Binding var point: Shot.Point

    var body: some View {
        Section("Point \(index + 1)") {
            Dial("Height", $point.at.y, FlyCamera.minHeight...200, .root) { String(format: "%.1f m", $0) }
            Picker("Looks", selection: Binding(get: { point.look }, set: look)) {
                Text("Along the path").tag(Shot.Point.Look.along)
                Text("At a target").tag(Shot.Point.Look.target)
                Text("One way").tag(Shot.Point.Look.free)
            }
            if point.look == .target {
                Menu("Target") { ForEach(cinema.places.sights, id: \.self) { s in Button(s.name) { point.target = s.at } } }
                Dial("Target height", $point.target.y, 0...100, .root) { String(format: "%.1f m", $0) }
            }
            if point.look == .free {
                Dial("Pan", Binding(get: { remainderf(-point.yaw * 180 / .pi, 360) }, set: { point.yaw = -$0 * .pi / 180 }), -180...180) { String(format: "%.0f°", $0) }
                Dial("Tilt", Binding(get: { point.pitch * 180 / .pi }, set: { point.pitch = $0 * .pi / 180 }), -85...85) { String(format: "%.0f°", $0) }
            }
            Dial("Field of view", $point.fov, 15...100) { String(format: "%.0f°", $0) }
            if cinema.shot.hasTime(index), let f = cinema.flight, index < f.passes.count {
                let pass = f.passes[index]
                LabeledContent("Passed at") {
                    Text(String(format: "%.2f s", pass)).monospacedDigit()
                    Toggle("Hold this time", isOn: Binding(get: { point.when != nil }, set: { point.when = $0 ? pass / cinema.shot.duration : nil })).toggleStyle(.checkbox)
                }
            }
            Dial("Speed here", $point.speed, 0.2...5, .log) { String(format: "%.2f x", $0) }
            HStack {
                Button("Go There") { if let f = cinema.flight, index < f.passes.count { cinema.seek(f.passes[index]) } }
                Button("Set from View") {
                    let v = cinema.viewPoint()
                    (point.at, point.look, point.target, point.yaw, point.pitch, point.fov) = (v.at, v.look, v.target, v.yaw, v.pitch, v.fov)
                }
                .help("Moves the point to where the view is, looking the way it looks")
                Button("Look Like This Everywhere") {
                    let p = point
                    for i in cinema.shot.points.indices {
                        (cinema.shot.points[i].look, cinema.shot.points[i].target, cinema.shot.points[i].yaw, cinema.shot.points[i].pitch, cinema.shot.points[i].fov) = (p.look, p.target, p.yaw, p.pitch, p.fov)
                    }
                }
                Button("Remove", role: .destructive) { cinema.removePicked() }
            }
            .controlSize(.small)
        }
    }

    /// One way starts as the way it looks now.
    private func look(_ l: Shot.Point.Look) {
        if l == .free, point.look != .free, let f = cinema.flight, index < f.passes.count {
            let c = f.pose(f.passes[index])
            (point.yaw, point.pitch) = (c.yaw, c.pitch)
        }
        point.look = l
    }
}

private struct ForestTab: View {
    @ObservedObject var cinema: Cinema
    private let weathers = [("clear", "Clear"), ("scattered", "Partly cloudy"), ("clouds", "Overcast"), ("mist", "Mist"), ("fog", "Fog"), ("soup", "Dense fog"), ("rain", "Rain"), ("snow", "Snow")]
    private let lapses: [(String, SkyTime, SkyTime)] = [("Dawn to Dusk", .dawn, .dusk), ("Dusk to Night", .dusk, .night), ("Night to Day", .night, .noon), ("Dusk to Dawn", .dusk, .dawn), ("A Whole Day", .dawn, .dawn)]
    private let meteors: [(String?, String)] = [(nil, "Real rates"), ("10", "10 times as many"), ("100", "100 times as many"), ("1000", "A storm")]

    var body: some View {
        Section("Light") {
            LabeledContent("Time of day") {
                HStack(spacing: 4) {
                    ForEach(SkyTime.allCases.filter { $0 != .live }, id: \.self) { t in
                        Button(t.rawValue.capitalized) { cinema.shot.set(t, on: cinema.shot.sky.moment) }
                    }
                }
                .controlSize(.small)
            }
            DatePicker(cinema.shot.sky.until == nil ? "Date and time" : "From", selection: $cinema.shot.sky.moment)
            Toggle("Time-lapse", isOn: Binding(get: { cinema.shot.sky.until != nil }, set: { cinema.shot.sky.until = $0 ? cinema.shot.sky.moment.addingTimeInterval(6 * 3600) : nil }))
            if let until = cinema.shot.sky.until {
                DatePicker("To", selection: Binding(get: { until }, set: { cinema.shot.sky.until = $0 }))
                Menu("Ready-made Times") { ForEach(lapses, id: \.0) { l in Button(l.0) { cinema.shot.lapse(from: l.1, to: l.2) } } }
                Dial("Movie length", $cinema.shot.duration, 1...180, .log) { String(format: "%.1f s", $0) }
                LabeledContent("Each second shows", value: pace(cinema.shot.rate))
                Button("Film It from Where the View Is") { cinema.stay() }.help("Replaces the path with one point here: the camera stands still while the light changes")
            }
            Toggle("Set the brightness", isOn: Binding(get: { cinema.shot.exposure != nil }, set: { cinema.shot.exposure = $0 ? 1 : nil }))
            if cinema.shot.exposure != nil {
                Dial("Brightness", Binding(get: { cinema.shot.exposure ?? 1 }, set: { cinema.shot.exposure = $0 }), 0.25...4, .log) { String(format: "%.2f x", $0) }
            }
            choice("Meteors", $cinema.shot.meteors, meteors)
            Toggle("Holiday lights on the trees after dark", isOn: $cinema.shot.lights)
        }
        Section("Wind and weather") {
            // At the bottom of the dial there is none.
            Dial("Wind", Binding(get: { cinema.shot.wind ? cinema.shot.windStrength : 0 }, set: { v in
                cinema.shot.wind = v >= 0.05
                if v >= 0.05 { cinema.shot.windStrength = v }
            }), 0...4, .root) { $0 < 0.05 ? "None" : $0 < 0.4 ? "Light air" : $0 < 1 ? "Breeze" : $0 < 2 ? "Strong" : "Gale" }
            Picker("Season", selection: $cinema.shot.season) { ForEach(cinema.renderer.export.looks.map(\.name), id: \.self) { Text($0.capitalized) } }
            Picker("Sky", selection: $cinema.shot.weather) { ForEach(weathers, id: \.0) { Text($0.1) } }
            Dial("Haze", $cinema.shot.fog, 0...0.08, .root) { $0 < 1e-4 ? "None" : String(format: "%.3f", $0) }
        }
        if cinema.renderer.hasFlyover {
            Section("The Cyberwing") {
                // On, the first flight crosses two seconds in; Next Flight moves on to the one after, Next Landing to the next that lands.
                Toggle("Flies over", isOn: Binding(get: { cinema.shot.flyover != nil }, set: {
                    cinema.shot.flyover = $0 ? cinema.renderer.flyoverStart(after: 0).map { $0 - 2 } : nil
                }))
                if let at = cinema.shot.flyover {
                    LabeledContent("Its flight") {
                        HStack {
                            Button("Next Flight") { cinema.shot.flyover = cinema.renderer.flyoverStart(after: at + 2).map { $0 - 2 } ?? at }
                            Button("Next Landing") { cinema.shot.flyover = cinema.renderer.flyoverStart(after: at + 2, landing: true).map { $0 - 2 } ?? at }
                        }
                    }
                    .help("A pass crosses on its own line and height in about 26 seconds; a landing sets down on the landing field and leaves a crate, in 57")
                }
            }
        }
        Section("Picture") {
            Picker("Level", selection: $cinema.shot.quality) { ForEach(cinema.renderer.qualities) { Text("\($0.name): \($0.detail)").tag($0.rawValue) } }
        }
    }
}

/// The sky's time that passes in a second of the movie, in words.
private func pace(_ rate: Double) -> String {
    let s = abs(rate)
    let words = s < 90 ? String(format: "%.0f seconds", s) : s < 5400 ? String(format: "%.0f minutes", s / 60) : String(format: "%.1f hours", s / 3600)
    return rate < 0 ? words + ", backward" : words
}

/// A menu of named values, with the file's own when it is none of them.
private func choice<T: Hashable>(_ name: String, _ value: Binding<T>, _ all: [(T, String)]) -> some View {
    Picker(name, selection: value) {
        ForEach(all, id: \.0) { Text($0.1).tag($0.0) }
        if !all.contains(where: { $0.0 == value.wrappedValue }) { Text("As in the file").tag(value.wrappedValue) }
    }
}

private struct MovieTab: View {
    @ObservedObject var cinema: Cinema
    private struct Size: Hashable { let w: Int, h: Int }
    private let sizes: [(Size, String)] = [
        (Size(w: 1280, h: 720), "720p"), (Size(w: 1920, h: 1080), "1080p"), (Size(w: 2560, h: 1440), "1440p"), (Size(w: 3840, h: 2160), "4K"),
        (Size(w: 3840, h: 1608), "4K wide screen, 2.39 to 1"), (Size(w: 1080, h: 1920), "Upright, 1080 x 1920"), (Size(w: 1080, h: 1080), "Square, 1080"),
    ]
    private struct Finish: Hashable { let samples: Int, everyLeaf: Bool, wholeLeaves: Bool }
    private let finishes: [(Finish, String)] = [
        (Finish(samples: 4, everyLeaf: false, wholeLeaves: false), "Draft: thinned leaves, 4 samples"), (Finish(samples: 16, everyLeaf: true, wholeLeaves: false), "Good: every leaf, 16 samples"),
        (Finish(samples: 64, everyLeaf: true, wholeLeaves: true), "Finest: 64 samples, whole leaf outlines"),
    ]

    var body: some View {
        Section {
            choice("Size", Binding(get: { Size(w: cinema.shot.output.width, h: cinema.shot.output.height) }, set: { (cinema.shot.output.width, cinema.shot.output.height) = ($0.w, $0.h) }), sizes)
            choice("Frames a second", $cinema.shot.output.fps, [24, 25, 30, 50, 60].map { ($0, "\($0)") })
            choice("Finish", Binding(get: { Finish(samples: cinema.shot.output.samples, everyLeaf: cinema.shot.output.everyLeaf, wholeLeaves: cinema.shot.output.wholeLeaves) },
                                     set: { (cinema.shot.output.samples, cinema.shot.output.everyLeaf, cinema.shot.output.wholeLeaves) = ($0.samples, $0.everyLeaf, $0.wholeLeaves) }), finishes)
            Toggle("Motion blur", isOn: Binding(get: { cinema.shot.output.shutter > 0 }, set: { cinema.shot.output.shutter = $0 ? 0.5 : 0 }))
            if cinema.shot.output.shutter > 0 { Dial("Shutter", $cinema.shot.output.shutter, 0.05...1) { String(format: "%.0f°", $0 * 360) } }
        } footer: {
            Text("Each frame averages that many full-size pictures, so a movie takes much longer than it plays. A film camera's shutter is 180°.").foregroundStyle(.secondary)
        }
        Section {
            Picker("Format", selection: $cinema.shot.output.codec) {
                Text("HEVC (H.265)").tag(Shot.Codec.hevc)
                Text("H.264, plays anywhere").tag(Shot.Codec.h264)
            }
            Dial("Data rate", Binding(get: { Float(cinema.shot.output.megabits) }, set: { cinema.shot.output.megabits = Double($0.rounded()) }), 5...200, .log) { String(format: "%.0f Mb/s", $0) }
        } footer: {
            Text(String(format: "%d frames, at most about %.0f MB", cinema.shot.frames, Double(cinema.shot.duration) * cinema.shot.output.megabits / 8)).foregroundStyle(.secondary)
        }
    }
}
