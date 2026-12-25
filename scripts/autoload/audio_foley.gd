extends Node
## Crisp, bright procedural toybox foley synthesizer (16-bit mono AudioStreamWAV at 22050 Hz).
## Zero external audio dependencies. Autoload script (no class_name).

const SAMPLE_RATE: int = 22050
const POOL_SIZE: int = 12

var muted: bool = false

var _players: Array[AudioStreamPlayer] = []
var _next_player_idx: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _noise: PackedFloat32Array = PackedFloat32Array()
var _sfx_volume_scale: float = 0.90

var _ui_click: AudioStreamWAV = null
var _ui_hover: AudioStreamWAV = null
var _jump: AudioStreamWAV = null
var _dive: AudioStreamWAV = null
var _shove: AudioStreamWAV = null
var _trap_place: AudioStreamWAV = null
var _trap_rotate: AudioStreamWAV = null
var _trap_invalid: AudioStreamWAV = null
var _spring_boing: AudioStreamWAV = null
var _turbo_whoosh: AudioStreamWAV = null
var _ice_glide: AudioStreamWAV = null
var _punch_whack: AudioStreamWAV = null
var _wind_gust: AudioStreamWAV = null
var _mallet_swing: AudioStreamWAV = null
var _checkpoint_chime: AudioStreamWAV = null
var _takedown_ding: AudioStreamWAV = null
var _combo_fanfare: AudioStreamWAV = null
var _self_trap_bonk: AudioStreamWAV = null
var _ko_pop: AudioStreamWAV = null
var _finish_fanfare: AudioStreamWAV = null
var _tick_normal: AudioStreamWAV = null
var _tick_urgent: AudioStreamWAV = null
var _loaded_count: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 20261226
	_sync_from_settings()
	var setm: Node = get_node_or_null("/root/SettingsManager")
	if setm != null and setm.has_signal("settings_changed"):
		setm.connect("settings_changed", Callable(self, "_on_settings_changed"))
	_build_player_pool()
	_build_noise_buffer(1.4)
	_build_all_sounds()


func _on_settings_changed(_s: Dictionary) -> void:
	_sync_from_settings()


func _sync_from_settings() -> void:
	var setm: Node = get_node_or_null("/root/SettingsManager")
	if setm != null:
		muted = bool(setm.get("muted"))
		_sfx_volume_scale = clampf(float(setm.get("sfx_volume")), 0.0, 1.0)
		if muted:
			for p: AudioStreamPlayer in _players:
				p.stop()


func get_loaded_sound_count() -> int:
	return _loaded_count


func toggle_mute() -> bool:
	muted = not muted
	var setm: Node = get_node_or_null("/root/SettingsManager")
	if setm != null and setm.has_method("apply_partial"):
		setm.call("apply_partial", {"muted": muted})
	if muted:
		for p: AudioStreamPlayer in _players:
			p.stop()
	return muted


func play_ui_click() -> void:
	_play_stream(_ui_click, -7.0, _rng.randf_range(0.97, 1.04))


func play_ui_hover() -> void:
	_play_stream(_ui_hover, -12.0, _rng.randf_range(0.98, 1.03))


func play_jump() -> void:
	_play_stream(_jump, -6.5, _rng.randf_range(0.94, 1.08))


func play_dive() -> void:
	_play_stream(_dive, -5.5, _rng.randf_range(0.95, 1.06))


func play_shove() -> void:
	_play_stream(_shove, -4.5, _rng.randf_range(0.93, 1.08))


func play_trap_place() -> void:
	_play_stream(_trap_place, -4.5, _rng.randf_range(0.95, 1.06))


func play_trap_rotate() -> void:
	_play_stream(_trap_rotate, -7.5, _rng.randf_range(0.96, 1.06))


func play_trap_invalid() -> void:
	_play_stream(_trap_invalid, -5.0, 1.0)


func play_spring_boing() -> void:
	_play_stream(_spring_boing, -4.0, _rng.randf_range(0.94, 1.08))


func play_turbo_whoosh() -> void:
	_play_stream(_turbo_whoosh, -4.5, _rng.randf_range(0.96, 1.06))


func play_ice_glide() -> void:
	_play_stream(_ice_glide, -7.5, _rng.randf_range(0.92, 1.08))


func play_punch_whack() -> void:
	_play_stream(_punch_whack, -3.5, _rng.randf_range(0.93, 1.07))


func play_wind_gust() -> void:
	_play_stream(_wind_gust, -6.0, _rng.randf_range(0.94, 1.06))


func play_mallet_swing() -> void:
	_play_stream(_mallet_swing, -4.5, _rng.randf_range(0.92, 1.06))


func play_checkpoint_chime() -> void:
	_play_stream(_checkpoint_chime, -4.5, _rng.randf_range(0.98, 1.03))


func play_takedown_ding() -> void:
	_play_stream(_takedown_ding, -4.0, _rng.randf_range(0.98, 1.04))


func play_combo_fanfare(mult: float = 1.5) -> void:
	var clamped_mult: float = clampf(mult, 1.0, 3.0)
	var pitch: float = lerpf(0.95, 1.26, (clamped_mult - 1.0) / 1.5)
	_play_stream(_combo_fanfare, -3.0, pitch)


func play_self_trap_bonk() -> void:
	_play_stream(_self_trap_bonk, -4.0, _rng.randf_range(0.95, 1.04))


func play_ko_pop() -> void:
	_play_stream(_ko_pop, -3.5, _rng.randf_range(0.92, 1.10))


func play_finish_fanfare() -> void:
	_play_stream(_finish_fanfare, -3.0, 1.0)


func play_tick(urgent: bool = false) -> void:
	if urgent:
		_play_stream(_tick_urgent, -6.0, 1.0)
	else:
		_play_stream(_tick_normal, -9.0, _rng.randf_range(0.98, 1.02))


func _build_player_pool() -> void:
	for i: int in range(POOL_SIZE):
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.name = "ToyFoley%d" % i
		player.bus = "Master"
		add_child(player)
		_players.append(player)


func _play_stream(stream: AudioStreamWAV, volume_db: float, pitch_scale: float) -> void:
	if muted or stream == null or _players.is_empty() or _sfx_volume_scale <= 0.001:
		return

	var chosen: AudioStreamPlayer = null
	for i: int in range(_players.size()):
		var candidate: AudioStreamPlayer = _players[(_next_player_idx + i) % _players.size()]
		if not candidate.playing:
			chosen = candidate
			_next_player_idx = (_next_player_idx + i + 1) % _players.size()
			break

	if chosen == null:
		chosen = _players[_next_player_idx]
		_next_player_idx = (_next_player_idx + 1) % _players.size()

	chosen.stream = stream
	chosen.volume_db = volume_db + linear_to_db(maxf(0.01, _sfx_volume_scale))
	chosen.pitch_scale = pitch_scale
	chosen.play()


func _build_noise_buffer(duration_sec: float) -> void:
	var length: int = int(SAMPLE_RATE * duration_sec)
	_noise.resize(length)
	var last_out: float = 0.0
	for i: int in range(length):
		var white: float = _rng.randf_range(-1.0, 1.0)
		last_out = (last_out + 0.09 * white) / 1.09
		_noise[i] = clampf(last_out * 2.8, -1.0, 1.0)


func _build_all_sounds() -> void:
	_ui_click = _synth_ui_click()
	_ui_hover = _synth_ui_hover()
	_jump = _synth_jump()
	_dive = _synth_dive()
	_shove = _synth_shove()
	_trap_place = _synth_trap_place()
	_trap_rotate = _synth_trap_rotate()
	_trap_invalid = _synth_trap_invalid()
	_spring_boing = _synth_spring_boing()
	_turbo_whoosh = _synth_turbo_whoosh()
	_ice_glide = _synth_ice_glide()
	_punch_whack = _synth_punch_whack()
	_wind_gust = _synth_wind_gust()
	_mallet_swing = _synth_mallet_swing()
	_checkpoint_chime = _synth_checkpoint_chime()
	_takedown_ding = _synth_takedown_ding()
	_combo_fanfare = _synth_combo_fanfare()
	_self_trap_bonk = _synth_self_trap_bonk()
	_ko_pop = _synth_ko_pop()
	_finish_fanfare = _synth_finish_fanfare()
	_tick_normal = _synth_tick(false)
	_tick_urgent = _synth_tick(true)

	var all_streams: Array[AudioStreamWAV] = [
		_ui_click, _ui_hover, _jump, _dive, _shove,
		_trap_place, _trap_rotate, _trap_invalid,
		_spring_boing, _turbo_whoosh, _ice_glide, _punch_whack,
		_wind_gust, _mallet_swing, _checkpoint_chime,
		_takedown_ding, _combo_fanfare, _self_trap_bonk,
		_ko_pop, _finish_fanfare, _tick_normal, _tick_urgent,
	]
	_loaded_count = 0
	for s: AudioStreamWAV in all_streams:
		if s != null:
			_loaded_count += 1


func _pack_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var count: int = samples.size()
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(count * 2)
	for i: int in range(count):
		var clamped: float = clampf(samples[i], -0.99, 0.99)
		bytes.encode_s16(i * 2, int(round(clamped * 32767.0)))

	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	wav.data = bytes
	return wav


func _sample_noise(index: int) -> float:
	if _noise.is_empty():
		return 0.0
	return _noise[posmod(index, _noise.size())]


func _tri(phase: float) -> float:
	var p: float = phase - floor(phase)
	if p < 0.25:
		return p * 4.0
	if p < 0.75:
		return 2.0 - p * 4.0
	return p * 4.0 - 4.0


func _synth_ui_click() -> AudioStreamWAV:
	var dur: float = 0.055
	var count: int = int(SAMPLE_RATE * dur)
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)
	var p: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		p += lerpf(980.0, 560.0, clampf(t / 0.035, 0.0, 1.0)) / float(SAMPLE_RATE)
		samples[i] = (_tri(p) * 0.75 + sin(p * TAU * 2.0) * 0.25) * exp(-t / 0.013) * 0.42
	return _pack_wav(samples)


func _synth_ui_hover() -> AudioStreamWAV:
	var dur: float = 0.038
	var count: int = int(SAMPLE_RATE * dur)
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)
	var p: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		p += lerpf(1180.0, 1460.0, clampf(t / dur, 0.0, 1.0)) / float(SAMPLE_RATE)
		samples[i] = sin(p * TAU) * exp(-t / 0.011) * 0.26
	return _pack_wav(samples)


func _synth_jump() -> AudioStreamWAV:
	var dur: float = 0.16
	var count: int = int(SAMPLE_RATE * dur)
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)
	var p: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var f: float = lerpf(260.0, 620.0, 1.0 - exp(-t / 0.055))
		p += f / float(SAMPLE_RATE)
		samples[i] = (sin(p * TAU) * 0.7 + _tri(p) * 0.3) * exp(-t / 0.075) * 0.42
	return _pack_wav(samples)


func _synth_dive() -> AudioStreamWAV:
	var dur: float = 0.20
	var count: int = int(SAMPLE_RATE * dur)
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)
	var p: float = 0.0
	var bp_low: float = 0.0
	var bp_band: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var f: float = lerpf(540.0, 220.0, clampf(t / dur, 0.0, 1.0))
		p += f / float(SAMPLE_RATE)
		var fc: float = lerpf(1800.0, 700.0, clampf(t / dur, 0.0, 1.0))
		var c: float = clampf(2.0 * sin(PI * fc / float(SAMPLE_RATE)), 0.02, 0.9)
		var x: float = _sample_noise(i + 400)
		bp_low += c * bp_band
		var bp_high: float = x - bp_low - 0.75 * bp_band
		bp_band += c * bp_high
		samples[i] = sin(p * TAU) * exp(-t / 0.08) * 0.32 + bp_band * sin(PI * clampf(t / dur, 0.0, 1.0)) * 0.55
	return _pack_wav(samples)


func _synth_shove() -> AudioStreamWAV:
	var dur: float = 0.14
	var count: int = int(SAMPLE_RATE * dur)
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)
	var p: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var f: float = lerpf(320.0, 110.0, clampf(t / 0.09, 0.0, 1.0))
		p += f / float(SAMPLE_RATE)
		var bump: float = (_tri(p) * 0.65 + sin(p * TAU) * 0.35) * exp(-t / 0.045) * 0.65
		var slap: float = _sample_noise(i + 950) * exp(-t / 0.022) * 0.42
		samples[i] = bump + slap
	return _pack_wav(samples)


func _synth_trap_place() -> AudioStreamWAV:
	var dur: float = 0.22
	var count: int = int(SAMPLE_RATE * dur)
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)
	var p1: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		p1 += lerpf(240.0, 120.0, clampf(t / 0.06, 0.0, 1.0)) / float(SAMPLE_RATE)
		var thud: float = sin(p1 * TAU) * exp(-t / 0.032) * 0.55
		var chime: float = 0.0
		if t >= 0.03:
			var lt: float = t - 0.03
			chime = (sin(TAU * 784.0 * lt) * 0.42 + sin(TAU * 1174.66 * lt) * 0.25) * exp(-lt / 0.065)
		samples[i] = thud + chime
	return _pack_wav(samples)


func _synth_trap_rotate() -> AudioStreamWAV:
	var dur: float = 0.075
	var count: int = int(SAMPLE_RATE * dur)
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)
	var p: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		p += lerpf(620.0, 960.0, clampf(t / 0.05, 0.0, 1.0)) / float(SAMPLE_RATE)
		samples[i] = _tri(p) * exp(-t / 0.022) * 0.36
	return _pack_wav(samples)


func _synth_trap_invalid() -> AudioStreamWAV:
	var dur: float = 0.24
	var count: int = int(SAMPLE_RATE * dur)
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)
	var hits: Array[float] = [0.0, 0.11]
	for h_idx: int in range(hits.size()):
		var start_idx: int = int(hits[h_idx] * SAMPLE_RATE)
		var note_len: int = int(0.11 * SAMPLE_RATE)
		var freq: float = 240.0 if h_idx == 0 else 185.0
		var p: float = 0.0
		for j: int in range(note_len):
			var idx: int = start_idx + j
			if idx >= count:
				break
			var lt: float = float(j) / float(SAMPLE_RATE)
			p += freq / float(SAMPLE_RATE)
			var sq: float = 0.6 if (p - floor(p)) < 0.5 else -0.6
			samples[idx] = clampf(samples[idx] + (_tri(p) * 0.5 + sq * 0.35) * exp(-lt / 0.055) * 0.45, -0.98, 0.98)
	return _pack_wav(samples)


func _synth_spring_boing() -> AudioStreamWAV:
	var dur: float = 0.42
	var count: int = int(SAMPLE_RATE * dur)
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)
	var p: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var base_f: float = lerpf(210.0, 560.0, 1.0 - exp(-t / 0.085))
		var vib: float = sin(TAU * 28.0 * t) * 62.0 * exp(-t / 0.21)
		p += maxf(80.0, base_f + vib) / float(SAMPLE_RATE)
		var env: float = clampf(t / 0.006, 0.0, 1.0) * exp(-t / 0.18)
		samples[i] = (sin(p * TAU) * 0.68 + _tri(p * 2.0) * 0.24) * env * 0.68
	return _pack_wav(samples)


func _synth_turbo_whoosh() -> AudioStreamWAV:
	var dur: float = 0.38
	var count: int = int(SAMPLE_RATE * dur)
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)
	var p: float = 0.0
	var bp_low: float = 0.0
	var bp_band: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var frac: float = clampf(t / dur, 0.0, 1.0)
		p += lerpf(320.0, 1280.0, frac * frac) / float(SAMPLE_RATE)
		var fc: float = lerpf(600.0, 3200.0, sin(PI * frac))
		var c: float = clampf(2.0 * sin(PI * fc / float(SAMPLE_RATE)), 0.02, 0.92)
		var x: float = _sample_noise(i + 1700)
		bp_low += c * bp_band
		var bp_high: float = x - bp_low - 0.65 * bp_band
		bp_band += c * bp_high
		var env: float = sin(PI * frac)
		samples[i] = sin(p * TAU) * env * 0.32 + bp_band * env * 0.65
	return _pack_wav(samples)


func _synth_ice_glide() -> AudioStreamWAV:
	var dur: float = 0.26
	var count: int = int(SAMPLE_RATE * dur)
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)
	var bp_low: float = 0.0
	var bp_band: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var frac: float = clampf(t / dur, 0.0, 1.0)
		var fc: float = lerpf(2400.0, 4100.0, frac)
		var c: float = clampf(2.0 * sin(PI * fc / float(SAMPLE_RATE)), 0.02, 0.95)
		var x: float = _sample_noise(i + 2500)
		bp_low += c * bp_band
		var bp_high: float = x - bp_low - 0.45 * bp_band
		bp_band += c * bp_high
		var shimmer: float = sin(TAU * 2240.0 * t) * 0.14 + sin(TAU * 3180.0 * t) * 0.10
		samples[i] = (bp_band * 0.45 + shimmer) * sin(PI * frac)
	return _pack_wav(samples)


func _synth_punch_whack() -> AudioStreamWAV:
	var dur: float = 0.24
	var count: int = int(SAMPLE_RATE * dur)
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)
	var p: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var f: float = 340.0 * pow(68.0 / 340.0, clampf(t / 0.12, 0.0, 1.0))
		p += f / float(SAMPLE_RATE)
		var thump: float = sin(p * TAU) * exp(-t / 0.055) * 0.78
		var snap: float = _sample_noise(i + 3100) * exp(-t / 0.018) * 0.58
		var cartoon_zip: float = sin(TAU * (880.0 + t * 900.0) * t) * exp(-t / 0.032) * 0.24
		samples[i] = thump + snap + cartoon_zip
	return _pack_wav(samples)


func _synth_wind_gust() -> AudioStreamWAV:
	var dur: float = 0.48
	var count: int = int(SAMPLE_RATE * dur)
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)
	var bp_low: float = 0.0
	var bp_band: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var frac: float = clampf(t / dur, 0.0, 1.0)
		var fc: float = lerpf(420.0, 1950.0, sin(PI * frac))
		var c: float = clampf(2.0 * sin(PI * fc / float(SAMPLE_RATE)), 0.01, 0.95)
		var x: float = _sample_noise(i + 4100)
		bp_low += c * bp_band
		var bp_high: float = x - bp_low - 0.85 * bp_band
		bp_band += c * bp_high
		samples[i] = bp_band * sin(PI * frac) * 0.76
	return _pack_wav(samples)


func _synth_mallet_swing() -> AudioStreamWAV:
	var dur: float = 0.34
	var count: int = int(SAMPLE_RATE * dur)
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)
	var p: float = 0.0
	var bp_low: float = 0.0
	var bp_band: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var frac: float = clampf(t / dur, 0.0, 1.0)
		p += lerpf(210.0, 95.0, sin(PI * frac)) / float(SAMPLE_RATE)
		var fc: float = lerpf(320.0, 1150.0, sin(PI * frac))
		var c: float = clampf(2.0 * sin(PI * fc / float(SAMPLE_RATE)), 0.01, 0.92)
		var x: float = _sample_noise(i + 5100)
		bp_low += c * bp_band
		var bp_high: float = x - bp_low - 0.78 * bp_band
		bp_band += c * bp_high
		var env: float = sin(PI * frac)
		samples[i] = _tri(p) * env * 0.35 + bp_band * env * 0.62
	return _pack_wav(samples)


func _synth_checkpoint_chime() -> AudioStreamWAV:
	var dur: float = 0.44
	var count: int = int(SAMPLE_RATE * dur)
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)
	var notes: Array[float] = [659.25, 880.0, 1318.5]
	for n_idx: int in range(notes.size()):
		var freq: float = notes[n_idx]
		var start_idx: int = int(float(n_idx) * 0.055 * SAMPLE_RATE)
		var note_len: int = int(0.30 * SAMPLE_RATE)
		for j: int in range(note_len):
			var idx: int = start_idx + j
			if idx >= count:
				break
			var lt: float = float(j) / float(SAMPLE_RATE)
			var env: float = clampf(lt / 0.004, 0.0, 1.0) * exp(-lt / 0.12)
			var tone: float = (sin(TAU * freq * lt) * 0.56 + sin(TAU * freq * 2.0 * lt) * 0.22) * env * 0.32
			samples[idx] = clampf(samples[idx] + tone, -0.98, 0.98)
	return _pack_wav(samples)


func _synth_takedown_ding() -> AudioStreamWAV:
	var dur: float = 0.56
	var count: int = int(SAMPLE_RATE * dur)
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)
	for i: int in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var atk: float = clampf(t / 0.003, 0.0, 1.0)
		var v: float = sin(TAU * 1396.91 * t) * 0.46 * exp(-t / 0.22)
		v += sin(TAU * 2793.83 * t) * 0.24 * exp(-t / 0.14)
		v += sin(TAU * 4186.01 * t) * 0.10 * exp(-t / 0.08)
		samples[i] = v * atk
	return _pack_wav(samples)


func _synth_combo_fanfare() -> AudioStreamWAV:
	var dur: float = 0.68
	var count: int = int(SAMPLE_RATE * dur)
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)
	var notes: Array[float] = [523.25, 659.25, 783.99, 1046.5, 1318.5]
	for n_idx: int in range(notes.size()):
		var freq: float = notes[n_idx]
		var start_idx: int = int(float(n_idx) * 0.062 * SAMPLE_RATE)
		var note_len: int = int(0.38 * SAMPLE_RATE)
		var p1: float = 0.0
		var p2: float = 0.0
		for j: int in range(note_len):
			var idx: int = start_idx + j
			if idx >= count:
				break
			var lt: float = float(j) / float(SAMPLE_RATE)
			var env: float = (lt / 0.008) if lt < 0.008 else exp(-((lt - 0.008) / 0.14))
			p1 += freq / float(SAMPLE_RATE)
			p2 += (freq * 2.0) / float(SAMPLE_RATE)
			var tone: float = (_tri(p1) * 0.64 + sin(p2 * TAU) * 0.36) * env * 0.30
			samples[idx] = clampf(samples[idx] + tone, -0.98, 0.98)
	return _pack_wav(samples)


func _synth_self_trap_bonk() -> AudioStreamWAV:
	var dur: float = 0.38
	var count: int = int(SAMPLE_RATE * dur)
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)
	var p: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var f: float = 420.0 * pow(135.0 / 420.0, clampf(t / 0.24, 0.0, 1.0))
		var wob: float = sin(TAU * 18.0 * t) * 24.0 * exp(-t / 0.20)
		p += maxf(60.0, f + wob) / float(SAMPLE_RATE)
		var env: float = clampf(t / 0.005, 0.0, 1.0) * exp(-t / 0.16)
		samples[i] = (_tri(p) * 0.7 + sin(p * TAU * 1.5) * 0.28) * env * 0.56
	return _pack_wav(samples)


func _synth_ko_pop() -> AudioStreamWAV:
	var dur: float = 0.20
	var count: int = int(SAMPLE_RATE * dur)
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)
	var p: float = 0.0
	var prev_n: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var f: float = lerpf(620.0, 140.0, clampf(t / 0.08, 0.0, 1.0))
		p += f / float(SAMPLE_RATE)
		var pop: float = sin(p * TAU) * exp(-t / 0.036) * 0.68
		var n: float = _sample_noise(i + 7400)
		var hp: float = n - prev_n
		prev_n = n
		samples[i] = pop + hp * exp(-t / 0.045) * 0.40
	return _pack_wav(samples)


func _synth_finish_fanfare() -> AudioStreamWAV:
	var dur: float = 1.05
	var count: int = int(SAMPLE_RATE * dur)
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)
	var notes: Array[float] = [523.25, 659.25, 783.99, 1046.5]
	for n_idx: int in range(notes.size()):
		var freq: float = notes[n_idx]
		var start_idx: int = int(float(n_idx) * 0.085 * SAMPLE_RATE)
		var note_len: int = int(0.68 * SAMPLE_RATE)
		var p1: float = 0.0
		var p2: float = 0.0
		for j: int in range(note_len):
			var idx: int = start_idx + j
			if idx >= count:
				break
			var lt: float = float(j) / float(SAMPLE_RATE)
			var env: float = (lt / 0.014) if lt < 0.014 else exp(-((lt - 0.014) / 0.24))
			p1 += freq / float(SAMPLE_RATE)
			p2 += (freq * 2.0) / float(SAMPLE_RATE)
			var tone: float = (_tri(p1) * 0.66 + sin(p2 * TAU) * 0.34) * env * 0.34
			samples[idx] = clampf(samples[idx] + tone, -0.98, 0.98)
	return _pack_wav(samples)


func _synth_tick(urgent: bool) -> AudioStreamWAV:
	var dur: float = 0.055
	var count: int = int(SAMPLE_RATE * dur)
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)
	var phase: float = 0.0
	var lp: float = 0.0
	var cutoff: float = 2500.0 if urgent else 1550.0
	var alpha: float = clampf(TAU * cutoff / float(SAMPLE_RATE), 0.05, 0.9)
	for i: int in range(count):
		var t: float = float(i) / float(SAMPLE_RATE)
		var f_start: float = 1120.0 if urgent else 720.0
		var f_end: float = 620.0 if urgent else 430.0
		var freq: float = f_start * pow(f_end / f_start, clampf(t / 0.032, 0.0, 1.0))
		phase += freq / float(SAMPLE_RATE)
		var osc: float = (1.0 if (phase - floor(phase)) < 0.5 else -1.0) if urgent else _tri(phase)
		lp += alpha * (osc - lp)
		samples[i] = lp * exp(-t / 0.015) * (0.36 if urgent else 0.26)
	return _pack_wav(samples)
