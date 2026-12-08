class_name Finale
extends Node
## One party, no timer. The tower clock runs a day and night cycle (Catalog.DAY_SECONDS of play for a full day,
## Catalog.DAY_PHASES) and the party ends on the Christmas morning: when Catalog.CLEAR_GOAL of the snow that lay
## in the SnowArea at the start is gone. The snow grows back, so the share can fall again.
## Time runs only while playing (see counting()); online the room's clock runs it. main.gd calls update() every
## frame and shows the result screen on `ended`.

signal ended(won: bool)

## Set by "Play again": the next game scene skips the story.
static var replay := false

const CHECK_INTERVAL := 0.5    # seconds between two measures of the snow (a sum over the whole field)

## Off in the test scripts (they play past the end). Online the room's clock runs it.
var enabled := true
var time := 0.0                # seconds of play counted so far: the age of the party
var done := false
var won := false
var start_volume := 0.0        # m3 of snow in the SnowArea at the start
var cleared := 0.0             # share of start_volume gone, 0..1
var melted := 0.0              # snow units this player brought to the furnace
var earned := 0                # acorns this player was paid
var end_seconds := 0.0         # the party's age when the town was cleared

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


## The clock stands still in the story, during the first three notes (the clock note starts it), in the shop and
## while the game waits for a click (Esc, another browser tab, the pointer lock lost).
func counting() -> bool:
	var learning: bool = main.tutorial.active and main.tutorial.step < Tutorial.Step.CLOCK
	return enabled and not done and not learning and main.mode != main.Mode.SHOP and main.mouse_captured


func clear_goal() -> float:
	return Catalog.CLEAR_GOAL


func update(delta: float) -> void:
	if done:
		return
	if main.is_online():
		time = maxf(time, main.get_node("/root/Net").room_time())
	elif counting():
		time += minf(delta, 0.1 * Engine.time_scale)   # a long frame (tab back) is no jump
	_set_hands()
	_check -= delta
	if _check <= 0.0:
		_check = CHECK_INTERVAL
		measure()
	if enabled and cleared >= clear_goal():
		_end(true)


## Recounts the share of the start snow that is gone. The one place the clearing is measured (see main.cleared_fraction()).
func measure() -> void:
	if start_volume > 0.0:
		cleared = clampf(1.0 - main.snow.total_volume() / start_volume, 0.0, 1.0)


## Progress toward the goal, 0..1 (1 = won).
func goal_progress() -> float:
	return clampf(cleared / clear_goal(), 0.0, 1.0)


## Which day of the party it is, from 0.
func day() -> int:
	return day_of(time)


## "day", "evening" or "night".
func phase() -> String:
	return phase_of(time)


## The clock time in hours, 0.0 .. 24.0.
func hours() -> float:
	return hours_of(time)


## How dark it is, 0 (full day) .. 1 (deep night), easing in over the evening and out before the morning.
func darkness() -> float:
	return darkness_of(time)


static func day_of(t: float) -> int:
	return int(floorf(maxf(t, 0.0) / Catalog.DAY_SECONDS))


## Seconds into the current day.
static func day_time(t: float) -> float:
	return fposmod(maxf(t, 0.0), Catalog.DAY_SECONDS)


static func phase_of(t: float) -> String:
	var s := day_time(t)
	for ph in Catalog.DAY_PHASES:
		if s < float(ph[1]):
			return ph[0]
		s -= float(ph[1])
	return Catalog.DAY_PHASES[-1][0]


static func hours_of(t: float) -> float:
	var s := day_time(t)
	var h := Catalog.DAY_START_HOUR
	for ph in Catalog.DAY_PHASES:
		var span := float(ph[1])
		if s < span:
			return fposmod(h + s / span * float(ph[2]), 24.0)
		s -= span
		h += float(ph[2])
	return fposmod(h, 24.0)


static func darkness_of(t: float) -> float:
	var h := hours_of(t)
	if h >= 8.0 and h < 17.0:
		return 0.0
	if h >= 17.0 and h < 21.0:
		return smoothstep(17.0, 21.0, h)
	if h >= 6.0 and h < 8.0:
		return 1.0 - smoothstep(6.0, 8.0, h)
	return 1.0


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


## A length of play: "42 min", "2 h 05 min" (no colon: the game's texts avoid them).
static func duration_text(seconds: float) -> String:
	var mins := int(floorf(maxf(seconds, 0.0) / 60.0))
	if mins < 60:
		return TranslationServer.translate("{m} min").format({"m": maxi(mins, 1)})
	return TranslationServer.translate("{h} h {m} min").format({"h": mins / 60, "m": "%02d" % (mins % 60)})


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
	end_seconds = time
	if win:
		Audio.play("bells_win")
	ended.emit(win)
