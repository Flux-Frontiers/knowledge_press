import NativeForest
import XCTest
import simd

final class FlightTests: XCTestCase {
    private func shot(_ at: [SIMD3<Float>], _ change: (inout Shot) -> Void = { _ in }) -> Shot {
        var s = Shot()
        s.points = at.map { Shot.Point(at: $0) }
        change(&s)
        return s
    }
    private let bend: [SIMD3<Float>] = [[0, 2, 0], [40, 10, 5], [60, 4, 60], [10, 30, 90]]

    func testPassesThroughEveryPoint() throws {
        let f = try XCTUnwrap(Flight(shot(bend)))
        for (p, t) in zip(bend, f.passes) { XCTAssertLessThan(simd_distance(f.pose(t).position, p), 0.05) }
        XCTAssertEqual(f.passes.first!, 0, accuracy: 1e-3)
        XCTAssertEqual(f.passes.last!, 12, accuracy: 1e-3)
    }

    func testKeepsAnEvenSpeed() throws {
        let f = try XCTUnwrap(Flight(shot(bend) { $0.ease = 0 }))
        let steps = (0..<600).map { simd_distance(f.pose(Float($0) / 50).position, f.pose(Float($0 + 1) / 50).position) }
        let even = f.length / 600
        for s in steps { XCTAssertEqual(s, even, accuracy: even * 0.03) }
    }

    func testStartsAndStopsGently() throws {
        let f = try XCTUnwrap(Flight(shot(bend)))
        func speed(_ t: Float) -> Float { simd_distance(f.pose(t).position, f.pose(t + 0.02).position) / 0.02 }
        XCTAssertLessThan(speed(0), speed(6) * 0.05)
        XCTAssertLessThan(speed(11.97), speed(6) * 0.05)
        XCTAssertEqual(speed(1), speed(6) / 2, accuracy: speed(6) * 0.05)
    }

    func testSlowsAtASlowPoint() throws {
        let line: [SIMD3<Float>] = [[0, 2, 0], [50, 2, 0], [100, 2, 0]]
        let f = try XCTUnwrap(Flight(shot(line) { $0.ease = 0; $0.points[1].speed = 0.25 }))
        let mid = f.passes[1]
        func speed(_ t: Float) -> Float { simd_distance(f.pose(t).position, f.pose(t + 0.05).position) }
        XCTAssertLessThan(speed(mid), speed(mid / 2))
    }

    func testALoopEndsAsItBegan() throws {
        let f = try XCTUnwrap(Flight(shot(bend) { $0.loop = true }))
        let a = f.pose(0), b = f.pose(12), before = f.pose(11.99)
        XCTAssertLessThan(simd_distance(a.position, b.position), 0.05)
        XCTAssertLessThan(simd_distance(a.forward, b.forward), 0.02)
        XCTAssertLessThan(simd_distance(a.forward, before.forward), 0.03)
    }

    func testLooksAlongAndAtThings() throws {
        let line: [SIMD3<Float>] = [[0, 2, 0], [0, 2, -100]]
        XCTAssertLessThan(simd_distance(try XCTUnwrap(Flight(shot(line))).pose(12).forward, [0, 0, -1]), 1e-3)
        let at = try XCTUnwrap(Flight(shot(line) { for i in 0..<2 { $0.points[i].look = .target; $0.points[i].target = [30, 20, -50] } }))
        for t in stride(from: Float(0), through: 12, by: 1) {
            let c = at.pose(t)
            XCTAssertLessThan(simd_distance(c.forward, simd_normalize([30, 20, -50] - c.position)), 1e-3)
        }
    }

    func testTurnsTheShortWayWithoutJumps() throws {
        let f = try XCTUnwrap(Flight(shot(bend) {
            for (i, yaw) in [3.0, -3.0, -1.0, 1.0].enumerated() { $0.points[i].look = i == 2 ? .along : .free; $0.points[i].yaw = Float(yaw) }
        }))
        for i in 0..<1200 {
            let a = f.pose(Float(i) / 100), b = f.pose(Float(i + 1) / 100)
            XCTAssertLessThan(simd_distance(a.forward, b.forward), 0.05, "at \(Float(i) / 100) s")
        }
    }

    func testPansOnTheSpotAndStandsStill() throws {
        let pan = try XCTUnwrap(Flight(shot([[5, 2, 5], [5, 2, 5]]) { for i in 0..<2 { $0.points[i].look = .free; $0.points[i].yaw = Float(i) * 2 } }))
        XCTAssertEqual(pan.pose(6).yaw, 1, accuracy: 0.02)
        XCTAssertEqual(pan.pose(6).position, [5, 2, 5])
        XCTAssertEqual(try XCTUnwrap(Flight(shot([[5, 2, 5]]))).pose(7).position, [5, 2, 5])
        XCTAssertNil(Flight(Shot()))
    }

    func testStaysAboveTheGround() throws {
        let f = try XCTUnwrap(Flight(shot([[0, 0.3, 0], [20, 0.3, 0], [40, 40, 0], [60, 0.3, 0], [80, 0.3, 0]])))
        for i in 0...600 { XCTAssertGreaterThanOrEqual(f.pose(Float(i) / 50).position.y, FlyCamera.minHeight) }
    }

    func testAViewGoesInAtThePlayheadAndMovesNothingElse() throws {
        for loop in [false, true] {
            var s = shot(bend) { $0.loop = loop }
            let before = try XCTUnwrap(Flight(s)), was = before.passes, t = (was[1] + was[2]) / 2 + 0.3
            let view = Shot.Point(at: [70, 17, 25], look: .free, yaw: 2.5, pitch: -0.4, fov: 38)
            XCTAssertEqual(before.spot(at: t), .after(1))
            XCTAssertEqual(s.put(view, at: t), 2)
            let f = try XCTUnwrap(Flight(s)), c = f.pose(t)
            XCTAssertLessThan(simd_distance(c.position, view.at), 0.05)
            XCTAssertEqual(remainderf(c.yaw - 2.5, 2 * .pi), 0, accuracy: 0.01)
            XCTAssertEqual(c.pitch, -0.4, accuracy: 0.01)
            XCTAssertEqual(c.fov, 38, accuracy: 0.1)
            for (a, b) in zip([0, 1, 3, 4], was) { XCTAssertEqual(f.passes[a], b, accuracy: 0.02) }
            // The times go with the movie's length, and stay in the file.
            s.duration *= 2
            XCTAssertEqual(try XCTUnwrap(Flight(Shot(json: s.json()))).passes[2], 2 * t, accuracy: 0.02)
        }
    }

    func testAViewReplacesThePointItIsOnAndGrowsThePathAtItsEnd() throws {
        var s = shot(bend)
        let view = Shot.Point(at: [1, 5, 1], look: .free, yaw: 1), id = s.points[1].id
        XCTAssertEqual(s.put(view, at: try XCTUnwrap(Flight(s)).passes[1]), 1)
        XCTAssertEqual(s.points.count, 4)
        XCTAssertEqual(s.points[1].at, view.at)
        XCTAssertEqual(s.points[1].id, id)
        XCTAssertEqual(s.put(view, at: 12), 4)
        var new = Shot()
        for i in 0..<3 { XCTAssertEqual(new.put(view, at: i == 0 ? 0 : 12), i) }
    }

    func testAPathTurnedAroundKeepsItsTimes() throws {
        var s = shot(bend)
        _ = s.put(Shot.Point(at: [70, 17, 25]), at: 5)
        let was = try XCTUnwrap(Flight(s)).passes
        s.reverse()
        for (a, b) in zip(try XCTUnwrap(Flight(s)).passes, was.reversed()) { XCTAssertEqual(a, 12 - b, accuracy: 0.05) }
    }

    func testATimeLapseRunsFromOneMomentToTheOther() {
        var s = shot([[5, 2, 5]]) { $0.duration = 10 }
        XCTAssertEqual(s.moment(at: 7), s.sky.moment)
        s.sky.until = s.sky.moment.addingTimeInterval(36000)
        XCTAssertEqual(s.rate, 3600)
        XCTAssertEqual(s.moment(at: 10), s.sky.until)
        XCTAssertEqual(s.moment(at: 5), s.sky.moment.addingTimeInterval(18000))
    }

    func testReadsBackAndFillsIn() throws {
        var s = shot(bend) { $0.exposure = 1.2; $0.sky.until = Date(timeIntervalSince1970: 1_782_800_000) }
        XCTAssertEqual(try Shot(json: s.json()), s)
        s = try Shot(json: Data(#"{"points": [{"at": [1, 2, 3]}], "output": {"width": 1281}}"#.utf8))
        XCTAssertEqual(s.points[0].at, [1, 2, 3])
        XCTAssertEqual(s.points[0].fov, 55)
        XCTAssertEqual(s.output.width, 1280)
        XCTAssertEqual(s.output.height, 1080)
        XCTAssertThrowsError(try Shot(json: Data(#"{"points": [{"at": "here"}]}"#.utf8)))
    }
}
