class_name Finale
extends Node
## The race to midnight. The session starts at 4 pm on the tower clock and ends at midnight
## (Catalog.MIDNIGHT_SECONDS of play, one clock hour a minute). Clearing Catalog.CLEAR_GOAL of the snow that lay in the
## SnowArea at the start wins; the snow grows back, so the share can fall again.
## Time runs only while playing: not during the story (the tree is paused), not while the first-steps notes are up,
## not in Drosselmeyer's shop. main.gd calls update() every frame and shows the result screen on `ended`.

signal ended(won: bool)

## Set by "Play again": the next game scene skips the story.
static var replay := false

const CHECK_INTERVAL := 0.5    # seconds between two measures of the snow (a sum over the whole field)
const TOLL_GAP := 1.1          # seconds between the twelve strokes of midnight

## Off in the test scripts (they play longer than a session) and online (no shared timer yet).
var enabled := true
var time := 0.0                # seconds of play counted so far
var done := false
var won := false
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


func counting() -> bool:
	return enabled and not done and not main.tutorial.active and main.mode != main.Mode.SHOP


func update(delta: float) -> void:
	if done:
		return
	if counting():
		time = minf(time + delta, Catalog.MIDNIGHT_SECONDS)
	_set_hands()
	_check -= delta
	if _check <= 0.0:
		_check = CHECK_INTERVAL
		measure()
	if not enabled:
		return
	if time >= Catalog.MIDNIGHT_SECONDS:
		measure()      # the verdict takes a fresh count: a machine clears hundreds of units between two checks
	if cleared >= Catalog.CLEAR_GOAL:
		_end(true)
	elif time >= Catalog.MIDNIGHT_SECONDS:
		_end(false)


## Recounts the share of the start snow that is gone. The one place the clearing is measured (see main.cleared_fraction()).
func measure() -> void:
	if start_volume > 0.0:
		cleared = clampf(1.0 - main.snow.total_volume() / start_volume, 0.0, 1.0)


## Progress toward the goal, 0..1 (1 = won).
func goal_progress() -> float:
	return clampf(cleared / Catalog.CLEAR_GOAL, 0.0, 1.0)


## The clock time in hours, 16.0 .. 24.0.
func hours() -> float:
	return Catalog.CLOCK_START_HOUR + time / Catalog.MIDNIGHT_SECONDS * (24.0 - Catalog.CLOCK_START_HOUR)


## "7.05 pm", "11.59 pm", "Midnight" (no colon: the game's texts avoid them).
static func clock_text(h: float) -> String:
	var mins := int(floorf(h * 60.0 + 0.001))
	var hh := (mins / 60) % 24
	var mm := mins % 60
	if hh == 0 and mm == 0:
		return "Midnight"
	var h12 := hh % 12
	if h12 == 0:
		h12 = 12
	return "%d.%02d %s" % [h12, mm, "pm" if hh >= 12 else "am"]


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


func _end(win: bool) -> void:
	done = true
	won = win
	end_hours = hours()
	if win:
		Audio.play("bells_win")
	else:
		for i in 12:
			get_tree().create_timer(i * TOLL_GAP, true, false, true).timeout.connect(func(): Audio.play("clock_strike"))
	ended.emit(win)
