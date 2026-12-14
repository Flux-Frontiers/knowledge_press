// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.

#if canImport(NativeForest)
    import GutenbergKGKit
    import SwiftUI

    /// The plaque the cart stands by.
    struct PlaqueCard: View {
        let host: NativeForestHost
        let plaque: ForestPlaque

        var body: some View {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .top) {
                    Text(plaque.title).font(.title2).fontDesign(.serif)
                    Spacer()
                    Button("Dismiss", systemImage: "xmark") { host.dismissPlaque() }
                        .labelStyle(.iconOnly).buttonStyle(.borderless).focusable(false)
                }
                Text(host.byline(plaque)).foregroundStyle(.secondary)
                Button(keyHint("Read the plaque · E")) { host.open(plaque) }
                    .buttonStyle(.borderedProminent).focusable(false)
                    .padding(.top, 6)
            }
            .forestPanel(width: 420)
        }
    }

    /// A plaque at reading size, in its own cream, ink and brass (HUD.tsx PlaquePanel).
    struct PlaqueReader: View {
        let host: NativeForestHost
        let plaque: ForestPlaque

        private static let brass = Color(red: 0.788, green: 0.635, blue: 0.290)

        var body: some View {
            ZStack {
                Color.black.opacity(0.55)
                    .contentShape(Rectangle())
                    .onTapGesture { host.closePlaque() }
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .top) {
                        Text(plaque.title).font(.system(size: 34, weight: .semibold, design: .serif)).italic()
                            .foregroundStyle(Color(red: 0.102, green: 0.125, blue: 0.188))
                        Spacer()
                        Button("Close the plaque", systemImage: "xmark") { host.closePlaque() }
                            .labelStyle(.iconOnly).buttonStyle(.plain).focusable(false)
                            .font(.title2)
                            .foregroundStyle(Color(red: 0.353, green: 0.290, blue: 0.227))
                    }
                    Text(host.byline(plaque)).font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color(red: 0.541, green: 0.416, blue: 0.133))
                        .padding(.top, 4)
                    Text(plaque.body).font(.system(size: 17)).lineSpacing(6)
                        .foregroundStyle(Color(white: 0.165))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 20)
                }
                .padding(32)
                .border(Self.brass, width: 2)
                .padding(8)
                .background(Color(red: 0.937, green: 0.910, blue: 0.863))
                .padding(6)
                .background(Color(red: 0.227, green: 0.196, blue: 0.173), in: RoundedRectangle(cornerRadius: 6))
                .frame(maxWidth: 680)
                .padding(24)
                // A click on the board does not close it.
                .onTapGesture {}
                .accessibilityAddTraits(.isModal)
            }
        }
    }
#endif
