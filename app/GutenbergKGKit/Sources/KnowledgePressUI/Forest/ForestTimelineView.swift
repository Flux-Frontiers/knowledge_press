// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.

#if canImport(NativeForest)
    import GutenbergKGKit
    import NativeForest
    import SwiftUI

    /// The timeline's bar (TimelineBar.tsx), where the search stands: a slider over every year a
    /// work appeared, play and pause, and the forest's totals at that year.
    struct ForestTimelineBar: View {
        let host: NativeForestHost
        let drive: ForestDrive
        let at: Int

        private var stops: [ForestTimeline.Stop] { host.timeline.stops }
        private var stop: ForestTimeline.Stop { stops[at] }
        private var arrivals: String {
            ((stop.added > 0 ? ["+\(stop.added) \(stop.added == 1 ? "work" : "works")"] : []) + (stop.exhibits ?? [])).joined(separator: " · ")
        }
        private var slide: Binding<Double> {
            Binding(get: { Double(at) }, set: { host.scrub(to: Int($0.rounded())) })
        }

        var body: some View {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Button(host.playing ? "Pause the timeline" : "Play the timeline", systemImage: host.playing ? "pause.fill" : "play.fill") { host.playTimeline() }
                        .labelStyle(.iconOnly).buttonStyle(.borderless).focusable(false)
                    Text(stop.label).font(.title2).fontDesign(.serif).monospacedDigit()
                    Spacer()
                    Text(arrivals).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    Button("Close the timeline: every tree stands again", systemImage: "xmark") { host.closeTimeline() }
                        .labelStyle(.iconOnly).buttonStyle(.borderless).focusable(false)
                }
                // Let go, the forest has the keys.
                Slider(value: slide, in: 0...Double(max(stops.count - 1, 1))) { if !$0 { drive.takeKeys() } }
                    .focusable(false)
                    .accessibilityLabel("Year")
                    .accessibilityValue(stop.label)
                Text("\(stop.books) of \(host.books) works · \(stop.groves) of \(stops.last!.groves) groves · \(stop.chunks.formatted()) chunks")
                    .font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
            .forestPanel(width: 360)
        }
    }
#endif
