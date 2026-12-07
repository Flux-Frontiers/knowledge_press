// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The forest's picture levels: one choice that sets the shadows, the sky shading and the leaves.

import Combine
import SwiftUI

public enum ForestQuality: String, CaseIterable, Identifiable {
    case best, high, balanced, fast

    public var id: Self { self }
    public var name: String { rawValue.capitalized }

    /// What it draws, for the panel.
    public var detail: String {
        switch self {
        case .best: "Ray-traced shadows and sky shading"
        case .high: "Ray-traced shadows, soft sky shading"
        case .balanced: "Mapped shadows, soft sky shading"
        case .fast: "Like Balanced, fewer distant leaves"
        }
    }

    public var lighting: ForestLighting { self == .best || self == .high ? .rays : .maps }
    var skyFromGrid: Bool { self != .best }
    /// Nearer thinning rather than fewer leaves everywhere: as fast, and the nearest trees keep all theirs.
    var lodDistance: Float { self == .fast ? 10 : 30 }
}

extension ForestRenderer {
    /// The levels this GPU has the hardware for, best first.
    public var qualities: [ForestQuality] { ForestQuality.allCases.filter { lightings.contains($0.lighting) } }

    /// The level whose settings are all in force, or nil when some were changed by hand.
    public var quality: ForestQuality? {
        qualities.first {
            lighting == $0.lighting && shadows && aoRays == 1 && (lighting == .maps || skyFromGrid == $0.skyFromGrid)
                && keepCover && drawSprays && k == export.perLeaf && lodDistance == $0.lodDistance
        }
    }

    public func apply(_ q: ForestQuality) {
        lighting = q.lighting
        (shadows, aoRays, skyFromGrid, keepCover, drawSprays) = (true, 1, q.skyFromGrid, true, true)
        (k, lodDistance) = (export.perLeaf, q.lodDistance)
    }
}

/// What the quality panel shows.
public final class ForestQualityModel: ObservableObject {
    public let choices: [ForestQuality]
    /// Nil when the settings were changed by hand.
    @Published public var current: ForestQuality?
    /// The frame rate and GPU time, in words.
    @Published public var speed = ""
    let pick: (ForestQuality) -> Void

    public init(choices: [ForestQuality], current: ForestQuality?, pick: @escaping (ForestQuality) -> Void) {
        (self.choices, self.current, self.pick) = (choices, current, pick)
    }
}

/// The picture levels to choose from, the one in force marked, and how fast it runs.
public struct ForestQualityPanel: View {
    @ObservedObject var model: ForestQualityModel

    public init(model: ForestQualityModel) { self.model = model }

    public var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(model.current.map { "Picture: \($0.name)" } ?? "Picture: your own settings").font(.headline).padding(.bottom, 2)
            ForEach(Array(model.choices.enumerated()), id: \.element) { i, q in
                Button { model.pick(q) } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("\(i + 1)").monospacedDigit().foregroundStyle(.secondary)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(q.name).fontWeight(q == model.current ? .semibold : .regular)
                            Text(q.detail).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 12)
                        Image(systemName: "checkmark").opacity(q == model.current ? 1 : 0)
                    }
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(.white.opacity(q == model.current ? 0.14 : 0), in: RoundedRectangle(cornerRadius: 6))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusable(false)
                .accessibilityAddTraits(q == model.current ? .isSelected : [])
            }
            Text(model.speed).font(.caption).monospacedDigit().foregroundStyle(.secondary).padding(.top, 2)
        }
        .padding(12)
        .frame(width: 290)
        .background(Color(red: 0.10, green: 0.125, blue: 0.19).opacity(0.94), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(.white.opacity(0.15)))
        .environment(\.colorScheme, .dark)
    }
}
