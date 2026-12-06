class_name Finale
extends Node
## The race to midnight. The session starts at 4 pm on the tower clock and ends at midnight
## (Catalog.MIDNIGHT_SECONDS of play, one clock hour a minute). Clearing Catalog.CLEAR_GOAL of the snow that lay in the
## SnowArea at the start wins; the snow grows back, so the share can fall again.
## Time runs only while playing (see counting()). main.gd calls update() every frame and shows the result screen on `ended`.

signal ended(won: bool)

## Set by "Play again": the next game scene skips the story.
static var replay := false
## Selected solo session mode from the menu (false = Normal 8 min, true = Blitz 2 min).
static var blitz := false

const CHECK_INTERVAL := 0.5    # seconds between two measures of the snow (a sum over the whole field)
const TOLL_GAP := 1.1          # seconds between the twelve strokes of midnight

## Off in the test scripts (they play longer than a session). Online the room's clock runs it.
var enabled := true
var is_blitz := false
var session_seconds := Catalog.MIDNIGHT_SECONDS
var time := 0.0                # seconds of play counted so far
var done := false
var won := false
var defeated_by_mice := false
var start_volume := 0.0        # m3 of snow in the SnowArea at the start
var cleared := 0.0             # share of start_volume gone, 0..1
var melted := 0.0              # snow units this player brought to the furnace
var earned := 0                # acorns this player was paid
var end_hours := 0.0

var main: Node
var _check := 0.0
var _hands: Array = []         # [hour hand, minute hand] of every tower dial


func setup(main_node: Node) -> void:
	main = main_node
	if main.is_online():
		var net := main.get_node("/root/Net")
		is_blitz = bool(net.blitz)
		session_seconds = float(net.session_seconds)
	else:
		is_blitz = blitz
		session_seconds = Catalog.session_seconds(is_blitz)
	start_volume = main.snow.total_volume()
	for f in main.world.town.find_children("ClockFace*", "", true, false):
		var h := f.find_child("Hour", true, false) as Node3D
		var m := f.find_child("Minute", true, false) as Node3D
		if h != null and m != null:
			_hands.append([h, m])
	main.receiver.paid.connect(_on_paid)
	_set_hands()


## The clock face the player sees best from the square (its centre and outward normal), or {} without a tower.
func town_face() -> Dictionary:
	var best := {}
	var spawn: Vector3 = main.world.marker("PlayerSpawn").origin
	for f in main.world.town.find_children("ClockFace*", "", true, false):
		var n := (f as Node3D).global_basis.z.normalized()
		var p := (f as Node3D).global_position
		var score := n.dot((spawn - p).normalized())
		if best.is_empty() or score > best["score"]:
			best = {"pos": p, "normal": n, "score": score}
	return best


## The clock stands still in the story, during the first three notes (the clock note starts it), in the shop and
## while the game waits for a click (Esc, another browser tab, the pointer lock lost).
func counting() -> bool:
	var learning: bool = main.tutorial.active and main.tutorial.step < Tutorial.Step.CLOCK
	return enabled and not done and not learning and main.mode != main.Mode.SHOP and main.mouse_captured


func duration() -> float:
	return session_seconds


func clear_goal() -> float:
	return Catalog.clear_goal(is_blitz)


func update(delta: float) -> void:
	if done:
		return
	var dur := duration()
	if main.is_online():
		time = clampf(main.get_node("/root/Net").room_time(), time, dur)
	elif counting():
		time = minf(time + minf(delta, 0.1 * Engine.time_scale), dur)   # a long frame (tab back) is no jump
	_set_hands()
	_check -= delta
	if _check <= 0.0:
		_check = CHECK_INTERVAL
		measure()
	if not enabled:
		return
	if time >= dur:
		measure()      # the verdict takes a fresh count: a machine clears hundreds of units between two checks
	if cleared >= clear_goal():
		_end(true)
	elif time >= dur:
		_end(false)


## Recounts the share of the start snow that is gone. The one place the clearing is measured (see main.cleared_fraction()).
func measure() -> void:
	if start_volume > 0.0:
		cleared = clampf(1.0 - main.snow.total_volume() / start_volume, 0.0, 1.0)


## Progress toward the goal, 0..1 (1 = won).
func goal_progress() -> float:
	return clampf(cleared / clear_goal(), 0.0, 1.0)


## The clock time in hours, 16.0 .. 24.0.
func hours() -> float:
	return Catalog.CLOCK_START_HOUR + time / duration() * (24.0 - Catalog.CLOCK_START_HOUR)


## "7.05 pm", "11.59 pm", "Midnight" (no colon: the game's texts avoid them).
static func clock_text(h: float) -> String:
	var mins := int(floorf(h * 60.0 + 0.001))
	var hh := (mins / 60) % 24
	var mm := mins % 60
	if hh == 0 and mm == 0:
		return TranslationServer.translate("Midnight")
	var h12 := hh % 12
	if h12 == 0:
		h12 = 12
	var parts := {"h": h12, "h24": hh, "m": "%02d" % mm}
	if hh >= 12:
		return TranslationServer.translate("{h}.{m} pm").format(parts)
	return TranslationServer.translate("{h}.{m} am").format(parts)


func _set_hands() -> void:
	var h := hours()
	for pair in _hands:
		(pair[0] as Node3D).rotation.z = -fmod(h, 12.0) / 12.0 * TAU
		(pair[1] as Node3D).rotation.z = -fmod(h, 1.0) * TAU


func _on_paid(acorns: int, units: float, owner: int) -> void:
	if done or owner != main._owner_id():
		return
	melted += units
	earned += maxi(acorns, 0)


func fail_by_defeat() -> void:
	if done or not enabled:
		return
	defeated_by_mice = true
	Audio.play("boss_arrive")
	Audio.play("mouse_bonk")
	_end(false)


func _end(win: bool) -> void:
	done = true
	won = win
	end_hours = hours()
	if win:
		Audio.play("bells_win")
	elif not defeated_by_mice:
		# the strokes belong to this node: they stop with the session (Play again, Main menu)
		var t := Timer.new()
		t.wait_time = TOLL_GAP
		t.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(t)
		var left := [12]
		var strike := func():
			Audio.play("clock_strike")
			left[0] -= 1
			if left[0] <= 0:
				t.stop()
		t.timeout.connect(strike)
		strike.call()
		t.start()
	ended.emit(win)
