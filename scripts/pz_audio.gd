extends Node

# Áudio procedural espacial e dinâmico estilo Project Zomboid (#7, #12, #25, #40, #43, #72, #81, #83, #100)
# Gera WAVs PCM 16-bit em memória — zero arquivos externos, ultra leve no APK e 100% compatível com Android!

const SAMPLE_RATE := 22050

var muted: bool = false
var _streams: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _rain_player: AudioStreamPlayer
var _alarm_player: AudioStreamPlayer
var _heli_player: AudioStreamPlayer
var _tension_player: AudioStreamPlayer
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 42077
	for _i in range(10):
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_pool.append(p)

	_rain_player = _make_loop_player("rain", -14.0)
	_alarm_player = _make_loop_player("alarm", -8.0)
	_heli_player = _make_loop_player("heli", -10.0)
	_tension_player = _make_loop_player("tension", -16.0)
	_build_all_streams()
	_rain_player.stream = _streams["rain"]
	_alarm_player.stream = _streams["alarm"]
	_heli_player.stream = _streams["heli"]
	_tension_player.stream = _streams["tension"]


func _make_loop_player(p_name: String, vol_db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = "Loop_" + p_name
	p.volume_db = vol_db
	add_child(p)
	return p


func set_muted(m: bool) -> void:
	muted = m
	AudioServer.set_bus_mute(0, muted)


func play_sfx(sfx_name: String, vol_db: float = -4.0, pitch_var: float = 0.08) -> void:
	if muted or not _streams.has(sfx_name):
		return
	for p in _pool:
		if not p.playing:
			p.stream = _streams[sfx_name]
			p.volume_db = vol_db
			p.pitch_scale = _rng.randf_range(1.0 - pitch_var, 1.0 + pitch_var)
			p.play()
			return
	_pool[0].stream = _streams[sfx_name]
	_pool[0].volume_db = vol_db
	_pool[0].play()


func set_rain_active(active: bool, indoor: bool) -> void:
	if not is_instance_valid(_rain_player):
		return
	if active and not muted:
		_rain_player.volume_db = -21.0 if indoor else -11.5
		if not _rain_player.playing:
			_rain_player.play()
	elif _rain_player.playing:
		_rain_player.stop()


func set_alarm_active(active: bool) -> void:
	if not is_instance_valid(_alarm_player):
		return
	if active and not muted:
		if not _alarm_player.playing:
			_alarm_player.play()
	elif _alarm_player.playing:
		_alarm_player.stop()


func set_heli_active(active: bool, vol_db: float = -10.0) -> void:
	if not is_instance_valid(_heli_player):
		return
	if active and not muted:
		_heli_player.volume_db = vol_db
		if not _heli_player.playing:
			_heli_player.play()
	elif _heli_player.playing:
		_heli_player.stop()


func set_tension_level(level: float) -> void:
	if not is_instance_valid(_tension_player):
		return
	if level > 0.15 and not muted:
		_tension_player.volume_db = lerpf(-28.0, -13.0, clampf(level, 0.0, 1.0))
		if not _tension_player.playing:
			_tension_player.play()
	elif _tension_player.playing:
		_tension_player.stop()


func _build_all_streams() -> void:
	_streams["step_grass"] = _make_noise_burst(0.08, 0.25, 0.85, false)
	_streams["step_wood"] = _make_thump(0.07, 130.0, 68.0, 0.35, false)
	_streams["step_asphalt"] = _make_thump(0.055, 220.0, 110.0, 0.26, false)
	_streams["step_gravel"] = _make_noise_burst(0.075, 0.32, 0.65, false)
	_streams["melee_hit"] = _make_melee_foley(0.18, 165.0, 38.0, 0.90)
	_streams["stomp"] = _make_melee_foley(0.22, 118.0, 26.0, 0.95)
	_streams["shove"] = _make_noise_burst(0.12, 0.42, 0.68, false)
	_streams["gunshot"] = _make_gunshot(0.32, false)
	_streams["gunshot_sup"] = _make_gunshot(0.15, true)
	_streams["reload"] = _make_click(0.10, 880.0, 0.48)
	_streams["jam_click"] = _make_click(0.05, 1350.0, 0.42)
	_streams["door"] = _make_thump(0.18, 95.0, 52.0, 0.55, false)
	_streams["door_bash"] = _make_melee_foley(0.22, 108.0, 32.0, 0.82)
	_streams["door_break"] = _make_glass_shatter(0.38)
	_streams["glass_break"] = _make_glass_shatter(0.42)
	_streams["jumpscare"] = _make_jumpscare_sting(0.78)
	_streams["shout"] = _make_tone_sweep(0.28, 320.0, 480.0, 0.50)
	_streams["whisper"] = _make_noise_burst(0.14, 0.22, 0.78, false)
	_streams["thunder"] = _make_thunder(1.4)
	_streams["horn"] = _make_horn(0.35)
	_streams["loot"] = _make_noise_burst(0.09, 0.30, 0.55, false)
	_streams["spark"] = _make_click(0.12, 2200.0, 0.52)
	_streams["hammer"] = _make_click(0.09, 540.0, 0.64)
	_streams["vault"] = _make_noise_burst(0.16, 0.34, 0.72, false)
	_streams["rain"] = _make_rain_loop(1.2)
	_streams["alarm"] = _make_alarm_loop(0.6)
	_streams["heli"] = _make_heli_loop(0.9)
	_streams["tension"] = _make_tension_loop(1.5)


func _make_melee_foley(dur: float, f0: float, f1: float, amp: float) -> AudioStreamWAV:
	# Camada dupla estilo PZ: soco grave + estalo seco de impacto nos primeiros 25ms!
	var n := int(dur * SAMPLE_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(n)
		phase += TAU * lerpf(f0, f1, t) / float(SAMPLE_RATE)
		var body_thud := sin(phase) * pow(1.0 - t, 1.8) * 0.72
		var crack := _rng.randf_range(-1.0, 1.0) * exp(-t * 28.0) * 0.55
		s[i] = (body_thud + crack) * amp
	return _pack_wav(s, false)


func _pack_wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var n := samples.size()
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		var v := int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, v)
	var wav := AudioStreamWAV.new()
	wav.data = data
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = n
	return wav


func _make_noise_burst(dur: float, amp: float, lp: float, loop: bool) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var prev := 0.0
	for i in range(n):
		var env := 1.0 - (float(i) / float(n))
		var raw := _rng.randf_range(-1.0, 1.0)
		prev = lerpf(prev, raw, 1.0 - lp)
		s[i] = prev * env * amp
	return _pack_wav(s, loop)


func _make_thump(dur: float, f0: float, f1: float, amp: float, loop: bool) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(n)
		var freq := lerpf(f0, f1, t)
		phase += TAU * freq / float(SAMPLE_RATE)
		var env := pow(1.0 - t, 1.7)
		s[i] = (sin(phase) * 0.78 + _rng.randf_range(-0.22, 0.22)) * env * amp
	return _pack_wav(s, loop)


func _make_gunshot(dur: float, suppressed: bool) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var prev := 0.0
	for i in range(n):
		var t := float(i) / float(n)
		var env := exp(-t * (16.0 if suppressed else 9.0))
		var raw := _rng.randf_range(-1.0, 1.0)
		prev = lerpf(prev, raw, 0.45 if suppressed else 0.85)
		var snap := sin(t * (280.0 if suppressed else 520.0)) * exp(-t * 28.0) * 0.4
		s[i] = (prev + snap) * env * (0.65 if suppressed else 0.95)
	return _pack_wav(s, false)


func _make_click(dur: float, freq: float, amp: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in range(n):
		var t := float(i) / float(n)
		var env := exp(-t * 18.0)
		s[i] = (sin(TAU * freq * float(i) / SAMPLE_RATE) + _rng.randf_range(-0.3, 0.3)) * env * amp
	return _pack_wav(s, false)


func _make_glass_shatter(dur: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in range(n):
		var t := float(i) / float(n)
		var env := pow(1.0 - t, 1.4)
		var tinkle := sin(TAU * 3200.0 * t * 0.4) * 0.25 + sin(TAU * 4700.0 * t * 0.4) * 0.20
		s[i] = (_rng.randf_range(-0.8, 0.8) * 0.65 + tinkle) * env * 0.72
	return _pack_wav(s, false)


func _make_jumpscare_sting(dur: float) -> AudioStreamWAV:
	# Clássico "stinger" violento de susto do Project Zomboid!
	var n := int(dur * SAMPLE_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var nt := float(i) / float(n)
		var env := minf(1.0, nt * 18.0) * pow(1.0 - nt, 1.45)
		var chord := (
			sin(TAU * 233.0 * t) * 0.30
			+ sin(TAU * 246.9 * t) * 0.30
			+ sin(TAU * 466.0 * t) * 0.24
			+ sin(TAU * 987.0 * t) * 0.16
		)
		s[i] = chord * env * 0.88
	return _pack_wav(s, false)


func _make_tone_sweep(dur: float, f0: float, f1: float, amp: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var phase := 0.0
	for i in range(n):
		var t := float(i) / float(n)
		phase += TAU * lerpf(f0, f1, sin(t * PI)) / SAMPLE_RATE
		var env := sin(t * PI)
		s[i] = sin(phase) * env * amp
	return _pack_wav(s, false)


func _make_thunder(dur: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var prev := 0.0
	for i in range(n):
		var t := float(i) / float(n)
		var rumble := 0.5 + 0.5 * sin(t * 26.0)
		var env := pow(1.0 - t, 1.2) * (0.65 + 0.35 * rumble)
		prev = lerpf(prev, _rng.randf_range(-1.0, 1.0), 0.12)
		s[i] = prev * env * 1.1
	return _pack_wav(s, false)


func _make_horn(dur: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var nt := float(i) / float(n)
		var env := minf(1.0, nt * 20.0) * minf(1.0, (1.0 - nt) * 14.0)
		s[i] = (sin(TAU * 415.0 * t) * 0.45 + sin(TAU * 523.0 * t) * 0.45) * env * 0.55
	return _pack_wav(s, false)


func _make_rain_loop(dur: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var prev := 0.0
	for i in range(n):
		var raw := _rng.randf_range(-1.0, 1.0)
		prev = lerpf(prev, raw, 0.30)
		s[i] = prev * 0.36
	return _pack_wav(s, true)


func _make_alarm_loop(dur: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var f := 960.0 if t < dur * 0.5 else 680.0
		s[i] = signf(sin(TAU * f * t)) * 0.28
	return _pack_wav(s, true)


func _make_heli_loop(dur: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var prev := 0.0
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var chop := pow(0.5 + 0.5 * sin(TAU * 7.5 * t), 2.0)
		prev = lerpf(prev, _rng.randf_range(-1.0, 1.0), 0.16)
		s[i] = (prev * 0.8 + sin(TAU * 52.0 * t) * 0.25) * (0.25 + 0.75 * chop) * 0.75
	return _pack_wav(s, true)


func _make_tension_loop(dur: float) -> AudioStreamWAV:
	var n := int(dur * SAMPLE_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var pulse := 0.6 + 0.4 * sin(TAU * 0.9 * t)
		s[i] = (sin(TAU * 62.0 * t) * 0.45 + sin(TAU * 93.0 * t) * 0.25) * pulse * 0.40
	return _pack_wav(s, true)
