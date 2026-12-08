// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// When an in-app event is on (events.ts): set pieces staged on the landing field for a dated window,
// to match an App Store in-app event. web/tests/events.test.mjs works out the tests' fixture with
// the game, the booked windows too, so a window booked there has to be booked here.

import Foundation

public struct ForestStaging: Decodable, Equatable, Sendable {
    public let id: String
    /// First and last day, by the Mac's clock, both included: "YYYY-MM-DD".
    public let start, end: String

    /// The booked windows.
    public static let booked: [ForestStaging] = []

    /// The event on at a moment, or nil.
    public static func on(_ now: Date, _ events: [ForestStaging] = booked, calendar: Calendar = .current) -> String? {
        let c = calendar.dateComponents([.year, .month, .day], from: now)
        let day = String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
        return events.first { $0.start <= day && day <= $0.end }?.id
    }
}
