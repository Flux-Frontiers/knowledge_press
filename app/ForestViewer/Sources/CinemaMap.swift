// The movie maker's two drawings of the path: the map, from above, and the timeline, its height by the second.
//
// On the map: click to add a point, drag to draw a path freehand, drag a point or the picked point's
// target to move it, click on the line to put a point into it, Delete to remove one. Scroll or drag
// with the right button to move the map, pinch or turn a mouse wheel to zoom.

import AppKit
import NativeForest
import SwiftUI
import simd

private let pathColor = NSColor(srgbRed: 1, green: 0.78, blue: 0.3, alpha: 1)
private let viewColor = NSColor(srgbRed: 0.45, green: 0.85, blue: 1, alpha: 1)
private let targetColor = NSColor(srgbRed: 1, green: 0.45, blue: 0.4, alpha: 1)

private func text(_ s: String, _ at: CGPoint, _ size: CGFloat, _ color: NSColor, centered: Bool = true) {
    let t = NSAttributedString(string: s, attributes: [.font: NSFont.systemFont(ofSize: size, weight: .medium), .foregroundColor: color])
    let z = t.size()
    t.draw(at: CGPoint(x: at.x - (centered ? z.width / 2 : 0), y: at.y - z.height / 2))
}

private func disc(_ at: CGPoint, _ r: CGFloat) -> NSBezierPath { NSBezierPath(ovalIn: NSRect(x: at.x - r, y: at.y - r, width: r * 2, height: r * 2)) }

private func dot(_ at: CGPoint, _ n: Int, picked: Bool) {
    (picked ? NSColor.white : pathColor).setFill()
    disc(at, picked ? 8 : 6.5).fill()
    text("\(n + 1)", at, 9, .black)
}

final class CinemaMap: NSView {
    private enum Hold { case point(Int), target(Int), stroke([CGPoint]), pan }

    private let cinema: Cinema
    /// Points a meter, and the place in the middle. The scale is 0 until the map has a size.
    private var scale: CGFloat = 0
    private var middle = SIMD2<Float>.zero
    private var hold: Hold?

    init(_ cinema: Cinema) {
        self.cinema = cinema
        super.init(frame: .zero)
        cinema.onMove.append { [weak self] in self?.needsDisplay = true }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not in a nib") }

    override var isFlipped: Bool { true }   // north, -z, is up
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for e: NSEvent?) -> Bool { false }

    private var whole: CGFloat { max(0.01, min(bounds.width, bounds.height) / CGFloat(cinema.places.world * 2 + 20)) }
    override func layout() {
        super.layout()
        if scale < whole { scale = whole }
    }

    private func spot(_ p: SIMD2<Float>) -> CGPoint { CGPoint(x: bounds.midX + CGFloat(p.x - middle.x) * scale, y: bounds.midY + CGFloat(p.y - middle.y) * scale) }
    private func spot(_ p: SIMD3<Float>) -> CGPoint { spot(SIMD2(p.x, p.z)) }
    private func place(_ p: CGPoint) -> SIMD2<Float> { SIMD2(Float((p.x - bounds.midX) / scale) + middle.x, Float((p.y - bounds.midY) / scale) + middle.y) }

    override func draw(_ dirty: NSRect) {
        let places = cinema.places, shot = cinema.shot
        NSColor(white: 0.09, alpha: 1).setFill()
        bounds.fill()
        NSColor(srgbRed: 0.13, green: 0.17, blue: 0.12, alpha: 1).setFill()
        disc(spot(SIMD2<Float>.zero), CGFloat(places.world) * scale).fill()
        for g in places.groves {
            g.color.withAlphaComponent(0.22).setFill()
            disc(spot(g.at), g.radius * scale).fill()
        }
        let roads = NSBezierPath()
        for (a, b) in places.roads { roads.move(to: spot(a)); roads.line(to: spot(b)) }
        roads.lineWidth = max(1, 3 * scale)
        NSColor(white: 0.5, alpha: 0.55).setStroke()
        roads.stroke()
        NSColor(srgbRed: 0.45, green: 0.62, blue: 0.4, alpha: 0.9).setFill()
        for t in places.trees { disc(spot(t), max(1.2, 1.5 * scale)).fill() }
        NSColor(srgbRed: 0.75, green: 0.35, blue: 0.22, alpha: 1).setFill()
        disc(spot(SIMD2<Float>.zero), max(4, 3 * scale)).fill()
        for e in places.exhibits {
            let p = spot(e.at)
            NSColor(white: 0.85, alpha: 0.7).setFill()
            NSRect(x: p.x - 2, y: p.y - 2, width: 4, height: 4).fill()
            if scale > 2.2 { text(e.name, CGPoint(x: p.x, y: p.y + 9), 9, NSColor(white: 0.8, alpha: 0.8)) }
        }
        for g in places.groves where scale * g.radius > 22 { text(g.label, spot(g.at), 10, NSColor(white: 0.95, alpha: 0.75)) }

        if let flight = cinema.flight {
            let line = NSBezierPath()
            for (i, d) in flight.drawn.enumerated() { if i == 0 { line.move(to: spot(d.at)) } else { line.line(to: spot(d.at)) } }
            line.lineJoinStyle = .round
            line.lineWidth = 2.5
            pathColor.setStroke()
            line.stroke()
            for (i, t) in flight.passes.enumerated() {
                // Which way it looks from there.
                let c = flight.pose(t), at = spot(shot.points[i].at), f = c.forward, l = NSBezierPath()
                l.move(to: at)
                l.line(to: CGPoint(x: at.x + CGFloat(f.x) * 20, y: at.y + CGFloat(f.z) * 20))
                l.lineWidth = 1.5
                pathColor.withAlphaComponent(0.7).setStroke()
                l.stroke()
            }
            for i in shot.points.indices where i != cinema.picked { dot(spot(shot.points[i].at), i, picked: false) }
            if let i = cinema.picked, shot.points.indices.contains(i) {
                let p = shot.points[i]
                if p.look == .target {
                    let a = spot(p.at), b = spot(p.target), l = NSBezierPath()
                    l.move(to: a)
                    l.line(to: b)
                    l.setLineDash([4, 4], count: 2, phase: 0)
                    targetColor.setStroke()
                    l.stroke()
                    let ring = disc(b, 6)
                    ring.lineWidth = 2
                    ring.stroke()
                }
                dot(spot(p.at), i, picked: true)
            }
        }
        // The view: where it is and what it takes in.
        let c = cinema.camera, at = spot(c.position), half = atan(tan(CGFloat(c.fov) * .pi / 360) * CGFloat(shot.output.width) / CGFloat(shot.output.height))
        let toward = CGFloat(atan2f(c.forward.z, c.forward.x)), wedge = NSBezierPath()
        wedge.move(to: at)
        for a in [toward - half, toward + half] { wedge.line(to: CGPoint(x: at.x + cos(a) * 44, y: at.y + sin(a) * 44)) }
        wedge.close()
        viewColor.withAlphaComponent(0.25).setFill()
        wedge.fill()
        viewColor.setFill()
        disc(at, 4).fill()

        if case .stroke(let s) = hold, s.count > 1 {
            let l = NSBezierPath()
            l.move(to: s[0])
            s.dropFirst().forEach { l.line(to: $0) }
            l.lineWidth = 2.5
            NSColor.white.setStroke()
            l.stroke()
        }
        if shot.points.isEmpty {
            text("Click to add points, or drag to draw a path", CGPoint(x: bounds.midX, y: bounds.maxY - 16), 12, NSColor(white: 1, alpha: 0.85))
        }
    }

    private func near(_ a: CGPoint, _ b: CGPoint, _ r: CGFloat) -> Bool { hypot(a.x - b.x, a.y - b.y) < r }

    override func mouseDown(with e: NSEvent) {
        window?.makeFirstResponder(self)
        guard cinema.filming == nil else { return }
        let p = convert(e.locationInWindow, from: nil), points = cinema.shot.points
        if let i = cinema.picked, points.indices.contains(i), points[i].look == .target, near(spot(points[i].target), p, 10) {
            hold = .target(i)
        } else if let i = points.indices.filter({ near(spot(points[$0].at), p, 11) }).min(by: { simd_distance(place(p), points[$0].ground) < simd_distance(place(p), points[$1].ground) }) {
            cinema.picked = i
            hold = .point(i)
        } else {
            hold = .stroke([p])
        }
        needsDisplay = true
    }

    override func mouseDragged(with e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil), w = place(p)
        switch hold {
        case .point(let i) where cinema.shot.points.indices.contains(i): (cinema.shot.points[i].at.x, cinema.shot.points[i].at.z) = (w.x, w.y)
        case .target(let i) where cinema.shot.points.indices.contains(i): (cinema.shot.points[i].target.x, cinema.shot.points[i].target.z) = (w.x, w.y)
        case .stroke(let s): hold = .stroke(s + [p])
        default: break
        }
        needsDisplay = true
    }

    override func mouseUp(with e: NSEvent) {
        defer { hold = nil; needsDisplay = true }
        guard case .stroke(let s) = hold, cinema.filming == nil else { return }
        if !s.contains(where: { !near($0, s[0], 5) }) {
            let w = place(s[0])
            // On the line, between the two points it runs between, at its height there.
            if let hit = cinema.flight?.drawn.min(by: { simd_distance($0.at.ground, w) < simd_distance($1.at.ground, w) }), cinema.shot.points.count > 1, near(spot(hit.at), s[0], 8) {
                var p = cinema.point(at: w, after: hit.after)
                p.at.y = hit.at.y
                return cinema.add(p, after: hit.after)
            }
            return cinema.add(cinema.point(at: w))
        }
        let drawn = Self.thin(s, 5).map { cinema.point(at: place($0)) }
        cinema.shot.points += drawn
        cinema.picked = cinema.shot.points.count - 1
    }

    /// A stroke's corners: no place on it is farther than `slack` from the line through them (Ramer, Douglas and Peucker).
    private static func thin(_ s: [CGPoint], _ slack: CGFloat) -> [CGPoint] {
        guard s.count > 2, let a = s.first, let b = s.last else { return s }
        let d = CGPoint(x: b.x - a.x, y: b.y - a.y), l = hypot(d.x, d.y)
        func off(_ p: CGPoint) -> CGFloat { l < 1 ? hypot(p.x - a.x, p.y - a.y) : abs(d.x * (p.y - a.y) - d.y * (p.x - a.x)) / l }
        let far = s.indices.max { off(s[$0]) < off(s[$1]) }!
        guard off(s[far]) > slack else { return [a, b] }
        return thin(Array(s[...far]), slack).dropLast() + thin(Array(s[far...]), slack)
    }

    override func rightMouseDragged(with e: NSEvent) { pan(e.deltaX, e.deltaY) }
    override func scrollWheel(with e: NSEvent) {
        if e.hasPreciseScrollingDeltas { pan(e.scrollingDeltaX, e.scrollingDeltaY) } else { zoom(exp(e.scrollingDeltaY * 0.1), e) }
    }
    override func magnify(with e: NSEvent) { zoom(1 + e.magnification, e) }

    private func pan(_ dx: CGFloat, _ dy: CGFloat) {
        middle -= SIMD2(Float(dx / scale), Float(dy / scale))
        let l = simd_length(middle)
        if l > cinema.places.world { middle *= cinema.places.world / l }
        needsDisplay = true
    }

    private func zoom(_ by: CGFloat, _ e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil), kept = place(p)
        scale = min(whole * 24, max(whole, scale * by))
        // What is under the pointer stays there.
        middle += kept - place(p)
        pan(0, 0)
    }

    override func keyDown(with e: NSEvent) {
        switch e.keyCode {
        case 51, 117: cinema.removePicked()
        case 53: cinema.picked = nil
        case 36: cinema.addView()
        case 49: cinema.togglePlay()
        default: super.keyDown(with: e)
        }
        needsDisplay = true
    }
}

private extension Shot.Point { var ground: SIMD2<Float> { at.ground } }
private extension SIMD3<Float> { var ground: SIMD2<Float> { SIMD2(x, z) } }

/// The path's height over its time. Drag a point up or down for its height, or sideways for its time; click
/// one to go to it, and click or drag anywhere else to move the playhead.
final class CinemaTimeline: NSView {
    private let cinema: Cinema
    private var held: Int?
    /// Where the drag began, and whether it has gone sideways far enough to mean the time.
    private var from = CGPoint.zero, sideways = false
    /// The height at the top, held still during a drag.
    private var top: CGFloat = 30

    init(_ cinema: Cinema) {
        self.cinema = cinema
        super.init(frame: .zero)
        cinema.onMove.append { [weak self] in self?.needsDisplay = true }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not in a nib") }

    override var acceptsFirstResponder: Bool { true }
    private var box: NSRect { NSRect(x: 40, y: 18, width: max(1, bounds.width - 56), height: max(1, bounds.height - 32)) }
    private func spot(_ t: Float, _ y: Float) -> CGPoint { CGPoint(x: box.minX + CGFloat(t / cinema.shot.duration) * box.width, y: box.minY + CGFloat(y) / top * box.height) }

    override func draw(_ dirty: NSRect) {
        NSColor(white: 0.09, alpha: 1).setFill()
        bounds.fill()
        let shot = cinema.shot, gray = NSColor(white: 0.6, alpha: 1)
        guard let flight = cinema.flight else { return text("The path's height over time shows here", CGPoint(x: bounds.midX, y: bounds.midY), 12, gray) }
        let curve = (0...240).map { i -> (Float, Float) in let t = Float(i) / 240 * shot.duration; return (t, flight.pose(t).position.y) }
        if held == nil { top = CGFloat(max(20, (curve.map(\.1).max() ?? 0) * 1.25)) }
        for k in 0...2 {
            NSColor(white: 1, alpha: 0.1).setStroke()
            let y = Float(top) * Float(k) / 2, p = spot(0, y), l = NSBezierPath()
            l.move(to: p)
            l.line(to: CGPoint(x: box.maxX, y: p.y))
            l.stroke()
            text(String(format: "%.0f m", y), CGPoint(x: 19, y: p.y), 9, gray)
        }
        let every = [1, 2, 5, 10, 30, 60].first { shot.duration / $0 <= 14 } ?? 120
        for t in stride(from: 0, through: shot.duration, by: every) { text(String(format: "%.0f s", t), CGPoint(x: spot(t, 0).x, y: 8), 9, gray) }
        let line = NSBezierPath()
        for (i, c) in curve.enumerated() { if i == 0 { line.move(to: spot(c.0, c.1)) } else { line.line(to: spot(c.0, c.1)) } }
        line.lineWidth = 2
        pathColor.setStroke()
        line.stroke()
        for (i, t) in flight.passes.enumerated() { dot(spot(t, shot.points[i].at.y), i, picked: i == cinema.picked) }
        let x = spot(cinema.playhead.time, 0).x, l = NSBezierPath()
        l.move(to: CGPoint(x: x, y: box.minY))
        l.line(to: CGPoint(x: x, y: bounds.maxY))
        l.lineWidth = 1.5
        viewColor.withAlphaComponent(cinema.onPath ? 1 : 0.45).setStroke()
        l.stroke()
    }

    override func mouseDown(with e: NSEvent) {
        window?.makeFirstResponder(self)
        guard cinema.filming == nil, let flight = cinema.flight else { return }
        let p = convert(e.locationInWindow, from: nil)
        held = flight.passes.indices.first { let q = spot(flight.passes[$0], cinema.shot.points[$0].at.y); return hypot(q.x - p.x, q.y - p.y) < 11 }
        (from, sideways) = (p, false)
        if let held { cinema.picked = held; cinema.seek(flight.passes[held]) } else { scrub(p) }
        needsDisplay = true
    }

    override func mouseDragged(with e: NSEvent) {
        guard cinema.filming == nil, cinema.flight != nil else { return }
        let p = convert(e.locationInWindow, from: nil)
        guard let held, cinema.shot.points.indices.contains(held) else { return scrub(p) }
        var shot = cinema.shot
        if shot.hasTime(held), let passes = cinema.flight?.passes {
            sideways = sideways || abs(p.x - from.x) > 8
            if sideways {
                let gap = min(0.1, shot.duration / 100), next = held + 1 < passes.count ? passes[held + 1] : shot.duration
                let t = Float((p.x - box.minX) / box.width) * shot.duration
                shot.points[held].when = max(passes[held - 1] + gap, min(next - gap, t)) / shot.duration
                // Its neighbors stay where they are.
                for j in [held - 1, held + 1] where shot.hasTime(j) && shot.points[j].when == nil { shot.points[j].when = passes[j] / shot.duration }
            }
        }
        shot.points[held].at.y = min(Float(top), max(FlyCamera.minHeight, Float((p.y - box.minY) / box.height * top)))
        cinema.shot = shot
        if let t = cinema.flight?.passes[held] { cinema.seek(t) }
    }

    override func mouseUp(with e: NSEvent) { held = nil; needsDisplay = true }

    private func scrub(_ p: CGPoint) { cinema.seek(Float((p.x - box.minX) / box.width) * cinema.shot.duration) }

    override func keyDown(with e: NSEvent) {
        switch e.keyCode {
        case 49: cinema.togglePlay()
        case 51, 117: cinema.removePicked()
        case 123, 124: cinema.seek(cinema.playhead.time + (e.keyCode == 124 ? 1 : -1) / Float(cinema.shot.output.fps))
        default: super.keyDown(with: e)
        }
    }
}

/// One of the drawings, or the forest, in SwiftUI.
struct Drawing<V: NSView>: NSViewRepresentable {
    let make: () -> V

    func makeNSView(context: Context) -> V { make() }
    /// The shot or the point picked may have changed.
    func updateNSView(_ v: V, context: Context) { v.needsDisplay = true }
}
