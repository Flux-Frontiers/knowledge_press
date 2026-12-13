// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// The forest as Metal ray-tracing acceleration structures, for sun shadows.
//
// Two levels, as the sprays are drawn: one primitive structure per spray prototype
// (species x variant, all N leaves in the passage leaf's frame) and one per bark mesh;
// one instance per passage leaf with its position plus lift, quaternion and uniform
// scale. Shadows always use the full spray, whatever tier the camera draws it at, so
// a spray's shadow does not change as you walk toward it. Built once at load; with wind,
// the renderer moves the spray instances each frame and refits the instance structure.
// The sprays are instances 0..<sprays.count. The exhibits come last: their still parts in world
// space, and one instance per moving group, which the renderer moves each frame.

import Metal
import simd

final class RayScene {
    let tlas: MTLAccelerationStructure
    /// Every primitive structure the instances use; the render encoder must declare them.
    let blas: [MTLAccelerationStructure]
    let triangles: Int
    /// The instance descriptors (MTLAccelerationStructureInstanceDescriptor), which the wind rewrites.
    let instances: MTLBuffer
    /// Per exhibit, per moving node: its instance's index, or -1 when it has nothing that casts.
    let exhibitInstances: [[Int]]
    /// Per exhibit, its still parts' instance, or -1.
    let exhibitStill: [Int]
    /// Each tree's bark, in the order of `ForestExport.growth`; the redwood's needle cards, with room for a few more.
    let trees: [Int]
    let cards: Range<Int>
    /// The rocks, in the order of `ForestExport.rocks`.
    let rocks: Range<Int>
    private var redwoodParts: (MTLPrimitiveAccelerationStructureDescriptor, MTLAccelerationStructure)?
    /// The cart's load: its instance, or -1 with no cart, and its structure, big enough for a full cart.
    let load: Int
    private var loadParts: (MTLPrimitiveAccelerationStructureDescriptor, MTLAccelerationStructure)?
    private let top: MTLInstanceAccelerationStructureDescriptor
    private let refitScratch: MTLBuffer

    init(device: MTLDevice, queue: MTLCommandQueue, export: ForestExport, exhibits: [Exhibit], mortars: [MeshArrays]) throws {
        guard device.supportsRaytracing else { throw ExportError(description: "this GPU has no ray tracing") }
        let N = export.perLeaf
        var structures: [MTLAccelerationStructure] = []
        var descriptors: [MTLAccelerationStructureInstanceDescriptor] = []
        var triangles = 0

        func buffer<T>(_ a: [T]) -> MTLBuffer {
            a.withUnsafeBytes { device.makeBuffer(bytes: $0.baseAddress!, length: max($0.count, 16), options: .storageModeShared)! }
        }
        // Collected, then built in one command buffer.
        var pending: [(MTLPrimitiveAccelerationStructureDescriptor, MTLAccelerationStructure)] = []
        func primitive(pos: [Float], index: [UInt32], opaque: Bool = true) -> Int { primitive(vertices: buffer(pos), index: index, opaque: opaque) }
        func primitive(vertices: MTLBuffer, index: [UInt32], opaque: Bool = true) -> Int {
            let g = MTLAccelerationStructureTriangleGeometryDescriptor()
            g.vertexBuffer = vertices
            g.vertexStride = 12
            g.vertexFormat = .float3
            g.indexBuffer = buffer(index)
            g.indexType = .uint32
            g.triangleCount = index.count / 3
            g.opaque = opaque
            let d = MTLPrimitiveAccelerationStructureDescriptor()
            d.geometryDescriptors = [g]
            let sizes = device.accelerationStructureSizes(descriptor: d)
            let a = device.makeAccelerationStructure(size: sizes.accelerationStructureSize)!
            pending.append((d, a))
            structures.append(a)
            triangles += index.count / 3
            return structures.count - 1
        }
        func instance(_ m: simd_float4x4, _ index: Int, opaque: Bool = true) {
            var d = MTLAccelerationStructureInstanceDescriptor()
            let c = m.columns
            d.transformationMatrix = MTLPackedFloat4x3(columns: (
                MTLPackedFloat3Make(c.0.x, c.0.y, c.0.z), MTLPackedFloat3Make(c.1.x, c.1.y, c.1.z),
                MTLPackedFloat3Make(c.2.x, c.2.y, c.2.z), MTLPackedFloat3Make(c.3.x, c.3.y, c.3.z)))
            d.options = opaque ? .opaque : .nonOpaque
            // Mask 1: opaque leaves and bark. Mask 2: the needle cards, tested against their texture.
            d.mask = opaque ? 1 : 2
            d.accelerationStructureIndex = UInt32(index)
            descriptors.append(d)
        }

        // Spray prototypes: every leaf's outline placed in the passage leaf's frame.
        var protoIndex: [Int] = []
        for (si, name) in export.species.enumerated() {
            guard let shape = export.shapes[name] else { throw ExportError(description: "no leaf shape for \(name)") }
            let nv = shape.xy.count / 2
            for v in 0..<export.variants {
                var pos: [Float] = [], index: [UInt32] = []
                let n = export.drawn[si]
                pos.reserveCapacity(n * nv * 3)
                for r in 0..<n {
                    let p = export.protos[(si * export.variants + v) * N + r]
                    let q = simd_quatf(ix: p.quat.x, iy: p.quat.y, iz: p.quat.z, r: p.quat.w)
                    let base = UInt32(pos.count / 3)
                    for i in 0..<nv {
                        let local = q.act(SIMD3(shape.xy[i * 2] * p.scale.x, shape.xy[i * 2 + 1] * p.scale.y, 0))
                        pos += [p.posShade.x + local.x, p.posShade.y + local.y, p.posShade.z + local.z]
                    }
                    index += shape.index.map { $0 + base }
                }
                protoIndex.append(primitive(pos: pos, index: index))
            }
        }
        for s in export.sprays {
            let q = simd_quatf(ix: s.quat.x, iy: s.quat.y, iz: s.quat.z, r: s.quat.w)
            let scale = s.posScale.w
            var m = simd_float4x4(q)
            m.columns.0 *= scale; m.columns.1 *= scale; m.columns.2 *= scale
            m.columns.3 = SIMD4(s.posScale.x, s.posScale.y, s.posScale.z, 1)
            instance(m, protoIndex[Int(s.proto)])
        }
        // Bark, in world space already.
        for g in export.groves {
            guard export.growth.isEmpty, let b = g.bark, !b.index.isEmpty else { continue }
            instance(matrix_identity_float4x4, primitive(pos: b.pos, index: b.index))
        }
        // A tree at a time, so the timeline can hide one.
        let vertices = export.growth.isEmpty ? [:] : Dictionary(uniqueKeysWithValues: export.groves.compactMap { g in g.bark.map { (g.id, ($0, buffer($0.pos))) } })
        trees = export.growth.map { t in
            let (b, pos) = vertices[t.grove]!
            instance(matrix_identity_float4x4, primitive(vertices: pos, index: Array(b.index[t.bark])))
            return descriptors.count - 1
        }
        if let r = export.redwoodBark {
            // Room for a few more triangles than the full redwood's: a younger one's limbs can divide finer.
            let room = Array(repeating: UInt32(0), count: export.growth.isEmpty ? 0 : r.index.count / 30 * 3)
            instance(matrix_identity_float4x4, primitive(pos: r.pos, index: r.index + room))
            redwoodParts = pending.last
        }
        // Rocks cast shadows, as in the game; grass does not.
        let firstRock = descriptors.count
        if let rock = export.rockMesh, !export.rocks.isEmpty {
            let ri = primitive(pos: rock.pos, index: rock.index)
            for r in export.rocks { instance(Self.place(r), ri) }
        }
        rocks = firstRock..<descriptors.count
        for m in mortars { instance(matrix_identity_float4x4, primitive(pos: m.pos, index: m.index)) }
        let fence = Fence.mesh(world: export.worldRadius), panel = primitive(pos: fence.pos, index: fence.index)
        let panels = Fence.ring(world: export.worldRadius).panels
        for i in 0..<panels {
            instance(simd_float4x4(simd_quatf(angle: -2 * .pi * Float(i) / Float(panels), axis: SIMD3(0, 1, 0))), panel)
        }
        // The redwood's needle cards: not opaque, so the shadow query tests their texture's alpha.
        let firstCard = descriptors.count
        if let card = export.cardMesh, !export.redwoodCards.isEmpty {
            let ci = primitive(pos: card.pos, index: card.index, opaque: false)
            for c in export.redwoodCards {
                var m = simd_float4x4(c.quat)
                m.columns.0 *= c.scale.x; m.columns.1 *= c.scale.y; m.columns.2 *= c.scale.z
                m.columns.3 = SIMD4(c.pos, 1)
                instance(m, ci, opaque: false)
            }
            for _ in 0..<(export.growth.isEmpty ? 0 : export.redwoodCards.count / 10) { instance(Self.noCard, ci, opaque: false) }
        }
        cards = firstCard..<descriptors.count

        // The exhibits, as the game's castShadow would have them: everything but added light.
        var exhibitInstances: [[Int]] = [], exhibitStill: [Int] = []
        for e in exhibits {
            // The cart waits under the ground until it is driven.
            // The visitor is built as it ends up, and then hidden until it comes.
            // So does the Cyberwing until it flies.
            let rest = e.isCart || e.flyover != nil ? e.poses(0).map { ForestRenderer.cartAway * $0 } : e.visitor.map { e.poses(Visitor($0, time: VisitorScript.end)).world } ?? e.poses(0)
            var branch: Int?
            var nodeIndex = Array(repeating: -1, count: e.nodes.count)
            exhibitStill.append(-1)
            for node in -1..<e.nodes.count {
                var pos: [Float] = [], index: [UInt32] = []
                for (k, p) in e.parts.enumerated() where p.node == node && p.casts && !e.materials[p.material].additive {
                    // A redwood that grows stands there instead, and casts nothing (Wheel.swift).
                    if k == Exhibit.Wheel.pin, e.hasStuds(export.tour?.stops.count ?? 0) { continue }
                    if e.isCart, Exhibit.isParkedLoad(node: node, e.materials[p.material]) { continue }
                    let base = UInt32(pos.count / 3)
                    pos += p.mesh.pos
                    index += p.mesh.index.map { $0 + base }
                }
                guard !index.isEmpty else { continue }
                let isBranch = node >= 0 && e.nodes[node].visitor?.part == .seg
                let blas = (isBranch ? branch : nil) ?? primitive(pos: pos, index: index)
                if isBranch { branch = blas }
                if node >= 0 { nodeIndex[node] = descriptors.count } else { exhibitStill[exhibitStill.count - 1] = descriptors.count }
                instance(node >= 0 ? rest[node] : matrix_identity_float4x4, blas)
            }
            exhibitInstances.append(nodeIndex)
        }
        (self.exhibitInstances, self.exhibitStill) = (exhibitInstances, exhibitStill)
        if exhibits.contains(where: \.isCart) {
            load = descriptors.count
            let corners = CartBook.capacity * 36
            instance(ForestRenderer.cartAway, primitive(pos: Array(repeating: 0, count: corners * 3), index: (0..<UInt32(corners)).map { $0 }))
            loadParts = pending.last
        } else {
            load = -1
        }

        let top = MTLInstanceAccelerationStructureDescriptor()
        top.instancedAccelerationStructures = structures
        top.instanceCount = descriptors.count
        top.instanceDescriptorBuffer = buffer(descriptors)
        top.instanceDescriptorType = .default
        top.usage = .refit
        let topSizes = device.accelerationStructureSizes(descriptor: top)
        tlas = device.makeAccelerationStructure(size: topSizes.accelerationStructureSize)!

        let scratchSize = max(topSizes.buildScratchBufferSize,
                              pending.map { device.accelerationStructureSizes(descriptor: $0.0).buildScratchBufferSize }.max() ?? 0)
        let scratch = device.makeBuffer(length: max(scratchSize, 16), options: .storageModePrivate)!
        // Primitive builds share one scratch buffer, so each goes in its own encoder pass, in order.
        let cb = queue.makeCommandBuffer()!
        for (d, a) in pending {
            let e = cb.makeAccelerationStructureCommandEncoder()!
            e.build(accelerationStructure: a, descriptor: d, scratchBuffer: scratch, scratchBufferOffset: 0)
            e.endEncoding()
        }
        let e = cb.makeAccelerationStructureCommandEncoder()!
        e.build(accelerationStructure: tlas, descriptor: top, scratchBuffer: scratch, scratchBufferOffset: 0)
        e.endEncoding()
        cb.commit()
        cb.waitUntilCompleted()
        if let err = cb.error { throw err }
        blas = structures
        self.triangles = triangles
        instances = top.instanceDescriptorBuffer!
        self.top = top
        refitScratch = device.makeBuffer(length: max(topSizes.refitScratchBufferSize, 16), options: .storageModePrivate)!
    }

    static func place(_ l: ForestExport.Litter) -> simd_float4x4 {
        Builder.translate(l.pos) * simd_float4x4(l.quat) * simd_float4x4(diagonal: SIMD4(l.scale, 1))
    }

    /// Where a needle card no limb holds waits: a speck under the ground.
    static let noCard = speck(ForestRenderer.cartAway, at: .zero)

    /// An instance put out of the way where it stands: a speck, not nothing, which would spoil the refit (swaySprays).
    static func speck(_ m: simd_float4x4, at p: SIMD3<Float>) -> simd_float4x4 {
        Builder.translate(p) * simd_float4x4(diagonal: SIMD4(0.001, 0.001, 0.001, 1)) * Builder.translate(-p) * m
    }

    /// The moving exhibit groups' transforms, one buffer per frame in flight: written on the CPU,
    /// copied into the instance descriptors inside the frame's command buffer, so a refit still
    /// queued for an earlier frame never sees this frame's poses.
    private var moveStaging: [MTLBuffer] = []

    /// Encodes copies that move instances to these transforms; call before the refit.
    func encodeMoves(_ cb: MTLCommandBuffer, _ moves: [(index: Int, m: simd_float4x4)], slot: Int, ring: Int) {
        guard !moves.isEmpty else { return }
        let size = MemoryLayout<MTLPackedFloat4x3>.stride
        if moveStaging.count != ring || moveStaging[0].length < moves.count * size {
            moveStaging = (0..<ring).map { _ in instances.device.makeBuffer(length: moves.count * size, options: .storageModeShared)! }
        }
        let staging = moveStaging[slot]
        let p = staging.contents().bindMemory(to: MTLPackedFloat4x3.self, capacity: moves.count)
        for (i, mv) in moves.enumerated() {
            let c = mv.m.columns
            p[i] = MTLPackedFloat4x3(columns: (
                MTLPackedFloat3Make(c.0.x, c.0.y, c.0.z), MTLPackedFloat3Make(c.1.x, c.1.y, c.1.z),
                MTLPackedFloat3Make(c.2.x, c.2.y, c.2.z), MTLPackedFloat3Make(c.3.x, c.3.y, c.3.z)))
        }
        let blit = cb.makeBlitCommandEncoder()!
        let stride = MemoryLayout<MTLAccelerationStructureInstanceDescriptor>.stride
        for (i, mv) in moves.enumerated() {
            // transformationMatrix is the descriptor's first field.
            blit.copy(from: staging, sourceOffset: i * size, to: instances, destinationOffset: mv.index * stride, size: size)
        }
        blit.endEncoding()
    }

    /// Encodes a rebuild of the cart's load; call before the refit.
    ///
    /// :param pos: Its triangles' corners, in the cart's frame.
    func encodeLoad(_ cb: MTLCommandBuffer, _ pos: [SIMD3<Float>]) {
        guard let (d, a) = loadParts, let g = d.geometryDescriptors?.first as? MTLAccelerationStructureTriangleGeometryDescriptor else { return }
        // The room left over has no size, so no ray meets it.
        var flat = pos.flatMap { [$0.x, $0.y, $0.z] }
        flat += Array(repeating: 0, count: CartBook.capacity * 108 - flat.count)
        let device = instances.device
        g.vertexBuffer = device.makeBuffer(bytes: flat, length: flat.count * 4, options: .storageModeShared)!
        rebuild(cb, d, a)
    }

    /// Encodes a rebuild of the redwood's bark; call before the refit.
    func encodeRedwood(_ cb: MTLCommandBuffer, _ bark: MeshArrays) {
        guard let (d, a) = redwoodParts, let g = d.geometryDescriptors?.first as? MTLAccelerationStructureTriangleGeometryDescriptor,
              bark.index.count <= g.triangleCount * 3 else { return }
        let index = bark.index + Array(repeating: 0, count: g.triangleCount * 3 - bark.index.count), device = instances.device
        g.vertexBuffer = device.makeBuffer(bytes: bark.pos, length: bark.pos.count * 4, options: .storageModeShared)!
        g.indexBuffer = device.makeBuffer(bytes: index, length: index.count * 4, options: .storageModeShared)!
        rebuild(cb, d, a)
    }

    private func rebuild(_ cb: MTLCommandBuffer, _ d: MTLPrimitiveAccelerationStructureDescriptor, _ a: MTLAccelerationStructure) {
        let device = instances.device
        let scratch = device.makeBuffer(length: device.accelerationStructureSizes(descriptor: d).buildScratchBufferSize, options: .storageModePrivate)!
        let e = cb.makeAccelerationStructureCommandEncoder()!
        e.build(accelerationStructure: a, descriptor: d, scratchBuffer: scratch, scratchBufferOffset: 0)
        e.endEncoding()
    }

    /// Refits the instance structure, in place, to the descriptors as they stand.
    func encodeRefit(_ cb: MTLCommandBuffer) {
        let e = cb.makeAccelerationStructureCommandEncoder()!
        e.refit(sourceAccelerationStructure: tlas, descriptor: top, destinationAccelerationStructure: tlas,
                scratchBuffer: refitScratch, scratchBufferOffset: 0)
        e.endEncoding()
    }
}
