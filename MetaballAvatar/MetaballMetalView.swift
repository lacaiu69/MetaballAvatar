//
//  MetaballMetalView.swift
//  MetaballAvatar
//
//  Created by Caiu on 11/02/2026.
//

import SwiftUI
import MetalKit

final class StrongDelegateMTKView: MTKView {
    var strongDelegate: MTKViewDelegate?
}

struct MetaballMetalView: UIViewRepresentable {

    @Binding var thinking: Float

    func makeUIView(context: Context) -> StrongDelegateMTKView {
        let view = StrongDelegateMTKView()
        view.device = MTLCreateSystemDefaultDevice()
        view.colorPixelFormat = .bgra8Unorm
        view.framebufferOnly = false

        // Debug: hacelo opaco y blanco para confirmar que dibuja
        view.isOpaque = false
        view.backgroundColor = .clear
        view.clearColor = MTLClearColorMake(0, 0, 0, 0)
        view.layer.isOpaque = false
        view.layer.backgroundColor = UIColor.clear.cgColor

        guard let renderer = MetaballRenderer(mtkView: view) else { return view }

        view.delegate = renderer
        view.strongDelegate = renderer   // ✅ clave: retención fuerte
        renderer.thinking = thinking

        return view
    }

    func updateUIView(_ uiView: StrongDelegateMTKView, context: Context) {
        (uiView.strongDelegate as? MetaballRenderer)?.thinking = thinking
    }
}
