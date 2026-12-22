import SwiftUI
import MetalKit
import LanternCore

@main
struct LanternfallApp: App {
    @StateObject private var model = GameModel.shared

    var body: some Scene {
        WindowGroup {
            GameRootView(model: model)
                .preferredColorScheme(.dark)
        }
#if os(macOS)
        .defaultSize(width: 1280, height: 800)
        .windowResizability(.contentMinSize)
#endif
    }
}

struct GameRootView: View {
    @ObservedObject var model: GameModel
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            switch model.screen {
            case .title:
                TitleView(model: model)
            case .playing:
                GameScreenView(model: model)
            }
        }
        .background(Color.black)
        .onAppear { model.start() }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active && model.screen == .playing { model.saveCurrent(silent: true) }
        }
    }
}

struct MetalGameView: View {
    let renderer: Renderer

    var body: some View {
        MetalRepresentable(renderer: renderer)
    }
}

#if os(iOS)
import UIKit

struct MetalRepresentable: UIViewRepresentable {
    let renderer: Renderer

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: renderer.device)
        configure(view)
        return view
    }

    func updateUIView(_ view: MTKView, context: Context) {
        if view.delegate !== renderer { view.delegate = renderer }
    }

    private func configure(_ view: MTKView) {
        view.delegate = renderer
        view.colorPixelFormat = .bgra8Unorm
        view.depthStencilPixelFormat = .depth32Float
        view.clearColor = MTLClearColor(red: 0.33, green: 0.62, blue: 0.80, alpha: 1)
#if targetEnvironment(simulator)
        view.preferredFramesPerSecond = 30
#else
        view.preferredFramesPerSecond = 60
#endif
        view.isMultipleTouchEnabled = true
        view.framebufferOnly = true
        view.autoResizeDrawable = true
        view.enableSetNeedsDisplay = false
        view.isPaused = false
    }
}
#else
import AppKit

struct MetalRepresentable: NSViewRepresentable {
    let renderer: Renderer

    func makeNSView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: renderer.device)
        view.delegate = renderer
        view.colorPixelFormat = .bgra8Unorm
        view.depthStencilPixelFormat = .depth32Float
        view.clearColor = MTLClearColor(red: 0.33, green: 0.62, blue: 0.80, alpha: 1)
        view.preferredFramesPerSecond = 60
        view.framebufferOnly = true
        view.autoResizeDrawable = true
        view.enableSetNeedsDisplay = false
        view.isPaused = false
        return view
    }

    func updateNSView(_ view: MTKView, context: Context) {
        if view.delegate !== renderer { view.delegate = renderer }
    }
}
#endif
