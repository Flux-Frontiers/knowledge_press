// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// Draws a forest3d export with Metal: sky, ground, roads, bark, and the twig sprays as
// two-level instances (prototype leaf inside passage leaf), never flattened on the CPU.
//
// Each frame a compute pass (Shaders.metal cullSprays) tests every spray against the
// frustum and picks a tier by distance; tier t draws the first perLeaf >> t leaves.
// Leaves are in rank order, so any prefix is an even spray. Each (species, tier) is one
// indirect indexed draw: instance i is visible spray i / k, rank i % k.

import Metal
#if os(macOS)
import AppKit
#else
import UIKit
#endif
import MetalKit
import simd

struct FrameUniforms {
    var viewProj: simd_float4x4
    var invViewProj: simd_float4x4
    var curViewProj: simd_float4x4
    var prevViewProj: simd_float4x4
    var camPos: SIMD4<Float>
    var sunDir: SIMD4<Float>
    var sunColor: SIMD4<Float>
    var skyColor: SIMD4<Float>
    var groundColor: SIMD4<Float>
    var params: SIMD4<Float>
    var ao: SIMD4<Float>
    var camRight: SIMD4<Float>
    var camUp: SIMD4<Float>
    var camFwd: SIMD4<Float>
    var fog: SIMD4<Float>
    var fogGrid: SIMD4<Float>
    var screen: SIMD4<Float>
    var prevCamPos: SIMD4<Float>
    var prevCamFwd: SIMD4<Float>
    var wind: SIMD4<Float>
    var skySun: SIMD4<Float>
    var moon: SIMD4<Float>
    var skyLook: SIMD4<Float>
    var zenith: SIMD4<Float>
    var horizon: SIMD4<Float>
    /// Up to four point lights (Mysterium's sun and the Wayfarer's Wheel's lamp at night): xyz
    /// position, w its range in meters; rgb color times intensity (candela), w 1 when it is on.
    var pointPos: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>)
    var pointColor: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>)
    var treeAt: SIMD4<Float>
    var treeGlow: SIMD4<Float>
    var redwoodGlow: SIMD4<Float>
    var redwoodFog: SIMD4<Float>
    var lampPos: SIMD4<Float>
    var lampDir: SIMD4<Float>
    var lampColor: SIMD4<Float>
    var cardMin: SIMD4<Float>
    var cardMax: SIMD4<Float>
    var shadowVP: (simd_float4x4, simd_float4x4, simd_float4x4, simd_float4x4)
    var shadowTexel: SIMD4<Float>
    var skyGrid: SIMD4<Float>
    var weather: SIMD4<Float>
    var fogTint: SIMD4<Float>
    var flash: SIMD4<Float>
    var fall: SIMD4<Float>
    var fallWind: SIMD4<Float>
}

struct GPUCard {
    var pos: SIMD4<Float>
    var quat: SIMD4<Float>
    var scale: SIMD4<Float>
    var color: SIMD4<Float>
}

struct SprayDraw {
    var listBase: UInt32
    var k: UInt32
    var protoN: UInt32
    var leafGrow: Float
    /// The next tier's k; `k` or 0 for no fade toward it.
    var nextK: UInt32 = 0
    var tierStart: Float = 0
    var keepCover: UInt32 = 0
    var pad: UInt32 = 0
}

struct MeshDraw {
    var color: SIMD4<Float>
    var mode: UInt32
    var uvScale: Float
    var pad0: UInt32 = 0, pad1: UInt32 = 0
    /// Light the surface gives off, linear rgb; w 1 multiplies it by the glow texture.
    var emissive = SIMD4<Float>(0, 0, 0, 0)
    /// The forest floor: x the share of the glow texture's photo over this one's, y its tile in meters,
    /// z how strongly the fallen leaves' colors (the litter map) tint it, w the map's half-width in meters.
    var floorMix = SIMD4<Float>(0, 0, 0, 0)
}

/// Shaders.metal ExhibitDraw.
struct ExhibitDraw {
    var model = matrix_identity_float4x4
    var prevModel = matrix_identity_float4x4
    var color: SIMD4<Float>
    var emissive = SIMD4<Float>(0, 0, 0, 0)
    var uplight = SIMD4<Float>(0, 0, 0, 1)
    var normalScale = SIMD2<Float>(1, 1)
    var metalness: Float
    var roughness: Float
    var flags: UInt32
    var pad0: UInt32 = 0, pad1: UInt32 = 0, pad2: UInt32 = 0
}

/// One exhibit part on the GPU: its arrays, textures and draw constants.
struct ExhibitGPU {
    let pos: MTLBuffer
    let normal: MTLBuffer
    let uv: MTLBuffer?
    let index: MTLBuffer
    let indexCount: Int
    var node: Int
    let cull: MTLCullMode
    let additive: Bool
    var casts = true
    /// Its constants for the time of day shown; applyTime sets the lamps' share from `material`.
    var draw: ExhibitDraw
    var material: ExhibitMaterial
    /// ExhibitPart.tag.
    var tag = ""
    var map: MTLTexture?
    var normalMap: MTLTexture?
    var metalRough: MTLTexture?
}

/// A mesh on the GPU. Missing attributes bind a one-element dummy buffer.
struct GPUMesh {
    let pos: MTLBuffer
    let normal: MTLBuffer?
    let uv: MTLBuffer?
    let alpha: MTLBuffer?
    var index: MTLBuffer
    var indexCount: Int
    var texture: MTLTexture?
    var draw: MeshDraw
    var normalMap: MTLTexture? = nil
    /// The emissive map (MeshDraw.emissive.w 1): a sign's face as its lamps light it.
    var glow: MTLTexture? = nil
    /// What it gives off by day and with the lamps up (SkyLook.lamps), when they differ.
    var lamp: (day: SIMD3<Float>, night: SIMD3<Float>)? = nil
    /// The year it comes into the timeline; nil stands throughout.
    var year: Int? = nil
    /// Copies drawn round the hub (MeshDraw.pad1).
    var copies = 1
}

struct CullParams {
    var planes: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>)
    var camPos: SIMD4<Float>
    var sprayCount: UInt32
    var tiers: UInt32
    var firstTier: UInt32
    var protoN: UInt32
    var lodDistance: Float
    /// The wind's strength, this frame or last, whichever is more: it pads the frustum test.
    var wind: Float
    var twigDistance: Float
    /// The season's density: a spray shows when its keep value is under it.
    var density: Float = 1
    /// The share of the sprays drawn.
    var complexity: Float = 1
    var buckets: UInt32
    var simple: UInt32 = 0
}

struct TwigDraw {
    var listBase: UInt32
    var protoVerts: UInt32
    var pad0: UInt32 = 0, pad1: UInt32 = 0
}

/// What a frame drew.
public struct FrameStats {
    public var groves = 0
    public var sprays = 0
    public var leaves = 0
    public var triangles = 0

    public init() {}
}

/// How the forest finds its shadows.
public enum ForestLighting: String, CaseIterable {
    /// Ray tracing, for a GPU with the hardware: M3 and later.
    case rays
    /// Shadow maps.
    case maps

    /// The best this GPU has the hardware for. M1 and M2 can trace rays, but only in software,
    /// so `supportsRaytracing` is not the question.
    public static func best(for device: MTLDevice) -> ForestLighting { device.supportsFamily(.apple9) && device.supportsRaytracing ? .rays : .maps }
}

public final class ForestRenderer {
    let device: MTLDevice
    public let export: ForestExport
    let depthFormat = MTLPixelFormat.depth32Float

    /// Leaves drawn per spray, 1 to perLeaf.
    public var k: Int
    /// Grow leaves by sqrt(perLeaf / k) when k < perLeaf, so a thinner spray keeps its cover.
    public var keepCover = true
    public var fogDensity: Float = 0
    /// The weather over that, and how long its clouds have drifted, seconds.
    public var weather = ForestWeather.clear
    public var cloudTime: Float = 0
    /// The thunderstorm's lightning (ForestStorm.swift). `flashes` is false with the forest's motion
    /// off: nothing lights up. `softFlashes` is the system's Dim Flashing Lights: the sky only
    /// brightens gently, with no bolt. The game, which cannot read that setting, goes by Reduce
    /// Motion. The thunder rolls either way.
    public var storm = StormSky()
    public var flashes = true, softFlashes = false
    private var flash: SIMD4<Float> { flashes ? storm.flash(soft: softFlashes) : SIMD4(1, 0, 0, 0) }
    /// The rain and snow's clock, which wraps at 480 s (Shaders.metal fallVertex), how far the wind
    /// has carried them, and the wind now, m/s.
    private var fallClock: Float = 0
    private var fallDrift = SIMD2<Float>(0, 0), fallWind = SIMD2<Float>(0, 0)
    /// The height of the crown over each square meter, which keeps the rain off (crownShelter.ts),
    /// and whether it was made for bare trees.
    private var crownRoof: (map: MTLTexture, bare: Bool)?
    /// Rain and snow fall only round a camera near the ground; the views from high above have none.
    public var fallCeiling: Float = 60
    /// The fog drawn. The game's thickens with the square of the distance and this one evenly:
    /// at 1.5 both leave a tenth of the light at the same one.
    private var air: Float { fogDensity + 1.5 * Float(weather.fog) }
    private var clearAir: Float { 1 - Float(weather.overcast) }
    /// Overrides the exposure, which is 1 by day. The night needs the eye's adaptation: up to 1.5x
    /// as the light goes. Higher, the fog lit by a full moon washes the night out to dusk.
    public var exposure: Float?
    /// The start screen's picture, brighter, the more so by night (Player.tsx).
    var lifted = false
    public var drawSprays = true
    /// Sun and moon shadows.
    public var shadows = true
    /// Ambient occlusion: rays per pixel (0 off), reach in meters, strength 0...1. Without a ray
    /// scene, or with `skyFromGrid`, anything but 0 reads the sky grid instead.
    public var aoRays = 0
    public var skyFromGrid = false
    private var usesSkyGrid: Bool { aoRays > 0 && (skyFromGrid || rayScene == nil) }
    private var skyGrid: SkyGrid?
    public var aoRange: Float = 100
    var aoStrength: Float = 1
    /// Light added by day to the book trees' bark out of the sun, 0 for none.
    public var barkLift: Float = 0.15
    /// The Forest's leaf wind: crowns sway, leaves flap, and the shadows follow the sway.
    public var wind = true
    /// The leaf wind's strength against the game's: its sway, flap and grass. The game's full
    /// gusts read too strong here (Eric, 2026-12-05).
    public var windStrength: Float = 0.6
    /// The wind's clock in seconds; the caller advances it while the wind blows.
    public var windTime: Float = 0
    /// How shadows are found; set it any time, to one of `lightings`.
    public var lighting: ForestLighting {
        didSet {
            guard lighting != oldValue else { return }
            // What the other way did not keep up with: the maps, and where the ray instances stand.
            shadowMaps?.stale = true
            reshapeRays = true
            raysAtRest = false
            moveRocks()
            forgetHistory()
        }
    }
    /// Grass and rocks on the forest floor.
    public var undergrowth = true {
        didSet {
            guard undergrowth != oldValue else { return }
            moveRocks()
            leavesChanged()
        }
    }
    /// The ways this GPU has the hardware for.
    public let lightings: [ForestLighting]
    private let pipelines: [ForestLighting: ForestPipelines]
    private var pipes: ForestPipelines { pipelines[lighting]! }
    private let builtRays: RayScene?
    var rayScene: RayScene? { lighting == .rays ? builtRays : nil }
    private lazy var builtMaps = ShadowMaps(device: device, worldRadius: export.worldRadius)
    private var shadowMaps: ShadowMaps? { lighting == .maps ? builtMaps : nil }
    private let shadowDepth: MTLDepthStencilState
    private let shadowArgs: MTLBuffer, shadowVisible: MTLBuffer
    /// The grove the lantern trail leads to, one of export.trails; nil draws no trail, as the game
    /// with no grove picked.
    public var trailGrove: String? { didSet { prevTrail = nil } }
    /// Where the trail leads with no grove picked and no tour: the search's nearest answer.
    public var trailTo: SIMD2<Float>? { didSet { if trailTo != oldValue { prevTrail = nil } } }
    /// The trees answering a search; nil with none under way.
    private var answering: Set<String>?
    /// World.tsx LanternTrail: TRAIL_N lanterns from the camera, which stands in for the cart.
    private static let trailCount = 20
    private let lantern: (pos: MTLBuffer, index: MTLBuffer, indexCount: Int)
    /// Where the trail started last frame, for motion vectors.
    private var prevTrail: SIMD2<Float>?
    /// Meters out to which sprays keep the k dial's density; past it leaves halve with each
    /// sqrt 2 of distance. 0 turns distance tiers off.
    public var lodDistance: Float = 30
    /// Leaves too small on screen to show their outlines are drawn with simpler ones. Only with
    /// `leafShapes`; off on the Mac.
    public var simpleLeaves = false
    /// How much farther off than in the window leaves keep their own outlines: a movie's picture is larger.
    public var outlineReach: Float = 1
    /// Built with the simpler outlines.
    private let leafShapes: Bool
    /// Each species' simpler outlines.
    private var simpleShapes: [String: (mid: (vb: MTLBuffer, ib: MTLBuffer, count: Int), far: (vb: MTLBuffer, ib: MTLBuffer, count: Int))] = [:]
    /// How far, in meters, each species' leaves show their whole outline, and the middle one.
    private var shapeReach: [SIMD2<Float>] = []
    /// `argsTemplate` with the simpler outlines, and what it was made for.
    private var simpleArgs: (template: MTLBuffer, tier: Int, lod: Float)?
    /// A species' buckets: its tiers, then the first tier's near and middle leaves.
    private var buckets: Int { tiers + (leafShapes ? 2 : 0) }

    /// The outline a bucket's leaves are drawn with. Past the first tier leaves grow as they thin,
    /// and stay about as big on screen as where the thinning starts.
    private func shape(_ si: Int, _ bucket: Int) -> (vb: MTLBuffer, ib: MTLBuffer, count: Int)? {
        guard let full = shapes[export.species[si]] else { return nil }
        guard simpleLeaves, let simple = simpleShapes[export.species[si]], bucket != tiers else { return full }
        if bucket == tiers + 1 { return simple.mid }
        if bucket == firstTier || lodDistance <= 0 { return simple.far }
        return lodDistance < shapeReach[si].x ? full : lodDistance < shapeReach[si].y ? simple.mid : simple.far
    }

    /// The frame's empty indirect arguments, for the outlines in use.
    private func emptyArgs() -> MTLBuffer {
        guard simpleLeaves else { return argsTemplate }
        if let a = simpleArgs, a.tier == firstTier, a.lod == lodDistance { return a.template }
        var words: [UInt32] = []
        for si in export.species.indices {
            for bucket in 0..<buckets { words += [UInt32(shape(si, bucket)?.count ?? 0), 0, 0, 0, 0] }
        }
        let template = device.makeBuffer(bytes: words, length: words.count * 4, options: .storageModeShared)!
        simpleArgs = (template, firstTier, lodDistance)
        return template
    }

    /// Leaves thin smoothly with distance rather than tier by tier. Off on the Mac.
    public var fadeLeaves = false
    /// A test: the sprays are sorted into their buckets and none is drawn.
    public var skipLeafDraw = false
    /// A test: each species' buckets in `slot`, as index count x instance count; valid once its
    /// command buffer has completed.
    public func bucketCounts(slot s: Int) -> [String] {
        let a = args[s].contents().bindMemory(to: UInt32.self, capacity: listBases.count * 5)
        return export.species.enumerated().map { si, name in
            "\(name) k=\(leavesAt(si, firstTier)): " + (0..<buckets).map { "\(a[(si * buckets + $0) * 5])x\(a[(si * buckets + $0) * 5 + 1])" }.joined(separator: " ")
        }
    }
    /// The share of the passages drawn as sprays, the game's Leaf complexity: 1 is Ultra, 0.5 High,
    /// 0.25 Medium, 0.1 Low. With ray tracing, the shadows still fall from them all.
    public var leafComplexity: Float = 1 { didSet { if leafComplexity != oldValue { shadowMaps?.stale = true } } }
    /// Meters within which sprays draw their twigs; 0 draws none.
    public var twigDistance: Float = 20
    /// The fewest leaves a far spray keeps.
    let minK = 4
    /// Frames in flight, each with its own indirect arguments and visible list.
    static let ring = 3

    /// Light added on top, as the game's additive spill of the sign lamps on the ground.
    /// Meshes drawn with pipes.addPipeline, after the flats.
    private var spills: [GPUMesh] = []
    /// The stars where they stand at the time of day shown (SkyLook.stars), and their colors.
    private var starDirs: MTLBuffer
    private let starColors: MTLBuffer
    /// NASA's LRO color map of the moon, from the game's textures; gray if it is missing.
    private var moonMap: MTLTexture
    /// Every prototype's twig tubes, each padded to `twigProtoVerts` vertices; one index buffer
    /// (local to a prototype) for all.
    private var twigPos: MTLBuffer?, twigNormal: MTLBuffer?, twigUV: MTLBuffer?, twigIndex: MTLBuffer?
    private var twigProtoVerts = 0
    /// Per species: where its twig list starts, and its bark.
    private let twigBase: MTLBuffer
    private var twigBases: [UInt32] = []
    private var speciesBark: [MTLTexture?] = []
    /// Indirect arguments a species as each frame starts, and each ring slot's own copy and list.
    private var twigArgsTemplate: MTLBuffer
    private var twigArgs: [MTLBuffer] = []
    private var twigVisible: [MTLBuffer] = []
    /// The floor litter: one mesh and its instances (GPUCard layout) for grass, one for rocks, one
    /// for the leaves fallen in autumn.
    private struct Litter { let mesh: GPUMesh; let shade: MTLBuffer?; let items: MTLBuffer; let count: Int }
    private var grass: Litter?
    private var rocks: Litter?
    private var fallenLeaves: Litter?
    /// Each grove's fallen leaves: its sphere and its run of instances, drawn when near and in view.
    private var fallenCells: [FallenCell] = []
    /// Where the curbs are in `flats`, for their winter color.
    private var curbFlat: Int?
    /// The fallen leaves' colors over the whole floor, a meter a texel (Renderer.litterMap): what tints
    /// the ground past the near leaves. Alpha is how many fall there. Nil with no autumn look.
    private var litterMap: MTLTexture?
    /// A 20 m square of the floor's fallen leaves: its center, and its run of instances in fall order
    /// (keep, highest first), so the ones down at a density are the run's first `down(at:)`.
    struct FallenCell {
        static let size: Float = 20
        let center: SIMD3<Float>
        let start: Int
        /// The run's keep values, falling.
        let keeps: [Float]

        /// How many of the run lie at this density: those whose keep is at or past it.
        func down(at density: Float) -> Int {
            var lo = 0, hi = keeps.count
            while lo < hi {
                let mid = (lo + hi) / 2
                if keeps[mid] >= density { lo = mid + 1 } else { hi = mid }
            }
            return lo
        }
    }
    private var cards: MTLBuffer?
    private var cardCount = 0
    /// The box round the needle cards, as the rays meet them; with none, a far point.
    private lazy var cardBox = box(export.redwoodCards.map { ($0.pos, $0.quat, $0.scale) })
    private func box(_ cards: [(pos: SIMD3<Float>, quat: simd_quatf, scale: SIMD3<Float>)]) -> (SIMD3<Float>, SIMD3<Float>) {
        guard let p = export.cardMesh?.pos, !cards.isEmpty else { return (SIMD3(repeating: 1e6), SIMD3(repeating: 1e6)) }
        let corners = stride(from: 0, to: p.count, by: 3).map { SIMD3(p[$0], p[$0 + 1], p[$0 + 2]) }
        var lo = SIMD3<Float>(repeating: 1e6), hi = SIMD3<Float>(repeating: -1e6)
        for c in cards {
            for p in corners {
                let w = c.pos + c.quat.act(p * c.scale)
                (lo, hi) = (simd_min(lo, w), simd_max(hi, w))
            }
        }
        return (lo - 0.01, hi + 0.01)
    }
    private var cardPos: MTLBuffer?
    private var cardUVs: MTLBuffer?
    private var cardIndex: MTLBuffer?
    /// The card's uv at each triangle corner, for the shadow query.
    private var cardCornerUV: MTLBuffer
    private var cardTexture: MTLTexture?

    /// Fog: density per meter at the ground (fogDensity, 0 is off), how fast it thins with
    /// height, how strongly the sun scatters forward (Henyey-Greenstein g), how far the volume
    /// reaches, and how much sky light it scatters.
    public var fogFalloff: Float = 0.08
    public var fogAnisotropy: Float = 0.75
    var fogFar: Float = 300
    public var fogAmbient: Float = 0.2
    /// Froxels: one per 8 x 8 render pixels, 64 slices deep.
    static let fogPixels = 8, fogSlices = 64
    /// Two scatter volumes, this frame's and last frame's, swapping each frame.
    private var fogScatter: [MTLTexture] = []
    private var fogFlip = 0
    /// Last frame's camera, for reprojecting the fog's history; nil when there is none.
    private var prevCam: (pos: SIMD3<Float>, fwd: SIMD3<Float>)?
    private var fogVolume: MTLTexture?
    private var fogGrid = (0, 0, 0)
    private let fogNone: MTLTexture
    private let depthWrite: MTLDepthStencilState
    private let depthNone: MTLDepthStencilState
    private let depthTest: MTLDepthStencilState
    private let sampler: MTLSamplerState
    private let dummy: MTLBuffer

    private let sprays: MTLBuffer
    private let protos: MTLBuffer
    private var shapes: [String: (vb: MTLBuffer, ib: MTLBuffer, count: Int)] = [:]
    private var bark: [Int: GPUMesh] = [:]
    private var flats: [GPUMesh] = []
    /// Each grove's ring, and as it is drawn while the trail leads there (World.tsx).
    private var rings: [(genre: String, plain: GPUMesh, picked: GPUMesh)] = []
    /// The ring round the tree speaking in a moot.
    private var speaker: GPUMesh?
    private var redwood: GPUMesh?
    /// Signposts and plaques: upright, lit by their own normals, drawn with the bark.
    private var signMeshes: [GPUMesh] = []
    /// The mortars and the fence, which cast shadows; they are in `signMeshes` too.
    private var edgeMeshes: [GPUMesh] = []
    /// The exhibits (Exhibits.swift) and their parts on the GPU, exhibit by exhibit.
    let exhibits: [Exhibit]
    private var exhibitParts: [[ExhibitGPU]] = []
    private let started = Date()
    /// Seconds on the beacons' clock, for a movie; nil runs it by the wall clock.
    public var beaconTime: Double?
    public var isNight: Bool { sky.isNight }
    /// True when a beacon blinks: with the lights on and a mast in the export. The window keeps drawing for it.
    public var blinking: Bool { sky.isLit && exhibits.contains { $0.materials.contains { $0.beacon != nil } } }
    /// The exhibits' point lights that are on, the first four, packed for FrameUniforms: the visitor's
    /// lamp, and by night the others.
    private var pointLights: [(pos: SIMD4<Float>, color: SIMD4<Float>)] {
        var on: [(pos: SIMD4<Float>, color: SIMD4<Float>)] = []
        func add(_ l: ExhibitLight, _ intensity: Float) { if intensity > 0 { on.append((SIMD4(l.pos, l.distance), SIMD4(l.color * intensity, 1))) } }
        for e in exhibits where e.visitor != nil { if let visitor { e.lights.forEach { add($0, visitor.lamp(daylight: sky.daylight)) } } }
        for e in exhibits where e.visitor == nil && sky.isLit && stands(e.year) { e.lights.forEach { add($0, $0.intensity) } }
        return on.prefix(4) + Array(repeating: (.zero, .zero), count: max(0, 4 - on.count))
    }
    /// The visitor event's landing, once it starts; nil before, and with no event on.
    public internal(set) var visitorTime: Float? {
        get { visitor?.time }
        set { visitor = newValue.flatMap { t in visitorRig.map { Visitor($0, time: t) } }; light(visitorBooks) }
    }
    var visitor: Visitor?
    var visitorRig: VisitorRig? { exhibits.lazy.compactMap(\.visitor).first }
    /// Its groups last frame, for motion vectors, and which show; nil while it is hidden.
    private var visitorPoses: (world: [simd_float4x4], shown: [Bool])?
    /// They are its last.
    private var visitorSettled = false
    private var visitorHidden = false
    private var visitorBooks = 0

    /// Seconds on the Cyberwing's clock (Flyover.swift); nil flies none, as a still wants.
    public var flyoverClock: Float?
    /// True while the Cyberwing is in the sky: the view keeps drawing for it.
    public var flyoverAirborne: Bool {
        guard let t = flyoverClock, let w = flyoverWorld else { return false }
        return Flyover.pose(t, w) != nil || Flyover.crate(t, w).map { $0.grow < 1 } == true
            || (airshipEvent ? Airship.pose(t, w) != nil || Airship.crate(t, w).map { $0.grow < 1 } == true : Airship.passPose(t, w) != nil)
    }
    /// Delivery crates caught, by flight ("wing:3", "ship:0"): a caught one is gone.
    public var caughtCrates = Set<String>()
    /// The delivery crates on the ground now and not caught, by flight, with their centers.
    public var cratesNow: [(key: String, pos: SIMD3<Float>)] {
        guard let t = flyoverClock, let w = flyoverWorld else { return [] }
        let all = [Flyover.crate(t, w).map { ("wing:\($0.flight)", $0.pos) }, airshipEvent ? Airship.crate(t, w).map { ("ship:\($0.flight)", $0.pos) } : nil]
        return all.compactMap { $0 }.filter { !caughtCrates.contains($0.0) }.map { (key: $0.0, pos: $0.1) }
    }
    /// The visitor event is on, so the landing field is kept for it (ForestDrive.stageVisitor).
    public var landingFieldTaken = false
    /// The airship event is on: the airship moors at the mooring mast instead of crossing (Flyover.swift Airship).
    public var airshipEvent = false
    /// What the Cyberwing's flights clear; with no pad while an event has the landing field, or over the
    /// holidays, when the New Year's fireworks start there, or under the drone show.
    var flyoverWorld: FlyoverWorld? {
        guard var w = exhibits.lazy.compactMap(\.flyover).first else { return nil }
        if landingFieldTaken || visitor != nil || forestLit || droneTime != nil { w.pad = nil }
        return w
    }
    /// Whether this export has the Cyberwing (exports from before it do not).
    public var hasFlyover: Bool { exhibits.contains { $0.flyover != nil } }
    /// Whether this export has the mooring mast the airship moors at (exports from before it do not).
    public var hasAirship: Bool { flyoverWorld?.mast != nil }
    /// When the first flight after t starts on the Cyberwing's clock, or nil without it.
    public func flyoverStart(after t: Float, landing: Bool = false) -> Float? {
        guard let w = flyoverWorld else { return nil }
        var slot = max(0, Int((t / Flyover.slot).rounded(.down)))
        while slot < Int(t / Flyover.slot) + 100 {
            if let f = Flyover.flight(in: slot, w), f.start > t, !landing || f.landing != nil { return f.start }
            slot += 1
        }
        return nil
    }
    /// Its node last frame, for motion vectors; nil while it is out of the sky.
    private var prevFlyover: [simd_float4x4]?
    private var flyoverHidden = false
    /// Which of its nodes are out: the craft, its crate, the airship, the airship's crate.
    private var flyoverShown = [false, false, false, false]
    /// Lights the tree's dies for the books pressed.
    private func light(_ books: Int) {
        visitorBooks = books
        if let rig = visitorRig { visitor?.lit = ArtTree.lit(dies: rig.tree.leaves.count, pressed: books, books: export.trees.count) }
    }
    private var ground: GPUMesh

    private let tiers: Int
    /// Per (species, tier) bucket: where its list starts in `visible`.
    private let listBase: MTLBuffer
    /// Leaves each species draws at tier 0, for the cull kernel.
    private let drawnBuffer: MTLBuffer
    private var listBases: [UInt32] = []
    /// Indirect arguments as each frame starts: index counts filled in, instance counts 0.
    private let argsTemplate: MTLBuffer
    private var args: [MTLBuffer] = []
    private var visible: [MTLBuffer] = []
    private var slot = 0
    private let inFlight = DispatchSemaphore(value: ForestRenderer.ring)

    /// The daytime sky's light, for the ambient term and the fog: the look the viewer was
    /// tuned to at daylight 1. At night it goes to the game's night sky dome, much darker.
    let skyColor = SIMD3<Float>(0.32, 0.50, 0.80)
    /// Light on the forest in full dark, over the night sky's own.
    let nightLight: Float = 0.35
    /// How strongly the stars show: 0.9 at night, gone by full day.
    var starOpacity: Float { 0.9 * powf((1 - sky.daylight) * clearAir, 2) }
    /// Where the cart is while it is ridden; the trail starts there, not at the camera.
    public var rider: SIMD2<Float>?
    private var meteors = MeteorSky()
    private var fireworks: [Fireworks] = []
    /// Seconds into the drone show; nil when it is not on.
    public var droneTime: Float?
    /// Its camera holds still, for Reduce Motion.
    public var droneStill = false
    /// The show, once it has been on; its lights as last drawn, and a buffer of them for each ring slot.
    private lazy var droneShow = try? DroneShow()
    private var droneLights: [DroneShow.Light] = []
    private lazy var droneBuffers = (0..<ForestRenderer.ring).compactMap { _ in
        device.makeBuffer(length: max(droneShow?.count ?? 0, 1) * MemoryLayout<DroneShow.Light>.stride, options: .storageModeShared)
    }
    /// The redwood's holiday lights, and the New Year's sign (YearSign.swift): the year on it, or nil for the
    /// lights and sunburst alone; seconds into its drop; the way one face looks, to the fireworks' view; and
    /// seconds into the redwood's lighting. Nil takes it all down. The timeline hides it.
    public var yearSign: (year: Int?, time: Float, yaw: Float, lit: Float)?
    private var yearRig: YearSignRig?
    /// Every book's tree is lit after dark in winter (ForestLights.tsx).
    public var forestLit = false
    /// Those lights: a place and a color each, on the trees that show. Made when first drawn.
    private var forestLights: (buffer: MTLBuffer, count: Int)?
    private lazy var wholeRedwood = Redwood(export.growth.map(\.book), full: Double(export.redwoodHeight), year: nil)
    private lazy var redwoodLights = RedwoodLightsRig(device, wholeRedwood.lights, colors: export.bookColors)
    /// A shower pinned to its peak, or a multiple of the real rates; the game's `?meteors=`.
    public var meteorPin = MeteorPin()
    /// How strongly the meteors show; they need no limiting magnitude.
    private var meteorOpacity: Float { max(powf(1 - sky.daylight, 2), 0.8 * (visitor?.swarm ?? 0)) * clearAir * clearAir }
    /// True when the sky is dark enough for meteors. The window keeps drawing for them.
    public var meteorsFall: Bool { meteorOpacity > 0.01 && !export.showers.isEmpty }
    /// The showers whose radiants are up at the time of day shown.
    public var showersUp: [String] { zip(export.showers, sky.radiants).filter { $0.1.y > 0 }.map(\.0.key) }
    /// The time of day shown, one of the export's skies, and its sky; applyTime changes them.
    public private(set) var time: String
    private(set) var sky: SkyLook
    /// The game's sky dome colors (Environment.tsx Sky) for the daylight and the season.
    private(set) var zenith: SIMD3<Float>, horizon: SIMD3<Float>
    /// The season shown, one of the export's looks, and its look; applySeason changes them.
    public private(set) var season: String
    private var look: SeasonLook
    /// The share of the broadleaf leaves shown: the season's, or through autumn the fall's on the
    /// sky's day (LeafFall); a spray shows when its keep is under it.
    private(set) var leafDensity: Float = 1
    /// The share of the fallen leaves still on the ground (LeafFall.lying): none by the solstice.
    private var leavesLying: Float = 1
    /// South of the equator, where the fall comes half a year on.
    public var south = false { didSet { if south != oldValue { refreshFall() } } }
    /// A fixed share of the way through the fall, 0 to 1, for a film; nil follows the sky's day.
    public var fallOverride: Float? { didSet { if fallOverride != oldValue { refreshFall() } } }
    /// The forest floor's photo per season (autumn's is the leaf litter), loaded on first use.
    private struct FloorLook { let floor: MTLTexture?; let normal: MTLTexture?; let tile: Float; let gain: Float; let photo: Bool }
    private var floorLooks: [String: FloorLook] = [:]
    private let textureLoader: MTKTextureLoader
    /// Where the grove patches start in `flats`.
    private var groveFlatStart = 0
    /// The next sway pass rewrites every spray instance's rotation and scale: a season changed.
    private var reshapeRays = true
    /// The game's fog gray for the daylight, dimmer and warmer with the sun low.
    private var fogTint: SIMD3<Float> {
        let night = ForestExport.hexColor("#2b323a"), day = ForestExport.hexColor("#d3d9db")
        let gray = (night + (day - night) * sky.daylight) * (1 - sky.warmth * SIMD3(0.25, 0.42, 0.48))
        // A flash lights the air too (World.tsx).
        return gray + (ForestExport.hexColor("#cfdcff") - gray) * 0.45 * flash.w
    }
    /// The ambient sky light for the daylight and the weather.
    private var skyLight: SIMD3<Float> {
        let night = (ForestExport.hexColor("#071224") + ForestExport.hexColor("#263c51")) * 0.5
        // Under cloud the light comes gray from the whole sky, and more of it than the blue gave.
        let clear = night + (skyColor - night) * sky.daylight
        return clear + (fogTint * (1.9 - 0.2 * sky.daylight) - clear) * Float(weather.overcast)
    }

    /// Last frame's unjittered view-projection, for motion vectors; nil drops the history.
    private var prevViewProj: simd_float4x4?
    private var frameNumber: Float = 0
    /// Last frame's wind time and strength, for motion vectors; nil drops the history.
    private var prevWind: (time: Float, strength: Float)?
    /// Each spray's wind this frame (Shaders.metal SprayWind), from swaySprays.
    private let sprayWind: MTLBuffer
    /// The ray scene holds every spray at rest, so a still frame need not refit it.
    private var raysAtRest = false
    /// The cart moved or was loaded this frame, so its ray instances did, wind or no wind.
    private var cartMoved = false

    /// :param lighting: Defaults to the best the GPU has the hardware for.
    public init(device: MTLDevice, export: ForestExport, k: Int, lighting: ForestLighting? = nil, leafShapes: Bool = false) throws {
        self.leafShapes = leafShapes
        self.device = device
        let lighting = lighting ?? .best(for: device)
        self.lighting = lighting
        lightings = lighting == .rays || ForestLighting.best(for: device) == .rays ? [.rays, .maps] : [.maps]
        pipelines = try Dictionary(uniqueKeysWithValues: lightings.map { ($0, try ForestPipelines(device: device, lighting: $0)) })
        self.export = export
        self.k = max(1, min(k, export.perLeaf))

        exhibits = try export.loadExhibits()
        time = export.time
        sky = export.sky(export.time) ?? export.skies[0].sky
        (zenith, horizon) = Self.skyDome(export.season, sky.daylight)
        season = export.season
        look = export.look(export.season) ?? export.looks[0].look
        let nd = MTLTextureDescriptor()
        nd.textureType = .type3D
        nd.pixelFormat = .rgba16Float
        nd.width = 1; nd.height = 1; nd.depth = 1
        nd.usage = .shaderRead
        fogNone = device.makeTexture(descriptor: nd)!

        let dw = MTLDepthStencilDescriptor()
        dw.depthCompareFunction = .greater   // reversed Z
        dw.isDepthWriteEnabled = true
        depthWrite = device.makeDepthStencilState(descriptor: dw)!
        dw.isDepthWriteEnabled = false
        depthTest = device.makeDepthStencilState(descriptor: dw)!
        let dn = MTLDepthStencilDescriptor()
        dn.depthCompareFunction = .always
        dn.isDepthWriteEnabled = false
        depthNone = device.makeDepthStencilState(descriptor: dn)!

        let sd = MTLSamplerDescriptor()
        sd.minFilter = .linear; sd.magFilter = .linear; sd.mipFilter = .linear
        sd.sAddressMode = .repeat; sd.tAddressMode = .repeat
        sd.maxAnisotropy = 8
        sampler = device.makeSamplerState(descriptor: sd)!
        dummy = device.makeBuffer(length: 64)!   // an InstanceDescriptor, the largest thing it stands in for

        let ds = MTLDepthStencilDescriptor()
        ds.depthCompareFunction = .less
        ds.isDepthWriteEnabled = true
        shadowDepth = device.makeDepthStencilState(descriptor: ds)!

        func buffer<T>(_ a: [T]) -> MTLBuffer {
            a.withUnsafeBytes { device.makeBuffer(bytes: $0.baseAddress!, length: max($0.count, 16), options: .storageModeShared)! }
        }
        var ball = Builder()
        ball.sphere(1, around: 8, down: 6)
        lantern = (buffer(ball.pos), buffer(ball.index), ball.index.count)
        starDirs = buffer(sky.stars)
        starColors = buffer(export.starColors)
        sprays = buffer(export.sprays)
        protos = buffer(export.protos)
        sprayWind = device.makeBuffer(length: max(export.sprays.count, 1) * 32, options: .storageModePrivate)!
        for (name, s) in export.shapes {
            shapes[name] = (buffer(s.xy), buffer(s.index), s.index.count)
        }
        // Buckets: every species x every tier, each with room for all of that species' sprays.
        var t = 1
        while (export.perLeaf >> t) >= minK { t += 1 }
        tiers = t
        var perSpecies = [Int](repeating: 0, count: export.species.count)
        for sp in export.sprays { perSpecies[Int(sp.species)] += 1 }
        var bases: [UInt32] = [], template: [UInt32] = [], total = 0
        for (si, name) in export.species.enumerated() {
            let indexCount = UInt32(shapes[name]?.count ?? 0)
            for _ in 0..<tiers + (leafShapes ? 2 : 0) {
                bases.append(UInt32(total))
                total += perSpecies[si]
                template += [indexCount, 0, 0, 0, 0]
            }
        }
        listBases = bases
        listBase = buffer(bases)
        shapeReach = Array(repeating: .zero, count: max(export.species.count, 1))
        if leafShapes {
            for (si, name) in export.species.enumerated() {
                guard let s = export.shapes[name] else { continue }
                let simple = LeafShapes.simpler(s)
                func gpu(_ s: LeafShapes.Shape) -> (vb: MTLBuffer, ib: MTLBuffer, count: Int) { (buffer(s.xy), buffer(s.index), s.index.count) }
                simpleShapes[name] = (gpu(simple.mid), gpu(simple.far))
                // A middling leaf's length, meters: 14 pixels or more shows the whole outline, 5 the
                // middle one, in a picture 834 pixels high at 55 degrees.
                let long = (stride(from: 1, to: s.xy.count, by: 2).map { s.xy[$0] }.max() ?? 1) - (stride(from: 1, to: s.xy.count, by: 2).map { s.xy[$0] }.min() ?? -1)
                let sizes = export.sprays.lazy.filter { Int($0.species) == si }.map(\.posScale.w).sorted()
                let leaf = long * export.protos[Int(export.sprays.first { Int($0.species) == si }?.proto ?? 0) * export.perLeaf].scale.y
                    * (sizes.isEmpty ? 1 : sizes[sizes.count / 2])
                shapeReach[si] = SIMD2(800 / 14, 800 / 5) * leaf
            }
        }
        // Twigs: one list a species, room for all its sprays.
        var tb: [UInt32] = [], twigTotal = 0
        for si in 0..<export.species.count { tb.append(UInt32(twigTotal)); twigTotal += perSpecies[si] }
        twigBases = tb
        twigBase = buffer(tb)
        let meshes = export.twigs.map { ForestExport.twigMesh($0) }
        let maxVerts = meshes.map { $0.pos.count / 3 }.max() ?? 0
        let maxIndex = meshes.map { $0.index.count }.max() ?? 0
        if maxVerts > 0 {
            // Pad every prototype to the same size: padding vertices sit at the origin and padding
            // indices repeat vertex 0, so the extra triangles have no area and draw nothing.
            var p = [Float](), n = [Float](), u = [Float]()
            for m in meshes {
                let pad = maxVerts - m.pos.count / 3
                p += m.pos + [Float](repeating: 0, count: pad * 3)
                n += m.normal + [Float](repeating: 0, count: pad * 3)
                u += m.uv + [Float](repeating: 0, count: pad * 2)
            }
            // Prototypes of one export share a twig count; if not, the longest index list draws
            // zero-area triangles past a shorter prototype's end.
            let longest = meshes.first { $0.index.count == maxIndex }!.index
            twigPos = buffer(p); twigNormal = buffer(n); twigUV = buffer(u); twigIndex = buffer(longest)
            twigProtoVerts = maxVerts
        }
        let twigTemplate: [UInt32] = export.species.flatMap { _ -> [UInt32] in [UInt32(maxIndex), 0, 0, 0, 0] }
        twigArgsTemplate = buffer(twigTemplate)
        drawnBuffer = buffer(export.drawn.map { UInt32($0) })
        argsTemplate = buffer(template)
        for _ in 0..<ForestRenderer.ring {
            args.append(device.makeBuffer(length: template.count * 4, options: .storageModeShared)!)
            visible.append(device.makeBuffer(length: max(total, 1) * 4, options: .storageModePrivate)!)
            twigArgs.append(device.makeBuffer(length: twigArgsTemplate.length, options: .storageModeShared)!)
            twigVisible.append(device.makeBuffer(length: max(twigTotal, 1) * 4, options: .storageModePrivate)!)
        }

        shadowArgs = device.makeBuffer(length: template.count * 4, options: .storageModePrivate)!
        shadowVisible = device.makeBuffer(length: max(total, 1) * 4, options: .storageModePrivate)!

        let loader = MTKTextureLoader(device: device)
        textureLoader = loader
        if let m = try? loader.newTexture(URL: export.texturesDir.appendingPathComponent("moon/moon_color.jpg"),
                                          options: [.SRGB: true, .generateMipmaps: true]) {
            moonMap = m
        } else {
            let gray = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: 1, height: 1, mipmapped: false)
            moonMap = device.makeTexture(descriptor: gray)!
            var px: [UInt8] = [209, 209, 209, 255]
            moonMap.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: &px, bytesPerRow: 4)
        }
        func texture(_ file: String) -> MTLTexture? {
            let url = export.texturesDir.appendingPathComponent(file)
            return try? loader.newTexture(URL: url, options: [.SRGB: true, .generateMipmaps: true])
        }
        func mesh(_ m: MeshArrays, _ draw: MeshDraw, texture tex: MTLTexture? = nil, normalMap: MTLTexture? = nil) -> GPUMesh {
            GPUMesh(pos: buffer(m.pos), normal: m.normal.map(buffer), uv: m.uv.map(buffer), alpha: m.alpha.map(buffer),
                    index: buffer(m.index), indexCount: m.index.count, texture: tex, draw: draw, normalMap: normalMap)
        }
        /// A normal map: its values are directions, not colors, so no sRGB decoding.
        func normals(_ file: String) -> MTLTexture? {
            try? loader.newTexture(URL: export.texturesDir.appendingPathComponent(file), options: [.SRGB: false, .generateMipmaps: true])
        }
        speciesBark = export.species.map { texture("bark/\($0)_color.jpg") }
        let tint = SIMD4(export.barkTint, 1)
        for g in export.groves {
            guard let b = g.bark else { continue }
            bark[g.id] = mesh(b, MeshDraw(color: tint, mode: 0, uvScale: 1, pad0: 1), texture: texture("bark/\(g.species)_color.jpg"))
        }
        if let r = export.redwoodBark {
            redwood = mesh(r, MeshDraw(color: SIMD4(1, 1, 1, 1), mode: 0, uvScale: 1, pad0: 2), texture: texture("bark/redwood_color.jpg"))
        }
        // The forest floor: Poly Haven's full-color photo and its normal map when the cache that
        // fetch_polyhaven.py fills (and build_blend.py reads) has them; else the game's own
        // gray-normalized copy, with a bump from its brightness.
        let fl = Self.floorLook(export.season, loader, export.texturesDir)
        floorLooks[export.season] = fl
        let floor = fl.floor, floorNormal = fl.normal, floorTile = fl.tile, photo = fl.photo
        let snow: UInt32 = export.season == "winter" ? 1 : 0
        rings = export.rings.map { r in
            func ring(_ outer: Float, _ opacity: Float) -> GPUMesh {
                var b = Builder(origin: SIMD3(r.x, 0, r.z), yaw: 0)
                b.local = Builder.translate(SIMD3(0, 0.06, 0)) * Builder.rotateX(-.pi / 2)
                b.ring(2.2, outer, segments: 20)
                // Unlit, as the game's: black, giving off its color.
                return mesh(b.mesh, MeshDraw(color: SIMD4(0, 0, 0, opacity), mode: 1, uvScale: 1, emissive: SIMD4(ForestExport.hexColor(r.color), 0)))
            }
            return (r.genre, ring(2.7, 0.55), ring(3.1, 0.92))
        }
        groveFlatStart = flats.count
        for gg in export.groveGrounds {
            flats.append(mesh(gg.mesh, MeshDraw(color: SIMD4(Self.groveTint(gg.color, export.season, fl.gain), 1), mode: 5,
                                                uvScale: floorTile, pad0: photo ? 1 : 0, pad1: snow),
                              texture: floor, normalMap: floorNormal))
        }
        for r in export.roads {
            // The game's brick, untinted; the export's uvs are world x, z over its 2.4 m tile.
            flats.append(mesh(r, MeshDraw(color: SIMD4(1, 1, 1, 1), mode: 4, uvScale: 1),
                              texture: texture("road/brick_color.jpg"), normalMap: normals("road/brick_normal.jpg")))
        }
        if let c = export.curbs {
            // Plain stone in its color, lit by its own normals: the tops face up, the sides out and in.
            let white = Faces.texture(device, device.makeCommandQueue()!, [255, 255, 255, 255], 1, 1)
            curbFlat = flats.count
            flats.append(mesh(c.mesh, MeshDraw(color: SIMD4(export.season == "winter" ? c.winter : c.color, 1), mode: 0, uvScale: 1), texture: white))
        }
        func items(_ l: [ForestExport.Litter]) -> MTLBuffer {
            buffer(l.map { GPUCard(pos: SIMD4($0.pos, 1), quat: $0.quat.vector, scale: SIMD4($0.scale, 0), color: SIMD4($0.color, 1)) })
        }
        if let t = export.tuftMesh, !export.grass.isEmpty {
            grass = Litter(mesh: mesh(t, MeshDraw(color: SIMD4(1, 1, 1, 1), mode: 1, uvScale: 1)),
                           shade: buffer(export.tuftShade), items: items(export.grass), count: export.grass.count)
        }
        if let r = export.rockMesh, !export.rocks.isEmpty {
            rocks = Litter(mesh: mesh(r, MeshDraw(color: SIMD4(1, 1, 1, 1), mode: 0, uvScale: 1), texture: texture("rock/rock_color.jpg")),
                           shade: nil, items: items(export.rocks), count: export.rocks.count)
        }
        if let autumn = export.look("autumn") {
            let (cluster, shade, laid, runs) = Self.fallenLeaves(export, autumn: autumn.sprays)
            if !laid.isEmpty {
                fallenCells = runs
                let (px, side) = Self.litterMap(export, autumn: autumn.sprays)
                let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: side, height: side, mipmapped: false)
                litterMap = device.makeTexture(descriptor: d)
                litterMap?.replace(region: MTLRegionMake2D(0, 0, side, side), mipmapLevel: 0, withBytes: px, bytesPerRow: side * 4)
                fallenLeaves = Litter(mesh: mesh(cluster, MeshDraw(color: SIMD4(1, 1, 1, 1), mode: 1, uvScale: 1)),
                                      shade: buffer(shade), items: buffer(laid), count: laid.count)
            }
        }
        // The ground: a disc well past the forest, at y = 0. From above it ends just past
        // the mortars, which is 1 from the middle in its uvs.
        var gp: [Float] = [0, 0, 0], gu: [Float] = [0, 0], gi: [UInt32] = []
        let segs = 96, radius = export.worldRadius * 6, rim = radius / (export.worldRadius + 24)
        for i in 0...segs {
            let a = Float(i) / Float(segs) * 2 * .pi
            gp += [cosf(a) * radius, 0, sinf(a) * radius]
            gu += [cosf(a) * rim, sinf(a) * rim]
            if i > 0 { gi += [0, UInt32(i + 1), UInt32(i)] }
        }
        let groundTint = Self.groundTint(export.season, fl.gain)
        ground = mesh(MeshArrays(pos: gp, uv: gu, index: gi), MeshDraw(color: SIMD4(groundTint, 1), mode: 3, uvScale: floorTile, pad0: photo ? 1 : 0, pad1: snow),
                      texture: floor, normalMap: floorNormal)

        cardCornerUV = device.makeBuffer(length: 64)!
        if let card = export.cardMesh, !export.redwoodCards.isEmpty {
            cards = buffer(export.redwoodCards.map {
                GPUCard(pos: SIMD4($0.pos, 1), quat: $0.quat.vector, scale: SIMD4($0.scale, 0), color: SIMD4($0.color, 1))
            })
            cardCount = export.redwoodCards.count
            cardPos = buffer(card.pos)
            cardUVs = buffer(card.uv!)
            cardIndex = buffer(card.index)
            cardCornerUV = buffer(card.index.flatMap { [card.uv![Int($0) * 2], card.uv![Int($0) * 2 + 1]] })
            let (w, h) = export.cardSize
            let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm_srgb, width: w, height: h, mipmapped: true)
            td.usage = .shaderRead
            let tex = device.makeTexture(descriptor: td)!
            export.cardRGBA.withUnsafeBytes {
                tex.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: w * 4)
            }
            let q = device.makeCommandQueue()!.makeCommandBuffer()!
            let b = q.makeBlitCommandEncoder()!
            b.generateMipmaps(for: tex)
            b.endEncoding()
            q.commit()
            q.waitUntilCompleted()
            cardTexture = tex
        }

        if lightings.contains(.rays) {
            let start = Date()
            let rs = try RayScene(device: device, queue: device.makeCommandQueue()!, export: export, exhibits: exhibits, mortars: Self.mortars(world: export.worldRadius).map(\.mesh))
            print(String(format: "ray scene: %d primitive structures, %.0fM triangles, %d instances, built in %.1f s",
                         rs.blas.count, Double(rs.triangles) / 1e6, export.sprays.count + bark.count + 1 + export.rocks.count,
                         Date().timeIntervalSince(start)))
            builtRays = rs
        } else {
            builtRays = nil
            print("no ray-tracing hardware: shadow maps")
        }
        buildSigns(mesh: mesh)
        buildEdge(mesh: mesh)
        buildExhibits(loader)
        applyTime(time)
        // The export's own season, as applySeason would lay it.
        refreshFall(force: true)
    }

    /// :param jitter: Sub-pixel camera offset in pixels of `size` (x right, y down).
    func uniforms(camera: FlyCamera, aspect: Float, jitter: SIMD2<Float> = .zero, size: (Int, Int) = (1, 1)) -> FrameUniforms {
        let proj = camera.projection(aspect: aspect), view = camera.view()
        let fwd = camera.forward
        let right = simd_normalize(simd_cross(fwd, SIMD3(0, 1, 0)))
        let up = simd_cross(right, fwd)
        let tanY = tanf(camera.fov * .pi / 360)
        let vp = proj * view
        // Shift the image by the jitter: clip x, y gain offset times w, and w is -z in view space.
        var jp = proj
        jp.columns.2.x -= 2 * jitter.x / Float(size.0)
        jp.columns.2.y += 2 * jitter.y / Float(size.1)
        let jvp = jp * view
        let strength: Float = wind ? windStrength : 0
        let point = pointLights
        return FrameUniforms(
            viewProj: jvp, invViewProj: jvp.inverse,
            curViewProj: vp, prevViewProj: prevViewProj ?? vp,
            camPos: SIMD4(camera.position, 1),
            sunDir: SIMD4(sky.lightDir, 0),
            sunColor: SIMD4(sky.lightColor * sky.lightIntensity * powf(clearAir, 1.5), 0),
            skyColor: SIMD4(skyLight, 1),
            groundColor: SIMD4(look.ground, 1),
            params: SIMD4(air, exposure ?? (lifted ? 1.25 + 1 - sky.daylight : 1 + 0.5 * (1 - sky.daylight)), shadows && sky.lightCasts ? 1 : 0, barkLift),
            ao: SIMD4(!usesSkyGrid ? Float(aoRays) : skyGrid?.volume != nil ? -1 : 0, aoRange, aoStrength, frameNumber),
            camRight: SIMD4(right, tanY * aspect), camUp: SIMD4(up, tanY), camFwd: SIMD4(fwd, 0),
            fog: SIMD4(air, fogFalloff, fogAnisotropy, fogFar),
            fogGrid: SIMD4(Float(fogGrid.0), Float(fogGrid.1), Float(fogGrid.2), fogAmbient),
            screen: SIMD4(Float(size.0), Float(size.1), 0, 0),
            prevCamPos: SIMD4(prevCam?.pos ?? camera.position, prevCam == nil ? 0 : 1),
            prevCamFwd: SIMD4(prevCam?.fwd ?? fwd, 0),
            wind: SIMD4(windTime, prevWind?.time ?? windTime, strength, prevWind?.strength ?? strength),
            skySun: SIMD4(sky.sunDir, sky.daylight),
            moon: SIMD4(sky.moonDir, sky.moonFraction),
            // Stars come out as the sky darkens, the brightest first (Environment.tsx).
            skyLook: SIMD4(sky.warmth, starOpacity, 6 - 12 * sky.daylight, nightLight * powf(1 - sky.daylight, 2)),
            zenith: SIMD4(zenith, 0), horizon: SIMD4(horizon, 0),
            pointPos: (point[0].pos, point[1].pos, point[2].pos, point[3].pos),
            pointColor: (point[0].color, point[1].color, point[2].color, point[3].color),
            treeAt: litTree.tree.map { export.trees[$0] } ?? SIMD4(0, 0, 1, 1),
            // Trees.tsx treeLight: color times TREE_LIGHT_STRENGTH.
            treeGlow: SIMD4(ForestExport.hexColor("#ffe2c0") * 0.5 * litTree.amount, 0),
            // CorpusRedwood.tsx: color, strength, REDWOOD_REACH of its height, and the fog lifted.
            // 0.4 of the game's strength (0.8), which reads too bright here (Eric, 2026-12-06).
            redwoodGlow: SIMD4(ForestExport.hexColor("#fff0dc") * 0.32 * sky.lamps, redwoodHeight * 1.4),
            redwoodFog: SIMD4(0.5 * sky.lamps, 0, 0, 0),
            // Cart.tsx's spot light, hung under the lantern and aimed down and a little ahead.
            lampPos: cart.map { $0.matrix * SIMD4(-0.2, 1.1, 0.84, 1) } ?? .zero,
            lampDir: cart.map { simd_normalize($0.matrix * SIMD4(0, -1, 0.5, 0)) } ?? .zero,
            lampColor: SIMD4(ForestExport.hexColor("#f6e7c2") * 2.6, 18),
            cardMin: SIMD4(cardBox.0, 0), cardMax: SIMD4(cardBox.1, 0),
            shadowVP: shadowMaps.map { ($0.viewProj[0], $0.viewProj[1], $0.viewProj[2], $0.viewProj[3]) } ?? (vp, vp, vp, vp),
            shadowTexel: shadowMaps?.texel ?? .zero, skyGrid: skyGrid?.grid ?? SIMD4(0, 0, 0, 1),
            weather: SIMD4(Float(weather.cloud), Float(weather.skyGray), cloudTime, Float(weather.gray)),
            fogTint: SIMD4(fogTint, 0), flash: flash,
            // Unlit, so the daylight sets how bright they are (Precipitation.tsx).
            fall: SIMD4(Float(weather.rain), Float(weather.snow), fallClock, 0.07 + 0.63 * sky.daylight),
            fallWind: SIMD4(fallDrift.x, fallDrift.y, fallWind.x, fallWind.y))
    }

    /// Sends up fireworks ahead of a camera, from the mortars round the forest.
    ///
    /// :param shells: How many; 0 is the great shell, off the redwood's top.
    /// :param show: Bursts of every kind.
    /// :returns: When each shell's bang is heard, in seconds from now.
    @discardableResult
    public func launchFireworks(shells: Int, from camera: FlyCamera, show: Bool = false) -> [Float] {
        let volley = shells == 0 ? Fireworks(device, greatFrom: export.redwoodHeight, seenBy: camera)
            : Fireworks(device, shells: shells, from: camera, guns: Battery.all(world: export.worldRadius), show: show)
        fireworks.append(volley)
        return volley.bangs
    }

    /// Sends up one shell from every battery at once.
    ///
    /// :returns: When its bangs are heard, in seconds from now.
    @discardableResult
    public func launchSalute(from camera: FlyCamera) -> [Float] {
        let ring = Fireworks(device, saluteSeenBy: camera, guns: Battery.all(world: export.worldRadius))
        fireworks.append(ring)
        return ring.bangs
    }

    /// Fireworks are going off.
    public var celebrating: Bool { !fireworks.isEmpty }

    public func stepFireworks(_ dt: Float) { fireworks = fireworks.compactMap { var f = $0; return f.step(dt) ? f : nil } }

    /// Moves the rain and snow on: they fall on their own clock, and the wind that moves the leaves
    /// slants them.
    public func stepFalling(_ dt: Float) {
        guard weather.rain > 0.004 || weather.snow > 0.004 else { return }
        fallClock = fmodf(fallClock + dt, 480)
        // Gusts up to 3.5 m/s from a heading that swings slowly.
        let heading = 0.9 * sinf(0.013 * windTime) + 0.4 * sinf(0.031 * windTime + 1)
        let gust = wind ? 3.5 * min(1, max(0, 0.4 + 0.35 * sinf(0.21 * windTime) + 0.25 * sinf(0.53 * windTime + 1))) * windStrength / 0.6 : 0
        fallWind = SIMD2(cosf(heading), sinf(heading)) * gust
        fallDrift += fallWind * dt
    }

    /// The crowns' heights as a map, a dome on each tree, highest where they meet.
    ///
    /// :param bare: Winter: only the evergreens shelter anything.
    private func makeCrownRoof(bare: Bool) -> MTLTexture {
        let half = Int(ceilf(export.worldRadius)), side = 2 * half
        var top = [Float](repeating: 0, count: side * side)
        // A tree whose leaves all stay is an evergreen.
        let sprays = export.treeSprays.count == export.trees.count ? export.treeSprays : []
        for (n, t) in export.trees.enumerated() {
            if bare, sprays.isEmpty || !sprays[n].sprays.allSatisfy({ export.sprays[$0].color.w < 0 }) || sprays[n].sprays.isEmpty { continue }
            // The light reaches a tenth past the crown; its outer twigs let the rain through.
            let r = t.z / 1.1 * 0.8
            guard r > 0 else { continue }
            func cells(_ c: Float) -> ClosedRange<Int> {
                let a = max(0, Int(floorf(c - r)) + half), b = min(side - 1, Int(floorf(c + r)) + half)
                return a...max(a, b)
            }
            for j in cells(t.y) {
                for i in cells(t.x) {
                    let d = hypotf(Float(i - half) + 0.5 - t.x, Float(j - half) + 0.5 - t.y) / r
                    if d < 1 { top[j * side + i] = max(top[j * side + i], t.w * (0.35 + 0.65 * sqrtf(1 - d * d))) }
                }
            }
        }
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r32Float, width: side, height: side, mipmapped: false)
        d.usage = .shaderRead
        let map = device.makeTexture(descriptor: d)!
        top.withUnsafeBytes { map.replace(region: MTLRegionMake2D(0, 0, side, side), mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: side * 4) }
        return map
    }

    /// The bolt, in the sky behind the forest.
    private func drawBolt(_ enc: MTLRenderCommandEncoder, _ f: inout FrameUniforms) {
        guard !softFlashes, flash.w > 0.001, !storm.bolt.isEmpty else { return }
        enc.setRenderPipelineState(pipes.boltPipeline)
        enc.setVertexBytes(storm.bolt, length: storm.bolt.count * MemoryLayout<BoltPiece>.stride, index: 0)
        enc.setVertexBytes(&f, length: MemoryLayout<FrameUniforms>.stride, index: 2)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: storm.bolt.count)
    }

    /// Rain and snow round the camera, as much as the weather says is falling.
    private func drawFalling(_ enc: MTLRenderCommandEncoder, _ camera: FlyCamera, _ f: inout FrameUniforms) {
        guard camera.position.y < fallCeiling, weather.rain > 0.004 || weather.snow > 0.004 else { return }
        let bare = season == "winter"
        if crownRoof?.bare != bare { crownRoof = (makeCrownRoof(bare: bare), bare) }
        enc.setRenderPipelineState(pipes.fallPipeline)
        enc.setDepthStencilState(depthTest)
        enc.setVertexBytes(&f, length: MemoryLayout<FrameUniforms>.stride, index: 2)
        enc.setFragmentBytes(&f, length: MemoryLayout<FrameUniforms>.stride, index: 0)
        enc.setVertexTexture(crownRoof?.map, index: 0)
        // In the game's 21 m, but far more than it draws: up to 2.6 times its rain and 23 times its snow.
        for (amount, most, snow) in [(weather.rain, 2700 + 4300 * weather.rain, Float(0)), (weather.snow, 13000 + 35000 * weather.snow, 1)] where amount > 0.004 {
            var what = SIMD4<Float>(snow, 21, ceilf(export.worldRadius), 0)
            enc.setVertexBytes(&what, length: 16, index: 1)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: max(1, Int(most * min(1, amount))))
        }
    }

    /// Moves the meteors on and lights new ones.
    public func stepMeteors(_ dt: Float) {
        let pinned = export.showers.first { $0.key == meteorPin.shower }
        meteors.step(dt, showers: export.showers, lon: pinned?.peak ?? sky.solarLon, radiants: sky.radiants,
                     boost: meteorsFall ? meteorPin.boost : 0, swarm: visitor?.swarm ?? 0)
    }

    /// The lantern cart; nil until it is first driven.
    public var cart: Cart?
    /// Where the cart's ray instances wait until then.
    static let cartAway = Builder.translate(SIMD3(0, -100, 0))
    /// The cart's nodes last frame, for motion vectors.
    private var prevCart: [simd_float4x4]?
    /// The plain cart's books, which the load's parts are made from; how many parts the cart has without any.
    private var parkedLoad: ExhibitGPU?
    private var cartParts = 0
    /// A load the ray scene does not have yet.
    private var newLoad: [SIMD3<Float>]?
    /// Exports from before the cart have none.
    public var hasCart: Bool { exhibits.contains(where: \.isCart) }

    /// Puts the cart down, at rest, clear of any trunk.
    public func placeCart(_ x: Float, _ z: Float, _ yaw: Float) {
        let brisk = cart?.brisk ?? false
        cart = Cart(x: x, z: z, yaw: yaw, world: cartWorld)
        cart!.brisk = brisk
        prevCart = nil
    }

    /// The guided tour driving the cart; nil while the rider does.
    public private(set) var tour: Tour?
    /// The groves stopped at on the lap under way: a tour broken off picks up where it left off.
    public internal(set) var visited: [String] = []

    /// Sets off on the tour from where the cart stands.
    public func startTour() {
        guard let c = cart, let map = export.tour else { return }
        tour = Tour(map, x: Double(c.x), z: Double(c.z), yaw: Double(c.yaw), visited: visited)
    }

    /// Ends the tour and puts its trail away.
    public func endTour() {
        guard tour != nil else { return }
        tour = nil
        trailGrove = nil
    }

    /// The tour's hands on the cart (Player.tsx). The rider may add throttle; steering, braking or
    /// reversing takes the cart back.
    private func steerTour(_ input: inout CartInput, dt: Float, busy: Bool) {
        // The frame it came home was the last.
        if tour?.done == true || abs(input.steer) > 0.38 || input.brake || input.throttle < 0 { endTour() }
        guard tour != nil, let c = cart else { return }
        let t = tour!.drive(x: Double(c.x), z: Double(c.z), yaw: Double(c.yaw), speed: Double(c.speed), dt: Double(dt), busy: busy)
        // The tour steers the same whatever the rider's steering response.
        input.steer = Float(t.steer) / c.response
        if input.throttle == 0 { input.throttle = Float(t.throttle) }
        input.brake = t.brake
        if let stop = tour!.stop, !visited.contains(stop) { visited.append(stop) }
        if tour!.done { visited = [] }
        // The grove it is heading for has its ring drawn wide.
        let grove = t.genre.isEmpty ? nil : t.genre
        if trailGrove != grove { trailGrove = grove }
    }

    /// Drives the cart a frame and takes the camera along.
    ///
    /// :param busy: The tour is still reading a grove aloud, and waits at its sign.
    public func ride(_ view: Cart.View, _ input: CartInput, _ camera: inout FlyCamera, dt: Float, busy: Bool = false) {
        guard cart != nil else { return }
        var input = input
        steerTour(&input, dt: dt, busy: busy)
        cart!.step(input, cartWorld, dt: dt)
        cart!.carry(&camera, view, dt: dt)
        let at = SIMD2(cart!.x, cart!.z)
        rider = at
        // At the stop the trail led to, the trail is put away (Player.tsx TRAIL_ARRIVED).
        if tour == nil, let to = export.trails.first(where: { $0.genre == trailGrove })?.at, simd_distance(to, at) < 9 { trailGrove = nil }
    }

    /// What the cart drives among, from the paving's meshes and the rose's disc.
    private(set) lazy var cartWorld = CartWorld(
        trunks: export.trunks, obstacles: export.obstacles, radius: export.worldRadius,
        paving: export.roads.flatMap { r in r.index.map { SIMD3(r.pos[Int($0) * 3], r.pos[Int($0) * 3 + 1], r.pos[Int($0) * 3 + 2]) } },
        rose: export.rose.map { SIMD2($0.radius, $0.y) } ?? .zero)

    /// The tree lit at night and how far up its lamps are.
    private var litTree: (tree: Int?, amount: Float) = (nil, 0)

    /// Lights the tree nearest the rider at night, as Trees.tsx's frame loop does: fully within
    /// 10 m of its trunk, not at all past 20, and only once the cart is down to 1.5 m a second, so a
    /// tree lights when the rider stops by it, not as the cart rolls past. A new tree waits for the
    /// old one's lamps to go out.
    ///
    /// :param rider: The rider's x and z; the camera stands in for the cart.
    /// :param speed: The cart's speed, m/s.
    /// :param dt: Seconds since the last call; infinity skips the fade.
    public func lightTree(near rider: SIMD2<Float>, speed: Float = 0, dt: Float) {
        func distance(_ i: Int) -> Float { simd_distance(SIMD2(export.trees[i].x, export.trees[i].y), rider) }
        let reach: Float = 20, full: Float = 10
        var want: Int?, best = Float.infinity
        if sky.lamps > 0, abs(speed) <= 1.5 {
            for i in export.trees.indices where distance(i) < min(best, reach) && (year == nil || stands(export.growth[i].book.year)) { want = i; best = distance(i) }
            // Keep the lit tree unless another is clearly nearer, so walking between two does not flicker.
            if let cur = litTree.tree, cur != want, distance(cur) < min(reach, best + 2) { want = cur; best = distance(cur) }
        }
        if want != litTree.tree, litTree.amount <= 0.01 { litTree.tree = want }
        let target = want != nil && want == litTree.tree ? sky.lamps * (1 - min(1, max(0, (best - full) / (reach - full)))) : 0
        // TREE_LIGHT_RATE, in full swings a second.
        let step = dt * 1.2
        litTree.amount += max(-step, min(step, target - litTree.amount))
    }

    /// The signposts, the genre marks and the redwood's plaque (Signs.swift), as the game builds
    /// them: plain parts in their colors, faces painted as the game's canvases.
    private func buildSigns(mesh: (MeshArrays, MeshDraw, MTLTexture?, MTLTexture?) -> GPUMesh) {
        guard !export.signs.isEmpty || !export.marks.isEmpty || !export.plaques.isEmpty else { return }
        let queue = device.makeCommandQueue()!
        let white = Faces.texture(device, queue, [255, 255, 255, 255], 1, 1)
        func lin(_ hex: String) -> SIMD4<Float> { SIMD4(ForestExport.hexColor(hex), 1) }
        // Signposts.tsx: the lamps come on as the light goes (sky.ts lamps), and each
        // face glows through its own lamp-lit copy (lampWash), the game's fake for sign lamps.
        // applyTime sets how far they are up, from each mesh's `lamp`.
        let lampGlow = ForestExport.hexColor("#ffe8c0")
        var lens = Builder()
        let spillTex = Faces.texture(device, queue, Faces.spill(), 64, 64)
        func spill(_ o: SIMD3<Float>, _ yaw: Float, z: Float, width: Float) {
            var b = Builder(origin: o, yaw: yaw)
            var scale = matrix_identity_float4x4
            scale.columns.0.x = width; scale.columns.1.y = 1.6
            b.local = Builder.translate(SIMD3(0, 0.08, z)) * Builder.rotateX(-.pi / 2) * scale
            b.circle(1, segments: 24)
            var s = mesh(b.mesh, MeshDraw(color: SIMD4(0, 0, 0, 1), mode: 8, uvScale: 1, emissive: SIMD4(0, 0, 0, 1)), spillTex, nil)
            s.lamp = (.zero, ForestExport.hexColor("#ffd9a0") * 0.22)
            spills.append(s)
        }
        func solid(_ b: Builder, _ hex: String) {
            if !b.index.isEmpty { signMeshes.append(mesh(b.mesh, MeshDraw(color: lin(hex), mode: 0, uvScale: 1), white, nil)) }
        }
        // FOREST_FACES=DIR writes every painted face as a PNG, to read them.
        let dump = ProcessInfo.processInfo.environment["FOREST_FACES"].map { URL(fileURLWithPath: $0) }
        var dumped = 0
        func save(_ px: [UInt8], _ w: Int, _ h: Int) {
            guard let dump else { return }
            var copy = px
            let ctx = CGContext(data: &copy, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            #if os(macOS)
            let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
            try? rep.representation(using: .png, properties: [:])?.write(to: dump.appendingPathComponent(String(format: "face-%02d.png", dumped)))
            #endif
            dumped += 1
        }
        func face(_ b: Builder, _ px: [UInt8], _ w: Int, _ h: Int, lamps: [CGFloat], glow: Float) {
            save(px, w, h)
            var g = mesh(b.mesh, MeshDraw(color: SIMD4(1, 1, 1, 1), mode: 0, uvScale: 1, emissive: SIMD4(0, 0, 0, 1)),
                         Faces.texture(device, queue, px, w, h), nil)
            g.glow = Faces.texture(device, queue, Faces.lampWash(px, w, h, lamps: lamps), w, h)
            g.lamp = (.zero, lampGlow * glow)
            signMeshes.append(g)
        }
        var wood = Builder(), rail = Builder(), metal = Builder()
        for sg in export.signs {
            let o = SIMD3<Float>(sg.x, 0, sg.z)
            wood.origin = o; wood.yaw = sg.yaw; rail.origin = o; rail.yaw = sg.yaw; metal.origin = o; metal.yaw = sg.yaw
            for px: Float in [-1.6, 1.6] { wood.cylinder(SIMD3(px, 1.48, 0.07), top: 0.08, bottom: 0.11, height: 2.96, segments: 6) }
            for px: Float in [-0.8, 0.8] { metal.cylinder(SIMD3(px, 1.745, 0.07), top: 0.012, bottom: 0.012, height: 0.15, segments: 4) }
            rail.box(SIMD3(0, 2.92, 0.07), SIMD3(3.4, 0.08, 0.16))
            var board = Builder(origin: o, yaw: sg.yaw)
            board.box(SIMD3(0, 2.35, 0.07), SIMD3(3.0, 1.05, 0.08))
            face(board, Faces.sign(sg), 1024, 360, lamps: [0.27, 0.73], glow: 0.95)
            var plate = Builder(origin: o, yaw: sg.yaw)
            plate.box(SIMD3(0, 1.5, 0.07), SIMD3(2.2, 0.352, 0.04))
            face(plate, Faces.speciesPlate(sg), 1024, 164, lamps: [0.5], glow: 0.95 * 0.6)
            for px: Float in [-0.8, 0.8] { metal.signLamp(at: SIMD3(px, 2.96, 0.11), lens: &lens) }
            spill(o, sg.yaw, z: 1.1, width: 1.9)
            var gem = Builder(origin: o, yaw: sg.yaw)
            gem.octahedron(SIMD3(0, 3.05, 0), 0.12)
            signMeshes.append(mesh(gem.mesh, MeshDraw(color: lin(sg.color), mode: 0, uvScale: 1,
                                                      emissive: SIMD4(ForestExport.hexColor(sg.color) * 0.22, 0)), white, nil))
        }
        // An exhibit's plaque comes into the timeline with it, so it has meshes of its own.
        func lectern(_ p: Plaque) {
            let o = SIMD3<Float>(p.x, 0, p.z)
            wood.origin = o; wood.yaw = p.yaw; metal.origin = o; metal.yaw = p.yaw
            for px: Float in [-1.25, 1.25] { wood.cylinder(SIMD3(px, 0.65, 0), top: 0.07, bottom: 0.09, height: 1.3, segments: 6) }
            metal.cylinder(SIMD3(0, 2.37, -0.21), top: 0.02, bottom: 0.02, height: 0.28, segments: 6)
            var board = Builder(origin: o, yaw: p.yaw)
            board.box(SIMD3(0, 1.55, 0.05), SIMD3(3.0, 1.5, 0.06), tilt: -0.35)
            face(board, Faces.plaque(p), 1536, 768, lamps: [0.5], glow: 0.95)
            metal.signLamp(at: SIMD3(0, 2.42, -0.21), reach: 0.55, lens: &lens)
            spill(o, p.yaw, z: 1.2, width: 1.8)
        }
        func finish() {
            solid(wood, "#4a3a2a")
            solid(rail, "#3a322c")
            solid(metal, "#2b2d30")
            (wood, rail, metal) = (Builder(), Builder(), Builder())
            // The lamps' lenses are unlit (meshBasicMaterial): all emission.
            guard !lens.index.isEmpty else { return }
            var l = mesh(lens.mesh, MeshDraw(color: SIMD4(0, 0, 0, 1), mode: 0, uvScale: 1), white, nil)
            l.lamp = (ForestExport.hexColor("#3a2c1c"), ForestExport.hexColor("#fff1d6"))
            signMeshes.append(l)
            lens = Builder()
        }
        for p in export.plaques where p.year == nil { lectern(p) }
        finish()
        for p in export.plaques where p.year != nil {
            let (signs, pools) = (signMeshes.count, spills.count)
            lectern(p)
            finish()
            for i in signs..<signMeshes.count { signMeshes[i].year = p.year }
            for i in pools..<spills.count { spills[i].year = p.year }
        }
        for m in export.marks {
            var disc = Builder()
            disc.markDisc(m)
            // Painted on the plaza: drawn with the flats, its texture's alpha clear outside the band.
            let px = Faces.mark(m)
            save(px, 512, 512)
            flats.append(mesh(disc.mesh, MeshDraw(color: SIMD4(1, 1, 1, 1), mode: 6, uvScale: 1), Faces.texture(device, queue, px, 512, 512), nil))
        }
        if let r = export.rose {
            var disc = Builder()
            disc.markDisc(GenreMark(x: 0, y: r.y, z: 0, turn: 0, radius: r.radius, svg: ""), segments: 64)
            let px = r.drawing.paint()
            save(px, r.drawing.width, r.drawing.height)
            flats.append(mesh(disc.mesh, MeshDraw(color: SIMD4(1, 1, 1, 1), mode: 6, uvScale: 1),
                              Faces.texture(device, queue, px, r.drawing.width, r.drawing.height), nil))
        }
        print("signs \(export.signs.count), marks \(export.marks.count), plaques \(export.plaques.count)")
    }

    /// The fireworks' mortars (Mortars.tsx): batteries all round the forest, each a timber rack of five
    /// fanned tubes and, behind it, three big steel guns in a box of sand.
    private static func mortars(world: Float) -> [(mesh: MeshArrays, color: String)] {
        var tubes = Builder(), steel = Builder(), mouths = Builder(), wood = Builder(), sand = Builder()
        func tube(_ b: inout Builder, _ r: Float, _ length: Float, lean: Float, _ at: SIMD3<Float>) {
            let m = Builder.translate(at) * Builder.rotateX(lean)
            b.local = m
            b.cylinder(SIMD3(0, length / 2, 0), top: r, bottom: r, height: length, segments: 12, cap: false)
            b.cylinder(SIMD3(0, length - 0.025, 0), top: r * 1.1, bottom: r * 1.1, height: 0.05, segments: 12)
            mouths.local = m * Builder.translate(SIMD3(0, length + 0.004, 0)) * Builder.rotateX(-.pi / 2)
            mouths.circle(r * 0.86, segments: 12)
        }
        for g in Battery.all(world: world) {
            let o = SIMD3(g.at.x, 0, g.at.y)
            (tubes.origin, steel.origin, mouths.origin, wood.origin, sand.origin) = (o, o, o, o, o)
            (tubes.yaw, steel.yaw, mouths.yaw, wood.yaw, sand.yaw) = (g.yaw, g.yaw, g.yaw, g.yaw, g.yaw)
            for (i, lean) in Battery.leans.enumerated() { tube(&tubes, 0.085, Battery.length, lean: lean, SIMD3(0, Battery.foot, Float(i - 2) * Battery.gap)) }
            for z: Float in [-0.62, 0, 0.62] { tube(&steel, 0.17, 1.4, lean: 0, SIMD3(0.95, 0.05, z)) }
            for x: Float in [-0.11, 0.11] {
                wood.box(SIMD3(x, 0.17, 0), SIMD3(0.04, 0.14, 1.7))
                wood.box(SIMD3(x, 0.62, 0), SIMD3(0.04, 0.1, 2))
            }
            for side: Float in [-1, 1] {
                wood.box(SIMD3(0, 0.04, 0.84 * side), SIMD3(0.9, 0.08, 0.1))
                wood.box(SIMD3(0, 0.36, 0.9 * side), SIMD3(0.26, 0.68, 0.05))
                wood.box(SIMD3(0.95 + 0.35 * side, 0.25, 0), SIMD3(0.05, 0.5, 2.1))
                wood.box(SIMD3(0.95, 0.25, 1.05 * side), SIMD3(0.7, 0.5, 0.05))
            }
            sand.box(SIMD3(0.95, 0.42, 0), SIMD3(0.68, 0.04, 2.08))
        }
        return [(tubes.mesh, "#8a4a2c"), (steel.mesh, "#59605f"), (mouths.mesh, "#070707"), (wood.mesh, "#7a6243"), (sand.mesh, "#b59f72")]
    }

    /// What stands round the forest's edge: the mortars, and the fence (Fence.tsx).
    private func buildEdge(mesh: (MeshArrays, MeshDraw, MTLTexture?, MTLTexture?) -> GPUMesh) {
        let white = Faces.texture(device, device.makeCommandQueue()!, [255, 255, 255, 255], 1, 1)
        func add(_ m: MeshArrays, _ hex: String, copies: Int = 1, glow: Float = 0) {
            let color = ForestExport.hexColor(hex)
            var g = mesh(m, MeshDraw(color: SIMD4(color, 1), mode: 0, uvScale: 1, pad0: 3, pad1: UInt32(copies)), white, nil)
            g.copies = copies
            if glow > 0 { g.lamp = (.zero, color * glow) }
            edgeMeshes.append(g)
        }
        let world = export.worldRadius, panels = Fence.ring(world: world).panels
        for m in Self.mortars(world: world) { add(m.mesh, m.color) }
        add(Fence.mesh(world: world, .iron), "#151b18", copies: panels)
        add(Fence.mesh(world: world, .copper), "#c77c48", copies: panels)
        add(Fence.mesh(world: world, .gold), "#d4af5a", copies: panels, glow: 0.6)
        add(Fence.mesh(world: world, .die), "#2f8f74", copies: panels, glow: 0.6)
        signMeshes += edgeMeshes
    }

    /// The exhibits' parts on the GPU. Textures the game paints on canvases at runtime (the
    /// sundial's engraving, the uplights' pools) are replayed from the export's recording.
    private func buildExhibits(_ loader: MTKTextureLoader) {
        func buffer<T>(_ a: [T]) -> MTLBuffer {
            a.withUnsafeBytes { device.makeBuffer(bytes: $0.baseAddress!, length: max($0.count, 16), options: .storageModeShared)! }
        }
        var cache: [String: MTLTexture] = [:]
        func image(_ file: String?, srgb: Bool) -> MTLTexture? {
            guard let file else { return nil }
            let key = "\(file):\(srgb)"
            if let t = cache[key] { return t }
            let t = try? loader.newTexture(URL: export.dir.appendingPathComponent(file), options: [.SRGB: srgb, .generateMipmaps: true])
            if t == nil { print("exhibit texture \(file) did not load") }
            cache[key] = t
            return t
        }
        let queue = device.makeCommandQueue()!
        var painted: [String: MTLTexture] = [:]
        func paint(_ d: CanvasDrawing) -> MTLTexture {
            let key = "\(d.width)x\(d.height):\(d.ops.count):\(d.gradients.count)"
            if let t = painted[key] { return t }
            var px = d.paint()
            let t = Faces.texture(device, queue, px, d.width, d.height)
            painted[key] = t
            // FOREST_FACES=DIR writes these too, as the signs' faces.
            if let dir = ProcessInfo.processInfo.environment["FOREST_FACES"],
               let cg = CGContext(data: &px, width: d.width, height: d.height, bitsPerComponent: 8, bytesPerRow: d.width * 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage() {
                #if os(macOS)
                try? NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])?
                    .write(to: URL(fileURLWithPath: dir).appendingPathComponent("canvas-\(painted.count).png"))
                #endif
            }
            return t
        }
        var triangles = 0, skipped = 0
        // The visitor's tree: three shapes, many pieces.
        var shapes: [String: ExhibitGPU] = [:]
        exhibitParts = exhibits.map { e in
            e.parts.compactMap { p -> ExhibitGPU? in
                let m = e.materials[p.material]
                if p.node >= 0, e.nodes[p.node].visitor?.part.rawValue == p.tag, var same = shapes[p.tag] {
                    same.node = p.node
                    return same
                }
                // A canvas texture the export could not carry, on added light: nothing to add.
                if m.additive && m.canvas && m.drawing == nil { skipped += 1; return nil }
                let map = m.drawing.map(paint) ?? image(m.map, srgb: true), nmap = image(m.normalMap, srgb: false), mr = image(m.metalRoughMap, srgb: false)
                var flags: UInt32 = 0
                if map != nil { flags |= 1 }
                if nmap != nil { flags |= 2 }
                if mr != nil { flags |= 4 }
                if m.unlit { flags |= 8 }
                if m.additive { flags |= 16 }
                triangles += p.mesh.index.count / 3
                let part = ExhibitGPU(
                    pos: buffer(p.mesh.pos), normal: buffer(p.mesh.normal!), uv: p.mesh.uv.map(buffer), index: buffer(p.mesh.index),
                    indexCount: p.mesh.index.count, node: p.node, cull: m.side == 2 ? .none : m.side == 1 ? .front : .back,
                    additive: m.additive, casts: p.casts,
                    draw: ExhibitDraw(color: m.color, normalScale: m.normalScale, metalness: m.metalness, roughness: m.roughness, flags: flags),
                    material: m, tag: p.tag, map: map, normalMap: nmap, metalRough: mr)
                if !p.tag.isEmpty { shapes[p.tag] = part }
                return part
            }
        }
        if let i = exhibits.firstIndex(where: \.isCart) {
            func parked(_ p: ExhibitGPU) -> Bool { Exhibit.isParkedLoad(node: p.node, p.material) }
            parkedLoad = exhibitParts[i].first(where: parked)
            exhibitParts[i].removeAll(where: parked)
            cartParts = exhibitParts[i].count
        }
        // The Wheel's studs each get a color and a height of their own (show(wheel:)).
        let groves = export.tour?.stops.count ?? 0
        for i in exhibits.indices where exhibits[i].hasStuds(groves) {
            exhibitParts[i].append(contentsOf: exhibitParts[i].removeLast().split(groves, device))
        }
        if exhibits.contains(where: { $0.id == "wayfarer" && !$0.hasStuds(groves) }) { print("the Wayfarer's Wheel is not as Wheel.swift knows it: it stays dark") }
        show(wheel: WheelLook(stops: [], tally: [:], tier: 0, laps: 0))
        print(String(format: "exhibits %d, %d parts, %.0fk triangles", exhibits.count, exhibitParts.reduce(0) { $0 + $1.count },
                     Double(triangles) / 1e3) + (skipped > 0 ? ", \(skipped) canvas-painted parts not drawn" : ""))
    }

    /// Fills the cart with the books pressed.
    ///
    /// :param books: In the order pressed, each in its grove's color.
    public func show(load books: [(slug: String, genre: String)]) {
        light(books.count)
        guard let i = exhibits.firstIndex(where: \.isCart), let parkedLoad else { return }
        exhibitParts[i].removeSubrange(cartParts...)
        var all: [SIMD3<Float>] = []
        let placed = books.prefix(CartBook.capacity).enumerated().map { (mesh: CartBook($0, slug: $1.slug).mesh, genre: $1.genre) }
        for (genre, some) in Dictionary(grouping: placed, by: \.genre) {
            let mesh = (pos: some.flatMap(\.mesh.pos), normal: some.flatMap(\.mesh.normal))
            var part = parkedLoad.with(mesh, casts: true, device)
            part.paint(export.tour?.groves.first { $0.genre == genre }?.color ?? "#6b5a46", metalness: 0, roughness: 0.7)
            exhibitParts[i].append(part)
            all += mesh.pos
        }
        newLoad = all
    }

    /// Stands the Wheel's redwood where its pin was, on the boss at its center.
    private func growWheelRedwood(_ i: Int, laps: Int) {
        let e = exhibits[i], stop = export.tour!.stops[0], first = e.parts[Exhibit.Wheel.studs].mesh.pos
        // Full grown, as tall as the redwood is on the Wheel's map: by how far out the first stud is.
        let run = first.count / export.tour!.stops.count, n = Float(run / 3)
        let x = stride(from: 0, to: run, by: 3).reduce(0) { $0 + first[$1] } / n - e.x
        let z = stride(from: 2, to: run, by: 3).reduce(0) { $0 + first[$1] } / n - e.z
        let full = export.redwoodHeight * hypotf(x, z) / hypotf(Float(stop.at.x), Float(stop.at.y))
        let tree = WheelLook.redwood(height: WheelLook.redwoodHeight(laps, full: full), at: SIMD3(e.x, 0.975, e.z))
        exhibitParts[i][Exhibit.Wheel.pin] = exhibitParts[i][Exhibit.Wheel.pin].with(tree, device)
    }

    /// The middle of the Wayfarer's Wheel's table.
    var wheelTable: SIMD3<Float>? { exhibits.first { $0.id == "wayfarer" }.map { SIMD3($0.x, 0.95, $0.z) } }

    /// Shows the rider's progress on the Wayfarer's Wheel.
    public func show(wheel look: WheelLook) {
        guard let map = export.tour, let i = exhibits.firstIndex(where: { $0.hasStuds(map.stops.count) }) else { return }
        exhibitParts[i][Exhibit.Wheel.rim].paint(WheelLook.rim[look.tier], metalness: 0.85, roughness: 0.3)
        growWheelRedwood(i, laps: look.laps)
        let gold = look.laps > 0
        exhibitParts[i][Exhibit.Wheel.pin].paint(gold ? "#e2b83f" : "#4a3a26", glow: gold ? "#3a2804" : "#000000",
                                                 metalness: 0.9, roughness: 0.25)
        let studs = exhibits[i].parts[Exhibit.Wheel.studs].mesh.pos
        let run = studs.count / map.stops.count
        for (s, stop) in map.stops.enumerated() {
            let part = Exhibit.Wheel.studs + s
            if look.stops.contains(stop.genre) {
                // Enamel in the grove's color.
                let color = map.groves.first { $0.genre == stop.genre }?.color ?? "#ffffff"
                exhibitParts[i][part].paint(color, metalness: 0.15, roughness: 0.45)
            } else {
                exhibitParts[i][part].paint("#5a4128", metalness: 0.6, roughness: 0.45)
            }
            // Scaled about the middle of its base.
            var lo = SIMD3<Float>(repeating: .infinity), hi = -lo
            for v in stride(from: s * run, to: (s + 1) * run, by: 3) {
                let p = SIMD3(studs[v], studs[v + 1], studs[v + 2])
                lo = simd_min(lo, p); hi = simd_max(hi, p)
            }
            let base = SIMD3((lo.x + hi.x) / 2, lo.y, (lo.z + hi.z) / 2), size = WheelLook.studScale(look.tally[stop.genre] ?? 0)
            let scale = simd_float4x4(diagonal: SIMD4(size.r, size.h, size.r, 1))
            let m = Builder.translate(base) * scale * Builder.translate(-base)
            (exhibitParts[i][part].draw.model, exhibitParts[i][part].draw.prevModel) = (m, m)
        }
    }

    /// The exhibits' moving groups this frame and last (Exhibit.poses), and the copies that move
    /// their ray instances to match, encoded before the refit.
    private func exhibitPoses(_ f: FrameUniforms, _ cb: MTLCommandBuffer) -> [(now: [simd_float4x4], prev: [simd_float4x4])] {
        var moves: [(index: Int, m: simd_float4x4)] = []
        cartMoved = false
        let poses = exhibits.enumerated().map { i, e -> (now: [simd_float4x4], prev: [simd_float4x4]) in
            guard !e.nodes.isEmpty else { return ([], []) }
            if e.isCart {
                guard let cart else { return ([], []) }
                let now = e.poses(cart.rolled).map { cart.matrix * $0 }, prev = prevCart ?? now
                cartMoved = prevCart != now
                prevCart = now
                if let rs = rayScene {
                    for (n, index) in rs.exhibitInstances[i].enumerated() where index >= 0 { moves.append((index, now[n])) }
                    moves.append((rs.load, now[0]))
                    if let pos = newLoad {
                        rs.encodeLoad(cb, pos)
                        (newLoad, cartMoved) = (nil, true)
                    }
                }
                return (now, prev)
            }
            if e.flyover != nil, let w = flyoverWorld {
                let craft = flyoverClock.flatMap { Flyover.matrix($0, w) }
                let ship = flyoverClock.flatMap { t in (airshipEvent ? Airship.pose(t, w) : Airship.passPose(t, w)).map { Flyover.frame($0.pos, $0.yaw) } }
                func frame(_ c: (pos: SIMD3<Float>, yaw: Float, grow: Float, flight: Int)?, _ kind: String) -> simd_float4x4? {
                    c.flatMap { caughtCrates.contains("\(kind):\($0.flight)") ? nil : Flyover.frame($0.pos, $0.yaw, max($0.grow, 1e-3)) }
                }
                let box = frame(flyoverClock.flatMap { Flyover.crate($0, w) }, "wing")
                let shipBox = airshipEvent ? frame(flyoverClock.flatMap { Airship.crate($0, w) }, "ship") : nil
                guard craft != nil || box != nil || ship != nil || shipBox != nil else {
                    if !flyoverHidden {
                        // Out of the sky, its ray instances wait under the ground with the cart's.
                        for index in rayScene?.exhibitInstances[i] ?? [] where index >= 0 { moves.append((index, Self.cartAway)) }
                        (flyoverHidden, prevFlyover, cartMoved) = (true, nil, true)
                    }
                    return ([], [])
                }
                // Node 0 is the craft, node 1 its crate, 2 the airship and 3 the airship's crate
                // (export_exhibits.mjs FlyoverView); an export from before the airship has the first two only.
                let was = flyoverShown, frames = [craft, box, ship, shipBox]
                flyoverShown = frames.map { $0 != nil }
                let now = e.poses(0).enumerated().map { n, rest in ((n < frames.count ? frames[n] : nil) ?? Self.cartAway) * rest }
                // A node just out has no last frame to blur from.
                let prev = prevFlyover.map { p in now.indices.map { was.indices.contains($0) && was[$0] ? p[$0] : now[$0] } } ?? now
                if prevFlyover != now || flyoverHidden { cartMoved = true }
                (prevFlyover, flyoverHidden) = (now, false)
                for (n, index) in (rayScene?.exhibitInstances[i] ?? []).enumerated() where index >= 0 { moves.append((index, now[n])) }
                return (now, prev)
            }
            if e.visitor != nil {
                guard let visitor else {
                    if !visitorHidden {
                        let rest = e.poses(0)
                        for (n, index) in (rayScene?.exhibitInstances[i] ?? []).enumerated() where index >= 0 { moves.append((index, RayScene.speck(rest[n], at: e.center))) }
                        (visitorHidden, visitorPoses, cartMoved) = (true, nil, true)
                    }
                    return ([], [])
                }
                let prev = visitorPoses
                if let prev, visitor.atRest, visitorSettled { return (prev.world, prev.world) }
                let now = e.poses(visitor)
                (visitorPoses, visitorSettled, visitorHidden, cartMoved) = (now, visitor.atRest, false, true)
                for (n, index) in (rayScene?.exhibitInstances[i] ?? []).enumerated() where index >= 0 {
                    moves.append((index, now.shown[n] ? now.world[n] : RayScene.speck(now.world[n], at: e.center)))
                }
                return (now.world, prev?.world ?? now.world)
            }
            let now = e.poses(f.wind.x)
            if let rs = rayScene {
                let there = stands(e.year)
                for (n, index) in rs.exhibitInstances[i].enumerated() where index >= 0 { moves.append((index, there ? now[n] : RayScene.speck(now[n], at: e.center))) }
            }
            return (now, f.wind.y == f.wind.x ? now : e.poses(f.wind.y))
        }
        if let grown, let rs = rayScene { rs.encodeRedwood(cb, grown) }
        let aged = !yearMoves.isEmpty
        moves += yearMoves
        (grown, yearMoves) = (nil, [])
        // Still, the instances keep where they were last moved.
        if f.wind.z > 0 || f.wind.w > 0 || cartMoved || aged { rayScene?.encodeMoves(cb, moves, slot: slot, ring: ForestRenderer.ring) }
        return poses
    }

    private func drawExhibits(_ enc: MTLRenderCommandEncoder, _ poses: [(now: [simd_float4x4], prev: [simd_float4x4])],
                              _ planes: [SIMD4<Float>], additive: Bool, visitorOnly: Bool = false, _ f: inout FrameUniforms) {
        // The beacons blink at night, a quarter second in every second and a half, by the clock
        // rather than the wind's (WindSculptures.tsx Beacon); a strobe blinks by day too.
        let blink = fmod(beaconTime ?? Date().timeIntervalSince(started), 1.5) < 0.25
        enc.setFragmentTexture(moonMap, index: 3)
        enc.setFragmentSamplerState(sampler, index: 0)
        enc.setVertexBytes(&f, length: MemoryLayout<FrameUniforms>.stride, index: 4)
        enc.setFragmentBytes(&f, length: MemoryLayout<FrameUniforms>.stride, index: 0)
        let litDies = visitor?.litDies ?? []
        for (i, e) in exhibits.enumerated() {
            // The visitor's beams hang in the air, so they come after everything else.
            if e.visitor != nil ? visitorPoses == nil || additive != visitorOnly : visitorOnly { continue }
            // The cart's sphere goes where it does.
            if e.isCart && cart == nil || !stands(e.year) { continue }
            // The Cyberwing, when it is in the sky.
            if e.flyover != nil && poses[i].now.isEmpty { continue }
            let at = e.isCart ? cart!.matrix * SIMD4(e.center, 1) : SIMD4(e.center, 1)
            // The visitor comes in from far off; the Cyberwing's two nodes are tested one by one below.
            guard visitor?.over == false && e.visitor != nil || e.flyover != nil || FlyCamera.sphereVisible(planes, SIMD3(at.x, at.y, at.z), e.radius) else { continue }
            for p in exhibitParts[i] where p.additive == additive && p.indexCount > 0 {
                if e.flyover != nil {
                    guard flyoverShown.indices.contains(p.node), flyoverShown[p.node] else { continue }
                    let c = poses[i].now[p.node] * SIMD4(0, 0, 0, 1)
                    let reach: Float = switch p.node {
                    case 0: Flyover.length / 2 + 1
                    case 2: Airship.length / 2 + 2
                    default: 1.5
                    }
                    guard FlyCamera.sphereVisible(planes, SIMD3(c.x, c.y, c.z), reach) else { continue }
                }
                var d = p.draw
                if e.visitor != nil, let visitor {
                    guard visitorPoses!.shown[p.node] else { continue }
                    d.color = visitor.color(e.nodes[p.node], tag: p.tag, of: d.color, litDies: litDies)
                }
                guard d.color.w > 0 else { continue }
                if p.node >= 0 { d.model = poses[i].now[p.node]; d.prevModel = poses[i].prev[p.node] }
                if let b = p.material.beacon, blink, sky.isLit || p.material.strobe { d.emissive = SIMD4(b * 3, 0) }
                enc.setCullMode(p.cull)
                enc.setVertexBuffer(p.pos, offset: 0, index: 0)
                enc.setVertexBuffer(p.normal, offset: 0, index: 1)
                enc.setVertexBuffer(p.uv ?? dummy, offset: 0, index: 2)
                enc.setVertexBytes(&d, length: MemoryLayout<ExhibitDraw>.stride, index: 5)
                enc.setFragmentBytes(&d, length: MemoryLayout<ExhibitDraw>.stride, index: 1)
                enc.setFragmentTexture(p.map, index: 0)
                enc.setFragmentTexture(p.normalMap, index: 4)
                enc.setFragmentTexture(p.metalRough, index: 6)
                enc.drawIndexedPrimitives(type: .triangle, indexCount: p.indexCount, indexType: .uint32, indexBuffer: p.index, indexBufferOffset: 0)
            }
        }
    }

    /// The New Year's sign and the redwood's lights, with the exhibits' pipeline.
    private func drawYearSign(_ enc: MTLRenderCommandEncoder, eye: SIMD3<Float>, _ f: inout FrameUniforms) {
        guard let sign = yearSign, year == nil else { return yearRig = nil }
        if yearRig == nil || yearRig!.year != sign.year || yearRig!.yaw != sign.yaw { yearRig = YearSignRig(device, year: sign.year, trunk: Float(wholeRedwood.trunk), yaw: sign.yaw) }
        enc.setFragmentTexture(moonMap, index: 3)
        enc.setFragmentSamplerState(sampler, index: 0)
        enc.setVertexBytes(&f, length: MemoryLayout<FrameUniforms>.stride, index: 4)
        enc.setFragmentBytes(&f, length: MemoryLayout<FrameUniforms>.stride, index: 0)
        enc.setVertexBuffer(dummy, offset: 0, index: 2)
        for p in yearRig!.draws(time: sign.time, lit: sign.lit, eye: eye, redwood: export.redwoodHeight) {
            var d = p.draw
            enc.setVertexBuffer(p.pos, offset: 0, index: 0)
            enc.setVertexBuffer(p.normal, offset: 0, index: 1)
            enc.setVertexBytes(&d, length: MemoryLayout<ExhibitDraw>.stride, index: 5)
            enc.setFragmentBytes(&d, length: MemoryLayout<ExhibitDraw>.stride, index: 1)
            enc.drawIndexedPrimitives(type: .triangle, indexCount: p.count, indexType: .uint32, indexBuffer: p.index, indexBufferOffset: 0)
        }
        guard sky.lamps > 0.01, redwoodLights != nil else { return }
        redwoodLights!.light(night: sky.lamps, time: sign.time, lit: sign.lit)
        let l = redwoodLights!
        var d = ExhibitDraw(color: SIMD4(1, 1, 1, 1), metalness: 0, roughness: 1, flags: 1 | 8 | 32)
        enc.setVertexBuffer(l.pos, offset: 0, index: 0)
        enc.setVertexBuffer(l.normal, offset: 0, index: 1)
        enc.setVertexBuffer(l.uv, offset: 0, index: 2)
        enc.setVertexBytes(&d, length: MemoryLayout<ExhibitDraw>.stride, index: 5)
        enc.setFragmentBytes(&d, length: MemoryLayout<ExhibitDraw>.stride, index: 1)
        enc.setFragmentTexture(l.colors, index: 0)
        enc.drawIndexedPrimitives(type: .triangle, indexCount: l.count, indexType: .uint32, indexBuffer: l.index, indexBufferOffset: 0)
    }

    /// Makes the fog volume for this render size, if it changed.
    private func prepareFog(_ size: (Int, Int)) {
        let grid = ((size.0 + Self.fogPixels - 1) / Self.fogPixels, (size.1 + Self.fogPixels - 1) / Self.fogPixels, Self.fogSlices)
        guard grid != fogGrid || fogVolume == nil else { return }
        fogGrid = grid
        func volume() -> MTLTexture {
            let d = MTLTextureDescriptor()
            d.textureType = .type3D
            d.pixelFormat = .rgba16Float
            d.width = grid.0; d.height = grid.1; d.depth = grid.2
            d.usage = [.shaderRead, .shaderWrite]
            d.storageMode = .private
            return device.makeTexture(descriptor: d)!
        }
        fogScatter = [volume(), volume()]
        fogVolume = volume()
        prevCam = nil
    }

    /// The game's sky dome colors (Environment.tsx Sky) for a season at this daylight.
    private static func skyDome(_ season: String, _ day: Float) -> (SIMD3<Float>, SIMD3<Float>) {
        let lin = ForestExport.hexColor
        func mix(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ t: Float) -> SIMD3<Float> { a + (b - a) * t }
        return (mix(lin("#071224"), lin(season == "winter" ? "#7496af" : "#3563b1"), day),
                mix(lin("#263c51"), lin(season == "autumn" ? "#e8c8a1" : "#7dadec"), day))
    }

    /// The forest floor for a season: Poly Haven's full-color photo and its normal map when the
    /// cache that fetch_polyhaven.py fills (and build_blend.py reads) has them, autumn's leaf
    /// litter or the summer floor; else the game's own gray-normalized copy.
    private static func floorLook(_ season: String, _ loader: MTKTextureLoader, _ texturesDir: URL) -> FloorLook {
        let asset = season == "autumn" ? ("leaves_forest_ground", Float(1.26)) : ("forrest_ground_01", Float(2))
        let dir = texturesDir.appendingPathComponent("ground/\(asset.0)")
        let floor = try? loader.newTexture(URL: dir.appendingPathComponent("diff_2k.jpg"), options: [.SRGB: true, .generateMipmaps: true])
        let normal = try? loader.newTexture(URL: dir.appendingPathComponent("nor_gl_2k.jpg"), options: [.SRGB: false, .generateMipmaps: true])
        if let floor, let normal {
            print("forest floor: Poly Haven \(asset.0), \(asset.1) m")
            return FloorLook(floor: floor, normal: normal, tile: asset.1, gain: 1, photo: true)
        }
        // The game's copy is normalized to a mean of sRGB (170, 173, 153); scaled to a real floor's.
        let game = try? loader.newTexture(URL: texturesDir.appendingPathComponent("ground/forest_floor.jpg"),
                                          options: [.SRGB: true, .generateMipmaps: true])
        return FloorLook(floor: game, normal: nil, tile: 2, gain: 0.36, photo: false)
    }

    /// A grove's patch: the game's is a flat tint over the ground. Here it is the floor photo, half
    /// tinted toward the grove's hue, so the grove's extent shows and the litter stays; winter
    /// keeps the game's snowy tint.
    private static func groveTint(_ color: SIMD3<Float>, _ season: String, _ gain: Float) -> SIMD3<Float> {
        if season == "winter" { return color }
        let hue = color / max(simd_dot(color, SIMD3(0.2126, 0.7152, 0.0722)), 1e-3)
        return gain * (SIMD3<Float>(repeating: 1) + (hue - 1) * 0.5)
    }

    /// The game multiplies its floor photo by the season's green, which turns the brown litter
    /// green; here the photo keeps its own colors. Winter is the game's snowy gray, and the shader
    /// takes only light and dark from the photo (MeshDraw.pad1).
    private static func groundTint(_ season: String, _ gain: Float) -> SIMD3<Float> {
        season == "winter" ? ForestExport.hexColor("#c8d1ce") : SIMD3<Float>(repeating: gain)
    }

    /// Shows another of the export's seasons, as the game's HUD season button does: leaf colors
    /// and which broadleaf leaves show, the litter, bark, ground, grove patches and sky dome.
    /// The sun stays where it is, as the game's does. Returns false for a season the
    /// export did not bake.
    @discardableResult
    public func applySeason(_ name: String) -> Bool {
        guard let l = export.look(name) else { return false }
        season = name
        look = l
        (zenith, horizon) = Self.skyDome(name, sky.daylight)
        let sp = sprays.contents().bindMemory(to: GPUSpray.self, capacity: export.sprays.count)
        for i in 0..<min(l.sprays.count, export.sprays.count) { sp[i].color = SIMD4(l.sprays[i], sp[i].color.w) }
        func recolor(_ b: MTLBuffer?, _ c: [SIMD3<Float>]) {
            guard let b, b.length >= c.count * MemoryLayout<GPUCard>.stride else { return }
            let p = b.contents().bindMemory(to: GPUCard.self, capacity: c.count)
            for i in c.indices { p[i].color = SIMD4(c[i], 1) }
        }
        recolor(grass?.items, l.grass)
        recolor(rocks?.items, l.rocks)
        if let i = curbFlat, let c = export.curbs { flats[i].draw.color = SIMD4(name == "winter" ? c.winter : c.color, 1) }
        if year == nil { recolor(cards, l.cards) } else { growRedwood() }
        for k in bark.keys { bark[k]!.draw.color = SIMD4(l.barkTint, 1) }
        let fl = floorLooks[name] ?? Self.floorLook(name, textureLoader, export.texturesDir)
        floorLooks[name] = fl
        func floored(_ m: inout GPUMesh, _ tint: SIMD3<Float>) {
            m.draw.color = SIMD4(tint, 1)
            m.draw.uvScale = fl.tile
            m.draw.pad0 = fl.photo ? 1 : 0
            m.draw.pad1 = name == "winter" ? 1 : 0
            m.texture = fl.floor
            m.normalMap = fl.normal
        }
        for (i, c) in l.groves.enumerated() where groveFlatStart + i < flats.count {
            floored(&flats[groveFlatStart + i], Self.groveTint(c, name, fl.gain))
        }
        floored(&ground, Self.groundTint(name, fl.gain))
        refreshFall(force: true)
        leavesChanged()
        return true
    }

    /// Puts the fall where the sky's day (or the film's share) has it: which broadleaf leaves
    /// still show and, in autumn, how much of the floor is the litter photo.
    ///
    /// :param force: Lays the floor again though the density is the same: the season changed.
    private func refreshFall(force: Bool = false) {
        let p = fallOverride ?? LeafFall.progress(lon: Double(sky.solarLon), south: south)
        let d = season != "autumn" ? look.density
            : fallOverride.map(LeafFall.density) ?? LeafFall.autumnDensity(lon: Double(sky.solarLon), south: south, baked: look.density)
        // Past the solstice (autumnDensity's bare days) none lie; out of autumn, a picked autumn keeps them all.
        leavesLying = season != "autumn" ? 0 : p.map(LeafFall.lying) ?? (d == LeafFall.bare ? 0 : 1)
        guard force || d != leafDensity else { return }
        let changed = d != leafDensity
        leafDensity = d
        // Autumn's floor comes in with its leaves: the summer photo over the litter until they are down.
        var summer: MTLTexture?, mix = SIMD4<Float>(0, 0, 0, 0)
        if season == "autumn", floorLooks["autumn"]?.photo == true {
            let s = floorLooks["summer"] ?? Self.floorLook("summer", textureLoader, export.texturesDir)
            floorLooks["summer"] = s
            if s.photo, let t = s.floor { (summer, mix) = (t, SIMD4(1 - LeafFall.fallen(d), s.tile, 0, 0)) }
        }
        // The fallen leaves' own colors, as many as are down and still lie.
        if season == "autumn", litterMap != nil { (mix.z, mix.w) = (LeafFall.fallen(d) * leavesLying, export.worldRadius * 1.05) }
        ground.glow = summer
        ground.draw.floorMix = mix
        for i in groveFlatStart..<min(groveFlatStart + export.groveGrounds.count, flats.count) {
            flats[i].glow = summer
            flats[i].draw.floorMix = mix
        }
        if changed { leavesChanged() }
    }

    /// The litter map: every broadleaf spray's autumn color where its leaves land (drifting as
    /// fallenLeaves lays them), a meter a texel over a square 2.1 world radii wide, centered on the hub,
    /// softened over 3 m. rgb is the mean color scaled to its brightest channel, so only its hue
    /// counts; alpha is how many land there, full from two sprays a square meter.
    ///
    /// :returns: RGBA8 rows from -z to +z, each from -x to +x, and the side in texels.
    static func litterMap(_ export: ForestExport, autumn: [SIMD3<Float>]) -> ([UInt8], Int) {
        let half = export.worldRadius * 1.05, side = min(1024, Int((2 * half).rounded(.up)))
        let scale = Float(side) / (2 * half)
        var sum = [SIMD4<Float>](repeating: .zero, count: side * side)
        func hash(_ i: Int, _ salt: UInt32) -> Float {
            var h = UInt32(truncatingIfNeeded: i) &* 0x9E37_79B1 ^ salt
            h = (h ^ (h >> 15)) &* 0x2C1B_3C6D
            h = (h ^ (h >> 12)) &* 0x297A_2D39
            h ^= h >> 15
            return Float(h >> 8) / Float(1 << 24)
        }
        for i in export.sprays.indices where i < autumn.count && export.sprays[i].color.w >= 0 {
            let p = export.sprays[i].posScale
            let a = hash(i, 0xF2) * 2 * .pi, r = (0.3 + max(p.y, 0) / 3) * sqrtf(hash(i, 0xF3))
            let u = Int((p.x + r * cosf(a) + half) * scale), v = Int((p.z + r * sinf(a) + half) * scale)
            guard u >= 0, u < side, v >= 0, v < side else { continue }
            sum[v * side + u] += SIMD4(autumn[i], 1)
        }
        // A 3 x 3 box, twice: about 3 m of softening.
        for _ in 0..<2 {
            var out = sum
            for v in 1..<(side - 1) {
                for u in 1..<(side - 1) {
                    var s = SIMD4<Float>.zero
                    for dv in -1...1 { for du in -1...1 { s += sum[(v + dv) * side + u + du] } }
                    out[v * side + u] = s / 9
                }
            }
            sum = out
        }
        var px = [UInt8](repeating: 0, count: side * side * 4)
        for k in sum.indices where sum[k].w > 0 {
            let c = SIMD3(sum[k].x, sum[k].y, sum[k].z) / sum[k].w, top = max(c.x, c.y, c.z, 1e-4)
            let a = min(sum[k].w * scale * scale / 2, 1)
            for (j, x) in [c.x / top, c.y / top, c.z / top, a].enumerated() { px[k * 4 + j] = UInt8(min(max(x, 0), 1) * 255) }
        }
        return (px, side)
    }

    /// The autumn litter: a cluster of leaves on the ground under a hashed share of the broadleaf
    /// sprays, at most about 250,000, each lying once its spray has dropped (scale.w its keep) in
    /// that spray's autumn color, a little darker and browner, as leaves on the ground are. color.w is its
    /// own share, which the end of autumn thins away. They lie at 2 cm: over the grove patches, under the roads
    /// and curbs, which hide the ones that land there.
    ///
    /// :returns: The cluster mesh, its per-vertex shade, the instances, and their 20 m cells.
    static func fallenLeaves(_ export: ForestExport, autumn: [SIMD3<Float>]) -> (MeshArrays, [Float], [GPUCard], [FallenCell]) {
        func hash(_ i: Int, _ salt: UInt32) -> Float {
            var h = UInt32(truncatingIfNeeded: i) &* 0x9E37_79B1 ^ salt
            h = (h ^ (h >> 15)) &* 0x2C1B_3C6D
            h = (h ^ (h >> 12)) &* 0x297A_2D39
            h ^= h >> 15
            return Float(h >> 8) / Float(1 << 24)
        }
        // Eight leaves, 20 cm by 9, fanned within 45 cm, each a pointed oval round its midrib.
        var pos: [Float] = [], normal: [Float] = [], shade: [Float] = [], index: [UInt32] = []
        let outline: [SIMD2<Float>] = [SIMD2(0, -0.1), SIMD2(-0.045, -0.033), SIMD2(-0.036, 0.04), SIMD2(0, 0.1),
                                       SIMD2(0.036, 0.04), SIMD2(0.045, -0.033)]
        for k in 0..<8 {
            let a = hash(k, 0x51) * 2 * .pi, r = 0.45 * sqrtf(hash(k, 0x52)), yaw = hash(k, 0x53) * 2 * .pi
            let at = SIMD3<Float>(r * cosf(a), 0.002 * Float(k), r * sinf(a)), tilt = 0.25 * (hash(k, 0x54) - 0.5)
            let base = UInt32(pos.count / 3)
            for (j, v) in ([SIMD2<Float>(0, 0)] + outline).enumerated() {
                let x = v.x * cosf(yaw) - v.y * sinf(yaw), z = v.x * sinf(yaw) + v.y * cosf(yaw)
                pos += [at.x + x, at.y + z * tilt, at.z + z]
                normal += [0, 1, -tilt]
                // Gray, as the shader reads a color a vertex: the midrib a little darker.
                shade += [Float](repeating: j == 0 ? 0.7 : 1, count: 3)
            }
            for j in 0..<UInt32(outline.count) { index += [base, base + 1 + j, base + 1 + (j + 1) % UInt32(outline.count)] }
        }
        let broad = export.sprays.indices.filter { export.sprays[$0].color.w >= 0 }.count
        let share = min(1, 250_000 / Float(max(broad, 1)))
        var cells: [SIMD2<Int32>: [GPUCard]] = [:]
        let brown = ForestExport.hexColor("#5a3d22")
        for g in export.groves {
            for i in g.sprayStart..<min(g.sprayStart + g.sprayCount, autumn.count) where export.sprays[i].color.w >= 0 && hash(i, 0xF1) < share {
            let s = export.sprays[i], p = s.posScale
            // Drifting as it falls: up to a third of its height off, most nearer (forestFloor.ts fallenLeaves).
            let a = hash(i, 0xF2) * 2 * .pi, r = (0.3 + max(p.y, 0) / 3) * sqrtf(hash(i, 0xF3))
            let size = min(max(export.leafSizes[Int(s.species)] / 0.15, 0.7), 2.2)
            let c = (autumn[i] * 0.8 + (brown - autumn[i] * 0.8) * 0.15) * (0.8 + 0.3 * hash(i, 0xF4))
            let x = p.x + r * cosf(a), z = p.z + r * sinf(a)
            cells[SIMD2(Int32(floorf(x / FallenCell.size)), Int32(floorf(z / FallenCell.size))), default: []].append(
                GPUCard(pos: SIMD4(x, 0.02 + 0.006 * hash(i, 0xF5), z, 1),
                        quat: simd_quatf(angle: hash(i, 0xF6) * 2 * .pi, axis: SIMD3(0, 1, 0)).vector,
                        scale: SIMD4(size, size, size, s.color.w), color: SIMD4(c, hash(i, 0xF7))))
            }
        }
        var laid: [GPUCard] = [], runs: [FallenCell] = []
        for (key, cards) in cells.sorted(by: { ($0.key.x, $0.key.y) < ($1.key.x, $1.key.y) }) {
            let sorted = cards.sorted { $0.scale.w > $1.scale.w }
            let center = SIMD3((Float(key.x) + 0.5) * FallenCell.size, 0, (Float(key.y) + 0.5) * FallenCell.size)
            runs.append(FallenCell(center: center, start: laid.count, keeps: sorted.map(\.scale.w)))
            laid += sorted
        }
        return (MeshArrays(pos: pos, normal: normal, index: index), shade, laid, runs)
    }

    /// Puts the rocks' shadows where the rocks are, or away with no undergrowth.
    private func moveRocks() {
        for (r, i) in zip(export.rocks, rayScene?.rocks ?? 0..<0) {
            let m = RayScene.place(r)
            yearMoves.append((i, undergrowth ? m : RayScene.speck(m, at: r.pos)))
        }
    }

    /// Other leaves show than before.
    private func leavesChanged() {
        // The sway pass puts the dropped leaves' shadows away and brings the kept ones' back.
        reshapeRays = true
        raysAtRest = false
        shadowMaps?.stale = true
        skyGrid?.stale = true
        forgetHistory()
    }

    /// Bares every book tree but these, as the game's search does (Trees.tsx `match`).
    ///
    /// :param slugs: The books whose trees keep their leaves; nil gives every tree its leaves back.
    /// :returns: Whether that changed anything.
    @discardableResult
    public func answer(_ slugs: Set<String>?) -> Bool {
        guard slugs != answering else { return false }
        answering = slugs
        showLeaves()
        leavesChanged()
        return true
    }

    /// Rings the tree speaking in a moot (Trees.tsx); a book with no tree here gets none.
    ///
    /// :param slug: Its book; nil for none.
    /// :param color: The ring's color, "#rrggbb".
    public func ring(speaker slug: String?, color: String) {
        guard let t = export.treeSprays.firstIndex(where: { $0.slug == slug }) else { return speaker = nil }
        let trunk = export.trunks[t], r = trunk.z * 7
        var b = Builder(origin: SIMD3(trunk.x, 0, trunk.y), yaw: 0)
        b.local = Builder.translate(SIMD3(0, 0.05, 0)) * Builder.rotateX(-.pi / 2)
        b.ring(0.72 * r, r, segments: 20)
        func buffer<T>(_ a: [T]) -> MTLBuffer { device.makeBuffer(bytes: a, length: a.count * MemoryLayout<T>.stride, options: .storageModeShared)! }
        let m = b.mesh
        // Unlit, as the grove rings are.
        speaker = GPUMesh(pos: buffer(m.pos), normal: m.normal.map(buffer), uv: m.uv.map(buffer), alpha: nil, index: buffer(m.index), indexCount: m.index.count,
                          draw: MeshDraw(color: SIMD4(0, 0, 0, 0.85), mode: 1, uvScale: 1, emissive: SIMD4(ForestExport.hexColor(color), 0)))
    }

    /// Tree `t` does not answer the search, or its year has not come.
    private func isBare(_ t: Int) -> Bool {
        answering?.contains(export.treeSprays[t].slug) == false || year != nil && !stands(export.growth[t].book.year)
    }

    /// Gives each tree its leaves, or none when it does not answer the search or its year has not come.
    private func showLeaves() {
        forestLights = nil
        let sp = sprays.contents().bindMemory(to: GPUSpray.self, capacity: export.sprays.count)
        for (t, tree) in export.treeSprays.enumerated() {
            let bare = isBare(t)
            // No season shows a leaf whose keep is past 1.
            for i in tree.sprays { sp[i].color.w = bare ? 2 : export.sprays[i].color.w }
        }
    }

    // --- the timeline (timeline.ts) ---

    /// The timeline's year: trees and exhibits from after it are not there yet. Nil with it off.
    public private(set) var year: Int?
    public var hasTimeline: Bool { !export.growth.isEmpty && !export.treeSprays.isEmpty && redwood != nil }
    private func stands(_ since: Int?, in now: Int?) -> Bool { now == nil || since == nil || since! <= now! }
    private func stands(_ since: Int?) -> Bool { stands(since, in: year) }

    /// The redwood as it stands, the exported one when full grown.
    private lazy var redwoodHeight = export.redwoodHeight
    private lazy var fullRedwood = (bark: redwood!, cards: cards, box: cardBox)
    /// The redwood's eight shades of green in each season, from the exported sprays.
    private lazy var shades: [String: [SIMD4<Float>]] = {
        let full = Redwood(export.growth.map(\.book), full: Double(export.redwoodHeight), year: nil).sprays
        return Dictionary(uniqueKeysWithValues: export.looks.map { name, look in
            var of = Array(repeating: SIMD4<Float>(0, 0, 0, 1), count: 8)
            for (s, c) in zip(full, look.cards) { of[s.shade] = SIMD4(c, 1) }
            return (name, of)
        })
    }()
    /// What the next frame tells the ray scene of a new year: the redwood's bark, and instances to move.
    private var grown: MeshArrays?
    /// Frames until the sky grid is made again: it waits for the timeline to rest, as it takes a slower GPU's whole frame.
    private var skyWait = 0
    private var yearMoves: [(index: Int, m: simd_float4x4)] = []

    /// Shows the forest as it stood in a year.
    ///
    /// :param now: The year; nil shows all of it.
    public func show(year now: Int?) {
        guard hasTimeline, now != year else { return }
        let before = year
        year = now
        func turned(_ since: Int?) -> Bool { stands(since, in: before) != stands(since) }
        func move(_ instance: Int, _ there: Bool, _ at: SIMD3<Float>) {
            if instance >= 0 { yearMoves.append((instance, there ? matrix_identity_float4x4 : RayScene.speck(matrix_identity_float4x4, at: at))) }
        }
        var groves: Set<Int> = []
        for (t, tree) in export.growth.enumerated() where turned(tree.book.year) {
            groves.insert(tree.grove)
            if let rayScene { move(rayScene.trees[t], stands(tree.book.year), SIMD3(Float(tree.book.x), 5, Float(tree.book.z))) }
        }
        for g in export.groves where groves.contains(g.id) {
            let index = export.growth.filter { $0.grove == g.id && stands($0.book.year) }.flatMap { g.bark!.index[$0.bark] }
            bark[g.id]!.indexCount = index.count
            if !index.isEmpty { bark[g.id]!.index = device.makeBuffer(bytes: index, length: index.count * 4, options: .storageModeShared)! }
        }
        if let rayScene {
            for (i, e) in exhibits.enumerated() where turned(e.year) { move(rayScene.exhibitStill[i], stands(e.year), e.center) }
        }
        showLeaves()
        growRedwood()
        if now == nil || before == nil { return leavesChanged() }
        reshapeRays = true
        raysAtRest = false
        shadowMaps?.refresh()
        skyWait = 60
    }

    /// Grows the redwood from the books standing.
    private func growRedwood() {
        let full = fullRedwood
        var sprays = export.redwoodCards.map { (pos: $0.pos, quat: $0.quat, scale: $0.scale) }
        if year == nil {
            (redwood, cards, cardCount, cardBox, redwoodHeight) = (full.bark, full.cards, export.redwoodCards.count, full.box, export.redwoodHeight)
            grown = export.redwoodBark
            if let cards, case let colors = look.cards, colors.count == cardCount {
                let p = cards.contents().bindMemory(to: GPUCard.self, capacity: cardCount)
                for i in colors.indices { p[i].color = SIMD4(colors[i], 1) }
            }
        } else {
            let r = Redwood(export.growth.map(\.book), full: Double(export.redwoodHeight), year: year), green = shades[season]!
            func buffer<T>(_ a: [T]) -> MTLBuffer { device.makeBuffer(bytes: a, length: a.count * MemoryLayout<T>.stride, options: .storageModeShared)! }
            redwood = GPUMesh(pos: buffer(r.bark.pos), normal: buffer(r.bark.normal!), uv: buffer(r.bark.uv!), alpha: nil, index: buffer(r.bark.index),
                              indexCount: r.bark.index.count, texture: full.bark.texture, draw: full.bark.draw, normalMap: full.bark.normalMap)
            sprays = r.sprays.map { (SIMD3<Float>($0.pos), simd_quatf(vector: SIMD4<Float>($0.quat)), SIMD3<Float>($0.scale)) }
            cards = buffer(zip(sprays, r.sprays).map { GPUCard(pos: SIMD4($0.pos, 1), quat: $0.quat.vector, scale: SIMD4($0.scale, 0), color: green[$1.shade]) })
            (cardCount, cardBox, redwoodHeight, grown) = (sprays.count, box(sprays), Float(r.height), r.bark)
        }
        for (k, instance) in (rayScene?.cards ?? 0..<0).enumerated() {
            guard k < sprays.count else { yearMoves.append((instance, RayScene.noCard)); continue }
            let s = sprays[k]
            yearMoves.append((instance, Builder.translate(s.pos) * simd_float4x4(s.quat) * simd_float4x4(diagonal: SIMD4(s.scale, 1))))
        }
    }

    /// Shows another of the export's times of day, as the game's HUD clock does: the light, sky
    /// dome, moon and stars, the exposure, and the sign lamps, floodlights, beacons and point
    /// lights. Returns false for a time the export did not bake.
    @discardableResult
    public func applyTime(_ name: String) -> Bool {
        guard let s = export.sky(name) else { return false }
        time = name
        show(s)
        forgetHistory()
        return true
    }

    /// Shows a sky. The motion history stays, so the live sky can move on between frames.
    public func show(_ s: SkyLook) {
        sky = s
        (zenith, horizon) = Self.skyDome(season, s.daylight)
        // A new buffer: frames in flight still read the old one.
        s.stars.withUnsafeBytes { starDirs = device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared)! }
        let lamps = s.lamps
        func light(_ m: inout GPUMesh) {
            guard let l = m.lamp else { return }
            m.draw.emissive = SIMD4(l.day + (l.night - l.day) * lamps, m.draw.emissive.w)
        }
        for i in signMeshes.indices { light(&signMeshes[i]) }
        for i in spills.indices { light(&spills[i]) }
        for i in exhibitParts.indices {
            for j in exhibitParts[i].indices {
                let m = exhibitParts[i][j].material, up = m.uplight ?? SIMD4(0, 0, 0, 1)
                exhibitParts[i][j].draw.color = m.dayColor + (m.color - m.dayColor) * lamps
                exhibitParts[i][j].draw.emissive = SIMD4(s.isLit ? m.emissive : m.dayEmissive, 0)
                exhibitParts[i][j].draw.uplight = SIMD4(up.x * lamps, up.y * lamps, up.z * lamps, up.w)
            }
        }
        refreshFall()
    }

    /// Drops the motion history: the next frame's motion vectors are zero.
    public func forgetHistory() {
        prevViewProj = nil
        prevCam = nil
        prevWind = nil
        prevTrail = nil
        prevCart = nil
    }

    /// Leaves species `si` draws a spray at tier t: its own count halved t times.
    private func leavesAt(_ si: Int, _ t: Int) -> Int { max(1, export.drawn[si] >> t) }

    /// The k dial's tier: tier t draws perLeaf >> t leaves.
    private var firstTier: Int {
        var t = 0
        while t < tiers - 1 && (export.perLeaf >> (t + 1)) >= k { t += 1 }
        return t
    }

    /// Encodes one frame: the cull pass, then the render pass `pass` (which must clear depth to 0).
    /// Returns the ring slot used. `onStats` gets what the frame drew when it completes, read
    /// before the slot is released for reuse.
    @discardableResult
    public func encode(_ cb: MTLCommandBuffer, pass: MTLRenderPassDescriptor, camera: FlyCamera, aspect: Float,
                jitter: SIMD2<Float> = .zero, size: (Int, Int) = (1, 1),
                onStats: ((FrameStats) -> Void)? = nil) -> Int {
        inFlight.wait()
        slot = (slot + 1) % ForestRenderer.ring
        let s = slot
        let sem = inFlight
        cb.addCompletedHandler { [weak self] _ in
            if let onStats, let self { onStats(self.stats(slot: s)) }
            sem.signal()
        }
        if air > 0 { prepareFog(size) }
        fillSkyGrid(cb)
        drawShadowMaps(cb, at: rider.map { SIMD3($0.x, 2, $0.y) } ?? camera.position)
        var f = uniforms(camera: camera, aspect: aspect, jitter: jitter, size: size)
        prevViewProj = f.curViewProj
        prevWind = (f.wind.x, f.wind.z)
        frameNumber += 1
        // Fog history is valid next frame only if this frame made fog.
        prevCam = air > 0 ? (camera.position, camera.forward) : nil
        let planes = FlyCamera.planes(f.viewProj)

        if drawSprays {
            let blit = cb.makeBlitCommandEncoder()!
            blit.copy(from: emptyArgs(), sourceOffset: 0, to: args[s], destinationOffset: 0, size: argsTemplate.length)
            blit.copy(from: twigArgsTemplate, sourceOffset: 0, to: twigArgs[s], destinationOffset: 0, size: twigArgsTemplate.length)
            blit.endEncoding()
            var c = CullParams(planes: (planes[0], planes[1], planes[2], planes[3], planes[4]),
                               camPos: SIMD4(camera.position, 1), sprayCount: UInt32(export.sprays.count),
                               tiers: UInt32(tiers), firstTier: UInt32(firstTier), protoN: UInt32(export.perLeaf),
                               lodDistance: lodDistance, wind: max(f.wind.z, f.wind.w),
                               twigDistance: twigPos != nil ? twigDistance : 0, density: leafDensity, complexity: leafComplexity,
                               buckets: UInt32(buckets), simple: simpleLeaves ? 1 : 0)
            let ce = cb.makeComputeCommandEncoder()!
            ce.setComputePipelineState(pipes.cullPipeline)
            ce.setBuffer(sprays, offset: 0, index: 0)
            ce.setBytes(&c, length: MemoryLayout<CullParams>.stride, index: 1)
            ce.setBuffer(args[s], offset: 0, index: 2)
            ce.setBuffer(visible[s], offset: 0, index: 3)
            ce.setBuffer(listBase, offset: 0, index: 4)
            ce.setBuffer(drawnBuffer, offset: 0, index: 5)
            ce.setBuffer(twigArgs[s], offset: 0, index: 6)
            ce.setBuffer(twigVisible[s], offset: 0, index: 7)
            ce.setBuffer(twigBase, offset: 0, index: 8)
            ce.setBytes(shapeReach.map { $0 * outlineReach }, length: shapeReach.count * 8, index: 9)
            ce.dispatchThreads(MTLSize(width: export.sprays.count, height: 1, depth: 1),
                               threadsPerThreadgroup: MTLSize(width: pipes.cullPipeline.threadExecutionWidth * 4, height: 1, depth: 1))
            ce.endEncoding()
        }

        // The exhibits' moving groups: posed for this frame, their ray instances moved before the refit.
        let exPoses = exhibitPoses(f, cb)

        // Wind: each spray's sway for the vertex shader; with a ray scene, each spray instance
        // moved by its sway and a refit, before anything traces rays. Once the wind stops, one
        // more pass puts the sprays back at rest.
        if f.wind.z > 0 || f.wind.w > 0 || !raysAtRest {
            var countRays = SIMD2<UInt32>(UInt32(export.sprays.count), rayScene != nil ? 1 : 0)
            let ce = cb.makeComputeCommandEncoder()!
            ce.setComputePipelineState(pipes.swayPipeline)
            ce.setBuffer(sprays, offset: 0, index: 0)
            ce.setBuffer(rayScene?.instances ?? dummy, offset: 0, index: 1)
            ce.setBytes(&f, length: MemoryLayout<FrameUniforms>.stride, index: 2)
            ce.setBytes(&countRays, length: 8, index: 3)
            ce.setBuffer(sprayWind, offset: 0, index: 4)
            var seasonArgs = SIMD2<Float>(leafDensity, reshapeRays ? 1 : 0)
            ce.setBytes(&seasonArgs, length: 8, index: 5)
            reshapeRays = false
            ce.dispatchThreads(MTLSize(width: export.sprays.count, height: 1, depth: 1),
                               threadsPerThreadgroup: MTLSize(width: pipes.swayPipeline.threadExecutionWidth * 4, height: 1, depth: 1))
            ce.endEncoding()
            rayScene?.encodeRefit(cb)
            raysAtRest = f.wind.z == 0
        } else if cartMoved {
            rayScene?.encodeRefit(cb)
        }

        drawMoverMaps(cb, exPoses)

        if air > 0, fogScatter.count == 2, let volume = fogVolume {
            fogFlip ^= 1
            let scatter = fogScatter[fogFlip], history = fogScatter[fogFlip ^ 1]
            let ce = cb.makeComputeCommandEncoder()!
            ce.setBytes(&f, length: MemoryLayout<FrameUniforms>.stride, index: 0)
            if let rs = rayScene {
                ce.setAccelerationStructure(rs.tlas, bufferIndex: 2)
                ce.useResources(rs.blas, usage: .read)
            }
            ce.setTexture(skyGrid?.volume ?? fogNone, index: 12)
            if let sm = shadowMaps { ce.setTextures(sm.maps + [sm.movers], range: 7..<12) }
            ce.setBuffer(cardCornerUV, offset: 0, index: 3)
            ce.setTexture(cardTexture, index: 1)
            ce.setComputePipelineState(pipes.fogInject)
            ce.setTexture(scatter, index: 0)
            ce.setTexture(history, index: 2)
            ce.dispatchThreads(MTLSize(width: fogGrid.0, height: fogGrid.1, depth: fogGrid.2),
                               threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1))
            ce.setComputePipelineState(pipes.fogIntegrate)
            ce.setTexture(scatter, index: 0)
            ce.setTexture(volume, index: 1)
            ce.dispatchThreads(MTLSize(width: fogGrid.0, height: fogGrid.1, depth: 1),
                               threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1))
            ce.endEncoding()
        }

        let enc = cb.makeRenderCommandEncoder(descriptor: pass)!
        defer { enc.endEncoding() }
        enc.setFragmentTexture(air > 0 ? fogVolume : fogNone, index: 2)
        if let rs = rayScene {
            enc.setFragmentAccelerationStructure(rs.tlas, bufferIndex: 2)
            enc.useResources(rs.blas, usage: .read, stages: .fragment)
        }
        enc.setFragmentTexture(skyGrid?.volume ?? fogNone, index: 12)
        if let sm = shadowMaps { enc.setFragmentTextures(sm.maps + [sm.movers], range: 7..<12) }
        enc.setFragmentBuffer(cardCornerUV, offset: 0, index: 3)
        enc.setFragmentTexture(cardTexture, index: 1)

        enc.setFrontFacing(.counterClockwise)
        enc.setCullMode(.none)

        // Sky and ground first, writing no depth: everything else stands in front of them.
        enc.setDepthStencilState(depthNone)
        enc.setRenderPipelineState(pipes.skyPipeline)
        enc.setFragmentBytes(&f, length: MemoryLayout<FrameUniforms>.stride, index: 0)
        enc.setFragmentTexture(moonMap, index: 3)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        if starOpacity > 0.01 {
            enc.setRenderPipelineState(pipes.starPipeline)
            enc.setVertexBuffer(starDirs, offset: 0, index: 0)
            enc.setVertexBuffer(starColors, offset: 0, index: 1)
            enc.setVertexBytes(&f, length: MemoryLayout<FrameUniforms>.stride, index: 2)
            enc.drawPrimitives(type: .point, vertexStart: 0, vertexCount: sky.stars.count)
        }
        let falling = meteorsFall ? meteors.draws(opacity: meteorOpacity) : []
        if !falling.isEmpty {
            enc.setRenderPipelineState(pipes.meteorPipeline)
            enc.setVertexBytes(falling, length: falling.count * MemoryLayout<MeteorDraw>.stride, index: 0)
            enc.setVertexBytes(&f, length: MemoryLayout<FrameUniforms>.stride, index: 2)
            enc.drawPrimitives(type: .point, vertexStart: 0, vertexCount: 64, instanceCount: falling.count)
        }
        drawBolt(enc, &f)

        enc.setRenderPipelineState(pipes.meshPipeline)
        drawMesh(enc, ground, &f)
        enc.setRenderPipelineState(pipes.blendPipeline)
        for (i, m) in flats.enumerated() {
            // The flats draw in order with no depth test. The curbs are solid, so a stone's far side,
            // seen from behind, would paint over its top: only the sides that face the camera draw.
            enc.setCullMode(i == curbFlat ? .back : .none)
            drawMesh(enc, m, &f)
        }
        enc.setCullMode(.none)
        for r in rings { drawMesh(enc, r.genre == trailGrove ? r.picked : r.plain, &f) }
        if let speaker { drawMesh(enc, speaker, &f) }
        if sky.lamps > 0.01 {
            enc.setRenderPipelineState(pipes.addPipeline)
            for m in spills where stands(m.year) { drawMesh(enc, m, &f) }
        }
        enc.setRenderPipelineState(pipes.exhibitAddPipeline)
        drawExhibits(enc, exPoses, planes, additive: true, &f)

        enc.setDepthStencilState(depthWrite)
        enc.setRenderPipelineState(pipes.meshPipeline)
        enc.setCullMode(.back)
        for g in export.groves where FlyCamera.sphereVisible(planes, g.center, g.radius + 40) {
            if let b = bark[g.id], b.indexCount > 0 { drawMesh(enc, b, &f) }
        }
        if let r = redwood { drawMesh(enc, r, &f) }
        if let rocks, undergrowth { drawLitter(enc, rocks, kind: 0, &f) }
        // What the fall has brought down, thinning to none by the solstice.
        if let fallenLeaves, undergrowth, season == "autumn", leafDensity < 1, leavesLying > 0 {
            // Every cell in view, out to 70 m, where litterVertex has shrunk them to nothing. Only the
            // ones already down are sent.
            let eye = camera.position, reach = FallenCell.size * 0.71 + 70
            for c in fallenCells where simd_distance(eye, c.center) < reach && FlyCamera.sphereVisible(planes, c.center, FallenCell.size * 0.71) {
                let n = c.down(at: leafDensity)
                if n > 0 { drawLitter(enc, fallenLeaves, kind: 2, fall: SIMD2(leafDensity, leavesLying), range: c.start..<(c.start + n), &f) }
            }
        }
        enc.setRenderPipelineState(pipes.exhibitPipeline)
        drawExhibits(enc, exPoses, planes, additive: false, &f)
        enc.setCullMode(.none)
        drawYearSign(enc, eye: camera.position, &f)
        enc.setRenderPipelineState(pipes.meshPipeline)
        for m in signMeshes where stands(m.year) { drawMesh(enc, m, &f) }
        // No grass stands above the snow.
        if let grass, undergrowth, season != "winter" { drawLitter(enc, grass, kind: 1, &f) }
        if let cards, let cardPos, let cardUVs, let cardIndex {
            enc.setRenderPipelineState(pipes.cardPipeline)
            enc.setVertexBuffer(cardPos, offset: 0, index: 0)
            enc.setVertexBuffer(cardUVs, offset: 0, index: 1)
            enc.setVertexBuffer(cards, offset: 0, index: 2)
            enc.setVertexBytes(&f, length: MemoryLayout<FrameUniforms>.stride, index: 3)
            enc.setFragmentBytes(&f, length: MemoryLayout<FrameUniforms>.stride, index: 0)
            enc.drawIndexedPrimitives(type: .triangle, indexCount: 6, indexType: .uint32, indexBuffer: cardIndex,
                                      indexBufferOffset: 0, instanceCount: cardCount)
        }

        defer {
            if visitor != nil {
                enc.setDepthStencilState(depthTest)
                enc.setRenderPipelineState(pipes.exhibitAddPipeline)
                drawExhibits(enc, exPoses, planes, additive: true, visitorOnly: true, &f)
                enc.setCullMode(.none)
                enc.setDepthStencilState(depthWrite)
            }
            drawTrail(enc, rider ?? SIMD2(camera.position.x, camera.position.z), &f)
            drawForestLights(enc, &f)
            drawFireworks(enc, &f)
            drawFalling(enc, camera, &f)
            drawDrones(enc, slot: s, &f)
        }
        guard drawSprays else { return s }
        if let twigPos, let twigNormal, let twigUV, let twigIndex {
            enc.setCullMode(.back)
            enc.setRenderPipelineState(pipes.twigPipeline)
            enc.setVertexBuffer(twigPos, offset: 0, index: 0)
            enc.setVertexBuffer(twigNormal, offset: 0, index: 1)
            enc.setVertexBuffer(twigUV, offset: 0, index: 2)
            enc.setVertexBuffer(sprays, offset: 0, index: 3)
            enc.setVertexBytes(&f, length: MemoryLayout<FrameUniforms>.stride, index: 4)
            enc.setVertexBuffer(twigVisible[s], offset: 0, index: 5)
            enc.setVertexBuffer(sprayWind, offset: 0, index: 6)
            enc.setFragmentBytes(&f, length: MemoryLayout<FrameUniforms>.stride, index: 0)
            var md = MeshDraw(color: SIMD4(look.barkTint, 1), mode: 0, uvScale: 1)
            enc.setFragmentBytes(&md, length: MemoryLayout<MeshDraw>.stride, index: 1)
            enc.setFragmentSamplerState(sampler, index: 0)
            for si in 0..<export.species.count {
                var d = TwigDraw(listBase: twigBases[si], protoVerts: UInt32(twigProtoVerts))
                enc.setVertexBytes(&d, length: MemoryLayout<TwigDraw>.stride, index: 7)
                enc.setFragmentTexture(speciesBark[si], index: 0)
                enc.drawIndexedPrimitives(type: .triangle, indexType: .uint32, indexBuffer: twigIndex,
                                          indexBufferOffset: 0, indirectBuffer: twigArgs[s], indirectBufferOffset: si * 20)
            }
            enc.setCullMode(.none)
        }
        enc.setRenderPipelineState(pipes.sprayPipeline)
        enc.setVertexBuffer(sprays, offset: 0, index: 1)
        enc.setVertexBuffer(protos, offset: 0, index: 2)
        enc.setVertexBytes(&f, length: MemoryLayout<FrameUniforms>.stride, index: 3)
        enc.setVertexBuffer(visible[s], offset: 0, index: 5)
        enc.setVertexBuffer(sprayWind, offset: 0, index: 6)
        enc.setFragmentBytes(&f, length: MemoryLayout<FrameUniforms>.stride, index: 0)
        for (si, name) in export.species.enumerated() {
            guard shapes[name] != nil, !skipLeafDraw else { continue }
            for bucket in firstTier..<buckets {
                guard let shape = shape(si, bucket) else { continue }
                enc.setVertexBuffer(shape.vb, offset: 0, index: 0)
                let b = si * buckets + bucket, t = bucket < tiers ? bucket : firstTier
                let kt = leavesAt(si, t)
                var d = SprayDraw(listBase: listBases[b], k: UInt32(kt), protoN: UInt32(export.perLeaf),
                                  leafGrow: keepCover ? sqrtf(Float(export.drawn[si]) / Float(kt)) : 1)
                if fadeLeaves, lodDistance > 0, t + 1 < tiers {
                    d.nextK = UInt32(leavesAt(si, t + 1))
                    d.tierStart = lodDistance * powf(2, Float(t - firstTier) / 2)
                    d.keepCover = keepCover ? 1 : 0
                }
                enc.setVertexBytes(&d, length: MemoryLayout<SprayDraw>.stride, index: 4)
                enc.drawIndexedPrimitives(type: .triangle, indexType: .uint32, indexBuffer: shape.ib,
                                          indexBufferOffset: 0, indirectBuffer: args[s], indirectBufferOffset: b * 20)
            }
        }
        return s
    }

    /// The holiday lights on the book trees, as one cloud of glowing points.
    private func drawForestLights(_ enc: MTLRenderCommandEncoder, _ f: inout FrameUniforms) {
        guard forestLit, season == "winter", sky.lamps > 0.01, export.growth.count == export.treeSprays.count else { return }
        if forestLights == nil {
            let gold = RedwoodLightsRig.gold
            let lights = export.treeSprays.indices.filter { !isBare($0) }.flatMap { t -> [(SIMD4<Float>, SIMD4<Float>)] in
                let tree = export.treeSprays[t], color = RedwoodLightsRig.vivid(export.bookColors[tree.slug] ?? gold)
                return ForestLights.on(tree.sprays, height: export.growth[t].book.height).enumerated().map { i, leaf in
                    let s = export.sprays[leaf]
                    return (s.posScale - SIMD4(0, s.lift, 0, 0), SIMD4(i % 2 == 1 ? gold : color, 0))
                }
            }
            // A buffer cannot be empty.
            forestLights = (device.makeBuffer(bytes: lights.isEmpty ? [(.zero, .zero)] : lights, length: max(lights.count, 1) * 32, options: .storageModeShared)!, lights.count)
        }
        guard let l = forestLights, l.count > 0 else { return }
        // How far up they are, seconds since the redwood's lighting lit them, the forest's radius, and seconds into the drop.
        var night = SIMD4(sky.lamps, min((yearSign?.lit ?? .infinity) - YearSign.Lighting.forest, 10), export.worldRadius, min(yearSign?.time ?? 0, 100))
        enc.setRenderPipelineState(pipes.forestLightPipeline)
        enc.setDepthStencilState(depthTest)
        enc.setVertexBuffer(l.buffer, offset: 0, index: 0)
        enc.setVertexBytes(&night, length: 16, index: 1)
        enc.setVertexBytes(&f, length: MemoryLayout<FrameUniforms>.stride, index: 2)
        enc.drawPrimitives(type: .point, vertexStart: 0, vertexCount: l.count)
    }

    private func drawFireworks(_ enc: MTLRenderCommandEncoder, _ f: inout FrameUniforms) {
        guard celebrating else { return }
        var tail = UInt32(Fireworks.tail)
        enc.setRenderPipelineState(pipes.sparkPipeline)
        enc.setDepthStencilState(depthTest)
        enc.setVertexBytes(&f, length: MemoryLayout<FrameUniforms>.stride, index: 2)
        enc.setVertexBytes(&tail, length: 4, index: 3)
        enc.setFragmentBytes(&f, length: MemoryLayout<FrameUniforms>.stride, index: 0)
        for volley in fireworks {
            var time = SIMD2(volley.time, volley.before)
            enc.setVertexBuffer(volley.buffer, offset: 0, index: 0)
            enc.setVertexBytes(&time, length: 8, index: 1)
            enc.drawPrimitives(type: .point, vertexStart: 0, vertexCount: Fireworks.tail, instanceCount: volley.count)
        }
    }

    /// The drone show's camera at a time into it, or nil with no landing field in the export.
    public func droneCamera(_ t: Float) -> FlyCamera? {
        guard let rig = visitorRig else { return nil }
        let shot = DroneShow.shot(t, still: droneStill)
        return FlyCamera(eye: rig.world(shot.cam), target: rig.world(shot.look), fov: DroneShow.fov)
    }

    private func drawDrones(_ enc: MTLRenderCommandEncoder, slot: Int, _ f: inout FrameUniforms) {
        guard let t = droneTime, let rig = visitorRig, let show = droneShow else { return droneLights = [] }
        let before = droneLights
        droneLights = (0..<show.count).map { i in
            let l = show.light(i, at: t, still: droneStill), at = rig.frame * SIMD4(l.at, 1)
            return DroneShow.Light(at: at, was: before.isEmpty ? at : before[i].at, color: SIMD4(l.color, 0))
        }
        droneBuffers[slot].contents().copyMemory(from: droneLights, byteCount: droneLights.count * MemoryLayout<DroneShow.Light>.stride)
        enc.setRenderPipelineState(pipes.dronePipeline)
        enc.setDepthStencilState(depthTest)
        enc.setVertexBuffer(droneBuffers[slot], offset: 0, index: 0)
        enc.setVertexBytes(&f, length: MemoryLayout<FrameUniforms>.stride, index: 1)
        enc.drawPrimitives(type: .point, vertexStart: 0, vertexCount: droneLights.count)
    }

    private func shadowEncoder(_ cb: MTLCommandBuffer, _ target: MTLTexture, slice: Int = 0, clear: Bool) -> MTLRenderCommandEncoder {
        let p = MTLRenderPassDescriptor()
        p.depthAttachment.texture = target
        p.depthAttachment.slice = slice
        p.depthAttachment.loadAction = clear ? .clear : .load
        p.depthAttachment.clearDepth = 1
        p.depthAttachment.storeAction = .store
        let enc = cb.makeRenderCommandEncoder(descriptor: p)!
        enc.setDepthStencilState(shadowDepth)
        // Anything nearer the light than the map's front still casts.
        enc.setDepthClipMode(.clamp)
        return enc
    }

    /// Draws the exhibits' parts that cast (RayScene's): the still ones, or the moving ones.
    private func drawExhibitShadows(_ enc: MTLRenderCommandEncoder, _ vp: simd_float4x4, moving: Bool, pose: (Int, Int) -> simd_float4x4?) {
        enc.setRenderPipelineState(pipes.shadowMesh)
        for (i, parts) in exhibitParts.enumerated() where stands(exhibits[i].year) {
            for p in parts where !p.additive && p.casts && p.indexCount > 0 && (p.node >= 0) == moving {
                guard var m = moving ? pose(i, p.node).map({ vp * $0 }) : vp else { continue }
                enc.setVertexBuffer(p.pos, offset: 0, index: 0)
                enc.setVertexBytes(&m, length: 64, index: 3)
                enc.drawIndexedPrimitives(type: .triangle, indexCount: p.indexCount, indexType: .uint32, indexBuffer: p.index, indexBufferOffset: 0)
            }
        }
    }

    /// Brings the shadow maps up to date round a point.
    private func drawShadowMaps(_ cb: MTLCommandBuffer, at: SIMD3<Float>) {
        guard let sm = shadowMaps, shadows, sky.lightCasts else { return }
        for pass in sm.passes(at: at, light: sky.lightDir) { drawShadows(cb, pass, edge: true) }
    }

    /// Brings the sky grid up to date with the season.
    private func fillSkyGrid(_ cb: MTLCommandBuffer) {
        if skyWait > 0 {
            skyWait -= 1
            if skyWait == 0 { skyGrid?.stale = true }
        }
        guard usesSkyGrid else { return }
        let sl = skyGrid ?? SkyGrid(device: device, worldRadius: export.worldRadius)
        skyGrid = sl
        for step in sl.steps() {
            drawShadows(cb, step.pass)
            var c = step.cells, first = step.first
            let ce = cb.makeComputeCommandEncoder()!
            ce.setComputePipelineState(pipes.addSky)
            ce.setBytes(&c, length: MemoryLayout<SkyCellParams>.stride, index: 0)
            ce.setBytes(&first, length: 1, index: 1)
            ce.setTexture(step.pass.target, index: 0)
            ce.setTexture(step.volume, index: 1)
            ce.dispatchThreads(MTLSize(width: step.volume.width, height: step.volume.height, depth: step.volume.depth),
                               threadsPerThreadgroup: MTLSize(width: 8, height: 4, depth: 8))
            ce.endEncoding()
        }
    }

    /// Draws everything that casts, or a part of it, into a depth map; the mortars and the fence only with `edge`.
    private func drawShadows(_ cb: MTLCommandBuffer, _ pass: ShadowMaps.Pass, edge: Bool = false) {
        let tier = min(ShadowMaps.tier[pass.map], tiers - 1)
        do {
            let blit = cb.makeBlitCommandEncoder()!
            blit.copy(from: argsTemplate, sourceOffset: 0, to: shadowArgs, destinationOffset: 0, size: argsTemplate.length)
            blit.endEncoding()
            let pl = pass.strip
            var c = CullParams(planes: (pl[0], pl[1], pl[2], pl[3], pl[4]), camPos: .zero, sprayCount: UInt32(export.sprays.count),
                               tiers: UInt32(tiers), firstTier: UInt32(tier), protoN: UInt32(export.perLeaf),
                               lodDistance: 0, wind: 0, twigDistance: 0, density: leafDensity, complexity: leafComplexity, buckets: UInt32(buckets))
            let ce = cb.makeComputeCommandEncoder()!
            ce.setComputePipelineState(pipes.cullPipeline)
            ce.setBuffer(sprays, offset: 0, index: 0)
            ce.setBytes(&c, length: MemoryLayout<CullParams>.stride, index: 1)
            ce.setBuffer(shadowArgs, offset: 0, index: 2)
            ce.setBuffer(shadowVisible, offset: 0, index: 3)
            ce.setBuffer(listBase, offset: 0, index: 4)
            ce.setBuffer(drawnBuffer, offset: 0, index: 5)
            // With no twig distance nothing is written to these.
            ce.setBuffer(twigArgs[slot], offset: 0, index: 6)
            ce.setBuffer(twigVisible[slot], offset: 0, index: 7)
            ce.setBuffer(twigBase, offset: 0, index: 8)
            ce.setBytes(shapeReach, length: shapeReach.count * 8, index: 9)
            ce.dispatchThreads(MTLSize(width: export.sprays.count, height: 1, depth: 1),
                               threadsPerThreadgroup: MTLSize(width: pipes.cullPipeline.threadExecutionWidth * 4, height: 1, depth: 1))
            ce.endEncoding()
        }

        let enc = shadowEncoder(cb, pass.target, clear: pass.part == 0)
        var vp = pass.viewProj
        if pass.part == 0 {
            drawExhibitShadows(enc, vp, moving: false) { _, _ in nil }
            for m in edge ? edgeMeshes : [] {
                var copies = UInt32(m.copies)
                enc.setRenderPipelineState(pipes.shadowRing)
                enc.setVertexBuffer(m.pos, offset: 0, index: 0)
                enc.setVertexBytes(&vp, length: 64, index: 3)
                enc.setVertexBytes(&copies, length: 4, index: 4)
                enc.drawIndexedPrimitives(type: .triangle, indexCount: m.indexCount, indexType: .uint32, indexBuffer: m.index, indexBufferOffset: 0, instanceCount: m.copies)
            }
            if pass.map == ShadowMaps.count - 1 {
                drawExhibitShadows(enc, vp, moving: true) { i, n in self.exhibits[i].isCart || self.exhibits[i].visitor != nil || self.exhibits[i].flyover != nil ? nil : self.exhibits[i].poses(0)[n] }
            }
        }
        enc.setRenderPipelineState(pipes.shadowMesh)
        enc.setVertexBytes(&vp, length: 64, index: 3)
        let near = export.groves.filter { FlyCamera.sphereVisible(pass.whole, $0.center, $0.radius + 40) }
        for m in near.compactMap({ bark[$0.id] }) + [redwood].compactMap({ $0 }) {
            let part = pass.share(m.indexCount, lot: 3)
            if part.isEmpty { continue }
            enc.setVertexBuffer(m.pos, offset: 0, index: 0)
            enc.drawIndexedPrimitives(type: .triangle, indexCount: part.count, indexType: .uint32, indexBuffer: m.index,
                                      indexBufferOffset: part.lowerBound * 4)
        }
        if let rocks, undergrowth, case let part = pass.share(rocks.count), !part.isEmpty {
            enc.setRenderPipelineState(pipes.shadowRock)
            enc.setVertexBuffer(rocks.mesh.pos, offset: 0, index: 0)
            enc.setVertexBuffer(rocks.mesh.uv ?? dummy, offset: 0, index: 1)
            enc.setVertexBuffer(rocks.items, offset: part.lowerBound * MemoryLayout<GPUCard>.stride, index: 2)
            enc.drawIndexedPrimitives(type: .triangle, indexCount: rocks.mesh.indexCount, indexType: .uint32, indexBuffer: rocks.mesh.index,
                                      indexBufferOffset: 0, instanceCount: part.count)
        }
        if let cards, let cardPos, let cardUVs, let cardIndex, case let part = pass.share(cardCount), !part.isEmpty {
            enc.setRenderPipelineState(pipes.shadowCard)
            enc.setVertexBuffer(cardPos, offset: 0, index: 0)
            enc.setVertexBuffer(cardUVs, offset: 0, index: 1)
            enc.setVertexBuffer(cards, offset: part.lowerBound * MemoryLayout<GPUCard>.stride, index: 2)
            enc.setFragmentTexture(cardTexture, index: 1)
            enc.drawIndexedPrimitives(type: .triangle, indexCount: 6, indexType: .uint32, indexBuffer: cardIndex,
                                      indexBufferOffset: 0, instanceCount: part.count)
        }
        enc.setRenderPipelineState(pipes.shadowSpray)
        enc.setVertexBuffer(sprays, offset: 0, index: 1)
        enc.setVertexBuffer(protos, offset: 0, index: 2)
        enc.setVertexBytes(&vp, length: 64, index: 3)
        enc.setVertexBuffer(shadowVisible, offset: 0, index: 5)
        for (si, name) in export.species.enumerated() {
            guard let shape = shapes[name] else { continue }
            let b = si * buckets + tier, kt = leavesAt(si, tier)
            var d = SprayDraw(listBase: listBases[b], k: UInt32(kt), protoN: UInt32(export.perLeaf),
                              leafGrow: sqrtf(Float(export.drawn[si]) / Float(kt)) * pass.leafSize)
            enc.setVertexBuffer(shape.vb, offset: 0, index: 0)
            enc.setVertexBytes(&d, length: MemoryLayout<SprayDraw>.stride, index: 4)
            enc.drawIndexedPrimitives(type: .triangle, indexType: .uint32, indexBuffer: shape.ib,
                                      indexBufferOffset: 0, indirectBuffer: shadowArgs, indirectBufferOffset: b * 20)
        }
        enc.endEncoding()
    }

    /// The cart's and the rotors' shadows, where they stand this frame.
    private func drawMoverMaps(_ cb: MTLCommandBuffer, _ poses: [(now: [simd_float4x4], prev: [simd_float4x4])]) {
        guard let sm = shadowMaps, shadows, sky.lightCasts else { return }
        for map in 0..<ShadowMaps.count - 1 {
            let enc = shadowEncoder(cb, sm.movers, slice: map, clear: true)
            drawExhibitShadows(enc, sm.viewProj[map], moving: true) { i, n in
                n < poses[i].now.count && (self.exhibits[i].visitor == nil || self.visitorPoses?.shown[n] == true) ? poses[i].now[n] : nil
            }
            enc.endEncoding()
        }
    }

    /// What the frame in `slot` drew; valid once its command buffer has completed.
    func stats(slot s: Int) -> FrameStats {
        let a = args[s].contents().bindMemory(to: UInt32.self, capacity: listBases.count * 5)
        var st = FrameStats()
        for (si, name) in export.species.enumerated() {
            guard shapes[name] != nil else { continue }
            for b in 0..<buckets {
                let tris = Int(a[(si * buckets + b) * 5]) / 3, t = b < tiers ? b : firstTier
                let leaves = Int(a[(si * buckets + b) * 5 + 1])
                st.leaves += leaves
                st.sprays += leaves / leavesAt(si, t)
                st.triangles += leaves * tris
            }
        }
        return st
    }

    /// :param kind: 0 rocks, 1 grass, 2 fallen leaves.
    /// :param fall: For fallen leaves: the density they lie at or past, and the share of them that shows.
    /// :param range: The instances to draw; nil for all.
    private func drawLitter(_ enc: MTLRenderCommandEncoder, _ l: Litter, kind: UInt32, fall: SIMD2<Float> = SIMD2(0, 1),
                            range: Range<Int>? = nil, _ f: inout FrameUniforms) {
        var g = kind, fall = fall
        enc.setRenderPipelineState(pipes.litterPipeline)
        enc.setVertexBuffer(l.mesh.pos, offset: 0, index: 0)
        enc.setVertexBuffer(l.mesh.normal ?? dummy, offset: 0, index: 1)
        enc.setVertexBuffer(l.mesh.uv ?? dummy, offset: 0, index: 2)
        enc.setVertexBuffer(l.shade ?? dummy, offset: 0, index: 3)
        enc.setVertexBuffer(l.items, offset: (range?.lowerBound ?? 0) * MemoryLayout<GPUCard>.stride, index: 4)
        enc.setVertexBytes(&f, length: MemoryLayout<FrameUniforms>.stride, index: 5)
        enc.setVertexBytes(&g, length: 4, index: 6)
        enc.setVertexBytes(&fall, length: 8, index: 7)
        enc.setFragmentBytes(&f, length: MemoryLayout<FrameUniforms>.stride, index: 0)
        enc.setFragmentBytes(&g, length: 4, index: 1)
        enc.setFragmentTexture(l.mesh.texture, index: 0)
        enc.setFragmentSamplerState(sampler, index: 0)
        enc.drawIndexedPrimitives(type: .triangle, indexCount: l.mesh.indexCount, indexType: .uint32,
                                  indexBuffer: l.mesh.index, indexBufferOffset: 0, instanceCount: range?.count ?? l.count)
    }

    /// The lantern trail (World.tsx LanternTrail): unlit, see-through lanterns on a straight line
    /// from `from` to the picked grove's approach or the search's answer, or along the tour's road ahead, every third one
    /// bigger.
    private func drawTrail(_ enc: MTLRenderCommandEncoder, _ from: SIMD2<Float>, _ f: inout FrameUniforms) {
        let road = tour?.ahead(Self.trailCount, spacing: 2.5).map { SIMD2<Float>($0) }
        guard let to = road?.last ?? export.trails.first(where: { $0.genre == trailGrove })?.at ?? trailTo else {
            prevTrail = nil
            return
        }
        let before = prevTrail ?? from
        prevTrail = road == nil ? from : nil
        enc.setRenderPipelineState(pipes.trailPipeline)
        enc.setCullMode(.back)
        enc.setVertexBuffer(lantern.pos, offset: 0, index: 0)
        // A unit sphere's normals are its positions.
        enc.setVertexBuffer(lantern.pos, offset: 0, index: 1)
        enc.setVertexBuffer(dummy, offset: 0, index: 2)
        enc.setVertexBytes(&f, length: MemoryLayout<FrameUniforms>.stride, index: 4)
        enc.setFragmentBytes(&f, length: MemoryLayout<FrameUniforms>.stride, index: 0)
        enc.setFragmentSamplerState(sampler, index: 0)
        enc.setFragmentTexture(moonMap, index: 3)
        for i in 0..<Self.trailCount {
            let t = Float(i + 1) / Float(Self.trailCount + 1)
            func at(_ start: SIMD2<Float>) -> simd_float4x4 {
                // The tour's lanterns stand on the road until the cart reaches its next point.
                let p = road?[i] ?? start + (to - start) * t, r: Float = i % 3 == 0 ? 0.22 : 0.16
                return simd_float4x4(columns: (SIMD4(r, 0, 0, 0), SIMD4(0, r, 0, 0), SIMD4(0, 0, r, 0), SIMD4(p.x, 0.28, p.y, 1)))
            }
            // Flag 8: unlit.
            var d = ExhibitDraw(model: at(from), prevModel: at(before), color: SIMD4(ForestExport.hexColor("#f3e6c2"), 0.72),
                                metalness: 0, roughness: 1, flags: 8)
            enc.setVertexBytes(&d, length: MemoryLayout<ExhibitDraw>.stride, index: 5)
            enc.setFragmentBytes(&d, length: MemoryLayout<ExhibitDraw>.stride, index: 1)
            enc.drawIndexedPrimitives(type: .triangle, indexCount: lantern.indexCount, indexType: .uint32,
                                      indexBuffer: lantern.index, indexBufferOffset: 0)
        }
    }

    private func drawMesh(_ enc: MTLRenderCommandEncoder, _ m: GPUMesh, _ f: inout FrameUniforms) {
        var d = m.draw
        enc.setVertexBuffer(m.pos, offset: 0, index: 0)
        enc.setVertexBuffer(m.normal ?? dummy, offset: 0, index: 1)
        enc.setVertexBuffer(m.uv ?? dummy, offset: 0, index: 2)
        enc.setVertexBuffer(m.alpha ?? dummy, offset: 0, index: 3)
        enc.setVertexBytes(&f, length: MemoryLayout<FrameUniforms>.stride, index: 4)
        enc.setVertexBytes(&d, length: MemoryLayout<MeshDraw>.stride, index: 5)
        enc.setFragmentBytes(&f, length: MemoryLayout<FrameUniforms>.stride, index: 0)
        enc.setFragmentBytes(&d, length: MemoryLayout<MeshDraw>.stride, index: 1)
        enc.setFragmentTexture(m.texture, index: 0)
        enc.setFragmentTexture(m.normalMap, index: 4)
        enc.setFragmentTexture(m.glow, index: 5)
        enc.setFragmentTexture(litterMap, index: 6)
        enc.setFragmentSamplerState(sampler, index: 0)
        enc.drawIndexedPrimitives(type: .triangle, indexCount: m.indexCount, indexType: .uint32,
                                  indexBuffer: m.index, indexBufferOffset: 0, instanceCount: m.copies)
    }
}
