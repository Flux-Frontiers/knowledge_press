// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// Replays what the game draws on a 2D canvas at runtime (the sundial's engraving, the floodlights'
// pools, the compass rose), as export_exhibits.mjs and export.mjs record it: each call or property set as [name, ...args], and
// gradients by index. Painted with CoreGraphics into premultiplied sRGB RGBA, top row first, for
// Faces.texture.

#if os(macOS)
import AppKit
#else
import UIKit
#endif
import CoreText

struct CanvasDrawing {
    let width: Int
    let height: Int
    let ops: [[Any]]
    let gradients: [[String: Any]]

    init?(_ d: [String: Any]?) {
        guard let d, let w = d["width"] as? Int, let h = d["height"] as? Int, let ops = d["ops"] as? [[Any]] else { return nil }
        width = w; height = h; self.ops = ops
        gradients = d["gradients"] as? [[String: Any]] ?? []
    }

    /// A CSS color: #rgb, #rrggbb or rgb()/rgba().
    static func color(_ css: String) -> CGColor {
        let s = css.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") {
            var hex = String(s.dropFirst())
            if hex.count == 3 { hex = hex.map { "\($0)\($0)" }.joined() }
            let v = UInt32(hex, radix: 16) ?? 0
            return CGColor(srgbRed: CGFloat(v >> 16 & 0xff) / 255, green: CGFloat(v >> 8 & 0xff) / 255, blue: CGFloat(v & 0xff) / 255, alpha: 1)
        }
        if let open = s.firstIndex(of: "("), let close = s.lastIndex(of: ")") {
            let n = s[s.index(after: open)..<close].split(separator: ",").map { Double($0.trimmingCharacters(in: .whitespaces)) ?? 0 }
            if n.count >= 3 {
                return CGColor(srgbRed: n[0] / 255, green: n[1] / 255, blue: n[2] / 255, alpha: n.count > 3 ? n[3] : 1)
            }
        }
        print("canvas: unknown color \(css)")
        return CGColor(gray: 0, alpha: 1)
    }

    /// A CSS font: "bold 54px Georgia, serif". The first family that loads, else the system's.
    static func font(_ css: String) -> NSFont {
        let bold = css.contains("bold")
        let size = css.split(separator: " ").first { $0.hasSuffix("px") }.flatMap { Double($0.dropLast(2)) } ?? 10
        let families = css.split(separator: " ").drop { !$0.hasSuffix("px") }.dropFirst().joined(separator: " ")
            .split(separator: ",").map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " \"'")) }
        for family in families {
            #if os(iOS)
            if let f = UIFont(name: bold ? family + "-Bold" : family, size: size) { return f }
            #else
            if let f = NSFontManager.shared.font(withFamily: family, traits: bold ? .boldFontMask : [], weight: bold ? 9 : 5, size: size) {
                return f
            }
            #endif
        }
        return bold ? .boldSystemFont(ofSize: size) : .systemFont(ofSize: size)
    }

    /// The pixels, premultiplied RGBA, top row first.
    func paint() -> [UInt8] {
        var px = [UInt8](repeating: 0, count: width * height * 4)
        let ctx = CGContext(data: &px, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        // The canvas's y runs down.
        ctx.translateBy(x: 0, y: CGFloat(height))
        ctx.scaleBy(x: 1, y: -1)
        var fill: Any = "#000", stroke: Any = "#000"
        var font = Self.font("10px sans-serif"), align = "start", baseline = "alphabetic"
        var stack: [(Any, Any, NSFont, String, String)] = []
        func n(_ op: [Any], _ i: Int) -> CGFloat { CGFloat((op[i] as? NSNumber)?.doubleValue ?? 0) }
        /// Fills the current path, or `rect`, with the fill style: a color or a gradient.
        func paintFill(rect: CGRect? = nil) {
            if let g = (fill as? [String: Any])?["gradient"] as? Int, g < gradients.count {
                let gd = gradients[g]
                let stops = (gd["stops"] as? [[Any]] ?? []).map { (CGFloat(($0[0] as? NSNumber)?.doubleValue ?? 0), Self.color($0[1] as? String ?? "#000")) }
                let grad = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: stops.map(\.1) as CFArray,
                                      locations: stops.map(\.0))!
                let a = (gd["args"] as? [NSNumber] ?? []).map { CGFloat($0.doubleValue) }
                ctx.saveGState()
                if let rect { ctx.clip(to: rect) } else { ctx.clip() }
                if gd["kind"] as? String == "radial", a.count == 6 {
                    ctx.drawRadialGradient(grad, startCenter: CGPoint(x: a[0], y: a[1]), startRadius: a[2],
                                           endCenter: CGPoint(x: a[3], y: a[4]), endRadius: a[5], options: [.drawsAfterEndLocation])
                } else if a.count == 4 {
                    ctx.drawLinearGradient(grad, start: CGPoint(x: a[0], y: a[1]), end: CGPoint(x: a[2], y: a[3]),
                                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
                }
                ctx.restoreGState()
                return
            }
            ctx.setFillColor(Self.color(fill as? String ?? "#000"))
            if let rect { ctx.fill(rect) } else { ctx.fillPath() }
        }
        for op in ops {
            guard let name = op.first as? String else { continue }
            switch name {
            case "fillStyle": fill = op[1]
            case "strokeStyle": stroke = op[1]
            case "lineWidth": ctx.setLineWidth(n(op, 1))
            case "font": font = Self.font(op[1] as? String ?? "")
            case "textAlign": align = op[1] as? String ?? "start"
            case "textBaseline": baseline = op[1] as? String ?? "alphabetic"
            case "fillRect": paintFill(rect: CGRect(x: n(op, 1), y: n(op, 2), width: n(op, 3), height: n(op, 4)))
            case "clearRect": ctx.clear(CGRect(x: n(op, 1), y: n(op, 2), width: n(op, 3), height: n(op, 4)))
            case "lineJoin": ctx.setLineJoin(op[1] as? String == "round" ? .round : op[1] as? String == "bevel" ? .bevel : .miter)
            case "beginPath": ctx.beginPath()
            case "closePath": ctx.closePath()
            case "moveTo": ctx.move(to: CGPoint(x: n(op, 1), y: n(op, 2)))
            case "lineTo": ctx.addLine(to: CGPoint(x: n(op, 1), y: n(op, 2)))
            case "arc":
                // In a y-down space a canvas arc's increasing angle is CoreGraphics' too: its
                // `clockwise` is the canvas's `anticlockwise`. A full turn written 0 to 2 pi is a full
                // turn either way on a canvas; CoreGraphics wants the end a turn behind the start.
                let back = op.count > 6 && (op[6] as? Bool ?? false)
                let full = back && abs(n(op, 5) - n(op, 4) - 2 * .pi) < 1e-6
                ctx.addArc(center: CGPoint(x: n(op, 1), y: n(op, 2)), radius: n(op, 3), startAngle: n(op, 4),
                           endAngle: full ? n(op, 4) - 2 * .pi : n(op, 5), clockwise: back)
            case "fill":
                // fill() leaves the path for a stroke after it.
                let path = ctx.path
                paintFill()
                if let path { ctx.addPath(path) }
            case "stroke":
                ctx.setStrokeColor(Self.color(stroke as? String ?? "#000"))
                ctx.strokePath()
            case "save": ctx.saveGState(); stack.append((fill, stroke, font, align, baseline))
            case "restore":
                ctx.restoreGState()
                if let s = stack.popLast() { (fill, stroke, font, align, baseline) = s }
            case "translate": ctx.translateBy(x: n(op, 1), y: n(op, 2))
            case "rotate": ctx.rotate(by: n(op, 1))
            case "scale": ctx.scaleBy(x: n(op, 1), y: n(op, 2))
            case "fillText":
                let text = op[1] as? String ?? ""
                let color = NSColor(cgColor: Self.color(fill as? String ?? "#000")) ?? .black
                let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color]))
                var ascent: CGFloat = 0, descent: CGFloat = 0
                let w = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, nil))
                let dx: CGFloat = align == "center" ? -w / 2 : align == "right" || align == "end" ? -w : 0
                // Canvas baselines, in the glyphs' y-up frame.
                let dy: CGFloat = baseline == "middle" ? -(ascent - descent) / 2 : baseline == "top" ? -ascent : baseline == "bottom" ? descent : 0
                ctx.saveGState()
                ctx.translateBy(x: n(op, 2), y: n(op, 3))
                ctx.scaleBy(x: 1, y: -1)
                ctx.textPosition = CGPoint(x: dx, y: dy)
                CTLineDraw(line, ctx)
                ctx.restoreGState()
            default:
                print("canvas: \(name) is not replayed")
            }
        }
        return px
    }
}
