// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The Forest's ten exhibits, as export_exhibits.mjs writes them from the game's own components:
// meshes grouped by material, the still ones in world space, the moving ones in their group's
// frame, and the rule each moving group turns by. The rules are the game's (WindSculptures.tsx,
// windRotors.ts, Mysterium.tsx), written here as functions of time so last frame's pose, for
// motion vectors, is one more call.

import Foundation
import simd

struct ExhibitMaterial {
    /// Linear rgb, and opacity, with the lamps up (SkyLook.lamps); and by day. They differ for the
    /// floodlights' lenses and pools.
    var color: SIMD4<Float>
    var dayColor: SIMD4<Float>
    /// Linear rgb times intensity, when lit (SkyLook.isLit) and by day.
    var emissive: SIMD3<Float>
    var dayEmissive: SIMD3<Float>
    var metalness: Float
    var roughness: Float
    /// three.js side: 0 front, 1 back, 2 both.
    var side: Int
    /// MeshBasicMaterial: no lighting.
    var unlit: Bool
    var additive: Bool
    /// The game's floodlight (Uplights.tsx) with the lamps up: linear rgb times strength, and its 1/e height in meters.
    var uplight: SIMD4<Float>?
    /// The beacon's red light, blinking at night (WindSculptures.tsx Beacon).
    var beacon: SIMD3<Float>?
    /// Image files in the export; nil where the material has none.
    var map: String?
    var normalMap: String?
    var metalRoughMap: String?
    var normalScale = SIMD2<Float>(1, 1)
    /// The game paints this texture on a canvas at runtime; it is not in the export, and the
    /// color takes the canvas's background instead.
    var canvas: Bool
    /// What the game draws on that canvas, recorded by the export, for Canvas.swift to replay.
    var drawing: CanvasDrawing?
    /// It blinks by day too: the airship's tail light (Flyover.tsx STROBE).
    var strobe = false
}

struct ExhibitNode {
    /// `cart` is the cart's body, which Cart.swift places; `visitor` is Visitor.swift's; `flyover`
    /// is the Cyberwing, which Flyover.swift flies.
    enum Kind { case spin, vane, swivel, hinge, cart, visitor, flyover }
    let parent: Int
    /// The parent's frame: the world's, or the moving parent's.
    let frame: simd_float4x4
    let position: SIMD3<Float>
    let euler: SIMD3<Float>
    let scale: SIMD3<Float>
    let kind: Kind
    /// Radians a second about x, y, z (three.js Euler XYZ), times the gust when gustX is set.
    let rate: SIMD3<Float>
    let gustX: Float?
    /// The sock's droop, radians, slack and full.
    let sock: SIMD2<Float>
    /// Which of the visitor's groups it is, and which of those by that name.
    var visitor: (part: VisitorPart, nth: Int)?

    static func matrix(_ position: SIMD3<Float>, _ e: SIMD3<Float>, _ scale: SIMD3<Float>) -> simd_float4x4 {
        // three.js Euler XYZ: R = Rx * Ry * Rz.
        var m = simd_float4x4(simd_quatf(angle: e.x, axis: SIMD3(1, 0, 0)) * simd_quatf(angle: e.y, axis: SIMD3(0, 1, 0))
                              * simd_quatf(angle: e.z, axis: SIMD3(0, 0, 1)))
        m.columns.0 *= scale.x; m.columns.1 *= scale.y; m.columns.2 *= scale.z
        m.columns.3 = SIMD4(position, 1)
        return m
    }
}

struct ExhibitPart {
    let mesh: MeshArrays
    var node: Int
    let material: Int
    /// The visitor's: which of its lights or of its tree's shapes it is.
    var tag = ""
    var casts: Bool { tag != "via" && tag != "die" }
}

struct ExhibitLight {
    let pos: SIMD3<Float>
    let color: SIMD3<Float>
    let intensity: Float
    let distance: Float
}

struct Exhibit {
    let id: String
    /// The year it comes into the timeline; nil stands throughout.
    let year: Int?
    let x: Float, z: Float
    let nodes: [ExhibitNode]
    let materials: [ExhibitMaterial]
    let parts: [ExhibitPart]
    /// Point lights, on at night.
    let lights: [ExhibitLight]
    /// Floodlight strength here against the game's, per exhibit. The helical rotor's stainless
    /// blades read too bright at night (Eric, 2026-12-05), and so do the Darrieus
    /// and the Savonius (2026-12-06).
    static let uplightScale: [String: Float] = ["helix": 0.6, "darrieus": 0.4, "savonius": 0.4]

    /// The lantern cart: its nodes are in its own frame, and turn by the meter, not the second.
    var isCart: Bool { id == "cart" }
    /// The visitor event's craft and what it brings, there only while the event is on.
    var visitor: VisitorRig?
    /// The Cyberwing: what its flights clear and where it lands. Its nodes, the craft and the crate it
    /// leaves, are in their own frames, which Flyover.swift places.
    var flyover: FlyoverWorld?

    /// The bounding sphere of every part at rest, for the frustum test.
    let center: SIMD3<Float>
    let radius: Float

    // --- the game's wind (windRotors.ts) ---

    static func gust(_ t: Float, _ x: Float) -> Float { 0.65 + 0.35 * sinf(t * 0.35 + x * 0.02) }
    /// The gust's integral from 0 to t: how far a gusted spinner has turned per unit rate.
    static func gustTurn(_ t: Float, _ x: Float) -> Float { 0.65 * t - (cosf(t * 0.35 + x * 0.02) - cosf(x * 0.02)) }
    static func sockFill(_ g: Float) -> Float { min(1, max(0, (g - 0.3) / 0.7)) }
    /// Where the vane points at time t. The game eases it toward windHeading at VANE_FOLLOW (0.8 a
    /// second); for windHeading's two slow sines that lag is exact in closed form: each sine
    /// through 1 / (1 + s / k), scaled by 1 / sqrt(1 + (w / k)^2) and delayed by atan(w / k).
    static func vaneHeading(_ t: Float) -> Float {
        let k: Float = 0.8
        func lagged(_ a: Float, _ w: Float, _ phase: Float) -> Float {
            a / sqrtf(1 + (w / k) * (w / k)) * sinf(w * t + phase - atanf(w / k))
        }
        return atan2f(0.37, 0.93) + lagged(0.3, 0.021, 0) + lagged(0.12, 0.083, 1.7)
    }

    /// A node's rotation (three.js Euler XYZ) at time t.
    func euler(_ n: ExhibitNode, _ t: Float) -> SIMD3<Float> {
        let g = Self.gust(t, n.gustX ?? x)
        let yaw = -Self.vaneHeading(t)
        switch n.kind {
        case .spin:
            return n.euler + n.rate * (n.gustX.map { Self.gustTurn(t, $0) } ?? t)
        case .vane:
            return SIMD3(0, yaw + 0.04 * sinf(t * 1.7), 0)
        case .swivel:
            return SIMD3(0, yaw + 0.05 * Self.sockFill(g) * sinf(t * 5.3), 0)
        case .cart, .visitor, .flyover:
            return .zero
        case .hinge:
            let fill = Self.sockFill(g)
            let droop = n.sock.x + (n.sock.y - n.sock.x) * fill
            return SIMD3(0, 0, -(droop + 0.03 * fill * sinf(t * 7.1)))
        }
    }

    /// Every node's world matrix at time t, parents first.
    func poses(_ t: Float) -> [simd_float4x4] {
        var world: [simd_float4x4] = []
        world.reserveCapacity(nodes.count)
        for n in nodes {
            let local = ExhibitNode.matrix(n.position, euler(n, t), n.scale)
            let parent = n.parent >= 0 ? world[n.parent] * n.frame : n.frame
            world.append(parent * local)
        }
        return world
    }
}

extension ForestExport {
    /// The manifest's exhibits (export_exhibits.mjs), with their arrays.
    func loadExhibits() throws -> [Exhibit] {
        func f(_ a: Any?) -> Float { Float(a as? Double ?? 0) }
        func v3(_ a: Any?) -> SIMD3<Float> { let l = a as? [Double] ?? [0, 0, 0]; return SIMD3(Float(l[0]), Float(l[1]), Float(l[2])) }
        func lin(_ hex: Any?) -> SIMD3<Float> { Self.hexColor(hex as? String ?? "#000000") }
        func lights(_ e: [String: Any]) -> [ExhibitLight] {
            (e["lights"] as? [[String: Any]] ?? []).map {
                ExhibitLight(pos: v3($0["pos"]), color: lin($0["color"]), intensity: f($0["intensity"]), distance: f($0["distance"]))
            }
        }
        var out: [Exhibit] = []
        func matrix(_ a: Any?) -> simd_float4x4 {
            let fr = (a as! [Double]).map(Float.init)
            return simd_float4x4(columns: (SIMD4(fr[0], fr[1], fr[2], fr[3]), SIMD4(fr[4], fr[5], fr[6], fr[7]),
                                           SIMD4(fr[8], fr[9], fr[10], fr[11]), SIMD4(fr[12], fr[13], fr[14], fr[15])))
        }
        for e in (manifest["exhibits"] as? [[String: Any]] ?? []) + [manifest["visitor"] as? [String: Any]].compactMap({ $0 }) {
            let id = e["id"] as! String
            let nodes = (e["nodes"] as! [[String: Any]]).map { n -> ExhibitNode in
                let kind: ExhibitNode.Kind = switch n["kind"] as! String {
                case "vane": .vane
                case "swivel": .swivel
                case "hinge": .hinge
                case "cart": .cart
                case "visitor": .visitor
                case "flyover": .flyover
                default: .spin
                }
                let sock = (n["sock"] as? [Double]) ?? [0, 0]
                return ExhibitNode(parent: n["parent"] as! Int, frame: matrix(n["frame"]), position: v3(n["position"]), euler: v3(n["euler"]),
                                   scale: v3(n["scale"]), kind: kind, rate: n["rate"] == nil ? .zero : v3(n["rate"]),
                                   gustX: (n["gustX"] as? Double).map(Float.init), sock: SIMD2(Float(sock[0]), Float(sock[1])),
                                   visitor: (n["name"] as? String).flatMap(VisitorPart.init).map { ($0, n["nth"] as! Int) })
            }
            let materials = (e["materials"] as! [[String: Any]]).map { m -> ExhibitMaterial in
                func tex(_ k: String) -> [String: Any]? { m[k] as? [String: Any] }
                let up = m["uplight"] as? [String: Any]
                let ns = m["normalScale"] as? [Double]
                let beacon = m["beacon"] as? Bool ?? false
                // What the day changes (export_exhibits.mjs lampsOf).
                let day = m["day"] as? [String: Any] ?? m
                // A canvas map: replayed from its recorded drawing, or, in an export from before
                // drawings were recorded, its background color stands in for it.
                let drawing = CanvasDrawing(tex("map")?["drawing"] as? [String: Any])
                let fill = drawing == nil ? (tex("map")?["fill"] as? String).map { Self.hexColor($0) } ?? SIMD3<Float>(1, 1, 1) : SIMD3<Float>(1, 1, 1)
                return ExhibitMaterial(
                    color: SIMD4(lin(m["color"]) * fill, f(m["opacity"])),
                    dayColor: SIMD4(lin(day["color"]) * fill, f(day["opacity"])),
                    emissive: beacon ? .zero : lin(m["emissive"]) * f(m["emissiveIntensity"]),
                    dayEmissive: beacon ? .zero : lin(day["emissive"]) * f(day["emissiveIntensity"]),
                    metalness: f(m["metalness"]), roughness: f(m["roughness"]), side: m["side"] as? Int ?? 0,
                    unlit: m["type"] as? String == "MeshBasicMaterial", additive: m["additive"] as? Bool ?? false,
                    uplight: up.flatMap { u in
                        f(u["strength"]) > 0 ? SIMD4(lin(u["color"]) * f(u["strength"]) * (Exhibit.uplightScale[id] ?? 1), f(u["falloff"])) : nil
                    },
                    beacon: beacon ? lin(m["emissive"]) : nil,
                    map: tex("map")?["image"] as? String, normalMap: tex("normalMap")?["image"] as? String,
                    metalRoughMap: (tex("metalnessMap") ?? tex("roughnessMap"))?["image"] as? String,
                    normalScale: ns.map { SIMD2(Float($0[0]), Float($0[1])) } ?? SIMD2(1, 1),
                    canvas: ["map", "normalMap"].contains { tex($0)?["canvas"] as? Bool ?? false }, drawing: drawing,
                    strobe: m["strobe"] as? Bool ?? false)
            }
            var lo = SIMD3<Float>(repeating: .infinity), hi = -lo
            let parts = try (e["parts"] as! [[String: Any]]).map { p -> ExhibitPart in
                let name = p["name"] as! String
                let mesh = MeshArrays(pos: try array("\(name)_pos"), normal: try array("\(name)_normal"),
                                      uv: p["uv"] as? Bool == true ? try array("\(name)_uv") : nil, index: try array("\(name)_index"))
                return ExhibitPart(mesh: mesh, node: p["node"] as! Int, material: p["material"] as! Int, tag: p["tag"] as? String ?? "")
            }
            let ex0 = Exhibit(id: id, year: e["year"] as? Int, x: f(e["x"]), z: f(e["z"]), nodes: nodes, materials: materials, parts: parts, lights: [],
                              center: .zero, radius: 0)
            if e["tree"] != nil {
                let tree = try JSONDecoder().decode(ArtTree.self, from: JSONSerialization.data(withJSONObject: e["tree"]!))
                out.append(ex0.growing(VisitorRig(frame: matrix(e["frame"]), tree: tree), lights: lights(e)))
                continue
            }
            let rest = ex0.poses(0)
            for p in parts {
                let m = p.node >= 0 ? rest[p.node] : matrix_identity_float4x4
                for i in stride(from: 0, to: p.mesh.pos.count, by: 3) {
                    let w = m * SIMD4(p.mesh.pos[i], p.mesh.pos[i + 1], p.mesh.pos[i + 2], 1)
                    lo = simd_min(lo, SIMD3(w.x, w.y, w.z)); hi = simd_max(hi, SIMD3(w.x, w.y, w.z))
                }
            }
            var ex = Exhibit(id: id, year: ex0.year, x: ex0.x, z: ex0.z, nodes: nodes, materials: materials, parts: parts, lights: lights(e),
                             center: (lo + hi) / 2, radius: simd_length(hi - lo) / 2)
            if let w = e["flyover"] as? [String: Any] {
                ex.flyover = FlyoverWorld(radius: f(w["radius"]), redwoodTop: f(w["redwoodTop"]), treeTop: f(w["treeTop"]))
                if let p = w["pad"] as? [String: Any], let c = p["crate"] as? [Any], c.count == 3 {
                    ex.flyover?.pad = FlyoverPad(x: f(p["x"]), z: f(p["z"]), top: f(p["top"]), crate: SIMD3(f(c[0]), f(c[1]), f(c[2])), crateYaw: f(p["crateYaw"]))
                }
                if let m = w["mast"] as? [String: Any], let c = m["crate"] as? [Any], c.count == 3 {
                    ex.flyover?.mast = FlyoverMast(x: f(m["x"]), z: f(m["z"]), base: f(m["base"]), top: f(m["top"]),
                                                   crate: SIMD3(f(c[0]), f(c[1]), f(c[2])), crateYaw: f(m["crateYaw"]))
                }
            }
            out.append(ex)
        }
        return out
    }
}
