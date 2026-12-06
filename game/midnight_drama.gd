class_name MidnightDrama
extends Node
## The last minute before midnight: loud ticking, the music climbs, thicker snowfall, the HUD clock beats, and a
## bell for each of the last ten seconds. Reads only Finale.time, so it follows whatever drives the session clock.
## main.gd calls update() every frame after the finale.

const LAST_MINUTE := 60.0
const BELLS_FROM := 10
const CLOSE_CALL := 30.0       # a win with this many seconds left or less is a close call
const SNOW := 0.45             # blizzard layer strength at midnight

var main: Node
var _next_bell := BELLS_FROM
var _last_beat := -1
var _warned := false
var _snow := 0.0
var _seen_storm := 0.0


func setup(main_node: Node) -> void:
	main = main_node


static func is_close_call(f: Finale) -> bool:
	return f.won and Catalog.MIDNIGHT_SECONDS - f.time <= CLOSE_CALL


func left() -> float:
	return Catalog.MIDNIGHT_SECONDS - main.finale.time


func update(_delta: float) -> void:
	var f: Finale = main.finale
	var k := 0.0
	if f.enabled and not f.done:
		k = clampf(1.0 - left() / LAST_MINUTE, 0.0, 1.0)
	var live := k > 0.0 and f.counting()
	Audio.tension = k if live else 0.0
	_set_snow(SNOW * k)
	if not live:
		return
	if not _warned:
		_warned = true
		main.hud.show_notification(tr("One minute to midnight!"))
	var secs := int(ceilf(left()))
	if secs != _last_beat:
		_last_beat = secs
		main.hud.beat_clock(secs <= BELLS_FROM)
	while _next_bell > 0 and left() <= _next_bell:
		Audio.play_pitched("countdown_bell", 1.0 + (BELLS_FROM - _next_bell) * 0.05)
		_next_bell -= 1


## Thicker snow on top of the Mouse King's blizzard, never under it.
func _set_snow(k: float) -> void:
	var storm: float = main.events.storm
	if is_equal_approx(k, _snow) and is_equal_approx(storm, _seen_storm):
		return
	_snow = k
	_seen_storm = storm
	main.fx.set_storm(maxf(storm, k))
