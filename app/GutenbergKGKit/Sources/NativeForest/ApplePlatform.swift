// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The painted faces' drawing (Signs, Canvas), which is written with AppKit's names, on iPadOS.

import CoreGraphics

#if os(macOS)
import AppKit
func fillRect(_ r: CGRect) { r.fill() }
#else
import UIKit
typealias NSFont = UIFont
typealias NSColor = UIColor
typealias NSBezierPath = UIBezierPath
typealias NSRect = CGRect
typealias NSPoint = CGPoint
func fillRect(_ r: CGRect) { UIRectFill(r) }
extension UIColor {
    convenience init(srgbRed r: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) { self.init(red: r, green: green, blue: blue, alpha: alpha) }
}
#endif
