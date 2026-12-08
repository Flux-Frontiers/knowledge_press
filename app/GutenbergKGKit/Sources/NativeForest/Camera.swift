// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// A fly camera in game coordinates (Y-up, meters), with three.js's yaw: yaw 0 looks down -z.

import simd

public struct FlyCamera {
    /// The lowest the eye may go, meters above the ground: about a crouch.
    public static let minHeight: Float = 0.3
    public var position = SIMD3<Float>(0, 2, 10)
    public var yaw: Float = 0
    public var pitch: Float = 0
    /// Vertical field of view, degrees.
    public var fov: Float = 55
    var near: Float = 0.05

    public init() {}

    public init(eye: SIMD3<Float>, target: SIMD3<Float>, fov: Float) {
        position = eye
        let d = simd_normalize(target - eye)
        yaw = atan2f(-d.x, -d.z)
        pitch = asinf(d.y)
        self.fov = fov
    }

    /// The start screen's and the timeline's slow circle round the redwood (startOrbit.ts), from
    /// a little before the side the light falls on.
    ///
    /// :param seconds: Time on the circle.
    /// :param light: The way to the sun or moon.
    /// :param redwood: The redwood's height.
    /// :param swing: How far round and up the reader has turned it, radians.
    static func circling(_ seconds: Float, light: SIMD3<Float>, redwood: Float, swing: SIMD2<Float> = .zero) -> FlyCamera {
        let a = atan2f(light.x, light.z) - 0.6 + seconds * 0.03 + swing.x
        return FlyCamera(eye: SIMD3(sinf(a) * 62, 8, cosf(a) * 62), target: SIMD3(0, redwood * 0.4 + 62 * tanf(swing.y), 0), fov: 58)
    }

    /// Turned part of the way to a point, the short way round.
    func turned(to p: SIMD3<Float>, _ weight: Float) -> FlyCamera {
        let to = FlyCamera(eye: position, target: p, fov: fov)
        var c = self
        c.yaw += remainderf(to.yaw - yaw, 2 * .pi) * weight
        c.pitch = min(1.4, pitch + (to.pitch - pitch) * weight)
        return c
    }

    public var forward: SIMD3<Float> {
        SIMD3(-sinf(yaw) * cosf(pitch), sinf(pitch), -cosf(yaw) * cosf(pitch))
    }

    public var right: SIMD3<Float> { SIMD3(cosf(yaw), 0, -sinf(yaw)) }

    func view() -> simd_float4x4 {
        let f = forward
        let r = simd_normalize(simd_cross(f, SIMD3(0, 1, 0)))
        let u = simd_cross(r, f)
        let p = position
        return simd_float4x4(columns: (
            SIMD4(r.x, u.x, -f.x, 0),
            SIMD4(r.y, u.y, -f.y, 0),
            SIMD4(r.z, u.z, -f.z, 0),
            SIMD4(-simd_dot(r, p), -simd_dot(u, p), simd_dot(f, p), 1)))
    }

    /// Reversed-Z, infinite far plane: depth is near / distance, 1 at the near plane, 0 at infinity.
    func projection(aspect: Float) -> simd_float4x4 {
        let y = 1 / tanf(fov * .pi / 360)
        return simd_float4x4(columns: (
            SIMD4(y / aspect, 0, 0, 0),
            SIMD4(0, y, 0, 0),
            SIMD4(0, 0, 0, -1),
            SIMD4(0, 0, near, 0)))
    }

    /// The six frustum planes (inward normals, w is the offset) of viewProj, for sphere tests.
    static func planes(_ m: simd_float4x4) -> [SIMD4<Float>] {
        let r0 = SIMD4(m.columns.0.x, m.columns.1.x, m.columns.2.x, m.columns.3.x)
        let r1 = SIMD4(m.columns.0.y, m.columns.1.y, m.columns.2.y, m.columns.3.y)
        let r2 = SIMD4(m.columns.0.z, m.columns.1.z, m.columns.2.z, m.columns.3.z)
        let r3 = SIMD4(m.columns.0.w, m.columns.1.w, m.columns.2.w, m.columns.3.w)
        // Metal clip space: -w <= x, y <= w and 0 <= z <= w; reversed Z puts the near plane at z = w.
        return [r3 + r0, r3 - r0, r3 + r1, r3 - r1, r3 - r2].map { $0 / simd_length(SIMD3($0.x, $0.y, $0.z)) }
    }

    static func sphereVisible(_ planes: [SIMD4<Float>], _ c: SIMD3<Float>, _ r: Float) -> Bool {
        for p in planes where simd_dot(SIMD3(p.x, p.y, p.z), c) + p.w < -r { return false }
        return true
    }
}
