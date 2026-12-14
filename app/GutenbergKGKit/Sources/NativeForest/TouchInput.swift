// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// What fingers and keys mean on an iPad, kept apart from UIKit so `swift test` on a Mac runs it
// (ForestTouchTests.swift). ForestTouchView.swift feeds it each touch and key and acts on what it
// returns; the steps to check the two together on an iPad are in app/ios/README.md.

import CoreGraphics
import simd

/// The touches and keys held on an iPad's forest.
///
/// `ID` names one finger for as long as it is down: ForestTouchView uses the UITouch's identity,
/// the tests plain numbers. Points are the view's, y down, as UIKit gives them.
public struct TouchInput<ID: Hashable> {
    /// Under this many points moved, a finger lifted is a tap.
    public let tap: CGFloat = 10
    /// How far the left thumb goes for a full stick, points.
    public let reach: CGFloat = 80

    /// The view's size, for which half a finger came down in and to turn points y up.
    public var size = CGSize.zero
    /// One finger moves the map and none drives: god's eye. Changing it lets go of every finger.
    public var panning = false { didSet { if panning != oldValue { letGo() } } }
    /// A pinch is on: no finger looks or taps while it is.
    public var pinching = false
    /// The keys held down, by the Mac's key code.
    public private(set) var keys = Set<UInt16>()
    /// The finger that looks around, or the middle of a pinch, from the view's lower left.
    public private(set) var pointer = CGPoint.zero

    private var sticks: ID?, looks: ID?
    private var stickFrom = CGPoint.zero
    /// The left thumb's stick: x left positive, y up positive, each -1 to 1.
    public private(set) var stick = SIMD2<Float>.zero
    /// How far each finger has gone since it came down, points.
    private var moved: [ID: CGFloat] = [:]

    public init() {}

    /// Whether a finger is looking around.
    public var looking: Bool { looks != nil }

    /// A point of the view, from its lower left as the Mac's are.
    public func up(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x, y: size.height - p.y) }

    /// Lets go of every finger; keys stay held.
    public mutating func letGo() {
        (sticks, looks, stick) = (nil, nil, .zero)
        moved.removeAll()
    }

    /// Lets go of every key and finger.
    public mutating func releaseAll() {
        keys.removeAll()
        letGo()
    }

    // MARK: fingers

    /// A finger came down. The first on the left half drives, unless in god's eye; the next looks;
    /// any more are ignored.
    public mutating func began(_ id: ID, at p: CGPoint) {
        if !panning, p.x < size.width / 2, sticks == nil {
            (sticks, stickFrom) = (id, p)
        } else if looks == nil {
            (looks, pointer) = (id, up(p))
        } else {
            return
        }
        moved[id] = 0
    }

    /// A finger moved from `q` to `p`.
    ///
    /// :returns: How far to look, in points down positive, when it is the finger that looks.
    public mutating func moved(_ id: ID, to p: CGPoint, from q: CGPoint) -> CGPoint? {
        guard let gone = moved[id] else { return nil }
        moved[id] = gone + hypot(p.x - q.x, p.y - q.y)
        if id == sticks {
            func axis(_ d: CGFloat) -> Float { max(-1, min(1, Float(d / reach))) }
            stick = SIMD2(axis(stickFrom.x - p.x), axis(stickFrom.y - p.y))
        } else if id == looks, !pinching {
            pointer = up(p)
            return CGPoint(x: p.x - q.x, y: p.y - q.y)
        }
        return nil
    }

    /// A finger lifted at `p`.
    ///
    /// :returns: Where it tapped, from the view's lower left, when it moved too little to be a drag.
    public mutating func ended(_ id: ID, at p: CGPoint) -> CGPoint? {
        let gone = moved.removeValue(forKey: id)
        if id == sticks { (sticks, stick) = (nil, .zero) }
        if id == looks { looks = nil }
        guard let gone, gone < tap, !pinching else { return nil }
        return up(p)
    }

    /// The system took a finger away: no tap.
    public mutating func cancelled(_ id: ID) {
        moved[id] = nil
        if id == sticks { (sticks, stick) = (nil, .zero) }
        if id == looks { looks = nil }
    }

    /// A pinch moved, its middle at `p`.
    public mutating func pinched(at p: CGPoint) { pointer = up(p) }

    // MARK: a keyboard

    /// A key went down.
    ///
    /// :returns: Whether to tell the app of it. Esc lets go of every key and finger; Shift is only held.
    public mutating func keyDown(_ code: UInt16) -> Bool {
        if code == 53 { releaseAll() } else { keys.insert(code) }
        return code != 56
    }

    public mutating func keyUp(_ code: UInt16) { keys.remove(code) }

    /// The system took the keys away.
    public mutating func keysCancelled() { keys.removeAll() }

    // MARK: the cart

    /// The left thumb and the held keys as the game reads them (input.ts): W/S drive, A/D steer,
    /// Shift boosts, Space brakes, the arrows look around.
    ///
    /// :param dragged: Radians dragged since the last frame.
    public func cartInput(dragged: SIMD2<Float>) -> CartInput {
        func axis(_ plus: UInt16, _ minus: UInt16, _ thumb: Float = 0) -> Float {
            max(-1, min(1, thumb + (keys.contains(plus) ? 1 : 0) - (keys.contains(minus) ? 1 : 0)))
        }
        return CartInput(throttle: axis(13, 1, stick.y), steer: axis(0, 2, stick.x), boost: keys.contains(56), brake: keys.contains(49),
                         look: axis(123, 124), pitch: axis(126, 125), dragLook: dragged.x, dragPitch: dragged.y,
                         dragging: looking && !panning)
    }
}

/// The keys an iPad's keyboard drives the forest with.
public enum TouchKeys {
    /// The Mac's key code for a key, by its USB HID usage (UIKeyboardHIDUsage's raw value), of those
    /// the forest reads.
    public static let codes: [Int: UInt16] = [
        0x04: 0, 0x16: 1, 0x07: 2, 0x0B: 4, 0x0A: 5, 0x1D: 6, 0x06: 8, 0x05: 11,   // A S D H G Z C B
        0x14: 12, 0x1A: 13, 0x08: 14, 0x15: 15, 0x17: 17,                         // Q W E R T
        0x1E: 18, 0x1F: 19, 0x20: 20, 0x21: 21, 0x27: 29,                         // 1 2 3 4 0
        0x28: 36, 0x0F: 37, 0x10: 46, 0x2C: 49, 0x29: 53,                         // Return L M Space Esc
        0xE1: 56, 0xE5: 56, 0x58: 76,                                             // both Shifts, keypad Enter
        0x50: 123, 0x4F: 124, 0x51: 125, 0x52: 126, 0x38: 44,                     // arrows, slash
    ]
}
