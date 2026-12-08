class_name Audio
extends Node
## Every sound of the game: player foley, the workshop, the snow machines, the shop and the ambience.
## Game and UI code call the static `Audio.play(id)` / `Audio.play_at(id, position)`; without an Audio node in the
## tree (UI previews, UI tests) those calls do nothing. Continuous sounds (footsteps, belt, machines, sled, ambience)
## are driven here from the game state, so the game code only reports one-off events.
## All files are CC0, see res://assets/audio/CREDITS.md.

const DIR := "res://assets/audio/"

## One-shots. files: variations (picked at random, never the same twice in a row); db: volume; pitch: random
## pitch spread (+-); bus: "SFX" unless given.
const SOUNDS := {
	# Player
	"step_snow": {"files": ["step_snow_0", "step_snow_1", "step_snow_2", "step_snow_3", "step_snow_4"], "db": -15.0, "pitch": 0.08},
	"step_wood": {"files": ["step_wood_0", "step_wood_1", "step_wood_2", "step_wood_3", "step_wood_4"], "db": -17.0, "pitch": 0.06},
	"jump": {"files": ["jump_0", "jump_1"], "db": -20.0, "pitch": 0.08},
	"land_snow": {"files": ["land_snow_0", "land_snow_1", "land_snow_2"], "db": -13.0, "pitch": 0.06},
	"land_wood": {"files": ["land_wood_0", "land_wood_1", "land_wood_2"], "db": -15.0, "pitch": 0.06},
	"dig_shovel": {"files": ["dig_shovel_0", "dig_shovel_1", "dig_shovel_2", "dig_shovel_3", "dig_shovel_4"], "db": -8.0, "pitch": 0.1},
	"dig_scraper": {"files": ["dig_scraper_0", "dig_scraper_1", "dig_scraper_2"], "db": -8.0, "pitch": 0.1},
	"drop": {"files": ["snow_drop_0", "snow_drop_1", "snow_drop_2"], "db": -12.0, "pitch": 0.1},
	"bucket_full": {"files": ["bucket_full"], "db": -14.0, "pitch": 0.0, "bus": "UI"},
	"bucket_place": {"files": ["bucket_place_0", "bucket_place_1"], "db": -9.0, "pitch": 0.05},
	"belt_ding": {"files": ["belt_ding"], "db": -13.0, "pitch": 0.02, "bus": "UI"},
	"door": {"files": ["door_0", "door_1"], "db": -16.0, "pitch": 0.05},
	# Workshop
	"furnace": {"files": ["furnace_whoosh_0", "furnace_whoosh_1"], "db": -4.0, "pitch": 0.08, "range": 14.0},
	"acorns": {"files": ["acorns_0", "acorns_1", "acorns_2"], "db": -9.0, "pitch": 0.05, "bus": "UI"},
	"acorn_tick": {"files": ["acorn_tick_0", "acorn_tick_1", "acorn_tick_2"], "db": -15.0, "pitch": 0.0, "bus": "UI"},
	# Machines and sled
	"get_in": {"files": ["get_in"], "db": -12.0, "pitch": 0.05},
	"get_out": {"files": ["get_out"], "db": -12.0, "pitch": 0.05},
	"plow_start": {"files": ["plow_wind"], "db": -10.0, "pitch": 0.04},
	"dozer_start": {"files": ["dozer_hiss"], "db": -12.0, "pitch": 0.06},
	"hopper": {"files": ["hopper_0", "hopper_1", "hopper_2"], "db": -17.0, "pitch": 0.12},
	"unload": {"files": ["unload"], "db": -8.0, "pitch": 0.04},
	# UI
	"shop_open": {"files": ["ui_open"], "db": -14.0, "pitch": 0.0, "bus": "UI"},
	"shop_close": {"files": ["ui_close"], "db": -15.0, "pitch": 0.0, "bus": "UI"},
	"tab": {"files": ["ui_tab_0", "ui_tab_1", "ui_tab_2"], "db": -16.0, "pitch": 0.04, "bus": "UI"},
	"move": {"files": ["ui_move"], "db": -20.0, "pitch": 0.05, "bus": "UI"},
	"buy": {"files": ["ui_buy"], "db": -8.0, "pitch": 0.0, "bus": "UI"},
	"deny": {"files": ["ui_deny"], "db": -18.0, "pitch": 0.0, "bus": "UI"},
	"equip": {"files": ["ui_equip"], "db": -14.0, "pitch": 0.04, "bus": "UI"},
	"notify": {"files": ["ui_notify"], "db": -18.0, "pitch": 0.0, "bus": "UI"},
	"overtake": {"files": ["belt_ding"], "db": -8.0, "pitch": 0.0, "bus": "UI"},      # the party race: I passed someone
	"overtaken": {"files": ["ui_deny"], "db": -12.0, "pitch": 0.0, "bus": "UI"},     # someone passed me
	# Ambience
	"town_bells": {"files": ["town_bells"], "db": -24.0, "pitch": 0.0, "bus": "Ambience"},
	# The tower bell (the Mouse King marches in), the town bells ring for the Christmas morning
	"clock_strike": {"files": ["clock_strike"], "db": -6.0, "pitch": 0.0, "bus": "SFX"},
	"bells_win": {"files": ["town_bells"], "db": -6.0, "pitch": 0.0, "bus": "SFX"},
	# Unused since the midnight race is gone; kept for the Christmas morning finale
	"countdown_bell": {"files": ["clock_strike"], "db": -12.0, "pitch": 0.0, "bus": "SFX"},
	"close_call": {"files": ["close_call"], "db": -4.0, "pitch": 0.0, "bus": "SFX"},
	# The Mouse King's events (game/events.gd)
	"avalanche": {"files": ["avalanche_rumble"], "db": -3.0, "pitch": 0.0, "bus": "SFX"},
	"squeak": {"files": ["mouse_squeak_0", "mouse_squeak_1"], "db": -10.0, "pitch": 0.1, "range": 22.0},
	"mouse_bonk": {"files": ["mouse_bonk"], "db": -5.0, "pitch": 0.08},
	"raid_alarm": {"files": ["raid_alarm"], "db": -5.0, "pitch": 0.0, "bus": "SFX"},
	"boss_arrive": {"files": ["boss_arrive"], "db": -3.0, "pitch": 0.0, "bus": "SFX"},
	# Firework pranks (game/fireworks.gd; the whistle plays on the rocket itself). Made in code: .wav
	"fw_bang": {"files": ["fw_bang"], "db": -2.0, "pitch": 0.08, "range": 40.0},
	"fw_ring": {"files": ["fw_ring"], "db": -10.0, "pitch": 0.0, "bus": "UI"},
	"fw_muffled": {"files": ["fw_muffled"], "db": -6.0, "pitch": 0.05, "bus": "UI"},
}

## Loops: file, top volume, bus; with a range they are 3D and sit on a world node.
const LOOPS := {
	"wind": {"file": "amb_wind", "db": -21.0, "bus": "Ambience"},
	"room": {"file": "amb_room", "db": -26.0, "bus": "Ambience"},
	"fire": {"file": "fire_loop", "db": -9.0, "bus": "Ambience", "range": 9.0},
	"clock": {"file": "clock_loop", "db": -14.0, "bus": "Ambience", "range": 7.0},
	"belt": {"file": "belt_loop", "db": -12.0, "bus": "SFX", "range": 10.0},
	"snowplow": {"file": "plow_loop", "db": -8.0, "bus": "SFX", "range": 22.0},
	"bulldozer": {"file": "dozer_loop", "db": -9.0, "bus": "SFX", "range": 28.0},
	"sled": {"file": "sled_loop", "db": -13.0, "bus": "SFX", "range": 12.0},
	"music": {"file": "music_bed", "db": -16.0, "bus": "Music"},
	"storm": {"file": "storm_loop", "db": -8.0, "bus": "Ambience"},
	"last_minute": {"file": "clock_loop", "db": -4.0, "bus": "SFX"},
}

## The background music bed ducks to this level while the music box plays somewhere in the workshop,
## and goes silent at the counter and in the shop, where the box is the music.
const MUSIC_UNDER_BOX := 0.12
const BOX_NEAR := Vector2(3.0, 8.0)   # metres from the box: full silence of the bed .. no extra ducking

## Drosselmeyer's music box (a snow globe playing "We Wish You a Merry Christmas") plays now and then in the workshop.
const MUSIC_BOX := {"file": "music_box", "db": -14.0, "range": 12.0, "pause": Vector2(35.0, 70.0)}
const ONE_SHOT_VOICES := 10
const SILENT_DB := -60.0
const STEP_SPEED := 0.5
const LAND_SPEED := 4.0

static var _inst: Audio
## How often each sound has played (read by the tests).
static var counts := {}
## 0..1: the loud ticking and the music going up. Nothing raises it since the midnight race is gone.
static var tension := 0.0

var main: Node
var _streams := {}
var _last := {}
var _voices: Array[AudioStreamPlayer] = []
var _voices_3d: Array[AudioStreamPlayer3D] = []
var _loops := {}
var _step_phase := 0.0
var _on_floor := true
var _fall_speed := 0.0
var _inside := false
var _bells_in := 25.0
var _machine_loops := {}
var _hopper_last := {}
var _hopper_cool := 0.0
var _sled_last := Vector3.INF
var _sled_speed := 0.0
var _music: AudioStreamPlayer3D
var _music_in := 4.0
var _all: Array[Node] = []
var _counting: Tween


## Plays a one-shot that is not placed in the world (player foley, UI).
static func play(id: String) -> void:
	counts[id] = counts.get(id, 0) + 1
	if _inst != null:
		_inst._play(id, null)


static func play_pitched(id: String, pitch: float) -> void:
	counts[id] = counts.get(id, 0) + 1
	if _inst != null:
		_inst._play(id, null, pitch)


## Plays a one-shot at a point in the world.
static func play_at(id: String, pos: Vector3) -> void:
	counts[id] = counts.get(id, 0) + 1
	if _inst != null:
		_inst._play(id, pos)


## Stops every sound and gives the mixer a moment to release them. Tests await this before quitting, otherwise
## the engine reports the streams still playing at exit as leaked.
static func shutdown() -> void:
	if _inst == null:
		return
	var a := _inst
	a.main = null
	if a._counting != null:
		a._counting.kill()
	for p in a._all:
		p.stop()
	var end := Time.get_ticks_msec() + 500
	while Time.get_ticks_msec() < end:
		await a.get_tree().process_frame


func _enter_tree() -> void:
	_inst = self
	tension = 0.0
	process_mode = Node.PROCESS_MODE_ALWAYS
	_preload_all()


## Loads every sound up front: loaded on its first play, a sound stalls that frame (the first dig, the
## avalanche, the thieves).
func _preload_all() -> void:
	for id in SOUNDS:
		for f in SOUNDS[id]["files"]:
			_stream(f)
	for id in LOOPS:
		_stream(LOOPS[id]["file"])


func _exit_tree() -> void:
	if _inst == self:
		_inst = null


## Hooks the continuous sounds to the game root (main.gd) once its world is built.
func attach(game: Node) -> void:
	main = game
	for i in ONE_SHOT_VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_voices.append(p)
		_all.append(p)
	for i in 6:
		var p3 := AudioStreamPlayer3D.new()
		main.world.add_child(p3)
		_voices_3d.append(p3)
		_all.append(p3)
	_loop("wind", null)
	_loop("room", null)
	_loop("fire", main.world.node("FurnaceLight"))
	_loop("clock", main.world.node("Gear"))
	var belt := Node3D.new()
	main.world.add_child(belt)
	var a: Vector3 = main.world.marker("ConveyorStart").origin
	var b: Vector3 = main.world.marker("ConveyorEnd").origin
	belt.global_position = a.lerp(b, 0.5)
	_loop("belt", belt)
	_loop("music", null)
	_loop("storm", null)
	_loop("last_minute", null)
	_music =AudioStreamPlayer3D.new()
	_music.stream = _stream(MUSIC_BOX["file"])
	_music.bus = &"Music"
	_music.max_distance = MUSIC_BOX["range"]
	_music.unit_size = 3.0
	_music.volume_db = SILENT_DB
	_all.append(_music)
	var dross := main.world.node("Drosselmeyer") as Node3D
	(dross if dross != null else main.world).add_child(_music)


func _stream(file: String) -> AudioStream:
	if not _streams.has(file):
		var path := DIR + file + ".ogg"
		if not ResourceLoader.exists(path):
			path = DIR + file + ".wav"
		_streams[file] = load(path)
	return _streams[file]


func _play(id: String, pos, pitch_override := 0.0) -> void:
	var s: Dictionary = SOUNDS.get(id, {})
	if s.is_empty():
		push_warning("Audio: unknown sound " + id)
		return
	var files: Array = s["files"]
	var i := randi() % files.size()
	if files.size() > 1 and i == _last.get(id, -1):
		i = (i + 1) % files.size()
	_last[id] = i
	var stream := _stream(files[i])
	var pitch := 1.0 + randf_range(-1.0, 1.0) * float(s.get("pitch", 0.0))
	if pitch_override > 0.0:
		pitch = pitch_override
	var bus: StringName = s.get("bus", "SFX")
	if pos == null or _voices_3d.is_empty():
		var p := _free_voice(_voices) as AudioStreamPlayer
		p.stream = stream
		p.volume_db = s["db"]
		p.pitch_scale = pitch
		p.bus = bus
		p.play()
	else:
		var p3 := _free_voice(_voices_3d) as AudioStreamPlayer3D
		p3.stream = stream
		p3.volume_db = s["db"]
		p3.pitch_scale = pitch
		p3.bus = bus
		p3.max_distance = s.get("range", 20.0)
		p3.unit_size = 3.0
		p3.global_position = pos
		p3.play()


## A free player from the pool, or the one that has played the longest.
func _free_voice(pool: Array) -> Node:
	var best: Node = null
	var best_t := -1.0
	for p in pool:
		if not p.playing:
			return p
		var t: float = p.get_playback_position()
		if t > best_t:
			best_t = t
			best = p
	return best


func _loop(id: String, at: Node, parent: Node = null) -> Node:
	var l: Dictionary = LOOPS[id]
	var stream := _stream(l["file"]).duplicate() as AudioStreamOggVorbis
	stream.loop = true
	var p: Node
	if l.has("range"):
		var p3 := AudioStreamPlayer3D.new()
		p3.max_distance = l["range"]
		p3.unit_size = 2.5
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p = p3
		if parent != null:
			parent.add_child(p3)
		elif at != null:
			at.add_child(p3)
		else:
			main.world.add_child(p3)
	else:
		p = AudioStreamPlayer.new()
		add_child(p)
	p.stream = stream
	p.bus = l["bus"]
	p.volume_db = SILENT_DB
	# the first play of a stream reads it through (~50 ms on a slow laptop browser): pay that now, not mid game
	p.play()
	p.stop()
	_all.append(p)
	_loops[id] = p
	return p


## Fades a loop towards `level` (0..1 of its top volume). A silent loop stops (no mixing cost on the web) and
## comes back at a random point; `own_playback` false leaves starting and stopping to the caller.
func _level(p: Node, top_db: float, level: float, delta: float, speed := 3.0, own_playback := true) -> void:
	var target := SILENT_DB if level <= 0.001 else top_db + linear_to_db(level)
	p.volume_db = move_toward(p.volume_db, target, delta * speed * 20.0)
	if not own_playback:
		return
	if p.volume_db <= SILENT_DB and p.playing:
		p.stop()
	elif p.volume_db > SILENT_DB and not p.playing:
		p.play(randf() * p.stream.get_length())


func _process(delta: float) -> void:
	if main == null or not main.ready_done:
		return
	var inside: bool = main.world.is_inside(main.cam.global_position - Vector3.UP * 0.5)
	var w := 1.0 if inside else 0.0
	_level(_loops["wind"], LOOPS["wind"]["db"], 1.0 - w, delta, 1.0)
	var storm: float = main.events.storm if main.get("events") != null else 0.0
	_level(_loops["storm"], LOOPS["storm"]["db"], storm * (1.0 - w * 0.8), delta, 1.0)
	_level(_loops["room"], LOOPS["room"]["db"], w, delta, 1.0)
	# The fire and the clock are inside the workshop: walls don't stop sound in the engine, so mute them outdoors.
	_level(_loops["fire"], LOOPS["fire"]["db"], w, delta, 1.5)
	_level(_loops["clock"], LOOPS["clock"]["db"], w, delta, 1.5)
	_level(_loops["belt"], LOOPS["belt"]["db"], 1.0 if main.receiver.is_busy() else 0.0, delta, 2.0)
	var near := _box_nearness()
	_music_box(delta, w, near)
	var bed := 1.0
	if _music.playing and w > 0.5:
		bed = lerpf(MUSIC_UNDER_BOX, 0.0, near)
	_level(_loops["music"], LOOPS["music"]["db"], bed, delta, 1.2 if bed < 1.0 else 0.6)
	(_loops["music"] as AudioStreamPlayer).pitch_scale = 1.0 + 0.12 * tension
	var tick := _loops["last_minute"] as AudioStreamPlayer
	_level(tick, LOOPS["last_minute"]["db"], 0.4 + 0.6 * tension if tension > 0.0 else 0.0, delta, 4.0)
	tick.pitch_scale = 1.0 + 0.35 * tension
	if not get_tree().paused and not (main.finale != null and main.finale.done):     # no idle town bells over the story or the result
		_bells(delta, inside)
	_player()
	_machines(delta)
	_sled(delta)


## 1 at the counter and in the shop, 0 from BOX_NEAR.y metres away.
func _box_nearness() -> float:
	if main.mode == main.Mode.SHOP:
		return 1.0
	var d: float = main.cam.global_position.distance_to(_music.global_position)
	return 1.0 - smoothstep(BOX_NEAR.x, BOX_NEAR.y, d)


func _music_box(delta: float, w: float, near: float) -> void:
	_level(_music, MUSIC_BOX["db"], w, delta, 1.0, false)
	if _music.playing:
		return
	_music_in -= delta
	if near > 0.5:
		_music_in = 0.0    # at the counter the box keeps playing, no pauses
	if _music_in <= 0.0:
		_music_in = randf_range(MUSIC_BOX["pause"].x, MUSIC_BOX["pause"].y)
		counts["music_box"] = counts.get("music_box", 0) + 1
		_music.play()


func _bells(delta: float, inside: bool) -> void:
	_bells_in -= delta
	if _bells_in <= 0.0:
		_bells_in = randf_range(45.0, 90.0)
		if not inside:
			play("town_bells")


func _player() -> void:
	var p: Player = main.player
	var walking: bool = main.mode == main.Mode.WALK
	var on_floor := p.is_on_floor()
	var indoors: bool = main.world.is_inside(p.global_position)
	if walking:
		if indoors != _inside:
			play("door")
		# One step every half period of the walk bob.
		var phase := floorf(p.bob_phase / PI)
		if phase != _step_phase and on_floor and Vector2(p.velocity.x, p.velocity.z).length() > STEP_SPEED:
			play("step_wood" if indoors else "step_snow")
		_step_phase = phase
		if not on_floor and _on_floor and p.velocity.y > 1.0:
			play("jump")
		if on_floor and not _on_floor and _fall_speed > LAND_SPEED:
			play("land_wood" if indoors else "land_snow")
	_inside = indoors
	_fall_speed = maxf(0.0, -p.velocity.y) if not on_floor else 0.0
	_on_floor = on_floor


func _machines(delta: float) -> void:
	_hopper_cool = maxf(0.0, _hopper_cool - delta)
	for id in main.machines:
		var m: Machine = main.machines[id]
		if not _machine_loops.has(id):
			_machine_loops[id] = _loop(id, null, m)
			_hopper_last[id] = m.hopper
		var p := _machine_loops[id] as AudioStreamPlayer3D
		var speed := clampf(Vector2(m.velocity.x, m.velocity.z).length() / float(m.stats["speed"]), 0.0, 1.0)
		# Idles while someone sits in it, runs up with speed; silent when parked and empty.
		var level := (0.45 + 0.55 * speed) if m.driven else 0.0
		_level(p, LOOPS[id]["db"], level, delta, 2.0)
		p.pitch_scale = lerpf(p.pitch_scale, 0.85 + 0.35 * speed, minf(1.0, delta * 4.0))
		if m.hopper > _hopper_last[id] + 0.5 and _hopper_cool <= 0.0:
			_hopper_cool = 0.32
			play_at("hopper", m.global_position)
		_hopper_last[id] = m.hopper


func _sled(delta: float) -> void:
	var s: Sled = main.sled
	if s == null:
		return
	if not _loops.has("sled"):
		_loop("sled", null, s)
	var pos := s.global_position
	if _sled_last != Vector3.INF and delta > 0.0:
		var v := Vector2(pos.x - _sled_last.x, pos.z - _sled_last.z).length() / delta
		_sled_speed = lerpf(_sled_speed, v, minf(1.0, delta * 6.0))
	_sled_last = pos
	var level := clampf((_sled_speed - 0.3) / 4.0, 0.0, 1.0)
	_level(_loops["sled"], LOOPS["sled"]["db"], level, delta, 4.0)
	(_loops["sled"] as AudioStreamPlayer3D).pitch_scale = 0.9 + 0.2 * level


## The furnace pays out: acorns tumble and a short count clicks up with the amount.
static func pay_out(amount: int) -> void:
	play("acorns")
	if _inst != null:
		_inst._count(amount)


func _count(amount: int) -> void:
	var ticks := clampi(roundi(amount / 25.0), 3, 9)
	if _counting != null:
		_counting.kill()
	_counting = create_tween()
	for i in ticks:
		_counting.tween_interval(0.07)
		_counting.tween_callback(_tick.bind(1.0 + 0.04 * i))


func _tick(pitch: float) -> void:
	counts["acorn_tick"] = counts.get("acorn_tick", 0) + 1
	_play("acorn_tick", null, pitch)
