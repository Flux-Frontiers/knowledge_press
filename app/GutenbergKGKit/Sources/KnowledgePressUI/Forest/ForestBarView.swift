// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The native forest's title, buttons and three-dot menu, laid out as the game's (HUD.tsx). Plain
// buttons throughout: a system menu would take the driving keys from the forest.

#if canImport(NativeForest)
    import GutenbergKGKit
    import NativeForest
    import SwiftUI

    /// The title at the top left; the buttons at the top right, and under them the open panel or
    /// the minimap. God's eye is already a map, and the timeline has the view to itself.
    struct ForestBar: View {
        let host: NativeForestHost
        let drive: ForestDrive
        @ObservedObject var settings: ForestSettingsModel
        @ObservedObject var picture: ForestQualityModel

        var body: some View {
            ZStack(alignment: .top) {
                if host.panel == .menu {
                    Color.clear.contentShape(Rectangle()).onTapGesture { host.panel = nil }.accessibilityHidden(true)
                }
                HStack(alignment: .top) {
                    if !host.clean { title }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 8) {
                        buttons
                        if !host.clean { under }
                    }
                }
                .padding(16)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }

        private var title: some View {
            let done = host.progress.quests.count, all = host.awards.quests.count
            return VStack(alignment: .leading, spacing: 3) {
                (Text("Knowledge Press - ") + Text("The Forest").italic()).font(.title3).fontDesign(.serif)
                Text(
                    "\(host.books) trees · \(settings.now.season.capitalized) · \(settings.clock.formatted(date: .omitted, time: .shortened))"
                        + (settings.touring ? " · ring" : "") + (done == all ? " · quests complete" : done > 0 ? " · \(done)/\(all) quests" : "")
                )
                .font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .forestPanel()
            .allowsHitTesting(false)
        }

        private var buttons: some View {
            HStack(spacing: 8) {
                button(host.clean ? "Show the buttons" : "Clean view: hide the buttons and the map", host.clean ? "eye" : "eye.slash") {
                    (host.panel, host.grove) = (nil, nil)
                    host.clean.toggle()
                    drive.takeKeys()
                }
                button("Screenshot", "camera") { host.screenshot() }
                button(keyHint("Next view · C"), "video") { drive.nextView() }
                if !host.clean {
                    button(keyHint("Home to the redwood · H"), "house") { host.goHome() }
                    if host.map != nil { browse }
                    button("Menu", "ellipsis", on: host.panel != nil) { host.panel = host.panel == nil ? .menu : nil }
                }
            }
        }

        private var browse: some View {
            Button { host.open(.books) } label: {
                HStack(spacing: 8) {
                    Image(systemName: "books.vertical").font(.system(size: 16))
                    Text("Browse")
                    Text("\(host.progress.library.count)").monospacedDigit().foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12)
                .barButton()
            }
            .buttonStyle(.plain)
            .focusable(false)
            .help(ForestKeys.browse)
            .accessibilityLabel("Browse: \(host.progress.library.count) books in the press")
        }

        private func button(_ label: String, _ icon: String, on: Bool = false, act: @escaping () -> Void) -> some View {
            Button(action: act) {
                Image(systemName: icon)
                    .font(.system(size: 16))
                    .frame(width: 44)
                    .barButton(on: on)
            }
            .buttonStyle(.plain)
            .focusable(false)
            .help(label)
            .accessibilityLabel(label)
        }

        @ViewBuilder private var under: some View {
            switch host.panel {
            case .menu: menu
            case .awards: AwardsPanel(host: host)
            case .settings: ForestSettingsPanel(host: host, model: settings) { host.panel = nil }
            case .picture: ForestQualityPanel(model: picture) { host.panel = nil }
            case nil: if let map = host.map, settings.now.minimap, !host.overhead, host.stop == nil { ForestMinimap(host: host, map: map) }
            }
        }

        private var menu: some View {
            VStack(alignment: .leading, spacing: 0) {
                if host.hasTimeline {
                    row(keyHint(host.stop == nil ? "Timeline · grow by date · T" : "Timeline · off · T"), "clock.arrow.circlepath") {
                        host.panel = nil
                        if host.stop == nil { host.openTimeline() } else { host.closeTimeline() }
                    }
                }
                // These step, and the menu stays.
                row("Time of day · \(settings.now.time)", "clock") { settings.now.time = next(settings.times, settings.now.time) }
                row("Season · \(settings.now.season)", "leaf") { settings.now.season = next(settings.seasons, settings.now.season) }
                if host.map != nil {
                    row("Minimap · \(settings.now.minimap ? "on" : "off")", "map") { settings.now.minimap.toggle() }
                }
                row("Silent mode · \(settings.now.silent ? "on" : "off")", settings.now.silent ? "bell.slash" : "bell") { settings.now.silent.toggle() }
                    .help("No cards that come up by themselves, no sounds and no voice")
                if host.hasMoots {
                    row(keyHint("Moots · M"), "bubble.left.and.bubble.right") {
                        host.panel = nil
                        host.openMoots()
                    }
                }
                row("Achievements", "medal") { host.panel = .awards }
                row("Settings", "slider.horizontal.3") { host.panel = .settings }
                row("Picture · \(picture.current?.name.lowercased() ?? "your own")", "sparkles") { host.panel = .picture }
                row(ForestKeys.row, ForestKeys.icon) {
                    host.panel = nil
                    host.help = .keys
                }
                row("About and tonight's sky", "moon.stars") {
                    host.panel = nil
                    host.help = .about
                }
                row("Exit to the start screen", "rectangle.portrait.and.arrow.right") { host.exit() }
            }
            .forestPanel(width: 240)
        }

        private func next(_ all: [String], _ now: String) -> String {
            all.isEmpty ? now : all[((all.firstIndex(of: now) ?? -1) + 1) % all.count]
        }

        private func row(_ label: String, _ icon: String, act: @escaping () -> Void) -> some View {
            Button(action: act) {
                HStack(spacing: 10) {
                    Image(systemName: icon).foregroundStyle(.secondary).frame(width: 20)
                    Text(label).lineLimit(1)
                    Spacer(minLength: 0)
                }
                .frame(height: 34)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusable(false)
        }
    }

    extension View {
        fileprivate func barButton(on: Bool = false) -> some View {
            frame(height: 44)
                .background(on ? Color.accentColor : Color(red: 0.10, green: 0.125, blue: 0.19).opacity(0.94), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(.white.opacity(0.15)))
                .contentShape(Rectangle())
        }
    }

    /// The search, or the timeline's bar, at the bottom center, and the tour's button at the right.
    /// Where a card would reach the search, the search goes to the right, under the button.
    struct ForestFoot: View {
        let host: NativeForestHost
        let drive: ForestDrive
        @ObservedObject var settings: ForestSettingsModel
        /// A book's card, 500 points, beside the timeline's bar, 360, in the center.
        private static let wide: CGFloat = 1410

        var body: some View {
            GeometryReader { space in
                let wide = space.size.width >= Self.wide
                VStack(alignment: .trailing, spacing: 8) {
                    // A small window has no room for it between a list and a panel.
                    if !wide, host.panel == nil, host.grove == nil, !host.searching { tour }
                    Group {
                        if let stop = host.stop { ForestTimelineBar(host: host, drive: drive, at: stop) } else { ForestSearch(host: host, drive: drive) }
                    }
                    .frame(maxWidth: wide ? .infinity : nil)
                }
                .padding(16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .overlay(alignment: .bottomTrailing) { if wide { tour.padding(16) } }
            }
        }

        @ViewBuilder private var tour: some View {
            if !host.clean {
                Button { drive.toggleTour() } label: {
                    Label(keyHint(settings.touring ? "End the tour · Q" : "Guided tour · Q"), systemImage: "point.topleft.down.to.point.bottomright.curvepath")
                        .forestPanel()
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusable(false)
            }
        }
    }
#endif
