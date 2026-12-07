// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.

import Foundation
import Testing

@testable import GutenbergKGKit

struct ForestMapTests {
    @Test func theMapReadsItsManifestNorthUp() throws {
        let json = """
            {"map": {"rings": [60], "groves": [{"genre": "g", "label": "G", "color": "#c45c4a", "x": 100, "z": -100,
             "radius": 100, "stand": {"x": 80, "z": -80, "yaw": 0.5, "genre": "g"}}], "exhibits": []}}
            """
        let map = try JSONDecoder().decode(ForestMap.self, from: Data(json.utf8))
        #expect(map.point(map.groves[0].x, map.groves[0].z, size: 160) == CGPoint(x: 120, y: 40))
        #expect(map.point(-900, 0, size: 160) == CGPoint(x: 0, y: 80))
        #expect(map.groves[0].stand.yaw == 0.5)
        // An export from before the minimap.
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(ForestMap.self, from: Data("{}".utf8)) }
    }
}
