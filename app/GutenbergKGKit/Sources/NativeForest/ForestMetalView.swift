#if os(macOS)
// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The view the forest is drawn in: held keys, drags and scrolls, and whether it can be seen.
// The app's Forest tab (ForestDrive) and app/ForestViewer both use it.

import AppKit
import MetalKit
import os

public final class ForestMetalView: MTKView {
    public static let fullRate = 120, idleRate = 30

    /// The keys held down, by key code. A key macOS says is up is let go of here, though its
    /// keyUp never came.
    public var keys: Set<UInt16> {
        dropReleased()
        return held
    }
    private var held = Set<UInt16>()
    /// Whether macOS has told us of a key held down, so that its answer is believed when it says one is up.
    /// Some Macs may answer "up" for every key; then the keyUp events alone decide.
    private var keyStateWorks = false
    private var lastAsked = 0.0
    private static let log = Logger(subsystem: "com.fluxfrontiers.forest", category: "keys")
    /// A key pressed: its character in lower case, and its key code.
    public var onKey: ((String, UInt16) -> Void)?
    public var onDrag: ((CGFloat, CGFloat) -> Void)?
    public var onScroll: ((CGFloat) -> Void)?
    public var onSwipe: ((CGFloat, CGFloat) -> Void)?
    /// A click that was not a drag, in points from the view's lower left.
    public var onClick: ((CGPoint) -> Void)?
    private var pressedAt: CGPoint?
    /// A pinch, as the size it grows things to.
    public var onPinch: ((CGFloat) -> Void)?
    /// The pointer, in points from the view's lower left.
    public var pointer: CGPoint { window.map { convert($0.mouseLocationOutsideOfEventStream, from: nil) } ?? .zero }
    /// Any key, mouse or scroll event, to wake the view from idle.
    public var onInput: (() -> Void)?
    /// Whether the view can be seen, told when that may have changed. Unseen (no window, or one
    /// minimized or covered), it is already paused.
    public var onShown: ((Bool) -> Void)?
    /// Mouse-look: the cursor is hidden and held still, and every move turns the camera.
    public var mouseLook = false {
        didSet {
            guard mouseLook != oldValue else { return }
            if mouseLook { NSCursor.hide() } else { NSCursor.unhide() }
            CGAssociateMouseAndMouseCursorPosition(mouseLook ? 0 : 1)
        }
    }

    public override init(frame: CGRect, device: MTLDevice?) {
        super.init(frame: frame, device: device)
        colorPixelFormat = .bgra8Unorm_srgb
        depthStencilPixelFormat = .invalid   // the forest renders offscreen with its own depth
        clearDepth = 0
        preferredFramesPerSecond = Self.fullRate
        framebufferOnly = false   // the upscaler copies into the drawable
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("not in a nib") }

    /// Lets go of every key and leaves mouse-look, as the game's input.ts does on blur. A key
    /// released while the window is not key, or while Command is down, sends no keyUp here.
    @objc public func releaseAll() {
        held.removeAll()
        mouseLook = false
    }

    public var isShown: Bool { window?.occlusionState.contains(.visible) ?? false }

    @objc private func shownChanged() {
        if !isShown { isPaused = true }
        onShown?(isShown)
    }

    public override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        let center = NotificationCenter.default
        center.removeObserver(self, name: NSWindow.didChangeOcclusionStateNotification, object: nil)
        center.removeObserver(self, name: NSWindow.didResignKeyNotification, object: nil)
        releaseAll()
        if let window {
            window.acceptsMouseMovedEvents = true
            center.addObserver(self, selector: #selector(shownChanged), name: NSWindow.didChangeOcclusionStateNotification, object: window)
            center.addObserver(self, selector: #selector(releaseAll), name: NSWindow.didResignKeyNotification, object: window)
            // Once the click that brought the view here is over, or a sidebar keeps the keys.
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.window?.makeFirstResponder(self)
            }
        }
        shownChanged()
    }

    public override var acceptsFirstResponder: Bool { true }
    public override func resignFirstResponder() -> Bool {
        releaseAll()
        return super.resignFirstResponder()
    }
    public override func keyDown(with e: NSEvent) {
        onInput?()
        // Command shortcuts are the menu's, and their keys' keyUp never comes.
        if e.modifierFlags.contains(.command) { return }
        if e.keyCode == 53 { releaseAll() } else { held.insert(e.keyCode) }   // Esc lets go of every key
        if !e.isARepeat, let c = e.charactersIgnoringModifiers?.lowercased() { onKey?(c, e.keyCode) }
    }
    public override func keyUp(with e: NSEvent) { held.remove(e.keyCode); onInput?() }

    /// Lets go of a key macOS says is up, at most every 50 ms. Shift is flagsChanged's.
    private func dropReleased() {
        let now = CACurrentMediaTime()
        guard !held.isEmpty, now - lastAsked > 0.05 else { return }
        lastAsked = now
        for k in held where k != 56 {
            if CGEventSource.keyState(.combinedSessionState, key: CGKeyCode(k)) {
                keyStateWorks = true
            } else if keyStateWorks {
                held.remove(k)
                Self.log.notice("key \(k, privacy: .public) was up, but its keyUp never came: let go of it")
            }
        }
    }
    public override func flagsChanged(with e: NSEvent) {
        onInput?()
        // With Command down, keys let go send no keyUp: stop rather than run on.
        if e.modifierFlags.contains(.command) { held.removeAll() }
        if e.modifierFlags.contains(.shift) { held.insert(56) } else { held.remove(56) }
    }
    public override func mouseDown(with e: NSEvent) { pressedAt = e.locationInWindow }
    public override func mouseUp(with e: NSEvent) {
        let p = e.locationInWindow
        if let at = pressedAt, hypot(p.x - at.x, p.y - at.y) < 4 { onClick?(convert(p, from: nil)) }
        pressedAt = nil
    }
    public override func mouseDragged(with e: NSEvent) { onInput?(); onDrag?(e.deltaX, e.deltaY) }
    public override func magnify(with e: NSEvent) { onInput?(); onPinch?(1 + e.magnification) }
    public override func mouseMoved(with e: NSEvent) { if mouseLook { onInput?(); onDrag?(e.deltaX, e.deltaY) } }
    /// A trackpad's two-finger scroll turns the camera, like a drag; a mouse wheel changes speed.
    public override func scrollWheel(with e: NSEvent) {
        onInput?()
        if e.hasPreciseScrollingDeltas {
            if e.momentumPhase.isEmpty { onSwipe?(-e.scrollingDeltaX, -e.scrollingDeltaY) }
        } else {
            onScroll?(e.scrollingDeltaY)
        }
    }

    /// The held keys as the game reads them (input.ts): W/S drive, A/D steer, Shift boosts, Space
    /// brakes, the arrows look around.
    ///
    /// :param dragged: Radians dragged since the last frame.
    public func cartInput(dragged: SIMD2<Float>) -> CartInput {
        func axis(_ plus: UInt16, _ minus: UInt16) -> Float { (keys.contains(plus) ? 1 : 0) - (keys.contains(minus) ? 1 : 0) }
        return CartInput(throttle: axis(13, 1), steer: axis(0, 2), boost: keys.contains(56), brake: keys.contains(49),
                         look: axis(123, 124), pitch: axis(126, 125), dragLook: dragged.x, dragPitch: dragged.y,
                         // The buttons are the whole Mac's: one held in another app is no drag here.
                         dragging: mouseLook || window?.isKeyWindow == true && NSEvent.pressedMouseButtons & 1 != 0)
    }
}
#endif
