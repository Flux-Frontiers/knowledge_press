// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.

#if canImport(NativeForest)
    import GutenbergKGKit
    import NativeForest
    import SwiftUI

    /// What the native forest is, and what is in tonight's sky (About.tsx, NightSky.tsx).
    struct ForestAbout: View {
        let host: NativeForestHost
        /// Read once, as it opens.
        @State private var night: Tonight
        private let close: () -> Void

        init(host: NativeForestHost, drive: ForestDrive, close: @escaping () -> Void) {
            (self.host, self.close) = (host, close)
            _night = State(initialValue: drive.tonight())
        }

        var body: some View {
            ZStack {
                Color.black.opacity(0.4)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: close)
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("About The Forest").font(.title2).fontDesign(.serif)
                            Text(AppVersion.displayWithBuild).font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Close", systemImage: "xmark", action: close)
                            .labelStyle(.iconOnly).buttonStyle(.plain).focusable(false)
                    }
                    ScrollView { text.padding(.trailing, 12) }
                }
                .forestPanel(width: 640)
                .frame(maxHeight: 760)
                .padding(.vertical, 24)
                // A click on the page does not close it.
                .onTapGesture {}
                .accessibilityAddTraits(.isModal)
            }
        }

        var text: some View {
            VStack(alignment: .leading, spacing: 8) {
                Text(
                    "The Forest is a picture of a library. Each of its \(host.books) public-domain books is one tree, and the shape of the tree is the shape of the book: the trunk is the work, the limbs are its sections, the leaves are its passages. A long book stands taller, and a book with more chapters carries more limbs."
                )
                title("Tonight's sky")
                Grid(alignment: .topLeading, horizontalSpacing: 16, verticalSpacing: 8) {
                    row("The moon", TonightText.moon(night))
                    row("Meteors", TonightText.meteors(night))
                    row("Planets", TonightText.planets(night))
                    row("Pole star", TonightText.poleStar(latitude: host.place?.lat ?? 40))
                    row("Your sky", TonightText.place(latitude: host.place?.lat))
                }
                title("The sky")
                Text(
                    "The sky is real astronomy, placed for your time and place: the sun, the moon in its true phase, the stars of the Yale Bright Star Catalogue, the five naked-eye planets, and meteors at tonight's real rates, each shower in season falling from its radiant among the stars. Fog and cloud hide the lot. Pick a time of day in the menu, or Live for your own sky right now."
                )
                if !kinds.isEmpty {
                    title("A genre is a species")
                    Text(
                        "The books of a genre stand together in a grove, and each genre grows as a real tree, with its bark, leaf and growth habit. The groves ring the corpus redwood at the hub, one tree for the whole library with a limb reaching toward every book."
                    )
                    Grid(alignment: .topLeading, horizontalSpacing: 16, verticalSpacing: 4) {
                        ForEach(kinds, id: \.name) { row($0.name, $0.genres) }
                    }
                }
                title("How it was made")
                Text(
                    "The books come from Project Gutenberg, indexed by GutenbergKG. Each tree is grown in code, not drawn: its wood grows toward the passages it has to reach, and every limb is as thick as the wood it carries. The Forest is drawn with Metal. The astronomy is SunCalc's; the stars are the Yale Bright Star Catalogue (Hoffleit & Warren, 1991); the planets follow JPL's approximate Keplerian elements (Standish) with magnitudes from Mallama & Hilton (2018); the moon is NASA's Lunar Reconnaissance Orbiter color mosaic."
                )
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }

        /// Each kind of tree with the genres that grow as it, in the groves' order.
        private var kinds: [(name: String, genres: String)] {
            var kinds: [(name: String, genres: [String])] = []
            for grove in host.map?.groves ?? [] {
                guard let name = grove.tree?.common else { continue }
                if let i = kinds.firstIndex(where: { $0.name == name }) { kinds[i].genres.append(grove.label) } else { kinds.append((name, [grove.label])) }
            }
            return kinds.map { ($0.name, $0.genres.joined(separator: ", ")) }
        }

        private func title(_ text: String) -> some View {
            Text(text).font(.title3).fontDesign(.serif).padding(.top, 8).accessibilityAddTraits(.isHeader)
        }

        private func row(_ name: String, _ text: String) -> some View {
            GridRow {
                Text(name).fontWeight(.semibold).frame(width: 130, alignment: .leading)
                Text(text).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    /// Tonight's sky in the web forest's words (NightSky.tsx).
    enum TonightText {
        private static let points = ["north", "northeast", "east", "southeast", "south", "southwest", "west", "northwest"]

        /// :param azimuth: Radians from south, positive west.
        static func compass(_ azimuth: Double) -> String { points[(Int((azimuth * 4 / .pi).rounded()) + 12) % 8] }

        private static func date(_ t: Date) -> String { t.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) }
        private static func time(_ t: Date) -> String { t.formatted(date: .omitted, time: .shortened) }

        static func moon(_ n: Tonight) -> String {
            let light = n.fraction > 0.6 ? " Its light will wash out the fainter meteors." : n.fraction < 0.25 ? " A dark sky: good for meteors." : ""
            return "\(n.phase), \(Int((n.fraction * 100).rounded()))% lit.\(light) Full moon \(date(n.fullMoon)); new moon \(date(n.newMoon))."
        }

        static func meteors(_ n: Tonight) -> String {
            func peak(_ s: Tonight.Shower) -> String { date(n.now + s.days * 86400) }
            let on = n.active.map { s in
                "\(s.name): up to \(s.rate) an hour under a dark sky, \(abs(s.days) < 0.6 ? "peaking tonight" : s.days > 0 ? "peaking \(peak(s))" : "past their peak (\(peak(s)))")."
            }
            return (on.isEmpty ? ["No major shower is active; a few sporadic meteors an hour still fall."] : on).joined(separator: " ")
                + " Coming up: " + n.coming.map { "the \($0.name), peaking \(peak($0))" }.joined(separator: "; ")
                + ". Set the time of day to Night or Live to watch; real rates are slow."
        }

        static func planets(_ n: Tonight) -> String {
            let up = n.planets.map { "\($0.name) (magnitude \(String(format: "%.1f", $0.mag))): \(when($0, fromNow: n.fromNow))." }
            let hidden = n.hidden.isEmpty ? "" : " \(n.hidden.formatted(.list(type: .and).locale(Locale(identifier: "en_GB")))) \(n.hidden.count > 1 ? "are" : "is") too near the sun to see."
            return (up.isEmpty ? "No bright planet is up in tonight's dark sky." : up.joined(separator: " ")) + hidden
                + " In the forest they are steady points among the stars, a little larger than the brightest. North is the top of the map and the red point of the compass rose round the redwood."
        }

        private static func when(_ p: Tonight.Planet, fromNow: Bool) -> String {
            let high = "highest in the \(compass(p.peak.azimuth)) around \(time(p.peak.at))"
            return switch (p.atStart, p.atEnd) {
            case (true, true): "up all night, \(high)"
            case (true, false): "in the \(compass(p.first.azimuth)) \(fromNow ? "now" : "after dusk"), setting around \(time(p.last.at))"
            case (false, true): "rises around \(time(p.first.at)) in the \(compass(p.first.azimuth)), \(high)"
            case (false, false): "up from \(time(p.first.at)) to \(time(p.last.at)), \(high)"
            }
        }

        static func poleStar(latitude: Double) -> String {
            latitude > 0
                ? "Polaris stands due north, \(Int(latitude.rounded()))° up, at the height of your latitude. Face the compass rose's red point and tilt the view up to find it."
                : "From the southern hemisphere Polaris stays below the horizon."
        }

        /// :param latitude: Nil when the time zone stands in for the place.
        static func place(latitude: Double?) -> String {
            guard let latitude else {
                return "For your time zone, at latitude 40° N. For your own, allow Knowledge Press in \(settingsApp), under Privacy & Security, Location Services."
            }
            return "For your location, \(String(format: "%.1f", abs(latitude)))° \(latitude >= 0 ? "N" : "S"). Kept only on \(thisDevice), rounded to a tenth of a degree."
        }
    }
#endif
