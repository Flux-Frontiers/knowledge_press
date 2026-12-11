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
// A keyboard's keys are told by the Mac's key codes, which ForestDrive and the app read. What each
// touch and key means is TouchInput.swift's, which `swift test` checks on a Mac; this view only
// hands it UIKit's events. The steps to check them on an iPad are in app/ios/README.md.

import MetalKit
import UIKit

public final class ForestMetalView: MTKView {
    public static let fullRate = 120, idleRate = 30

    /// The keys held down, by the Mac's key code.
    public var keys: Set<UInt16> { input.keys }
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
    public var pointer: CGPoint { input.pointer }
    /// Any touch or key, to wake the view from idle.
    public var onInput: (() -> Void)?
    /// Whether the view can be seen, told when that may have changed. Unseen (no window, or the
    /// app not in front), it is already paused: iOS allows no drawing from the background.
    public var onShown: ((Bool) -> Void)?
    /// The Mac's mouse-look; a finger always looks.
    public var mouseLook = false
    /// One finger moves the map and none drives: god's eye.
    public var panning: Bool {
        get { input.panning }
        set { input.panning = newValue }
    }

    private var active = UIApplication.shared.applicationState == .active
    private var input = TouchInput<ObjectIdentifier>()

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
    @objc public func releaseAll() { input.releaseAll() }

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

    public override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        onInput?()
        input.size = bounds.size
        for t in touches { input.began(ObjectIdentifier(t), at: t.location(in: self)) }
    }

    public override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        onInput?()
        input.size = bounds.size
        for t in touches {
            if let d = input.moved(ObjectIdentifier(t), to: t.location(in: self), from: t.previousLocation(in: self)) { onDrag?(d.x, d.y) }
        }
    }

    public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        onInput?()
        input.size = bounds.size
        for t in touches {
            if let p = input.ended(ObjectIdentifier(t), at: t.location(in: self)) { onClick?(p) }
        }
    }

    public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches { input.cancelled(ObjectIdentifier(t)) }
    }

    @objc private func pinched(_ g: UIPinchGestureRecognizer) {
        input.pinching = g.state == .began || g.state == .changed
        guard input.pinching else { return }
        onInput?()
        input.size = bounds.size
        input.pinched(at: g.location(in: self))
        onPinch?(g.scale)
        g.scale = 1
    }

    // MARK: a keyboard

    public override var canBecomeFirstResponder: Bool { true }

    /// The Mac's key code for a key, of those the forest reads.
    private static func code(_ key: UIKey) -> UInt16? { TouchKeys.codes[key.keyCode.rawValue] }

    public override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        var passed = Set<UIPress>()
        for press in presses {
            // Command shortcuts are the app's.
            guard let key = press.key, !key.modifierFlags.contains(.command), let code = Self.code(key) else {
                passed.insert(press)
                continue
            }
            onInput?()
            if input.keyDown(code) { onKey?(key.characters.lowercased(), code) }
        }
        if !passed.isEmpty { super.pressesBegan(passed, with: event) }
    }

    public override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        var passed = Set<UIPress>()
        for press in presses {
            guard let code = press.key.flatMap(Self.code) else {
                passed.insert(press)
                continue
            }
            input.keyUp(code)
            onInput?()
        }
        if !passed.isEmpty { super.pressesEnded(passed, with: event) }
    }

    public override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        input.keysCancelled()
        super.pressesCancelled(presses, with: event)
    }

    /// A key from a button on the screen, as if typed.
    public func press(_ code: UInt16, _ character: String = "") {
        onInput?()
        onKey?(character, code)
    }

    /// The left thumb and the held keys as the game reads them (TouchInput.cartInput).
    ///
    /// :param dragged: Radians dragged since the last frame.
    public func cartInput(dragged: SIMD2<Float>) -> CartInput { input.cartInput(dragged: dragged) }
}
#endif
