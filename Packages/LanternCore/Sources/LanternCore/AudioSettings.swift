import Foundation

/// Saved music and sound-effect volumes.
public struct AudioSettings: Codable, Equatable, Sendable {
    public var musicVolume: Double
    public var sfxVolume: Double

    public init(musicVolume: Double = 0.7, sfxVolume: Double = 0.9) {
        self.musicVolume = min(1, max(0, musicVolume))
        self.sfxVolume = min(1, max(0, sfxVolume))
    }
}

/// Saves volume sliders in UserDefaults. Missing values use the defaults (0.7 music, 0.9 sound).
public final class AudioSettingsStore: @unchecked Sendable {
    public static let musicKey = "lf.musicVolume"
    public static let sfxKey = "lf.sfxVolume"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> AudioSettings {
        var settings = AudioSettings()
        if defaults.object(forKey: Self.musicKey) != nil {
            settings.musicVolume = min(1, max(0, defaults.double(forKey: Self.musicKey)))
        }
        if defaults.object(forKey: Self.sfxKey) != nil {
            settings.sfxVolume = min(1, max(0, defaults.double(forKey: Self.sfxKey)))
        }
        return settings
    }

    public func save(_ settings: AudioSettings) {
        defaults.set(min(1, max(0, settings.musicVolume)), forKey: Self.musicKey)
        defaults.set(min(1, max(0, settings.sfxVolume)), forKey: Self.sfxKey)
    }
}

/// Original background music: four chord roots that change every eight seconds and loop.
/// A2, C3, G2 and D3, in hertz.
public enum MusicLoop {
    public static let chordRoots: [Float] = [110.0, 130.81, 98.0, 146.83]
    public static let secondsPerChord: Float = 8
    public static var loopSeconds: Float { secondsPerChord * Float(chordRoots.count) }

    /// Index of the chord playing at the given time since the music started. Wraps every 32 s.
    public static func chordIndex(at time: Float) -> Int {
        let count = chordRoots.count
        let t = time.isFinite ? max(0, time) : 0
        let wrapped = t.truncatingRemainder(dividingBy: loopSeconds)
        return min(count - 1, max(0, Int(wrapped / secondsPerChord)))
    }

    public static func rootFrequency(at time: Float) -> Float {
        chordRoots[chordIndex(at: time)]
    }
}
