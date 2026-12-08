extends "res://game/tests/economy_test.gd"
## How fast a good player clears the snow. The bot buys each upgrade as soon as it can afford it,
## and prints, every 30 s of game time, the acorns, the purchases and how much of the snow is gone:
##   godot --headless --fixed-fps 60 -s res://game/tests/pace_test.gd
##   ... -- --shovel-only     the same 8 minutes with the starting shovel and no purchases
##   ... -- --dump            at the end, list where the snow is left
##   ... -- --events          with the blizzard and the avalanche at their times
## The game runs at its normal speed: headless with --fixed-fps every frame is 1/60 s of game time,
## the machine just computes frames faster than real time.

const GOAL := Catalog.CLEAR_GOAL          # share of the starting snow to clear
## The economy is still the 8-minute one (the long curve comes with the districts): the bot runs at most this long.
const LIMIT := 480.0
const PATH := ["scraper", "snowplow", "bulldozer"]
## Coarse cells the driving bot aims at, metres.
const CELL_M := 2.5
## A point on the field north-east of the workshop, on the way between the snow and the parking.
const LANE_EAST := Vector3(11.0, 0.0, -8.0)

var vol0 := 0.0
var won_at := -1.0
var _next_report := 0.0
var _rows := []
var _shovel_only := false
var _ban := {}                   # coarse cell -> game time until which the bot does not aim at it


func _run() -> void:
	while not main.ready_done:
		await process_frame
	await bot.frames(10)
	_shovel_only = OS.get_cmdline_user_args().has("--shovel-only")
	if OS.get_cmdline_user_args().has("--events"):
		main.events.always = true      # the Mouse King's blizzard and avalanche on the bot's clock
		print("with the Mouse King's events")
	vol0 = main.snow.total_volume()
	t0 = bot.game_time()
	print("snow at the start: %.0f m3 (%.0f units), goal %.0f%%" % [vol0, vol0 * Catalog.UNITS_PER_M3, GOAL * 100.0])
	_report()
	var next := 0
	var limit := LIMIT if _shovel_only else LIMIT * 1.5
	while elapsed() < limit and won_at < 0.0:
		if not _shovel_only and next < PATH.size() and progress().acorns >= Catalog.price(PATH[next]):
			await buy(PATH[next])
			next += 1
			continue
		var m: Machine = null
		if main.machines.has("bulldozer"):
			m = main.machines["bulldozer"]
		elif main.machines.has("snowplow"):
			m = main.machines["snowplow"]
		if m != null:
			await sweep_trip(m)
		else:
			if not await dig_until_full(60.0):
				print("  could not fill the bucket")
			await deliver()
			await go_outside()
	_report()
	if OS.get_cmdline_user_args().has("--dump"):
		var vols := _cell_volumes()
		var keys := vols.keys()
		keys.sort_custom(func(a, b): return vols[a] > vols[b])
		var tot := 0.0
		for c in vols:
			tot += vols[c]
		print("left %.0f m3 in %d cells" % [tot, keys.size()])
		for c in keys.slice(0, 40):
			print("  cell %s centre (%.1f, %.1f) %.1f m3 banned %s" % [c, (c.x + 0.5) * CELL_M, (c.y + 0.5) * CELL_M, vols[c], _ban.has(c)])
	print("\n  time  acorns  cleared  owned")
	for r in _rows:
		print(r)
	if won_at >= 0.0:
		print("\n90%% of the snow cleared after %.0f s (%.2f min)" % [won_at, won_at / 60.0])
	else:
		print("\n90%% not reached: %.1f%% cleared after %.0f s" % [cleared() * 100.0, elapsed()])
	if _shovel_only:
		bot.check(won_at < 0.0, "with the shovel only the goal is out of reach in 8 minutes (%.1f%% cleared)" % [cleared() * 100.0])
	else:
		# The bot never hesitates in the shop and walks straight; a good person needs ~6-7 min for the same path.
		# The events cost the bot up to half a minute more.
		var hi := 7.0 if main.events.always else 6.5
		bot.check(won_at > 4.5 * 60.0 and won_at < hi * 60.0, "the bot clears %.0f%% in %.2f min, 4.5-%.1f expected" % [GOAL * 100.0, won_at / 60.0, hi])
	print("\nchecks: %d, failures: %d" % [bot.checks, bot.failures.size()])
	await Audio.shutdown()
	quit(1 if bot.failures.size() > 0 else 0)


func elapsed() -> float:
	return bot.game_time() - t0


func cleared() -> float:
	return 1.0 - main.snow.total_volume() / vol0


func _process(_delta: float) -> bool:
	if t0 <= 0.0 and vol0 <= 0.0:
		return false
	if elapsed() >= _next_report:
		_report()
	if won_at < 0.0 and vol0 > 0.0 and cleared() >= GOAL:
		won_at = elapsed()
		print("  >>> %.0f%% cleared at %.1f s" % [GOAL * 100.0, won_at])
	return false


func _report() -> void:
	_next_report = (floorf(elapsed() / 30.0) + 1.0) * 30.0
	var owned := []
	for id in PATH + ["sled", "bucket_2"]:
		if progress().has(id):
			owned.append(id)
	var line := "  %4.0f s  %6d  %5.1f%%  %s" % [elapsed(), progress().acorns, cleared() * 100.0, ", ".join(owned)]
	_rows.append(line)
	print(line)


## Drives the machine over the snow until the hopper is full, then unloads at the intake hatch.
func sweep_trip(m: Machine) -> void:
	if main.driving != m:
		if bot.player().global_position.x < m.global_position.x - 4.0 and m.global_position.z < -12.0:
			await bot.walk_to(Vector3(m.global_position.x, 0.0, -10.5), 1.0, 15.0)
		await bot.walk_to(m.global_position, main.MACHINE_RANGE - 0.8, 40.0)
		await bot.frames(2)
		await bot.tap(KEY_E)
		await bot.seconds(0.5)
	if main.driving != m:
		print("  could not get into ", m.name)
		await bot.seconds(1.0)
		return
	if not main.snow.in_area(m.global_position.x, m.global_position.z) or m.global_position.z < -12.0:
		await leg(m, _parking(m), 2.0)
		await leg(m, LANE_EAST, 2.0)
	var t_start := elapsed()
	await sweep(m, 120.0)
	var t_full := elapsed()
	var load := m.hopper
	await to_hatch(m)
	await bot.frames(2)
	if "Unload" in bot.prompt_texts():
		await bot.tap(KEY_E)
		await bot.frames(3)
	# Behind the workshop the walking bot cannot find the door: back to the parking before getting out to shop.
	if PATH.any(func(id): return not progress().has(id) and progress().acorns >= Catalog.price(id)):
		await leg(m, _parking(m), 2.0)
	print("    %s: scooped %.0f units in %.0f s, to the hatch and unloaded in %.0f s" % [m.id, load, t_full - t_start, elapsed() - t_full])


## From the snow to the intake hatch the way a driver goes: out of the field along a lane north of the
## workshop front (driving straight along it catches the porch), round to the parking, then to the hatch.
func to_hatch(m: Machine) -> void:
	var p := m.global_position
	if p.z < -11.0 and p.x < 7.0:
		await leg(m, Vector3(p.x, 0.0, -8.0), 2.0)
	if m.global_position.x < 7.0:
		await leg(m, LANE_EAST, 2.0)
	await leg(m, _parking(m), 2.0)
	await leg(m, marker("IntakeHatch"), main.HATCH_RANGE - 0.6)


## Drives to a point, noting slow legs (a stuck bot, not the balance).
func leg(m: Machine, to: Vector3, tol: float) -> void:
	var t := elapsed()
	var from := m.global_position
	var ok := await drive_to(m, to, tol, 45.0)
	if not ok or elapsed() - t > 15.0:
		print("    slow leg to %s: %.0f s, from %s to %s, ok %s" % [to, elapsed() - t, from.snapped(Vector3.ONE), m.global_position.snapped(Vector3.ONE), ok])


## Coarse cell of a world point.
func _cell_of(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL_M), floori(p.z / CELL_M))


## Snow volume per coarse cell, m3.
func _cell_volumes() -> Dictionary:
	var s: SnowField = main.snow
	var out := {}
	var a := s.cell * s.cell
	for j in range(0, s.n, 2):
		for i in range(0, s.n, 2):
			var h := s.heights[j * s.n + i]
			if h < 0.05:
				continue
			var c := _cell_of(s.sample_world(i, j))
			out[c] = out.get(c, 0.0) + h * a * 4.0
	return out


## The cell worth driving to: lots of snow, close, roughly ahead.
func _pick_target(m: Machine) -> Vector2i:
	var vols := _cell_volumes()
	var best := Vector2i(1 << 20, 0)
	var best_score := 0.0
	var pos := m.global_position
	var fwd := -m.global_basis.z
	var now := bot.game_time()
	for c in vols:
		if float(_ban.get(c, -1.0)) > now:
			continue
		var v: float = vols[c]
		if v < 0.4:
			continue
		var centre := Vector3((c.x + 0.5) * CELL_M, 0.0, (c.y + 0.5) * CELL_M)
		var d := centre - pos
		d.y = 0.0
		var dist := d.length()
		var ahead := 1.0 if dist < 0.5 else (d.normalized().dot(fwd) + 1.6) / 2.6
		var score := v * ahead / (dist + 3.0)
		if score > best_score:
			best_score = score
			best = c
	return best


## Holds W and steers at the best snow cell, re-picking it as it empties. Backs up when stuck.
func sweep(m: Machine, timeout: float) -> void:
	var end: float = bot.game_time() + timeout
	bot.key(KEY_W, true)
	var steer := KEY_NONE
	var stuck := 0.0
	var target := Vector2i(1 << 20, 0)
	var picked_at := -10.0
	var target_since := 0.0
	while bot.game_time() < end and not m.is_full():
		if won_at >= 0.0:
			break
		if bot.game_time() - picked_at > 0.4:
			var t := _pick_target(m)
			if t != target:
				target = t
				target_since = bot.game_time()
			picked_at = bot.game_time()
			if target.x == 1 << 20:
				break
			# Circling a cell it cannot reach: leave it alone for a while.
			if bot.game_time() - target_since > 8.0:
				_ban[target] = bot.game_time() + 30.0
				picked_at = -10.0
				continue
		var p := Vector3((target.x + 0.5) * CELL_M, 0.0, (target.y + 0.5) * CELL_M)
		var d := p - m.global_position
		var yaw := atan2(-d.x, -d.z)
		var dy := wrapf(yaw - m.global_rotation.y, -PI, PI)
		var want := KEY_NONE
		if dy > 0.08:
			want = KEY_A
		elif dy < -0.08:
			want = KEY_D
		if want != steer:
			if steer != KEY_NONE:
				bot.key(steer, false)
			if want != KEY_NONE:
				bot.key(want, true)
			steer = want
		await bot.frames(1)
		if m.get_real_velocity().length() < 0.2:
			stuck += get_root().get_process_delta_time()
		else:
			stuck = 0.0
		if stuck > 1.0:
			stuck = 0.0
			_ban[target] = bot.game_time() + 20.0
			picked_at = -10.0
			bot.key(KEY_W, false)
			if steer != KEY_NONE:
				bot.key(steer, false)
			var away := KEY_D if steer == KEY_A else KEY_A
			bot.key(away, true)
			await bot.press_for(KEY_S, 1.2)
			bot.key(away, false)
			steer = KEY_NONE
			bot.key(KEY_W, true)
	if steer != KEY_NONE:
		bot.key(steer, false)
	bot.key(KEY_W, false)
	await bot.frames(2)


## The machine's own spot in the parking row: the other machine may stand on the parking marker.
func _parking(m: Machine) -> Vector3:
	return main._parking_spot(main.machines.keys().find(m.id)).origin
