class_name Events
extends Node
## The Mouse King's mischief, on the tower clock's day and night cycle (Finale.day_of / day_time). Each event fires
## once on the days it is due, at its time of day (Finale.time, so it waits while the clock stands still: the first
## notes, the shop, the click to play). Raids come only in the evening and at night:
##   blizzard   the sky closes in: thick sideways snow, fog, a howling wind, and dug ground fills back fast
##   avalanche  he shakes the mountain: a wave of snow rolls over the most cleared part of the town and
##              fills the dug ground back (never above where the snow lay, so it makes no piles)
##   thieves    toy mice run at the player, snatch the snow in the bucket and a share of the acorns and run
##              off with them; a shovel hit (or a machine) knocks one out and gives it all back with a bonus
## main.gd calls update() every frame. Runs in both solo and online co-op on the party clock, and in tests when asked.

## at: seconds into the day (Catalog.DAY_PHASES: day 0..840, evening 840..1080, night 1080..1440);
## every: on every n-th day; from: the first day it may come on (day 0 is the first).
const SCHEDULE := [
	{"id": "blizzard", "at": 480.0, "every": 2, "from": 0},     # about 1.40 pm, every other day
	{"id": "avalanche", "at": 660.0, "every": 2, "from": 1},    # about 3.50 pm, on the days without a blizzard
	{"id": "thieves", "at": 1000.0, "every": 1, "from": 0},     # about 8 pm
	{"id": "tree_raid", "at": 880.0, "every": 1, "from": 0},    # about 6.30 pm: a raid on the Great Christmas Tree
	{"id": "mouse_king", "at": 1200.0, "every": 2, "from": 0},  # about 0.40 am: the Mouse King marches on the square
]

const BLIZZARD_LEN := 90.0          # seconds, ramps included
const BLIZZARD_RAMP := 5.0
const BLIZZARD_REFILL := 0.03       # m per minute of extra refill on dug ground at the storm's height (6x the calm)
const AVALANCHE_SHARE := 0.04       # of the start snow, dropped by the wave
const AVALANCHE_WIDTH := 12.0       # metres: the tongue of snow, narrow so it reaches well into the town
const AVALANCHE_WARN := 2.2         # seconds of rumble before the wave comes over the edge
const AVALANCHE_LEN := 3.2          # seconds for the wave to cross its part of the town
const THIEF_COUNT := 3
const RAID_COUNT := 3               # early wave: 2 rush the Great Christmas Tree, 1 goes for the player
const THIEF_STEAL := 0.15           # of the acorns one mouse snatches
const THIEF_BONUS := 0.25           # of the loot added when a mouse is knocked out
const THIEF_BONUS_MIN := 40         # acorns a knocked out mouse drops at least
const THIEF_GIVE_UP := 50.0         # seconds a mouse chases before it runs off empty handed
const RAID_GIVE_UP := 40.0          # seconds a tree raider stays before running off
const THIEF_ESCAPE := 30.0          # seconds a mouse with loot runs before it is gone
const THIEF_RUN := 18.0             # metres a mouse with loot runs from the player before it is gone
const THIEF_HIT_RADIUS := 0.75      # metres from the aim line a swing still hits
const MACHINE_HIT := 2.4            # metres from a moving machine that knock a mouse out
const TREE_STAND_RADIUS := 5.5      # metres from the tree trunk (cleanly outside the 4.6 m picket fence)
const TREE_RAID_RADIUS := 6.5       # metres from the tree centre that counts as raiding it
const RAID_MAX_SNOW := 1.6          # m3 of snow raiders can pile back around the tree in one wave
const BOSS_HIT_ACORNS := 120        # acorns awarded for each golden crown knocked off
const BOSS_DEFEAT_ACORNS := 500     # bonus acorns burst when the Mouse King is defeated
const BOSS_MAX_SNOW := 2.0          # m3 of snow the Mouse King can pile around the tree
const BOSS_GIVE_UP := 70.0          # seconds before an ignored Mouse King marches off

var enabled := true
## Tests: run the schedule on our own timer, without the finale.
var always := false
var main: Node
var t := 0.0                        # seconds of session clock seen
var storm := 0.0                    # 0..1, how hard the blizzard blows now
var fired: Array[String] = []      # the events that came today (cleared when a new day starts)
var _day := -1                      # the day `fired` belongs to

var _blizzard_t := -1.0
var _aval_t := -1.0
var _aval_rect := Rect2()
var _aval_done := 0.0               # how far the wave front has come, 0..1
var _aval_left := 0.0               # m3 the wave still carries
var _aval_from_far := true
var thieves: Array[MouseThief] = []
var mice_caught := 0                # thieves knocked out this session (the result screen counts them)
var stolen := 0.0                   # snow units and acorns the thieves took from this player
var mouse_king: MouseKing
var boss_defeated := false
var boss_defeats := 0
var tree_dim := 0.0                 # 0..1, how dim/flickering the Great Christmas Tree lights are
var _pool: Array[MouseThief] = []     # parked thieves, ready to run
var _bucket_scene: PackedScene
var _acorn_scene: PackedScene
var _tree_pos := Vector3(-9.0, 0.0, -6.0)
var _tree_light: OmniLight3D
var _tree_light_energy := 1.5
var _tree_light_color := Color("ffb84d")
var _tree_star: Node3D
var _tree_star_scale := Vector3.ONE
var _tree_star_mats: Array[StandardMaterial3D] = []
var _tree_star_base_col: Array[Color] = []
var _bulb_mat: ShaderMaterial
var _tree_time := 0.0
var _tree_glow_surge := 0.0
var _tree_was_dimmed := false
var _tree_defended_hits := 0
var _raid_snow_piled := 0.0
var _raid_alert_cool := 0.0
var _boss_attack_cool := 0.0
var _tree_dirty := false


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
		mouse_king = MouseKing.new()
		mouse_king.name = "MouseKingBoss"
		main.world.add_child(mouse_king)
		mouse_king.park()
		_setup_tree()


func _setup_tree() -> void:
	var tree := main.world.node("ChristmasTree") as Node3D
	if tree != null:
		_tree_pos = tree.global_position
	_tree_light = main.world.node("TreeLight") as OmniLight3D
	if _tree_light != null:
		_tree_light_energy = _tree_light.light_energy
		_tree_light_color = _tree_light.light_color
	_tree_star = main.world.node("TreeStar") as Node3D
	if _tree_star != null:
		_tree_star_scale = _tree_star.scale
		for mi in _tree_star.find_children("*", "MeshInstance3D", true, false):
			var mesh_inst := mi as MeshInstance3D
			if mesh_inst.mesh == null:
				continue
			var src := mesh_inst.get_active_material(0)
			if src is StandardMaterial3D:
				var dup := (src as StandardMaterial3D).duplicate() as StandardMaterial3D
				mesh_inst.material_override = dup
				_tree_star_mats.append(dup)
				_tree_star_base_col.append(dup.albedo_color)
	var bulbs := main.world.town.find_child("Bulbs", true, false) as MultiMeshInstance3D
	if bulbs != null and bulbs.multimesh != null and bulbs.multimesh.mesh != null:
		var m := bulbs.multimesh.mesh.surface_get_material(0)
		if m is ShaderMaterial:
			_bulb_mat = (m as ShaderMaterial).duplicate() as ShaderMaterial
			_bulb_mat.set_shader_parameter("tree_pos", _tree_pos + Vector3(0.0, 4.5, 0.0))
			_bulb_mat.set_shader_parameter("tree_dim", 0.0)
			bulbs.material_override = _bulb_mat


func tree_pos() -> Vector3:
	return _tree_pos


## Whether the event is due on day `d`.
static func due_on(e: Dictionary, d: int) -> bool:
	return d >= int(e["from"]) and (d - int(e["from"])) % int(e["every"]) == 0


func update(delta: float) -> void:
	if main == null or main.finale.done:
		_set_storm(move_toward(storm, 0.0, delta / BLIZZARD_RAMP))
		for m in thieves.duplicate():
			_remove(m)
		if mouse_king != null and mouse_king.state != MouseKing.State.GONE:
			mouse_king.park()
		if tree_dim > 0.0 or _tree_glow_surge > 0.0:
			tree_dim = 0.0
			_tree_glow_surge = 0.0
			_apply_tree_lights()
		return
	var running: bool = always or (main.finale.enabled and main.finale.counting())
	if enabled:
		t = main.finale.time if not always else t + (delta if running else 0.0)
		var d := Finale.day_of(t)
		var s := Finale.day_time(t)
		if d != _day:
			var joined_late: bool = _day < 0 and main.is_online() and float(main.get_node("/root/Net").start_clock) > 1.0
			_day = d
			fired.clear()
			if joined_late:     # a player who comes into a running party does not get the day's events at once
				for e in SCHEDULE:
					if s >= float(e["at"]):
						fired.append(e["id"])
		for e in SCHEDULE:
			if due_on(e, d) and s >= float(e["at"]) and not fired.has(e["id"]):
				start(e["id"])
	_update_blizzard(delta)
	_update_avalanche(delta)
	_update_thieves(delta)
	_update_boss(delta)
	_update_tree(delta)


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
			Audio.play("raid_alarm")
			Audio.play("squeak")
			main.shake = maxf(main.shake, 0.22)
			main.hud.show_notification(tr("The Mouse King sends his thieves! Hit them with your shovel."))
		"tree_raid":
			_send_tree_raid()
			Audio.play("raid_alarm")
			Audio.play("squeak")
			main.shake = maxf(main.shake, 0.30)
			_raid_alert_cool = 5.0
			main.hud.show_notification(tr("Mice are raiding the Tree!"))
			var lead: Node3D = thieves[0] if not thieves.is_empty() else null
			main.start_spotlight(lead, _tree_pos, 2.0, 10.2, 3.3, 1.15,
				tr("RAID ON THE TREE!"), tr("Mice are dimming the lights! Hit them with LMB or F"), false, 56.0)
		"mouse_king":
			_spawn_mouse_king()
			Audio.play("boss_arrive")
			Audio.play("clock_strike")
			Audio.play_pitched("squeak", 0.65)
			main.shake = maxf(main.shake, 0.58)
			main.hud.show_notification(tr("The Mouse King marches on the Great Christmas Tree!"))
			main.start_spotlight(mouse_king, mouse_king.global_position, 1.62, 3.8, 1.18, 1.65,
				tr("THE MOUSE KING!"), tr("Knock off all 5 golden crowns with LMB, F or G"), true, 52.0)


func blizzard_active() -> bool:
	return _blizzard_t >= 0.0


func avalanche_active() -> bool:
	return _aval_t >= 0.0


## Where the wave goes (for the map and the tests): empty when no avalanche is running.
func avalanche_rect() -> Rect2:
	return _aval_rect if _aval_t >= 0.0 else Rect2()


# --- Blizzard ---------------------------------------------------------------------------

func _update_blizzard(delta: float) -> void:
	var blizz_len := BLIZZARD_LEN
	var ramp := BLIZZARD_RAMP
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
	var prev_remote: bool = s._remote
	if main.is_online() and not main.get_node("/root/Net").is_host():
		s._remote = true
	for q in pts:
		if _aval_left <= 0.0:
			break
		var put := s.fill(q, 1.7, minf(_aval_left, 12.0))
		_aval_left -= put
		any = any or put > 0.0
	s._remote = prev_remote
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


## Early raid wave: mice rush straight to the Great Christmas Tree to dim its lights and bury it in snow;
## the flanker breaks off to steal from the player once the player approaches to defend the Tree.
func _send_tree_raid() -> void:
	if _bucket_scene == null:
		_bucket_scene = load(Art.BUCKET) if ResourceLoader.exists(Art.BUCKET) else null
		_acorn_scene = load(MouseThief.ACORN) if ResourceLoader.exists(MouseThief.ACORN) else null
	_raid_snow_piled = 0.0
	_tree_defended_hits = 0
	var a: Rect2 = main.snow.area
	var tp := _tree_pos
	var spawns := [
		Vector3(tp.x + 7.2, 0.0, tp.z + 8.6),
		Vector3(tp.x + 2.8, 0.0, tp.z + 10.4),
		Vector3(tp.x - 2.4, 0.0, tp.z + 10.0),
	]
	for i in RAID_COUNT:
		var m: MouseThief = _pool.pop_back() if not _pool.is_empty() else MouseThief.new()
		var raw: Vector3 = spawns[i % spawns.size()]
		var p := Vector3(clampf(raw.x, a.position.x + 1.5, a.end.x - 1.5), 0.0, clampf(raw.z, a.position.y + 1.5, a.end.y - 1.5))
		p.y = main.snow.depth_at(p.x, p.z) + 0.2
		m.home = p
		if m.get_parent() == null:
			main.world.add_child(m)
		m.unpark(p)
		m.raider = i < 2
		m.raid_slot = i
		m.state = MouseThief.State.RAID_TREE
		m.target = _tree_spot(i, 0.0)
		thieves.append(m)


func _tree_spot(slot: int, orbit: float) -> Vector3:
	var ang := 0.55 + float(slot) * 1.45 + orbit
	var p := _tree_pos + Vector3(cos(ang) * TREE_STAND_RADIUS, 0.0, sin(ang) * TREE_STAND_RADIUS)
	p.y = main.snow.depth_at(p.x, p.z) if main.snow != null else 0.0
	return p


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
			MouseThief.State.RAID_TREE:
				var raid_limit := RAID_GIVE_UP
				if m.age > raid_limit:
					_flee(m)
				elif main.driving != null and (main.driving.global_position - m.global_position).length() < MACHINE_HIT \
						and main.driving.get_real_velocity().length() > 1.0:
					knock_out(m)
					continue
				elif not m.raider and prey != null and (main.progress.bucket > 0.0 or main.progress.acorns > 0) \
						and (prey as Vector3).distance_to(m.global_position) < 10.0:
					m.state = MouseThief.State.CHASE
					m.target = prey
				else:
					var dt_tree := Vector2(m.global_position.x - _tree_pos.x, m.global_position.z - _tree_pos.z).length()
					var at_tree := dt_tree < TREE_RAID_RADIUS
					var orbit := m.age * 0.72 * (1.0 if m.raid_slot % 2 == 0 else -1.0)
					m.target = _tree_spot(m.raid_slot, orbit if at_tree else 0.0)
					if at_tree:
						m.raid_pile_t += delta
						if m.raid_pile_t >= 0.9:
							m.raid_pile_t = 0.0
							_pile_snow_at_tree(m.global_position, 0.28, false)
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
			m.step(delta, main.fx)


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
	main.damage_player(1, m.global_position, false)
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
	if m != null:
		knock_out(m)
		return true
	if boss_in_reach(from, dir, reach):
		return hit_boss("tool", from)
	return false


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
	if m.raider:
		_tree_defended_hits += 1
	var p: Progress = main.progress
	var back := m.loot_acorns
	var bonus_min := THIEF_BONUS_MIN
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


# --- Great Christmas Tree defense & Mouse King boss -------------------------------------

func tree_raiders_at_tree() -> int:
	var count := 0
	for m in thieves:
		if is_instance_valid(m) and m.state == MouseThief.State.RAID_TREE:
			var d := Vector2(m.global_position.x - _tree_pos.x, m.global_position.z - _tree_pos.z).length()
			if d < TREE_RAID_RADIUS:
				count += 1
	return count


func tree_under_raid() -> bool:
	return tree_raiders_at_tree() > 0 or (mouse_king != null and mouse_king.state == MouseKing.State.BESIEGE_TREE)


func tree_raiders_active() -> bool:
	for m in thieves:
		if is_instance_valid(m) and m.raider and m.state == MouseThief.State.RAID_TREE:
			return true
	return false


func boss_active() -> bool:
	return mouse_king != null and mouse_king.is_active()


func boss_crowns() -> int:
	return mouse_king.crowns if mouse_king != null else 0


func boss_near(pos: Vector3, dist: float) -> bool:
	return boss_active() and mouse_king.global_position.distance_to(pos) < dist


func boss_in_reach(from: Vector3, dir: Vector3, reach: float) -> bool:
	if not boss_active():
		return false
	var c := mouse_king.global_position + Vector3.UP * (MouseKing.HEIGHT * 0.5)
	var t := (c - from).dot(dir)
	if t < 0.0 or t > reach + 1.1:
		return false
	return (from + dir * t).distance_to(c) < MouseKing.HIT_RADIUS


func _spawn_mouse_king() -> void:
	if mouse_king == null:
		mouse_king = MouseKing.new()
		mouse_king.name = "MouseKingBoss"
		main.world.add_child(mouse_king)
	boss_defeated = false     # he comes back on another night
	var a: Rect2 = main.snow.area
	# Spawn in the wide-open south-east plaza (clear of stalls, benches, and fences) marching cleanly to the Tree
	var sx := clampf(4.0, a.position.x + 4.0, a.end.x - 4.0)
	var sz := clampf(16.0, a.position.y + 4.0, a.end.y - 4.0)
	var spawn := Vector3(sx, main.snow.depth_at(sx, sz) + 0.2, sz)
	# Stop cleanly outside the 4.6 m picket fence ring (TreeFence0..7) facing the plaza
	var stop_at := _tree_pos + Vector3(4.0, 0.0, 4.4)
	stop_at.y = main.snow.depth_at(stop_at.x, stop_at.z)
	mouse_king.spawn_at(spawn, stop_at)


func _update_boss(delta: float) -> void:
	if mouse_king == null:
		return
	_boss_attack_cool = maxf(0.0, _boss_attack_cool - delta)
	if mouse_king.state == MouseKing.State.GONE:
		mouse_king.step(delta, main.fx, main.snow)
		return
	if mouse_king.is_active():
		var boss_limit := BOSS_GIVE_UP
		if mouse_king.age > boss_limit:
			mouse_king.state = MouseKing.State.RETREAT
			mouse_king.age = 0.0
			mouse_king.target = mouse_king.home
		elif main.driving != null and main.driving.get_real_velocity().length() > 1.0:
			var dm := Vector2(main.driving.global_position.x - mouse_king.global_position.x,
				main.driving.global_position.z - mouse_king.global_position.z).length()
			if dm < MACHINE_HIT + 0.9:
				hit_boss("machine", main.driving.global_position)
		elif mouse_king.state != MouseKing.State.STAGGER and _boss_attack_cool <= 0.0 \
				and main.mode == main.Mode.WALK and not main.world.is_inside(main.player.global_position):
			var dp := Vector2(main.player.global_position.x - mouse_king.global_position.x,
				main.player.global_position.z - mouse_king.global_position.z).length()
			if dp < 2.25:
				if main.damage_player(1, mouse_king.global_position, true):
					Audio.play_pitched("squeak", 0.65)
					_boss_attack_cool = 1.65
		if mouse_king.state == MouseKing.State.MARCH:
			var dt := Vector2(mouse_king.global_position.x - mouse_king.target.x,
				mouse_king.global_position.z - mouse_king.target.z).length()
			var d_tree := Vector2(mouse_king.global_position.x - _tree_pos.x,
				mouse_king.global_position.z - _tree_pos.z).length()
			if dt < 1.6 or d_tree < TREE_RAID_RADIUS - 0.3:
				mouse_king.reached_tree = true
				mouse_king.state = MouseKing.State.BESIEGE_TREE
				mouse_king.target = _tree_pos
				main.hud.show_notification(tr("The Mouse King is burying the Tree! Knock off his crowns!"))
		elif mouse_king.state == MouseKing.State.BESIEGE_TREE:
			# Face the player menacingly when challenged, otherwise look out over the square from the Tree
			var challenger: Vector3 = main.driving.global_position if main.driving != null else main.player.global_position
			if challenger.distance_to(mouse_king.global_position) < 16.0 and not main.world.is_inside(challenger):
				mouse_king.target = challenger
			else:
				mouse_king.target = _tree_pos + Vector3(8.0, 0.0, 12.0)
			mouse_king.pile_timer += delta
			if mouse_king.pile_timer >= 1.35:
				mouse_king.pile_timer = 0.0
				_pile_snow_at_tree(mouse_king.global_position, 0.42, true)
	elif mouse_king.state == MouseKing.State.RETREAT:
		var dh := Vector2(mouse_king.home.x - mouse_king.global_position.x,
			mouse_king.home.z - mouse_king.global_position.z).length()
		if dh < 2.0 or mouse_king.age > 6.5:
			mouse_king.park()
			return
	mouse_king.step(delta, main.fx, main.snow)


## Strikes the Mouse King boss from `hit_pos` (shovel, scraper, snowball, machine, or firework).
func hit_boss(source := "tool", hit_pos := Vector3.ZERO) -> bool:
	if not boss_active():
		return false
	var boss_pos := mouse_king.global_position
	var ref_pos: Vector3 = hit_pos if hit_pos != Vector3.ZERO else (main.player.global_position as Vector3)
	var from_dir: Vector3 = boss_pos - ref_pos
	if not mouse_king.take_hit(from_dir, source == "machine"):
		return false
	var p: Progress = main.progress
	if mouse_king.crowns > 0:
		var hit_reward := BOSS_HIT_ACORNS
		if main.get("juice") != null:
			main.juice.mouse_hit(boss_pos + Vector3.UP * 1.4, hit_reward)
		p.add_acorns(hit_reward)
		Audio.play_at("mouse_bonk", boss_pos)
		Audio.play_pitched("squeak", 0.72)
		Audio.pay_out(hit_reward)
		main.fx.burst(boss_pos + Vector3.UP * 1.4, Vector3.UP, 28)
		main.hud.show_notification(tr("Crown knocked off! %d left") % mouse_king.crowns, Catalog.icon_path("acorn"))
	else:
		var defeat_reward := BOSS_DEFEAT_ACORNS
		boss_defeated = true
		boss_defeats += 1
		mice_caught += 1
		if main.get("juice") != null:
			main.juice.mouse_hit(boss_pos + Vector3.UP * 1.5, defeat_reward)
		p.add_acorns(defeat_reward)
		Audio.play_at("mouse_bonk", boss_pos)
		Audio.play("bells_win")
		Audio.pay_out(defeat_reward)
		main.fx.burst(boss_pos + Vector3.UP * 1.5, Vector3.UP * 1.4, 48)
		_tree_glow_surge = 1.0
		_tree_was_dimmed = false
		main.hud.show_notification(tr("The Mouse King is defeated! +%d acorns") % defeat_reward, Catalog.icon_path("acorn"))
	return true


func _pile_snow_at_tree(near_pos: Vector3, vol: float, is_boss: bool) -> void:
	if main.snow == null:
		return
	if is_boss:
		if mouse_king.snow_piled >= BOSS_MAX_SNOW:
			return
	elif _raid_snow_piled >= RAID_MAX_SNOW:
		return
	var offset := Vector3(near_pos.x - _tree_pos.x, 0.0, near_pos.z - _tree_pos.z)
	if offset.length() < 0.2:
		offset = Vector3(1.0, 0.0, 1.0)
	var spot := _tree_pos + offset.normalized() * randf_range(5.0, 6.0)
	var prev_remote: bool = main.snow._remote
	if main.is_online() and not main.get_node("/root/Net").is_host():
		main.snow._remote = true
	var placed: float = main.snow.pile(spot, 1.35 if is_boss else 1.15, vol)
	main.snow._remote = prev_remote
	if placed > 0.0:
		if is_boss:
			mouse_king.snow_piled += placed
		else:
			_raid_snow_piled += placed
	var burst_at := Vector3(spot.x, main.snow.depth_at(spot.x, spot.z) + 0.25, spot.z)
	main.fx.burst(burst_at, Vector3.UP * 1.4, 20 if is_boss else 14)


func _update_tree(delta: float) -> void:
	_tree_time += delta
	_raid_alert_cool = maxf(0.0, _raid_alert_cool - delta)
	var raided := tree_under_raid()
	if raided:
		if not _tree_was_dimmed and _raid_alert_cool <= 0.0 and not boss_active():
			_raid_alert_cool = 6.0
			main.hud.show_notification(tr("Mice are raiding the Tree!"))
		_tree_was_dimmed = true
		tree_dim = move_toward(tree_dim, 1.0, delta * 2.4)
	else:
		tree_dim = move_toward(tree_dim, 0.0, delta * 2.8)
		if _tree_was_dimmed and not tree_raiders_active() and not boss_active():
			_tree_was_dimmed = false
			_tree_glow_surge = 1.0
			if _tree_defended_hits > 0:
				_tree_defended_hits = 0
				Audio.play("town_bells")
				main.fx.burst(_tree_pos + Vector3(0.0, 3.0, 2.2), Vector3.UP * 1.5, 24)
				main.hud.show_notification(tr("The Great Christmas Tree glows again!"))
	if _tree_glow_surge > 0.0:
		_tree_glow_surge = maxf(0.0, _tree_glow_surge - delta * 0.9)
	if tree_dim > 0.001 or _tree_glow_surge > 0.001 or _tree_dirty:
		_apply_tree_lights()
		_tree_dirty = tree_dim > 0.001 or _tree_glow_surge > 0.001


func _apply_tree_lights() -> void:
	if _bulb_mat != null:
		_bulb_mat.set_shader_parameter("tree_dim", tree_dim)
	var flick := 0.25 + 0.75 * (1.0 if fposmod(sin(floorf(_tree_time * 13.0) * 19.7) * 43758.5, 1.0) > 0.4 else 0.0)
	if _tree_light != null:
		var dim_e := _tree_light_energy * lerpf(1.0, 0.14 + 0.30 * flick, tree_dim)
		_tree_light.light_energy = dim_e + _tree_light_energy * 0.95 * _tree_glow_surge
		_tree_light.light_color = _tree_light_color.lerp(Color("7f89bd"), tree_dim * 0.55)
	if _tree_star != null:
		_tree_star.scale = _tree_star_scale * (1.0 + 0.18 * _tree_glow_surge)
		for i in _tree_star_mats.size():
			var mat := _tree_star_mats[i]
			var base_c := _tree_star_base_col[i]
			mat.albedo_color = base_c.lerp(base_c.darkened(0.68), tree_dim * (1.0 - 0.35 * flick))
