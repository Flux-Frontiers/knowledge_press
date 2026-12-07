// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.

#if os(macOS)
    import GutenbergKGKit
    import SwiftUI

    /// The two trees' colors: their bubbles, their names and their ring in the forest (moots.ts).
    enum MootColor {
        static let hex = ["#9fd38a", "#e39ad9"]
        static let all = [Color(red: 0.624, green: 0.827, blue: 0.541), Color(red: 0.890, green: 0.604, blue: 0.851)]
    }

    /// The saved moots; picking one plays it.
    struct MootList: View {
        let host: NativeForestHost

        var body: some View {
            MootFrame(close: host.closeMoots) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("BOOKS THAT TALK TO EACH OTHER").font(.caption).foregroundStyle(.secondary)
                        Text("Moots").font(.largeTitle).fontDesign(.serif)
                    }
                    Spacer()
                    MootClose(label: "Close the moots", close: host.closeMoots)
                }
                ForEach(host.moots) { moot in
                    Button { host.play(moot) } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(moot.title).font(.title3).fontDesign(.serif).multilineTextAlignment(.leading)
                            Text("\(moot.date) · \(moot.turns) turns").font(.caption).monospacedDigit().foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).focusable(false)
                }
                if let problem = host.mootProblem { Text(problem).foregroundStyle(.secondary) }
            }
        }
    }

    /// A moot playing: a bubble a turn, the first tree's on the left and the second's on the right.
    struct MootView: View {
        let host: NativeForestHost
        let player: MootPlayer

        private var moot: Moot { player.moot }
        private var names: [String] { moot.trees.map(\.title) }

        var body: some View {
            MootFrame(close: host.closeMoots) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("A moot\(moot.topic.map { " on \($0)" } ?? "")".uppercased()).font(.caption).foregroundStyle(.secondary)
                        Text("\(name(0)) and \(name(1))").font(.title).fontDesign(.serif)
                        Text([moot.date, moot.model].filter { !$0.isEmpty }.joined(separator: " · ")).font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer()
                    MootClose(label: "Close the moot", close: host.closeMoots)
                }
                ScrollViewReader { scroll in
                    ScrollView {
                        VStack(spacing: 14) {
                            ForEach(moot.turns.prefix(player.shown), id: \.turn) { turn in
                                Bubble(turn: turn, names: names, speaking: player.playing && turn == player.current).id(turn.turn)
                            }
                        }
                        .padding(6)
                    }
                    .onChange(of: player.shown) {
                        withAnimation { scroll.scrollTo(player.current?.turn, anchor: .bottom) }
                    }
                }
                HStack(spacing: 16) {
                    Button(
                        player.playing ? "Pause" : player.over ? "Play again" : "Play",
                        systemImage: player.playing ? "pause.fill" : "play.fill", action: player.toggle)
                    Button(
                        player.aloud ? "Stop reading moots aloud" : "Read moots aloud",
                        systemImage: player.aloud ? "speaker.wave.2" : "speaker.slash", action: player.toggleAloud
                    )
                    .labelStyle(.iconOnly)
                    .help(player.aloud ? "Stop reading moots aloud" : "Read moots aloud")
                    Spacer()
                    Text("Turn \(player.shown) of \(moot.turns.count)").font(.caption).monospacedDigit().foregroundStyle(.secondary)
                    Spacer()
                    Button("Next", systemImage: "chevron.right", action: player.next)
                        .disabled(player.shown >= moot.turns.count)
                }
                .buttonStyle(.borderless).focusable(false)
            }
        }

        private func name(_ side: Int) -> Text { Text(names[side]).italic().foregroundStyle(MootColor.all[side]) }
    }

    private struct Bubble: View {
        let turn: Moot.Turn
        let names: [String]
        let speaking: Bool

        private var color: Color { MootColor.all[turn.speaker] }
        private var side: HorizontalAlignment { turn.speaker == 0 ? .leading : .trailing }

        private var text: AttributedString {
            Moot.mark(turn.text, names: names).reduce(into: AttributedString()) { all, span in
                var s = AttributedString(span.text)
                switch span.kind {
                case .plain: break
                case .name(let side):
                    s.foregroundColor = MootColor.all[side]
                    s.inlinePresentationIntent = [.stronglyEmphasized, .emphasized]
                case .quote: s.inlinePresentationIntent = .stronglyEmphasized
                case .tag:
                    s.foregroundColor = .secondary
                    s.font = .caption
                }
                all += s
            }
        }

        var body: some View {
            VStack(alignment: side, spacing: 4) {
                VStack(alignment: side, spacing: 4) {
                    Text("[\(turn.turn)] \(names[turn.speaker])").font(.title3.weight(.semibold)).italic().foregroundStyle(color)
                    Text(text).font(.title3).lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .fontDesign(.serif)
                .padding(12)
                .background(.black.opacity(0.3), in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(color, lineWidth: 2))
                .shadow(color: color.opacity(speaking ? 0.45 : 0), radius: 8)
                if !turn.cites.isEmpty {
                    Text("cites \(turn.cites.map(\.name).joined(separator: ", "))")
                        .font(.caption).foregroundStyle(.secondary)
                        .multilineTextAlignment(turn.speaker == 0 ? .leading : .trailing)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(turn.speaker == 0 ? .trailing : .leading, 80)
        }
    }

    private struct MootClose: View {
        let label: String
        let close: () -> Void

        var body: some View {
            Button(label, systemImage: "xmark", action: close)
                .labelStyle(.iconOnly).buttonStyle(.plain).focusable(false).font(.title3)
        }
    }

    /// A card over the dimmed forest; a click outside closes it.
    private struct MootFrame<Content: View>: View {
        let close: () -> Void
        @ViewBuilder let content: Content

        var body: some View {
            ZStack {
                Color.black.opacity(0.45)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: close)
                VStack(alignment: .leading, spacing: 12) { content }
                    .padding(8)
                    .forestPanel(width: 720)
                    .onTapGesture {}
                    .accessibilityAddTraits(.isModal)
                    .padding(24)
            }
        }
    }
#endif
