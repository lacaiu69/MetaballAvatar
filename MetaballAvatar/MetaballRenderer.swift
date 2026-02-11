//
//  MetaballRenderer.swift
//  MetaballAvatar
//
//  Created by Caiu on 11/02/2026.
//


import MetalKit

final class MetaballRenderer: NSObject, MTKViewDelegate {

    struct Uniforms {
        var time: Float
        var resolution: SIMD2<Float>
        var thinking: Float
    }

    private let device: MTLDevice
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState

    private var time: Float = 0
    var thinking: Float = 1 // 1 = thinking, 0 = idle

    init?(mtkView: MTKView) {
        guard let device = MTLCreateSystemDefaultDevice(),
              let queue = device.makeCommandQueue(),
              let library = device.makeDefaultLibrary()
        else { return nil }

        self.device = device
        self.queue = queue

        // Pipeline
        let desc = MTLRenderPipelineDescriptor()
        desc.vertexFunction = library.makeFunction(name: "vertex_main")
        desc.fragmentFunction = library.makeFunction(name: "fragment_main")
        desc.colorAttachments[0].pixelFormat = mtkView.colorPixelFormat

        // ✅ alpha blending (para respetar la transparencia del shader)
        let att = desc.colorAttachments[0]!
        att.isBlendingEnabled = true
        att.rgbBlendOperation = .add
        att.alphaBlendOperation = .add
        att.sourceRGBBlendFactor = .sourceAlpha
        att.destinationRGBBlendFactor = .oneMinusSourceAlpha
        att.sourceAlphaBlendFactor = .one
        att.destinationAlphaBlendFactor = .oneMinusSourceAlpha

        do {
            self.pipeline = try device.makeRenderPipelineState(descriptor: desc)
        } catch {
            print("Pipeline error:", error)
            return nil
        }

        super.init()

        mtkView.device = device
        mtkView.framebufferOnly = false
        mtkView.isPaused = false
        mtkView.enableSetNeedsDisplay = false
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
         

        guard let drawable = view.currentDrawable,
              let pass = view.currentRenderPassDescriptor
        else { return }

        // ✅ fondo transparente (el “lienzo” lo maneja SwiftUI)
        pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0)
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store

        time += 0.01

        var u = Uniforms(
            time: time,
            resolution: SIMD2(Float(view.drawableSize.width), Float(view.drawableSize.height)),
            thinking: thinking
        )

        guard let cmd = queue.makeCommandBuffer(),
              let enc = cmd.makeRenderCommandEncoder(descriptor: pass)
        else { return }

        enc.setRenderPipelineState(pipeline)
        enc.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6)
        enc.endEncoding()

        cmd.present(drawable)
        cmd.commit()
    }
}
