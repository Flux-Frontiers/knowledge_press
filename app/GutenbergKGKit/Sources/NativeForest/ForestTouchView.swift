#if os(iOS)
// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The view the forest is drawn in on an iPad: ForestMetalView.swift's, with touches for its mouse.
//
//   left thumb   drive and steer, from where it came down
//   right thumb  look around; in god's eye one finger moves the map and two zoom it
//   a tap        a click
//
// A keyboard's keys are told by the Mac's key codes, which ForestDrive and the app read.

import MetalKit
import UIKit

public final class ForestMetalView: MTKView {
    public static let fullRate = 120, idleRate = 30

    /// The keys held down, by the Mac's key code.
    public private(set) var keys = Set<UInt16>()
    /// A key pressed: its character in lower case, and its key code.
    public var onKey: ((String, UInt16) -> Void)?
    /// A finger moved, in points, down positive.
    public var onDrag: ((CGFloat, CGFloat) -> Void)?
    public var onScroll: ((CGFloat) -> Void)?
    public var onSwipe: ((CGFloat, CGFloat) -> Void)?
    /// A tap, in points from the view's lower left.
    public var onClick: ((CGPoint) -> Void)?
    /// A pinch, as the size it grows things to.
    public var onPinch: ((CGFloat) -> Void)?
    /// The finger that looks around, or the middle of a pinch, in points from the view's lower left.
    public private(set) var pointer = CGPoint.zero
    /// Any touch or key, to wake the view from idle.
    public var onInput: (() -> Void)?
    /// Whether the view can be seen, told when that may have changed. Unseen (no window, or the
    /// app not in front), it is already paused: iOS allows no drawing from the background.
    public var onShown: ((Bool) -> Void)?
    /// The Mac's mouse-look; a finger always looks.
    public var mouseLook = false
    /// One finger moves the map and none drives: god's eye.
    public var panning = false { didSet { if panning != oldValue { letGo() } } }

    private var active = UIApplication.shared.applicationState == .active
    private var sticks: UITouch?, looks: UITouch?
    private var stickFrom = CGPoint.zero, stick = SIMD2<Float>.zero
    /// How far each finger has gone since it came down, points: under `tap`, lifting it is a tap.
    private var moved: [ObjectIdentifier: CGFloat] = [:]
    private static let tap: CGFloat = 10, reach: CGFloat = 80
    private var pinching = false

    public override init(frame: CGRect, device: MTLDevice?) {
        super.init(frame: frame, device: device)
        colorPixelFormat = .bgra8Unorm_srgb
        depthStencilPixelFormat = .invalid   // the forest renders offscreen with its own depth
        clearDepth = 0
        preferredFramesPerSecond = Self.fullRate
        framebufferOnly = false   // the upscaler copies into the drawable
        isMultipleTouchEnabled = true
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(pinched))
        pinch.cancelsTouchesInView = false
        addGestureRecognizer(pinch)
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(activeChanged), name: UIApplication.didBecomeActiveNotification, object: nil)
        center.addObserver(self, selector: #selector(activeChanged), name: UIApplication.willResignActiveNotification, object: nil)
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("not in a nib") }

    /// Lets go of every key and finger.
    @objc public func releaseAll() {
        keys.removeAll()
        letGo()
    }

    private func letGo() {
        (sticks, looks, stick) = (nil, nil, .zero)
        moved.removeAll()
    }

    public var isShown: Bool { window != nil && active }

    @objc private func activeChanged(_ note: Notification) {
        active = note.name == UIApplication.didBecomeActiveNotification
        if !active { releaseAll() }
        shownChanged()
    }

    private func shownChanged() {
        if !isShown { isPaused = true }
        onShown?(isShown)
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        releaseAll()
        if window != nil { DispatchQueue.main.async { [weak self] in self?.becomeFirstResponder() } }
        shownChanged()
    }

    // MARK: touches

    /// A point of the view, from its lower left as the Mac's are.
    private func up(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x, y: bounds.height - p.y) }

    public override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        onInput?()
        for t in touches {
            let p = t.location(in: self)
            if !panning, p.x < bounds.midX, sticks == nil {
                (sticks, stickFrom) = (t, p)
            } else if looks == nil {
                (looks, pointer) = (t, up(p))
            } else {
                continue
            }
            moved[ObjectIdentifier(t)] = 0
        }
    }

    public override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        onInput?()
        for t in touches {
            let p = t.location(in: self), q = t.previousLocation(in: self)
            guard let gone = moved[ObjectIdentifier(t)] else { continue }
            moved[ObjectIdentifier(t)] = gone + hypot(p.x - q.x, p.y - q.y)
            if t === sticks {
                func axis(_ d: CGFloat) -> Float { max(-1, min(1, Float(d / Self.reach))) }
                stick = SIMD2(axis(stickFrom.x - p.x), axis(stickFrom.y - p.y))
            } else if t === looks, !pinching {
                pointer = up(p)
                onDrag?(p.x - q.x, p.y - q.y)
            }
        }
    }

    public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        onInput?()
        for t in touches {
            if let gone = moved.removeValue(forKey: ObjectIdentifier(t)), gone < Self.tap, !pinching { onClick?(up(t.location(in: self))) }
            if t === sticks { (sticks, stick) = (nil, .zero) }
            if t === looks { looks = nil }
        }
    }

    public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            moved[ObjectIdentifier(t)] = nil
            if t === sticks { (sticks, stick) = (nil, .zero) }
            if t === looks { looks = nil }
        }
    }

    @objc private func pinched(_ g: UIPinchGestureRecognizer) {
        pinching = g.state == .began || g.state == .changed
        guard pinching else { return }
        onInput?()
        pointer = up(g.location(in: self))
        onPinch?(g.scale)
        g.scale = 1
    }

    // MARK: a keyboard

    public override var canBecomeFirstResponder: Bool { true }

    /// The Mac's key code for a key, of those the forest reads.
    private static let codes: [UIKeyboardHIDUsage: UInt16] = [
        .keyboardA: 0, .keyboardS: 1, .keyboardD: 2, .keyboardH: 4, .keyboardG: 5, .keyboardZ: 6, .keyboardC: 8, .keyboardB: 11,
        .keyboardQ: 12, .keyboardW: 13, .keyboardE: 14, .keyboardR: 15, .keyboardT: 17, .keyboard1: 18, .keyboard2: 19, .keyboard3: 20,
        .keyboard4: 21, .keyboard0: 29, .keyboardReturnOrEnter: 36, .keyboardL: 37, .keyboardM: 46, .keyboardSpacebar: 49,
        .keyboardEscape: 53, .keyboardLeftShift: 56, .keyboardRightShift: 56, .keypadEnter: 76, .keyboardLeftArrow: 123,
        .keyboardRightArrow: 124, .keyboardDownArrow: 125, .keyboardUpArrow: 126, .keyboardSlash: 44,
    ]

    public override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        var passed = Set<UIPress>()
        for press in presses {
            // Command shortcuts are the app's.
            guard let key = press.key, !key.modifierFlags.contains(.command), let code = Self.codes[key.keyCode] else {
                passed.insert(press)
                continue
            }
            onInput?()
            if code == 53 { releaseAll() } else { keys.insert(code) }   // Esc lets go of every key
            if code != 56 { onKey?(key.characters.lowercased(), code) }
        }
        if !passed.isEmpty { super.pressesBegan(passed, with: event) }
    }

    public override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        var passed = Set<UIPress>()
        for press in presses {
            guard let code = press.key.flatMap({ Self.codes[$0.keyCode] }) else {
                passed.insert(press)
                continue
            }
            keys.remove(code)
            onInput?()
        }
        if !passed.isEmpty { super.pressesEnded(passed, with: event) }
    }

    public override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        keys.removeAll()
        super.pressesCancelled(presses, with: event)
    }

    /// A key from a button on the screen, as if typed.
    public func press(_ code: UInt16, _ character: String = "") {
        onInput?()
        onKey?(character, code)
    }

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
                         dragging: looks != nil && !panning)
    }
}
#endif
