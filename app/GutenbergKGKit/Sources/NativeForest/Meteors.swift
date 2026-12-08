// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// Meteors at their real rates (meteors.ts, MeteorSky.tsx): the sporadic background, and each
// shower in season from its radiant among the stars. The visitor brings a swarm of its own.

import Foundation
import simd

/// One of the game's annual showers (meteors.ts SHOWERS).
public struct Shower {
    public let key, name: String
    /// Solar longitude of the peak, degrees.
    let peak: Float
    /// Zenithal hourly rate at the peak; it falls tenfold every 1 / b degrees from there.
    let zhr: Float, b: Float
    /// Entry speed, km/s.
    let v: Float
    /// The radiant, J2000 degrees.
    let ra, dec: Double

    /// The zenithal hourly rate at a solar longitude.
    func rate(_ lon: Float) -> Float {
        let d = fmodf(abs(lon - peak), 360)
        return zhr * powf(10, -b * min(d, 360 - d))
    }
}

/// The game's `?meteors=` knob: a shower pinned to its peak, and a multiple of the real rates.
public struct MeteorPin: Equatable {
    public var shower: String?
    public var boost: Float = 1

    public init(shower: String? = nil, boost: Float = 1) {
        self.shower = shower
        self.boost = boost
    }

    public var label: String { shower.map { boost == 1 ? $0 : String(format: "%@:%g", $0, boost) } ?? String(format: "%gx", boost) }
}

extension MeteorPin {
    /// Reads `10`, `perseids` or `perseids:20`; nil for anything else.
    public init?(_ text: String, showers: [Shower]) {
        if let n = Float(text) {
            guard n > 0, n.isFinite else { return nil }
            self.init(boost: n)
            return
        }
        let parts = text.split(separator: ":").map(String.init)
        guard let key = parts.first, parts.count <= 2, showers.contains(where: { $0.key == key }) else { return nil }
        let n = parts.count == 2 ? Float(parts[1]) ?? 0 : 1
        guard n > 0, n.isFinite else { return nil }
        self.init(shower: key, boost: n)
    }
}

/// A meteor for the shader: its trail is the great circle from angle `start.w` to `along.w`.
/// Must match Shaders.metal.
struct MeteorDraw {
    var start: SIMD4<Float>
    var along: SIMD4<Float>
    /// Color times the head's level; w is the head's size in the game's CSS pixels.
    var color: SIMD4<Float>
    /// The trail's two angles last frame, for motion vectors.
    var before: SIMD4<Float>
}

struct MeteorSky {
    /// At most this many at once (MeteorSky.tsx); 64 MeteorDraws of 64 bytes just fit setVertexBytes' 4 KB.
    static let most = 64

    private struct Meteor {
        let start: SIMD3<Float>, along: SIMD3<Float>
        /// The whole path, radians; and seconds from lighting up to burning out.
        let arc: Float, life: Float
        let mag: Float
        let color: SIMD3<Float>
        var age: Float = 0
    }

    /// The swarm's radiants, spread round the sky (meteors.ts SWARM_RADIANTS).
    static let swarm = [SIMD3<Float>(0.5, 0.55, 0.67), SIMD3(-0.6, 0.5, 0.62), SIMD3(0.1, 0.8, -0.59), SIMD3(-0.45, 0.35, -0.82), SIMD3(0.85, 0.3, -0.2)].map(simd_normalize)

    private var live: [Meteor] = []
    private var lastStep: Float = 0

    /// Ages the meteors and lights new ones, as MeteorSky.tsx's frame loop does: at most one a
    /// source each frame. drand48 starts from the same seed every run, so snapshots repeat; the
    /// window seeds it.
    ///
    /// :param lon: The solar longitude, degrees: which showers are on.
    /// :param radiants: Each shower's radiant as a world direction.
    /// :param boost: A multiple of the real rates; 0 lights none.
    /// :param swarm: An event's swarm, 0 to 1.
    mutating func step(_ dt: Float, showers: [Shower], lon: Float, radiants: [SIMD3<Float>], boost: Float, swarm: Float = 0) {
        lastStep = dt
        for i in live.indices { live[i].age += dt }
        live.removeAll { $0.age >= $0.life }
        func light(_ radiant: SIMD3<Float>?, _ perHour: Float, _ v: Float) {
            guard live.count < Self.most, Float(drand48()) < perHour * boost * dt / 3600 else { return }
            if let m = Self.spawn(radiant, v) { live.append(m) }
        }
        for (i, r) in Self.swarm.enumerated() where swarm > 0 && boost > 0 { light(r, 4000 * swarm / boost, 50 + 6 * Float(i)) }
        light(nil, 10, 40)
        for (s, r) in zip(showers, radiants) where r.y > 0 {
            let zhr = s.rate(lon)
            if zhr >= 1 { light(r, zhr * r.y, s.v) }
        }
    }

    /// One meteor (meteors.ts spawnMeteor): lit anywhere above 12 degrees, running away from the
    /// radiant, shorter and slower toward it. A sporadic gets a radiant of its own. Nil too near
    /// the radiant to show a trail.
    private static func spawn(_ from: SIMD3<Float>?, _ v: Float) -> Meteor? {
        let rad = Float.pi / 180
        func rand() -> Float { Float(drand48()) }
        func onSphere(_ y: Float) -> SIMD3<Float> {
            let phi = rand() * 2 * .pi, r = sqrtf(max(0, 1 - y * y))
            return SIMD3(r * cosf(phi), y, r * sinf(phi))
        }
        let low = sinf(12 * rad)
        let start = onSphere(low + rand() * (1 - low))
        let radiant = from ?? onSphere(rand() * 2 - 1)
        let c = simd_dot(start, radiant), sinD = sqrtf(max(0, 1 - c * c))
        guard sinD >= sinf(3 * rad) else { return nil }
        let arc = (6 + 22 * rand()) * rad * sinD
        // Slow ones burn yellow-orange, fast ones white with a green cast.
        let t = min(1, max(0, (v - 20) / 50))
        return Meteor(start: start, along: simd_normalize(start * c - radiant), arc: arc,
                      life: arc / (0.5 * v * rad * max(sinD, 0.15)),
                      mag: 6.5 + logf(max(1 - rand(), 1e-7)) / logf(2.5),
                      color: SIMD3(1 - 0.22 * t, 0.86 + 0.12 * t, 0.62 + 0.3 * t))
    }

    /// The meteors as the shader draws them.
    ///
    /// :param opacity: How dark the sky is, 0 to 1.
    func draws(opacity: Float) -> [MeteorDraw] {
        live.map { m in
            func tail(_ head: Float) -> Float { m.arc * max(0, head - 0.35) }
            let before = max(0, m.age - lastStep) / m.life
            let head = m.age / m.life, glow = powf(max(0, sinf(.pi * head)), 0.7)
            // Brighter meteors are bigger and stronger, on the stars' own scale.
            let bright = min(9, max(0, 6 - m.mag))
            return MeteorDraw(start: SIMD4(m.start, tail(head)), along: SIMD4(m.along, m.arc * head),
                              color: SIMD4(m.color * glow * min(1, 0.3 + 0.12 * bright) * opacity, 1.8 + 0.7 * bright),
                              before: SIMD4(tail(before), m.arc * before, 0, 0))
        }
    }
}
