// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The native forest's achievements list, the card for a level just reached, and the quest lines
// (the game's AwardCard.tsx and HUD.tsx).

#if canImport(NativeForest)
    import GutenbergKGKit
    import SwiftUI

    /// Every achievement, its level and what the next one asks.
    struct AwardsPanel: View {
        let host: NativeForestHost

        var body: some View {
            VStack(alignment: .leading, spacing: 10) {
                PanelTitle(title: "Achievements") { host.panel = nil }
                ForEach(host.awards.tracks(host.progress)) { track in
                    HStack(spacing: 10) {
                        Medal(tier: track.tier, size: 30)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(track.tier == .none ? track.title : "\(track.title) · \(track.tier.name)")
                            Text(track.tier == .gold ? "Every level reached" : "\(track.steps[track.tier.rawValue]) · \(track.next)")
                                .font(.caption).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
                Text("\(host.progress.quests.count) of \(host.awards.quests.count) quests done")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .forestPanel(width: 330)
        }
    }

    /// A panel's title and its close button.
    struct PanelTitle: View {
        let title: String
        let close: () -> Void

        var body: some View {
            HStack {
                Text(title).font(.headline)
                Spacer()
                Button("Close", systemImage: "xmark", action: close)
                    .labelStyle(.iconOnly).buttonStyle(.borderless).focusable(false)
            }
        }
    }

    /// The level and the quest just earned, and the ways to a show.
    struct Earned: View {
        let host: NativeForestHost

        var body: some View {
            VStack(spacing: 8) {
                if host.fireworksView != nil, !host.clean {
                    Button { host.watchFireworks() } label: {
                        Label("Watch from the landing field", systemImage: "sparkles").forestPanel().contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).focusable(false)
                }
                if host.offerDrones, host.fireworksView == nil, !host.clean, !host.starting {
                    Button { host.watchDrones() } label: {
                        Label("Watch the drone show", systemImage: "sparkles").forestPanel().contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).focusable(false)
                }
                let drones = host.drive?.dronesOn == true
                if host.offerSounds, !host.clean || drones, !host.starting {
                    Button { host.soundsForShow() } label: {
                        Label((host.drive?.settings.now.silent == true ? "Silent mode is on. " : "Sounds are off. ") + (drones ? "Hear the show" : "Hear the fireworks"), systemImage: "speaker.wave.2").forestPanel().contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).focusable(false)
                }
                if let quest = host.questDone { Text(quest).forestPanel() }
                if let line = host.courier { Text(line).forestPanel() }
                if let award = host.award {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 12) {
                            Medal(tier: award.tier, size: 44)
                            VStack(alignment: .leading, spacing: 0) {
                                Text("ACHIEVEMENT").font(.caption).foregroundStyle(.secondary)
                                Text("\(award.title) · \(award.tier.name)").font(.title2).fontDesign(.serif)
                            }
                            Spacer()
                            Button("Close", systemImage: "xmark") { host.closeAward() }
                                .labelStyle(.iconOnly).buttonStyle(.borderless).focusable(false)
                        }
                        Text(award.earned).fixedSize(horizontal: false, vertical: true)
                    }
                    .forestPanel(width: 350)
                }
            }
        }
    }

    /// The next quest, while no card is up.
    struct QuestHint: View {
        let quest: ForestQuest
        let hide: () -> Void

        var body: some View {
            HStack(alignment: .top) {
                (Text("\(quest.title).") + Text(" \(quest.hint)").foregroundStyle(.secondary))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("Dismiss hint", systemImage: "xmark", action: hide)
                    .labelStyle(.iconOnly).buttonStyle(.borderless).focusable(false)
            }
            .forestPanel(width: 420)
        }
    }

    private struct Medal: View {
        let tier: ForestTrack.Tier
        let size: CGFloat

        /// TIER_COLOR in achievements.ts.
        private var color: Color {
            switch tier {
            case .none: Color(red: 0.420, green: 0.420, blue: 0.420)
            case .bronze: Color(red: 0.690, green: 0.467, blue: 0.243)
            case .silver: Color(red: 0.788, green: 0.800, blue: 0.824)
            case .gold: Color(red: 0.886, green: 0.722, blue: 0.247)
            }
        }

        var body: some View {
            Image(systemName: "medal")
                .font(.system(size: size * 0.5))
                .foregroundStyle(color)
                .frame(width: size, height: size)
                .background(color.opacity(tier == .none ? 0 : 0.2), in: Circle())
                .overlay(Circle().stroke(color, lineWidth: 2))
                .accessibilityHidden(true)
        }
    }

    extension View {
        /// The forest's dark panel, as the picture levels have.
        func forestPanel(width: CGFloat? = nil) -> some View {
            padding(12)
                .frame(width: width, alignment: .leading)
                .background(Color(red: 0.10, green: 0.125, blue: 0.19).opacity(0.94), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(.white.opacity(0.15)))
        }
    }
#endif
