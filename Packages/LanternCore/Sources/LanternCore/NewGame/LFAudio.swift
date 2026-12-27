import Foundation
import AVFoundation

/// Code-made sounds for the Swift app: the same 16-bit mono WAV sounds and 8 second music loop
/// as Godot `scripts/audio.gd` (no sample files). Generators are deterministic.
public final class LFAudio {
    public static let shared = LFAudio()
    public static let rate = 22050
    public static let names = ["step", "break", "place", "hurt", "click"]

    private var players: [String: AVAudioPlayer] = [:]
    private var music: AVAudioPlayer?
    public private(set) var musicPlaying = false

    private init() {}

    // MARK: Sample generators

    private struct Noise {
        var state: UInt64
        mutating func next() -> Float {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Float(state >> 33) / 2147483648.0 * 2 - 1
        }
    }

    /// Raw mono samples for "step", "break", "place", "hurt", "click" or "music".
    public static func samples(_ name: String) -> [Float] {
        let r = Float(rate)
        switch name {
        case "step":
            let n = Int(0.07 * Double(rate))
            var out = [Float](repeating: 0, count: n)
            var rng = Noise(state: 11)
            var last: Float = 0
            for i in 0..<n {
                let t = Float(i) / Float(n)
                last = last * 0.72 + rng.next() * 0.28
                out[i] = last * (1 - t) * 0.55
            }
            return out
        case "break":
            let n = Int(0.18 * Double(rate))
            var out = [Float](repeating: 0, count: n)
            var rng = Noise(state: 23)
            var last: Float = 0
            for i in 0..<n {
                let t = Float(i) / Float(n)
                last = last * 0.55 + rng.next() * 0.45
                let tone = sin(2 * Float.pi * (190 - 90 * t) * Float(i) / r) * 0.25
                out[i] = (last * 0.7 + tone) * (1 - t) * 0.7
            }
            return out
        case "place":
            let n = Int(0.10 * Double(rate))
            var out = [Float](repeating: 0, count: n)
            for i in 0..<n {
                let t = Float(i) / Float(n)
                let f = 140 - 60 * t
                out[i] = sin(2 * Float.pi * f * Float(i) / r) * (1 - t) * 0.7
            }
            return out
        case "hurt":
            let n = Int(0.16 * Double(rate))
            var out = [Float](repeating: 0, count: n)
            for i in 0..<n {
                let t = Float(i) / Float(n)
                let f = 330 - 180 * t
                let s = sin(2 * Float.pi * f * Float(i) / r)
                out[i] = (s < 0 ? -1 : 1) * 0.3 * (1 - t)
            }
            return out
        case "click":
            let n = Int(0.05 * Double(rate))
            var out = [Float](repeating: 0, count: n)
            for i in 0..<n {
                let t = Float(i) / Float(n)
                out[i] = sin(2 * Float.pi * 880 * Float(i) / r) * (1 - t) * 0.5
            }
            return out
        case "music":
            let n = Int(8.0 * Double(rate))
            var out = [Float](repeating: 0, count: n)
            let chords: [[Float]] = [[220, 277.2, 329.6], [196, 246.9, 293.7], [174.6, 220, 261.6], [196, 246.9, 329.6]]
            for i in 0..<n {
                let t = Float(i) / Float(n)
                let ci = Int(t * 4) % 4
                let local = (t * 4).truncatingRemainder(dividingBy: 1)
                let env = min(1, local * 6) * min(1, (1 - local) * 6)
                var s: Float = 0
                for f in chords[ci] {
                    s += sin(2 * Float.pi * f * Float(i) / r) * 0.33
                    s += sin(2 * Float.pi * f * 2 * Float(i) / r) * 0.06
                }
                out[i] = s * env * 0.32
            }
            return out
        default:
            return []
        }
    }

    /// 16-bit mono PCM WAV bytes, ready for `AVAudioPlayer(data:)` or a file.
    public static func wavData(_ name: String) -> Data {
        let s = samples(name)
        var d = Data(capacity: 44 + s.count * 2)
        func u32(_ v: UInt32) { var x = v.littleEndian; withUnsafeBytes(of: &x) { d.append(contentsOf: $0) } }
        func u16(_ v: UInt16) { var x = v.littleEndian; withUnsafeBytes(of: &x) { d.append(contentsOf: $0) } }
        let dataSize = UInt32(s.count * 2)
        d.append(contentsOf: Array("RIFF".utf8)); u32(36 + dataSize); d.append(contentsOf: Array("WAVE".utf8))
        d.append(contentsOf: Array("fmt ".utf8)); u32(16); u16(1); u16(1); u32(UInt32(rate)); u32(UInt32(rate * 2)); u16(2); u16(16)
        d.append(contentsOf: Array("data".utf8)); u32(dataSize)
        for v in s {
            var i = Int16(max(-1, min(1, v)) * 32000).littleEndian
            withUnsafeBytes(of: &i) { d.append(contentsOf: $0) }
        }
        return d
    }

    /// Length in seconds of a generated sound.
    public static func duration(_ name: String) -> Double {
        Double(samples(name).count) / Double(rate)
    }

    // MARK: Playback

    #if os(iOS)
    /// Lets the code-made sounds and music mix with other apps on iPhone, iPad and the Simulator.
    private func activateSession() {
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? s.setActive(true)
    }
    #endif

    public func play(_ name: String) {
        guard LFAudio.names.contains(name) else { return }
        #if os(iOS)
        activateSession()
        #endif
        if let p = players[name] {
            p.currentTime = 0
            if !p.isPlaying { p.play() }
            lfLog("audio play \(name) ok=\(p.isPlaying) dur=\(String(format: "%.2f", p.duration))")
            return
        }
        guard let p = try? AVAudioPlayer(data: LFAudio.wavData(name)) else { lfLog("audio play \(name) FAILED to create player"); return }
        p.volume = 0.55
        p.prepareToPlay()
        players[name] = p
        let started = p.play()
        lfLog("audio play \(name) started=\(started) ok=\(p.isPlaying) dur=\(String(format: "%.2f", p.duration))")
    }

    public func startMusic(volume: Float = 0.22) {
        #if os(iOS)
        activateSession()
        #endif
        if music == nil {
            guard let p = try? AVAudioPlayer(data: LFAudio.wavData("music")) else { lfLog("audio music FAILED to create player"); return }
            p.numberOfLoops = -1
            p.prepareToPlay()
            music = p
        }
        music?.volume = volume
        let started = music?.play() ?? false
        musicPlaying = true
        lfLog("audio music started=\(started) ok=\(music?.isPlaying ?? false) loops=\(music?.numberOfLoops ?? 0) vol=\(String(format: "%.2f", volume)) dur=\(String(format: "%.2f", music?.duration ?? 0))")
        // Trace check: after the 8 second loop has ended once, the music must still play.
        if lfTraceOn {
            DispatchQueue.main.asyncAfter(deadline: .now() + 9.2) { [weak self] in
                guard let m = self?.music else { return }
                lfLog("audio music +9.2s playing=\(m.isPlaying) pos=\(String(format: "%.2f", m.currentTime))")
            }
        }
    }

    public func setMusicVolume(_ volume: Float) {
        music?.volume = max(0, min(1, volume))
    }

    public func stopMusic() {
        music?.stop()
        musicPlaying = false
        lfLog("audio music stopped")
    }
}
