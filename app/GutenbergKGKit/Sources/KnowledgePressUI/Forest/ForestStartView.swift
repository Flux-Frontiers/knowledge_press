// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.

#if canImport(NativeForest)
    import GutenbergKGKit
    import SwiftUI

    /// The title over the native forest, which circles the redwood behind it (StartScreen.tsx).
    struct ForestStart: View {
        let host: NativeForestHost

        private static let ink = Color(red: 17 / 255, green: 21 / 255, blue: 30 / 255)
        private static let sage = Color(red: 143 / 255, green: 173 / 255, blue: 134 / 255)
        /// The keys worth knowing before the first drive, or an iPad's touches.
        #if os(macOS)
            private static let keys = [
                ("W S", "drive"), ("A D", "steer"), ("Drag", "look"), ("E", "press"), ("R", "read"), ("Q", "tour"), ("C", "camera"),
                ("?", "all keys"),
            ]
        #else
            private static let keys = [("Left thumb", "drive"), ("Right thumb", "look"), ("Tap", "a tree"), ("Menu", "all controls")]
        #endif

        private var note: String {
            let pressed = host.progress.library.count
            return "\(ForestSeason.on(Date()).capitalized) by the calendar, under your sky right now."
                + (pressed == 0 ? "" : " \(pressed) \(pressed == 1 ? "book" : "books") already in the press.")
        }

        var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                Group {
                    Text("FLUX FRONTIERS").font(.caption).fontWeight(.semibold).kerning(2.6)
                    Text("The Knowledge Press").font(.system(size: 60, design: .serif)).lineLimit(1).minimumScaleFactor(0.5)
                        .padding(.top, 6)
                    Text("The Forest").font(.system(size: 28, design: .serif)).italic().foregroundStyle(Self.sage)
                    Text(
                        "\(host.books) public-domain books, grown as trees. The trunk is the work, the limbs are its sections, the leaves are its passages, and each genre grows as a real species."
                    )
                    .font(.title3).fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 14)
                }
                .shaded()
                HStack(spacing: 12) {
                    button(host.drive == nil ? "Growing the forest" : "Start driving", "book", Self.sage, host.drive == nil ? .white : Self.ink) { host.start(tour: false) }
                    button("Guided tour", "point.topleft.down.to.point.bottomright.curvepath", Self.ink.opacity(0.8), .white) { host.start(tour: true) }
                }
                .disabled(host.drive == nil)
                .padding(.top, 22)
                HStack(spacing: 14) {
                    ForEach(Self.keys, id: \.0) { key, does in
                        HStack(spacing: 5) {
                            Text(key).fontWeight(.semibold)
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(Self.ink.opacity(0.8), in: RoundedRectangle(cornerRadius: 5))
                                .overlay(RoundedRectangle(cornerRadius: 5).stroke(.white.opacity(0.2)))
                            Text(does)
                        }
                        .fixedSize()
                    }
                }
                .font(.caption)
                .padding(.top, 18)
                .shaded()
                HStack(spacing: 6) {
                    Text(note)
                    Button("About and tonight's sky") { host.help = .about }
                        .buttonStyle(.plain).foregroundStyle(Self.sage).underline().focusable(false)
                        .disabled(host.drive == nil)
                    Link("User guide", destination: URL(string: "https://flux-frontiers.github.io/knowledge_press/docs/")!)
                        .foregroundStyle(Self.sage).underline().focusable(false)
                }
                .font(.callout)
                .padding(.top, 14)
                .shaded()
            }
            .foregroundStyle(.white.opacity(0.92))
            .frame(maxWidth: 640, alignment: .leading)
            .padding(40)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            .background(
                LinearGradient(
                    stops: [
                        .init(color: Self.ink.opacity(0.78), location: 0), .init(color: Self.ink.opacity(0.45), location: 0.28),
                        .init(color: Self.ink.opacity(0), location: 0.55),
                    ], startPoint: .bottom, endPoint: .top
                )
                .allowsHitTesting(false))
        }

        private func button(_ title: String, _ icon: String, _ fill: Color, _ text: Color, act: @escaping () -> Void) -> some View {
            Button(action: act) {
                Label(title, systemImage: icon).font(.title3.weight(.medium)).foregroundStyle(text)
                    .padding(.horizontal, 20).padding(.vertical, 11)
                    .background(fill, in: RoundedRectangle(cornerRadius: 7))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            // The keys stay with the forest.
            .focusable(false)
        }
    }

    extension View {
        /// The shadow under the start screen's text, which its buttons go without.
        fileprivate func shaded() -> some View { shadow(color: .black.opacity(0.6), radius: 4, y: 1) }
    }
#endif
