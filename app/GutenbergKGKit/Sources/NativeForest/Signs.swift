// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The grove signposts, the genre marks on the stop plazas and the redwood's plaque, as the
// game builds them (web/src/game/Signposts.tsx, GroveMarks.tsx, CorpusRedwood.tsx). The
// export gives places and finished strings; this file builds the geometry and paints the
// faces the game paints on canvases. They cast no shadows, as in the game.

#if os(macOS)
import AppKit
#else
import UIKit
#endif
import Metal
import simd

/// One grove's signpost (Forest.signs), with its board's strings.
struct Signpost {
    let x: Float, z: Float, yaw: Float
    let label: String, meta: String, color: String, common: String, latin: String
}

/// A genre mark painted on a stop plaza: an SVG on the seal's 1024 grid.
struct GenreMark {
    let x: Float, y: Float, z: Float, turn: Float, radius: Float
    let svg: String
}

/// A lectern plaque: title, byline and a paragraph.
struct Plaque {
    let x: Float, z: Float, yaw: Float
    let title: String, byline: String, body: String
    /// The year its exhibit comes into the timeline; nil stands throughout.
    let year: Int?
}

/// Geometry in three.js's conventions, with uvs whose v runs down the image (Metal's), so a
/// canvas painted top-down lands the way the game's flipped CanvasTexture does.
struct Builder {
    var pos: [Float] = [], normal: [Float] = [], uv: [Float] = [], index: [UInt32] = []
    var mesh: MeshArrays { MeshArrays(pos: pos, normal: normal, uv: uv, index: index) }

    /// A group's transform: turn about y by `yaw`, then move to (x, 0, z) (three's Object3D).
    var origin = SIMD3<Float>(0, 0, 0)
    var yaw: Float = 0
    /// A rigid transform inside the group, applied first (nested three.js groups).
    var local = matrix_identity_float4x4

    private func place(_ p: SIMD3<Float>) -> SIMD3<Float> {
        let q = local * SIMD4(p, 1)
        let c = cosf(yaw), s = sinf(yaw)
        return origin + SIMD3(c * q.x + s * q.z, q.y, -s * q.x + c * q.z)
    }
    private func turn(_ n: SIMD3<Float>) -> SIMD3<Float> {
        let m = simd_normalize(SIMD3((local * SIMD4(n, 0)).x, (local * SIMD4(n, 0)).y, (local * SIMD4(n, 0)).z))
        let c = cosf(yaw), s = sinf(yaw)
        return SIMD3(c * m.x + s * m.z, m.y, -s * m.x + c * m.z)
    }

    static func translate(_ t: SIMD3<Float>) -> simd_float4x4 {
        var m = matrix_identity_float4x4
        m.columns.3 = SIMD4(t, 1)
        return m
    }
    static func rotateX(_ a: Float) -> simd_float4x4 {
        simd_float4x4(columns: (SIMD4(1, 0, 0, 0), SIMD4(0, cosf(a), sinf(a), 0), SIMD4(0, -sinf(a), cosf(a), 0), SIMD4(0, 0, 0, 1)))
    }

    /// three's CircleGeometry: a disc in the local x-y plane facing +z.
    mutating func circle(_ r: Float, segments: Int) {
        let n = SIMD3<Float>(0, 0, 1)
        let c = vertex(SIMD3(0, 0, 0), n, SIMD2(0.5, 0.5))
        for i in 0..<segments {
            let a0 = Float(i) / Float(segments) * 2 * .pi, a1 = Float(i + 1) / Float(segments) * 2 * .pi
            let p = vertex(SIMD3(cosf(a0) * r, sinf(a0) * r, 0), n, SIMD2((cosf(a0) + 1) / 2, (1 - sinf(a0)) / 2))
            let q = vertex(SIMD3(cosf(a1) * r, sinf(a1) * r, 0), n, SIMD2((cosf(a1) + 1) / 2, (1 - sinf(a1)) / 2))
            index += [c, p, q]
        }
    }

    /// three's RingGeometry, facing +z.
    mutating func ring(_ inner: Float, _ outer: Float, segments: Int) {
        let n = SIMD3<Float>(0, 0, 1), first = UInt32(pos.count / 3)
        for i in 0...segments {
            let a = Float(i) / Float(segments) * 2 * .pi
            for r in [inner, outer] { _ = vertex(SIMD3(cosf(a) * r, sinf(a) * r, 0), n, .zero) }
        }
        for i in 0..<UInt32(segments) {
            let k = first + i * 2
            index += [k, k + 1, k + 3, k, k + 3, k + 2]
        }
    }

    /// three's SphereGeometry about the origin.
    mutating func sphere(_ r: Float, around: Int, down: Int) {
        for j in 0...down {
            for i in 0...around {
                let phi = Float(i) / Float(around) * 2 * .pi, theta = Float(j) / Float(down) * .pi
                let n = SIMD3(-cosf(phi) * sinf(theta), cosf(theta), sinf(phi) * sinf(theta))
                let a = vertex(n * r, n, SIMD2(Float(i) / Float(around), Float(j) / Float(down)))
                guard i < around, j < down else { continue }
                let b = a + 1, c = a + UInt32(around) + 1, d = c + 1
                if j > 0 { index += [b, a, d] }
                if j < down - 1 { index += [a, c, d] }
            }
        }
    }

    /// Signposts.tsx SignLamp at `at` in the group: a bracket on the board's top edge, an arm
    /// reaching `reach` out over the face, a shade; the lens, which glows at night, goes to `lens`.
    mutating func signLamp(at: SIMD3<Float>, reach: Float = 0.42, lens: inout Builder) {
        let base = local * Builder.translate(at)
        local = base * Builder.translate(SIMD3(0, 0.1, reach / 2)) * Builder.rotateX(.pi / 2 - 0.35)
        cylinder(.zero, top: 0.02, bottom: 0.02, height: reach + 0.12, segments: 6)
        let shade = base * Builder.translate(SIMD3(0, 0.18, reach)) * Builder.rotateX(-0.5)
        local = shade
        cylinder(.zero, top: 0.05, bottom: 0.13, height: 0.14, segments: 12, cap: false)
        local = base
        lens.origin = origin; lens.yaw = yaw
        lens.local = shade * Builder.translate(SIMD3(0, -0.06, 0)) * Builder.rotateX(.pi / 2)
        lens.circle(0.12, segments: 14)
        local = matrix_identity_float4x4
    }

    private mutating func vertex(_ p: SIMD3<Float>, _ n: SIMD3<Float>, _ t: SIMD2<Float>) -> UInt32 {
        let w = place(p), m = turn(n)
        pos += [w.x, w.y, w.z]; normal += [m.x, m.y, m.z]; uv += [t.x, t.y]
        return UInt32(pos.count / 3 - 1)
    }

    /// A quad from corners a b c d counterclockwise seen from the side its normal faces; the
    /// image's top-left is at d, so u runs a to b and the image's top is the d-c edge.
    private mutating func quad(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>, _ n: SIMD3<Float>) {
        let i = vertex(a, n, SIMD2(0, 1)), j = vertex(b, n, SIMD2(1, 1))
        let k = vertex(c, n, SIMD2(1, 0)), l = vertex(d, n, SIMD2(0, 0))
        index += [i, j, k, i, k, l]
    }

    /// three's BoxGeometry centered at `c`, every face carrying the whole image, rotated about
    /// x by `tilt` radians first. Front (+z) and back (-z) both read the right way round.
    mutating func box(_ c: SIMD3<Float>, _ size: SIMD3<Float>, tilt: Float = 0) {
        let h = size / 2
        let ct = cosf(tilt), st = sinf(tilt)
        func r(_ v: SIMD3<Float>) -> SIMD3<Float> { SIMD3(v.x, ct * v.y - st * v.z, st * v.y + ct * v.z) }
        func p(_ x: Float, _ y: Float, _ z: Float) -> SIMD3<Float> { c + r(SIMD3(x * h.x, y * h.y, z * h.z)) }
        quad(p(-1, -1, 1), p(1, -1, 1), p(1, 1, 1), p(-1, 1, 1), r(SIMD3(0, 0, 1)))      // front
        quad(p(1, -1, -1), p(-1, -1, -1), p(-1, 1, -1), p(1, 1, -1), r(SIMD3(0, 0, -1)))  // back
        quad(p(1, -1, 1), p(1, -1, -1), p(1, 1, -1), p(1, 1, 1), r(SIMD3(1, 0, 0)))
        quad(p(-1, -1, -1), p(-1, -1, 1), p(-1, 1, 1), p(-1, 1, -1), r(SIMD3(-1, 0, 0)))
        quad(p(-1, 1, 1), p(1, 1, 1), p(1, 1, -1), p(-1, 1, -1), r(SIMD3(0, 1, 0)))
        quad(p(-1, -1, -1), p(1, -1, -1), p(1, -1, 1), p(-1, -1, 1), r(SIMD3(0, -1, 0)))
    }

    /// three's CylinderGeometry: radii at top and bottom, height, segments, centered at `c`,
    /// with a top cap.
    mutating func cylinder(_ c: SIMD3<Float>, top: Float, bottom: Float, height: Float, segments: Int, cap: Bool = true) {
        let slope = (bottom - top) / height
        for i in 0..<segments {
            let a0 = Float(i) / Float(segments) * 2 * .pi, a1 = Float(i + 1) / Float(segments) * 2 * .pi
            func rim(_ a: Float, _ r: Float, _ y: Float) -> SIMD3<Float> { c + SIMD3(sinf(a) * r, y, cosf(a) * r) }
            func n(_ a: Float) -> SIMD3<Float> { simd_normalize(SIMD3(sinf(a), slope, cosf(a))) }
            let b0 = vertex(rim(a0, bottom, -height / 2), n(a0), SIMD2(0, 1)), b1 = vertex(rim(a1, bottom, -height / 2), n(a1), SIMD2(1, 1))
            let t1 = vertex(rim(a1, top, height / 2), n(a1), SIMD2(1, 0)), t0 = vertex(rim(a0, top, height / 2), n(a0), SIMD2(0, 0))
            index += [b0, b1, t1, b0, t1, t0]
            guard cap else { continue }
            let up = SIMD3<Float>(0, 1, 0)
            let m = vertex(c + SIMD3(0, height / 2, 0), up, SIMD2(0.5, 0.5))
            let e0 = vertex(rim(a0, top, height / 2), up, SIMD2(0, 0)), e1 = vertex(rim(a1, top, height / 2), up, SIMD2(1, 0))
            index += [m, e0, e1]
        }
    }

    /// three's OctahedronGeometry, flat-shaded.
    mutating func octahedron(_ c: SIMD3<Float>, _ r: Float) {
        let tips: [SIMD3<Float>] = [SIMD3(1, 0, 0), SIMD3(0, 0, 1), SIMD3(-1, 0, 0), SIMD3(0, 0, -1)]
        for i in 0..<4 {
            let a = tips[i], b = tips[(i + 1) % 4]
            for pole in [SIMD3<Float>(0, 1, 0), SIMD3<Float>(0, -1, 0)] {
                var (p, q) = (a, b)
                if pole.y < 0 { swap(&p, &q) }
                let n = simd_normalize(p + q + pole)
                let i0 = vertex(c + p * r, n, SIMD2(0, 1)), i1 = vertex(c + q * r, n, SIMD2(1, 1)), i2 = vertex(c + pole * r, n, SIMD2(0.5, 0))
                index += [i0, i1, i2]
            }
        }
    }

    /// The genre mark's disc: three's CircleGeometry turned about its own z by `turn`, then laid
    /// flat (rotation [-pi/2, 0, turn]); the image's top is its local +y.
    mutating func markDisc(_ m: GenreMark, segments: Int = 48) {
        let c = cosf(m.turn), s = sinf(m.turn)
        func at(_ lx: Float, _ ly: Float) -> UInt32 {
            let x = c * lx - s * ly, y = s * lx + c * ly
            return vertex(SIMD3(m.x + x, m.y, m.z - y), SIMD3(0, 1, 0), SIMD2((lx / m.radius + 1) / 2, (1 - ly / m.radius) / 2))
        }
        let center = at(0, 0)
        for i in 0..<segments {
            let a0 = Float(i) / Float(segments) * 2 * .pi, a1 = Float(i + 1) / Float(segments) * 2 * .pi
            index += [center, at(cosf(a0) * m.radius, sinf(a0) * m.radius), at(cosf(a1) * m.radius, sinf(a1) * m.radius)]
        }
    }
}

/// Paints the game's canvases in the game's fonts, Cormorant Garamond and Source Sans 3 (Fonts, SIL
/// Open Font License); should one not load, in the game's own fallbacks, Georgia and the system sans.
enum Faces {
    /// A font from Fonts, by its Fontsource name (family-subset-weight-style).
    static func bundled(_ file: String, _ size: CGFloat) -> NSFont? {
        guard let url = Bundle.module.url(forResource: file, withExtension: "ttf", subdirectory: "Fonts"),
              let d = (CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor])?.first else { return nil }
        return CTFontCreateWithFontDescriptor(d, size, nil) as NSFont
    }

    static func serif(_ size: CGFloat, italic: Bool = false, weight600: Bool = true) -> NSFont {
        let file = "cormorant-garamond-latin-\(weight600 ? 600 : 500)-\(italic ? "italic" : "normal")"
        if let f = bundled(file, size) { return f }
        let names = italic ? [weight600 ? "Georgia-BoldItalic" : "Georgia-Italic"] : ["Georgia-Bold"]
        for n in names { if let f = NSFont(name: n, size: size) { return f } }
        return NSFont.systemFont(ofSize: size)
    }
    static func sans(_ size: CGFloat, weight: NSFont.Weight) -> NSFont {
        bundled("source-sans-3-latin-\(weight == .regular ? 400 : 600)-normal", size) ?? NSFont.systemFont(ofSize: size, weight: weight)
    }

    static func color(_ hex: String) -> NSColor {
        let v = UInt32(hex.dropFirst(), radix: 16) ?? 0x888888
        return NSColor(srgbRed: CGFloat(v >> 16 & 0xff) / 255, green: CGFloat(v >> 8 & 0xff) / 255, blue: CGFloat(v & 0xff) / 255, alpha: 1)
    }

    /// Paints into a w x h RGBA image with the canvas's top-left origin, and returns its pixels
    /// (sRGB, premultiplied alpha).
    static func paint(_ w: Int, _ h: Int, _ draw: () -> Void) -> [UInt8] {
        var px = [UInt8](repeating: 0, count: w * h * 4)
        px.withUnsafeMutableBytes { raw in
            let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            // Flip to the canvas's y-down coordinates; AppKit then draws text upright.
            ctx.translateBy(x: 0, y: CGFloat(h))
            ctx.scaleBy(x: 1, y: -1)
            #if os(macOS)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
            draw()
            NSGraphicsContext.restoreGraphicsState()
            #else
            UIGraphicsPushContext(ctx)
            draw()
            UIGraphicsPopContext()
            #endif
        }
        return px
    }

    private static func fill(_ hex: String, _ r: NSRect) { color(hex).setFill(); fillRect(r) }
    private static func text(_ s: String, _ font: NSFont, _ hex: String, at p: NSPoint) {
        NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color(hex)]).draw(at: p)
    }
    private static func width(_ s: String, _ font: NSFont) -> CGFloat {
        NSAttributedString(string: s, attributes: [.font: font]).size().width
    }

    /// Signposts.tsx wrapLines: greedy, at most two lines.
    static func wrap(_ text: String, _ font: NSFont, _ maxWidth: CGFloat) -> [String] {
        var lines: [String] = [], cur = ""
        for w in text.split(separator: " ").map(String.init) {
            let next = cur.isEmpty ? w : "\(cur) \(w)"
            if width(next, font) > maxWidth && !cur.isEmpty { lines.append(cur); cur = w } else { cur = next }
        }
        if !cur.isEmpty { lines.append(cur) }
        return Array(lines.prefix(2))
    }

    /// Signposts.tsx drawSign: the grove's board, 1024 x 360.
    static func sign(_ s: Signpost) -> [UInt8] {
        let w: CGFloat = 1024, h: CGFloat = 360
        return paint(Int(w), Int(h)) {
            fill("#cfc6b4", NSRect(x: 0, y: 0, width: w, height: h))
            fill("#efe8dc", NSRect(x: 22, y: 22, width: w - 44, height: h - 44))
            fill(s.color, NSRect(x: 22, y: 22, width: 28, height: h - 44))
            color("#3a322c").setStroke()
            let frame = NSBezierPath(rect: NSRect(x: 14, y: 14, width: w - 28, height: h - 28))
            frame.lineWidth = 5
            frame.stroke()
            var size: CGFloat = 104, lines: [String] = [], font = serif(size)
            while size >= 72 {
                font = serif(size)
                lines = wrap(s.label, font, w - 120)
                if lines.count == 1 || size * 2.1 < h - 110 { break }
                size -= 8
            }
            let startY: CGFloat = lines.count == 1 ? 70 : 34
            for (i, line) in lines.enumerated() { text(line, font, "#1a2030", at: NSPoint(x: 68, y: startY + CGFloat(i) * size * 1.02)) }
            text(s.meta, sans(46, weight: .semibold), "#5a5348", at: NSPoint(x: 68, y: h - 82))
        }
    }

    /// Signposts.tsx drawSpeciesPlate: common name, a dot, the Latin name in italics; 1024 x 164.
    static func speciesPlate(_ s: Signpost) -> [UInt8] {
        let w: CGFloat = 1024, h: CGFloat = 164
        return paint(Int(w), Int(h)) {
            fill("#3a322c", NSRect(x: 0, y: 0, width: w, height: h))
            fill("#efe8dc", NSRect(x: 12, y: 12, width: w - 24, height: h - 24))
            let common = s.common + "  \u{00B7}  "
            var size: CGFloat = 66
            var a = sans(size, weight: .semibold), b = serif(size, italic: true, weight600: false)
            while width(common, a) + width(s.latin, b) > w - 90 && size > 36 {
                size -= 4
                a = sans(size, weight: .semibold); b = serif(size, italic: true, weight600: false)
            }
            let wa = width(common, a), wb = width(s.latin, b)
            let x0 = (w - wa - wb) / 2
            // The canvas sets textBaseline "middle"; AppKit draws from the line's top.
            text(common, a, "#3a4a2c", at: NSPoint(x: x0, y: h / 2 + 2 - (a.ascender - a.descender) / 2))
            text(s.latin, b, "#1a2030", at: NSPoint(x: x0 + wa, y: h / 2 + 2 - (b.ascender - b.descender) / 2))
        }
    }

    /// Signposts.tsx drawPlaque: title, byline and a wrapped paragraph; 1536 x 768.
    static func plaque(_ p: Plaque) -> [UInt8] {
        let w: CGFloat = 1536, h: CGFloat = 768
        return paint(Int(w), Int(h)) {
            fill("#3a322c", NSRect(x: 0, y: 0, width: w, height: h))
            fill("#efe8dc", NSRect(x: 18, y: 18, width: w - 36, height: h - 36))
            color("#c9a24a").setStroke()
            let rule = NSBezierPath(rect: NSRect(x: 38, y: 38, width: w - 76, height: h - 76))
            rule.lineWidth = 6
            rule.stroke()
            text(p.title, serif(96, italic: true), "#1a2030", at: NSPoint(x: 84, y: 70))
            text(p.byline, sans(44, weight: .semibold), "#8a6a22", at: NSPoint(x: 86, y: 180))
            let body = sans(42, weight: .regular)
            var line = "", y: CGFloat = 262
            for word in p.body.split(separator: " ").map(String.init) {
                let next = line.isEmpty ? word : "\(line) \(word)"
                if width(next, body) > w - 172 && !line.isEmpty {
                    text(line, body, "#2a2a2a", at: NSPoint(x: 86, y: y))
                    y += 56
                    line = word
                } else {
                    line = next
                }
            }
            if !line.isEmpty { text(line, body, "#2a2a2a", at: NSPoint(x: 86, y: y)) }
        }
    }

    /// A genre mark's SVG, rasterized at `size` pixels with a clear background.
    static func mark(_ m: GenreMark, size: Int = 512) -> [UInt8] {
        #if os(macOS)
        guard let image = NSImage(data: Data(m.svg.utf8)) else { return [UInt8](repeating: 0, count: size * size * 4) }
        return paint(size, size) {
            image.draw(in: NSRect(x: 0, y: 0, width: size, height: size), from: .zero, operation: .sourceOver, fraction: 1,
                       respectFlipped: true, hints: nil)
        }
        #else
        return [UInt8](repeating: 0, count: size * size * 4)   // UIKit reads no SVG: the mark is blank
        #endif
    }

    /// Signposts.tsx lampWash: the face as its lamps light it, a pool of light under each lamp
    /// spreading down the board, over a dim base, multiplied by the face itself.
    ///
    /// :param lamps: Each lamp across the board, 0 at the left edge to 1 at the right.
    static func lampWash(_ face: [UInt8], _ w: Int, _ h: Int, lamps: [CGFloat]) -> [UInt8] {
        var px = [UInt8](repeating: 0, count: w * h * 4)
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        px.withUnsafeMutableBytes { raw in
            let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.translateBy(x: 0, y: CGFloat(h))
            ctx.scaleBy(x: 1, y: -1)
            ctx.setFillColor(color("#202020").cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
            ctx.setBlendMode(.plusLighter)
            let grad = CGGradient(colorsSpace: space, colors: [color("#ffffff").cgColor, color("#9a9a9a").cgColor, color("#000000").cgColor] as CFArray,
                                  locations: [0, 0.5, 1])!
            for f in lamps {
                let r = max(CGFloat(h) * 1.3, CGFloat(w) / CGFloat(lamps.count))
                let c = CGPoint(x: f * CGFloat(w), y: -CGFloat(h) * 0.15)
                ctx.drawRadialGradient(grad, startCenter: c, startRadius: 0, endCenter: c, endRadius: r, options: [.drawsAfterEndLocation])
            }
            ctx.setBlendMode(.multiply)
            var copy = face
            let faceCtx = CGContext(data: &copy, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                    space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            // The face's rows are already top-down: undo the flip for this draw.
            ctx.saveGState()
            ctx.translateBy(x: 0, y: CGFloat(h))
            ctx.scaleBy(x: 1, y: -1)
            ctx.draw(faceCtx.makeImage()!, in: CGRect(x: 0, y: 0, width: w, height: h))
            ctx.restoreGState()
        }
        return px
    }

    /// A white-to-black radial gradient, 64 px: the lamps' spill on the ground.
    static func spill() -> [UInt8] {
        let n = 64
        var px = [UInt8](repeating: 0, count: n * n * 4)
        for y in 0..<n { for x in 0..<n {
            let d = min(1, hypot(Float(x) + 0.5 - 32, Float(y) + 0.5 - 32) / 32)
            let v = UInt8((1 - d) * 255)
            px[(y * n + x) * 4 ..< (y * n + x) * 4 + 4] = [v, v, v, 255]
        } }
        return px
    }

    /// An sRGB texture from painted pixels, with mipmaps.
    static func texture(_ device: MTLDevice, _ queue: MTLCommandQueue, _ px: [UInt8], _ w: Int, _ h: Int) -> MTLTexture {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm_srgb, width: w, height: h, mipmapped: true)
        d.usage = .shaderRead
        let t = device.makeTexture(descriptor: d)!
        px.withUnsafeBytes { t.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: w * 4) }
        let cb = queue.makeCommandBuffer()!
        let blit = cb.makeBlitCommandEncoder()!
        if t.mipmapLevelCount > 1 { blit.generateMipmaps(for: t) }
        blit.endEncoding()
        cb.commit()
        cb.waitUntilCompleted()
        return t
    }
}
