class_name GAudio
extends Node
## Original sounds made in code (no sample files): small 16-bit mono AudioStreamWAV tones
## and noise bursts for steps, breaking, placing, hurt and menu clicks, plus an 8 second
## music loop built from four soft chords. Each sound plays through its own player node.

const RATE := 22050
var sfx := {}
var _players := {}
var _music: AudioStreamPlayer

func _ready() -> void:
	sfx["step"] = _make(0.07, _gen_step())
	sfx["break"] = _make(0.18, _gen_break())
	sfx["place"] = _make(0.10, _gen_place())
	sfx["hurt"] = _make(0.16, _gen_hurt())
	sfx["click"] = _make(0.05, _gen_click())
	var music := _make(8.0, _gen_music())
	music.loop_mode = AudioStreamWAV.LOOP_FORWARD
	music.loop_begin = 0
	music.loop_end = int(8.0 * RATE)
	_music = AudioStreamPlayer.new()
	_music.name = "Music"
	_music.stream = music
	_music.volume_db = -14.0
	add_child(_music)

static func _make(dur: float, samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var st := AudioStreamWAV.new()
	st.format = AudioStreamWAV.FORMAT_16_BITS
	st.mix_rate = RATE
	st.stereo = false
	st.data = bytes
	return st

func _gen_step() -> PackedFloat32Array:
	var n := int(0.07 * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var last := 0.0
	for i in n:
		var t := float(i) / float(n)
		last = last * 0.72 + rng.randf_range(-1.0, 1.0) * 0.28
		out[i] = last * (1.0 - t) * 0.55
	return out

func _gen_break() -> PackedFloat32Array:
	var n := int(0.18 * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	var last := 0.0
	for i in n:
		var t := float(i) / float(n)
		last = last * 0.55 + rng.randf_range(-1.0, 1.0) * 0.45
		var tone := sin(TAU * (190.0 - 90.0 * t) * float(i) / float(RATE)) * 0.25
		out[i] = (last * 0.7 + tone) * (1.0 - t) * 0.7
	return out

func _gen_place() -> PackedFloat32Array:
	var n := int(0.10 * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / float(n)
		var f := 140.0 - 60.0 * t
		out[i] = sin(TAU * f * float(i) / float(RATE)) * (1.0 - t) * 0.7
	return out

func _gen_hurt() -> PackedFloat32Array:
	var n := int(0.16 * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / float(n)
		var f := 330.0 - 180.0 * t
		out[i] = signf(sin(TAU * f * float(i) / float(RATE))) * 0.3 * (1.0 - t)
	return out

func _gen_click() -> PackedFloat32Array:
	var n := int(0.05 * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / float(n)
		out[i] = sin(TAU * 880.0 * float(i) / float(RATE)) * (1.0 - t) * 0.5
	return out

## Calm 8 second music loop: four overlapping soft chords, each fading in and out.
func _gen_music() -> PackedFloat32Array:
	var n := int(8.0 * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var chords := [[220.0, 277.2, 329.6], [196.0, 246.9, 293.7], [174.6, 220.0, 261.6], [196.0, 246.9, 329.6]]
	for i in n:
		var t := float(i) / float(n)
		var ci := int(t * 4.0) % 4
		var local := fmod(t * 4.0, 1.0)
		var env := minf(1.0, local * 6.0) * minf(1.0, (1.0 - local) * 6.0)
		var s := 0.0
		for f in chords[ci]:
			s += sin(TAU * float(f) * float(i) / float(RATE)) * 0.33
			s += sin(TAU * float(f) * 2.0 * float(i) / float(RATE)) * 0.06
		out[i] = s * env * 0.32
	return out

func play_sfx(sound: String) -> void:
	if not sfx.has(sound):
		return
	var p: AudioStreamPlayer = _players.get(sound)
	if p == null or not is_instance_valid(p):
		p = AudioStreamPlayer.new()
		p.stream = sfx[sound]
		p.volume_db = -6.0
		add_child(p)
		_players[sound] = p
	p.play()

func play_step() -> void:
	play_sfx("step")

func play_break() -> void:
	play_sfx("break")

func play_place() -> void:
	play_sfx("place")

func play_hurt() -> void:
	play_sfx("hurt")

func play_click() -> void:
	play_sfx("click")

func start_music() -> void:
	if _music != null and not _music.playing:
		_music.play()

func music_stream() -> AudioStreamWAV:
	return _music.stream
