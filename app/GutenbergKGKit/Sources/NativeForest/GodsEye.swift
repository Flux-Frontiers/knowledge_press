// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// God's eye: the whole forest from above, handled as a map, and the dive back down to the cart
// (godEye.ts). The grove names are GroveLabels.tsx's.

#if os(macOS)
import AppKit
#else
import UIKit
#endif
import simd

/// The view from above: over a point on the ground, at a height, leaning to the south.
struct GodsEye {
    static let fov: Float = 58
    private static let lean: Float = 0.35

    let world: Float
    /// The heights it keeps between: about one grove, and the whole forest.
    let lowest: Float, highest: Float
    private(set) var height: Float
    private(set) var center = SIMD2<Float>.zero
    /// The point the camera looks at, easing after `center`.
    private var look: SIMD3<Float>

    /// :param grove: A typical grove's radius.
    /// :param from: The camera as it leaves the cart.
    init(world: Float, grove: Float, from camera: FlyCamera) {
        let t = tanf(Self.fov * .pi / 360)
        self.world = world
        // A little higher than the game's, to show the whole circle of ground.
        highest = world * 1.19 / t
        lowest = min(highest, grove * 3.2 / t)
        height = highest
        look = camera.position + camera.forward * 10
    }

    /// Where the camera is easing to.
    var pose: FlyCamera {
        let at = SIMD3(center.x, 0, center.y)
        return FlyCamera(eye: at + SIMD3(0, height, height * Self.lean), target: at, fov: Self.fov)
    }

    /// The ground under a point on screen, from the pose it is easing to, so a quick drag stays
    /// anchored; nil above the horizon.
    ///
    /// :param p: As `FlyCamera.ray(through:)`.
    func ground(_ p: SIMD2<Float>) -> SIMD2<Float>? {
        let c = pose, d = c.ray(through: p)
        guard d.y < -1e-3 else { return nil }
        let at = c.position - d * (c.position.y / d.y)
        return SIMD2(at.x, at.z)
    }

    /// Zooms about the ground under a point on screen, which stays under it.
    ///
    /// :param factor: New height over old.
    mutating func zoom(_ factor: Float, at p: SIMD2<Float>) {
        let hold = ground(p) ?? center
        let new = min(highest, max(lowest, height * factor)), s = new / height
        height = new
        move(to: hold + (center - hold) * s)
    }

    /// Drags the ground from under one point on screen to under another.
    mutating func pan(from a: SIMD2<Float>, to b: SIMD2<Float>) {
        guard let a = ground(a), let b = ground(b) else { return }
        move(to: center + a - b)
    }

    /// Keeps the middle over the forest: at the hub from the top, as far as its edge from the bottom.
    private mutating func move(to c: SIMD2<Float>) {
        let reach = highest > lowest ? world * (highest - height) / (highest - lowest) : 0, d = simd_length(c)
        center = d > reach ? c * (reach / d) : c
    }

    /// Eases the camera toward the view.
    mutating func carry(_ camera: inout FlyCamera, dt: Float) {
        let k = 1 - expf(-2.2 * dt)
        look += (SIMD3(center.x, 0, center.y) - look) * k
        camera = FlyCamera(eye: camera.position + (pose.position - camera.position) * k, target: look,
                           fov: camera.fov + (Self.fov - camera.fov) * k)
    }

    /// A flight from one view to another: down from god's eye, or to the Wheel and back.
    struct Dive {
        static let seconds: Float = 2.4
        let from: FlyCamera, look: SIMD3<Float>
        /// How high it goes over the straight way, against the distance: from near the ground, over the trees.
        var arc: Float = 0
        private var t: Float = 0

        init(from eye: GodsEye, _ camera: FlyCamera) { (from, look) = (camera, eye.look) }

        /// :param look: The point the camera looks at.
        init(from camera: FlyCamera, look: SIMD3<Float>, arc: Float) { (from, self.look, self.arc) = (camera, look, arc) }

        /// :param to: The camera where it lands.
        /// :returns: False once it has landed.
        mutating func carry(_ camera: inout FlyCamera, to: FlyCamera, dt: Float) -> Bool {
            t += dt / Self.seconds
            guard t < 1 else {
                camera = to
                return false
            }
            // Still at both ends.
            let k = t * t * t * (t * (t * 6 - 15) + 10)
            let up = SIMD3(0, 4 * k * (1 - k) * arc * simd_distance(from.position, to.position), 0)
            camera = FlyCamera(eye: simd_mix(from.position, to.position, SIMD3(repeating: k)) + up,
                               target: simd_mix(look, to.position + to.forward * 10, SIMD3(repeating: k)), fov: from.fov + (to.fov - from.fov) * k)
            return true
        }
    }
}

extension FlyCamera {
    /// Down on the Wayfarer's Wheel at a slant from the south, its table filling the picture
    /// (wheelMap.ts wheelViewPose).
    ///
    /// :param table: The middle of the table's top.
    /// :param aspect: The picture's width over its height.
    static func wheel(_ table: SIMD3<Float>, aspect: Float) -> FlyCamera {
        let t = tanf(GodsEye.fov * .pi / 360), lean: Float = 40 * .pi / 180
        let d = 0.82 * max(1.15 / (t * aspect), 1.5 * cosf(lean) / t)
        return FlyCamera(eye: table + SIMD3(0, cosf(lean), sinf(lean)) * d, target: table, fov: GodsEye.fov)
    }

    /// The way to a point on screen.
    ///
    /// :param p: Right and up from the middle of the picture, in half-heights of it.
    func ray(through p: SIMD2<Float>) -> SIMD3<Float> {
        simd_normalize(forward + (right * p.x + simd_cross(right, forward) * p.y) * tanf(fov * .pi / 360))
    }

    /// Where a point shows, as `ray(through:)` takes it; nil behind the camera.
    func screen(_ p: SIMD3<Float>) -> SIMD2<Float>? {
        let d = p - position, ahead = simd_dot(d, forward)
        guard ahead > 0 else { return nil }
        return SIMD2(simd_dot(d, right), simd_dot(d, simd_cross(right, forward))) / (ahead * tanf(fov * .pi / 360))
    }
}

#if os(macOS)
/// The groves' names over the forest, in step with each frame. Clicks go through it.
final class GroveNames: NSView {
    private let names: [(at: SIMD3<Float>, pill: CALayer, size: CGSize)]

    /// :param groves: Each name, its color, and the place it stands over.
    init(_ groves: [(label: String, color: String, at: SIMD3<Float>)]) {
        names = groves.map { g in
            let text = NSAttributedString(string: g.label, attributes: [
                .font: NSFont.systemFont(ofSize: 12.5, weight: .semibold), .foregroundColor: NSColor(red: 0.953, green: 0.902, blue: 0.761, alpha: 1)])
            let w = ceil(text.size().width), size = CGSize(width: w + 16, height: 22)
            let pill = CALayer(), words = CATextLayer(), line = CALayer()
            pill.bounds = CGRect(origin: .zero, size: size)
            pill.cornerRadius = 11
            pill.backgroundColor = CGColor(red: 0.086, green: 0.129, blue: 0.243, alpha: 0.78)
            words.string = text
            words.contentsScale = 2
            words.frame = CGRect(x: 8, y: 3, width: w + 1, height: 17)
            line.frame = CGRect(x: 8, y: 3, width: w, height: 1.5)
            let c = ForestExport.hexColor(g.color)
            line.backgroundColor = CGColor(colorSpace: CGColorSpace(name: CGColorSpace.linearSRGB)!, components: [CGFloat(c.x), CGFloat(c.y), CGFloat(c.z), 1])
            pill.addSublayer(words)
            pill.addSublayer(line)
            return (g.at, pill, size)
        }
        super.init(frame: .zero)
        wantsLayer = true
        autoresizingMask = [.width, .height]
        isHidden = true
        names.forEach { layer?.addSublayer($0.pill) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not in a nib") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Puts each name over its grove.
    func follow(_ camera: FlyCamera) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let h = bounds.height / 2
        for n in names {
            let p = camera.screen(n.at)
            n.pill.isHidden = p == nil
            if let p { n.pill.position = CGPoint(x: (bounds.midX + CGFloat(p.x) * h).rounded(), y: (bounds.midY + CGFloat(p.y) * h).rounded()) }
        }
        CATransaction.commit()
    }
}
#else
/// The groves' names over the forest, in step with each frame. Touches go through it.
final class GroveNames: UIView {
    private let names: [(at: SIMD3<Float>, pill: CALayer, size: CGSize)]

    /// :param groves: Each name, its color, and the place it stands over.
    init(_ groves: [(label: String, color: String, at: SIMD3<Float>)]) {
        names = groves.map { g in
            let cream = UIColor(red: 0.953, green: 0.902, blue: 0.761, alpha: 1)
            let text = NSAttributedString(string: g.label, attributes: [
                .font: UIFont.systemFont(ofSize: 12.5, weight: .semibold), .foregroundColor: cream,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): cream.cgColor])
            let w = ceil(text.size().width), size = CGSize(width: w + 16, height: 22)
            let pill = CALayer(), words = CATextLayer(), line = CALayer()
            pill.bounds = CGRect(origin: .zero, size: size)
            pill.cornerRadius = 11
            pill.backgroundColor = CGColor(red: 0.086, green: 0.129, blue: 0.243, alpha: 0.78)
            words.string = text
            words.contentsScale = 2
            // A layer's y runs down here: the words on top, their line under them.
            words.frame = CGRect(x: 8, y: 2, width: w + 1, height: 17)
            line.frame = CGRect(x: 8, y: 17.5, width: w, height: 1.5)
            let c = ForestExport.hexColor(g.color)
            line.backgroundColor = CGColor(colorSpace: CGColorSpace(name: CGColorSpace.linearSRGB)!, components: [CGFloat(c.x), CGFloat(c.y), CGFloat(c.z), 1])
            pill.addSublayer(words)
            pill.addSublayer(line)
            return (g.at, pill, size)
        }
        super.init(frame: .zero)
        autoresizingMask = [.flexibleWidth, .flexibleHeight]
        isUserInteractionEnabled = false
        isHidden = true
        names.forEach { layer.addSublayer($0.pill) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not in a nib") }

    /// Puts each name over its grove.
    func follow(_ camera: FlyCamera) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let h = bounds.height / 2
        for n in names {
            let p = camera.screen(n.at)
            n.pill.isHidden = p == nil
            if let p { n.pill.position = CGPoint(x: (bounds.midX + CGFloat(p.x) * h).rounded(), y: (bounds.midY - CGFloat(p.y) * h).rounded()) }
        }
        CATransaction.commit()
    }
}
#endif
