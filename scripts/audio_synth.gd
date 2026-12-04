class_name AudioSynth
extends Node

# Cozy celesta music box + howling blizzard wind + muffled indoor fireplace crackle +
# snowball cannon pops + Kazakh emote babble + Boss/Mouse/Grinch/Santa SFX!
const SAMPLE_RATE := 22050.0

var _sfx_player: AudioStreamPlayer
var _sfx_pb: AudioStreamGeneratorPlayback
var _music_player: AudioStreamPlayer
var _music_pb: AudioStreamGeneratorPlayback

var _muted: bool = false
var _voices: Array[Dictionary] = []
var _music_active: bool = false
var _note_timer: float = 0.0
var _note_idx: int = 0
var _lp_noise: float = 0.0

var _wind_level: float = 0.0
var _fire_level: float = 0.0
var _wind_bp1: float = 0.0
var _wind_bp2: float = 0.0
var _wind_lfo: float = 0.0

const MELODY := [79, 76, 79, 75, 76, 74, 72, 72, 72, 71, 71, 71, 72, 76, 72, 79, 81, 79, 76, 74, 72, 74, 76, 72]
const BASS   := [52, 59, 64, 52, 57, 60, 48, 55, 60, 47, 55, 59, 48, 55, 60, 52, 57, 64, 53, 60, 55, 59, 48, 55]

var _mel_phase: float = 0.0
var _bass_phase: float = 0.0
var _mel_freq: float = 440.0
var _bass_freq: float = 220.0


func _ready() -> void:
	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	var sfx_stream := AudioStreamGenerator.new()
	sfx_stream.mix_rate = SAMPLE_RATE
	sfx_stream.buffer_length = 0.12
	_sfx_player.stream = sfx_stream
	_sfx_player.volume_db = -5.5
	add_child(_sfx_player)
	_sfx_player.play()
	_sfx_pb = _sfx_player.get_stream_playback() as AudioStreamGeneratorPlayback

	_music_player = AudioStreamPlayer.new()
	_music_player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	var m_stream := AudioStreamGenerator.new()
	m_stream.mix_rate = SAMPLE_RATE
	m_stream.buffer_length = 0.18
	_music_player.stream = m_stream
	_music_player.volume_db = -14.5
	add_child(_music_player)
	_music_player.play()
	_music_pb = _music_player.get_stream_playback() as AudioStreamGeneratorPlayback


func start_music() -> void:
	_music_active = true
	if _sfx_player != null and not _sfx_player.playing:
		_sfx_player.play()
		_sfx_pb = _sfx_player.get_stream_playback() as AudioStreamGeneratorPlayback
	if _music_player != null and not _music_player.playing:
		_music_player.play()
		_music_pb = _music_player.get_stream_playback() as AudioStreamGeneratorPlayback


func set_muted(m: bool) -> void:
	_muted = m
	_sfx_player.volume_db = -80.0 if m else -5.5
	_music_player.volume_db = -80.0 if m else -14.5


func play_dig(is_melt: bool, combo: int = 0) -> void:
	if _muted: return
	var p := 1.0 + clampf(float(combo) * 0.025, 0.0, 0.45)
	if is_melt: _add_voice("hiss", 760.0 * p, 0.14, 0.22)
	else: _add_voice("crunch", 220.0 * p, 0.11, 0.28)


func play_nut() -> void:
	if _muted: return
	var scale_notes := [784.0, 880.0, 987.8, 1046.5, 1174.7, 1318.5]
	var f: float = scale_notes[GameState.combo_count % scale_notes.size()]
	_add_voice("celesta", f, 0.14, 0.18)


func play_pellet() -> void:
	if _muted: return
	_add_voice("thud", 260.0, 0.075, 0.34)
	_add_voice("hiss", 1100.0, 0.06, 0.18, 0.01)


func play_emote_babble() -> void:
	if _muted: return
	# Playful cartoon voice babble!
	var base_f := randf_range(290.0, 440.0)
	_add_voice("horn", base_f, 0.07, 0.26, 0.0)
	_add_voice("horn", base_f * 1.22, 0.07, 0.26, 0.08)
	_add_voice("horn", base_f * 0.92, 0.09, 0.26, 0.16)
	_add_voice("horn", base_f * 1.35, 0.09, 0.26, 0.25)


func play_sip() -> void:
	if _muted: return
	_add_voice("whoosh", 380.0, 0.15, 0.22, 0.0)
	_add_voice("celesta", 880.0, 0.22, 0.26, 0.12)
	_add_voice("celesta", 1174.7, 0.28, 0.26, 0.20)


func play_freeze() -> void:
	if _muted: return
	_add_voice("celesta", 1975.5, 0.22, 0.32, 0.0)
	_add_voice("celesta", 1568.0, 0.26, 0.30, 0.06)
	_add_voice("crunch", 480.0, 0.25, 0.34, 0.02)


func play_clink() -> void:
	if _muted: return
	_add_voice("celesta", 1760.0, 0.09, 0.26)
	_add_voice("celesta", 2093.0, 0.11, 0.20, 0.03)


func play_trap_snap() -> void:
	if _muted: return
	_add_voice("thud", 110.0, 0.22, 0.50)
	_add_voice("crunch", 540.0, 0.16, 0.38, 0.01)
	_add_voice("squeak_down", 920.0, 0.20, 0.30, 0.03)


func play_windup() -> void:
	if _muted: return
	_add_voice("click", 640.0, 0.045, 0.22)


func play_lantern_lit() -> void:
	if _muted: return
	_add_voice("celesta", 587.3, 0.28, 0.28, 0.0)
	_add_voice("celesta", 880.0, 0.32, 0.28, 0.07)
	_add_voice("celesta", 1174.7, 0.45, 0.32, 0.14)


func play_mouse_attack() -> void:
	if _muted: return
	_add_voice("squeak_up", 1150.0, 0.12, 0.38, 0.0)
	_add_voice("squeak_down", 1550.0, 0.15, 0.36, 0.09)
	_add_voice("thud", 140.0, 0.16, 0.34, 0.02)


func play_mouse_bonk() -> void:
	if _muted: return
	_add_voice("whoosh", 520.0, 0.12, 0.28)
	_add_voice("squeak_down", 1320.0, 0.16, 0.30, 0.02)
	_add_voice("celesta", 1046.5, 0.20, 0.26, 0.06)


func play_king_roar() -> void:
	if _muted: return
	_add_voice("horn", 130.8, 0.55, 0.46, 0.0)
	_add_voice("horn", 155.6, 0.55, 0.42, 0.12)
	_add_voice("horn", 123.5, 0.75, 0.48, 0.28)
	_add_voice("thud", 82.0, 0.45, 0.44, 0.05)


func play_king_attack() -> void:
	if _muted: return
	_add_voice("thud", 78.0, 0.40, 0.54, 0.0)
	_add_voice("horn", 164.8, 0.36, 0.38, 0.04)
	_add_voice("hiss", 480.0, 0.38, 0.32, 0.06)


func play_grinch_laugh() -> void:
	if _muted: return
	_add_voice("horn", 260.0, 0.12, 0.32, 0.0)
	_add_voice("horn", 230.0, 0.12, 0.32, 0.12)
	_add_voice("horn", 195.0, 0.16, 0.34, 0.24)
	_add_voice("horn", 165.0, 0.22, 0.36, 0.38)


func play_sleigh_bells() -> void:
	if _muted: return
	var notes := [659.25, 659.25, 659.25, 659.25, 783.99, 523.25, 587.33, 659.25]
	var times := [0.0, 0.14, 0.28, 0.52, 0.66, 0.80, 0.94, 1.08]
	for i in range(notes.size()):
		_add_voice("celesta", notes[i] * 2.0, 0.24, 0.26, times[i])


func play_firework() -> void:
	if _muted: return
	_add_voice("hiss", 420.0, 0.36, 0.28, 0.0)
	_add_voice("celesta", 1046.5, 0.30, 0.28, 0.08)
	_add_voice("celesta", 1318.5, 0.34, 0.28, 0.14)
	_add_voice("celesta", 1568.0, 0.44, 0.32, 0.20)


func play_gift() -> void:
	if _muted: return
	_add_voice("celesta", 784.0, 0.24, 0.30, 0.0)
	_add_voice("celesta", 987.8, 0.26, 0.28, 0.06)
	_add_voice("celesta", 1174.7, 0.28, 0.28, 0.12)
	_add_voice("celesta", 1568.0, 0.42, 0.32, 0.18)


func play_upgrade(steam: bool = false) -> void:
	if _muted: return
	_add_voice("celesta", 523.25, 0.25, 0.30, 0.0)
	_add_voice("celesta", 659.25, 0.28, 0.28, 0.06)
	_add_voice("celesta", 783.99, 0.38, 0.32, 0.12)
	if steam:
		_add_voice("hiss", 520.0, 0.35, 0.28, 0.05)


func play_throw() -> void:
	if _muted: return
	_add_voice("whoosh", 240.0, 0.16, 0.24)


func _add_voice(kind: String, freq: float, dur: float, amp: float, delay: float = 0.0) -> void:
	if _voices.size() > 24:
		_voices.pop_front()
	_voices.append({
		"kind": kind,
		"freq": freq,
		"dur": dur,
		"amp": amp,
		"t": -delay,
		"phase": 0.0,
	})


func _process(delta: float) -> void:
	var indoor_damp := 0.22 if GameState.inside_shelter else 1.0
	var target_w := ((0.35 + float(GameState.blizzard_intensity) * 0.22) * indoor_damp) if GameState.blizzard_active else 0.0
	_wind_level = lerpf(_wind_level, target_w, minf(1.0, delta * 3.0))
	_fire_level = lerpf(_fire_level, 1.0 if GameState.inside_shelter else 0.0, minf(1.0, delta * 3.5))
	_fill_sfx()
	_fill_music()


func _fill_sfx() -> void:
	if _sfx_pb == null:
		return
	var frames := _sfx_pb.get_frames_available()
	if frames <= 0:
		return
	var dt := 1.0 / SAMPLE_RATE
	for _i in range(frames):
		var s := 0.0
		if _wind_level > 0.01 and not _muted:
			_wind_lfo += dt * 0.9
			var raw_n := randf_range(-1.0, 1.0)
			var cutoff := 0.08 + 0.06 * (0.5 + 0.5 * sin(_wind_lfo * 2.1 + sin(_wind_lfo * 0.7)))
			_wind_bp1 += cutoff * (raw_n - _wind_bp1 - 0.18 * _wind_bp2)
			_wind_bp2 += cutoff * _wind_bp1
			s += clampf(_wind_bp1 * 1.4, -0.5, 0.5) * _wind_level * 0.55

		# Cozy indoor fireplace crackle when sheltered inside Drosselmeyer's Shop!
		if _fire_level > 0.05 and not _muted:
			if randf() < 0.0022:
				s += randf_range(-0.35, 0.35) * _fire_level
			s += randf_range(-0.025, 0.025) * _fire_level

		for idx in range(_voices.size() - 1, -1, -1):
			var v: Dictionary = _voices[idx]
			var t := float(v["t"]) + dt
			v["t"] = t
			if t < 0.0:
				continue
			var dur := float(v["dur"])
			if t >= dur:
				_voices.remove_at(idx)
				continue
			var env := exp(-t / (dur * 0.38)) * minf(1.0, t * 110.0)
			var kind := str(v["kind"])
			var freq := float(v["freq"])
			var amp := float(v["amp"])
			if kind == "celesta":
				var ph := float(v["phase"]) + freq * dt * TAU
				v["phase"] = ph
				s += (sin(ph) * 0.78 + sin(ph * 2.0) * 0.16 + sin(ph * 4.0) * 0.06) * env * amp
			elif kind == "horn":
				var ph := float(v["phase"]) + freq * dt * TAU
				v["phase"] = ph
				s += (sin(ph) * 0.55 + sin(ph * 2.0) * 0.28 + sin(ph * 3.0) * 0.17) * env * amp
			elif kind == "thud":
				var f_now := freq * exp(-t * 6.5)
				var ph := float(v["phase"]) + f_now * dt * TAU
				v["phase"] = ph
				s += sin(ph) * env * amp
			elif kind == "squeak_up":
				var f_now := freq * (1.0 + t * 4.5)
				var ph := float(v["phase"]) + f_now * dt * TAU
				v["phase"] = ph
				s += (sin(ph) * 0.7 + sin(ph * 2.0) * 0.3) * env * amp
			elif kind == "squeak_down":
				var f_now := maxf(180.0, freq * (1.0 - t * 3.2))
				var ph := float(v["phase"]) + f_now * dt * TAU
				v["phase"] = ph
				s += (sin(ph) * 0.7 + sin(ph * 2.0) * 0.3) * env * amp
			elif kind == "click":
				var ph := float(v["phase"]) + freq * dt * TAU
				v["phase"] = ph
				s += (sin(ph) * 0.6 + randf_range(-0.4, 0.4)) * env * amp
			elif kind == "crunch":
				_lp_noise = lerpf(_lp_noise, randf_range(-1.0, 1.0), 0.22)
				var ph := float(v["phase"]) + freq * dt * TAU
				v["phase"] = ph
				s += (_lp_noise * 0.75 + sin(ph) * 0.25) * env * amp
			elif kind == "hiss":
				_lp_noise = lerpf(_lp_noise, randf_range(-1.0, 1.0), 0.35)
				s += _lp_noise * env * amp * 0.65
			else:
				var ph := float(v["phase"]) + (freq * (1.0 + t * 1.8)) * dt * TAU
				v["phase"] = ph
				s += sin(ph) * env * amp
		s = clampf(s, -0.88, 0.88)
		_sfx_pb.push_frame(Vector2(s, s))


func _fill_music() -> void:
	if _music_pb == null:
		return
	var frames := _music_pb.get_frames_available()
	if frames <= 0:
		return
	if not _music_active or _muted:
		for _i in range(frames):
			_music_pb.push_frame(Vector2.ZERO)
		return

	var step_dur := 0.38 if GameState.inside_shelter else (0.26 if (GameState.blizzard_active or GameState.king_active) else 0.34)
	var dt := 1.0 / SAMPLE_RATE
	for _i in range(frames):
		if _note_timer <= 0.0:
			_mel_freq = 440.0 * pow(2.0, (float(MELODY[_note_idx]) - 69.0) / 12.0)
			_bass_freq = 440.0 * pow(2.0, (float(BASS[_note_idx]) - 69.0) / 12.0)
		_note_timer += dt
		if _note_timer >= step_dur:
			_note_timer = 0.0
			_note_idx = (_note_idx + 1) % MELODY.size()

		_mel_phase += _mel_freq * dt * TAU
		_bass_phase += _bass_freq * dt * TAU
		var attack := minf(1.0, _note_timer * 65.0)
		var env_m := exp(-_note_timer / 0.19) * attack
		var env_b := exp(-_note_timer / 0.32) * attack
		var mel := (sin(_mel_phase) * 0.8 + sin(_mel_phase * 2.0) * 0.2) * env_m * 0.19
		var bas := sin(_bass_phase) * env_b * 0.10
		_music_pb.push_frame(Vector2(mel + bas, mel + bas))
