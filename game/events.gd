class_name Events
extends Node
## The Mouse King's mischief during the race to midnight. Each event fires once, at its time on the session clock
## (Finale.time, so it waits while the clock stands still: the first notes, the shop, the click to play):
##   blizzard   the sky closes in: thick sideways snow, fog, a howling wind, and dug ground fills back fast
##   avalanche  he shakes the mountain: a wave of snow rolls over the most cleared part of the town and
##              fills the dug ground back (never above where the snow lay, so it makes no piles)
##   thieves    toy mice run at the player, snatch the snow in the bucket and a share of the acorns and run
##              off with them; a shovel hit (or a machine) knocks one out and gives it all back with a bonus
## main.gd calls update() every frame. Off online (no shared clock yet) and in the test scripts unless asked for.

const SCHEDULE := [
	{"id": "blizzard", "at": 150.0},     # about 6.30 pm
	{"id": "avalanche", "at": 270.0},    # about 8.30 pm
	{"id": "thieves", "at": 345.0},      # about 9.45 pm
]

const BLIZZARD_LEN := 40.0          # seconds, ramps included
const BLIZZARD_RAMP := 5.0
const BLIZZARD_REFILL := 0.03       # m per minute of extra refill on dug ground at the storm's height (6x the calm)
const AVALANCHE_SHARE := 0.04       # of the start snow, dropped by the wave
const AVALANCHE_WIDTH := 12.0       # metres: the tongue of snow, narrow so it reaches well into the town
const AVALANCHE_WARN := 2.2         # seconds of rumble before the wave comes over the edge
const AVALANCHE_LEN := 3.2          # seconds for the wave to cross its part of the town
const THIEF_COUNT := 3
const THIEF_STEAL := 0.15           # of the acorns one mouse snatches
const THIEF_BONUS := 0.25           # of the loot added when a mouse is knocked out
const THIEF_BONUS_MIN := 40         # acorns a knocked out mouse drops at least
const THIEF_GIVE_UP := 50.0         # seconds a mouse chases before it runs off empty handed
const THIEF_ESCAPE := 30.0          # seconds a mouse with loot runs before it is gone
const THIEF_RUN := 18.0             # metres a mouse with loot runs from the player before it is gone
const THIEF_HIT_RADIUS := 0.75      # metres from the aim line a swing still hits
const MACHINE_HIT := 2.4            # metres from a moving machine that knock a mouse out

var enabled := true
## Tests: run the schedule on our own timer, without the finale.
var always := false
var main: Node
var t := 0.0                        # seconds of session clock seen
var storm := 0.0                    # 0..1, how hard the blizzard blows now
var fired: Array[String] = []

var _blizzard_t := -1.0
var _aval_t := -1.0
var _aval_rect := Rect2()
var _aval_done := 0.0               # how far the wave front has come, 0..1
var _aval_left := 0.0               # m3 the wave still carries
var _aval_from_far := true
var thieves: Array[MouseThief] = []
var mice_caught := 0                # thieves knocked out this session (the result screen counts them)
var stolen := 0.0                   # snow units and acorns the thieves took from this player
var _pool: Array[MouseThief] = []     # parked thieves, ready to run
var _bucket_scene: PackedScene
var _acorn_scene: PackedScene


func setup(main_node: Node) -> void:
	main = main_node
	# the thieves are made now and kept out of sight: three skinned models made in one frame stalled the
	# game for ~50 ms when they came
	_bucket_scene = load(Art.BUCKET) if ResourceLoader.exists(Art.BUCKET) else null
	_acorn_scene = load(MouseThief.ACORN) if ResourceLoader.exists(MouseThief.ACORN) else null
	if main.world != null:
		for i in THIEF_COUNT:
			var m := MouseThief.new()
			m.name = "MouseThief%d" % i
			main.world.add_child(m)
			m.park()
			_pool.append(m)


func _time_ratio() -> float:
	if main == null or main.finale == null:
		return 1.0
	return clampf(main.finale.duration() / Catalog.MIDNIGHT_SECONDS, 0.05, 1.0)


func scheduled_at(e: Dictionary) -> float:
	return float(e["at"]) * _time_ratio()


func update(delta: float) -> void:
	if main == null or main.finale.done:
		_set_storm(move_toward(storm, 0.0, delta / BLIZZARD_RAMP))
		for m in thieves.duplicate():
			_remove(m)
		return
	var running: bool = always or (main.finale.enabled and main.finale.counting())
	if enabled and not main.is_online():
		t = main.finale.time if not always else t + (delta if running else 0.0)
		for e in SCHEDULE:
			if t >= scheduled_at(e) and not fired.has(e["id"]):
				start(e["id"])
	_update_blizzard(delta)
	_update_avalanche(delta)
	_update_thieves(delta)


## Starts an event now (the schedule calls this; tests call it directly).
func start(id: String) -> void:
	if not fired.has(id):
		fired.append(id)
	match id:
		"blizzard":
			_blizzard_t = 0.0
			Audio.play("notify")
			main.hud.show_notification(tr("The Mouse King sends a blizzard. The snow falls fast!"))
		"avalanche":
			_aval_rect = _pick_avalanche_rect()
			_aval_t = 0.0
			_aval_done = 0.0
			_aval_left = AVALANCHE_SHARE * (main.finale.start_volume if main.finale.start_volume > 0.0 else main.snow.start_volume)
			Audio.play("avalanche")
			main.shake = maxf(main.shake, 0.5)
			main.hud.show_notification(tr("The Mouse King shakes the mountain. Avalanche!"))
		"thieves":
			_send_thieves()
			Audio.play("squeak")
			main.hud.show_notification(tr("The Mouse King sends his thieves! Hit them with your shovel."))


func blizzard_active() -> bool:
	return _blizzard_t >= 0.0


func avalanche_active() -> bool:
	return _aval_t >= 0.0


## Where the wave goes (for the map and the tests): empty when no avalanche is running.
func avalanche_rect() -> Rect2:
	return _aval_rect if _aval_t >= 0.0 else Rect2()


# --- Blizzard ---------------------------------------------------------------------------

func _update_blizzard(delta: float) -> void:
	var ratio := _time_ratio()
	var blizz_len := maxf(16.0, BLIZZARD_LEN * ratio)
	var ramp := clampf(BLIZZARD_RAMP * ratio, 2.0, BLIZZARD_RAMP)
	if _blizzard_t < 0.0:
		_set_storm(move_toward(storm, 0.0, delta / ramp))
		return
	_blizzard_t += delta
	var k := 1.0
	if _blizzard_t < ramp:
		k = _blizzard_t / ramp
	elif _blizzard_t > blizz_len - ramp:
		k = clampf((blizz_len - _blizzard_t) / ramp, 0.0, 1.0)
	_set_storm(smoothstep(0.0, 1.0, k))
	if _blizzard_t >= blizz_len:
		_blizzard_t = -1.0
		main.hud.show_notification(tr("The blizzard is over."))


func _set_storm(k: float) -> void:
	if is_equal_approx(k, storm) and not (k == 0.0 and storm != 0.0):
		return
	storm = k
	main.snow.storm_refill = BLIZZARD_REFILL * k
	main.fx.set_storm(k)
	main.set_storm(k)


# --- Avalanche --------------------------------------------------------------------------

## Of the two quarters far from the workshop (the mountain side), the one with the most ground cleared: the
## Mouse King undoes the player's best work, but never buries the way to the intake hatch.
func _pick_avalanche_rect() -> Rect2:
	var s: SnowField = main.snow
	var a: Rect2 = s.area
	var far_z := 1 if main.world.marker("IntakeHatch").origin.z < a.get_center().y else 0
	# one coarse pass over the field (every 4th sample): the cleared ground in each of the two far quarters
	var gaps := [0.0, 0.0]
	var mid_x := a.get_center().x
	var mid_z := a.get_center().y
	for j in range(0, s.n, 4):
		for i in range(0, s.n, 4):
			var w := s.sample_world(i, j)
			if not a.has_point(Vector2(w.x, w.z)) or (w.z > mid_z) != (far_z == 1):
				continue
			var k := j * s.n + i
			gaps[1 if w.x > mid_x else 0] += maxf(0.0, s.rest[k] - s.heights[k])
	var qx := 1 if gaps[1] > gaps[0] else 0
	var best := Rect2(a.position + a.size * Vector2(qx, far_z) * 0.5, a.size * 0.5)
	# the wave comes from the town's outer edge of that quarter, a tongue centred on the most dug ground in it
	_aval_from_far = best.get_center().y > a.get_center().y
	var wsum := 0.0
	var xsum := 0.0
	for j in range(0, s.n, 4):
		for i in range(0, s.n, 4):
			var w := s.sample_world(i, j)
			if best.has_point(Vector2(w.x, w.z)):
				var k := j * s.n + i
				var g := maxf(0.0, s.rest[k] - s.heights[k])
				wsum += g
				xsum += g * w.x
	var cx := xsum / wsum if wsum > 0.0 else best.get_center().x
	var half := AVALANCHE_WIDTH * 0.5
	cx = clampf(cx, best.position.x + half, best.end.x - half)
	return Rect2(cx - half, best.position.y, AVALANCHE_WIDTH, best.size.y)


func _update_avalanche(delta: float) -> void:
	if _aval_t < 0.0:
		return
	_aval_t += delta
	if _aval_t < AVALANCHE_WARN:
		main.shake = maxf(main.shake, 0.25 + 0.25 * _aval_t / AVALANCHE_WARN)
		return
	var p := clampf((_aval_t - AVALANCHE_WARN) / AVALANCHE_LEN, 0.0, 1.0)
	var p_eased := 1.0 - pow(1.0 - p, 1.6)
	var dp := p_eased - _aval_done
	if dp > 0.0:
		_lay_wave(_aval_done, p_eased)
		_aval_done = p_eased
	main.shake = maxf(main.shake, 0.6 * (1.0 - p) + 0.15)
	if p >= 1.0:
		_aval_t = -1.0


## Moves the wave front between two positions (0 = the outer edge, 1 = the inner edge). The wave buries the
## dug ground under it back to its old depth, a deep tongue from the mountain side, and stops where it runs out
## of snow: one solid drift to dig again, not a thin dusting over the whole quarter.
func _lay_wave(p0: float, p1: float) -> void:
	if _aval_left <= 0.0:
		return
	var s: SnowField = main.snow
	var r := _aval_rect
	var z_out := r.end.y if _aval_from_far else r.position.y
	var z_in := r.position.y if _aval_from_far else r.end.y
	var steps := maxi(1, ceili(absf(z_in - z_out) * (p1 - p0) / 0.6))
	var pts := []
	for k in steps:
		var z := lerpf(z_out, z_in, lerpf(p0, p1, (k + 0.5) / steps))
		var x := r.position.x + 0.8
		while x < r.end.x:
			pts.append(Vector3(x, 0.0, z))
			x += 1.6
	if pts.is_empty():
		return
	var any := false
	for q in pts:
		if _aval_left <= 0.0:
			break
		var put := s.fill(q, 1.7, minf(_aval_left, 12.0))
		_aval_left -= put
		any = any or put > 0.0
	# the spray at the front: a rolling cloud of snow thrown up and forward
	for i in 6:
		var q: Vector3 = pts[randi() % pts.size()]
		q.y = s.depth_at(q.x, q.z) + 0.2
		main.fx.burst(q, Vector3(0, 1.6, -1.0 if _aval_from_far else 1.0), 30)


# --- Thieves ----------------------------------------------------------------------------

func thieves_active() -> bool:
	return not thieves.is_empty()


## A thief close by: the player takes the shovel up even with a full bucket.
func thief_near(pos: Vector3, dist: float) -> bool:
	for m in thieves:
		if is_instance_valid(m) and m.global_position.distance_to(pos) < dist:
			return true
	return false


func _send_thieves() -> void:
	if _bucket_scene == null:
		_bucket_scene = load(Art.BUCKET) if ResourceLoader.exists(Art.BUCKET) else null
		_acorn_scene = load(MouseThief.ACORN) if ResourceLoader.exists(MouseThief.ACORN) else null
	var a: Rect2 = main.snow.area
	# they come over the far edge of the town, the side away from the workshop, spread out along it
	var hatch_z: float = main.world.marker("IntakeHatch").origin.z
	var edge_z := a.end.y - 1.5 if hatch_z < a.get_center().y else a.position.y + 1.5
	var px: float = main.player.global_position.x
	for i in THIEF_COUNT:
		var m: MouseThief = _pool.pop_back() if not _pool.is_empty() else MouseThief.new()
		var x := clampf(px + (i - (THIEF_COUNT - 1) * 0.5) * 7.0, a.position.x + 1.5, a.end.x - 1.5)
		var p := Vector3(x, 0.0, edge_z)
		p.y = main.snow.depth_at(p.x, p.z) + 0.2
		m.home = p
		if m.get_parent() == null:
			main.world.add_child(m)
		m.unpark(p)
		thieves.append(m)


## Where a mouse chases: the player on foot, or the machine being driven. Nothing while the player is
## inside the workshop: they wait outside.
func _prey() -> Variant:
	if main.driving != null:
		return main.driving.global_position
	if main.world.is_inside(main.player.global_position):
		return null
	return main.player.global_position


func _update_thieves(delta: float) -> void:
	if thieves.is_empty():
		return
	var prey: Variant = _prey()
	for m: MouseThief in thieves.duplicate():
		if not is_instance_valid(m):
			thieves.erase(m)
			continue
		match m.state:
			MouseThief.State.CHASE, MouseThief.State.WAIT:
				if m.age > THIEF_GIVE_UP:
					_flee(m)
				elif prey == null:
					m.state = MouseThief.State.WAIT
				else:
					m.state = MouseThief.State.CHASE
					m.target = prey
					var d: Vector3 = prey - m.global_position
					d.y = 0.0
					if main.driving != null:
						if d.length() < MACHINE_HIT and main.driving.get_real_velocity().length() > 1.0:
							knock_out(m)
							continue
					elif d.length() < MouseThief.GRAB_RANGE or (d.length() < 2.5 and m.stuck > 0.6):
						_steal(m)       # close enough, or pinned against something right next to the player
			MouseThief.State.FLEE:
				m.target = m.home
				var dh: Vector3 = m.home - m.global_position
				dh.y = 0.0
				if dh.length() < 1.0 or m.age > THIEF_ESCAPE:
					_escape(m)
					continue
				if main.driving != null and (main.driving.global_position - m.global_position).length() < MACHINE_HIT \
						and main.driving.get_real_velocity().length() > 1.0:
					knock_out(m)
					continue
		if is_instance_valid(m):
			m.step(delta)


func _steal(m: MouseThief) -> void:
	var p: Progress = main.progress
	m.loot_snow = p.bucket
	p.bucket = 0.0
	if main.sled != null and main._sled_near():
		m.loot_snow += p.sled
		p.sled = 0.0
	m.loot_acorns = mini(p.acorns, int(ceil(p.acorns * THIEF_STEAL)))
	if m.loot_acorns > 0:
		p.add_acorns(-m.loot_acorns)
	m.carry(_bucket_scene, _acorn_scene)
	stolen += m.loot_snow + m.loot_acorns
	main.get_node("/root/Net").send_stolen(m.loot_snow + m.loot_acorns)
	# runs away from the player, about THIEF_RUN metres, whichever edge that is: always a chase you can win
	var away: Vector3 = m.global_position - main.player.global_position
	away.y = 0.0
	if away.length() < 0.1:
		away = m.home - m.global_position
	var a: Rect2 = main.snow.area
	var to := m.global_position + away.normalized() * THIEF_RUN
	m.home = Vector3(clampf(to.x, a.position.x + 1.0, a.end.x - 1.0), m.global_position.y, clampf(to.z, a.position.y + 1.0, a.end.y - 1.0))
	Audio.play_at("squeak", m.global_position)
	if m.loot_acorns > 0:
		main.hud.show_notification(tr("A mouse stole %d acorns! Catch it!") % m.loot_acorns, Catalog.icon_path("acorn"))
	elif m.loot_snow > 0.0:
		main.hud.show_notification(tr("A mouse stole your snow! Catch it!"), Catalog.icon_path("bucket_1"))
	_flee(m)


func _flee(m: MouseThief) -> void:
	m.state = MouseThief.State.FLEE
	m.age = 0.0 if m.has_loot() else THIEF_ESCAPE - 12.0
	m.target = m.home


func _escape(m: MouseThief) -> void:
	if m.loot_acorns > 0:
		main.hud.show_notification(tr("A mouse ran off with %d acorns.") % m.loot_acorns)
	_remove(m)


func _remove(m: MouseThief) -> void:
	thieves.erase(m)
	m.park()
	_pool.append(m)


## The swing of the shovel: knocks out the first mouse along the aim line, if one is in reach. True if it hit.
func hit_mouse(from: Vector3, dir: Vector3, reach: float) -> bool:
	var m := mouse_in_reach(from, dir, reach)
	if m == null:
		return false
	knock_out(m)
	return true


func mouse_in_reach(from: Vector3, dir: Vector3, reach: float) -> MouseThief:
	var best: MouseThief = null
	var best_t := reach + 0.6
	for m in thieves:
		if not is_instance_valid(m):
			continue
		var c := m.global_position + Vector3.UP * MouseThief.HEIGHT * 0.5
		var t := (c - from).dot(dir)
		if t < 0.0 or t > best_t:
			continue
		if (from + dir * t).distance_to(c) < THIEF_HIT_RADIUS:
			best_t = t
			best = m
	return best


func knock_out(m: MouseThief) -> void:
	mice_caught += 1
	var p: Progress = main.progress
	var back := m.loot_acorns
	var bonus_min := int(round(float(THIEF_BONUS_MIN) * (Catalog.BLITZ_ACORN_SCALE if main.is_blitz() else 1.0)))
	var bonus := maxi(bonus_min, int(m.loot_acorns * THIEF_BONUS))
	if main.get("juice") != null:
		main.juice.mouse_hit(m.global_position, back + bonus)
	p.add_acorns(back + bonus)
	if m.loot_snow > 0.0:
		var left: float = m.loot_snow - p.add_to_bucket(m.loot_snow)
		if left > 0.0 and main.sled != null:
			p.add_to_sled(left)
	Audio.play_at("mouse_bonk", m.global_position)
	Audio.pay_out(back + bonus)
	main.fx.burst(m.global_position + Vector3.UP * 0.6, Vector3.UP, 26)
	main.hud.show_notification(tr("Got it! +%d acorns") % (back + bonus), Catalog.icon_path("acorn"))
	_remove(m)
