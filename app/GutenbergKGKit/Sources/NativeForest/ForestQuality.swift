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

/// Watches the GPU time and says when the forest runs too slowly for its level.
public struct ForestPace {
    /// Milliseconds a frame may take, about 35 frames a second.
    public static let limit = 28.0
    /// Frames passed over after a change, while the maps and the sky grid fill; then frames judged together.
    static let settle = 60, window = 90
    private var skip = ForestPace.settle
    private var times: [Double] = []

    public init() {}

    /// Takes one frame's GPU time. True when half the frames of a window ran over the limit.
    public mutating func tooSlow(_ ms: Double) -> Bool {
        if skip > 0 {
            skip -= 1
            return false
        }
        times.append(ms)
        guard times.count == Self.window else { return false }
        defer { times = [] }
        return times.sorted()[Self.window / 2] > Self.limit
    }
}

/// The picture choice kept between runs: a level, or automatic and the level that settled on.
struct PictureChoice {
    /// The level automatic holds good for this GPU only.
    let gpu: String
    let defaults: UserDefaults
    private static let pickedKey = "forestPicture", autoKey = "forestPictureAutomatic"

    /// Nil is automatic.
    var picked: ForestQuality? {
        get { defaults.string(forKey: Self.pickedKey).flatMap(ForestQuality.init) }
        nonmutating set { defaults.set(newValue?.rawValue, forKey: Self.pickedKey) }
    }
    var settled: ForestQuality? {
        get { (defaults.dictionary(forKey: Self.autoKey)?[gpu] as? String).flatMap(ForestQuality.init) }
        nonmutating set { defaults.set(newValue.map { [gpu: $0.rawValue] }, forKey: Self.autoKey) }
    }
}

/// What the quality panel shows.
public final class ForestQualityModel: ObservableObject {
    public let choices: [ForestQuality]
    /// Nil when the settings were changed by hand.
    @Published public var current: ForestQuality?
    /// The frame rate and GPU time, in words.
    @Published public var speed = ""
    /// Whether the level is picked automatically; nil where that is not offered.
    @Published public var automatic: Bool?
    /// Unfolded, where the panel can fold.
    @Published public var open = false
    /// Nil picks automatic.
    let pick: (ForestQuality?) -> Void

    public init(choices: [ForestQuality], current: ForestQuality?, automatic: Bool? = nil, pick: @escaping (ForestQuality?) -> Void) {
        (self.choices, self.current, self.automatic, self.pick) = (choices, current, automatic, pick)
    }
}

/// The picture levels to choose from, the one in force marked, and how fast it runs.
public struct ForestQualityPanel: View {
    @ObservedObject var model: ForestQualityModel
    let folds: Bool

    /// :param folds: Its title folds it away and back.
    public init(model: ForestQualityModel, folds: Bool = false) { (self.model, self.folds) = (model, folds) }

    private var title: String { model.current.map { "Picture: \($0.name)" } ?? "Picture: your own settings" }
    private var open: Bool { model.open || !folds }

    public var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if folds {
                Button { model.open.toggle() } label: {
                    HStack {
                        Text(title).font(.headline)
                        if open { Spacer() }
                        Image(systemName: open ? "chevron.up" : "chevron.down").foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusable(false)
                .accessibilityHint(open ? "Hides the picture levels" : "Shows the picture levels")
            } else {
                Text(title).font(.headline)
            }
            if open {
                VStack(alignment: .leading, spacing: 4) {
                    if let automatic = model.automatic {
                        row("0", "Automatic", "The best level that runs smoothly here", on: automatic) { model.pick(nil) }
                    }
                    ForEach(Array(model.choices.enumerated()), id: \.element) { i, q in
                        row("\(i + 1)", q.name, q.detail, on: q == model.current && model.automatic != true) { model.pick(q) }
                    }
                    Text(model.speed).font(.caption).monospacedDigit().foregroundStyle(.secondary).padding(.top, 2)
                }
                .padding(.top, 2)
            }
        }
        .padding(12)
        .frame(width: open ? 290 : nil)
        .background(Color(red: 0.10, green: 0.125, blue: 0.19).opacity(0.94), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(.white.opacity(0.15)))
        .environment(\.colorScheme, .dark)
    }
    private func row(_ key: String, _ name: String, _ detail: String, on: Bool, pick: @escaping () -> Void) -> some View {
        Button(action: pick) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(key).monospacedDigit().foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 0) {
                    Text(name).fontWeight(on ? .semibold : .regular)
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 12)
                Image(systemName: "checkmark").opacity(on ? 1 : 0)
            }
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(.white.opacity(on ? 0.14 : 0), in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
