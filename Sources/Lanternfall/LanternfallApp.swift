import SwiftUI
import MetalKit
import LanternCore

@main
struct LanternfallApp: App {
    // The new Swift + Metal game, built from the same shared JSON data as the Godot version.
    @StateObject private var model = LFAppModel.shared

    init() {
        lfTraceOn = ProcessInfo.processInfo.environment["LF_TRACE"] != nil || CommandLine.arguments.contains("-lftrace")
        lfLog("App init args=\(CommandLine.arguments)")
    }

    var body: some Scene {
        WindowGroup {
            LFGameRootView(model: model)
                .preferredColorScheme(.dark)
        }
#if os(macOS)
        .defaultSize(width: 1280, height: 800)
        .windowResizability(.contentMinSize)
#endif
    }
}

// The old game views still compile against this wrapper; the app entry now uses LFGameRootView.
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
        view.colorPixelFormat = .bgra8Unorm_srgb
        view.depthStencilPixelFormat = renderer.depthPixelFormat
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
        view.colorPixelFormat = .bgra8Unorm_srgb
        view.depthStencilPixelFormat = renderer.depthPixelFormat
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
