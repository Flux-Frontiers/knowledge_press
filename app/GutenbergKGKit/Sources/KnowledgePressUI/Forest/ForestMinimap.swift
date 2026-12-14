// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.

#if canImport(NativeForest)
    import GutenbergKGKit
    import NativeForest
    import SwiftUI

    /// The forest from above (HUD.tsx Minimap), north up: the ring roads, the groves, the exhibits as
    /// gold diamonds, a search's answers, and the cart. Each is a jump, a grove to its marker.
    struct ForestMinimap: View {
        let host: NativeForestHost
        let map: ForestMap
        private static let size: CGFloat = 160

        var body: some View {
            VStack(alignment: .trailing, spacing: 8) {
                ZStack {
                    ForEach(map.rings, id: \.self) { r in
                        let across = CGFloat(r / map.reach) * Self.size
                        Circle().stroke(.white.opacity(0.3), lineWidth: 2).frame(width: across, height: across)
                    }
                    Text("N").font(.caption2).foregroundStyle(.secondary).position(x: 80, y: 9)
                        .accessibilityHidden(true)
                    ForEach(map.groves, id: \.genre) { g in
                        let across = max(10, CGFloat(g.radius / map.reach) * Self.size / 2)
                        spot("Jump to the \(g.label) grove", g.x, g.z) { host.jump(to: g.stand) } mark: {
                            Circle().fill(Color(hex: g.color).opacity(0.72)).frame(width: across, height: across)
                        }
                    }
                    spot(keyHint("Home to the redwood · H"), 0, 0) { host.goHome() } mark: {
                        Circle().fill(.white.opacity(0.7)).frame(width: 8, height: 8)
                    }
                    ForEach(map.exhibits, id: \.id) { e in
                        spot("Jump to \(e.label)", e.x, e.z) { host.jump(to: e.stand) } mark: {
                            Rectangle().fill(Color(hex: "#c9a24a")).stroke(.black.opacity(0.6)).frame(width: 7, height: 7)
                                .rotationEffect(.degrees(45))
                        }
                    }
                    ForEach(host.answers.prefix(200), id: \.book.slug) { tree in
                        spot("Jump to \(tree.book.title)", tree.x, tree.z) { host.jump(to: tree) } mark: {
                            Circle().fill(Color.accentColor).stroke(.black.opacity(0.6)).frame(width: 6, height: 6)
                        }
                    }
                    MapCart(host: host, map: map, size: Self.size)
                }
                .frame(width: Self.size, height: Self.size)
                .background(Color(red: 0.10, green: 0.125, blue: 0.19).opacity(0.85))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(.white.opacity(0.15)))
            }
        }

        private func spot(
            _ label: String, _ x: Float, _ z: Float, go: @escaping () -> Void, @ViewBuilder mark: () -> some View
        ) -> some View {
            Button(action: go) { mark().contentShape(Rectangle()) }
                .buttonStyle(.plain).focusable(false)
                .help(label).accessibilityLabel(label)
                .position(map.point(x, z, size: Self.size))
        }
    }

    /// The cart's arrow: alone, so only it is redrawn as the cart moves.
    private struct MapCart: View {
        let host: NativeForestHost
        let map: ForestMap
        let size: CGFloat

        var body: some View {
            Path { p in
                p.move(to: CGPoint(x: 4, y: 0))
                p.addLine(to: CGPoint(x: 8, y: 9))
                p.addLine(to: CGPoint(x: 0, y: 9))
                p.closeSubpath()
            }
            .fill(.white)
            .frame(width: 8, height: 9)
            .rotationEffect(.radians(-Double(host.pose.yaw)))
            .shadow(color: .black, radius: 1)
            .position(map.point(host.pose.x, host.pose.z, size: size))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    extension Color {
        /// "#rrggbb".
        init(hex: String) {
            let v = Int(hex.dropFirst(), radix: 16) ?? 0x888888
            self.init(.sRGB, red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255)
        }
    }
#endif
