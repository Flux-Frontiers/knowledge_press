// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.

#if canImport(NativeForest)
    import NativeForest
    import SwiftUI

    /// The native forest's season, time of day, fog and ride. Plain buttons throughout: a picker or
    /// a switch would take the driving keys from the forest.
    struct ForestSettingsPanel: View {
        let host: NativeForestHost
        @ObservedObject var model: ForestSettingsModel
        let close: () -> Void
        @State private var resetting = false
        @State private var startingOver = false

        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                PanelTitle(title: "Settings", close: close)
                choices("Season", model.seasons, \.season) { $0.capitalized }
                choices("Time of day", model.times, \.time) { $0.capitalized }
                choices("Fog", ForestSettings.Fog.allCases, \.fog) { $0.rawValue.capitalized }
                choices(model.now.weather ? "Weather · now \(model.weatherName.lowercased())" : "Weather", [true, false], \.weather) { $0 ? "On" : "Off" }
                VStack(alignment: .leading, spacing: 3) {
                    // As the web forest's (PauseOverlay.tsx): 0 to 100% in steps of 5.
                    Text("Forest sounds · \(model.now.sounds > 0 ? "\(Int((model.now.sounds * 100).rounded()))%" : "off")")
                        .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                    Slider(value: $model.now.sounds, in: 0...1, step: 0.05)
                        .accessibilityLabel("Forest sounds")
                }
                choices("Pace", [false, true], \.brisk) { $0 ? "Brisk" : "Gentle" }
                choices("Steering response", ForestSettings.steerings, \.steering) { "\($0.formatted())×" }
                choices("Undergrowth", [true, false], \.undergrowth) { $0 ? "On" : "Off" }
                choices("Wind", [true, false], \.wind) { $0 ? "On" : "Off" }
                choices(keyHint("Tour reads aloud · Z"), [true, false], \.narrate) { $0 ? "On" : "Off" }
                Text("The worker, its moot token and the voices are in the app's Settings.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Reset settings") { resetting = true }
                        .confirmationDialog("Reset the forest's settings?", isPresented: $resetting) {
                            Button("Reset settings", role: .destructive) { host.resetSettings() }
                        } message: {
                            Text("The picture, the moot voices and token, and the app's worker address go back to their defaults too. Your press, quests and achievements are kept.")
                        }
                    Spacer()
                    Button("Start over") { startingOver = true }
                        .confirmationDialog("Start over?", isPresented: $startingOver) {
                            Button("Start over", role: .destructive) { host.startOver() }
                        } message: {
                            Text("This erases your press, visited groves, quests, achievements, the Wheel's studs and your saved moots. Settings and bookmarks are kept. This cannot be undone.")
                        }
                }
                .focusable(false)
            }
            .forestPanel(width: 290)
        }

        private func choices<T: Hashable>(
            _ label: String, _ all: [T], _ path: WritableKeyPath<ForestSettings, T>, name: @escaping (T) -> String
        ) -> some View {
            // A switch's two choices go beside its label.
            let two = all.count == 2
            return (two ? AnyLayout(HStackLayout()) : AnyLayout(VStackLayout(alignment: .leading, spacing: 3))) {
                Text(label).font(.caption).foregroundStyle(.secondary)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: two ? 2 : 4), spacing: 4) {
                    ForEach(all, id: \.self) { value in
                        let on = model.now[keyPath: path] == value
                        Button { model.now[keyPath: path] = value } label: {
                            Text(name(value))
                                .font(.callout).fontWeight(on ? .semibold : .regular)
                                .lineLimit(1).minimumScaleFactor(0.8)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 4)
                                .background(.white.opacity(on ? 0.22 : 0.06), in: RoundedRectangle(cornerRadius: 6))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .focusable(false)
                        .accessibilityLabel("\(label): \(name(value))")
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .frame(width: two ? 118 : nil)
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }
#endif
