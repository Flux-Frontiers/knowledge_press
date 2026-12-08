// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// Game controllers, read as the game reads them (input.ts pollGamepad): the left stick or the
// d-pad drives, the right stick looks around, the left trigger brakes and the right one hurries.

import GameController
import simd

@MainActor
final class ForestPads {
    /// A stick, d-pad or trigger in use, told as it moves.
    var onInput: (() -> Void)?
    /// The A button, or a PlayStation controller's cross.
    var onA: (() -> Void)?
    private var token: NSObjectProtocol?

    init() {
        token = NotificationCenter.default.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] note in
            let pad = (note.object as? GCController)?.extendedGamepad
            MainActor.assumeIsolated { self?.listen(pad) }
        }
        for c in GCController.controllers() { listen(c.extendedGamepad) }
    }

    deinit { token.map(NotificationCenter.default.removeObserver) }

    func listen(_ pad: GCExtendedGamepad?) {
        guard let pad else { return }
        let moved = { [weak self, weak pad] in
            // A stick at rest still trembles.
            MainActor.assumeIsolated { if let pad, CartInput().adding(pad).isActive { self?.onInput?() } }
        }
        for s in [pad.leftThumbstick, pad.rightThumbstick, pad.dpad] { s.valueChangedHandler = { _, _, _ in moved() } }
        for t in [pad.leftTrigger, pad.rightTrigger] { t.valueChangedHandler = { _, _, _ in moved() } }
        pad.buttonA.pressedChangedHandler = { [weak self] _, _, down in
            MainActor.assumeIsolated { if down { self?.onA?() } }
        }
    }

    /// Adds what every controller is doing.
    func adding(to input: CartInput) -> CartInput {
        GCController.controllers().compactMap(\.extendedGamepad).reduce(input) { $0.adding($1) }
    }
}

extension CartInput {
    func adding(_ pad: GCExtendedGamepad) -> CartInput {
        func stick(_ s: GCControllerDirectionPad) -> SIMD2<Float> {
            let v = SIMD2(s.xAxis.value, s.yAxis.value), m = simd_length(v), dead: Float = 0.15
            return m < dead ? .zero : v * ((min(m, 1) - dead) / (1 - dead) / m)
        }
        func sum(_ a: Float, _ b: Float) -> Float { min(1, max(-1, a + b)) }
        let left = stick(pad.leftThumbstick), right = stick(pad.rightThumbstick), d = pad.dpad
        func held(_ b: GCControllerButtonInput) -> Float { b.isPressed ? 1 : 0 }
        var out = self
        out.throttle = sum(throttle, left.y + held(d.up) - held(d.down))
        out.steer = sum(steer, -left.x + held(d.left) - held(d.right))
        out.look = sum(look, -right.x)
        out.pitch = sum(pitch, right.y)
        out.brake = brake || pad.leftTrigger.isPressed
        out.boost = boost || pad.rightTrigger.value > 0.4
        return out
    }

    /// The cart or the view is being steered, other than by a drag.
    var isActive: Bool { throttle != 0 || steer != 0 || look != 0 || pitch != 0 || brake || boost }
}
