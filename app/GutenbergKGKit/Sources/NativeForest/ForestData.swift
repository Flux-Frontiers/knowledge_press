// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// Reads a forest3d export: manifest.json plus one raw little-endian array per .bin file.
// The format is web/scripts/forest3d/README.md; the sprays section is the input contract.
// Coordinates are the game's: three.js, Y-up, meters.

import Foundation
import simd

public struct ExportError: Error, CustomStringConvertible {
    public let description: String

    public init(description: String) { self.description = description }
}

/// One passage leaf's spray, as the GPU reads it (Shaders.metal `Spray`).
public struct GPUSpray {
    /// Position with the lift added, and the spray's uniform scale (leaf scale y times reach).
    var posScale: SIMD4<Float>
    /// The passage leaf's rotation, x, y, z, w.
    var quat: SIMD4<Float>
    /// Linear season color; w the leaf's keep value: the seasons whose density is above it show
    /// it (Trees.tsx keepLeaf), and an evergreen's is -1.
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

public struct Grove {
    public let id: Int
    public let species: String
    let center: SIMD3<Float>
    /// Bounding sphere radius of every spray in the grove.
    let radius: Float
    /// First spray of the grove in the spray buffer, and how many.
    public let sprayStart: Int
    public let sprayCount: Int
    var bark: MeshArrays?
}

/// One season's look (seasons.ts, as Trees.tsx, World.tsx and forestFloor.ts apply it), as
/// export.mjs bakes every season: what the viewer swaps when the season changes.
public struct SeasonLook {
    /// Share of the broadleaf leaves the season shows; a spray shows when its keep is under it.
    var density: Float
    var ground: SIMD3<Float>
    var barkTint: SIMD3<Float>
    /// Linear colors, one per spray, grass tuft, rock, redwood card and grove patch, in load order.
    var sprays: [SIMD3<Float>]
    var grass: [SIMD3<Float>]
    var rocks: [SIMD3<Float>]
    var cards: [SIMD3<Float>]
    var groves: [SIMD3<Float>]
}

/// The sky at one time of day (sky.ts skyState); export.mjs bakes every one the game's HUD steps
/// through, and the viewer swaps them.
public struct SkyLook {
    /// The one light: the sun by day, the moon by night, or faint starlight with neither up.
    let lightDir: SIMD3<Float>
    let lightColor: SIMD3<Float>
    let lightIntensity: Float
    /// Whether the light casts shadows: the sun and the moon do; made-up starlight does not.
    let lightCasts: Bool
    /// The bodies themselves.
    let sunDir: SIMD3<Float>
    let moonDir: SIMD3<Float>
    let moonFraction: Float
    /// 0 at night, 1 in full day; and the sunrise or sunset glow, 0 to 1.
    let daylight: Float
    let warmth: Float
    /// The Yale Bright Star catalog turned to this moment, then the planets: world direction and magnitude.
    let stars: [SIMD4<Float>]
    /// Degrees, for which meteor showers are on; and each of ForestExport.showers' radiants.
    let solarLon: Float
    let radiants: [SIMD3<Float>]
    /// How much this is a morning and an evening sky, 0 to 1 (SkyMoment).
    var morning = 0.0, evening = 0.0

    /// How far the lamps are up, and whether the point lights, beacons and glowing brass are on.
    var lamps: Float { Float(Self.lamps(daylight: Double(daylight), evening: evening).up) }
    var isLit: Bool { Self.lamps(daylight: Double(daylight), evening: evening).lit }
    /// Off by day, full once the sky is dark. In the evening they come on sooner, from the sun 6
    /// degrees up to full at 4, where Dusk starts (sky.ts lamps).
    static func lamps(daylight: Double, evening: Double) -> (up: Double, lit: Bool) {
        func ramp(_ from: Double, _ over: Double) -> Double { min(1, max(0, (from - daylight) / over)) }
        let dusk = evening > 0 ? ramp(0.96, 0.1) : 0
        return (max(ramp(0.6, 0.45), dusk), daylight < 0.3 || dusk > 0.5)
    }
    /// The game's timeOfDay (store.ts readSky), which Night Owl goes by.
    var isNight: Bool { daylight < 0.3 }
}

public final class ForestExport {
    public let dir: URL
    let manifest: [String: Any]
    let files: [String: [String: Any]]

    public let perLeaf: Int
    /// Leaves each species draws of a spray's perLeaf, in `species` order: the first that many
    /// (export.mjs --leaf-area); perLeaf for every species in an export without it.
    let drawn: [Int]
    /// Each species' leaf length in meters, in `species` order (0.15 in an export without it).
    let leafSizes: [Float]
    let variants: Int
    public let reach: Float
    /// Species in prototype-slot order.
    let species: [String]
    /// Leaf outline per species: x, y pairs (z is 0) and triangle indices.
    var shapes: [String: (xy: [Float], index: [UInt32])] = [:]
    var protos: [GPUProtoLeaf] = []
    /// Each prototype's twig segments, in prototype-slot order: 8 floats a segment (start x, y,
    /// z, radius, end x, y, z, radius) in the passage leaf's frame.
    var twigs: [[Float]] = []
    public var sprays: [GPUSpray] = []
    public var groves: [Grove] = []
    var redwoodBark: MeshArrays?
    /// The redwood's needle sprays: textured cards, one per spray.
    struct Card { var pos: SIMD3<Float>; var quat: simd_quatf; var scale: SIMD3<Float>; var color: SIMD3<Float> }
    var redwoodCards: [Card] = []
    /// The card: 4 corners (x, y, z), uvs, 6 indices; and its RGBA texture, rows top first.
    var cardMesh: MeshArrays?
    var cardRGBA: [UInt8] = []
    var cardSize = (0, 0)
    /// The floor litter (forestFloor.ts floorLitter): grass tufts and rocks, each instanced from
    /// one mesh with its own position, rotation, scale and linear color.
    struct Litter { var pos: SIMD3<Float>; var quat: simd_quatf; var scale: SIMD3<Float>; var color: SIMD3<Float> }
    var grass: [Litter] = []
    var rocks: [Litter] = []
    /// The tuft: positions, normals, indices; and its per-vertex shade (r, g, b), dark at the root.
    var tuftMesh: MeshArrays?
    var tuftShade: [Float] = []
    /// The rock: unindexed faceted triangles with uvs and flat normals.
    var rockMesh: MeshArrays?
    var roads: [MeshArrays] = []
    /// Pale stone curbs along the paving's edges (roads.ts curbs), with their color and their darker
    /// winter one (the same in an older export); none in an older still.
    var curbs: (mesh: MeshArrays, color: SIMD3<Float>, winter: SIMD3<Float>)?
    var groveGrounds: [(mesh: MeshArrays, color: SIMD3<Float>)] = []
    let groundColor: SIMD3<Float>
    let barkTint: SIMD3<Float>
    /// The export's own time of day; `skies` has every one it baked, in the game's order.
    let time: String
    public var skies: [(name: String, sky: SkyLook)] = []
    /// The export's own season; `looks` has every season the export baked, in the game's order.
    let season: String
    public var looks: [(name: String, look: SeasonLook)] = []
    private var sprayColorsBySeason: [String: [SIMD3<Float>]] = [:]
    /// Signposts, genre marks and lectern plaques (Signs.swift); empty in older exports.
    var signs: [Signpost] = []
    var marks: [GenreMark] = []
    var plaques: [Plaque] = []
    /// The book trees: trunk x and z, then the reach and height of the tree's night light.
    var trees: [SIMD4<Float>] = []
    /// Each book's sprays, one a passage; empty in an export of part of the forest.
    private(set) lazy var treeSprays: [(slug: String, sprays: Range<Int>)] = {
        // The export writes the trees, and the leaves, grove by grove in the same order.
        var at = 0
        let all = (manifest["trees"] as? [[String: Any]] ?? []).compactMap { t -> (slug: String, sprays: Range<Int>)? in
            guard let book = t["book"] as? [String: Any], let slug = book["slug"] as? String, let n = book["chunks"] as? Int else { return nil }
            defer { at += n }
            return (slug, at..<(at + n))
        }
        return at == sprays.count ? all : []
    }()
    /// Each tree as the timeline grows the forest: its book, its grove, and its triangles' corners in
    /// the grove's bark. Empty in an export of part of the forest, or from before the timeline.
    private(set) lazy var growth: [(book: Redwood.Book, grove: Int, bark: Range<Int>)] = {
        var at = 0, last = -1
        let trees = manifest["trees"] as? [[String: Any]] ?? []
        let all = trees.compactMap { t -> (book: Redwood.Book, grove: Int, bark: Range<Int>)? in
            guard let b = t["book"] as? [String: Any], let slug = b["slug"] as? String, let chunks = b["chunks"] as? Int,
                  let grove = t["chunk"] as? Int, let wood = t["wood"] as? [Int], let index = groves.first(where: { $0.id == grove })?.bark?.index,
                  let x = t["x"] as? Double, let z = t["z"] as? Double, let height = t["height"] as? Double, let trunk = t["trunk"] as? Double
            else { return nil }
            // A grove's trees follow one another in its bark.
            if grove != last { (at, last) = (0, grove) }
            let start = at, end = UInt32(wood[0] + wood[1])
            while at < index.count, index[at] < end { at += 3 }
            return (Redwood.Book(slug: slug, chunks: chunks, year: b["year"] as? Int, x: x, z: z, height: height, trunk: trunk), grove, start..<at)
        }
        return all.count == trees.count && all.reduce(0, { $0 + $1.bark.count }) == groves.reduce(0, { $0 + ($1.bark?.index.count ?? 0) }) ? all : []
    }()
    /// Each book's grove color, linear, by slug.
    private(set) lazy var bookColors: [String: SIMD3<Float>] = {
        let groves = Dictionary(rings.map { ($0.genre, Self.hexColor($0.color)) }) { a, _ in a }
        return Dictionary((manifest["trees"] as? [[String: Any]] ?? []).compactMap { t in
            guard let b = t["book"] as? [String: Any], let slug = b["slug"] as? String, let genre = b["genre"] as? String, let color = groves[genre] else { return nil }
            return (slug, color)
        }) { a, _ in a }
    }()
    let redwoodHeight: Float
    /// Where the lantern trail leads for each grove, in the tour's order.
    public var trails: [(genre: String, at: SIMD2<Float>)] = []
    /// What the guided tour is planned from; nil in exports from before it.
    public var tour: TourMap?
    /// Each grove's center and color, for its ring.
    /// Each grove's radius, short of its farthest crowns (forest.ts).
    private(set) lazy var groveRadii: [String: Float] = Dictionary(
        (manifest["chunks"] as? [[String: Any]] ?? []).compactMap { c in
            (c["genre"] as? String).flatMap { g in (c["radius"] as? Double).map { (g, Float($0) - 6) } }
        }) { a, _ in a }
    var rings: [(genre: String, x: Float, z: Float, color: String)] = []
    /// The hub's compass rose: its disc on the paving, top to north, and the game's drawing of it.
    var rose: (y: Float, radius: Float, drawing: CanvasDrawing)?
    /// The stars' linear colors, in the order of SkyLook.stars; w is 1 for a planet.
    var starColors: [SIMD4<Float>] = []
    /// The fixed stars where they stand among themselves: J2000 equatorial direction and magnitude.
    var fixedStars: [SIMD4<Float>] = []
    /// Each tree's trunk, and the redwood and plinths, as the cart meets them: x, z, radius.
    var trunks: [SIMD3<Float>] = []
    var obstacles: [SIMD3<Float>] = []
    /// The annual meteor showers; none in exports from before them.
    public var showers: [Shower] = []
    let worldRadius: Float
    let texturesDir: URL
    public let home: (x: Float, z: Float, yaw: Float)

    public init(dir: URL) throws {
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
        leafSizes = species.map { Float((spSpecies[$0] as? [String: Any])?["leafSize"] as? Double ?? 0.15) }

        groundColor = Self.vec3(m["ground"])
        barkTint = Self.vec3(m["barkTint"])
        guard let skyList = m["skies"] as? [[String: Any]], let own = m["time"] as? String else {
            throw ExportError(description: "this export has one time of day: export it again with export.mjs and export_exhibits.mjs")
        }
        time = own
        redwoodHeight = Float((m["redwood"] as? [String: Any])?["height"] as? Double ?? 1)
        season = m["season"] as? String ?? "summer"
        worldRadius = Float(m["worldRadius"] as! Double)
        // In the export; a full path in exports from before that.
        let textures = m["textures"] as! String
        texturesDir = textures.hasPrefix("/") ? URL(fileURLWithPath: textures) : dir.appendingPathComponent(textures)
        let h = m["home"] as! [String: Double]
        home = (Float(h["x"]!), Float(h["z"]!), Float(h["yaw"]!))

        for name in m["leafShapes"] as! [String] {
            let p: [Float] = try array("shape_\(name)_pos")
            var xy = [Float]()
            xy.reserveCapacity(p.count / 3 * 2)
            for i in stride(from: 0, to: p.count, by: 3) { xy.append(p[i]); xy.append(p[i + 1]) }
            shapes[name] = (xy, try array("shape_\(name)_index"))
        }
        let mag: [Float] = try array("star_mag"), starRGB: [Float] = try array("star_color")
        starColors = mag.indices.map { SIMD4(starRGB[$0 * 3], starRGB[$0 * 3 + 1], starRGB[$0 * 3 + 2], 0) }
        // Exports from before the planets and meteors have neither.
        func planets(_ s: [String: Any]) -> [[String: Any]] { s["planets"] as? [[String: Any]] ?? [] }
        starColors += planets(skyList[0]).map { SIMD4(Self.vec3($0["tint"]), 1) }
        showers = (m["showers"] as? [[String: Any]] ?? []).map { s in
            func n(_ k: String) -> Float { Float(s[k] as! Double) }
            return Shower(key: s["key"] as! String, name: s["name"] as! String, peak: n("peak"), zhr: n("zhr"), b: n("b"), v: n("v"), ra: s["ra"] as! Double, dec: s["dec"] as! Double)
        }
        // The export has the stars as they stand at its own moments: turned back from the first.
        let stamp = ISO8601DateFormatter(), first = skyList[0]
        stamp.formatOptions.insert(.withFractionalSeconds)
        guard let at = (first["at"] as? String).flatMap(stamp.date), let seen = first["place"] as? [String: Double] else {
            throw ExportError(description: "this export's sky has no date or place: export it again")
        }
        let back = SkyMoment(at, SkyPlace(lat: seen["lat"]!, lon: seen["lon"]!)).stars.transpose
        let stood: [Float] = try array("star_dir_\(first["name"] as! String)")
        fixedStars = mag.indices.map { i in
            SIMD4(SIMD3<Float>(back * SIMD3(Double(stood[i * 3]), Double(stood[i * 3 + 1]), Double(stood[i * 3 + 2]))), mag[i])
        }
        for s in skyList {
            let name = s["name"] as! String, light = s["light"] as! [String: Any]
            let dir = simd_normalize(Self.vec3(light["dir"]))
            let sun = simd_normalize(Self.vec3(s["sunDir"])), moon = simd_normalize(Self.vec3(s["moonDir"]))
            let d: [Float] = try array("star_dir_\(name)")
            skies.append((name, SkyLook(
                lightDir: dir, lightColor: Self.hexColor(light["color"] as! String), lightIntensity: Float(light["intensity"] as! Double),
                lightCasts: simd_distance(dir, sun) < 1e-4 || simd_distance(dir, moon) < 1e-4,
                sunDir: sun, moonDir: moon, moonFraction: Float(s["moonFraction"] as! Double),
                daylight: Float(s["daylight"] as! Double), warmth: Float(s["warmth"] as! Double),
                stars: mag.indices.map { SIMD4(d[$0 * 3], d[$0 * 3 + 1], d[$0 * 3 + 2], mag[$0]) }
                    + planets(s).map { SIMD4(Self.vec3($0["dir"]), Float($0["mag"] as! Double)) },
                solarLon: Float(s["solarLon"] as? Double ?? 0),
                radiants: (s["radiants"] as? [Any] ?? []).map { Self.vec3($0) })))
        }
        func f(_ d: [String: Any], _ k: String) -> Float { Float(d[k] as? Double ?? 0) }
        func t(_ d: [String: Any], _ k: String) -> String { d[k] as? String ?? "" }
        for d in m["signs"] as? [[String: Any]] ?? [] {
            signs.append(Signpost(x: f(d, "x"), z: f(d, "z"), yaw: f(d, "yaw"), label: t(d, "label"), meta: t(d, "meta"),
                                  color: t(d, "color"), common: t(d, "common"), latin: t(d, "latin")))
        }
        for d in m["marks"] as? [[String: Any]] ?? [] {
            marks.append(GenreMark(x: f(d, "x"), y: f(d, "y"), z: f(d, "z"), turn: f(d, "turn"), radius: f(d, "radius"), svg: t(d, "svg")))
        }
        let years = Dictionary((m["exhibits"] as? [[String: Any]] ?? []).compactMap { e in (e["year"] as? Int).map { (t(e, "id"), $0) } }) { a, _ in a }
        for d in m["plaques"] as? [[String: Any]] ?? [] {
            plaques.append(Plaque(x: f(d, "x"), z: f(d, "z"), yaw: f(d, "yaw"), title: t(d, "title"), byline: t(d, "byline"), body: t(d, "body"), year: years[t(d, "exhibit")]))
        }
        trunks = (m["trees"] as? [[String: Any]] ?? []).map { SIMD3(f($0, "x"), f($0, "z"), f($0, "trunk")) }
        obstacles = (m["obstacles"] as? [[String: Any]] ?? []).map { SIMD3(f($0, "x"), f($0, "z"), f($0, "r")) }
        trees = (m["trees"] as? [[String: Any]] ?? []).compactMap { d in
            (d["light"] as? [Double]).map { SIMD4(f(d, "x"), f(d, "z"), Float($0[0]), Float($0[1])) }
        }
        trails = (m["trails"] as? [[String: Any]] ?? []).map { (t($0, "genre"), SIMD2(f($0, "x"), f($0, "z"))) }
        tour = TourMap(manifest: m)
        rings = (m["rings"] as? [[String: Any]] ?? []).map { (t($0, "genre"), f($0, "x"), f($0, "z"), t($0, "color")) }
        if let r = m["rose"] as? [String: Any], let drawing = CanvasDrawing(r["drawing"] as? [String: Any]) {
            rose = (f(r, "y"), f(r, "radius"), drawing)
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
        if files["tuft_pos"] != nil {
            func litter(_ name: String) throws -> [Litter] {
                let p: [Float] = try array("\(name)_pos"), q: [Float] = try array("\(name)_quat")
                let s: [Float] = try array("\(name)_scale"), c: [Float] = try array("\(name)_color")
                return (0..<(p.count / 3)).map { i in
                    Litter(pos: SIMD3(p[i * 3], p[i * 3 + 1], p[i * 3 + 2]),
                           quat: simd_quatf(ix: q[i * 4 + 1], iy: q[i * 4 + 2], iz: q[i * 4 + 3], r: q[i * 4]),
                           scale: SIMD3(s[i * 3], s[i * 3 + 1], s[i * 3 + 2]),
                           color: SIMD3(c[i * 3], c[i * 3 + 1], c[i * 3 + 2]))
                }
            }
            grass = try litter("grass")
            rocks = try litter("rocks")
            let tp: [Float] = try array("tuft_pos"), ti: [UInt32] = try array("tuft_index")
            tuftMesh = MeshArrays(pos: tp, normal: Self.smoothNormals(tp, ti), index: ti)
            tuftShade = try array("tuft_color")
            let rp: [Float] = try array("rock_pos"), ri: [UInt32] = try array("rock_index")
            rockMesh = MeshArrays(pos: rp, normal: Self.smoothNormals(rp, ri), uv: try array("rock_uv"), index: ri)
        }
        for name in m["roads"] as? [String] ?? [] {
            roads.append(MeshArrays(pos: try array("\(name)_pos"), uv: try array("\(name)_uv"), index: try array("\(name)_index")))
        }
        if let c = m["curbs"] as? [String: Any], let name = c["name"] as? String {
            curbs = (MeshArrays(pos: try array("\(name)_pos"), normal: try array("\(name)_normal"), uv: try array("\(name)_uv"),
                                index: try array("\(name)_index")), Self.vec3(c["color"]), Self.vec3(c["winter"] ?? c["color"]))
        }
        for g in m["groves"] as? [[String: Any]] ?? [] {
            let name = g["name"] as! String
            guard files["\(name)_pos"] != nil else { continue }
            let mesh = MeshArrays(pos: try array("\(name)_pos"), uv: try array("\(name)_uv"),
                                  alpha: try array("\(name)_alpha"), index: try array("\(name)_index"))
            groveGrounds.append((mesh, Self.vec3(g["color"])))
            groveSeasons.append(g["seasons"] as? [String: Any] ?? [:])
        }
        try loadLooks()
    }

    private var groveSeasons: [[String: Any]] = []

    /// Every baked season's look.
    private func loadLooks() throws {
        guard let seasons = manifest["seasons"] as? [String: [String: Any]] else {
            throw ExportError(description: "this export has no seasons: export it again with export.mjs")
        }
        func colors(_ name: String, _ n: Int) throws -> [SIMD3<Float>] {
            guard files[name] != nil else { return [] }
            let c: [Float] = try array(name)
            return (0..<min(n, c.count / 3)).map { SIMD3(c[$0 * 3], c[$0 * 3 + 1], c[$0 * 3 + 2]) }
        }
        for name in ["spring", "summer", "autumn", "winter"] {
            guard let s = seasons[name] else { continue }
            looks.append((name, SeasonLook(
                density: Float(s["density"] as? Double ?? 1), ground: Self.vec3(s["ground"]), barkTint: Self.vec3(s["barkTint"]),
                sprays: sprayColorsBySeason[name] ?? sprays.map { SIMD3($0.color.x, $0.color.y, $0.color.z) },
                grass: try colors("grass_color_\(name)", grass.count), rocks: try colors("rocks_color_\(name)", rocks.count),
                cards: try colors("redwood_spray_color_\(name)", redwoodCards.count),
                groves: groveSeasons.enumerated().map { i, g in g[name].map(Self.vec3) ?? groveGrounds[i].color })))
        }
        sprayColorsBySeason = [:]
    }

    /// A season's look by name.
    func look(_ name: String) -> SeasonLook? { looks.first { $0.name == name }?.look }

    /// A time of day's sky by name.
    func sky(_ name: String) -> SkyLook? { skies.first { $0.name == name }?.sky }

    /// Total spray leaves at full density.
    public var fullLeaves: Int { sprays.count * perLeaf }

    private func loadProtos() throws {
        protos.reserveCapacity(species.count * variants * perLeaf)
        for name in species {
            for v in 0..<variants {
                let p: [Float] = try array("spray_\(name)_\(v)_pos")
                let q: [Float] = try array("spray_\(name)_\(v)_quat")
                let s: [Float] = try array("spray_\(name)_\(v)_scale")
                let shade: [UInt8] = try array("spray_\(name)_\(v)_shade")
                twigs.append(files["spray_\(name)_\(v)_twigs"] != nil ? try array("spray_\(name)_\(v)_twigs") : [])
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
            let keep: [Float] = files["leaf_\(id)_keep"] != nil ? try array("leaf_\(id)_keep") : []
            for name in ["spring", "summer", "autumn", "winter"] where files["leaf_\(id)_color_\(name)"] != nil {
                let c: [Float] = try array("leaf_\(id)_color_\(name)")
                sprayColorsBySeason[name, default: []] += (0..<(c.count / 3)).map { SIMD3(c[$0 * 3], c[$0 * 3 + 1], c[$0 * 3 + 2]) }
            }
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
                    color: SIMD4(color[i * 3], color[i * 3 + 1], color[i * 3 + 2], keep.isEmpty ? 0 : keep[i]),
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

    /// Twig segments swept into thin tapered tubes, as twigSpray.ts sprayTwigMesh: one open
    /// prism a segment with a seam vertex, `sides` faces round. Positions and normals are x, y,
    /// z; uvs run round the tube and along it, one bark repeat every `tile` units.
    static func twigMesh(_ twigs: [Float], sides: Int = 3, tile: Float = 0.5) -> (pos: [Float], normal: [Float], uv: [Float], index: [UInt32]) {
        let n = twigs.count / 8, ring = sides + 1
        var pos = [Float](), normal = [Float](), uv = [Float](), index = [UInt32]()
        func unit(_ a: SIMD3<Float>, _ fallback: SIMD3<Float> = SIMD3(0, 1, 0)) -> SIMD3<Float> {
            let l = simd_length(a)
            return l < 1e-9 ? fallback : a / l
        }
        for k in 0..<n {
            let a = SIMD3(twigs[k * 8], twigs[k * 8 + 1], twigs[k * 8 + 2])
            let b = SIMD3(twigs[k * 8 + 4], twigs[k * 8 + 5], twigs[k * 8 + 6])
            let length = simd_length(b - a)
            let t = unit(b - a)
            // squareTo(t, z): a unit vector square to t, as near +z as that allows.
            let near = SIMD3<Float>(0, 0, 1)
            let u = unit(near - t * simd_dot(near, t),
                         abs(t.x) < 0.9 ? unit(simd_cross(t, SIMD3(1, 0, 0))) : unit(simd_cross(t, SIMD3(0, 1, 0))))
            let w = simd_cross(t, u)
            for (e, p) in [a, b].enumerated() {
                let r = twigs[k * 8 + e * 4 + 3]
                for j in 0..<ring {
                    let ang = 2 * Float.pi * Float(j) / Float(sides)
                    let d = u * cosf(ang) + w * sinf(ang)
                    let q = p + d * r
                    pos += [q.x, q.y, q.z]
                    normal += [d.x, d.y, d.z]
                    uv += [Float(j) / Float(sides), Float(e) * length / tile]
                }
            }
            for j in 0..<sides {
                let p = UInt32(k * 2 * ring + j), q = p + UInt32(ring)
                index += [p, p + 1, q, p + 1, q + 1, q]
            }
        }
        return (pos, normal, uv, index)
    }

    /// Area-weighted vertex normals, as three's computeVertexNormals: smooth where triangles
    /// share vertices, flat on an unindexed mesh such as the rock.
    private static func smoothNormals(_ pos: [Float], _ index: [UInt32]) -> [Float] {
        var n = [Float](repeating: 0, count: pos.count)
        func v(_ i: UInt32) -> SIMD3<Float> { SIMD3(pos[Int(i) * 3], pos[Int(i) * 3 + 1], pos[Int(i) * 3 + 2]) }
        for t in stride(from: 0, to: index.count, by: 3) {
            let a = index[t], b = index[t + 1], c = index[t + 2]
            let f = simd_cross(v(b) - v(a), v(c) - v(a))
            for i in [a, b, c] { for k in 0..<3 { n[Int(i) * 3 + k] += f[k] } }
        }
        for i in stride(from: 0, to: n.count, by: 3) {
            let l = max(simd_length(SIMD3(n[i], n[i + 1], n[i + 2])), 1e-12)
            n[i] /= l; n[i + 1] /= l; n[i + 2] /= l
        }
        return n
    }

    private static func vec3(_ any: Any?) -> SIMD3<Float> {
        let a = any as! [Double]
        return SIMD3(Float(a[0]), Float(a[1]), Float(a[2]))
    }

    /// An sRGB hex color as linear floats.
    static func hexColor(_ hex: String) -> SIMD3<Float> {
        let v = UInt32(hex.dropFirst(), radix: 16) ?? 0xffffff
        func lin(_ c: UInt32) -> Float {
            let s = Float(c) / 255
            return s <= 0.04045 ? s / 12.92 : powf((s + 0.055) / 1.055, 2.4)
        }
        return SIMD3(lin(v >> 16 & 0xff), lin(v >> 8 & 0xff), lin(v & 0xff))
    }

    /// One spray leaf in world space, composed on the CPU as the vertex shader does:
    /// for checking against twigSpray.ts flattenSprays.
    public func worldLeaf(spray: Int, rank r: Int) -> (pos: SIMD3<Float>, quat: simd_quatf, scale: SIMD3<Float>) {
        let s = sprays[spray]
        let p = protos[Int(s.proto) * perLeaf + r]
        let q = simd_quatf(ix: s.quat.x, iy: s.quat.y, iz: s.quat.z, r: s.quat.w)
        let qp = simd_quatf(ix: p.quat.x, iy: p.quat.y, iz: p.quat.z, r: p.quat.w)
        let scale = s.posScale.w
        let pos = SIMD3(s.posScale.x, s.posScale.y, s.posScale.z) + q.act(SIMD3(p.posShade.x, p.posShade.y, p.posShade.z) * scale)
        return (pos, q * qp, SIMD3(p.scale.x, p.scale.y, p.scale.z) * scale)
    }
}
