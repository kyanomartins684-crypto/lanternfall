package com.lanternfall.game

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.media.ToneGenerator
import kotlin.concurrent.thread
import kotlin.math.sin

class SoundEngine {
    private var tone: ToneGenerator? = try { ToneGenerator(AudioManager.STREAM_MUSIC, 70) } catch (_: Throwable) { null }
    @Volatile private var musicOn = false
    @Volatile private var soundOn = true
    private var musicTrack: AudioTrack? = null
    @Volatile private var musicThreadRunning = false

    fun setSound(on: Boolean) { soundOn = on }
    fun setMusic(on: Boolean) {
        musicOn = on
        if (on) startMusic() else stopMusic()
    }

    fun playBreak() {
        if (!soundOn) return
        try { tone?.startTone(ToneGenerator.TONE_PROP_BEEP, 80) } catch (_: Throwable) {}
    }

    fun playPlace() {
        if (!soundOn) return
        try { tone?.startTone(ToneGenerator.TONE_PROP_ACK, 60) } catch (_: Throwable) {}
    }

    fun startMusic() {
        if (musicThreadRunning) return
        val sampleRate = 8000
        val bufSize = AudioTrack.getMinBufferSize(sampleRate, AudioFormat.CHANNEL_OUT_MONO, AudioFormat.ENCODING_PCM_16BIT)
        val track = try {
            AudioTrack.Builder()
                .setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_GAME).setContentType(AudioAttributes.CONTENT_TYPE_MUSIC).build())
                .setAudioFormat(AudioFormat.Builder().setSampleRate(sampleRate).setEncoding(AudioFormat.ENCODING_PCM_16BIT).setChannelMask(AudioFormat.CHANNEL_OUT_MONO).build())
                .setBufferSizeInBytes(bufSize)
                .setTransferMode(AudioTrack.MODE_STREAM)
                .build()
        } catch (_: Throwable) { return }
        musicTrack = track
        musicThreadRunning = true
        track.play()
        thread(start = true, name = "lf-music") {
            val notes = intArrayOf(262, 330, 392, 523, 392, 330) // simple C major arpeggio
            val samplesPerNote = sampleRate / 2
            val buf = ShortArray(samplesPerNote)
            var noteIndex = 0
            var phase = 0.0
            while (musicThreadRunning) {
                if (!musicOn) {
                    try { Thread.sleep(100) } catch (_: Throwable) {}
                    continue
                }
                val freq = notes[noteIndex % notes.size]
                for (i in buf.indices) {
                    val t = phase / sampleRate
                    val v = (sin(2.0 * Math.PI * freq * t) * 0.08 + sin(2.0 * Math.PI * freq * 2 * t) * 0.02)
                    buf[i] = (v * Short.MAX_VALUE).toInt().toShort()
                    phase += 1.0
                }
                try { track.write(buf, 0, buf.size) } catch (_: Throwable) { break }
                noteIndex++
            }
            try { track.stop(); track.release() } catch (_: Throwable) {}
        }
    }

    fun stopMusic() {
        musicOn = false
        musicThreadRunning = false
        try { musicTrack?.stop() } catch (_: Throwable) {}
        musicTrack = null
    }

    fun release() {
        stopMusic()
        try { tone?.release() } catch (_: Throwable) {}
        tone = null
    }
}