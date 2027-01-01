// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The drone show's sound, made from nothing, no files (showScore.ts, which says what each part is and
// why it is in E flat). The same samples as the web's: every draw of chance comes in the web's order,
// so change the two together. web/tests/showScore.test.mjs writes the samples the tests must match.
// ForestSounds plays it.

import Foundation

struct DroneScore {
    static let rate = 32000.0

    private(set) var left: [Float], right: [Float]
    private var seed: UInt32 = 1964

    private typealias Cue = DroneShow.Cue

    /// Seconds into the show at which each leaf starts to turn, and between two letters signed (swarmScript.ts).
    private static let leafStarts = [36.0, 39.5, 43], letterEvery = 0.5

    /// The chord under each part, from when: MIDI notes, and how loud.
    private static let chords: [(at: Double, notes: [Double], loud: Double)] = [
        (Double(Cue.lift), [39, 46, 53, 58], 0.55),
        (Double(Cue.muster), [36, 48, 55, 63], 0.7),
        (Double(Cue.stand) - 1, [39, 46, 55, 58, 63, 67], 1),
        (Double(Cue.gather), [44, 51, 60, 63], 0.9),
        (leafStarts[0], [36, 48, 55, 58, 63], 0.6),
        (leafStarts[1], [44, 51, 60, 67], 0.6),
        (leafStarts[2], [41, 53, 60, 63, 68], 0.65),
        (Double(Cue.ignite) - 1, [46, 53, 58, 63, 65], 0.95),
        (Double(Cue.burn) - 1.5, [39, 46, 55, 58, 63, 67, 70], 1.1),
        (Double(Cue.sign) + 5 * letterEvery, [44, 51, 56, 60, 63], 0.95),
        (Double(Cue.sign) + 5 * letterEvery + 3.6, [39, 46, 55, 58, 63, 67], 1),
        (Double(Cue.fall) + 2, [39, 46, 58, 63], 0.6),
        (Double(Cue.unsign) + 0.6, [], 0),
    ]

    /// G, B flat, E flat, a tick for the apostrophe, C and A flat.
    private static let signature: [Double?] = [67, 70, 75, nil, 72, 68]

    /// When the drones cross between formations, and how hard they work.
    private static let flights: [(from: Double, to: Double, loud: Double)] = [
        (Double(Cue.lift), Double(Cue.muster), 1),
        (Double(Cue.muster), Double(Cue.stand), 0.8),
        (Double(Cue.gather), Double(Cue.read), 0.85),
        (Double(Cue.kindle), Double(Cue.burn), 0.75),
    ]

    private static func hz(_ midi: Double) -> Double { 440 * pow(2, (midi - 69) / 12) }
    private static func smooth(_ u: Double) -> Double { let v = min(1, max(0, u)); return v * v * (3 - 2 * v) }

    private mutating func rand() -> Double {
        seed = seed &+ 0x6d2b_79f5
        var t = (seed ^ (seed >> 15)) &* (1 | seed)
        t = (t &+ ((t ^ (t >> 7)) &* (61 | t))) ^ t
        return Double(t ^ (t >> 14)) / 4_294_967_296
    }

    private mutating func noise() -> Double { rand() * 2 - 1 }

    /// Adds a sound: `wave` gives its value at seconds since it began. `pan` is -1 left to 1 right.
    private mutating func add(_ at: Double, _ long: Double, _ pan: Double, _ wave: (inout Self, Double) -> Double) {
        let from = max(0, Int((at * Self.rate).rounded())), to = min(left.count, Int(((at + long) * Self.rate).rounded()))
        let l = cos((pan + 1) * .pi / 4), r = sin((pan + 1) * .pi / 4)
        for i in from..<to {
            let v = wave(&self, Double(i - from) / Self.rate)
            left[i] = Float(Double(left[i]) + v * l)
            right[i] = Float(Double(right[i]) + v * r)
        }
    }

    /// A struck bell: partials a bell has, the higher the sooner gone.
    private mutating func bell(_ at: Double, _ midi: Double, _ gain: Double, _ long: Double, _ pan: Double) {
        let w = 2 * .pi * Self.hz(midi)
        add(at, long, pan) { _, t in
            var v = sin(w * t) * exp(-4.5 * t / long)
            v += 0.4 * sin(2.003 * w * t) * exp(-8 * t / long)
            v += 0.16 * sin(3.01 * w * t) * exp(-14 * t / long)
            v += 0.07 * sin(5.4 * w * t) * exp(-28 * t / long)
            return gain * min(1, t * 300) * Self.smooth((long - t) * 4) * v
        }
    }

    /// Noise through a band that opens to its loudest and closes again.
    private mutating func rush(_ at: Double, _ long: Double, _ gain: Double, _ low: Double, _ high: Double, _ peak: Double) {
        var a = 0.0, b = 0.0
        add(at, long, 0) { s, t in
            let u = t / long, up = u < peak ? Self.smooth(u / peak) : Self.smooth((1 - u) / (1 - peak))
            let k = low + (high - low) * up
            a += (s.noise() - a) * k
            b += (a - b) * k * 0.3
            return gain * up * (a - b)
        }
    }

    /// Makes the whole show's sound. It takes a while: keep it off the main thread.
    init() {
        let n = Int((Double(Cue.end) * Self.rate).rounded(.up))
        left = [Float](repeating: 0, count: n)
        right = left
        addChords()
        // They wake in a ring that runs outward.
        for (i, midi) in [63.0, 65, 67, 70, 72, 75, 77, 79, 82, 84, 87].enumerated() {
            bell(Double(Cue.wake) + 0.18 * Double(i), midi + 12, 0.028, 1.6, i % 2 == 1 ? 0.6 : -0.6)
        }
        addSwarm()
        addGutenberg()
        addLeaves()
        addFire()
        addSignature()
        finish()
    }

    /// Each note two voices a hair apart, one to a side, swelling in and out over the next.
    private mutating func addChords() {
        for (k, chord) in Self.chords.enumerated() {
            let next = k + 1 < Self.chords.count ? Self.chords[k + 1].at : Double(Cue.end), long = next - chord.at + 2.4
            for (j, midi) in chord.notes.enumerated() {
                let gain = 0.05 * chord.loud / (1 + 0.035 * max(0, midi - 50)), j = Double(j)
                for side in [-1.0, 1] {
                    let w = 2 * .pi * Self.hz(midi) * (1 + side * 0.0013), slow = 2 * .pi * (0.21 + 0.05 * j)
                    add(chord.at, long, side * 0.7) { _, t in
                        let swell = Self.smooth(t / 1.8) * Self.smooth((long - t) / 2.4) * (0.85 + 0.15 * sin(slow * t + j))
                        return gain * swell * (sin(w * t) + 0.35 * sin(2 * w * t) + 0.14 * sin(3 * w * t) + 0.05 * sin(4 * w * t))
                    }
                }
            }
        }
    }

    /// Many small rotors, each a little off the rest, that work harder as they fly.
    private mutating func addSwarm() {
        for v in 0..<12 {
            let off = 1 + (rand() - 0.5) * 0.05, wander = 0.4 + rand() * 0.9, phase = rand() * 6.28
            for (from, to, loud) in Self.flights {
                let long = to - from + 1
                var turn = phase
                add(from, long, Double(v) / 11 * 1.6 - 0.8) { _, t in
                    let work = pow(max(0, sin(.pi * min(1, t / long))), 1.5)
                    turn += 2 * .pi * 155.6 * off * (0.8 + 0.42 * work + 0.012 * sin(wander * 6.28 * t + phase)) / Self.rate
                    return 0.015 * loud * work * (sin(turn) + 0.5 * sin(2 * turn) + 0.3 * sin(3 * turn + phase))
                }
            }
        }
    }

    /// A gong each time the light runs down him, then his type rings as it flares, and the air rushes out of it.
    private mutating func addGutenberg() {
        let gather = Double(Cue.gather)
        var t = Double(Cue.stand) + 0.5
        while t < gather - 1 {
            bell(t, 39, 0.15, 5, 0)
            bell(t, 46, 0.05, 4, 0.2)
            t += 1.35 / 0.42
        }
        for (ratio, gain) in [(1.0, 0.06), (2.76, 0.045), (5.4, 0.03), (8.9, 0.015)] {
            let w = 2 * .pi * Self.hz(75) * ratio
            add(gather, 3, -0.2) { _, t in gain * min(1, t * 1500) * exp(-t * (1.6 + 0.5 * ratio)) * sin(w * t) }
        }
        rush(gather - 0.4, 4, 0.12, 0.03, 0.25, 0.25)
    }

    /// Paper lifting, sliding over in the air, and lying down; and a broken chord with it.
    private mutating func addLeaves() {
        let over = 3.6
        for (at, notes) in zip(Self.leafStarts, [[60.0, 63, 67, 70, 75], [56, 63, 67, 72, 75], [60, 65, 68, 72, 77]]) {
            var low = 0.0, crinkle = 0.0, soft = 0.0
            add(at + 0.2, over + 0.5, 0) { s, t in
                if s.rand() < 0.004 { crinkle = 0.5 + s.rand() }
                crinkle *= 0.996
                let v = s.noise(), lift = sin(.pi * min(1, t / over))
                low += (v - low) * 0.35
                return (v - low) * 0.085 * lift * lift * (0.45 + crinkle)
            }
            add(at + over, 0.5, -0.5) { s, t in
                soft += (s.noise() - soft) * 0.12
                return 0.35 * soft * min(1, t * 90) * exp(-14 * t)
            }
            for (i, midi) in notes.enumerated() { bell(at + 0.5 + 0.34 * Double(i), midi, 0.05, 2.6, 0.7 - 0.35 * Double(i)) }
        }
    }

    /// It catches, roars up as the flame, and burns on low until the embers fall.
    private mutating func addFire() {
        let ignite = Double(Cue.ignite), fall = Double(Cue.fall)
        rush(ignite, 4.5, 0.2, 0.01, 0.12, 0.55)
        rush(Double(Cue.kindle), 8, 0.24, 0.01, 0.09, 0.5)
        for side in [-0.6, 0.6] {
            var a = 0.0, b = 0.0, snap = 0.0
            add(ignite, fall + 6 - ignite, side) { s, t in
                a += (s.noise() - a) * 0.02
                b += (a - b) * 0.05
                if s.rand() < 7 / Self.rate { snap = 0.4 + s.rand() }
                snap *= 0.985
                let fire = Self.smooth(t / 3) * (1 - Self.smooth((ignite + t - fall) / 6))
                return fire * (1.1 * b * (0.8 + 0.2 * sin(3.1 * t + side)) + 0.035 * snap * s.noise())
            }
        }
    }

    /// The signature, a letter at a time; the embers, fewer and lower; and the initials once more, slowly.
    private mutating func addSignature() {
        for (i, midi) in Self.signature.enumerated() {
            let at = Double(Cue.sign) + Self.letterEvery * Double(i) + 0.15, pan = -0.3 + 0.12 * Double(i)
            guard let midi else {
                bell(at, 99, 0.018, 0.5, 0.1)
                continue
            }
            bell(at, midi, 0.2, 4, pan)
            bell(at, midi + 12, 0.04, 3, pan)
        }
        let scale: [Double] = [87, 84, 82, 79, 77, 75, 72, 70, 67, 65, 63]
        for i in 0..<22 {
            let u = Double(i) / 22, midi = scale[min(10, Int(u * 9 + rand() * 2.5))]
            bell(Double(Cue.fall) + 0.6 + 6.2 * pow(u, 1.2), midi, 0.03 * (1 - 0.6 * u), 1.6, rand() * 1.6 - 0.8)
        }
        for (i, midi) in [67.0, 70, 75].enumerated() { bell(Double(Cue.unsign) - 2.4 + 0.8 * Double(i), midi, 0.1, 4.5, 0) }
    }

    /// The room it sounds in, and an even loudness that never clips.
    private mutating func finish() {
        left = Self.room(left, side: 0)
        right = Self.room(right, side: 1)
        let gain = 0.89 / (left + right).reduce(0) { max($0, abs($1)) }
        for i in left.indices {
            left[i] *= gain
            right[i] *= gain
        }
    }

    /// Schroeder's reverb: combs side by side, dulled as they repeat, then two all-passes.
    private static func room(_ x: [Float], side: Double) -> [Float] {
        var wet = [Float](repeating: 0, count: x.count)
        for ms in [41.1, 47.3, 53.9, 61.7] {
            var line = [Float](repeating: 0, count: Int(((ms + side * 1.3) * rate / 1000).rounded())), dull = 0.0, k = 0
            for i in x.indices {
                let out = Double(line[k])
                dull += (out - dull) * 0.55
                line[k] = Float(Double(x[i]) + dull * 0.84)
                wet[i] = Float(Double(wet[i]) + out * 0.25)
                k = k + 1 == line.count ? 0 : k + 1
            }
        }
        for ms in [5.3, 1.9] {
            var line = [Float](repeating: 0, count: Int((ms * rate / 1000).rounded())), k = 0
            for i in x.indices {
                let out = Double(line[k]), v = Double(wet[i]) + out * 0.6
                line[k] = Float(v)
                wet[i] = Float(out - 0.6 * v)
                k = k + 1 == line.count ? 0 : k + 1
            }
        }
        return x.indices.map { Float((Double(x[$0]) + 0.32 * Double(wet[$0])) * smooth(Double(x.count - $0) / rate)) }
    }
}
