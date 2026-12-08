// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The lantern cart, driven as in the game: sim.ts's handling and collisions, and Player.tsx's
// cameras. The model is an exhibit (export_exhibits.mjs): the body and its two axles.

import Foundation
import simd

/// What the cart drives among.
struct CartWorld {
    /// Trunks, the redwood's flare and the plinths: x, z, radius.
    let trunks: [SIMD3<Float>]
    let obstacles: [SIMD3<Float>]
    let radius: Float
    /// The paving's triangles, flat, three corners each.
    let paving: [SIMD3<Float>]
    /// The compass rose round the redwood: radius and height.
    let rose: SIMD2<Float>

    /// The top of the paving under a point, or 0 on the forest floor (roads.ts surfaceY).
    func surface(_ x: Float, _ z: Float) -> Float {
        if hypotf(x, z) < rose.x { return rose.y }
        var y: Float = 0
        for i in stride(from: 0, to: paving.count, by: 3) {
            let a = paving[i], b = paving[i + 1], c = paving[i + 2]
            func side(_ p: SIMD3<Float>, _ q: SIMD3<Float>) -> Float { (q.x - p.x) * (z - p.z) - (q.z - p.z) * (x - p.x) }
            let s = SIMD3(side(a, b), side(b, c), side(c, a))
            if s.min() >= 0 || s.max() <= 0 { y = max(y, a.y) }
        }
        return y
    }
}

public struct CartInput {
    public var throttle: Float = 0, steer: Float = 0
    public var boost = false, brake = false
    /// The view's pan (left positive) and tilt, -1 to 1 for held keys; radians for a drag.
    public var look: Float = 0, pitch: Float = 0
    public var dragLook: Float = 0, dragPitch: Float = 0
    /// A drag holds the view, so it does not ease back ahead.
    public var dragging = false

    public init(throttle: Float = 0, steer: Float = 0, boost: Bool = false, brake: Bool = false, look: Float = 0, pitch: Float = 0,
                dragLook: Float = 0, dragPitch: Float = 0, dragging: Bool = false) {
        (self.throttle, self.steer, self.boost, self.brake) = (throttle, steer, boost, brake)
        (self.look, self.pitch, self.dragLook, self.dragPitch, self.dragging) = (look, pitch, dragLook, dragPitch, dragging)
    }
}

public struct Cart {
    public enum View: String, CaseIterable { case behind, seat, high }

    public var x: Float, z: Float
    /// three.js yaw, as the camera's: 0 drives down -z.
    public var yaw: Float
    public var speed: Float = 0
    var steering: Float = 0
    /// Height of the paving under it, eased over curbs.
    public var lift: Float = 0
    /// Meters rolled, which turn the wheels.
    var rolled: Float = 0
    /// The view's pan off the heading, and its tilt, radians.
    public var look: Float = 0, pitch: Float = 0
    /// The game's pace preference: gentle, about 16 km/h, or brisk.
    public var brisk = false
    /// The game's steering response, 0.5 to 1.5: how fast it turns.
    public var response: Float = 1

    init(x: Float, z: Float, yaw: Float, world: CartWorld) {
        (self.x, self.z, self.yaw) = (x, z, yaw)
        // Clear of anything it was set down in.
        collide(world)
        lift = world.surface(self.x, self.z)
    }

    static func forward(_ yaw: Float) -> SIMD3<Float> { SIMD3(-sinf(yaw), 0, -cosf(yaw)) }

    /// One frame (sim.ts stepVehicle, Player.tsx), in steps of 1/120 s at most.
    mutating func step(_ input: CartInput, _ world: CartWorld, dt: Float) {
        let steps = Int(ceilf(dt * 120 - 1e-3))
        for _ in 0..<max(0, steps) { drive(input, world, dt / Float(steps)) }
        rolled += speed * dt
        lift += (world.surface(x, z) - lift) * (1 - expf(-12 * dt))
        pitch = min(0.75, max(-0.45, pitch + input.pitch * 1.1 * dt + input.dragPitch))
        look = min(1.9, max(-1.9, look + input.look * 1.6 * dt + input.dragLook))
        if input.look == 0 && !input.dragging { look *= expf(-3 * dt) }
    }

    private mutating func drive(_ input: CartInput, _ world: CartWorld, _ dt: Float) {
        if input.brake {
            speed = (speed < 0 ? -1 : 1) * max(0, abs(speed) - 32 * dt)
        } else {
            speed += input.throttle * (brisk ? 12 : 6) * dt
        }
        speed *= expf(-(input.throttle == 0 ? 4.5 : 0.65) * dt)
        if abs(speed) < 0.04 && input.throttle == 0 { speed = 0 }
        speed = min((brisk ? 9 : 4.5) * (input.boost ? 1.45 : 1), max(brisk ? -4.5 : -2.5, speed))
        steering += (input.steer - steering) * (1 - expf(-12 * dt))
        yaw = remainderf(yaw + steering * 1.55 * response * min(1, max(0.65, abs(speed) / 5)) * dt, 2 * .pi)
        let f = Self.forward(yaw)
        x += f.x * speed * dt
        z += f.z * speed * dt
        collide(world)
    }

    private mutating func collide(_ world: CartWorld) {
        let f = Self.forward(yaw)
        for o in [world.trunks, world.obstacles].joined() {
            let dx = x - o.x, dz = z - o.y, reach = o.z + 1.05
            guard abs(dx) < reach, abs(dz) < reach else { continue }
            let d = hypotf(dx, dz)
            guard d < reach else { continue }
            let n = d > 1e-4 ? SIMD2(dx, dz) / d : SIMD2(-f.x, -f.z)
            x = o.x + n.x * reach
            z = o.y + n.y * reach
            speed *= 0.55
        }
        let r = hypotf(x, z)
        if r > world.radius {
            x *= world.radius / r
            z *= world.radius / r
            speed *= 0.4
        }
    }

    /// The cart's frame: forward is +z, and it leans a little into a turn.
    var matrix: simd_float4x4 {
        let f = Self.forward(yaw), lean = -steering * min(abs(speed), 12) * 0.003
        let m = simd_float4x4(columns: (SIMD4(f.z, 0, -f.x, 0), SIMD4(0, 1, 0, 0), SIMD4(f, 0), SIMD4(x, lift, z, 1)))
        return m * simd_float4x4(simd_quatf(angle: lean, axis: SIMD3(0, 0, 1)))
    }

    /// Moves the camera to ride along (Player.tsx). The seat is rigid; the others glide after the cart.
    ///
    /// :param dt: Seconds since the last call; infinity skips the glide.
    public func carry(_ camera: inout FlyCamera, _ view: View, dt: Float) {
        let v = Self.forward(yaw + look), at = SIMD3(x, 0, z)
        let (back, up, ahead, aim): (Float, Float, Float, Float) = switch view {
        case .behind: (6.5, 2.5, 10, 2.5)
        case .seat: (0.45, 1.65, 10, 1.65)
        case .high: (12, 10, 2.6, 1.4)
        }
        let to = at - v * back + SIMD3(0, up, 0)
        let eye = view == .seat ? to : camera.position + (to - camera.position) * (1 - expf(-3.4 * dt))
        var target = at + v * ahead + SIMD3(0, aim, 0)
        target.y += hypotf(target.x - eye.x, target.z - eye.z) * tanf(pitch)
        let fov: Float = view == .seat ? 60 : 58
        camera = FlyCamera(eye: eye, target: target, fov: camera.fov + (fov - camera.fov) * (1 - expf(-4 * dt)))
    }
}
