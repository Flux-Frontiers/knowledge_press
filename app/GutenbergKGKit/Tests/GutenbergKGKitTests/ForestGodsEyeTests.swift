// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.

#if os(macOS)
    import Testing
    import simd

    @testable import NativeForest

    struct ForestGodsEyeTests {
        private let spot = SIMD2<Float>(0.6, -0.4)

        private func eye() -> GodsEye { GodsEye(world: 280, grove: 27, from: FlyCamera()) }

        @Test func zoomHoldsTheGroundUnderThePointer() throws {
            var eye = eye()
            #expect(eye.height == eye.highest)
            let before = try #require(eye.ground(spot))
            eye.zoom(0.6, at: spot)
            #expect(try simd_distance(before, #require(eye.ground(spot))) < 0.05)
            // Screen and ray are each other's inverse.
            let shown = try #require(eye.pose.screen(SIMD3(before.x, 0, before.y)))
            #expect(simd_distance(shown, spot) < 1e-3)
            for _ in 0..<40 { eye.zoom(0.8, at: spot) }
            #expect(eye.height == eye.lowest)
            for _ in 0..<40 { eye.zoom(1.3, at: spot) }
            #expect(eye.height == eye.highest && simd_length(eye.center) < 1e-3)
        }

        @Test func panTakesTheGroundAlong() throws {
            var eye = eye()
            eye.zoom(0.5, at: .zero)
            let before = try #require(eye.ground(.zero))
            eye.pan(from: .zero, to: SIMD2(0.2, 0.1))
            #expect(try simd_distance(before, #require(eye.ground(SIMD2(0.2, 0.1)))) < 0.05)
        }

        @Test func diveLandsOnTheCartsCamera() {
            var camera = eye().pose, to = FlyCamera()
            to.position = SIMD3(5, 2.5, 9)
            var dive = GodsEye.Dive(from: eye(), camera), frames = 0
            while dive.carry(&camera, to: to, dt: 1 / 60) { frames += 1 }
            #expect(camera.position == to.position && camera.yaw == to.yaw && (140...146).contains(frames))
        }

        /// The whole table is in the picture, north up, in a wide window and a narrow one.
        @Test func wheelViewShowsTheTable() throws {
            let table = SIMD3<Float>(-6.9, 0.95, 1.7)
            for aspect: Float in [0.6, 1.6, 2.4] {
                let camera = FlyCamera.wheel(table, aspect: aspect)
                for i in 0..<12 {
                    let a = Float(i) * .pi / 6, p = try #require(camera.screen(table + SIMD3(sinf(a), 0, -cosf(a)) * 0.82))
                    #expect(abs(p.x) < aspect && abs(p.y) < 1)
                }
                #expect(try #require(camera.screen(table - SIMD3(0, 0, 0.82))).y > 0.3)
            }
        }

        /// From the Wheel to a far cart the flight goes over the trees.
        @Test func diveFromTheWheelClearsTheTrees() {
            let table = SIMD3<Float>(-6.9, 0.95, 1.7)
            var camera = FlyCamera.wheel(table, aspect: 1.6), to = FlyCamera(), top: Float = 0
            to.position = SIMD3(150, 2.5, 90)
            var dive = GodsEye.Dive(from: camera, look: table, arc: 0.3)
            while dive.carry(&camera, to: to, dt: 1 / 60) { top = max(top, camera.position.y) }
            #expect(camera.position == to.position && top > 40)
        }

        @Test func startCircleKeepsTheRedwoodInTheMiddle() throws {
            for seconds: Float in [0, 50, 150] {
                let camera = FlyCamera.circling(seconds, light: SIMD3(-0.9, 0.1, 0.4), redwood: 63)
                #expect(abs(simd_length(SIMD2(camera.position.x, camera.position.z)) - 62) < 1e-3)
                let top = try #require(camera.screen(SIMD3(0, 63, 0)))
                #expect(abs(top.x) < 1e-3 && top.y > 0.8 && top.y < 1)
            }
            // It sets off with the light behind it.
            let first = FlyCamera.circling(0, light: SIMD3(-0.9, 0.1, 0.4), redwood: 63)
            #expect(simd_dot(first.forward, SIMD3(-0.9, 0.1, 0.4)) < -0.7)
        }
    }
#endif
