// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.

#if os(macOS)
    import Carbon.HIToolbox
    import CoreGraphics
    import Testing
    import simd

    @testable import NativeForest

    /// What fingers and keys mean on an iPad (TouchInput.swift), driven here as ForestTouchView.swift
    /// drives it from UIKit: each touch by an id, in the view's points, y down.
    ///
    /// These run on a Mac, so they cannot check UIKit's side: which events arrive, and in what order.
    /// That needs an iPad; the steps are in app/ios/README.md, "Checking touch on an iPad".
    struct ForestTouchTests {
        /// An iPad Pro 11" in landscape, points.
        private static func pad(panning: Bool = false) -> TouchInput<Int> {
            var input = TouchInput<Int>()
            input.size = CGSize(width: 1210, height: 834)
            input.panning = panning
            return input
        }

        private static let left = CGPoint(x: 200, y: 600), right = CGPoint(x: 900, y: 400)

        private static func cart(_ input: TouchInput<Int>) -> CartInput { input.cartInput(dragged: .zero) }

        // MARK: the left thumb

        @Test func aThumbOnTheLeftDrives() {
            var input = Self.pad()
            input.began(1, at: Self.left)
            _ = input.moved(1, to: CGPoint(x: 200, y: 560), from: Self.left)
            #expect(input.stick == SIMD2(0, 0.5))   // 40 of 80 points up: half throttle
            #expect(Self.cart(input).throttle == 0.5)
            #expect(!input.looking)
        }

        @Test func theStickIsFullAtEightyPointsAndNoFurther() {
            var input = Self.pad()
            input.began(1, at: Self.left)
            _ = input.moved(1, to: CGPoint(x: 50, y: 900), from: Self.left)
            #expect(input.stick == SIMD2(1, -1))   // 150 left, 300 down: both clamped
        }

        @Test func theThumbReadsAsTheKeysDo() {
            // Up is W, back is S, left is A, right is D: the thumb and the keys must agree on signs.
            let moves: [(CGPoint, UInt16)] = [(CGPoint(x: 200, y: 520), 13), (CGPoint(x: 200, y: 680), 1),
                                              (CGPoint(x: 120, y: 600), 0), (CGPoint(x: 280, y: 600), 2)]
            for (to, key) in moves {
                var thumb = Self.pad(), keys = Self.pad()
                thumb.began(1, at: Self.left)
                _ = thumb.moved(1, to: to, from: Self.left)
                _ = keys.keyDown(key)
                let a = Self.cart(thumb), b = Self.cart(keys)
                #expect(a.throttle == b.throttle && a.steer == b.steer, "key \(key)")
            }
        }

        @Test func thumbAndKeyTogetherStillClamp() {
            var input = Self.pad()
            input.began(1, at: Self.left)
            _ = input.moved(1, to: CGPoint(x: 200, y: 520), from: Self.left)
            _ = input.keyDown(13)
            #expect(Self.cart(input).throttle == 1)
            _ = input.keyDown(1)   // W and S cancel, leaving the thumb
            #expect(Self.cart(input).throttle == 1)
            input.keyUp(13)
            #expect(Self.cart(input).throttle == 0)
        }

        @Test func liftingTheThumbStops() {
            var input = Self.pad()
            input.began(1, at: Self.left)
            _ = input.moved(1, to: CGPoint(x: 200, y: 520), from: Self.left)
            let tapped = input.ended(1, at: CGPoint(x: 200, y: 520))
            #expect(tapped == nil)   // it went 80 points: no tap
            #expect(input.stick == .zero)
        }

        // MARK: the finger that looks

        @Test func aFingerOnTheRightLooks() {
            var input = Self.pad()
            input.began(2, at: Self.right)
            #expect(input.looking && input.stick == .zero)
            #expect(input.pointer == CGPoint(x: 900, y: 434))   // y up, from the bottom
            let d = input.moved(2, to: CGPoint(x: 930, y: 390), from: Self.right)
            #expect(d == CGPoint(x: 30, y: -10))
            #expect(input.pointer == CGPoint(x: 930, y: 444))
            #expect(Self.cart(input).dragging)
        }

        @Test func theStickMovingDoesNotLook() {
            var input = Self.pad()
            input.began(1, at: Self.left)
            let look = input.moved(1, to: CGPoint(x: 200, y: 560), from: Self.left)
            #expect(look == nil)
        }

        @Test func aSecondFingerOnTheLeftLooks() {
            var input = Self.pad()
            input.began(1, at: Self.left)
            input.began(2, at: CGPoint(x: 300, y: 300))
            #expect(input.looking)
            let look = input.moved(2, to: CGPoint(x: 310, y: 300), from: CGPoint(x: 300, y: 300))
            #expect(look == CGPoint(x: 10, y: 0))
        }

        @Test func aThirdFingerIsIgnored() {
            var input = Self.pad()
            input.began(1, at: Self.left)
            input.began(2, at: Self.right)
            input.began(3, at: CGPoint(x: 1000, y: 200))
            let look = input.moved(3, to: CGPoint(x: 1010, y: 200), from: CGPoint(x: 1000, y: 200))
            #expect(look == nil)
            let tapped = input.ended(3, at: CGPoint(x: 1000, y: 200))
            #expect(tapped == nil)   // and does not tap
        }

        // MARK: taps

        @Test func aStillFingerTaps() {
            var input = Self.pad()
            input.began(2, at: Self.right)
            _ = input.moved(2, to: CGPoint(x: 906, y: 400), from: Self.right)
            let tapped = input.ended(2, at: CGPoint(x: 906, y: 400))
            #expect(tapped == CGPoint(x: 906, y: 434))
            #expect(!input.looking)
        }

        @Test func theLeftThumbTapsToo() {
            var input = Self.pad()
            input.began(1, at: Self.left)
            let tapped = input.ended(1, at: Self.left)
            #expect(tapped == CGPoint(x: 200, y: 234))
        }

        @Test func aWiggleThatComesBackIsNotATap() {
            // The tap is told by how far the finger went, not where it ended.
            var input = Self.pad()
            input.began(2, at: Self.right)
            let out = CGPoint(x: 906, y: 400)
            _ = input.moved(2, to: out, from: Self.right)
            _ = input.moved(2, to: Self.right, from: out)
            let tapped = input.ended(2, at: Self.right)
            #expect(tapped == nil)
        }

        @Test func aCancelledFingerDoesNotTap() {
            var input = Self.pad()
            input.began(1, at: Self.left)
            input.began(2, at: Self.right)
            _ = input.moved(1, to: CGPoint(x: 200, y: 560), from: Self.left)
            input.cancelled(1)
            input.cancelled(2)
            #expect(input.stick == .zero && !input.looking)
            let tapped = input.ended(2, at: Self.right)
            #expect(tapped == nil)
        }

        // MARK: pinching

        @Test func aPinchNeitherLooksNorTaps() {
            var input = Self.pad()
            input.began(2, at: Self.right)
            input.pinching = true
            input.pinched(at: CGPoint(x: 600, y: 417))
            #expect(input.pointer == CGPoint(x: 600, y: 417))
            let look = input.moved(2, to: CGPoint(x: 902, y: 400), from: Self.right)
            #expect(look == nil)
            let tapped = input.ended(2, at: CGPoint(x: 902, y: 400))
            #expect(tapped == nil)
        }

        // MARK: god's eye

        @Test func inGodsEyeNoFingerDrives() {
            var input = Self.pad(panning: true)
            input.began(1, at: Self.left)
            #expect(input.looking)
            _ = input.moved(1, to: CGPoint(x: 200, y: 520), from: Self.left)
            #expect(input.stick == .zero)
            #expect(!Self.cart(input).dragging)   // the drag moves the map, not the view
        }

        @Test func godsEyeLetsGoOfFingersButNotKeys() {
            var input = Self.pad()
            _ = input.keyDown(13)
            input.began(1, at: Self.left)
            _ = input.moved(1, to: CGPoint(x: 200, y: 560), from: Self.left)
            input.panning = true
            #expect(input.stick == .zero && input.keys == [13])
            // The finger still down is forgotten: it neither moves anything nor taps.
            let look = input.moved(1, to: CGPoint(x: 200, y: 559), from: CGPoint(x: 200, y: 560))
            #expect(look == nil)
            let tapped = input.ended(1, at: CGPoint(x: 200, y: 559))
            #expect(tapped == nil)
        }

        @Test func settingGodsEyeAgainKeepsTheFingers() {
            var input = Self.pad(panning: true)
            input.began(2, at: Self.right)
            input.panning = true
            #expect(input.looking)
        }

        // MARK: a keyboard

        @Test func escLetsGoOfEverything() {
            var input = Self.pad()
            _ = input.keyDown(13)
            input.began(1, at: Self.left)
            input.began(2, at: Self.right)
            let told = input.keyDown(53)
            #expect(told)   // the app still hears Esc
            #expect(input.keys.isEmpty && input.stick == .zero && !input.looking)
        }

        @Test func shiftIsHeldButNotTold() {
            var input = Self.pad()
            let told = input.keyDown(56)
            #expect(!told)
            #expect(input.keys == [56] && Self.cart(input).boost)
        }

        @Test func cancelledKeysLetGoOfKeysOnly() {
            var input = Self.pad()
            _ = input.keyDown(49)
            input.began(2, at: Self.right)
            input.keysCancelled()
            #expect(input.keys.isEmpty && input.looking)
        }

        @Test func theKeysTheGameReads() {
            var input = Self.pad()
            for key in [UInt16(49), 123, 126] { _ = input.keyDown(key) }
            let c = Self.cart(input)
            #expect(c.brake && !c.boost && c.look == 1 && c.pitch == 1)
            #expect(input.cartInput(dragged: SIMD2(0.25, -0.5)).dragLook == 0.25)
        }

        /// Each key by its USB HID usage, as UIKit names it (UIKeyConstants.h), against the Mac's
        /// key code from Carbon. A slip in either column of TouchKeys.codes shows here.
        @Test func hidUsagesMapToTheMacsKeyCodes() {
            let expected: [Int: Int] = [
                0x04: kVK_ANSI_A, 0x16: kVK_ANSI_S, 0x07: kVK_ANSI_D, 0x0B: kVK_ANSI_H, 0x0A: kVK_ANSI_G,
                0x1D: kVK_ANSI_Z, 0x06: kVK_ANSI_C, 0x05: kVK_ANSI_B, 0x14: kVK_ANSI_Q, 0x1A: kVK_ANSI_W,
                0x08: kVK_ANSI_E, 0x15: kVK_ANSI_R, 0x17: kVK_ANSI_T, 0x0F: kVK_ANSI_L, 0x10: kVK_ANSI_M,
                0x1E: kVK_ANSI_1, 0x1F: kVK_ANSI_2, 0x20: kVK_ANSI_3, 0x21: kVK_ANSI_4, 0x27: kVK_ANSI_0,
                0x28: kVK_Return, 0x58: kVK_ANSI_KeypadEnter, 0x29: kVK_Escape, 0x2C: kVK_Space,
                0xE1: kVK_Shift, 0xE5: kVK_Shift, 0x38: kVK_ANSI_Slash,
                0x50: kVK_LeftArrow, 0x4F: kVK_RightArrow, 0x51: kVK_DownArrow, 0x52: kVK_UpArrow,
            ]
            #expect(TouchKeys.codes.mapValues(Int.init) == expected)
        }
    }
#endif
