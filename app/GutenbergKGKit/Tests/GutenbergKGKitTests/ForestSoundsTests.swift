// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The native forest's sounds go by the game's rules. web/tests/forestSky.test.mjs works out the
// same fixture with the game.

#if os(macOS)
    import AVFoundation
    import Testing

    @testable import NativeForest

    struct ForestSoundsTests {
        private struct Case: Decodable {
            let season: String
            let daylight, morning, evening, at, lon, hour: Double
            let wind: Bool
            let mix: [String: Double]
            let call: String?
        }

        @Test func mixIsTheGames() throws {
            let url = try #require(Bundle.module.url(forResource: "forest_sounds", withExtension: "json", subdirectory: "Fixtures"))
            let cases = try JSONDecoder().decode([Case].self, from: Data(contentsOf: url))
            #expect(cases.count == 132)
            for c in cases {
                let what = Comment(rawValue: "\(c)")
                #expect(abs(ForestSounds.solarHour(Date(timeIntervalSince1970: c.at), lon: c.lon) - c.hour) < 1e-5, what)
                let s = ForestSounds.Scene(daylight: c.daylight, morning: c.morning, evening: c.evening, season: c.season, wind: c.wind, hour: c.hour)
                for bed in ForestSounds.Bed.allCases where bed != .rain { #expect(abs(s.mix[bed]! - c.mix[bed.rawValue]!) < 1e-5, what) }
                #expect(s.call?.rawValue == c.call, what)
            }
        }

        /// A steady climb, looped, jumps nowhere: not at the loop's own end, nor where the fade is over.
        @Test func loopHasNoSeam() {
            let x = (0..<1000).map { sinf(Float($0) * 0.05) }
            for from in [0, 50, 700] {
                let y = ForestSounds.loop(x, fade: 100, from: from)
                #expect(y.count == 900)
                // The fade's square root is steep at its ends.
                #expect((0..<900).allSatisfy { abs(y[($0 + 1) % 900] - y[$0]) < 0.2 })
            }
        }

        /// The sounds play, rendered by hand, and fade out.
        @Test(.disabled("fails now and then in a full run, passes alone; skipped 2026-12-24"))
        func plays() throws {
            let sounds = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../web/public/sounds").standardized
            let out = try #require(AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2))
            let player = try ForestSounds.Player(dir: sounds, offline: out)
            let buffer = try #require(AVAudioPCMBuffer(pcmFormat: out, frameCapacity: 2205))
            /// Runs on for some seconds; the loudness of the last.
            func run(_ scene: ForestSounds.Scene, _ seconds: Int) throws -> Float {
                var power: Float = 0
                for i in 0..<seconds * 20 {
                    player.step(scene, dt: 0.05)
                    #expect(try player.engine.renderOffline(2205, to: buffer) == .success)
                    let x = buffer.floatChannelData![0]
                    if i >= (seconds - 1) * 20 { power += (0..<2205).reduce(0) { $0 + x[$1] * x[$1] } / 44100 }
                }
                return power.squareRoot()
            }
            var scene = ForestSounds.Scene(volume: 0.5)
            #expect(try run(scene, 12) > 0.01)
            scene.volume = 0
            #expect(try run(scene, 8) < 1e-4 && player.silent)
        }

        /// The Cyberwing's whine is pitched by its rate: the varispeed carries the spool and the Doppler.
        @Test func wingPitchFollowsItsRate() throws {
            let none = FileManager.default.temporaryDirectory.appendingPathComponent("no-sounds-\(UUID())")
            let out = try #require(AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2))
            /// The whine's strength at f Hz (Goertzel), the craft held at a rate for 2 s, then heard
            /// for 2.5: the whine and its twin, 0.4 Hz apart, cancel once in that time.
            func strength(rate: Float, at f: Float) throws -> Float {
                let player = try ForestSounds.Player(dir: none, offline: out)
                let buffer = try #require(AVAudioPCMBuffer(pcmFormat: out, frameCapacity: 2205))
                var x: [Float] = []
                for i in 0..<90 {
                    player.step(ForestSounds.Scene(volume: 1), dt: 0.05)
                    player.wing((1, rate, 20000), dt: 0.05)
                    #expect(try player.engine.renderOffline(2205, to: buffer) == .success)
                    if i >= 40 { x += UnsafeBufferPointer(start: buffer.floatChannelData![0], count: 2205) }
                }
                let w = 2 * cosf(2 * .pi * f / 44100)
                var (a, b): (Float, Float) = (0, 0)
                for v in x { (a, b) = (v + w * a - b, a) }
                return (a * a + b * b - w * a * b).squareRoot() / Float(x.count)
            }
            #expect(try strength(rate: 1, at: 740) > 5 * strength(rate: 1, at: 925))
            #expect(try strength(rate: 1.25, at: 925) > 5 * strength(rate: 1.25, at: 740))
        }
    }
#endif
