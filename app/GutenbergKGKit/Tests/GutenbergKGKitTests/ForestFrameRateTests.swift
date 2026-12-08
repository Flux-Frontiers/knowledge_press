// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The debug-only switch that lets the Mac forest draw faster than 60 fps.

import Foundation
import Testing
import WebKit

@testable import KnowledgePressUI

#if DEBUG && os(macOS)
    /// Skipped where this OS's WebKit has no such flag: then the switch does
    /// nothing, and there is nothing to check.
    @Suite(
        "Forest frame rate",
        .enabled { await MainActor.run { ForestHost.frameRateCapFeature() != nil } })
    @MainActor
    struct ForestFrameRateTests {

        /// Whether WebKit's 60 fps cap is on for these preferences.
        private func capIsOn(_ preferences: WKPreferences) throws -> Bool {
            let cap = try #require(ForestHost.frameRateCapFeature())
            let isEnabled = NSSelectorFromString("_isEnabledForFeature:")
            try #require(preferences.responds(to: isEnabled))
            typealias Getter = @convention(c) (AnyObject, Selector, AnyObject) -> Bool
            return unsafeBitCast(preferences.method(for: isEnabled), to: Getter.self)(
                preferences, isEnabled, cap)
        }

        @Test("WebKit's cap is on unless the switch is")
        func offByDefault() throws {
            let preferences = WKPreferences()
            #expect(try capIsOn(preferences))
            ForestHost.liftFrameRateCap(preferences, when: false)
            #expect(try capIsOn(preferences))
        }

        @Test("The switch turns WebKit's cap off")
        func switchedOn() throws {
            let preferences = WKPreferences()
            ForestHost.liftFrameRateCap(preferences, when: true)
            #expect(try !capIsOn(preferences))
        }

        @Test("The switch reads its defaults key, which is unset")
        func readsTheDefault() throws {
            #expect(!UserDefaults.standard.bool(forKey: ForestHost.fullFrameRateKey))
            let preferences = WKPreferences()
            ForestHost.liftFrameRateCap(preferences)
            #expect(try capIsOn(preferences))
        }
    }
#endif
