// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// Where the sun, moon, stars and planets stand for a moment and a place, and the light that
// follows: the game's sky.ts and planets.ts, which have the sources. web/tests/forestSky.test.mjs
// works out the tests' fixture with the game. In doubles: the sidereal angle runs to millions of
// degrees.

import Foundation
import simd

private let rad = Double.pi / 180
private let obliquity = rad * 23.4397

/// Degrees north and east.
public struct SkyPlace: Equatable {
    public var lat, lon: Double

    public init(lat: Double, lon: Double) { (self.lat, self.lon) = (lat, lon) }

    /// Without a location: 40 degrees north, on the time zone's standard meridian.
    public static func timeZone(_ zone: TimeZone = .current, now: Date = Date()) -> SkyPlace {
        let standard = Double(zone.secondsFromGMT(for: now)) - zone.daylightSavingTimeOffset(for: now)
        return SkyPlace(lat: 40, lon: standard / 240)
    }
}

/// The forest's clock: live, or running on from one of today's moments.
public enum SkyTime: String, CaseIterable {
    case live, dawn, day, noon, dusk, twilight, night

    private static let step = 600.0, day24 = 86400.0

    /// The moment it starts from.
    ///
    /// :param zone: Whose date today is.
    public func start(_ now: Date, _ place: SkyPlace, zone: TimeZone = .current) -> Date {
        if self == .live { return now }
        // Midnight by the sun at the place, on the device's date.
        let local = floor((now.timeIntervalSince1970 + Double(zone.secondsFromGMT(for: now))) / Self.day24) * Self.day24
        let midnight = local - place.lon * 240
        func sun(_ t: Double) -> Double { SkyMoment.sun(Date(timeIntervalSince1970: t), place).altitude }
        func moon(_ t: Double) -> Double { SkyMoment.moon(Date(timeIntervalSince1970: t), place).altitude }
        /// Each time the sun crosses an altitude in the day from `start`, and which way.
        func crossings(_ altitude: Double, from start: Double) -> [(at: Double, rising: Bool)] {
            var found = [(Double, Bool)](), prev = sun(start) - altitude
            for t in stride(from: start + Self.step, to: start + Self.day24, by: Self.step) {
                let cur = sun(t) - altitude
                if (prev < 0) != (cur < 0) { found.append((t - Self.step * (cur / (cur - prev)), cur > 0)) }
                prev = cur
            }
            return found
        }
        func times(_ start: Double) -> [Double] { Array(stride(from: start, to: start + Self.day24, by: Self.step)) }
        switch self {
        case .dawn, .dusk, .day, .noon:
            // The sun 4 degrees up; where it never climbs that high, noon.
            let low = crossings(4 * rad, from: midnight)
            if self == .dawn, let rise = low.first(where: { $0.rising }) { return Date(timeIntervalSince1970: rise.at) }
            if self == .dusk, let set = low.last(where: { !$0.rising }) { return Date(timeIntervalSince1970: set.at) }
            return Date(timeIntervalSince1970: times(midnight).max { sun($0) < sun($1) }!)
        case .twilight:
            // The sun 4 degrees down, this evening or tomorrow morning, whichever has the moon higher.
            let found = crossings(-4 * rad, from: midnight + Self.day24 / 2).map(\.at)
            guard let best = found.max(by: { moon($0) < moon($1) }) else { return SkyTime.night.start(now, place, zone: zone) }
            return Date(timeIntervalSince1970: best)
        case .night, .live:
            // When the moon is highest in a dark sky; with no moon, the darkest.
            let all = times(midnight + Self.day24 / 2)
            let moonlit = all.filter { sun($0) < -12 * rad && moon($0) > 5 * rad }.max { moon($0) < moon($1) }
            return Date(timeIntervalSince1970: moonlit ?? all.min { sun($0) < sun($1) }!)
        }
    }

    /// Where its sky is seen from: Noon's from the latitude the sun stands over, so it is overhead.
    public func place(_ at: Date, _ place: SkyPlace) -> SkyPlace {
        self == .noon ? SkyPlace(lat: SkyMoment.sunCoords(SkyMoment.days(at)).dec / rad, lon: place.lon) : place
    }
}

/// The sky at one moment (sky.ts skyState).
struct SkyMoment {
    /// The one light: the sun, the moon, or starlight from nowhere, which casts no shadow.
    enum Light { case sun, moon, stars }

    let sunDir, moonDir: SIMD3<Double>
    let moonFraction, daylight, warmth, solarLon: Double
    /// How much this is a morning sky, 0 to 1: fog is likeliest then.
    let morning: Double
    /// How much this is an evening sky, 0 to 1.
    let evening: Double
    /// From J2000 equatorial to world directions: a rotation and a mirroring, so its transpose
    /// turns them back.
    let stars: double3x3
    let light: Light
    let lightDir: SIMD3<Double>
    let lightColor: String
    let lightIntensity: Double

    init(_ at: Date, _ place: SkyPlace) {
        let sun = Self.sun(at, place), moon = Self.moon(at, place), alt = sun.altitude
        sunDir = Self.direction(sun)
        moonDir = Self.direction(moon)
        moonFraction = Self.moonlight(at).fraction
        daylight = Self.smooth(-8 * rad, 8 * rad, alt)
        warmth = Self.smooth(-6 * rad, 0, alt) * (1 - Self.smooth(2 * rad, 14 * rad, alt))
        let rising = Self.sun(at + 600, place).altitude > alt
        morning = rising ? Self.smooth(-20 * rad, -6 * rad, alt) * (1 - Self.smooth(12 * rad, 35 * rad, alt)) : 0
        evening = rising ? 0 : Self.smooth(-14 * rad, -4 * rad, alt) * (1 - Self.smooth(10 * rad, 25 * rad, alt))
        stars = Self.starMatrix(at, place)
        solarLon = Self.solarLongitude(at)
        // Whichever gives more light is the light.
        let sunI = 2.4 * Self.smooth(-4 * rad, 6 * rad, alt)
        let moonI = 0.55 * (0.3 + 0.7 * moonFraction) * Self.smooth(0, 8 * rad, moon.altitude) * (1 - Self.smooth(-10 * rad, -2 * rad, alt))
        let starI = 0.16 * (1 - daylight)
        if sunI >= moonI, sunI >= starI {
            (light, lightDir, lightIntensity) = (.sun, sunDir, sunI)
            lightColor = Self.mix(0xff9a52, 0xfff0d2, Self.smooth(0, 25 * rad, alt))
        } else if moonI >= starI {
            (light, lightDir, lightColor, lightIntensity) = (.moon, moonDir, "#94b7e5", moonI)
        } else {
            (light, lightDir, lightColor, lightIntensity) = (.stars, simd_normalize(SIMD3(0.3, 1, 0.2)), "#7f93b8", starI)
        }
    }

    // MARK: The sun and moon

    /// Days since J2000.
    static func days(_ date: Date) -> Double { date.timeIntervalSince1970 / 86400 - 0.5 + 2_440_588 - 2_451_545 }

    static func sun(_ at: Date, _ place: SkyPlace) -> (altitude: Double, azimuth: Double) {
        let d = days(at), c = sunCoords(d)
        return horizontal(d, place, c.ra, c.dec)
    }

    static func moon(_ at: Date, _ place: SkyPlace) -> (altitude: Double, azimuth: Double) {
        let d = days(at), c = moonCoords(d)
        return horizontal(d, place, c.ra, c.dec)
    }

    private static func ra(_ l: Double, _ b: Double) -> Double { atan2(sin(l) * cos(obliquity) - tan(b) * sin(obliquity), cos(l)) }
    private static func dec(_ l: Double, _ b: Double) -> Double { asin(sin(b) * cos(obliquity) + cos(b) * sin(obliquity) * sin(l)) }
    private static func sidereal(_ d: Double, _ lon: Double) -> Double { rad * (280.16 + 360.9856235 * d) + rad * lon }

    private static func sunLongitude(_ d: Double) -> Double {
        let m = rad * (357.5291 + 0.98560028 * d)
        return m + rad * (1.9148 * sin(m) + 0.02 * sin(2 * m) + 0.0003 * sin(3 * m)) + rad * 102.9372 + .pi
    }

    /// Degrees, 0 to 360.
    static func solarLongitude(_ at: Date) -> Double {
        let lon = (sunLongitude(days(at)) / rad).truncatingRemainder(dividingBy: 360)
        return lon < 0 ? lon + 360 : lon
    }

    static func sunCoords(_ d: Double) -> (ra: Double, dec: Double) {
        let l = sunLongitude(d)
        return (ra(l, 0), dec(l, 0))
    }

    private static func moonCoords(_ d: Double) -> (ra: Double, dec: Double, dist: Double) {
        let m = rad * (134.963 + 13.064993 * d)
        let l = rad * (218.316 + 13.176396 * d) + rad * 6.289 * sin(m), b = rad * 5.128 * sin(rad * (93.272 + 13.22935 * d))
        return (ra(l, b), dec(l, b), 385_001 - 20905 * cos(m))
    }

    private static func horizontal(_ d: Double, _ place: SkyPlace, _ ra: Double, _ dec: Double) -> (altitude: Double, azimuth: Double) {
        let phi = rad * place.lat, h = sidereal(d, place.lon) - ra
        return (asin(sin(phi) * sin(dec) + cos(phi) * cos(dec) * cos(h)), atan2(sin(h), cos(h) * sin(phi) - tan(dec) * cos(phi)))
    }

    /// Where a J2000 equatorial direction stands, as the sun and moon are placed.
    static func horizontal(_ at: Date, _ place: SkyPlace, _ dir: SIMD3<Double>) -> (altitude: Double, azimuth: Double) {
        horizontal(days(at), place, atan2(dir.y, dir.x), asin(dir.z))
    }

    /// The forest's +x is east and +z south.
    private static func direction(_ p: (altitude: Double, azimuth: Double)) -> SIMD3<Double> {
        let c = cos(p.altitude)
        return SIMD3(-sin(p.azimuth) * c, sin(p.altitude), cos(p.azimuth) * c)
    }

    /// How much of the moon is lit, and its phase: 0 new, 0.5 full.
    static func moonlight(_ at: Date) -> (fraction: Double, phase: Double) {
        let d = days(at), s = sunCoords(d), m = moonCoords(d), far = 149_598_000.0
        let phi = acos(sin(s.dec) * sin(m.dec) + cos(s.dec) * cos(m.dec) * cos(s.ra - m.ra))
        let inc = atan2(far * sin(phi), m.dist - far * cos(phi))
        let angle = atan2(cos(s.dec) * sin(s.ra - m.ra), sin(s.dec) * cos(m.dec) - cos(s.dec) * sin(m.dec) * cos(s.ra - m.ra))
        return ((1 + cos(inc)) / 2, 0.5 + 0.5 * inc * (angle < 0 ? -1 : 1) / .pi)
    }

    private static func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let t = min(1, max(0, (x - a) / (b - a)))
        return t * t * (3 - 2 * t)
    }

    private static func mix(_ a: Int, _ b: Int, _ t: Double) -> String {
        func ch(_ s: Int) -> Int { Int((Double(a >> s & 255) * (1 - t) + Double(b >> s & 255) * t).rounded()) }
        return String(format: "#%02x%02x%02x", ch(16), ch(8), ch(0))
    }

    // MARK: The stars and planets

    /// Precession to the date, then the turn of sidereal time and latitude (sky.ts equatorialToWorld).
    private static func starMatrix(_ at: Date, _ place: SkyPlace) -> double3x3 {
        let d = days(at), T = d / 36525, arcsec = rad / 3600
        let zeta = (2306.2181 * T + 0.30188 * T * T) * arcsec, z = (2306.2181 * T + 1.09468 * T * T) * arcsec
        let th = (2004.3109 * T - 0.42665 * T * T) * arcsec
        let (cz, sz, cq, sq, ch, sh) = (cos(zeta), sin(zeta), cos(z), sin(z), cos(th), sin(th))
        let precession = double3x3(rows: [
            SIMD3(cz * ch * cq - sz * sq, -sz * ch * cq - cz * sq, -sh * cq),
            SIMD3(cz * ch * sq + sz * cq, -sz * ch * sq + cz * cq, -sh * sq),
            SIMD3(cz * sh, -sz * sh, ch),
        ])
        let phi = rad * place.lat, theta = sidereal(d, place.lon)
        let (ct, st, cp, sp) = (cos(theta), sin(theta), cos(phi), sin(phi))
        return double3x3(rows: [SIMD3(-st, ct, 0), SIMD3(cp * ct, cp * st, sp), SIMD3(sp * ct, sp * st, -cp)]) * precession
    }

    /// The unit vector for a J2000 right ascension and declination, degrees.
    static func equatorial(_ ra: Double, _ dec: Double) -> SIMD3<Double> {
        SIMD3(cos(dec * rad) * cos(ra * rad), cos(dec * rad) * sin(ra * rad), sin(dec * rad))
    }

    /// Mercury, Venus, Mars, Jupiter and Saturn: the J2000 equatorial way to each, and its magnitude.
    static func planets(_ at: Date) -> [(dir: SIMD3<Double>, mag: Double)] {
        let T = (at.timeIntervalSince1970 / 86400 + 2_440_587.5 - 2_451_545) / 36525
        let earth = heliocentric(earthElements, T), R = simd_length(earth), tilt = 23.43928 * rad
        return planetElements.map { p in
            let h = heliocentric(p.elements, T), g = h - earth, r = simd_length(h), delta = simd_length(g)
            let dir = SIMD3(g.x, g.y * cos(tilt) - g.z * sin(tilt), g.y * sin(tilt) + g.z * cos(tilt)) / delta
            let phase = acos(max(-1, min(1, (r * r + delta * delta - R * R) / (2 * r * delta)))) / rad
            return (dir, p.mag.reversed().reduce(0) { $0 * phase + $1 } + 5 * log10(r * delta))
        }
    }

    /// a (AU), e, inclination, mean longitude, longitudes of perihelion and node (degrees), each
    /// with its rate a Julian century.
    private static let earthElements = [1.00000261, 0.00000562, 0.01671123, -0.00004392, -0.00001531, -0.01294668, 100.46457166, 35999.37244981, 102.93768193, 0.32327364, 0, 0]
    /// With the magnitude's polynomial in the phase angle, degrees.
    private static let planetElements: [(elements: [Double], mag: [Double])] = [
        ([0.38709927, 0.00000037, 0.20563593, 0.00001906, 7.00497902, -0.00594749, 252.2503235, 149472.67411175, 77.45779628, 0.16047689, 48.33076593, -0.12534081],
         [-0.613, 6.328e-2, -1.6336e-3, 3.3644e-5, -3.4265e-7, 1.6893e-9, -3.0334e-12]),
        ([0.72333566, 0.0000039, 0.00677672, -0.00004107, 3.39467605, -0.0007889, 181.9790995, 58517.81538729, 131.60246718, 0.00268329, 76.67984255, -0.27769418],
         [-4.384, -1.044e-3, 3.687e-4, -2.814e-6, 8.938e-9]),
        ([1.52371034, 0.00001847, 0.0933941, 0.00007882, 1.84969142, -0.00813131, -4.55343205, 19140.30268499, -23.94362959, 0.44441088, 49.55953891, -0.29257343],
         [-1.601, 2.267e-2, -1.302e-4]),
        ([5.202887, -0.00011607, 0.04838624, -0.00013253, 1.30439695, -0.00183714, 34.39644051, 3034.74612775, 14.72847983, 0.21252668, 100.47390909, 0.20469106],
         [-9.395, -3.7e-4, 6.16e-4]),
        ([9.53667594, -0.0012506, 0.05386179, -0.00050991, 2.48599187, 0.00193609, 49.95424423, 1222.49362201, 92.59887831, -0.41897216, 113.66242448, -0.28867794],
         [-8.914]),
    ]

    /// AU from the sun, in the J2000 ecliptic.
    private static func heliocentric(_ el: [Double], _ T: Double) -> SIMD3<Double> {
        func at(_ i: Int) -> Double { el[i * 2] + el[i * 2 + 1] * T }
        let a = at(0), e = at(1), I = at(2) * rad, node = at(5) * rad, w = at(4) * rad - node
        let M = remainder(at(3) - at(4), 360) * rad
        var E = M + e * sin(M)
        for _ in 0..<6 { E -= (E - e * sin(E) - M) / (1 - e * cos(E)) }
        let x = a * (cos(E) - e), y = a * (1 - e * e).squareRoot() * sin(E)
        let (cw, sw, cO, sO, cI, sI) = (cos(w), sin(w), cos(node), sin(node), cos(I), sin(I))
        return SIMD3((cw * cO - sw * sO * cI) * x + (-sw * cO - cw * sO * cI) * y,
                     (cw * sO + sw * cO * cI) * x + (-sw * sO + cw * cO * cI) * y, sw * sI * x + cw * sI * y)
    }
}

extension ForestExport {
    /// The sky at any moment, from the stars the export has.
    public func sky(at: Date, from place: SkyPlace) -> SkyLook {
        let m = SkyMoment(at, place)
        func world(_ v: SIMD3<Double>) -> SIMD3<Float> { SIMD3<Float>(m.stars * v) }
        var light = SIMD3<Float>(m.lightDir)
        // The sun lights the forest until it is 4 degrees down. Its light stays level with the
        // ground then, or the shadows would swing up from below.
        light.y = max(light.y, 0.01)
        let turn = simd_float3x3(SIMD3<Float>(m.stars.columns.0), SIMD3<Float>(m.stars.columns.1), SIMD3<Float>(m.stars.columns.2))
        return SkyLook(
            lightDir: simd_normalize(light), lightColor: Self.hexColor(m.lightColor), lightIntensity: Float(m.lightIntensity),
            lightCasts: m.light != .stars, sunDir: SIMD3<Float>(m.sunDir), moonDir: SIMD3<Float>(m.moonDir),
            moonFraction: Float(m.moonFraction), daylight: Float(m.daylight), warmth: Float(m.warmth),
            stars: fixedStars.map { SIMD4(turn * SIMD3($0.x, $0.y, $0.z), $0.w) }
                + (starColors.count > fixedStars.count ? SkyMoment.planets(at).map { SIMD4(world($0.dir), Float($0.mag)) } : []),
            solarLon: Float(m.solarLon), radiants: showers.map { world(SkyMoment.equatorial($0.ra, $0.dec)) }, morning: m.morning, evening: m.evening)
    }
}
