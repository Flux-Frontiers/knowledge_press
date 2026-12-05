// Reads a forest3d export: manifest.json plus one raw little-endian array per .bin file.
// The format is web/scripts/forest3d/README.md; the sprays section is the input contract.
// Coordinates are the game's: three.js, Y-up, meters.

import Foundation
import simd

struct ExportError: Error, CustomStringConvertible {
    let description: String
}

/// One passage leaf's spray, as the GPU reads it (Shaders.metal `Spray`).
struct GPUSpray {
    /// Position with the lift added, and the spray's uniform scale (leaf scale y times reach).
    var posScale: SIMD4<Float>
    /// The passage leaf's rotation, x, y, z, w.
    var quat: SIMD4<Float>
    /// Linear season color; w unused.
    var color: SIMD4<Float>
    /// Prototype slot: species slot times variants plus variant.
    var proto: UInt32
    /// Bounding sphere radius about posScale.xyz, meters.
    var radius: Float
    /// Species slot (index into ForestExport.species).
    var species: UInt32
    /// Meters posScale.y stands above the passage leaf: the wind sways a spray by its leaf.
    var lift: Float
}

/// One leaf of a spray prototype (Shaders.metal `ProtoLeaf`), in the passage leaf's frame.
struct GPUProtoLeaf {
    var posShade: SIMD4<Float>   // x, y, z, shade 0...1
    var quat: SIMD4<Float>       // x, y, z, w
    var scale: SIMD4<Float>      // x, y, z, 0
}

/// A plain indexed mesh: position, normal, uv.
struct MeshArrays {
    var pos: [Float]
    var normal: [Float]?
    var uv: [Float]?
    var alpha: [Float]?
    var index: [UInt32]
}

struct Grove {
    let id: Int
    let species: String
    let center: SIMD3<Float>
    /// Bounding sphere radius of every spray in the grove.
    let radius: Float
    /// First spray of the grove in the spray buffer, and how many.
    let sprayStart: Int
    let sprayCount: Int
    var bark: MeshArrays?
}

final class ForestExport {
    let dir: URL
    let manifest: [String: Any]
    let files: [String: [String: Any]]

    let perLeaf: Int
    /// Leaves each species draws of a spray's perLeaf, in `species` order: the first that many
    /// (export.mjs --leaf-area); perLeaf for every species in an export without it.
    let drawn: [Int]
    let variants: Int
    let reach: Float
    /// Species in prototype-slot order.
    let species: [String]
    /// Leaf outline per species: x, y pairs (z is 0) and triangle indices.
    var shapes: [String: (xy: [Float], index: [UInt32])] = [:]
    var protos: [GPUProtoLeaf] = []
    var sprays: [GPUSpray] = []
    var groves: [Grove] = []
    var redwoodBark: MeshArrays?
    /// The redwood's needle sprays: textured cards, one per spray.
    struct Card { var pos: SIMD3<Float>; var quat: simd_quatf; var scale: SIMD3<Float>; var color: SIMD3<Float> }
    var redwoodCards: [Card] = []
    /// The card: 4 corners (x, y, z), uvs, 6 indices; and its RGBA texture, rows top first.
    var cardMesh: MeshArrays?
    var cardRGBA: [UInt8] = []
    var cardSize = (0, 0)
    var roads: [MeshArrays] = []
    var groveGrounds: [(mesh: MeshArrays, color: SIMD3<Float>)] = []
    let groundColor: SIMD3<Float>
    let barkTint: SIMD3<Float>
    let sunDir: SIMD3<Float>
    let sunColor: SIMD3<Float>
    let sunIntensity: Float
    let worldRadius: Float
    let texturesDir: URL
    let home: (x: Float, z: Float, yaw: Float)

    init(dir: URL) throws {
        self.dir = dir
        let data = try Data(contentsOf: dir.appendingPathComponent("manifest.json"))
        guard let m = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ExportError(description: "manifest.json is not an object")
        }
        manifest = m
        files = m["files"] as? [String: [String: Any]] ?? [:]
        guard let sp = m["sprays"] as? [String: Any] else {
            throw ExportError(description: "this export has no sprays: run export.mjs with --sprays N")
        }
        perLeaf = sp["perLeaf"] as! Int
        variants = sp["variants"] as! Int
        reach = Float(sp["reach"] as! Double)
        let spSpecies = sp["species"] as! [String: Any]
        species = spSpecies.keys.sorted()
        let n = perLeaf
        drawn = species.map { name in
            max(1, min((spSpecies[name] as? [String: Any])?["leaves"] as? Int ?? n, n))
        }

        groundColor = Self.vec3(m["ground"])
        barkTint = Self.vec3(m["barkTint"])
        let sky = m["sky"] as! [String: Any]
        let light = sky["light"] as! [String: Any]
        sunDir = simd_normalize(Self.vec3(light["dir"]))
        sunColor = Self.hexColor(light["color"] as! String)
        sunIntensity = Float(light["intensity"] as! Double)
        worldRadius = Float(m["worldRadius"] as! Double)
        texturesDir = URL(fileURLWithPath: m["textures"] as! String)
        let h = m["home"] as! [String: Double]
        home = (Float(h["x"]!), Float(h["z"]!), Float(h["yaw"]!))

        for name in m["leafShapes"] as! [String] {
            let p: [Float] = try array("shape_\(name)_pos")
            var xy = [Float]()
            xy.reserveCapacity(p.count / 3 * 2)
            for i in stride(from: 0, to: p.count, by: 3) { xy.append(p[i]); xy.append(p[i + 1]) }
            shapes[name] = (xy, try array("shape_\(name)_index"))
        }
        try loadProtos()
        try loadGroves()
        if files["redwood_bark_pos"] != nil {
            redwoodBark = MeshArrays(pos: try array("redwood_bark_pos"), normal: try array("redwood_bark_normal"),
                                     uv: try array("redwood_bark_uv"), index: try array("redwood_bark_index"))
        }
        if files["redwood_spray_pos"] != nil {
            let p: [Float] = try array("redwood_spray_pos"), q: [Float] = try array("redwood_spray_quat")
            let s: [Float] = try array("redwood_spray_scale"), c: [Float] = try array("redwood_spray_color")
            for i in 0..<(p.count / 3) {
                redwoodCards.append(Card(
                    pos: SIMD3(p[i * 3], p[i * 3 + 1], p[i * 3 + 2]),
                    quat: simd_quatf(ix: q[i * 4 + 1], iy: q[i * 4 + 2], iz: q[i * 4 + 3], r: q[i * 4]),
                    scale: SIMD3(s[i * 3], s[i * 3 + 1], s[i * 3 + 2]),
                    color: SIMD3(c[i * 3], c[i * 3 + 1], c[i * 3 + 2])))
            }
            cardMesh = MeshArrays(pos: try array("spray_card_pos"), uv: try array("spray_card_uv"), index: try array("spray_card_index"))
            cardRGBA = try array("redwood_spray_rgba")
            let size = (m["redwood"] as! [String: Any])["spraySize"] as! [Int]
            cardSize = (size[0], size[1])
        }
        for name in m["roads"] as? [String] ?? [] {
            roads.append(MeshArrays(pos: try array("\(name)_pos"), uv: try array("\(name)_uv"), index: try array("\(name)_index")))
        }
        for g in m["groves"] as? [[String: Any]] ?? [] {
            let name = g["name"] as! String
            guard files["\(name)_pos"] != nil else { continue }
            let mesh = MeshArrays(pos: try array("\(name)_pos"), uv: try array("\(name)_uv"),
                                  alpha: try array("\(name)_alpha"), index: try array("\(name)_index"))
            groveGrounds.append((mesh, Self.vec3(g["color"])))
        }
    }

    /// Total spray leaves at full density.
    var fullLeaves: Int { sprays.count * perLeaf }

    private func loadProtos() throws {
        protos.reserveCapacity(species.count * variants * perLeaf)
        for name in species {
            for v in 0..<variants {
                let p: [Float] = try array("spray_\(name)_\(v)_pos")
                let q: [Float] = try array("spray_\(name)_\(v)_quat")
                let s: [Float] = try array("spray_\(name)_\(v)_scale")
                let shade: [UInt8] = try array("spray_\(name)_\(v)_shade")
                guard shade.count == perLeaf else {
                    throw ExportError(description: "spray_\(name)_\(v) has \(shade.count) leaves, manifest says \(perLeaf)")
                }
                for r in 0..<perLeaf {
                    protos.append(GPUProtoLeaf(
                        posShade: SIMD4(p[r * 3], p[r * 3 + 1], p[r * 3 + 2], Float(shade[r]) / 255),
                        // Exported w, x, y, z; the GPU wants x, y, z, w.
                        quat: SIMD4(q[r * 4 + 1], q[r * 4 + 2], q[r * 4 + 3], q[r * 4]),
                        scale: SIMD4(s[r * 3], s[r * 3 + 1], s[r * 3 + 2], 0)))
                }
            }
        }
    }

    private func loadGroves() throws {
        for c in manifest["chunks"] as! [[String: Any]] {
            let id = c["id"] as! Int
            let name = c["species"] as! String
            guard let slot = species.firstIndex(of: name) else {
                throw ExportError(description: "grove \(id): species \(name) has no prototypes")
            }
            let pos: [Float] = try array("leaf_\(id)_pos")
            let quat: [Float] = try array("leaf_\(id)_quat")
            let scale: [Float] = try array("leaf_\(id)_scale")
            let color: [Float] = try array("leaf_\(id)_color")
            let variant: [UInt8] = try array("leaf_\(id)_variant")
            let lift: [Float] = try array("leaf_\(id)_lift")
            let n = variant.count
            let start = sprays.count
            var lo = SIMD3<Float>(repeating: .infinity), hi = SIMD3<Float>(repeating: -.infinity)
            var maxReach: Float = 0
            let protoRadius = Float(((manifest["sprays"] as! [String: Any])["species"] as! [String: [String: Any]])[name]!["radius"] as! Double)
            for i in 0..<n {
                let s = scale[i * 3 + 1] * reach
                let p = SIMD3(pos[i * 3], pos[i * 3 + 1] + lift[i], pos[i * 3 + 2])
                lo = simd_min(lo, p); hi = simd_max(hi, p)
                maxReach = max(maxReach, s * protoRadius)
                sprays.append(GPUSpray(
                    posScale: SIMD4(p, s),
                    quat: SIMD4(quat[i * 4 + 1], quat[i * 4 + 2], quat[i * 4 + 3], quat[i * 4]),
                    color: SIMD4(color[i * 3], color[i * 3 + 1], color[i * 3 + 2], 0),
                    proto: UInt32(slot * variants + Int(variant[i])),
                    radius: s * protoRadius, species: UInt32(slot), lift: lift[i]))
            }
            let center = (lo + hi) / 2
            var bark: MeshArrays?
            if files["bark_\(id)_pos"] != nil {
                bark = MeshArrays(pos: try array("bark_\(id)_pos"), normal: try array("bark_\(id)_normal"),
                                  uv: try array("bark_\(id)_uv"), index: try array("bark_\(id)_index"))
            }
            groves.append(Grove(id: id, species: name, center: center,
                                radius: simd_length(hi - lo) / 2 + maxReach,
                                sprayStart: start, sprayCount: n, bark: bark))
        }
    }

    /// Reads one .bin as a typed array, checking its length against the manifest.
    func array<T>(_ name: String) throws -> [T] {
        guard let meta = files[name], let length = meta["length"] as? Int else {
            throw ExportError(description: "\(name) is not in the manifest")
        }
        let data = try Data(contentsOf: dir.appendingPathComponent("\(name).bin"), options: .alwaysMapped)
        guard data.count == length * MemoryLayout<T>.stride else {
            throw ExportError(description: "\(name).bin is \(data.count) bytes, manifest says \(length) x \(MemoryLayout<T>.stride)")
        }
        return data.withUnsafeBytes { Array($0.bindMemory(to: T.self)) }
    }

    private static func vec3(_ any: Any?) -> SIMD3<Float> {
        let a = any as! [Double]
        return SIMD3(Float(a[0]), Float(a[1]), Float(a[2]))
    }

    /// An sRGB hex color as linear floats.
    private static func hexColor(_ hex: String) -> SIMD3<Float> {
        let v = UInt32(hex.dropFirst(), radix: 16) ?? 0xffffff
        func lin(_ c: UInt32) -> Float {
            let s = Float(c) / 255
            return s <= 0.04045 ? s / 12.92 : powf((s + 0.055) / 1.055, 2.4)
        }
        return SIMD3(lin(v >> 16 & 0xff), lin(v >> 8 & 0xff), lin(v & 0xff))
    }

    /// One spray leaf in world space, composed on the CPU as the vertex shader does:
    /// for checking against twigSpray.ts flattenSprays.
    func worldLeaf(spray: Int, rank r: Int) -> (pos: SIMD3<Float>, quat: simd_quatf, scale: SIMD3<Float>) {
        let s = sprays[spray]
        let p = protos[Int(s.proto) * perLeaf + r]
        let q = simd_quatf(ix: s.quat.x, iy: s.quat.y, iz: s.quat.z, r: s.quat.w)
        let qp = simd_quatf(ix: p.quat.x, iy: p.quat.y, iz: p.quat.z, r: p.quat.w)
        let scale = s.posScale.w
        let pos = SIMD3(s.posScale.x, s.posScale.y, s.posScale.z) + q.act(SIMD3(p.posShade.x, p.posShade.y, p.posShade.z) * scale)
        return (pos, q * qp, SIMD3(p.scale.x, p.scale.y, p.scale.z) * scale)
    }
}
