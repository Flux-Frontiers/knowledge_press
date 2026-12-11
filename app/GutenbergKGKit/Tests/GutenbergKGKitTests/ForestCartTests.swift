// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.

#if os(macOS)
    import Foundation
    import GameController
    import Testing
    import simd

    @testable import GutenbergKGKit
    @testable import NativeForest

    struct ForestCartTests {
        /// The books ride where the game has them. web/tests/cartLoad.test.mjs works out the fixture.
        @Test func loadIsTheGames() throws {
            let url = try #require(Bundle.module.url(forResource: "forest_cart", withExtension: "json", subdirectory: "Fixtures"))
            let cases = try JSONDecoder().decode([[Double]].self, from: Data(contentsOf: url))
            #expect(cases.count == CartBook.capacity)
            for (k, c) in cases.enumerated() {
                let b = CartBook(k, slug: "book-\(k)")
                let got = [b.at.x, b.at.y, b.at.z, b.size.x, b.size.y, b.size.z, b.yaw, b.lean]
                #expect(zip(got, c).allSatisfy { abs($0 - $1) < 2e-6 }, "book \(k)")
            }
            // From the front, by the lantern.
            #expect(CartBook(0, slug: "a").at.z > 0.5 && CartBook(76, slug: "a").at.z < -0.6)
        }

        /// Every face looks out of its box, the way its corners turn.
        @Test func booksFaceOut() {
            let book = CartBook(200, slug: "emma"), m = book.mesh
            #expect(m.pos.count == 36)
            for i in stride(from: 0, to: 36, by: 3) {
                let n = simd_normalize(simd_cross(m.pos[i + 1] - m.pos[i], m.pos[i + 2] - m.pos[i]))
                #expect(simd_distance(n, m.normal[i]) < 1e-3 && simd_dot(n, m.pos[i] - SIMD3<Float>(book.at)) > 0)
            }
        }

        /// A game controller drives as it does in the game (input.ts pollGamepad).
        @Test @MainActor func controllerDrives() throws {
            let pad = try #require(GCController.withExtendedGamepad().extendedGamepad)
            #expect(!CartInput().adding(pad).isActive)
            // A stick at rest is never quite at zero.
            pad.leftThumbstick.setValueForXAxis(0.1, yAxis: -0.1)
            #expect(!CartInput().adding(pad).isActive)
            // Forward and to the right; looking left and up.
            pad.leftThumbstick.setValueForXAxis(0.3, yAxis: 0.4)
            pad.rightThumbstick.setValueForXAxis(-1, yAxis: 0)
            var got = CartInput().adding(pad)
            let m: Float = (0.5 - 0.15) / 0.85
            #expect(abs(got.throttle - 0.8 * m) < 1e-5 && abs(got.steer + 0.6 * m) < 1e-5 && abs(got.look - 1) < 1e-5 && got.pitch == 0)
            #expect(!got.brake && !got.boost)
            pad.rightThumbstick.setValueForXAxis(0, yAxis: 1)
            pad.leftTrigger.setValue(1)
            pad.rightTrigger.setValue(0.5)
            got = CartInput(throttle: 1).adding(pad)
            #expect(got.throttle == 1 && abs(got.pitch - 1) < 1e-5 && got.brake && got.boost)
            pad.leftThumbstick.setValueForXAxis(0, yAxis: 0)
            pad.dpad.setValueForXAxis(-1, yAxis: 0)
            #expect(CartInput().adding(pad).steer == 1)
        }

        /// Past the farthest grove, whichever way the reader looks and wherever the cart stands.
        @Test func fireworksGoUpPastTheGroves() {
            var camera = FlyCamera()
            let guns = Battery.all(world: 276)
            for at in [SIMD3<Float>(0, 2, 0), SIMD3(250, 2, 0), SIMD3(-120, 2, 180), SIMD3(0, 2, -320)] {
                for yaw: Float in [0, 1, 2.5, 4] {
                    (camera.position, camera.yaw, camera.pitch) = (at, yaw, yaw == 1 ? -1.4 : 0)
                    let level = SIMD3(-sinf(yaw), 0, -cosf(yaw))
                    let all = Fireworks.volley(5, from: camera, guns: guns, show: true)
                    #expect(all.count == 5 * (Fireworks.sparks + 1) && all.filter { $0.way.w > 0 }.count == 5)
                    for s in all {
                        if s.way.w > 0 {
                            // Out of a tube.
                            #expect(guns.contains { simd_distance($0.at, SIMD2(s.from.x, s.from.z)) < 1 } && s.from.y > 0.9 && s.from.y < 1.1)
                            continue
                        }
                        let d = SIMD3(s.from.x, s.from.y, s.from.z) - at
                        // From outside the circle, the far side's edge is the one that counts.
                        #expect(hypotf(s.from.x, s.from.z) > 289 || simd_length(at) > 290)
                        #expect(simd_dot(d, level) > 180 && d.y > 0.25 * hypotf(d.x, d.z))
                    }
                }
            }
        }

        /// The shows are the game's (fireworks.ts).
        @Test func newYearsEve() throws {
            struct Fixture: Decodable {
                struct Case: Decodable { let now: [Int], last: [Int]?, dark: Bool, show: String? }
                struct Volley: Decodable { let at: Double, shells: Int }
                struct Drop: Decodable {
                    struct Lead: Decodable { let now: [Int], lead: Double }
                    struct Sign: Decodable { let now: [Int], year: Int?, time: Float? }
                    let lit, shell: Double, digits: [[[SIMD2<Float>]]]
                    /// Seconds, how far down, the first and last digits' light, and the height watched between 50 and 10 m.
                    let times: [[Float?]], leads: [Lead], signs: [Sign]
                    struct Lights: Decodable { let now: [Int], up: Bool, time: Float? }
                    let bulbs: [[Float?]], lights: [Lights], trees: [[Int]]
                }
                let cases: [Case], short: [Volley], full: [Volley], drop: Drop
                /// x, z and yaw, for a forest 280 m in radius.
                let batteries: [[Float]]
            }
            let url = try #require(Bundle.module.url(forResource: "forest_new_year", withExtension: "json", subdirectory: "Fixtures"))
            let game = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
            let calendar = Calendar(identifier: .gregorian)
            func at(_ t: [Int]) -> Date { calendar.date(from: DateComponents(year: t[0], month: t[1], day: t[2], hour: t[3], minute: t[4], second: t.count > 5 ? t[5] : 0))! }
            for c in game.cases {
                #expect(NewYear.due(at(c.now), last: c.last.map(at), dark: c.dark, calendar: calendar).map { "\($0)" } == c.show, "\(c)")
            }
            // The app's link, as web/tests/fireworks.test.mjs has it.
            let linked = [[2026, 12, 8, 12, 0], [2026, 12, 31, 23, 0], [2027, 1, 1, 1, 0], [2027, 1, 1, 2, 0]].map { NewYear.linked(at($0), calendar: calendar) }
            #expect(linked == [.short, .short, .full, .short])
            let guns = Battery.all(world: 280)
            #expect(guns.count == game.batteries.count && zip(guns, game.batteries).allSatisfy { simd_distance(SIMD3($0.at, $0.yaw), SIMD3($1[0], $1[1], $1[2])) < 1e-3 })
            for (show, volleys) in [(NewYear.Show.short, game.short), (.full, game.full)] {
                #expect(show.volleys.count == volleys.count && zip(show.volleys, volleys).allSatisfy { abs($0.at - $1.at) < 1e-6 && $0.shells == $1.shells })
            }
            // The drop (newYearDrop.ts).
            let drop = game.drop
            #expect(NewYear.lit == drop.lit && NewYear.shell == drop.shell && YearSign.digits == drop.digits)
            for c in drop.leads { #expect(NewYear.dropLead(at(c.now), calendar: calendar) == c.lead, "\(c)") }
            for c in drop.signs {
                #expect(YearSign.year(at(c.now), calendar: calendar) == c.year, "\(c)")
                let time = YearSign.time(at(c.now), show: nil, calendar: calendar)
                #expect((time.isFinite ? time : nil) == c.time, "\(c)")
            }
            for c in drop.lights {
                let time = YearSign.Lighting.time(at(c.now), played: nil, calendar: calendar)
                #expect(YearSign.lightsUp(at(c.now), calendar: calendar) == c.up && (time.isFinite ? time : nil) == c.time, "\(c)")
                #expect(ForestSeason.holidays(at(c.now), calendar: calendar) == c.up, "\(c)")
            }
            #expect([ForestLights.on(100..<110, height: 7), ForestLights.on(5..<1005, height: 7)] == drop.trees)
            for row in drop.bulbs {
                let t = row[0]!, ups: [Float] = [0, 0.5, 1]
                let ours: [Float?] = ups.map { YearSign.bulb(t, up: $0) } + ups.map { YearSign.Lighting.bulb(t, up: $0) } + [YearSign.Lighting.sunburst(t), YearSign.Lighting.gaze(foot: 20, top: 60, t)]
                #expect(zip(ours, row.dropFirst()).allSatisfy { $0 == nil ? $1 == nil : $1.map { [a = $0!] b in abs(a - b) < 1e-3 } == true }, "\(row)")
            }
            for row in drop.times {
                let t = row[0]!, gaze = YearSign.gaze(top: 50, sign: 10, t)
                #expect(abs(YearSign.dropped(t) - row[1]!) < 1e-3 && abs(YearSign.light(t, digit: 0) - row[2]!) < 1e-3 && abs(YearSign.light(t, digit: 3) - row[3]!) < 1e-3, "\(row)")
                #expect(gaze == nil ? row[4] == nil : row[4].map { abs($0 - gaze!) < 1e-3 } == true, "\(row)")
            }
            #expect(YearSign.shown(at([2026, 6, 1, 12, 0]), tried: true, calendar: calendar) == 2027 && YearSign.shown(at([2027, 1, 2, 0, 0]), tried: false, calendar: calendar) == nil)
        }

        /// The fence is the game's (fenceParts.ts).
        @Test func fence() throws {
            struct Fixture: Decodable { let panels: Int, width: Float, middle: Float, parts: [Fence.Part] }
            let url = try #require(Bundle.module.url(forResource: "forest_fence", withExtension: "json", subdirectory: "Fixtures"))
            let game = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url)), ring = Fence.ring(world: 286)
            #expect(ring.panels == game.panels && abs(ring.width - game.width) < 1e-3 && abs(ring.middle - game.middle) < 1e-3)
            #expect(Fence.parts.count == game.parts.count)
            for (a, b) in zip(Fence.parts, game.parts) {
                #expect(a.color == b.color && abs(a.depth - b.depth) < 1e-3 && a.shape.count == b.shape.count
                    && zip(a.shape, b.shape).allSatisfy { simd_distance($0, $1) < 1e-3 })
            }
        }
    }
#endif
