class_name Sfx
extends Node
## Small sound effects, synthesized in code when the game starts (no audio files).
## Add one Sfx node to the scene, then call Sfx.play("name") from anywhere.
##
## Sounds: "tap" (paw mark on), "untap" (paw mark off / undo), "dog" (correct dog),
##         "wrong" (mistake), "hint" (hint shown), "win" (puzzle solved).

static var enabled := true
static var _inst: Sfx

const RATE := 22050
const VOICES := 8

var _streams := {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0


func _ready() -> void:
	_inst = self
	for k in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	# notes: [start Hz, seconds, (end Hz)]; volume; decay speed; overtone amount
	_streams["tap"] = _synth([[1150.0, 0.06, 980.0]], 0.32, 70.0, 0.3)
	_streams["untap"] = _synth([[760.0, 0.06, 640.0]], 0.28, 75.0, 0.3)
	_streams["chirp"] = _synth([[784.0, 0.075], [1175.0, 0.18]], 0.36, 16.0, 0.35)
	_streams["hint"] = _synth([[1319.0, 0.07], [1760.0, 0.07], [2093.0, 0.2]], 0.22, 18.0, 0.2)
	_streams["win"] = _synth([[523.0, 0.1], [659.0, 0.1], [784.0, 0.1], [1047.0, 0.42]], 0.32, 7.0, 0.35)
	# Dog noises. Real recordings win if present: drop res://sounds/bark.wav (or .ogg)
	# and res://sounds/whimper.wav (or .ogg) into the project.
	_streams["dog"] = _load_or("bark", _synth_bark(400.0, 235.0, 0.2, 0.55))
	_streams["wrong"] = _load_or("whimper", _synth_whimper(0.62, 0.38))


func _load_or(file_name: String, fallback: AudioStream) -> AudioStream:
	for ext in ["wav", "ogg", "mp3"]:
		var path := "res://sounds/%s.%s" % [file_name, ext]
		if ResourceLoader.exists(path):
			var s := load(path) as AudioStream
			if s:
				return s
	return fallback


func _exit_tree() -> void:
	if _inst == self:
		_inst = null


## Plays a sound. `jitter` randomly nudges the pitch (e.g. 0.06 = up to ±6%)
## so repeated taps don't sound robotic.
static func play(sound: String, jitter := 0.0) -> void:
	if not enabled or _inst == null or not _inst._streams.has(sound):
		return
	_inst._play(sound, jitter)


func _play(sound: String, jitter: float) -> void:
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _streams[sound]
	p.pitch_scale = 1.0 + randf_range(-jitter, jitter)
	p.play()


## A short "woof". A buzzy voice that drops in pitch is shaped by two mouth
## resonances (formants, around 700 Hz and 1600 Hz) so it sounds like "wuff",
## with a puff of breath noise at the start.
func _synth_bark(f_start: float, f_end: float, dur: float, volume: float) -> AudioStreamWAV:
	var count := int(dur * RATE)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var phase := 0.0
	for i in count:
		var t := float(i) / RATE
		var x := float(i) / count
		var f := lerpf(f_start, f_end, pow(x, 0.6))
		phase += TAU * f / RATE
		var s := 0.0
		for k in range(1, 14):
			var fk := f * k
			if fk > RATE * 0.45:
				break
			var w := exp(-pow((fk - 700.0) / 380.0, 2)) + 0.6 * exp(-pow((fk - 1600.0) / 500.0, 2)) + 0.12 / k
			s += w * sin(phase * k)
		var breath := (randf() * 2.0 - 1.0) * 0.6 * exp(-t * 55.0)
		var env := minf(1.0, t * 250.0) * exp(-t * 14.0) * minf(1.0, float(count - i) / (RATE * 0.01))
		buf[i] = (s * 0.5 + breath) * env
	return _to_wav(buf, volume)


## A soft whine that rises and falls with a little wobble, like a sad puppy.
func _synth_whimper(dur: float, volume: float) -> AudioStreamWAV:
	var count := int(dur * RATE)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var phase := 0.0
	for i in count:
		var t := float(i) / RATE
		var x := float(i) / count
		var f := 720.0 + 480.0 * pow(sin(PI * minf(1.0, x * 1.15)), 1.5) + 28.0 * sin(TAU * 6.5 * t)
		phase += TAU * f / RATE
		var s := sin(phase) + 0.35 * sin(phase * 2.0) + 0.12 * sin(phase * 3.0)
		var breath := (randf() * 2.0 - 1.0) * 0.05
		var env := pow(sin(PI * x), 0.7) * (1.0 + 0.15 * sin(TAU * 9.0 * t))
		buf[i] = (s + breath) * env
	return _to_wav(buf, volume)


## Scales float samples so the loudest point is `volume`, then packs 16-bit mono.
func _to_wav(buf: PackedFloat32Array, volume: float) -> AudioStreamWAV:
	var peak := 0.0001
	for v in buf:
		peak = maxf(peak, absf(v))
	var data := PackedByteArray()
	data.resize(buf.size() * 2)
	for i in buf.size():
		data.encode_s16(i * 2, int(clampf(buf[i] / peak * volume, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w


## Builds a 16-bit mono sound from a list of notes. Each note is a sine wave with a
## couple of overtones, a 1 ms fade-in, an exponential fade-out and a click-free end.
func _synth(notes: Array, volume: float, decay: float, overtones: float) -> AudioStreamWAV:
	var total := 0
	for note in notes:
		total += int(float(note[1]) * RATE)
	var data := PackedByteArray()
	data.resize(total * 2)
	var pos := 0
	for note in notes:
		var f0: float = note[0]
		var dur: float = note[1]
		var f1: float = note[2] if note.size() > 2 else f0
		var count := int(dur * RATE)
		var phase := 0.0
		for i in count:
			var t := float(i) / RATE
			var f := lerpf(f0, f1, float(i) / count)
			phase += TAU * f / RATE
			var env := minf(1.0, t * 1000.0) * exp(-t * decay) * minf(1.0, float(count - i) / (RATE * 0.004))
			var s := sin(phase) + overtones * 0.5 * sin(phase * 2.0) + overtones * 0.25 * sin(phase * 3.0)
			var v := int(clampf(s * env * volume, -1.0, 1.0) * 32767.0)
			data.encode_s16(pos, v)
			pos += 2
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w
