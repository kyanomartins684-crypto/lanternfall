import Foundation
import SwiftUI
import CoreText

/// Shared pixel font: Press Start 2P, the same TTF file the Godot version loads
/// (`LanternfallGodot/assets/fonts/PressStart2P.ttf`), bundled in the package resources.
public enum LFFont {
    public static let postScriptName = "PressStart2P-Regular"
    public static let resourceName = "PressStart2P"
    private static var registered = false

    /// Registers the bundled TTF with CoreText for this process. Safe to call more than once.
    @discardableResult
    public static func register() -> Bool {
        if registered { return true }
        for bundle in [Bundle.main, Bundle.module] {
            if let url = bundle.url(forResource: resourceName, withExtension: "ttf") {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
                registered = true
                return true
            }
        }
        return false
    }

    /// Pixel font at a fixed size in points. The game's "Text size" setting scales it.
    public static func pixel(_ size: CGFloat) -> Font {
        _ = register()
        return .custom(postScriptName, fixedSize: max(6, size))
    }
}

private struct LFFontScaleKey: EnvironmentKey {
    static let defaultValue: CGFloat = 1.0
}

public extension EnvironmentValues {
    /// Multiplier for the pixel font, set from `LFSettings.textScale`.
    var lfTextScale: CGFloat {
        get { self[LFFontScaleKey.self] }
        set { self[LFFontScaleKey.self] = newValue }
    }
}

private struct LFPixelFont: ViewModifier {
    let size: CGFloat
    @Environment(\.lfTextScale) private var scale
    func body(content: Content) -> some View {
        content.font(LFFont.pixel((size * scale).rounded()))
    }
}

public extension View {
    /// Applies the shared pixel font; the in-game "Text size" setting scales it.
    func lfFont(_ size: CGFloat) -> some View { modifier(LFPixelFont(size: size)) }
}

/// Player settings from the Settings panel; saved in UserDefaults under "lf2.settings".
public struct LFSettings: Codable, Equatable, Sendable {
    public var lookSensitivity: Float = 0.0042   // 0.0015 ... 0.009
    public var fov: Float = 72                   // degrees, 60 ... 110
    public var renderDistance: Int               // chunks, 1 ... 5
    public var textScale: Float = 1.0            // 0.8 ... 1.4
    public var invertY: Bool = false
    public var musicOn: Bool = true
    public var musicVolume: Float = 0.22         // 0 ... 0.6

    public static var defaultRenderDistance: Int {
        #if os(macOS)
        return 3
        #else
        return 2
        #endif
    }

    public init() {
        renderDistance = LFSettings.defaultRenderDistance
    }

    public func clamped() -> LFSettings {
        var s = self
        s.lookSensitivity = min(max(s.lookSensitivity, 0.0015), 0.009)
        s.fov = min(max(s.fov, 60), 110)
        s.renderDistance = min(max(s.renderDistance, 1), 5)
        s.textScale = min(max(s.textScale, 0.8), 1.4)
        s.musicVolume = min(max(s.musicVolume, 0), 0.6)
        return s
    }

    public var fovRadians: Float { fov * .pi / 180 }

    /// Yaw change for a horizontal look drag in pixels (same factor as Godot `player.gd`).
    public func yawDelta(dx: Float) -> Float { -dx * lookSensitivity * 2.2 }

    /// Pitch change for a vertical look drag in pixels; flips when "Invert Y" is on.
    public func pitchDelta(dy: Float) -> Float { -dy * lookSensitivity * 2.2 * (invertY ? -1 : 1) }

    private static let defaultsKey = "lf2.settings"

    public static func load() -> LFSettings {
        if let d = UserDefaults.standard.data(forKey: defaultsKey), let s = try? JSONDecoder().decode(LFSettings.self, from: d) {
            return s.clamped()
        }
        return LFSettings()
    }

    public func save() {
        if let d = try? JSONEncoder().encode(clamped()) { UserDefaults.standard.set(d, forKey: LFSettings.defaultsKey) }
    }
}
