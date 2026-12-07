// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.

#if os(macOS)
    import NativeForest
    import SwiftUI

    /// The native forest's season, time of day, fog and ride. Plain buttons throughout: a picker or
    /// a switch would take the driving keys from the forest.
    struct ForestSettingsPanel: View {
        @ObservedObject var model: ForestSettingsModel
        let tour: () -> Void

        private var title: String { "\(model.now.season.capitalized) · \(model.clock.formatted(date: .omitted, time: .shortened))" }

        var body: some View {
            VStack(alignment: .leading, spacing: 10) {
                FoldTitle(title: title, hides: "the forest's settings", open: $model.open)
                if model.open {
                    choices("Season", model.seasons, \.season) { $0.capitalized }
                    choices("Time of day", model.times, \.time) { $0.capitalized }
                    choices("Fog", ForestSettings.Fog.allCases, \.fog) { $0.rawValue.capitalized }
                    choices(model.now.weather ? "Weather · now \(model.weatherName.lowercased())" : "Weather", [true, false], \.weather) { $0 ? "On" : "Off" }
                    choices("Forest sounds", ForestSettings.Sounds.allCases, \.sounds) { $0.rawValue.capitalized }
                    choices("Pace", [false, true], \.brisk) { $0 ? "Brisk" : "Gentle" }
                    choices("Wind", [true, false], \.wind) { $0 ? "On" : "Off" }
                    choices("Tour reads aloud · Z", [true, false], \.narrate) { $0 ? "On" : "Off" }
                    Button(model.touring ? "End the tour · Q" : "Start the guided tour · Q", action: tour)
                        .focusable(false)
                }
            }
            .forestPanel(width: model.open ? 290 : nil)
        }

        private func choices<T: Hashable>(
            _ label: String, _ all: [T], _ path: WritableKeyPath<ForestSettings, T>, name: @escaping (T) -> String
        ) -> some View {
            VStack(alignment: .leading, spacing: 3) {
                Text(label).font(.caption).foregroundStyle(.secondary)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 4), spacing: 4) {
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
            }
        }
    }
#endif
