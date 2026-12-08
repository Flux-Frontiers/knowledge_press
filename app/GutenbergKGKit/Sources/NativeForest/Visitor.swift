// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The visitor event's landing (visitorScript.ts, artTree.ts, LandingField.tsx): a craft comes down on
// the landing field and lowers a sentinel and a cart, which plants a tree. The script is pure math in
// the plaza's frame, +x toward the road, y up; web/tests/events.test.mjs works out the tests' fixture
// with the game. The model is an exhibit (export_exhibits.mjs exportVisitor) whose named groups and
// lights are set here.

import Foundation
import simd

enum VisitorScript {
    static let padTop: Float = 0.35, paveY: Float = 0.055, padR: Float = 7.5, saucerR: Float = 8.5, wheelR: Float = 0.22
    static let restY = padTop + 3.3, cruiseY: Float = 75
    /// The shaft's radius as the craft is modeled, 4.6 m in radius.
    static let wellR: Float = 1.05 * 4.6 / saucerR

    private static let approach: Float = 14, hover: Float = 21, hoverY: Float = 9, settle: Float = 24.5, landed: Float = 27, irisAt: Float = 29, liftAt: Float = 31
    private static let liftSpeed: Float = 0.8, ride = (restY - padTop) / liftSpeed, robotSpeed: Float = 0.9, cartSpeed: Float = 1.2
    static let treeBearing: Float = -100 * .pi / 180
    private static let treeDist: Float = 16.5, growTime: Float = 14
    static let treeAt = toward(treeDist, 0)

    /// To a point on foot or wheels, riding the lift, or holding still.
    private struct Leg {
        let to: SIMD3<Float>
        var rides = false
        var hold: Float?

        func time(from at: SIMD3<Float>, _ speed: Float) -> Float { hold ?? simd_distance(at, to) / (rides ? liftSpeed : speed) }
    }

    private static func toward(_ r: Float, _ y: Float) -> SIMD3<Float> { SIMD3(cosf(treeBearing) * r, y, sinf(treeBearing) * r) }
    /// On the paving round the pad.
    private static func round(_ deg: Float) -> SIMD3<Float> { SIMD3(cosf(deg * .pi / 180) * 10, paveY, sinf(deg * .pi / 180) * 10) }

    private static let top = SIMD3<Float>(0, restY, 0), foot = SIMD3<Float>(0, padTop, 0)
    private static let robotPath = [Leg(to: foot, rides: true), Leg(to: SIMD3(7.2, padTop, 1.8)), Leg(to: SIMD3(7.9, paveY, 2.1)), Leg(to: SIMD3(8.5, paveY, 2.4))]
    private static let cartOut = [Leg(to: foot, rides: true), Leg(to: toward(padR - 0.05, padTop)), Leg(to: toward(padR + 1.6, paveY)), Leg(to: toward(treeDist - 2.4, 0))]
    private static let cartPath = cartOut + [
        Leg(to: toward(treeDist - 2.4, 0), hold: 1.8), Leg(to: round(-75)), Leg(to: round(-45)), Leg(to: round(-20)),
        Leg(to: SIMD3(8.4, paveY, 0.9)), Leg(to: SIMD3(9.3, paveY, 0.9)),
    ]

    private static func time(_ path: [Leg], _ speed: Float) -> Float {
        var at = top, s: Float = 0
        for leg in path { s += leg.time(from: at, speed); at = leg.to }
        return s
    }

    private static let robotDown = liftAt + ride, robotStop = liftAt + time(robotPath, robotSpeed), liftBack = robotDown + 2
    private static let visorAt = robotStop + 0.5, cartAt = max(visorAt + 4, liftBack + ride + 0.5)
    private static let cartStop = cartAt + time(cartOut, cartSpeed), plantAt = cartStop + 0.8, growAt = plantAt + 1
    /// The tree is fully grown, and its power comes on.
    static let grownAt = growAt + growTime
    /// Everything rests in its final pose.
    static let end = max(grownAt + 3, cartAt + time(cartPath, cartSpeed) + 2)

    struct Walker {
        var at: SIMD3<Float>
        /// Turn about y; 0 faces +x, the road.
        var yaw: Float
        /// The gait's phase, or the wheels' turn, in radians; nil standing or riding.
        var stride: Float?
        var shown: Bool
    }

    struct Pose {
        var saucer: SIMD3<Float>
        var bank, legs, beam, dust, iris, lift, shaft: Float
        var robot, cart: Walker
        var visor, sweep, plant, grow: Float
    }

    private static func clamp(_ x: Float) -> Float { min(1, max(0, x)) }
    private static func smooth(_ x: Float) -> Float { let t = clamp(x); return t * t * (3 - 2 * t) }
    private static func span(_ t: Float, _ a: Float, _ b: Float) -> Float { clamp((t - a) / (b - a)) }

    /// :param restYaw: Which way it comes to rest; nil is the way it last went.
    private static func walk(_ path: [Leg], _ t: Float, from start: Float, _ speed: Float, step: Float, restYaw: Float?) -> Walker {
        var at = top, clock = start, walked: Float = 0, last: Float = 0
        for (i, leg) in path.enumerated() {
            let way = leg.to - at, time = leg.time(from: at, speed)
            // A hold or a ride keeps the way it was facing.
            let heading = hypotf(way.x, way.z) > 1e-6 ? atan2f(-way.z, way.x) : last
            if t < clock + time || i == path.count - 1 {
                let f = time > 0 ? clamp((t - clock) / time) : 1
                let steps = !leg.rides && leg.hold == nil && t >= start && f < 1
                return Walker(at: at + way * f, yaw: steps ? heading : restYaw ?? heading,
                              stride: steps ? (walked + simd_length(way) * f) / step * .pi : nil, shown: t >= start)
            }
            if !leg.rides { walked += simd_length(way) }
            (last, at, clock) = (heading, leg.to, clock + time)
        }
        fatalError("a path has at least one leg")
    }

    static func pose(_ t: Float) -> Pose {
        let cart = walk(cartPath, t, from: cartAt, cartSpeed, step: .pi * wheelR, restYaw: nil)
        var saucer = SIMD3<Float>.zero, bank: Float = 0
        if t < approach {
            let k = powf(1 - clamp(t / approach), 3), e = 1 - k
            saucer = k * k * SIMD3(-230, cruiseY + 12, -150) + 2 * k * e * SIMD3(-90, cruiseY + 2, 110) + e * e * SIMD3(0, cruiseY, 0)
            bank = 0.25 * k
        } else if t < settle {
            let bob = 0.25 * sinf((t - hover) * 2.4) * span(t, hover, hover + 0.5)
            saucer.y = cruiseY + (hoverY - cruiseY) * smooth(span(t, approach, hover)) + bob
            bank = 0.03 * sinf(t * 2.1)
        } else {
            let f = smooth(span(t, settle, landed)), from = hoverY + 0.25 * sinf((settle - hover) * 2.4)
            saucer.y = from + (restY - from) * f
            bank = 0.03 * sinf(t * 2.1) * (1 - f)
        }
        // The platform: down with the sentinel, back up empty, down with the cart, and left down.
        let lift: Float = if t < liftBack {
            restY + (padTop - restY) * span(t, liftAt, liftAt + ride)
        } else if t < cartAt {
            padTop + (restY - padTop) * span(t, liftBack, liftBack + ride)
        } else {
            hypotf(cart.at.x, cart.at.z) < 1e-6 ? cart.at.y : padTop
        }
        return Pose(
            saucer: saucer, bank: bank, legs: smooth(span(t, hover, settle)),
            beam: smooth(span(t, approach - 1, approach + 1)) * (1 - smooth(span(t, settle + 0.5, landed + 0.5))),
            dust: span(t, landed - 0.4, landed + 2.4), iris: smooth(span(t, irisAt, irisAt + 1.5)), lift: lift,
            shaft: smooth(span(t, irisAt + 0.5, liftAt)) * (1 - 0.6 * smooth(span(t, cartAt + ride, cartAt + ride + 2))),
            robot: walk(robotPath, t, from: liftAt, robotSpeed, step: 0.95, restYaw: 0), cart: cart,
            visor: smooth(span(t, visorAt, visorAt + 0.8)),
            sweep: t < visorAt ? 0 : sinf((t - visorAt) * 1.6) * (1 - span(t, cartAt, cartAt + 3)),
            plant: span(t, plantAt, growAt), grow: smooth(span(t, growAt, grownAt)))
    }

    /// Where the camera watches from, and what it looks at.
    static func shot(_ t: Float) -> (cam: SIMD3<Float>, look: SIMD3<Float>) {
        let craft = pose(t).saucer + SIMD3(0, 1.2, 0)
        let keys: [(t: Float, cam: SIMD3<Float>, look: SIMD3<Float>)] = [
            (0, SIMD3(16.5, 1.7, -1.5), craft),
            (landed - 1, SIMD3(17.5, 1.9, -1.5), craft),
            (irisAt + 1, SIMD3(13.3, 1.2, -1.4), SIMD3(0, 2.6, 0)),
            (cartAt, SIMD3(13.3, 1.3, -1.2), SIMD3(2, 1.6, -1)),
            (cartStop, SIMD3(13.5, 1.6, -6), SIMD3(treeAt.x * 0.8, 1.2, treeAt.z * 0.8)),
            (growAt + growTime * 0.35, SIMD3(13.5, 1.8, -11.4), SIMD3(treeAt.x + 0.35, 9.5, treeAt.z - 1.2)),
        ]
        let i = keys.lastIndex { t >= $0.t } ?? 0
        guard i + 1 < keys.count else { return (keys[i].cam, keys[i].look) }
        // Holds each shot, then eases into the next over its last 2.5 s.
        let a = keys[i], b = keys[i + 1], f = smooth(span(t, b.t - 2.5, b.t))
        return (a.cam + (b.cam - a.cam) * f, a.look + (b.look - a.look) * f)
    }
}

/// The tree the cart plants, as the export has it: pieces in the order they grow from the root.
struct ArtTree: Decodable {
    struct Seg: Decodable { let from, to: SIMD3<Float>; let radius, along, length: Float }
    struct Via: Decodable { let at: SIMD3<Float>; let along, size: Float }
    struct Leaf: Decodable { let at: SIMD3<Float>; let size, along, spin: Float }

    let segs: [Seg], vias: [Via], leaves: [Leaf]
    let height, reach, total: Float
    /// The order the dies light in as the reader presses books.
    let order: [Int]

    /// How much of a piece is grown.
    static func grown(_ grow: Float, along: Float, length: Float, total: Float) -> Float { min(1, max(0, (grow * total - along) / max(length, 1e-6))) }

    /// How bright a via or die is, `since` seconds after the tree finished growing.
    static func power(_ since: Float, along: Float, total: Float, breathe: Bool) -> Float {
        let front = since / 3 * total
        guard since >= 0, along <= front else { return 0 }
        let settled = 0.75 + 0.25 * max(0, 1 - (front - along) / (total * 0.15))
        return breathe && since >= 3 ? settled * (0.85 + 0.15 * sinf(since * 1.5 - along * 0.4)) : settled
    }

    /// How many dies are lit: a few always, the rest by the share of the books pressed.
    static func lit(dies: Int, pressed: Int, books: Int) -> Int {
        let base = min(dies, 8), share = books > 0 ? min(1, Double(pressed) / Double(books)) : 0
        return base + Int((Double(dies - base) * share).rounded())
    }
}

/// What of the visitor the script moves: a named group, or a piece of the tree.
enum VisitorPart: String {
    case craft, irisDisc, blade, leg, beam, dust, lift, shaft, robot, legL, legR, armL, armR, visor, sweep, cart, wheel, seedOnCart, seed
    case seg, via, die
}

struct VisitorRig {
    /// The plaza's frame, +x toward the road.
    let frame: simd_float4x4
    let tree: ArtTree

    func world(_ p: SIMD3<Float>) -> SIMD3<Float> { let w = frame * SIMD4(p, 1); return SIMD3(w.x, w.y, w.z) }

    /// How far along a ray the grown tree's tap target is, a column round it, or nil.
    func treeHit(from o: SIMD3<Float>, along d: SIMD3<Float>) -> Float? {
        let at = world(VisitorScript.treeAt), flat = d.x * d.x + d.z * d.z
        guard flat > 0 else { return nil }
        // Where the ray passes nearest the trunk.
        let t = ((at.x - o.x) * d.x + (at.z - o.z) * d.z) / flat, p = o + d * t, up = p.y / tree.height
        return t > 0 && (0...1).contains(up) && hypotf(p.x - at.x, p.z - at.z) < 1.2 + (tree.reach * 0.75 - 1.2) * up ? t : nil
    }
}

/// The landing under way, or over.
struct Visitor {
    let rig: VisitorRig
    /// Seconds into it; it keeps counting once all is at rest, for the lights.
    private(set) var time: Float
    private(set) var pose: VisitorScript.Pose
    /// The lights breathe; not with Reduce Motion.
    var breathes = true
    /// How many of the tree's dies are lit.
    var lit = 8
    private var robotYaw: Float = 0, cartYaw: Float = 0, wheels: Float = 0

    init(_ rig: VisitorRig, time: Float) {
        (self.rig, self.time, pose) = (rig, time, VisitorScript.pose(min(time, VisitorScript.end)))
        (robotYaw, cartYaw) = (pose.robot.yaw, pose.cart.yaw)
    }

    var over: Bool { time >= VisitorScript.end }
    /// Nothing moves any more, the turns eased out too.
    var atRest: Bool { time > VisitorScript.end + 3 }
    var grown: Bool { time >= VisitorScript.grownAt }
    /// The meteor swarm's strength: up over the landing, dying away for half a minute after.
    var swarm: Float { min(1, time / 5) * (over ? max(0, 1 - (time - VisitorScript.end) / 30) : 1) }
    /// The drone's loudness at a distance: loud in flight, fading once down.
    func hum(at away: Float) -> Float { (over ? max(0, 0.4 - (time - VisitorScript.end) * 0.1) : 1 - 0.6 * pose.legs) / (1 + away / 25) }
    /// The lamp under the craft.
    func lamp(daylight: Float) -> Float { 60 * max(pose.iris, 0.4 * pose.legs) * (0.55 + 0.45 * (1 - daylight)) }
    var shot: (cam: SIMD3<Float>, look: SIMD3<Float>) {
        let s = VisitorScript.shot(min(time, VisitorScript.end))
        return (rig.world(s.cam), rig.world(s.look))
    }

    /// :param skip: Straight to the end, for Reduce Motion.
    mutating func step(_ dt: Float, skip: Bool) {
        if skip, !over { self = with(Visitor(rig, time: VisitorScript.end)) }
        time += dt
        guard !atRest else { return }
        pose = VisitorScript.pose(min(time, VisitorScript.end))
        robotYaw += remainderf(pose.robot.yaw - robotYaw, 2 * .pi) * min(1, dt * 4)
        cartYaw += remainderf(pose.cart.yaw - cartYaw, 2 * .pi) * min(1, dt * 5)
        wheels = pose.cart.stride ?? wheels
    }

    private func with(_ v: Visitor) -> Visitor {
        var v = v
        (v.breathes, v.lit) = (breathes, lit)
        return v
    }

    /// Where a group stands in its parent's frame, and whether it shows.
    func place(_ n: ExhibitNode) -> (m: simd_float4x4, shown: Bool) {
        let p = pose
        func at(_ position: SIMD3<Float>? = nil, euler: SIMD3<Float>? = nil, scale: SIMD3<Float>? = nil) -> simd_float4x4 {
            ExhibitNode.matrix(position ?? n.position, euler ?? n.euler, scale ?? n.scale)
        }
        func swing(_ k: Float) -> simd_float4x4 { at(euler: SIMD3(0, 0, (p.robot.stride.map { sinf($0) * 0.35 } ?? 0) * k)) }
        switch n.visitor!.part {
        case .craft: return (at(p.saucer, euler: SIMD3(0, 0, p.bank)), true)
        case .leg: return (at(scale: SIMD3(1, max(0.02, p.legs), 1)), true)
        // Each blade slides out along its own bisector and shrinks toward the rim.
        case .blade: return (at(SIMD3(0.75 * VisitorScript.wellR * p.iris, -0.01, 0), scale: SIMD3(repeating: 1 - 0.75 * p.iris)), true)
        case .irisDisc, .visor: return (at(), true)
        case .beam:
            let h = max(0.1, p.saucer.y)
            return (at(SIMD3(p.saucer.x, h / 2, p.saucer.z), scale: SIMD3(1, h, 1)), p.beam > 0.01)
        case .dust: return (at(scale: SIMD3(repeating: 1 + 2.2 * p.dust)), p.dust > 0 && p.dust < 1)
        case .lift: return (at(SIMD3(0, p.lift, 0)), p.iris > 0.05)
        case .shaft: return (at(), p.shaft > 0.01)
        case .robot: return (at(p.robot.at, euler: SIMD3(0, robotYaw, 0)), p.robot.shown)
        case .legL: return (swing(1), true)
        case .legR: return (swing(-1), true)
        case .armL: return (swing(-0.7), true)
        case .armR: return (swing(0.7), true)
        case .sweep: return (at(SIMD3(n.position.x, n.position.y, 0.13 * p.sweep)), p.visor > 0.05)
        case .cart:
            // On the wedge: nose down going out, nose up coming back.
            let onWedge = p.cart.at.y > VisitorScript.paveY + 0.001 && p.cart.at.y < VisitorScript.padTop - 0.001 && hypotf(p.cart.at.x, p.cart.at.z) > 1
            let tilt = atan2f(VisitorScript.padTop - VisitorScript.paveY, 1.6)
            let outward = abs(remainderf(cartYaw + VisitorScript.treeBearing, 2 * .pi)) < .pi / 2
            return (at(p.cart.at, euler: SIMD3(0, cartYaw, onWedge ? (outward ? -tilt : tilt) : 0)), p.cart.shown)
        case .wheel: return (at(euler: SIMD3(0, 0, -wheels)), true)
        case .seedOnCart: return (at(), p.plant == 0)
        case .seed:
            let k = p.plant, way = VisitorScript.treeAt - p.cart.at
            return (at(SIMD3(p.cart.at.x + way.x * k, 1 - k + 4.4 * k * (1 - k), p.cart.at.z + way.z * k)), k > 0 && p.grow < 0.02)
        case .seg:
            let s = rig.tree.segs[n.visitor!.nth], f = ArtTree.grown(p.grow, along: s.along, length: s.length, total: rig.tree.total)
            // Thin while young.
            let r = s.radius * (0.4 + 0.6 * f)
            var m = simd_float4x4(simd_quatf(from: SIMD3(0, 1, 0), to: simd_normalize(s.to - s.from)))
            m.columns.0 *= r; m.columns.1 *= max(1e-4, s.length * f); m.columns.2 *= r
            m.columns.3 = SIMD4(s.from, 1)
            return (m, f > 0)
        case .via:
            let v = rig.tree.vias[n.visitor!.nth], f = ArtTree.grown(p.grow, along: v.along, length: 0.4, total: rig.tree.total)
            return (ExhibitNode.matrix(v.at, .zero, SIMD3(repeating: max(1e-4, v.size * f))), f > 0)
        case .die:
            let l = rig.tree.leaves[n.visitor!.nth], f = ArtTree.grown(p.grow, along: l.along, length: 0.8, total: rig.tree.total)
            return (ExhibitNode.matrix(l.at, SIMD3(.pi / 4, l.spin, .pi / 4), SIMD3(repeating: max(1e-4, l.size * f))), f > 0)
        }
    }

    private static let mint = ForestExport.hexColor("#7fbfa8"), green = ForestExport.hexColor("#2f8f74")
    private static let via = (off: ForestExport.hexColor("#5a4a26"), on: ForestExport.hexColor("#f6dc96"))
    private static let die = (off: ForestExport.hexColor("#123a2f"), on: ForestExport.hexColor("#45e0ae"))

    /// The dies the reading has lit.
    var litDies: Set<Int> { Set(rig.tree.order.prefix(lit)) }

    /// A part's color and opacity now, where the script sets them.
    ///
    /// :param tag: Which of the lights that take turns it is, "rim0" to "rim5" or "under0" to "under2".
    func color(_ n: ExhibitNode, tag: String, of color: SIMD4<Float>, litDies: Set<Int>) -> SIMD4<Float> {
        func faded(_ a: Float) -> SIMD4<Float> { SIMD4(color.x, color.y, color.z, a) }
        func powered(_ c: (off: SIMD3<Float>, on: SIMD3<Float>), _ along: Float, lit: Bool = true) -> SIMD4<Float> {
            let k = lit ? ArtTree.power(time - VisitorScript.grownAt, along: along, total: rig.tree.total, breathe: breathes) : 0
            return SIMD4(c.off + (c.on - c.off) * k, 1)
        }
        if let k = Int(String(tag.last ?? " ")) {
            if tag.hasPrefix("rim") {
                // A chase round the rim in flight, a slow blink once down.
                let turn = (k + Int(breathes ? time * (over ? 2 : 14) : 0)) % 6
                return SIMD4((turn == 0 ? SIMD3(1, 1, 1) : turn < 3 ? Self.mint : Self.green) * (turn > 3 ? 0.35 : 1), 1)
            }
            // A wave running out from the shaft, or a slow breath at rest.
            let level = over ? 0.6 + (breathes ? 0.2 * sinf(time * 0.8) : 0) : 0.35 + 0.65 * max(0, cosf(time * 3 - Float(k) * 1.1))
            return SIMD4(Self.mint * level, 1)
        }
        switch n.visitor!.part {
        case .irisDisc: return faded(0.9 * pose.iris * (1 - pose.shaft * 0.7))
        // Half the game's: the exposure here lifts them, most at night.
        case .beam: return faded(0.08 * pose.beam)
        case .shaft: return faded(0.08 * pose.shaft)
        case .dust: return faded(0.35 * (1 - pose.dust))
        // Over the dark head, so dimmer is as good as clearer.
        case .visor: return SIMD4(SIMD3(color.x, color.y, color.z) * (0.15 + 0.85 * pose.visor), 1)
        case .via: return powered(Self.via, rig.tree.vias[n.visitor!.nth].along)
        case .die: return powered(Self.die, rig.tree.leaves[n.visitor!.nth].along, lit: litDies.contains(n.visitor!.nth))
        default: return color
        }
    }
}

extension Exhibit {
    /// The visitor, with a group for each piece of its tree, which share three shapes.
    func growing(_ rig: VisitorRig, lights: [ExhibitLight]) -> Exhibit {
        var nodes = nodes, parts = parts.filter { $0.node >= 0 }
        let at = rig.frame * Builder.translate(VisitorScript.treeAt)
        for (part, count) in [(VisitorPart.seg, rig.tree.segs.count), (.via, rig.tree.vias.count), (.die, rig.tree.leaves.count)] {
            guard var shape = self.parts.first(where: { $0.tag == part.rawValue }) else { continue }
            for i in 0..<count {
                shape.node = nodes.count
                parts.append(shape)
                nodes.append(ExhibitNode(parent: -1, frame: at, position: .zero, euler: .zero, scale: SIMD3(1, 1, 1), kind: .visitor, rate: .zero,
                                         gustX: nil, sock: .zero, visitor: (part, i)))
            }
        }
        // Half the game's metal: its painted sky and its lamp's glints light its copper; the real sky leaves it brown.
        let materials = materials.map { var m = $0; m.metalness /= 2; return m }
        // Round the field, tree and all.
        return Exhibit(id: id, year: nil, x: x, z: z, nodes: nodes, materials: materials, parts: parts, lights: lights, visitor: rig, center: SIMD3(x, 6, z), radius: 32)
    }

    /// Every group's world matrix, parents first, and whether it shows.
    func poses(_ v: Visitor) -> (world: [simd_float4x4], shown: [Bool]) {
        var world: [simd_float4x4] = [], shown: [Bool] = []
        for n in nodes {
            let (m, on) = v.place(n)
            world.append((n.parent >= 0 ? world[n.parent] : matrix_identity_float4x4) * n.frame * m)
            shown.append(on && (n.parent < 0 || shown[n.parent]))
        }
        return (world, shown)
    }
}
