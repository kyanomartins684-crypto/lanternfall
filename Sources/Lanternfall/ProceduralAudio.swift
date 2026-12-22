import Foundation
import AVFoundation

/// All Lanternfall sound is generated here with AVAudioEngine: no audio files are used.
/// An original four-chord ambient pad loop plays as background music, and short
/// tone/noise voices play for footsteps, block breaks, hits, pickups, menu clicks and more.
final class ProceduralAudio {
    private let engine = AVAudioEngine()
    private var sourceNode: AVAudioSourceNode?
    private let sampleRate: Double = 44_100
    private let lock = NSLock()
    private var running = false

    // User settings (0...1). Applied inside the render callback so changes are instant and click-free.
    private var musicVolume: Float = 0.7
    private var sfxVolume: Float = 0.9

    private struct Voice {
        var frequency: Float
        var phase: Float
        var remaining: Float
        var duration: Float
        var amplitude: Float
        var wave: Int // 0 sine, 1 soft saw, 2 noise-ish sine burst
        var slide: Float
    }
    private var voices: [Voice] = []
    private var padPhase: Float = 0
    private var padTime: Float = 0
    private var padRoot: Float = 110
    private var noiseState: UInt32 = 0x1234567

    /// Original slow chord loop: A2, C3, G2, D3. Root frequencies in hertz.
    private let chordRoots: [Float] = [110.0, 130.81, 98.0, 146.83]

    func setVolumes(music: Float, sfx: Float) {
        lock.lock()
        musicVolume = max(0, min(1, music))
        sfxVolume = max(0, min(1, sfx))
        lock.unlock()
    }

    func start() {
        lock.lock()
        if running { lock.unlock(); return }
        running = true
        lock.unlock()
#if os(iOS)
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)
#endif
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1) else { return }
        let node = AVAudioSourceNode(format: format) { [weak self] _, _, frameCount, audioBufferList -> OSStatus in
            guard let self = self else { return noErr }
            return self.render(frameCount: Int(frameCount), audioBufferList: audioBufferList)
        }
        sourceNode = node
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = 1.0
        do {
            try engine.start()
        } catch {
            lock.lock(); running = false; lock.unlock()
        }
    }

    func stop() {
        lock.lock()
        if !running { lock.unlock(); return }
        running = false
        voices.removeAll()
        lock.unlock()
        engine.stop()
    }

    private func trigger(_ frequency: Float, duration: Float, amplitude: Float, wave: Int = 0, slide: Float = 0) {
        lock.lock()
        if running && voices.count < 20 {
            voices.append(Voice(frequency: frequency, phase: 0, remaining: duration, duration: duration, amplitude: amplitude, wave: wave, slide: slide))
        }
        lock.unlock()
    }

    func handle(_ event: String) {
        if event == "click" || event == "menu" {
            // Soft wooden tap for buttons and menu choices.
            trigger(640, duration: 0.035, amplitude: 0.10, wave: 1, slide: -180)
            trigger(980, duration: 0.022, amplitude: 0.05)
        } else if event == "footstep" {
            trigger(85, duration: 0.09, amplitude: 0.10, wave: 2, slide: -40)
        } else if event.hasPrefix("break:") {
            trigger(170, duration: 0.16, amplitude: 0.22, wave: 1, slide: -90)
            trigger(70, duration: 0.12, amplitude: 0.18, wave: 2)
        } else if event.hasPrefix("place:") {
            trigger(130, duration: 0.10, amplitude: 0.18, wave: 0, slide: -60)
        } else if event == "hit" {
            trigger(160, duration: 0.08, amplitude: 0.18, wave: 2, slide: -70)
            trigger(420, duration: 0.10, amplitude: 0.12, wave: 0, slide: -240)
        } else if event == "hurt" {
            trigger(330, duration: 0.24, amplitude: 0.24, wave: 0, slide: -170)
        } else if event.hasPrefix("pickup:") {
            trigger(880, duration: 0.12, amplitude: 0.10)
            trigger(1320, duration: 0.16, amplitude: 0.07)
        } else if event == "craft" || event == "unlock" {
            trigger(620, duration: 0.14, amplitude: 0.14, wave: 1, slide: 120)
            trigger(930, duration: 0.2, amplitude: 0.10)
        } else if event == "trade" {
            trigger(740, duration: 0.12, amplitude: 0.12)
            trigger(1110, duration: 0.20, amplitude: 0.09)
        } else if event == "eat" {
            trigger(240, duration: 0.09, amplitude: 0.12, wave: 2, slide: 60)
            trigger(180, duration: 0.10, amplitude: 0.10, wave: 2, slide: 40)
        } else if event == "shoot" || event == "bolt" {
            trigger(700, duration: 0.16, amplitude: 0.13, wave: 1, slide: -480)
        } else if event.hasPrefix("bossStart:") {
            trigger(62, duration: 0.8, amplitude: 0.28, wave: 1, slide: -14)
            trigger(93, duration: 0.9, amplitude: 0.16, wave: 1)
        } else if event == "bossAttack" {
            trigger(110, duration: 0.35, amplitude: 0.26, wave: 2, slide: -55)
        } else if event.hasPrefix("death:") {
            trigger(280, duration: 0.3, amplitude: 0.16, slide: -180)
        } else if event.hasPrefix("snuff:") {
            trigger(500, duration: 0.2, amplitude: 0.12, wave: 2, slide: -300)
        }
    }

    private func render(frameCount: Int, audioBufferList: UnsafeMutablePointer<AudioBufferList>) -> OSStatus {
        let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
        guard let buffer = abl.first, let raw = buffer.mData else { return noErr }
        let out = raw.assumingMemoryBound(to: Float.self)
        let dt = Float(1.0 / sampleRate)
        lock.lock()
        let localVoices = voices
        var newVoices: [Voice] = []
        newVoices.reserveCapacity(localVoices.count)
        var phase = padPhase
        var pTime = padTime
        var root = padRoot
        var noise = noiseState
        let isRunning = running
        let musicGain = musicVolume
        let sfxGain = sfxVolume
        let roots = chordRoots
        for frame in 0..<frameCount {
            var sample: Float = 0
            pTime += dt
            if pTime > 3600 { pTime -= 3600 }
            if isRunning {
                // Original background music: a slow four-chord pad that gently breathes.
                let chord = Int(pTime / 8.0) % roots.count
                let target = roots[chord]
                root += (target - root) * min(1, dt * 0.5)
                let pad = sin(phase) * 0.032 + sin(phase * 1.5) * 0.017 + sin(phase * 2.0) * 0.010
                let breathe = 0.65 + 0.35 * sin(pTime * 0.11)
                sample += pad * breathe * musicGain
                phase += dt * root * 2.0 * Float.pi
                if phase > Float.pi * 2 { phase -= Float.pi * 2 }
            }
            out[frame] = sample
        }
        for v in localVoices {
            var voice = v
            if !isRunning { break }
            for frame in 0..<frameCount {
                let elapsed = voice.duration - voice.remaining
                let attack = min(1, elapsed / 0.012)
                let release = min(1, voice.remaining / 0.05)
                let env = attack * release
                let freq = max(20, voice.frequency + voice.slide * elapsed)
                let s: Float
                switch voice.wave {
                case 1:
                    s = sin(voice.phase) * 0.7 + sin(voice.phase * 2) * 0.25
                case 2:
                    noise = noise &* 1664525 &+ 1013904223
                    let n = Float(Int32(bitPattern: noise)) / Float(Int32.max)
                    s = sin(voice.phase) * 0.6 + n * 0.4
                default:
                    s = sin(voice.phase)
                }
                out[frame] += s * env * voice.amplitude * sfxGain
                voice.phase += dt * freq * 2 * Float.pi
                if voice.phase > Float.pi * 2 { voice.phase -= Float.pi * 2 }
                voice.remaining -= dt
            }
            if voice.remaining > 0 { newVoices.append(voice) }
        }
        voices = newVoices
        padPhase = phase
        padTime = pTime
        padRoot = root
        noiseState = noise
        lock.unlock()
        // Soft clip so stacked voices never produce harsh distortion.
        for frame in 0..<frameCount {
            out[frame] = max(-0.95, min(0.95, out[frame]))
        }
        return noErr
    }
}
