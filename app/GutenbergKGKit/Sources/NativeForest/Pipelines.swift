// © 2026 Eric G. Suchanek, PhD — Flux-Frontiers · SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// Every Metal pipeline the forest draws with, built for one way of finding shadows: the shaders
// leave the other's code out.

import Metal

final class ForestPipelines {
    let addSky: MTLComputePipelineState
    let shadowSpray: MTLRenderPipelineState
    let shadowMesh: MTLRenderPipelineState
    let shadowRing: MTLRenderPipelineState
    let shadowRock: MTLRenderPipelineState
    let shadowCard: MTLRenderPipelineState
    let trailPipeline: MTLRenderPipelineState
    let sprayPipeline: MTLRenderPipelineState
    let meshPipeline: MTLRenderPipelineState
    let blendPipeline: MTLRenderPipelineState
    let addPipeline: MTLRenderPipelineState
    let skyPipeline: MTLRenderPipelineState
    let starPipeline: MTLRenderPipelineState
    let meteorPipeline: MTLRenderPipelineState
    let boltPipeline: MTLRenderPipelineState
    let fallPipeline: MTLRenderPipelineState
    let sparkPipeline: MTLRenderPipelineState
    let dronePipeline: MTLRenderPipelineState
    let forestLightPipeline: MTLRenderPipelineState
    let cardPipeline: MTLRenderPipelineState
    let litterPipeline: MTLRenderPipelineState
    let twigPipeline: MTLRenderPipelineState
    let fogInject: MTLComputePipelineState
    let fogIntegrate: MTLComputePipelineState
    let exhibitPipeline: MTLRenderPipelineState
    let exhibitAddPipeline: MTLRenderPipelineState
    let cullPipeline: MTLComputePipelineState
    let swayPipeline: MTLComputePipelineState

    init(device: MTLDevice, lighting: ForestLighting) throws {
        let lib = try device.makeDefaultLibrary(bundle: .module)
        let constants = MTLFunctionConstantValues()
        var rays = lighting == .rays
        constants.setConstantValue(&rays, type: .bool, index: 0)
        func function(_ name: String) throws -> MTLFunction { try lib.makeFunction(name: name, constantValues: constants) }
        func pipeline(_ v: String, _ f: String, blend: Bool) throws -> MTLRenderPipelineState {
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = try function(v)
            d.fragmentFunction = try function(f)
            d.colorAttachments[0].pixelFormat = Upscaler.colorFormat
            d.colorAttachments[1].pixelFormat = Upscaler.motionFormat
            d.depthAttachmentPixelFormat = .depth32Float
            if blend {
                let c = d.colorAttachments[0]!
                c.isBlendingEnabled = true
                c.sourceRGBBlendFactor = .sourceAlpha
                c.destinationRGBBlendFactor = .oneMinusSourceAlpha
                c.sourceAlphaBlendFactor = .one
                c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
            return try device.makeRenderPipelineState(descriptor: d)
        }
        sprayPipeline = try pipeline("sprayVertex", "leafFragment", blend: false)
        meshPipeline = try pipeline("meshVertex", "meshFragment", blend: false)
        blendPipeline = try pipeline("meshVertex", "meshFragment", blend: true)
        do {
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = try function("meshVertex")
            d.fragmentFunction = try function("meshFragment")
            d.colorAttachments[0].pixelFormat = Upscaler.colorFormat
            d.colorAttachments[1].pixelFormat = Upscaler.motionFormat
            d.colorAttachments[1].writeMask = []
            d.depthAttachmentPixelFormat = .depth32Float
            let c = d.colorAttachments[0]!
            c.isBlendingEnabled = true
            c.sourceRGBBlendFactor = .one; c.destinationRGBBlendFactor = .one
            c.sourceAlphaBlendFactor = .zero; c.destinationAlphaBlendFactor = .one
            addPipeline = try device.makeRenderPipelineState(descriptor: d)
        }
        skyPipeline = try pipeline("skyVertex", "skyFragment", blend: false)
        exhibitPipeline = try pipeline("exhibitVertex", "exhibitFragment", blend: false)
        trailPipeline = try pipeline("exhibitVertex", "exhibitFragment", blend: true)
        do {
            // Added light (the uplights' pools): no depth, no motion.
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = try function("exhibitVertex")
            d.fragmentFunction = try function("exhibitFragment")
            d.colorAttachments[0].pixelFormat = Upscaler.colorFormat
            d.colorAttachments[1].pixelFormat = Upscaler.motionFormat
            d.colorAttachments[1].writeMask = []
            d.depthAttachmentPixelFormat = .depth32Float
            let c = d.colorAttachments[0]!
            c.isBlendingEnabled = true
            c.sourceRGBBlendFactor = .one; c.destinationRGBBlendFactor = .one
            c.sourceAlphaBlendFactor = .zero; c.destinationAlphaBlendFactor = .one
            exhibitAddPipeline = try device.makeRenderPipelineState(descriptor: d)
        }
        do {
            // Stars add their light to the sky's color and leave its motion alone.
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = try function("starVertex")
            d.fragmentFunction = try function("starFragment")
            d.colorAttachments[0].pixelFormat = Upscaler.colorFormat
            d.colorAttachments[1].pixelFormat = Upscaler.motionFormat
            d.colorAttachments[1].writeMask = []
            d.depthAttachmentPixelFormat = .depth32Float
            let c = d.colorAttachments[0]!
            c.isBlendingEnabled = true
            c.sourceRGBBlendFactor = .one; c.destinationRGBBlendFactor = .one
            c.sourceAlphaBlendFactor = .zero; c.destinationAlphaBlendFactor = .one
            starPipeline = try device.makeRenderPipelineState(descriptor: d)
            d.vertexFunction = try function("boltVertex")
            d.fragmentFunction = try function("boltFragment")
            boltPipeline = try device.makeRenderPipelineState(descriptor: d)
            d.vertexFunction = try function("meteorVertex")
            d.fragmentFunction = try function("meteorFragment")
            d.colorAttachments[1].writeMask = .all
            meteorPipeline = try device.makeRenderPipelineState(descriptor: d)
            d.vertexFunction = try function("sparkVertex")
            d.fragmentFunction = try function("sparkFragment")
            sparkPipeline = try device.makeRenderPipelineState(descriptor: d)
            d.vertexFunction = try function("droneVertex")
            d.fragmentFunction = try function("droneFragment")
            dronePipeline = try device.makeRenderPipelineState(descriptor: d)
            d.vertexFunction = try function("forestLightVertex")
            d.fragmentFunction = try function("forestLightFragment")
            forestLightPipeline = try device.makeRenderPipelineState(descriptor: d)
        }
        do {
            // Rain and snow blend over the forest and leave its motion alone.
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = try function("fallVertex")
            d.fragmentFunction = try function("fallFragment")
            d.colorAttachments[0].pixelFormat = Upscaler.colorFormat
            d.colorAttachments[1].pixelFormat = Upscaler.motionFormat
            d.colorAttachments[1].writeMask = []
            d.depthAttachmentPixelFormat = .depth32Float
            let c = d.colorAttachments[0]!
            c.isBlendingEnabled = true
            c.sourceRGBBlendFactor = .sourceAlpha; c.destinationRGBBlendFactor = .oneMinusSourceAlpha
            c.sourceAlphaBlendFactor = .zero; c.destinationAlphaBlendFactor = .one
            fallPipeline = try device.makeRenderPipelineState(descriptor: d)
        }
        cardPipeline = try pipeline("cardVertex", "cardFragment", blend: false)
        litterPipeline = try pipeline("litterVertex", "litterFragment", blend: false)
        twigPipeline = try pipeline("twigVertex", "twigFragment", blend: false)
        cullPipeline = try device.makeComputePipelineState(function: function("cullSprays"))
        swayPipeline = try device.makeComputePipelineState(function: function("swaySprays"))
        addSky = try device.makeComputePipelineState(function: function("addSky"))
        fogInject = try device.makeComputePipelineState(function: function("fogInject"))
        fogIntegrate = try device.makeComputePipelineState(function: function("fogIntegrate"))
        func shadow(_ v: String, _ f: String? = nil) throws -> MTLRenderPipelineState {
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = try function(v)
            d.fragmentFunction = try f.map(function)
            d.depthAttachmentPixelFormat = .depth16Unorm
            return try device.makeRenderPipelineState(descriptor: d)
        }
        shadowSpray = try shadow("shadowSprayVertex")
        shadowMesh = try shadow("shadowMeshVertex")
        shadowRing = try shadow("shadowRingVertex")
        shadowRock = try shadow("shadowCardVertex")
        shadowCard = try shadow("shadowCardVertex", "shadowCardFragment")
    }
}
