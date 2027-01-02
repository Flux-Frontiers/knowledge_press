// Forest Viewer: a Metal viewer for a forest3d export with twig sprays.
//
//   ForestViewer EXPORT_DIR [--k N] [--lod M] [--eye X Y Z --target X Y Z] [--fov DEG] [--fog D] [--wind S] [--season NAME] [--time NAME] [--leaf-fall P] [--grove GENRE] [--meteors RATE] [--exposure E]
//   ForestViewer EXPORT_DIR --snapshot OUT.png [--size W H] [--frames N] ...
//   ForestViewer EXPORT_DIR --check REF.json
//   ForestViewer EXPORT_DIR --cinema [--path SHOT.json]
//   ForestViewer EXPORT_DIR --path SHOT.json --movie OUT.mp4 [--size W H] [--samples N] [--draft]
//
// --snapshot renders offscreen, with no window, and reports GPU time per frame.
// With a forest in the app (make viewer-install) and no arguments, it opens the movie maker.
// --cinema opens the movie maker (Cinema.swift), and --movie films a shot it saved, with no window.
// --check compares the spray composition with twigSpray.ts flattenSprays (a JSON dump).

import AppKit
import Foundation
import Metal
import NativeForest
import simd

struct Options {
    var dir: URL?
    var k = Int.max   // the export's N; the renderer clamps
    var eye: SIMD3<Float>?
    var target = SIMD3<Float>(0, 0, 0)
    var fov: Float = 55
    var fog: Float = 0.01
    var weather = ForestWeather.clear
    /// Books in the cart.
    var books = 0
    /// The timeline's year.
    var year: Int?
    /// Snapshot: seconds into a volley of fireworks.
    var fireworks: Float?
    /// Snapshot: seconds since a lightning bolt struck ahead of the camera.
    var strike: Float?
    /// Snapshot: seconds into the drone show, from its own camera.
    var drones: Float?, still = false
    /// Seconds on the Cyberwing's clock (Flyover.swift): a snapshot holds it there; the window starts it there.
    var flyover: Float?
    /// The airship event is on: the airship moors at the mooring mast, on the Cyberwing's clock.
    var airship = false
    /// Snapshot: seconds into the New Year's drop, with next year's sign on the redwood.
    var newYear: Float?
    var christmas = false
    var snapshot: URL?
    var size = (1920, 1080)
    var frames = 30
    var check: URL?
    var keepCover = true
    /// Shadows by ray tracing or shadow maps; the GPU's best by default.
    var lighting: ForestLighting?
    var lod: Float = 30
    /// The share of the sprays drawn.
    var leaves: Float = 1
    var fadeLeaves = false
    var simpleLeaves = false
    /// The simpler outlines' buckets, whether or not they are drawn (a test).
    var leafBuckets = false
    /// A test: sort the sprays, draw none, print each bucket's counts.
    var noLeafDraw = false
    var shadows = true
    var aoRays = 1
    var skyGrid = false
    /// A picture level, which sets the lighting, the sky shading and the leaves over the flags for them.
    var quality: ForestQuality?
    var aoRange: Float = 100
    /// Render resolution over the output's; below 1, MetalFX upscales.
    var scale: Float = 0.5
    var scaleSet = false
    var upscale: UpscaleMode?
    /// Flip the jitter sign handed to MetalFX (a check of the convention).
    var flipJitter = false
    /// Snapshot: move the camera forward this many meters and turn it this many degrees each frame,
    /// to check motion vectors.
    var dolly: Float = 0
    var fogAmbient: Float?, fogG: Float?, fogFalloff: Float?
    var pan: Float = 0
    /// The Forest's leaf wind, on by default as in the game, at this strength (nil: the renderer's).
    var wind = true
    var windStrength: Float?
    /// One of the seasons the export baked; nil shows the export's own.
    var season: String?
    /// One of the times of day the export baked; nil shows the export's own.
    var time: String?
    /// How far through the autumn leaf fall, 0 to 1, whatever the day; nil follows the sky's day.
    var leafFall: Float?
    /// The grove the lantern trail leads to; nil draws no trail.
    var grove: String?
    /// The game's `?meteors=` knob: `10`, `perseids` or `perseids:20`; nil is the real rates.
    var meteors: String?
    /// Ride the cart, seen from here, set down at the start spot or under --eye; nil flies.
    var ride: Cart.View?
    /// Snapshot: the cart's throttle and steer (left positive), held.
    var drive = CartInput()
    /// Set off on the guided tour, in the cart.
    var tour = false
    /// Snapshot: seconds to ride before the first frame.
    var after: Float = 0
    /// Overrides the renderer's exposure (1 by day, up to 1.5 at night).
    var exposure: Float?
    /// Opens the movie maker, on this shot or a new one.
    var cinema = false
    var path: URL?
    /// Films the shot here, with no window.
    var movie: URL?
    var sizeSet = false
    var samples: Int?
    /// Thins leaves with distance, for speed.
    var draft = false

    init(_ args: [String]) {
        var i = 0
        func next() -> String { i += 1; return i < args.count ? args[i] : "" }
        func f() -> Float { Float(next()) ?? 0 }
        while i < args.count {
            switch args[i] {
            case "--k": k = Int(next()) ?? k
            case "--eye": eye = SIMD3(f(), f(), f())
            case "--target": target = SIMD3(f(), f(), f())
            case "--fov": fov = f()
            case "--fog": fog = f()
            case "--weather":
                guard let w = ForestWeather.pins[next()] else { fail("--weather: one of \(ForestWeather.pins.keys.sorted().joined(separator: ", "))") }
                weather = w
            case "--year": year = Int(next())
            case "--books": books = Int(next()) ?? 0
            case "--fireworks": fireworks = f()
            case "--strike": strike = f()
            case "--drones": drones = f()
            case "--still": still = true
            case "--flyover": flyover = f()
            case "--airship": airship = true
            case "--newyear": newYear = f()
            case "--christmas": christmas = true
            case "--snapshot": snapshot = URL(fileURLWithPath: next())
            case "--size": size = (Int(next()) ?? 1920, Int(next()) ?? 1080); sizeSet = true
            case "--cinema": cinema = true
            case "--path": path = URL(fileURLWithPath: next())
            case "--movie": movie = URL(fileURLWithPath: next())
            case "--samples": samples = Int(next())
            case "--draft": draft = true
            case "--frames": frames = Int(next()) ?? frames
            case "--check": check = URL(fileURLWithPath: next())
            case "--thin": keepCover = false
            case "--lighting":
                let name = next()
                guard let l = ForestLighting(rawValue: name) else { fail("--lighting \(name): rays or maps") }
                lighting = l
            case "--lod": lod = f()
            case "--leaves": leaves = f()
            case "--fade-leaves": fadeLeaves = true
            case "--simple-leaves": simpleLeaves = true; leafBuckets = true
            case "--leaf-buckets": leafBuckets = true
            case "--no-leaf-draw": noLeafDraw = true
            case "--no-shadows": shadows = false
            case "--ao": aoRays = Int(next()) ?? aoRays
            case "--quality":
                let name = next()
                guard let q = ForestQuality(rawValue: name) else { fail("--quality \(name): best, high, balanced or fast") }
                quality = q
            case "--sky-grid": skyGrid = true
            case "--ao-range": aoRange = f()
            case "--scale": scale = f(); scaleSet = true
            case "--upscale": upscale = UpscaleMode(rawValue: next())
            case "--flip-jitter": flipJitter = true
            case "--dolly": dolly = f()
            case "--fog-ambient": fogAmbient = f()
            case "--fog-g": fogG = f()
            case "--fog-falloff": fogFalloff = f()
            case "--pan": pan = f()
            case "--wind":
                // 0 is off; any other number is the strength against the game's.
                let s = Float(next()) ?? 1
                wind = s > 0
                if s > 0 { windStrength = s }
            case "--season": season = next()
            case "--time": time = next()
            case "--leaf-fall": leafFall = min(max(f(), 0), 1)
            case "--grove": grove = next()
            case "--meteors": meteors = next()
            case "--ride":
                let name = next()
                guard let v = Cart.View(rawValue: name) else { fail("--ride \(name): behind, seat or high") }
                ride = v
            case "--drive": drive.throttle = f(); drive.steer = f()
            case "--tour": tour = true; ride = ride ?? .behind
            case "--after": after = f()
            case "--exposure": exposure = f()
            case let a where !a.hasPrefix("-") && dir == nil: dir = URL(fileURLWithPath: a)
            default: break   // AppKit passes its own -NS... arguments
            }
            i += 1
        }
    }

    func apply(_ r: ForestRenderer) {
        r.flyoverClock = flyover
        r.airshipEvent = airship && r.hasAirship
        r.fogDensity = fog
        r.leafComplexity = leaves
        r.fadeLeaves = fadeLeaves
        r.simpleLeaves = simpleLeaves
        r.skipLeafDraw = noLeafDraw
        r.weather = weather
        let genres = r.export.trails.map(\.genre)
        if !genres.isEmpty { r.show(load: (0..<books).map { (slug: "book-\($0)", genre: genres[$0 / 4 % genres.count]) }) }
        if let year {
            guard r.hasTimeline else { fail("--year: export the whole forest again, for its timeline") }
            r.show(year: year)
        }
        r.wind = wind
        r.fallOverride = leafFall
        if let windStrength { r.windStrength = windStrength }
        if let season, !r.applySeason(season) {
            fail("--season \(season): this export has \(r.export.looks.map(\.name).joined(separator: ", "))")
        }
        if let time, let at = ISO8601DateFormatter().date(from: time) {
            r.show(r.export.sky(at: at, from: .timeZone(now: at)))
        } else if let time, !r.applyTime(time) {
            fail("--time \(time): an ISO time such as 2026-12-07T16:30:00-05:00, or one this export has: \(r.export.skies.map(\.name).joined(separator: ", "))")
        }
        if let grove {
            let genres = r.export.trails.map(\.genre)
            guard genres.contains(grove) else { fail("--grove \(grove): this export has \(genres.joined(separator: ", "))") }
            r.trailGrove = grove
        }
        if let meteors {
            guard let pin = MeteorPin(meteors, showers: r.export.showers) else {
                fail("--meteors \(meteors): a number, or one of \(r.export.showers.map(\.key).joined(separator: ", ")), with :N for N times its rate")
            }
            r.meteorPin = pin
        }
        if let exposure { r.exposure = exposure }
        if let fogAmbient { r.fogAmbient = fogAmbient }
        if let fogG { r.fogAnisotropy = fogG }
        if let fogFalloff { r.fogFalloff = fogFalloff }
    }

    func camera(_ export: ForestExport) -> FlyCamera {
        if let eye { return FlyCamera(eye: eye, target: target, fov: fov) }
        var c = FlyCamera()
        c.position = SIMD3(export.home.x, 1.7, export.home.z)
        c.yaw = export.home.yaw
        c.fov = fov
        return c
    }
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write((message + "\n").data(using: .utf8)!)
    exit(1)
}

var options = Options(Array(CommandLine.arguments.dropFirst()))
// Opened from the Finder: make viewer-install put a forest in the app. It opens the movie maker.
if CommandLine.arguments.count == 1, let forest = Bundle.main.url(forResource: "Forest", withExtension: nil) {
    options.dir = forest
    options.cinema = true
}
guard let dir = options.dir else {
    fail("usage: ForestViewer EXPORT_DIR [--k N] [--lod M] [--eye X Y Z --target X Y Z] [--fov DEG] [--fog D] [--wind S] [--season NAME] [--time NAME] [--leaf-fall P] [--grove GENRE] [--meteors RATE] [--ride VIEW] [--tour] [--exposure E] [--flyover T] [--airship] [--snapshot OUT.png] [--check REF.json] [--cinema] [--path SHOT.json [--movie OUT.mp4]]")
}
guard let device = MTLCreateSystemDefaultDevice() else { fail("no Metal device") }

let loadStart = Date()
let export: ForestExport
do { export = try ForestExport(dir: dir) } catch { fail("cannot read \(dir.path): \(error)") }
print(String(format: "loaded %d groves, %d sprays, %d leaves at full density (%d a spray, reach %.2f) in %.1f s",
             export.groves.count, export.sprays.count, export.fullLeaves, export.perLeaf, export.reach,
             Date().timeIntervalSince(loadStart)))

if let check = options.check {
    exit(runCheck(export, check) ? 0 : 1)
}
if let out = options.snapshot {
    do { try runSnapshot(device, export, options, out) } catch { fail("snapshot failed: \(error)") }
    exit(0)
}
var shot: Shot?
if let path = options.path {
    do { shot = try Shot(json: Data(contentsOf: path)) } catch { fail("cannot read \(path.path): \(error)") }
}
if let out = options.movie {
    guard var shot else { fail("--movie needs --path SHOT.json, which --cinema saves") }
    if options.sizeSet { (shot.output.width, shot.output.height) = (options.size.0 / 2 * 2, options.size.1 / 2 * 2) }
    if let n = options.samples { shot.output.samples = max(1, n) }
    if options.draft { shot.output.everyLeaf = false }
    do { try runMovie(device, ForestRenderer(device: device, export: export, k: options.k, lighting: options.lighting, leafShapes: true), shot, out) } catch { fail("the movie failed: \(error)") }
    exit(0)
}
if options.cinema { MainActor.assumeIsolated { runCinema(device, export, shot, options.path) } } else { runWindow(device, export, options) }
