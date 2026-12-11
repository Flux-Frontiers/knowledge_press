// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.

#if os(macOS)
    import Foundation
    import Testing
    import simd

    @testable import NativeForest

    /// The simpler outlines the iPad draws for far leaves (LeafShapes.swift), for every species the
    /// export has. A broadleaf keeps its area exactly; a conifer's shoot keeps a share of its needles.
    struct ForestLeafShapesTests {
        private struct Fixture: Decodable {
            struct Shape: Decodable { let xy: [Float], index: [UInt32] }
            let shapes: [String: Shape]
        }

        private static func shapes() throws -> [(name: String, shape: LeafShapes.Shape)] {
            let url = try #require(Bundle.module.url(forResource: "forest_leaf_shapes", withExtension: "json", subdirectory: "Fixtures"))
            let fixture = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
            return fixture.shapes.sorted { $0.key < $1.key }.map { ($0.key, ($0.value.xy, $0.value.index)) }
        }

        private static func reach(_ s: LeafShapes.Shape) -> Float { s.xy.map(abs).max() ?? 0 }

        @Test func everySpeciesIsThere() throws {
            let names = try Self.shapes().map(\.name)
            #expect(names == ["birch", "blackthorn", "chestnut", "douglas", "fir", "maple", "oak", "pine", "plane", "poplar", "willow"])
        }

        @Test func simplerOutlinesAreWholeTriangleLists() throws {
            for (name, shape) in try Self.shapes() {
                let simple = LeafShapes.simpler(shape)
                for (level, s) in [("mid", simple.mid), ("far", simple.far)] {
                    #expect(s.xy.count % 2 == 0 && s.index.count % 3 == 0 && !s.index.isEmpty, "\(name) \(level)")
                    // An index past the points is what a GPU reads as garbage.
                    #expect(s.index.allSatisfy { Int($0) < s.xy.count / 2 }, "\(name) \(level)")
                    #expect(s.xy.allSatisfy { $0.isFinite }, "\(name) \(level)")
                }
            }
        }

        @Test func fartherIsFewerTriangles() throws {
            for (name, shape) in try Self.shapes() {
                let simple = LeafShapes.simpler(shape)
                #expect(simple.mid.index.count < shape.index.count, "\(name)")
                #expect(simple.far.index.count < simple.mid.index.count, "\(name)")
            }
        }

        @Test func areaStaysSoTheCanopyKeepsItsDensity() throws {
            for (name, shape) in try Self.shapes() {
                let simple = LeafShapes.simpler(shape), full = LeafShapes.area(shape)
                let broadleaf = shape.index.count / 3 == shape.xy.count / 2 - 2
                // A shoot's needles are dropped whole, so its area comes out near, not equal: pine's far
                // one is 17% larger.
                let slack: Float = broadleaf ? 1e-3 : 0.2
                for s in [simple.mid, simple.far] {
                    #expect(abs(LeafShapes.area(s) / full - 1) <= slack, "\(name): \(LeafShapes.area(s)) against \(full)")
                }
            }
        }

        @Test func simplerOutlinesStayNearTheLeaf() throws {
            for (name, shape) in try Self.shapes() {
                let simple = LeafShapes.simpler(shape)
                // The plane's four-point far outline reaches farthest: 1.38 times the leaf.
                #expect(Self.reach(simple.mid) <= Self.reach(shape) * 1.5, "\(name)")
                #expect(Self.reach(simple.far) <= Self.reach(shape) * 1.5, "\(name)")
            }
        }
    }
#endif
