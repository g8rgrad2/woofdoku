extends SceneTree
## Builds every sound effect, checks length and loudness (no clipping, not silent),
## checks the on/off switch, and saves each one to tests/sounds/*.wav for listening.
## Run: godot --headless --path . --script res://tests/test_sounds.gd

func _init() -> void:
	var fails := 0
	var sfx := Sfx.new()
	root.add_child(sfx)
	await process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://tests/sounds"))
	for sound in ["tap", "untap", "dog", "wrong", "chirp", "hint", "win"]:
		var w: AudioStreamWAV = sfx._streams[sound]
		var samples := w.data.size() / 2
		var peak := 0
		for k in samples:
			peak = maxi(peak, absi(w.data.decode_s16(k * 2)))
		var secs := float(samples) / w.mix_rate
		var ok := peak > 3000 and peak < 32700 and secs > 0.03 and secs < 1.0
		print("%s %-6s %.2fs  peak %d%%" % ["ok  " if ok else "FAIL", sound, secs, int(peak * 100.0 / 32767.0)])
		if not ok:
			fails += 1
		var file_name: String = {"dog": "bark", "wrong": "whimper"}.get(sound, sound)
		w.save_to_wav(ProjectSettings.globalize_path("res://tests/sounds/%s.wav" % file_name))
	# Switch off: play() must not start any voice.
	Sfx.enabled = false
	Sfx.play("tap")
	var busy := false
	for p in sfx._players:
		busy = busy or p.playing
	if busy:
		print("FAIL sound played while switched off")
		fails += 1
	else:
		print("ok   nothing plays when switched off")
	Sfx.enabled = true
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)
