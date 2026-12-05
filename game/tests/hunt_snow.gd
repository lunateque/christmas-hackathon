extends SceneTree
## Bug hunt: the snow field and digging. Headless:
##   godot --headless --fixed-fps 60 -s res://game/tests/hunt_snow.gd

const Bot := preload("res://game/tests/bot.gd")

var bot: Bot
var main: Node
var snow: SnowField


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	bot = Bot.new()
	bot.main = main
	root.add_child(bot)
	_run.call_deferred()


func _run() -> void:
	while not main.ready_done:
		await process_frame
	await bot.frames(10)
	snow = main.snow
	for step in [_census, _reachability, _perf, _hand_conservation, _thin_overflow, _machine_conservation, _wall_aim, _workshop_pile, _player_vs_pile]:
		print("\n== ", step.get_method())
		await step.call()
	print("\nchecks: %d, failures: %d" % [bot.checks, bot.failures.size()])
	for f in bot.failures:
		print("FAILED: ", f)
	await Audio.shutdown()
	quit(1 if bot.failures.size() > 0 else 0)


func _idx_of(p: Vector3) -> int:
	var i := clampi(roundi((p.x - snow.origin.x) / snow.cell), 0, snow.n - 1)
	var j := clampi(roundi((p.z - snow.origin.y) / snow.cell), 0, snow.n - 1)
	return j * snow.n + i


# --- static numbers ----------------------------------------------------------------------

func _census() -> void:
	var c := 0
	var sum := 0.0
	for k in snow.rest.size():
		if snow.rest[k] > 0.0:
			c += 1
			sum += snow.rest[k]
	var avg := sum / maxf(1.0, float(c))
	var v0 := snow.total_volume()
	print("  n=%d cell=%.3f area=%s start_volume=%.1f m3 snowy cells=%d avg depth=%.3f m" % [snow.n, snow.cell, snow.area, v0, c, avg])
	print("  interior_box=%s" % main.world.interior_box)
	var ib: AABB = main.world.interior_box
	var overlap := snow.area.intersects(Rect2(ib.position.x, ib.position.z, ib.size.x, ib.size.z))
	print("  workshop interior overlaps the SnowArea: %s" % overlap)
	var regrow := float(c) * snow.cell * snow.cell * Catalog.REFILL_M_PER_MIN * Catalog.MIDNIGHT_SECONDS / 60.0
	print("  max regrowth over a session if all snowy ground were bare from t=0: %.1f m3 = %.1f%% of start" % [regrow, regrow / v0 * 100.0])
	print("  a 0.03 m layer (below the hand-dig aim threshold) over all snowy ground = %.1f%% of start" % [float(c) * snow.cell * snow.cell * 0.03 / v0 * 100.0])
	var neg := 0
	for h in snow.heights:
		if h < 0.0:
			neg += 1
	bot.check(neg == 0, "no negative heights at start")
	bot.check(absf(snow.start_volume - main.finale.start_volume) < 0.01, "snow.start_volume == finale.start_volume (%.2f / %.2f)" % [snow.start_volume, main.finale.start_volume])


# --- can a walking player reach the snow at all ------------------------------------------

func _reachability() -> void:
	var space: PhysicsDirectSpaceState3D = main.world.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = Player.RADIUS
	cap.height = Player.HEIGHT
	q.shape = cap
	q.collision_mask = 1
	var step := 0.5
	var r: Rect2 = snow.area.grow(3.0)
	var w := int(r.size.x / step) + 1
	var d := int(r.size.y / step) + 1
	var free := PackedByteArray()
	free.resize(w * d)
	for z in d:
		for x in w:
			var p := Vector3(r.position.x + x * step, 0.0, r.position.y + z * step)
			var g := snow.depth_at(p.x, p.z) if snow.in_area(p.x, p.z) else 0.0
			q.transform = Transform3D(Basis.IDENTITY, Vector3(p.x, g + 0.08 + Player.HEIGHT * 0.5, p.z))
			free[z * w + x] = 1 if space.intersect_shape(q, 1).is_empty() else 0
	var sp: Vector3 = main.world.marker("PlayerSpawn").origin
	var sx := clampi(roundi((sp.x - r.position.x) / step), 0, w - 1)
	var sz := clampi(roundi((sp.z - r.position.y) / step), 0, d - 1)
	var seen := PackedByteArray()
	seen.resize(w * d)
	var stack := [sz * w + sx]
	seen[sz * w + sx] = 1
	var reached := 0
	while not stack.is_empty():
		var k: int = stack.pop_back()
		reached += 1
		var kx := k % w
		var kz := k / w
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nx: int = kx + o.x
			var nz: int = kz + o.y
			if nx < 0 or nz < 0 or nx >= w or nz >= d:
				continue
			var nk := nz * w + nx
			if seen[nk] == 1 or free[nk] == 0:
				continue
			seen[nk] = 1
			stack.append(nk)
	print("  walk grid %dx%d, reachable nodes %d, spawn free %s" % [w, d, reached, free[sz * w + sx] == 1])
	# a snow sample is reachable by hand if some reachable node is within ~3.6 m (3.0 view reach + 0.6 crater)
	var reach := 3.6
	var rn := ceili(reach / step)
	var unreach := 0.0
	var total := 0.0
	var spots := {}
	for j in snow.n:
		for i in snow.n:
			var h := snow.heights[j * snow.n + i]
			if h <= 0.0:
				continue
			total += h
			var pw := snow.sample_world(i, j)
			var cx := roundi((pw.x - r.position.x) / step)
			var cz := roundi((pw.z - r.position.y) / step)
			var ok := false
			for zz in range(maxi(0, cz - rn), mini(d, cz + rn + 1)):
				for xx in range(maxi(0, cx - rn), mini(w, cx + rn + 1)):
					if seen[zz * w + xx] == 1 and Vector2((xx - cx) * step, (zz - cz) * step).length() <= reach:
						ok = true
						break
				if ok:
					break
			if not ok:
				unreach += h
				var key := Vector2i(floori(pw.x / 4.0), floori(pw.z / 4.0))
				spots[key] = float(spots.get(key, 0.0)) + h * snow.cell * snow.cell
	var share := unreach / maxf(total, 0.0001)
	print("  snow out of hand reach from the walkable area: %.1f%% of the volume" % [share * 100.0])
	var keys := spots.keys()
	keys.sort_custom(func(a, b): return spots[a] > spots[b])
	for k in keys.slice(0, 12):
		print("    4m-cell around (%.0f, %.0f): %.2f m3" % [k.x * 4.0 + 2.0, k.y * 4.0 + 2.0, spots[k]])
	bot.check(share < 1.0 - Catalog.CLEAR_GOAL, "unreachable snow (%.1f%%) leaves the %.0f%% goal possible" % [share * 100.0, Catalog.CLEAR_GOAL * 100.0])


# --- cost of the per-frame snow work -----------------------------------------------------

func _perf() -> void:
	var t := Time.get_ticks_usec()
	for i in 5:
		snow.total_volume()
	var tv := (Time.get_ticks_usec() - t) / 5.0 / 1000.0
	t = Time.get_ticks_usec()
	for i in 5:
		snow._tex_dirty = true
		snow._shape_dirty = false
		snow._flush(false)
	var tt := (Time.get_ticks_usec() - t) / 5.0 / 1000.0
	t = Time.get_ticks_usec()
	for i in 5:
		snow._shape_dirty = true
		snow._flush(true)
	var ts := (Time.get_ticks_usec() - t) / 5.0 / 1000.0
	t = Time.get_ticks_usec()
	for i in 60:
		snow._refill(1.0 / 60.0)
	var tr := (Time.get_ticks_usec() - t) / 60.0 / 1000.0
	print("  total_volume %.2f ms | texture upload %.2f ms | collision rebuild %.2f ms | refill/frame %.3f ms" % [tv, tt, ts, tr])
	# After one dig, is the field dirty every frame from then on?
	snow.dig(snow.sample_world(snow.n / 2, snow.n / 2), 0.6, 0.0)
	var spot := _deep_spot(Vector3.ZERO)
	snow.dig(spot, 0.6, 0.1)
	await bot.frames(2)
	var dirty_frames := 0
	for i in 120:
		await physics_frame
		if snow._shape_dirty or snow._tex_dirty:
			dirty_frames += 1
	print("  after one shovel dig: field dirty in %d of the next 120 physics frames" % dirty_frames)
	# The per-0.12 s rebuild cost in a frame budget (16.7 ms):
	print("  => steady state after any dig: texture every frame (%.2f ms) + collision every 0.12 s (%.2f ms) + volume every 0.5 s (%.2f ms)" % [tt, ts, tv])
	bot.check(ts < 4.0, "collision rebuild under 4 ms (%.2f ms)" % ts)


func _deep_spot(from: Vector3, min_depth := 0.45) -> Vector3:
	var best := Vector3.INF
	var bd := INF
	for j in range(0, snow.n, 2):
		for i in range(0, snow.n, 2):
			if snow.heights[j * snow.n + i] < min_depth:
				continue
			var w := snow.sample_world(i, j)
			if main.world.is_inside(w):
				continue
			var dd := Vector2(w.x - from.x, w.z - from.z).length()
			if dd < bd:
				bd = dd
				best = w
	return Vector3(best.x, snow.depth_at(best.x, best.z), best.z)


# --- volume conservation -----------------------------------------------------------------

func _hand_conservation() -> void:
	var pr: Progress = main.progress
	var spot := _deep_spot(bot.player().global_position)
	await bot.walk_to(spot + Vector3(1.6, 0, 0), 0.6, 30.0)
	await bot.look_at_point(spot)
	await bot.frames(2)
	var lost := 0.0
	var dug := 0.0
	for round_i in 6:
		# a nearly full bucket: only 0.3 units of room left
		pr.bucket = float(pr.bucket_capacity()) - 0.3
		var v0 := snow.total_volume()
		var b0 := pr.bucket
		main._on_swing_impact()
		var dv := (v0 - snow.total_volume()) * Catalog.UNITS_PER_M3
		var db := pr.bucket - b0
		dug += dv
		lost += dv - db
		print("  swing with 0.3 units of room: field -%.2f units, bucket +%.2f units" % [dv, db])
		await bot.frames(1)
	pr.bucket = 0.0
	# normal swings from an empty bucket
	var v1 := snow.total_volume()
	var gained := 0.0
	for k in 5:
		var b0 := pr.bucket
		main._on_swing_impact()
		gained += pr.bucket - b0
	var dv2 := (v1 - snow.total_volume()) * Catalog.UNITS_PER_M3
	print("  5 swings from empty: field -%.2f units, bucket +%.2f units" % [dv2, gained])
	bot.check(lost < 0.05 * maxf(dug, 0.001) + 0.05, "snow dug with a nearly full bucket lands in it (vanished %.2f of %.2f units)" % [lost, dug])
	pr.bucket = 0.0


func _machine_conservation() -> void:
	main._spawn_machine("snowplow")
	var m: Machine = main.machines["snowplow"]
	var spot := _deep_spot(Vector3(10, 0, 10), 0.6)
	m.global_position = spot
	m._speed = float(m.stats["speed"])
	var v0 := snow.total_volume()
	m.hopper = 0.0
	for i in 10:
		m._scoop(1.0 / 60.0)
	var dv := (v0 - snow.total_volume()) * Catalog.UNITS_PER_M3
	print("  plow 10 frames from empty: field -%.2f units, hopper +%.2f" % [dv, m.hopper])
	var loss_a := dv - m.hopper
	# nearly full hopper
	var spot2 := _deep_spot(Vector3(-10, 0, 10), 0.6)
	m.global_position = spot2
	var v1 := snow.total_volume()
	m.hopper = m.capacity() - 0.5
	var h0 := m.hopper
	for i in 10:
		m._scoop(1.0 / 60.0)
	var dv2 := (v1 - snow.total_volume()) * Catalog.UNITS_PER_M3
	print("  plow 10 frames with 0.5 units of room: field -%.2f units, hopper +%.2f" % [dv2, m.hopper - h0])
	# shallow snow (regrown thin layer, 0.025 m): tiny per-frame requests
	var v2 := snow.total_volume()
	var spot3 := _deep_spot(Vector3(0, 0, 20), 0.5)
	for k in snow.n * snow.n:
		pass
	var cells: Array = snow._cells_in(spot3, 2.5)
	for c in cells:
		snow.heights[int(c.x)] = 0.025
	m.global_position = spot3
	m.hopper = 0.0
	v2 = snow.total_volume()
	m._speed = 0.5   # crawling
	for i in 10:
		m._scoop(1.0 / 60.0)
	var dv3 := (v2 - snow.total_volume()) * Catalog.UNITS_PER_M3
	print("  plow crawling over a 0.025 m layer, 10 frames: field -%.2f units, hopper +%.2f" % [dv3, m.hopper])
	bot.check(absf(loss_a) < 0.1 and absf(dv2 - 0.5) < 0.2 and absf(dv3 - m.hopper) < 0.1 * maxf(dv3, 1.0),
		"machine: field loss equals hopper gain (empty %.2f/%.2f, near-full %.2f/0.5, thin %.2f/%.2f)" % [dv, dv - loss_a, dv2, dv3, m.hopper])
	m.hopper = 0.0
	m._speed = 0.0


# --- dropping snow -----------------------------------------------------------------------

func _workshop_pile() -> void:
	var ib: AABB = main.world.interior_box
	# a point just outside the interior box on each side (what the aim gives for a hit on the outer wall face)
	var c := ib.get_center()
	var tests := [
		Vector3(ib.position.x - 0.1, 0.5, c.z), Vector3(ib.end.x + 0.1, 0.5, c.z),
		Vector3(c.x, 0.5, ib.position.z - 0.1), Vector3(c.x, 0.5, ib.end.z + 0.1)]
	var inside_before := _volume_inside(ib)
	for p in tests:
		var in_area: bool = snow.in_area(p.x, p.z) and not main.world.is_inside(p)
		if not in_area:
			continue
		for k in 20:
			snow.pile(p, 0.5, 2.0 / Catalog.UNITS_PER_M3)
	var inside_after := _volume_inside(ib)
	print("  snow on the workshop floor cells before %.3f m3, after dropping at its outer walls %.3f m3" % [inside_before, inside_after])
	bot.check(inside_after - inside_before < 0.001, "dropped snow does not spill inside the workshop interior")
	# a building wall: a blocked cell next to deep snow
	var space: PhysicsDirectSpaceState3D = main.world.get_world_3d().direct_space_state
	var rq := PhysicsRayQueryParameters3D.new()
	rq.collision_mask = 0xFFFFFFFF & ~SnowField.PHYSICS_LAYER
	var n := snow.n
	var found := false
	for j in range(4, n - 4, 3):
		for i in range(4, n - 4, 3):
			var k := j * n + i
			if snow.rest[k] > 0.0 or not snow._open_cell(k) or snow.rest[k + 2] < 0.4:
				continue
			var w := snow.sample_world(i, j)
			if ib.has_point(Vector3(w.x, ib.get_center().y, w.z)):
				continue
			rq.from = Vector3(w.x, 40.0, w.z)
			rq.to = Vector3(w.x, 0.04, w.z)
			var hit := space.intersect_ray(rq)
			if hit.is_empty() or hit.position.y < 2.0:
				continue
			# wall face between i (under the building) and i+2 (snow)
			var face := snow.sample_world(i + 1, j)
			var v0 := snow.heights[k]
			for t in 20:
				snow.pile(face, 0.5, 2.0 / Catalog.UNITS_PER_M3)
			print("  building at (%.1f, %.1f) roof y %.1f: 20 drops at its wall put %.2f m of snow on a cell under the roof (rest 0)" % [w.x, w.z, hit.position.y, snow.heights[k] - v0])
			found = true
			break
		if found:
			break


func _volume_inside(ib: AABB) -> float:
	var s := 0.0
	for j in snow.n:
		for i in snow.n:
			var w := snow.sample_world(i, j)
			if w.x > ib.position.x and w.x < ib.end.x and w.z > ib.position.z and w.z < ib.end.z:
				s += snow.heights[j * snow.n + i]
	return s * snow.cell * snow.cell


# --- the collision shape against the player ----------------------------------------------

func _player_vs_pile() -> void:
	var pl := bot.player()
	var spot := _deep_spot(pl.global_position + Vector3(4, 0, 4), 0.3)
	await bot.walk_to(spot, 0.5, 30.0)
	await bot.seconds(0.5)
	var pr: Progress = main.progress
	var worst := 0.0
	for i in 40:
		pr.bucket = 40.0
		var p := pl.global_position
		main.aim = {"hit": true, "pos": Vector3(p.x, snow.depth_at(p.x, p.z), p.z), "in_area": true, "snow": true}
		main._drop_timer = 0.0
		main._drop_snow()
		await bot.seconds(0.18)
		var under := snow.depth_at(pl.global_position.x, pl.global_position.z) - pl.global_position.y
		worst = maxf(worst, under)
	await bot.seconds(0.5)
	var p2 := pl.global_position
	var end_under := snow.depth_at(p2.x, p2.z) - p2.y
	print("  40 drops at own feet: snow surface %.2f m, feet %.2f m, worst depth of feet under the surface %.2f m, at the end %.2f m" % [snow.depth_at(p2.x, p2.z), p2.y, worst, end_under])
	bot.check(end_under < 0.1, "player ends on top of snow piled at his feet (%.2f m under)" % end_under)
	pr.bucket = 0.0


func _player_vs_dig() -> void:
	var pl := bot.player()
	await bot.seconds(0.3)
	var p := pl.global_position
	var y0 := p.y
	snow.dig(p, 1.2, 2.0)
	var float_frames := 0
	for i in 30:
		await physics_frame
		var g := snow.depth_at(pl.global_position.x, pl.global_position.z)
		if pl.global_position.y - g > 0.15:
			float_frames += 1
	print("  dug a hole under the player: feet %.2f -> %.2f, surface %.2f; frames floating > 0.15 m: %d of 30" % [y0, pl.global_position.y, snow.depth_at(pl.global_position.x, pl.global_position.z), float_frames])
	bot.check(float_frames <= 10, "player drops into a fresh hole within ~0.17 s (%d frames floating)" % float_frames)


# --- thin snow with a nearly full bucket / hopper ------------------------------------------

func _thin_overflow() -> void:
	var pr: Progress = main.progress
	var spot := _deep_spot(bot.player().global_position + Vector3(0, 0, 3))
	await bot.walk_to(spot + Vector3(1.6, 0, 0), 0.6, 30.0)
	for c in snow._cells_in(spot, 1.6):
		snow.heights[int(c.x)] = 0.04
	snow._shape_dirty = true
	snow._flush(true)
	await bot.frames(3)
	await bot.look_at_point(Vector3(spot.x, 0.04, spot.z))
	var a: Dictionary = main._aim()
	print("  aim on 0.04 m snow: %s" % a)
	var lost := 0.0
	var dug := 0.0
	for r in 3:
		pr.bucket = float(pr.bucket_capacity()) - 0.3
		var v0 := snow.total_volume()
		var b0 := pr.bucket
		main._on_swing_impact()
		var dv := (v0 - snow.total_volume()) * Catalog.UNITS_PER_M3
		print("  swing on 0.04 m snow with 0.3 units of room: field -%.2f units, bucket +%.2f units" % [dv, pr.bucket - b0])
		dug += dv
		lost += dv - (pr.bucket - b0)
	bot.check(lost < 0.1, "thin snow: what the shovel removes lands in the bucket (vanished %.2f of %.2f units)" % [lost, dug])
	pr.bucket = 0.0
	# machine: thin layer, hopper nearly full
	main._spawn_machine("bulldozer")
	var m: Machine = main.machines["bulldozer"]
	var s2 := _deep_spot(Vector3(15, 0, 15), 0.4)
	for c in snow._cells_in(s2, 4.0):
		snow.heights[int(c.x)] = 0.04
	m.global_position = s2
	m._speed = float(m.stats["speed"])
	m.hopper = m.capacity() - 2.0
	var v1 := snow.total_volume()
	var h0 := m.hopper
	m._scoop(1.0 / 60.0)
	var dv2 := (v1 - snow.total_volume()) * Catalog.UNITS_PER_M3
	print("  bulldozer on 0.04 m snow with 2 units of room, one frame: field -%.2f units, hopper +%.2f" % [dv2, m.hopper - h0])
	bot.check(dv2 - (m.hopper - h0) < 0.2, "thin snow: what the bulldozer removes lands in the hopper (vanished %.2f units)" % [dv2 - (m.hopper - h0)])
	m.hopper = 0.0
	m._speed = 0.0
	m.global_position = main.world.parking_spot(1).origin


# --- aiming at a wall digs the snow at its foot ------------------------------------------

func _wall_aim() -> void:
	var space: PhysicsDirectSpaceState3D = main.world.get_world_3d().direct_space_state
	var rq := PhysicsRayQueryParameters3D.new()
	rq.collision_mask = 0xFFFFFFFF & ~SnowField.PHYSICS_LAYER
	var n := snow.n
	var ib: AABB = main.world.interior_box
	for j in range(4, n - 10, 3):
		for i in range(4, n - 10, 3):
			var k := j * n + i
			if snow.rest[k] > 0.0 or not snow._open_cell(k) or snow.heights[k + 2] < 0.4:
				continue
			var w := snow.sample_world(i, j)
			rq.from = Vector3(w.x, 40.0, w.z)
			rq.to = Vector3(w.x, 0.04, w.z)
			var hit := space.intersect_ray(rq)
			if hit.is_empty() or hit.position.y < 3.0:
				continue
			# eye 1.5 m above the snow, 2 m out from the wall, looking at the wall 1.2 m above the eye
			var e := snow.sample_world(i + 9, j)
			var eye := Vector3(e.x, snow.depth_at(e.x, e.z) + 1.5, e.z)
			var target := Vector3(snow.sample_world(i + 1, j).x - 0.05, eye.y + 1.2, w.z)
			var wq := PhysicsRayQueryParameters3D.create(eye, target + (target - eye).normalized() * 2.0, 1)
			var wh := space.intersect_ray(wq)
			if wh.is_empty():
				continue
			main.cam.global_transform = Transform3D(Basis.looking_at(target - eye, Vector3.UP), eye)
			var a: Dictionary = main._aim()
			if not a.get("hit", false):
				continue
			var v0 := snow.total_volume()
			main.progress.bucket = 0.0
			main._on_swing_impact()
			var dv := (v0 - snow.total_volume()) * Catalog.UNITS_PER_M3
			print("  looking UP at a wall (aim point %s, %.1f m above the snow): snow=%s, the swing dug %.2f units at its foot" % [a.get("pos"), (a["pos"] as Vector3).y - snow.depth_at(a["pos"].x, a["pos"].z), a.get("snow"), dv])
			bot.check(dv < 0.01, "a shovel swing at a wall high above the snow digs nothing")
			main.progress.bucket = 0.0
			return
	print("  no suitable wall found")
