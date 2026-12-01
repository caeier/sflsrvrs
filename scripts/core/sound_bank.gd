extends Node
class_name SoundBank

## Procedural low-fatiguing SFX & generative "play-and-rest" ambient music engine.
## Uses a pre-baked sine LUT, 1-pole IIR low-pass filtering, pink noise air sweeps,
## cosine edge envelopes, pentatonic XP scaling, micro-debouncing, and dynamic bus ducking.

const SFX_RATE: int = 22050
const CHORD_RATE: int = 16000
const PAD_RATE: int = 11025
const BELL_RATE: int = 12000
const SFX_POOL_SIZE: int = 24
const SFX_POOL_SIZE_WEB: int = 12
const MUSIC_POOL_SIZE: int = 12

const LUT_SIZE: int = 2048
const LUT_MASK: int = 2047
const LUT_SCALE: float = 2048.0 / TAU
const NOISE_SIZE: int = 4096
const NOISE_MASK: int = 4095

# Strict C-Major / A-Minor Pentatonic frequency ratios anchored to C5 (523.25 Hz)
const XP_PENTATONIC: Array[float] = [
	1.0,
	1.122462, # D5
	1.259921, # E5
	1.498307, # G5
	1.681793, # A5
	2.0,      # C6
	2.244924, # D6
	2.519842, # E6
]

const CHORD_Am7_BASS: float = 110.00   # A2
const CHORD_Fmaj7_BASS: float = 87.31  # F2
const CHORD_Csus2_BASS: float = 130.81 # C3
const CHORD_G6sus4_BASS: float = 98.00 # G2
const CHORD_Dm7_BASS: float = 146.83   # D3
const CHORD_Em7_BASS: float = 164.81   # E3

static var _sine_lut: PackedFloat32Array = PackedFloat32Array()
static var _noise_lut: PackedFloat32Array = PackedFloat32Array()
static var _cached_streams: Dictionary = {}
static var _cached_music_streams: Dictionary = {}

var muted: bool = false:
	set = _set_muted

var played_count: int = 0
var debounced_count: int = 0
var last_xp_pitch: float = 1.0
var init_duration_ms: float = 0.0

var _streams: Dictionary = {}
var _music_streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _player_groups: Array[String] = []
var _player_priorities: PackedInt32Array = PackedInt32Array()
var _player_start_sec: PackedFloat64Array = PackedFloat64Array()

var _music_players: Array[AudioStreamPlayer] = []
var _music_cursor: int = 0
var _music_lpf: AudioEffectLowPassFilter = null

var _sfx_bus_name: StringName = &"Master"
var _music_bus_name: StringName = &"Master"
var _music_bus_idx: int = -1

var _xp_streak: int = 0
var _last_xp_sec: float = -100.0
var _last_play_sec: Dictionary = {}
var _min_intervals: Dictionary = {
	"hit": 0.065,
	"kill": 0.055,
	"xp": 0.048,
	"shoot": 0.075,
	"blade_flick": 0.075,
	"heavy_heave": 0.140,
	"flame_cast": 0.140,
	"thunder_zap": 0.140,
	"enemy_cast": 0.280,
	"slash_whoosh": 0.090,
	"nova": 0.090,
	"hurt": 0.180,
	"heal": 0.140,
	"ui_hover": 0.045,
	"chest_tick": 0.028,
}
var _priorities: Dictionary = {
	"ui_hover": 1,
	"hit": 2,
	"xp": 3,
	"shoot": 3,
	"blade_flick": 3,
	"heavy_heave": 4,
	"flame_cast": 4,
	"slash_whoosh": 4,
	"kill": 4,
	"thunder_zap": 5,
	"enemy_cast": 5,
	"nova": 5,
	"hurt": 6,
	"ui_confirm": 7,
	"chest_tick": 6,
	"chest_drum": 7,
	"chest_lock": 8,
	"chest_open": 8,
	"chest_surge": 8,
	"chest_burst": 9,
	"heal": 8,
	"level_up": 10,
	"evo_riser": 10,
	"evo_fusion": 11,
	"chest_fanfare_1": 10,
	"chest_fanfare_3": 10,
	"chest_fanfare_5": 11,
	"victory": 12,
	"defeat": 12,
}
var _jitter_ids: Dictionary = {
	"hit": true,
	"kill": true,
	"slash_whoosh": true,
	"shoot": true,
	"blade_flick": true,
	"heavy_heave": true,
	"flame_cast": true,
	"thunder_zap": true,
	"enemy_cast": true,
	"nova": true,
	"chest_tick": true,
}

# Play-and-Rest ambient state machine
var _music_duck_db: float = 0.0
var _music_target_duck_db: float = 0.0
var _music_target_cutoff_hz: float = 4800.0
var _music_cutoff_hz: float = 4800.0
var _music_hold_phrases: bool = false

var _music_state: String = "rest" # "rest", "chord_wait"
var _music_timer: float = 0.9
var _phrase_chords_left: int = 0
var _chord_index: int = 0
var _bell_events: Array[Dictionary] = []
var _warmup_queue: Array[String] = []

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	var t0: int = Time.get_ticks_usec()
	_ensure_sine_lut()
	_rng.randomize()
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.has_feature("web"):
		# Godot WebAudio creates a SampleNode + AudioWorkletNode per play(); slightly widen rapid SFX intervals to curb GC churn.
		_min_intervals["hit"] = 0.115
		_min_intervals["kill"] = 0.095
		_min_intervals["xp"] = 0.078
		_min_intervals["shoot"] = 0.115
		_min_intervals["blade_flick"] = 0.115
		_min_intervals["slash_whoosh"] = 0.125
		_min_intervals["nova"] = 0.145
		_min_intervals["enemy_cast"] = 0.360
	_setup_buses()
	_build_sfx_pool()
	_build_music_pool()
	for wid in ["xp", "hit", "kill", "slash_whoosh", "hurt", "shoot", "nova", "level_up", "heal", "ui_hover", "ui_confirm"]:
		_ensure_sound_built(wid)
	_warmup_queue = [
		"music", "blade_flick", "heavy_heave", "flame_cast", "thunder_zap", "enemy_cast",
		"chest_open", "chest_drum", "chest_tick", "chest_lock",
		"chest_surge", "chest_burst", "evo_riser", "evo_fusion",
		"chest_fanfare_1", "chest_fanfare_3", "chest_fanfare_5", "victory", "defeat",
	]
	reset_music_phrase()
	init_duration_ms = float(Time.get_ticks_usec() - t0) / 1000.0


func _process(delta: float) -> void:
	_step_warmup_queue()
	update_music(delta)


static func _ensure_sine_lut() -> void:
	if _sine_lut.size() != LUT_SIZE:
		_sine_lut.resize(LUT_SIZE)
		for i in range(LUT_SIZE):
			_sine_lut[i] = sin(TAU * float(i) / float(LUT_SIZE))
	if _noise_lut.size() != NOISE_SIZE:
		_noise_lut.resize(NOISE_SIZE)
		var lcg: int = 0x13579BDF
		for i in range(NOISE_SIZE):
			lcg = (lcg * 1664525 + 1013904223) & 0x7FFFFFFF
			_noise_lut[i] = (float(lcg) / 1073741823.5) - 1.0


func _set_muted(value: bool) -> void:
	muted = value
	if muted:
		stop_all()


func toggle_mute() -> bool:
	muted = not muted
	return muted


func has_sound(sound_id: String) -> bool:
	return _streams.has(sound_id) or _is_supported_sfx(sound_id)


func _step_warmup_queue() -> void:
	if _warmup_queue.is_empty():
		return
	var next_id: String = _warmup_queue.pop_front()
	if next_id == "music":
		_ensure_music_timbres_built()
	else:
		_ensure_sound_built(next_id)


func _ensure_music_timbres_built() -> void:
	if _music_streams.size() >= 3:
		return
	if _cached_music_streams.size() >= 3:
		_music_streams = _cached_music_streams.duplicate()
		return
	_build_music_timbres()
	_cached_music_streams = _music_streams.duplicate()


func _is_supported_sfx(sound_id: String) -> bool:
	return sound_id in [
		"xp", "hit", "kill", "slash_whoosh", "hurt", "shoot", "nova", "level_up",
		"blade_flick", "heavy_heave", "flame_cast", "thunder_zap", "enemy_cast",
		"heal", "ui_hover", "ui_confirm", "victory", "defeat",
		"chest_open", "chest_drum", "chest_surge", "chest_burst", "chest_tick", "chest_lock",
		"chest_fanfare_1", "chest_fanfare_3", "chest_fanfare_5", "evo_riser", "evo_fusion",
	]


func _ensure_sound_built(sound_id: String) -> AudioStreamWAV:
	var existing: AudioStreamWAV = _streams.get(sound_id, null)
	if existing != null:
		return existing
	var cached: AudioStreamWAV = _cached_streams.get(sound_id, null)
	if cached != null:
		_streams[sound_id] = cached
		return cached
	var built: AudioStreamWAV = _synthesize_sfx_by_id(sound_id)
	if built != null:
		_streams[sound_id] = built
		_cached_streams[sound_id] = built
	return built


func stop_all() -> void:
	for i in range(_players.size()):
		_players[i].stop()
		_player_groups[i] = ""
		_player_priorities[i] = 0
	for mp in _music_players:
		mp.stop()


func stop_group(group_name: String) -> void:
	if group_name == "":
		return
	for i in range(_players.size()):
		if _player_groups[i] == group_name:
			_players[i].stop()
			_player_groups[i] = ""
			_player_priorities[i] = 0


func set_music_duck(target_gain_db: float, hold_phrases: bool = false) -> void:
	_music_target_duck_db = clampf(target_gain_db, -36.0, 0.0)
	_music_hold_phrases = hold_phrases
	_music_target_cutoff_hz = 1950.0 if _music_target_duck_db <= -6.0 else 4800.0


func reset_music_phrase() -> void:
	_music_state = "rest"
	_music_timer = 0.25
	_phrase_chords_left = 0
	_chord_index = 0
	_bell_events.clear()
	for mp in _music_players:
		mp.stop()


func get_music_duck_db() -> float:
	return _music_duck_db


func get_music_bus_cutoff_hz() -> float:
	return _music_cutoff_hz


func get_active_music_voices() -> int:
	var count: int = 0
	for mp in _music_players:
		if mp.playing:
			count += 1
	return count


func get_debug_stats() -> Dictionary:
	return {
		"init_ms": init_duration_ms,
		"sfx_count": _streams.size(),
		"music_timbres": _music_streams.size(),
		"played_count": played_count,
		"debounced_count": debounced_count,
		"muted": muted,
		"music_state": _music_state,
		"music_duck_db": _music_duck_db,
		"music_cutoff_hz": _music_cutoff_hz,
		"music_voices": get_active_music_voices(),
	}


func play(sound_id: String, pitch_scale: float = 1.0, volume_offset_db: float = 0.0, group: String = "") -> void:
	if muted or _players.is_empty():
		return
	var stream: AudioStreamWAV = _ensure_sound_built(sound_id)
	if stream == null:
		return

	var now_sec: float = float(Time.get_ticks_usec()) / 1000000.0
	var min_cd: float = float(_min_intervals.get(sound_id, 0.0))
	if min_cd > 0.0:
		var last_t: float = float(_last_play_sec.get(sound_id, -100.0))
		if (now_sec - last_t) < min_cd:
			debounced_count += 1
			return
	_last_play_sec[sound_id] = now_sec

	var final_pitch: float = pitch_scale
	if sound_id == "xp":
		if (now_sec - _last_xp_sec) < 0.45:
			_xp_streak = mini(_xp_streak + 1, 16)
		else:
			_xp_streak = 0
		_last_xp_sec = now_sec
		var note_idx: int = _xp_streak if _xp_streak <= 7 else (6 if (_xp_streak & 1) == 0 else 7)
		final_pitch = clampf(pitch_scale * XP_PENTATONIC[note_idx], 0.5, 3.0)
		last_xp_pitch = final_pitch
	elif _jitter_ids.has(sound_id):
		final_pitch = clampf(pitch_scale * _rng.randf_range(0.975, 1.025), 0.35, 3.0)

	var prio: int = int(_priorities.get(sound_id, 5))
	var active_voices: int = 0
	var free_idx: int = -1
	var evict_idx: int = -1
	var evict_prio: int = prio
	var evict_time: float = INF

	for i in range(_players.size()):
		if not _players[i].playing:
			if free_idx == -1:
				free_idx = i
		else:
			active_voices += 1
			var p_prio: int = _player_priorities[i]
			if p_prio <= evict_prio:
				if p_prio < evict_prio or _player_start_sec[i] < evict_time:
					evict_prio = p_prio
					evict_time = _player_start_sec[i]
					evict_idx = i

	var slot: int = free_idx if free_idx != -1 else evict_idx
	if slot == -1:
		return

	var poly_trim_db: float = -minf(6.0, float(active_voices) * 0.38) if prio < 9 else -minf(2.5, float(active_voices) * 0.14)
	var base_db: float = clampf(-5.5 + volume_offset_db + poly_trim_db, -28.0, 2.0)

	var p: AudioStreamPlayer = _players[slot]
	p.stop()
	p.stream = stream
	p.pitch_scale = final_pitch
	p.volume_db = base_db
	p.play()
	_player_groups[slot] = group
	_player_priorities[slot] = prio
	_player_start_sec[slot] = now_sec
	played_count += 1


func update_music(delta: float) -> void:
	if delta <= 0.0:
		return
	var step: float = clampf(delta, 0.0, 0.25)

	_music_duck_db = lerpf(_music_duck_db, _music_target_duck_db, clampf(step * 4.5, 0.0, 1.0))
	_music_cutoff_hz = lerpf(_music_cutoff_hz, _music_target_cutoff_hz, clampf(step * 4.5, 0.0, 1.0))
	if _music_bus_idx >= 0 and AudioServer.get_bus_count() > _music_bus_idx:
		AudioServer.set_bus_volume_db(_music_bus_idx, -8.2 + _music_duck_db)
	if _music_lpf != null:
		_music_lpf.cutoff_hz = _music_cutoff_hz

	if muted or _music_players.is_empty():
		return

	for i in range(_bell_events.size() - 1, -1, -1):
		var ev: Dictionary = _bell_events[i]
		ev["delay"] = float(ev["delay"]) - step
		if float(ev["delay"]) <= 0.0:
			if not _music_hold_phrases:
				_play_music_voice("amb_bell", float(ev["freq"]) / 440.0, float(ev["vol_db"]))
			_bell_events[i] = _bell_events[_bell_events.size() - 1]
			_bell_events.pop_back()

	if _music_hold_phrases:
		return

	_music_timer -= step
	if _music_timer > 0.0:
		return

	if _music_state == "rest":
		_phrase_chords_left = 4
		_music_state = "chord_wait"
		_trigger_next_ambient_chord()
	else:
		if _phrase_chords_left > 0:
			_trigger_next_ambient_chord()
		else:
			_music_state = "rest"
			_music_timer = _rng.randf_range(0.9, 1.5)


func _trigger_next_ambient_chord() -> void:
	_ensure_music_timbres_built()
	_phrase_chords_left -= 1
	var bass_hz: float = CHORD_Am7_BASS
	var pads: Array[float] = []
	var bells: Array[float] = []

	match _chord_index % 8:
		0: # Am7
			bass_hz = CHORD_Am7_BASS
			pads = [261.63, 329.63, 392.00]
			bells = [440.00, 523.25, 659.25, 783.99, 880.00]
		1: # Fmaj7
			bass_hz = CHORD_Fmaj7_BASS
			pads = [261.63, 329.63, 440.00]
			bells = [523.25, 659.25, 880.00, 783.99]
		2: # Csus2
			bass_hz = CHORD_Csus2_BASS
			pads = [293.66, 392.00, 523.25]
			bells = [523.25, 587.33, 659.25, 783.99, 1046.50]
		3: # G6 open (D4 - G4 - B4, zero muddy cluster!)
			bass_hz = CHORD_G6sus4_BASS
			pads = [293.66, 392.00, 493.88]
			bells = [392.00, 493.88, 587.33, 659.25, 783.99]
		4: # Dm7
			bass_hz = CHORD_Dm7_BASS
			pads = [261.63, 349.23, 440.00]
			bells = [587.33, 698.46, 880.00, 523.25, 659.25]
		5: # Am9
			bass_hz = CHORD_Am7_BASS
			pads = [246.94, 329.63, 392.00]
			bells = [493.88, 659.25, 783.99, 880.00]
		6: # Fmaj7 (low warm voicing)
			bass_hz = CHORD_Fmaj7_BASS
			pads = [220.00, 329.63, 440.00]
			bells = [440.00, 523.25, 659.25, 880.00]
		_: # Em7
			bass_hz = CHORD_Em7_BASS
			pads = [246.94, 329.63, 392.00]
			bells = [392.00, 493.88, 659.25, 783.99]

	_chord_index = (_chord_index + 1) % 8
	_play_music_voice("amb_bass", bass_hz / 110.0, -4.5)
	for idx in range(pads.size()):
		_play_music_voice("amb_pad", pads[idx] / 220.0, -7.2 - float(idx) * 1.1)

	var bell_count: int = _rng.randi_range(2, 3)
	for b in range(bell_count):
		var bfreq: float = bells[_rng.randi_range(0, bells.size() - 1)]
		_bell_events.append({
			"delay": 0.55 + float(b) * _rng.randf_range(0.55, 0.90),
			"freq": bfreq,
			"vol_db": _rng.randf_range(-11.5, -8.5),
		})

	# Crossfade smoothly across 4.4s pads instead of dropping into long dead silence
	_music_timer = _rng.randf_range(2.45, 2.85) if _phrase_chords_left > 0 else _rng.randf_range(2.80, 3.25)


func _play_music_voice(timbre_id: String, pitch_scale: float, volume_db: float) -> void:
	var stream: AudioStreamWAV = _music_streams.get(timbre_id, null)
	if stream == null or _music_players.is_empty():
		return
	var mp: AudioStreamPlayer = _music_players[_music_cursor]
	_music_cursor = (_music_cursor + 1) % _music_players.size()
	mp.stop()
	mp.stream = stream
	mp.pitch_scale = clampf(pitch_scale, 0.4, 3.0)
	mp.volume_db = volume_db
	mp.play()


func _setup_buses() -> void:
	var bus_count: int = AudioServer.get_bus_count()
	if bus_count <= 0:
		return

	var master_idx: int = AudioServer.get_bus_index("Master")
	if master_idx >= 0:
		var has_limiter: bool = false
		for e_idx in range(AudioServer.get_bus_effect_count(master_idx)):
			if AudioServer.get_bus_effect(master_idx, e_idx) is AudioEffectHardLimiter:
				has_limiter = true
				break
		if not has_limiter:
			var limiter := AudioEffectHardLimiter.new()
			limiter.ceiling_db = -1.0
			limiter.pre_gain_db = 0.0
			AudioServer.add_bus_effect(master_idx, limiter)

	var sfx_idx: int = AudioServer.get_bus_index("SFX")
	if sfx_idx == -1 and not OS.has_feature("web"):
		sfx_idx = AudioServer.get_bus_count()
		AudioServer.add_bus(sfx_idx)
		AudioServer.set_bus_name(sfx_idx, "SFX")
		AudioServer.set_bus_send(sfx_idx, "Master")
	if sfx_idx >= 0:
		_sfx_bus_name = &"SFX"
		var has_sfx_lpf: bool = false
		var has_comp: bool = false
		for e_idx in range(AudioServer.get_bus_effect_count(sfx_idx)):
			var fx: AudioEffect = AudioServer.get_bus_effect(sfx_idx, e_idx)
			if fx is AudioEffectLowPassFilter:
				has_sfx_lpf = true
			elif fx is AudioEffectCompressor:
				has_comp = true
		if not has_sfx_lpf:
			var sfx_lpf := AudioEffectLowPassFilter.new()
			sfx_lpf.cutoff_hz = 6200.0
			sfx_lpf.resonance = 0.25
			sfx_lpf.db = AudioEffectFilter.FILTER_12DB
			AudioServer.add_bus_effect(sfx_idx, sfx_lpf)
		if not has_comp:
			var comp := AudioEffectCompressor.new()
			comp.threshold = -14.0
			comp.ratio = 3.2
			comp.attack_us = 12000.0
			comp.release_ms = 140.0
			comp.gain = 0.0
			AudioServer.add_bus_effect(sfx_idx, comp)

	var music_idx: int = AudioServer.get_bus_index("Music")
	if music_idx == -1 and not OS.has_feature("web"):
		music_idx = AudioServer.get_bus_count()
		AudioServer.add_bus(music_idx)
		AudioServer.set_bus_name(music_idx, "Music")
		AudioServer.set_bus_send(music_idx, "Master")
	if music_idx >= 0:
		_music_bus_name = &"Music"
		_music_bus_idx = music_idx
		AudioServer.set_bus_volume_db(music_idx, -8.2)
		_music_lpf = null
		for e_idx in range(AudioServer.get_bus_effect_count(music_idx)):
			var mfx: AudioEffect = AudioServer.get_bus_effect(music_idx, e_idx)
			if mfx is AudioEffectLowPassFilter:
				_music_lpf = mfx as AudioEffectLowPassFilter
				break
		if _music_lpf == null:
			_music_lpf = AudioEffectLowPassFilter.new()
			_music_lpf.cutoff_hz = 4800.0
			_music_lpf.resonance = 0.15
			_music_lpf.db = AudioEffectFilter.FILTER_12DB
			AudioServer.add_bus_effect(music_idx, _music_lpf)


func _build_sfx_pool() -> void:
	var pool_cap: int = SFX_POOL_SIZE_WEB if OS.has_feature("web") else SFX_POOL_SIZE
	_player_priorities.resize(pool_cap)
	_player_start_sec.resize(pool_cap)
	for i in range(pool_cap):
		var p := AudioStreamPlayer.new()
		p.bus = _sfx_bus_name
		p.max_polyphony = 1
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(p)
		_players.append(p)
		_player_groups.append("")
		_player_priorities[i] = 0
		_player_start_sec[i] = -100.0


func _build_music_pool() -> void:
	for i in range(MUSIC_POOL_SIZE):
		var mp := AudioStreamPlayer.new()
		mp.bus = _music_bus_name
		mp.max_polyphony = 1
		mp.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(mp)
		_music_players.append(mp)


func _synthesize_sfx_by_id(sound_id: String) -> AudioStreamWAV:
	match sound_id:
		"xp": return _synth_tone_lut(0.094, 523.25, 523.25, 3000.0, 31.0, 0.40, 0.16, 0.10)
		"hit": return _synth_hit_tap()
		"kill": return _synth_bubble_pop()
		"slash_whoosh": return _synth_pink_whoosh()
		"hurt": return _synth_tone_lut(0.165, 142.0, 68.0, 680.0, 16.0, 0.48, 0.0, 0.25)
		"shoot": return _synth_tone_lut(0.078, 660.0, 330.0, 2200.0, 32.0, 0.34, 0.14, 0.0)
		"blade_flick": return _synth_tone_lut(0.056, 1180.0, 720.0, 2800.0, 48.0, 0.28, 0.12, 0.0)
		"heavy_heave": return _synth_tone_lut(0.125, 290.0, 130.0, 1250.0, 22.0, 0.40, 0.10, 0.18)
		"flame_cast": return _synth_filtered_noise_hit(0.135, 145.0, 1250.0, 0.42)
		"thunder_zap": return _synth_chord_arpeggio([659.25, 987.77, 1318.51], 0.012, 0.18, 3400.0, 0.34)
		"enemy_cast": return _synth_tone_lut(0.115, 622.25, 466.16, 2100.0, 26.0, 0.28, 0.10, 0.14)
		"nova": return _synth_chord_arpeggio([220.0, 440.0, 659.25], 0.0, 0.24, 2500.0, 0.42)
		"level_up": return _synth_chord_arpeggio([440.00, 523.25, 659.25, 783.99, 880.00], 0.068, 0.36, 3000.0, 0.44)
		"heal": return _synth_chord_arpeggio([523.25, 783.99, 1046.50], 0.055, 0.24, 2800.0, 0.38)
		"ui_hover": return _synth_tone_lut(0.028, 880.0, 880.0, 2400.0, 70.0, 0.20, 0.0, 0.0)
		"ui_confirm": return _synth_chord_arpeggio([659.25, 880.00], 0.036, 0.11, 3200.0, 0.34)
		"victory": return _synth_chord_arpeggio([440.00, 523.25, 659.25, 783.99, 1046.50, 1318.51], 0.082, 0.56, 3600.0, 0.45)
		"defeat": return _synth_chord_arpeggio([659.25, 523.25, 440.00, 329.63], 0.135, 0.48, 2200.0, 0.40)
		"chest_open": return _synth_chord_arpeggio([329.63, 440.00, 659.25], 0.032, 0.22, 2600.0, 0.42)
		"chest_drum": return _synth_filtered_noise_hit(0.075, 110.0, 950.0, 0.45)
		"chest_surge": return _synth_surge(0.70)
		"chest_burst": return _synth_filtered_noise_hit(0.32, 220.0, 2600.0, 0.52, [440.0, 659.25, 880.0])
		"chest_tick": return _synth_tone_lut(0.026, 1174.66, 1174.66, 2800.0, 85.0, 0.34, 0.0, 0.28)
		"chest_lock": return _synth_chord_arpeggio([587.33, 880.00, 1174.66], 0.022, 0.14, 3400.0, 0.40)
		"chest_fanfare_1": return _synth_chord_arpeggio([440.00, 523.25, 659.25], 0.070, 0.34, 3200.0, 0.44)
		"chest_fanfare_3": return _synth_chord_arpeggio([440.00, 523.25, 659.25, 783.99, 880.00], 0.078, 0.42, 3400.0, 0.46)
		"chest_fanfare_5": return _synth_chord_arpeggio([440.00, 523.25, 659.25, 783.99, 880.00, 1046.50, 1318.51], 0.082, 0.55, 3800.0, 0.48)
		"evo_riser": return _synth_evo_riser(0.84)
		"evo_fusion": return _synth_chord_arpeggio([440.00, 659.25, 880.00, 1108.73, 1318.51], 0.036, 0.62, 3800.0, 0.48)
	return null


func _build_music_timbres() -> void:
	var lut: PackedFloat32Array = _sine_lut

	# 1. amb_pad: 4.4s Stereo decorrelated LP-filtered pad centered at A3 (220 Hz) for seamless crossfades
	var pad_count: int = int(4.4 * float(PAD_RATE))
	var pad_l := PackedFloat32Array()
	var pad_r := PackedFloat32Array()
	pad_l.resize(pad_count)
	pad_r.resize(pad_count)
	var alpha_pad: float = _lpf_alpha(1550.0, PAD_RATE)
	var lp_l: float = 0.0
	var lp_r: float = 0.0
	var ph_l1: float = 0.0
	var ph_r1: float = float(LUT_SIZE) * 0.08
	var d_l1: float = 220.0 * float(LUT_SIZE) / float(PAD_RATE)
	var d_r1: float = 220.6 * float(LUT_SIZE) / float(PAD_RATE)
	var atk_end: int = int(float(pad_count) * 0.22)
	var rel_start: int = int(float(pad_count) * 0.52)
	for i in range(pad_count):
		var env: float = 1.0
		if i < atk_end:
			var uu: float = float(i) / float(atk_end)
			env = uu * uu * (3.0 - 2.0 * uu)
		elif i > rel_start:
			var ur: float = float(pad_count - 1 - i) / float(pad_count - 1 - rel_start)
			env = ur * ur * (3.0 - 2.0 * ur)
		var il: int = int(ph_l1) & LUT_MASK
		var ir: int = int(ph_r1) & LUT_MASK
		var raw_l: float = lut[il] * 0.72 + lut[(il * 2) & LUT_MASK] * 0.12 + lut[(il >> 1) & LUT_MASK] * 0.16
		var raw_r: float = lut[ir] * 0.72 + lut[(ir * 2) & LUT_MASK] * 0.12 + lut[(ir >> 1) & LUT_MASK] * 0.16
		lp_l += alpha_pad * (raw_l - lp_l)
		lp_r += alpha_pad * (raw_r - lp_r)
		pad_l[i] = lp_l * env * 0.40
		pad_r[i] = lp_r * env * 0.40
		ph_l1 += d_l1
		ph_r1 += d_r1
	_music_streams["amb_pad"] = _make_stereo_pcm16(pad_l, pad_r, PAD_RATE)

	# 2. amb_bass: 4.8s warm deep sub-sine A2 (110 Hz) sustaining softly across chord changes
	var bass_count: int = int(4.8 * float(PAD_RATE))
	var bass := PackedFloat32Array()
	bass.resize(bass_count)
	var alpha_bass: float = _lpf_alpha(520.0, PAD_RATE)
	var lp_b: float = 0.0
	var ph_b: float = 0.0
	var dp_b: float = 110.0 * float(LUT_SIZE) / float(PAD_RATE)
	var b_atk: int = int(float(bass_count) * 0.18)
	var b_rel: int = int(float(bass_count) * 0.48)
	for i in range(bass_count):
		var env: float = 1.0
		if i < b_atk:
			var uu: float = float(i) / float(b_atk)
			env = uu * uu * (3.0 - 2.0 * uu)
		elif i > b_rel:
			var ur: float = float(bass_count - 1 - i) / float(bass_count - 1 - b_rel)
			env = ur * ur * (3.0 - 2.0 * ur)
		var ib: int = int(ph_b) & LUT_MASK
		var ib_fifth: int = int(ph_b * 1.5) & LUT_MASK
		var raw: float = lut[ib] * 0.84 + lut[ib_fifth] * 0.16
		lp_b += alpha_bass * (raw - lp_b)
		bass[i] = lp_b * env * 0.46
		ph_b += dp_b
	_music_streams["amb_bass"] = _make_mono_pcm16(bass, PAD_RATE)

	# 3. amb_bell: 1.5s ethereal soft bell droplet centered at A4 (440 Hz)
	var bell_count: int = int(1.5 * float(BELL_RATE))
	var bell := PackedFloat32Array()
	bell.resize(bell_count)
	var alpha_bell: float = _lpf_alpha(2400.0, BELL_RATE)
	var lp_bell: float = 0.0
	var ph_bl: float = 0.0
	var dp_bl: float = 440.0 * float(LUT_SIZE) / float(BELL_RATE)
	var exp_step: float = exp(-3.8 / float(BELL_RATE))
	var dec: float = 1.0
	var atk_bell: int = int(0.008 * float(BELL_RATE))
	for i in range(bell_count):
		var env: float = dec * (float(i) / float(atk_bell) if i < atk_bell else 1.0)
		var ibl: int = int(ph_bl) & LUT_MASK
		var raw: float = lut[ibl] * 0.74 + lut[(ibl * 2) & LUT_MASK] * 0.18 + lut[(ibl * 3) & LUT_MASK] * 0.08
		lp_bell += alpha_bell * (raw - lp_bell)
		bell[i] = lp_bell * env * 0.40
		ph_bl += dp_bl
		dec *= exp_step
	_music_streams["amb_bell"] = _make_mono_pcm16(bell, BELL_RATE)


func _synth_tone_lut(dur: float, f_start: float, f_end: float, cutoff_hz: float, exp_rate: float, gain: float, overtone2: float, sub_harm: float) -> AudioStreamWAV:
	var lut: PackedFloat32Array = _sine_lut
	var count: int = maxi(8, int(dur * float(SFX_RATE)))
	var buf := PackedFloat32Array()
	buf.resize(count)
	var alpha: float = _lpf_alpha(cutoff_hz, SFX_RATE)
	var lp: float = 0.0
	var ph: float = 0.0
	var dp_start: float = f_start * float(LUT_SIZE) / float(SFX_RATE)
	var dp_end: float = f_end * float(LUT_SIZE) / float(SFX_RATE)
	var exp_mul: float = exp(-exp_rate / float(SFX_RATE))
	var dec: float = gain
	var atk_n: int = maxi(4, int(0.004 * float(SFX_RATE)))
	var inv_n: float = 1.0 / float(maxi(1, count - 1))
	for i in range(count):
		var u: float = float(i) * inv_n
		var env: float = dec * (float(i) / float(atk_n) if i < atk_n else 1.0)
		var idx: int = int(ph) & LUT_MASK
		var raw: float = lut[idx] * 0.78
		if overtone2 > 0.0:
			raw += lut[(idx * 2) & LUT_MASK] * overtone2
		if sub_harm > 0.0:
			raw += lut[(int(ph * 0.5)) & LUT_MASK] * sub_harm
		lp += alpha * (raw - lp)
		buf[i] = lp * env
		ph += dp_start + (dp_end - dp_start) * u
		dec *= exp_mul
	return _make_mono_pcm16(buf, SFX_RATE)


func _synth_bubble_pop() -> AudioStreamWAV:
	var lut: PackedFloat32Array = _sine_lut
	var dur: float = 0.095
	var count: int = int(dur * float(SFX_RATE))
	var buf := PackedFloat32Array()
	buf.resize(count)
	var alpha: float = _lpf_alpha(1750.0, SFX_RATE)
	var lp: float = 0.0
	var ph: float = 0.0
	var dp_lo: float = 165.0 * float(LUT_SIZE) / float(SFX_RATE)
	var dp_hi: float = 315.0 * float(LUT_SIZE) / float(SFX_RATE)
	var exp_mul: float = exp(-24.0 / float(SFX_RATE))
	var dec: float = 0.46
	var atk_n: int = maxi(4, int(0.004 * float(SFX_RATE)))
	var inv_n: float = 1.0 / float(maxi(1, count - 1))
	for i in range(count):
		var u: float = float(i) * inv_n
		var pitch_blend: float = 1.0 - (1.0 - u) * (1.0 - u)
		var env: float = dec * (float(i) / float(atk_n) if i < atk_n else 1.0)
		var idx: int = int(ph) & LUT_MASK
		var raw: float = lut[idx] * 0.78 + lut[(idx * 2) & LUT_MASK] * 0.18 + lut[(int(ph * 0.5)) & LUT_MASK] * 0.12
		lp += alpha * (raw - lp)
		buf[i] = lp * env
		ph += dp_lo + (dp_hi - dp_lo) * pitch_blend
		dec *= exp_mul
	return _make_mono_pcm16(buf, SFX_RATE)


func _synth_hit_tap() -> AudioStreamWAV:
	var lut: PackedFloat32Array = _sine_lut
	var nlut: PackedFloat32Array = _noise_lut
	var count: int = int(0.052 * float(SFX_RATE))
	var buf := PackedFloat32Array()
	buf.resize(count)
	var alpha: float = _lpf_alpha(1650.0, SFX_RATE)
	var lp: float = 0.0
	var b0: float = 0.0
	var ph: float = 0.0
	var dp_lo: float = 190.0 * float(LUT_SIZE) / float(SFX_RATE)
	var dp_hi: float = 78.0 * float(LUT_SIZE) / float(SFX_RATE)
	var exp_mul: float = exp(-52.0 / float(SFX_RATE))
	var dec: float = 0.44
	var atk_n: int = maxi(3, int(0.003 * float(SFX_RATE)))
	var inv_n: float = 1.0 / float(maxi(1, count - 1))
	for i in range(count):
		var u: float = float(i) * inv_n
		var env: float = dec * (float(i) / float(atk_n) if i < atk_n else 1.0)
		var body: float = lut[int(ph) & LUT_MASK] * 0.72
		var white: float = nlut[(i * 7 + 13) & NOISE_MASK]
		b0 = 0.84 * b0 + 0.16 * white
		lp += alpha * ((body + b0 * 0.36) - lp)
		buf[i] = lp * env
		ph += dp_lo + (dp_hi - dp_lo) * u
		dec *= exp_mul
	return _make_mono_pcm16(buf, SFX_RATE)


func _synth_pink_whoosh() -> AudioStreamWAV:
	var lut: PackedFloat32Array = _sine_lut
	var nlut: PackedFloat32Array = _noise_lut
	var dur: float = 0.165
	var count: int = int(dur * float(SFX_RATE))
	var buf := PackedFloat32Array()
	buf.resize(count)
	var b0: float = 0.0
	var b1: float = 0.0
	var b2: float = 0.0
	var lp: float = 0.0
	var ph: float = 0.0
	var dp_hi: float = 480.0 * float(LUT_SIZE) / float(SFX_RATE)
	var dp_lo: float = 290.0 * float(LUT_SIZE) / float(SFX_RATE)
	var a_hi: float = _lpf_alpha(1850.0, SFX_RATE)
	var a_lo: float = _lpf_alpha(520.0, SFX_RATE)
	var inv_n: float = 1.0 / float(maxi(1, count - 1))
	for i in range(count):
		var u: float = float(i) * inv_n
		var env: float = lut[int(u * float(LUT_SIZE) * 0.5) & LUT_MASK] * (1.0 - 0.62 * u)
		var white: float = nlut[(i * 3 + 91) & NOISE_MASK]
		b0 = 0.997 * b0 + white * 0.029
		b1 = 0.985 * b1 + white * 0.032
		b2 = 0.950 * b2 + white * 0.048
		var pink: float = clampf((b0 + b1 + b2 + white * 0.12) * 1.6, -1.0, 1.0)
		var sheen: float = lut[int(ph) & LUT_MASK] * 0.14
		var alpha: float = a_hi + (a_lo - a_hi) * u
		lp += alpha * ((pink * 0.72 + sheen) - lp)
		buf[i] = lp * env * 0.48
		ph += dp_hi + (dp_lo - dp_hi) * u
	return _make_mono_pcm16(buf, SFX_RATE)


func _synth_filtered_noise_hit(dur: float, sub_hz: float, cutoff_hz: float, gain: float, chord_hz: Array[float] = []) -> AudioStreamWAV:
	var lut: PackedFloat32Array = _sine_lut
	var nlut: PackedFloat32Array = _noise_lut
	var count: int = maxi(8, int(dur * float(CHORD_RATE)))
	var buf := PackedFloat32Array()
	buf.resize(count)
	var alpha: float = _lpf_alpha(cutoff_hz, CHORD_RATE)
	var lp: float = 0.0
	var p0: float = 0.0
	var p1: float = 0.0
	var ph_sub: float = 0.0
	var dp_sub: float = sub_hz * float(LUT_SIZE) / float(CHORD_RATE)
	var exp_rate: float = 10.5 if dur > 0.15 else 28.0
	var exp_mul: float = exp(-exp_rate / float(CHORD_RATE))
	var dec: float = gain
	var atk_n: int = maxi(4, int(0.005 * float(CHORD_RATE)))

	var chord_phases := PackedFloat32Array()
	var chord_steps := PackedFloat32Array()
	chord_phases.resize(chord_hz.size())
	chord_steps.resize(chord_hz.size())
	var chord_scale: float = 0.28 / maxf(1.0, float(chord_hz.size()))
	for c in range(chord_hz.size()):
		chord_phases[c] = 0.0
		chord_steps[c] = chord_hz[c] * float(LUT_SIZE) / float(CHORD_RATE)

	var inv_n: float = 1.0 / float(maxi(1, count - 1))
	for i in range(count):
		var u: float = float(i) * inv_n
		var env: float = dec * (float(i) / float(atk_n) if i < atk_n else 1.0)
		var w: float = nlut[(i * 5 + 211) & NOISE_MASK]
		p0 = 0.97 * p0 + 0.03 * w
		p1 = 0.88 * p1 + 0.12 * w
		var raw: float = (p0 + p1) * 0.55 + lut[int(ph_sub) & LUT_MASK] * 0.48
		for c in range(chord_steps.size()):
			raw += lut[int(chord_phases[c]) & LUT_MASK] * chord_scale
			chord_phases[c] += chord_steps[c]
		lp += alpha * (raw - lp)
		buf[i] = lp * env
		ph_sub += dp_sub * (1.0 - 0.55 * u)
		dec *= exp_mul
	return _make_mono_pcm16(buf, CHORD_RATE)


func _synth_surge(dur: float) -> AudioStreamWAV:
	var lut: PackedFloat32Array = _sine_lut
	var count: int = int(dur * float(CHORD_RATE))
	var buf := PackedFloat32Array()
	buf.resize(count)
	var lp: float = 0.0
	var ph: float = 0.0
	var dp_lo: float = 196.0 * float(LUT_SIZE) / float(CHORD_RATE)
	var dp_hi: float = 324.0 * float(LUT_SIZE) / float(CHORD_RATE)
	var a_lo: float = _lpf_alpha(650.0, CHORD_RATE)
	var a_hi: float = _lpf_alpha(2600.0, CHORD_RATE)
	var inv_n: float = 1.0 / float(maxi(1, count - 1))
	for i in range(count):
		var u: float = float(i) * inv_n
		var env: float = minf(1.0, u / 0.18) * minf(1.0, (1.0 - u) / 0.18)
		var idx: int = int(ph) & LUT_MASK
		var raw: float = lut[idx] * 0.52 + lut[int(ph * 1.5) & LUT_MASK] * 0.28 + lut[(idx * 2) & LUT_MASK] * 0.16
		var alpha: float = a_lo + (a_hi - a_lo) * u
		lp += alpha * (raw - lp)
		buf[i] = lp * env * 0.42
		ph += dp_lo + (dp_hi - dp_lo) * u
	return _make_mono_pcm16(buf, CHORD_RATE)


func _synth_evo_riser(dur: float) -> AudioStreamWAV:
	var lut: PackedFloat32Array = _sine_lut
	var count: int = int(dur * float(CHORD_RATE))
	var buf := PackedFloat32Array()
	buf.resize(count)
	var lp: float = 0.0
	var ph: float = 0.0
	var dp_lo: float = 220.0 * float(LUT_SIZE) / float(CHORD_RATE)
	var dp_hi: float = 440.0 * float(LUT_SIZE) / float(CHORD_RATE)
	var a_lo: float = _lpf_alpha(800.0, CHORD_RATE)
	var a_hi: float = _lpf_alpha(3200.0, CHORD_RATE)
	var inv_n: float = 1.0 / float(maxi(1, count - 1))
	for i in range(count):
		var u: float = float(i) * inv_n
		var env: float = clampf(u * 3.5, 0.0, 1.0) * clampf((1.0 - u) / 0.10, 0.0, 1.0)
		var idx: int = int(ph) & LUT_MASK
		var raw: float = lut[idx] * 0.62 + lut[int(ph * 1.5) & LUT_MASK] * 0.24 + lut[(idx * 2) & LUT_MASK] * 0.14
		var alpha: float = a_lo + (a_hi - a_lo) * u
		lp += alpha * (raw - lp)
		buf[i] = lp * env * 0.44
		ph += dp_lo + (dp_hi - dp_lo) * (u * u)
	return _make_mono_pcm16(buf, CHORD_RATE)


func _synth_chord_arpeggio(freqs: Array[float], step_delay: float, note_dur: float, cutoff_hz: float, gain: float) -> AudioStreamWAV:
	var lut: PackedFloat32Array = _sine_lut
	var total_dur: float = maxf(0.08, float(maxi(0, freqs.size() - 1)) * step_delay + note_dur + 0.03)
	var count: int = int(total_dur * float(CHORD_RATE))
	var raw_buf := PackedFloat32Array()
	raw_buf.resize(count)
	raw_buf.fill(0.0)

	var note_samples: int = maxi(8, int(note_dur * float(CHORD_RATE)))
	var atk_n: int = maxi(4, int(0.005 * float(CHORD_RATE)))
	var exp_mul: float = exp(-(5.5 / maxf(0.08, note_dur)) / float(CHORD_RATE))
	var note_norm: float = gain / sqrt(maxf(1.0, float(freqs.size()) * 0.6))

	for n_idx in range(freqs.size()):
		var f: float = freqs[n_idx]
		var start_s: int = int(float(n_idx) * step_delay * float(CHORD_RATE))
		var end_s: int = mini(count, start_s + note_samples)
		var ph: float = 0.0
		var dp: float = f * float(LUT_SIZE) / float(CHORD_RATE)
		var dec: float = note_norm
		for i in range(start_s, end_s):
			var li: int = i - start_s
			var env: float = dec * (float(li) / float(atk_n) if li < atk_n else 1.0)
			var idx: int = int(ph) & LUT_MASK
			var tone: float = lut[idx] * 0.74 + lut[(idx * 2) & LUT_MASK] * 0.16 + lut[(idx >> 1) & LUT_MASK] * 0.10
			raw_buf[i] += tone * env
			ph += dp
			dec *= exp_mul

	var alpha: float = _lpf_alpha(cutoff_hz, CHORD_RATE)
	var lp: float = 0.0
	for i in range(count):
		lp += alpha * (raw_buf[i] - lp)
		raw_buf[i] = lp
	return _make_mono_pcm16(raw_buf, CHORD_RATE)


func _lpf_alpha(cutoff_hz: float, rate: int) -> float:
	var rc: float = 1.0 / (TAU * maxf(20.0, cutoff_hz))
	var dt: float = 1.0 / float(maxi(1000, rate))
	return clampf(dt / (rc + dt), 0.01, 1.0)


func _make_mono_pcm16(samples: PackedFloat32Array, rate: int) -> AudioStreamWAV:
	var n: int = samples.size()
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	var taper: int = mini(36, maxi(1, n / 12))
	var tail_start: int = maxi(taper, n - taper)
	for i in range(taper):
		var s: float = samples[i] * (float(i) / float(taper))
		if s > 0.95: s = 0.95
		elif s < -0.95: s = -0.95
		bytes.encode_s16(i * 2, int(s * 32767.0))
	for i in range(taper, tail_start):
		var s: float = samples[i]
		if s > 0.95: s = 0.95
		elif s < -0.95: s = -0.95
		bytes.encode_s16(i * 2, int(s * 32767.0))
	for i in range(tail_start, n):
		var s: float = samples[i] * (float(n - 1 - i) / float(taper))
		if s > 0.95: s = 0.95
		elif s < -0.95: s = -0.95
		bytes.encode_s16(i * 2, int(s * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = bytes
	return wav


func _make_stereo_pcm16(left_samples: PackedFloat32Array, right_samples: PackedFloat32Array, rate: int) -> AudioStreamWAV:
	var n: int = mini(left_samples.size(), right_samples.size())
	var bytes := PackedByteArray()
	bytes.resize(n * 4)
	var taper: int = mini(48, maxi(1, n / 12))
	var tail_start: int = maxi(taper, n - taper)
	for i in range(taper):
		var g: float = float(i) / float(taper)
		var l: float = left_samples[i] * g
		var r: float = right_samples[i] * g
		if l > 0.95: l = 0.95
		elif l < -0.95: l = -0.95
		if r > 0.95: r = 0.95
		elif r < -0.95: r = -0.95
		bytes.encode_s16(i * 4, int(l * 32767.0))
		bytes.encode_s16(i * 4 + 2, int(r * 32767.0))
	for i in range(taper, tail_start):
		var l: float = left_samples[i]
		var r: float = right_samples[i]
		if l > 0.95: l = 0.95
		elif l < -0.95: l = -0.95
		if r > 0.95: r = 0.95
		elif r < -0.95: r = -0.95
		bytes.encode_s16(i * 4, int(l * 32767.0))
		bytes.encode_s16(i * 4 + 2, int(r * 32767.0))
	for i in range(tail_start, n):
		var g: float = float(n - 1 - i) / float(taper)
		var l: float = left_samples[i] * g
		var r: float = right_samples[i] * g
		if l > 0.95: l = 0.95
		elif l < -0.95: l = -0.95
		if r > 0.95: r = 0.95
		elif r < -0.95: r = -0.95
		bytes.encode_s16(i * 4, int(l * 32767.0))
		bytes.encode_s16(i * 4 + 2, int(r * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = true
	wav.data = bytes
	return wav
