// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The New Year's sign on the corpus redwood (newYearDrop.ts, YearSign.tsx): the year down the bare
// trunk, and a sunburst that comes down from the top, a notch a second, and lights it at midnight.
// Up from 6 PM on New Year's Eve through New Year's Day. Art Techno (~/repos/art_techno,
// docs/STYLE.md): the sun is a processor, lines run at 0, 45 and 90 degrees, and every one ends in
// a pad.

import Foundation
import simd

enum YearSign {
    /// Each digit's strokes, on a grid 4 wide and 6 tall, from the bottom left.
    static let digits: [[[SIMD2<Float>]]] = strokes.map { $0.map { line in stride(from: 0, to: line.count, by: 2).map { SIMD2(Float(line[$0]), Float(line[$0 + 1])) } } }
    /// x then y, point after point.
    private static let strokes: [[[Int]]] = [
        [[1, 0, 3, 0, 4, 1, 4, 5, 3, 6, 1, 6, 0, 5, 0, 1, 1, 0]],
        [[1, 5, 2, 6, 2, 0], [1, 0, 3, 0]],
        [[0, 5, 1, 6, 3, 6, 4, 5, 4, 4, 0, 0, 4, 0]],
        [[0, 6, 4, 6, 2, 4, 3, 4, 4, 3, 4, 1, 3, 0, 1, 0, 0, 1]],
        [[3, 0, 3, 6, 0, 3, 0, 2, 4, 2]],
        [[4, 6, 0, 6, 0, 4, 3, 4, 4, 3, 4, 1, 3, 0, 1, 0, 0, 1]],
        [[4, 6, 3, 6, 0, 3, 0, 1, 1, 0, 3, 0, 4, 1, 4, 2, 3, 3, 0, 3]],
        [[0, 6, 4, 6, 4, 5, 2, 3, 2, 0]],
        [[1, 3, 0, 4, 0, 5, 1, 6, 3, 6, 4, 5, 4, 4, 3, 3, 1, 3, 0, 2, 0, 1, 1, 0, 3, 0, 4, 1, 4, 2, 3, 3]],
        [[0, 0, 1, 0, 4, 3, 4, 5, 3, 6, 1, 6, 0, 5, 0, 4, 1, 3, 4, 3]],
    ]

    /// The year on the sign, or nil when it is down: the coming one on New Year's Eve from 6 PM, then
    /// the new one for its first day.
    static func year(_ now: Date, calendar: Calendar = .current) -> Int? {
        let c = calendar.dateComponents([.year, .month, .day, .hour], from: now)
        if c.month == 12, c.day == 31, c.hour! >= 18 { return c.year! + 1 }
        return c.month == 1 && c.day == 1 ? c.year : nil
    }

    /// The year to put up: the sign's own, or the next one for a full show tried on another day.
    static func shown(_ now: Date, tried: Bool, calendar: Calendar = .current) -> Int? {
        year(now, calendar: calendar) ?? (tried ? calendar.component(.year, from: now) + 1 : nil)
    }

    /// How far into the drop the sign is, in seconds: the show's own time once one has played; with
    /// none, not begun until 2 AM, when the last can start, and over after.
    static func time(_ now: Date, show: Double?, calendar: Calendar = .current) -> Float {
        if let show { return Float(show) }
        let c = calendar.dateComponents([.month, .hour], from: now)
        return c.month == 1 && c.hour! >= 2 ? .infinity : 0
    }

    /// How far down the sunburst is, 0 to 1: ten notches, each a quick slide on the second.
    static func dropped(_ t: Float) -> Float {
        let lit = Float(NewYear.lit)
        if t >= lit { return 1 }
        let notch = floorf(t)
        return (notch + simd_smoothstep(0, 1, (t - notch) / 0.6)) / lit
    }

    /// How brightly digit `i` from the top is lit, 0 to 1: one after another, from midnight.
    static func light(_ t: Float, digit i: Int) -> Float {
        simd_clamp((t - Float(NewYear.lit) - Float(i) * 0.12) / 0.1, 0, 1)
    }

    /// The height to watch during the drop: the sunburst on its way down, the year as it lights, then
    /// up to the top for the great shell; nil once that has gone up.
    ///
    /// :param top: The sunburst's height before the drop.
    /// :param sign: The middle of the year's.
    static func gaze(top: Float, sign: Float, _ t: Float) -> Float? {
        let lit = Float(NewYear.lit), shell = Float(NewYear.shell)
        if t > shell + 2 { return nil }
        let up = simd_clamp((t - lit - 1.2) / (shell - lit - 1.2), 0, 1)
        if up > 0 { return sign + (top - sign) * simd_smoothstep(0, 1, up) }
        return top + (sign - top) * min(1, t / lit)
    }
}
