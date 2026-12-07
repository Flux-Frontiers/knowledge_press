// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// Fireworks for something earned: shells that climb and burst ahead of the camera (fireworks.ts,
// with the climb and the sparks' tails added). Shaders.metal sparkVertex works out where each
// spark is.

import Metal
import simd

/// Must match Shaders.metal.
struct Spark {
    /// The burst, or where a climbing shell sets off; w is when, in seconds of the volley.
    var from: SIMD4<Float>
    /// Meters a second, or a climbing shell's whole way; w is 1 for a climbing shell.
    var way: SIMD4<Float>
    /// w is how long it lives.
    var color: SIMD4<Float>
}

struct Fireworks {
    static let sparks = 320, climb: Float = 0.9, life: Float = 2.4, gap: Float = 0.45
    /// Points drawn a spark: its tail.
    static let tail = 10

    private static let colors: [SIMD3<Float>] = [
        SIMD3(1, 0.45, 0.06), SIMD3(1, 0.05, 0.04), SIMD3(0.06, 0.3, 1), SIMD3(0.1, 0.9, 0.12), SIMD3(1, 0.08, 0.6),
    ]

    let buffer: MTLBuffer
    let count: Int
    /// How long it all takes.
    let seconds: Float
    /// Seconds into the volley, now and last frame.
    private(set) var time: Float = 0, before: Float = 0

    /// :param camera: Who sees it.
    init(_ device: MTLDevice, shells: Int, from camera: FlyCamera) {
        let all = Self.volley(shells, from: camera)
        buffer = device.makeBuffer(bytes: all, length: all.count * MemoryLayout<Spark>.stride, options: .storageModeShared)!
        count = all.count
        seconds = Self.climb + Float(shells - 1) * Self.gap + Self.life
    }

    /// :returns: False once it is over.
    mutating func step(_ dt: Float) -> Bool {
        (before, time) = (time, time + dt)
        return time < seconds
    }

    /// The shells go up one after another, side by side across the way the camera looks. Nearer and
    /// lower than the game's, so a grove's trees do not hide them all.
    static func volley(_ shells: Int, from camera: FlyCamera) -> [Spark] {
        func rand(_ a: Float, _ b: Float) -> Float { .random(in: a..<b) }
        let ahead = SIMD3(-sinf(camera.yaw), 0, -cosf(camera.yaw)), eye = camera.position
        // No two in a row alike.
        let first = Int.random(in: 0..<colors.count)
        return (0..<shells).flatMap { s -> [Spark] in
            let side = (Float(s) - Float(shells - 1) / 2) * 48 / Float(shells) + rand(-3, 3)
            let at = eye + ahead * rand(34, 46) + camera.right * side + SIMD3(0, rand(9, 16), 0)
            let color = colors[(first + s * 2) % colors.count], speed = rand(11, 15), up = Float(s) * gap
            let start = SIMD3(at.x + rand(-5, 5), 0, at.z + rand(-5, 5))
            return [Spark(from: SIMD4(start, up), way: SIMD4(at - start, 1), color: SIMD4(1, 0.75, 0.4, climb))]
                + (0..<sparks).map { _ in
                    // Even over the sphere.
                    let y = rand(-1, 1), a = rand(0, 2 * .pi), q = sqrtf(1 - y * y), v = speed * rand(0.85, 1)
                    return Spark(from: SIMD4(at, up + climb), way: SIMD4(q * cosf(a) * v, y * v, q * sinf(a) * v, 0),
                                 color: SIMD4(color, life * rand(0.8, 1)))
                }
        }
    }
}
