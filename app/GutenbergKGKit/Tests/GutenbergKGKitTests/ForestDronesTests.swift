// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.

#if os(macOS)
    import AVFoundation
    import Accelerate
    import Testing
    import simd

    @testable import NativeForest

    /// The drone show against the web's (web/tests/droneCast.test.mjs writes the fixture).
    struct ForestDronesTests {
        private struct Fixture: Decodable {
            struct Frame: Decodable { let t: Float, still: Bool, cam, look: SIMD3<Float>, places, colors: [Float] }
            let count: Int, end: Float, every: Int, frames: [Frame]
        }

        @Test func theShowIsTheWebs() throws {
            let url = try #require(Bundle.module.url(forResource: "forest_drones", withExtension: "json", subdirectory: "Fixtures"))
            let f = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url)), show = try DroneShow()
            #expect(show.count == f.count && DroneShow.Cue.end == f.end)
            for want in f.frames {
                let shot = DroneShow.shot(want.t, still: want.still)
                #expect(simd_distance(shot.cam, want.cam) < 1e-3 && simd_distance(shot.look, want.look) < 1e-3, "\(want.t)")
                for (n, i) in stride(from: 0, to: show.count, by: f.every).enumerated() {
                    func three(_ x: [Float]) -> SIMD3<Float> { SIMD3(x[n * 3], x[n * 3 + 1], x[n * 3 + 2]) }
                    let l = show.light(i, at: want.t, still: want.still)
                    #expect(simd_distance(l.at, three(want.places)) < 2e-3, "drone \(i) at \(want.t)")
                    #expect(simd_distance(l.color, three(want.colors)) < 2e-3, "drone \(i)'s color at \(want.t)")
                }
            }
        }

        private struct Samples: Decodable { let length, every: Int, left, right: [Float] }

        /// The sound is the web's (web/tests/showScore.test.mjs writes the samples), and it plays in stereo,
        /// in step with the show, and stops with it.
        @Test func theScoreIsTheWebsAndFollowsTheShow() throws {
            let url = try #require(Bundle.module.url(forResource: "forest_drone_score", withExtension: "json", subdirectory: "Fixtures"))
            let f = try JSONDecoder().decode(Samples.self, from: Data(contentsOf: url)), score = DroneScore()
            #expect(score.left.count == f.length && score.right.count == f.length)
            for (x, want) in [(score.left, f.left), (score.right, f.right)] {
                let off = want.indices.map { abs(x[$0 * f.every] - want[$0]) }
                #expect(off.max()! < 1e-3, "worst at \(Double(off.firstIndex(of: off.max()!)! * f.every) / DroneScore.rate) s")
            }

            let none = FileManager.default.temporaryDirectory.appendingPathComponent("no-sounds-\(UUID())")
            let out = try #require(AVAudioFormat(standardFormatWithSampleRate: DroneScore.rate, channels: 2))
            let player = try ForestSounds.Player(dir: none, offline: out), whole = ForestSounds.Player.buffer(score)
            let buffer = try #require(AVAudioPCMBuffer(pcmFormat: out, frameCapacity: 1600))
            /// Plays on from a time in the show, or with it stopped; the last second's two sides.
            func run(from: Double?, _ seconds: Int, volume: Float) throws -> [[Float]] {
                var heard: [[Float]] = [[], []]
                for i in 0..<seconds * 20 {
                    player.step(ForestSounds.Scene(volume: volume), dt: 0.05)
                    player.drones(whole, at: from.map { $0 + Double(i) * 0.05 }, dt: 0.05)
                    #expect(try player.engine.renderOffline(1600, to: buffer) == .success)
                    guard i >= (seconds - 1) * 20 else { continue }
                    for side in 0..<2 { heard[side] += UnsafeBufferPointer(start: buffer.floatChannelData![side], count: 1600) }
                }
                return heard
            }
            /// How well what was heard matches the score ending at a time, at the best lag within 0.12 s: the
            /// lag in seconds, the gain there, and the share of the power it accounts for.
            func match(_ heard: [Float], _ x: [Float], ending: Double) -> (lag: Double, gain: Float, share: Float) {
                let start = Int((ending - 1) * DroneScore.rate), n = heard.count
                var best = (lag: 0.0, gain: Float(0), share: Float(-1))
                for lag in -3840...3840 {
                    let k = start + lag
                    var xy: Float = 0, xx: Float = 0, yy: Float = 0
                    x.withUnsafeBufferPointer {
                        vDSP_dotpr(heard, 1, $0.baseAddress! + k, 1, &xy, vDSP_Length(n))
                        vDSP_dotpr($0.baseAddress! + k, 1, $0.baseAddress! + k, 1, &xx, vDSP_Length(n))
                    }
                    vDSP_dotpr(heard, 1, heard, 1, &yy, vDSP_Length(n))
                    let share = xy * abs(xy) / max(1e-12, xx * yy)
                    if share > best.share { best = (Double(lag) / DroneScore.rate, xy / xx, share) }
                }
                return best
            }
            // The flame at the quiet setting (0.25, squared), then a jump to the book: it starts again there.
            for (from, volume) in [(54.0, Float(0.0625)), (37, 0.0625), (21, 1)] {
                let heard = try run(from: from, 6, volume: volume)
                for (side, x) in [score.left, score.right].enumerated() {
                    let m = match(heard[side], x, ending: from + 6)
                    #expect(m.share > 0.98 && abs(m.lag) < 0.1, "from \(from) s: \(m)")
                    #expect(abs(m.gain - min(1, 5 * volume)) < 0.02, "from \(from) s: \(m)")
                }
            }
            #expect(try run(from: nil, 2, volume: 1).joined().allSatisfy { abs($0) < 1e-4 })
        }
    }
#endif
