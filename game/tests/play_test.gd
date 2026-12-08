extends SceneTree
## Plays the whole loop through real input, headless:
##   godot --headless --fixed-fps 60 -s res://game/tests/play_test.gd
## With a window and `-- --shots <dir>` it also saves frames of the key moments.

const Bot := preload("res://game/tests/bot.gd")

var bot: Bot
var main: Node
var t0 := 0.0
var _swing_shot_done := false


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	bot = Bot.new()
	bot.main = main
	root.add_child(bot)
	var args := OS.get_cmdline_user_args()
	var i := args.find("--shots")
	if i >= 0 and i + 1 < args.size():
		bot.shots_dir = args[i + 1]
		DirAccess.make_dir_recursive_absolute(bot.shots_dir)
	_run.call_deferred()


func _run() -> void:
	while not main.ready_done:
		await process_frame
	await bot.frames(10)
	var ok := true
	for step in [_boot, _snow_look, _first_bucket, _tap_and_drop, _deliver_first, _earn_until_scraper, _shop_esc_while_opening,
			_buy_scraper, _scraper_digs_faster, _exact_money, _sled_run, _pressed_against_counter_and_door,
			_snowplow_run, _bulldozer_run, _refill, _sounds]:
		print("\n== ", step.get_method())
		await step.call()
	print("\nchecks: %d, failures: %d" % [bot.checks, bot.failures.size()])
	for f in bot.failures:
		print("FAILED: ", f)
	await Audio.shutdown()
	quit(1 if bot.failures.size() > 0 else 0)


func progress() -> Progress:
	return main.progress


func marker(n: String) -> Vector3:
	return main.world.marker(n).origin


# --- Helpers ------------------------------------------------------------------------------

## The nearest point with deep snow, a little away from `from`.
func snow_spot(from: Vector3, min_depth := 0.35, min_dist := 0.0, away_from := Vector3.INF) -> Vector3:
	var s: SnowField = main.snow
	var best := Vector3.INF
	var best_d := INF
	for j in range(0, s.n, 2):
		for i in range(0, s.n, 2):
			if s.heights[j * s.n + i] < min_depth:
				continue
			var w := s.sample_world(i, j)
			if main.world.is_inside(w):
				continue
			var d: float = bot.xz_dist(w, from)
			if d < best_d and (away_from == Vector3.INF or bot.xz_dist(w, away_from) >= min_dist):
				best_d = d
				best = w
	return Vector3(best.x, s.depth_at(best.x, best.z), best.z)


## Walks up to deep snow and holds LMB until the bucket (and the sled, if near) are full.
func dig_until_full(timeout := 90.0) -> bool:
	var end: float = bot.game_time() + timeout
	while main.can_collect() and bot.game_time() < end:
		var spot := snow_spot(bot.player().global_position)
		if spot == Vector3.INF:
			return false
		var dir: Vector3 = spot - bot.player().global_position
		dir.y = 0
		var started: float = bot.game_time()
		var walked: bool = await bot.walk_to(spot - dir.normalized() * 1.5, 0.5, 12.0)
		var tries := 0
		bot.mouse(MOUSE_BUTTON_LEFT, true)
		while main.can_collect() and tries < 40 and bot.game_time() < end:
			spot.y = main.snow.depth_at(spot.x, spot.z)
			await bot.look_at_point(spot)
			await bot.seconds(0.5)
			if not _swing_shot_done and tries == 3:
				_swing_shot_done = true
				await bot.seconds(0.18)
				await bot.shot("dig_swing")
			if main.snow.depth_at(spot.x, spot.z) < 0.08:
				break
			tries += 1
		bot.mouse(MOUSE_BUTTON_LEFT, false)
		await bot.frames(2)
		if bot.game_time() - started > 15.0:
			print("    slow dig at %s: walked %s, player at %s, %.1f s, aim %s" % [spot.snapped(Vector3.ONE * 0.1), walked,
					bot.player().global_position.snapped(Vector3.ONE * 0.1), bot.game_time() - started, main.aim])
	return not main.can_collect()


func go_inside() -> bool:
	return await bot.walk_path([marker("WorkshopDoor"), marker("ExitDoor"), marker("WorkshopSpawn")])


func go_outside() -> bool:
	return await bot.walk_path([marker("WorkshopSpawn"), marker("ExitDoor"), marker("WorkshopDoor")])


func deliver() -> int:
	var before := progress().acorns
	if not await go_inside():
		bot.check(false, "walked into the workshop")
		return 0
	var belt := marker("ConveyorStart")
	await bot.walk_to(belt, main.BELT_RANGE - 0.7, 10.0)
	await bot.look_at_point(belt)
	await bot.frames(3)
	bot.check("Place bucket" in bot.prompt_texts(), "prompt 'Place bucket' at the belt (%s)" % [bot.prompt_texts()])
	await bot.tap(KEY_E)
	await bot.shot("receiver_bucket_on_belt")
	var end: float = bot.game_time() + 6.0
	while progress().acorns == before and bot.game_time() < end:
		await bot.frames(1)
	return progress().acorns - before


# --- Steps --------------------------------------------------------------------------------

func _boot() -> void:
	bot.check(main.snow != null and main.snow.total_volume() > 50.0, "deep snow over the SnowArea (%.0f m3)" % main.snow.total_volume())
	bot.check(progress().acorns == 0 and progress().bucket == 0.0, "start with 0 acorns and an empty bucket")
	bot.check(main.viewmodel.current == "shovel" or main.viewmodel._pending == "shovel", "shovel in hands")
	var below_snow: float = main.snow.depth_at(marker("WorkshopDoor").x, marker("WorkshopDoor").z)
	bot.check(below_snow < 0.05, "no snow in front of the workshop door")
	var inside_snow: float = main.snow.depth_at(marker("WorkshopSpawn").x, marker("WorkshopSpawn").z)
	bot.check(inside_snow < 0.01, "no snow inside the workshop")
	var y0 := bot.player().global_position.y
	await bot.tap(KEY_SPACE)
	await bot.frames(8)
	bot.check(bot.player().global_position.y > y0 + 0.3, "Space tap jumps")
	await bot.seconds(1.0)
	var p0 := bot.player().global_position
	await bot.press_for(KEY_W, 0.07)
	await bot.frames(10)
	bot.check(bot.player().global_position.distance_to(p0) > 0.05, "a short W tap nudges the player")
	await bot.tap(KEY_ESCAPE)
	bot.check(not main.mouse_captured, "ESC frees the mouse")
	await bot.click(MOUSE_BUTTON_LEFT)
	await bot.frames(2)
	bot.check(main.mouse_captured and not main.viewmodel.is_swinging(), "clicking captures the mouse again without digging")
	await bot.shot("spawn")
	await bot.look_flat(marker("WorkshopDoor") + Vector3(0, 3, 0))
	await bot.look_at_point(marker("WorkshopDoor") + Vector3(0, 3, -4))
	await bot.shot("workshop_exterior")
	t0 = bot.game_time()


## Windowed runs only: the snow under the street lamp nearest to the spawn.
func _snow_look() -> void:
	if bot.shots_dir == "":
		return
	var lamp: OmniLight3D = null
	var me := bot.player().global_position
	for l in main.world.town.find_children("*", "OmniLight3D", true, false):
		var o := l as OmniLight3D
		var p := o.global_position
		if main.world.is_inside(p) or not main.snow.in_area(p.x, p.z):
			continue
		if lamp == null or p.distance_to(me) < lamp.global_position.distance_to(me):
			lamp = o
	if lamp == null:
		print("  no street lamp over the snow")
		return
	var base := Vector3(lamp.global_position.x, 0.0, lamp.global_position.z)
	var stand := base + (me - base).normalized() * 3.0
	await bot.walk_to(stand, 0.6, 15.0)
	await bot.look_at_point(base)
	await bot.shot("lamp_" + String(lamp.name))
	await bot.walk_to(me, 0.6, 15.0)
	await bot.look_flat(marker("WorkshopDoor") + Vector3(0, 1.5, 0))
	t0 = bot.game_time()


func _first_bucket() -> void:
	var start: float = bot.game_time()
	var spot := snow_spot(bot.player().global_position)
	var depth_before: float = main.snow.depth_at(spot.x, spot.z)
	var ok := await dig_until_full()
	bot.check(ok, "bucket filled by holding LMB (%.0f/%d in %.1f s)" % [progress().bucket, progress().bucket_capacity(), bot.game_time() - start])
	bot.check(main.snow.depth_at(spot.x, spot.z) < depth_before - 0.05, "a crater was dug where the shovel hit")
	# the last swing finishes first, then the hands swap the shovel for the bucket (Viewmodel.SWAP_TIME)
	var until: float = bot.game_time() + 1.5
	while main.viewmodel.current != "bucket" and bot.game_time() < until:
		await bot.frames(1)
	bot.check(main.viewmodel.current == "bucket", "full bucket is carried in the hands")
	await bot.shot("bucket_full")
	await bot.click(MOUSE_BUTTON_LEFT)
	bot.check(not main.viewmodel.is_swinging(), "no swing when the bucket is full")


func _tap_and_drop() -> void:
	# Drop snow with RMB taps, then a single LMB tap must dig once.
	var before := progress().bucket
	await bot.look_at_point(bot.player().global_position + bot.player().flat_forward() * 2.0)
	await bot.frames(2)
	bot.check("Drop snow" in bot.prompt_texts(), "prompt 'Drop snow' when aiming at the ground")
	await bot.click(MOUSE_BUTTON_RIGHT)
	await bot.frames(15)
	bot.check(progress().bucket < before, "RMB tap drops snow (%.1f -> %.1f)" % [before, progress().bucket])
	await bot.frames(30)
	var spot := snow_spot(bot.player().global_position)
	await bot.walk_to(spot, 1.8, 8.0)
	await bot.look_at_point(spot)
	var b2 := progress().bucket
	await bot.click(MOUSE_BUTTON_LEFT)
	bot.check(main.viewmodel.is_swinging(), "LMB tap starts a swing")
	await bot.seconds(0.8)
	bot.check(progress().bucket > b2, "the tapped swing dug snow (%.1f -> %.1f)" % [b2, progress().bucket])
	await dig_until_full()
	await bot.shot("digging")


func _deliver_first() -> void:
	var got := await deliver()
	bot.check(got == progress().bucket_capacity() * Catalog.ACORNS_PER_UNIT, "a full bucket pays %d acorns (got %d)" % [progress().bucket_capacity() * Catalog.ACORNS_PER_UNIT, got])
	bot.check(progress().bucket == 0.0, "bucket is empty after the belt")
	await bot.frames(20)
	bot.check(main.viewmodel.current == "shovel", "shovel back in hands")


func _earn_until_scraper() -> void:
	var price := Catalog.price("scraper")
	var trips := 1
	while progress().acorns < price and trips < 12:
		await go_outside()
		await dig_until_full()
		await deliver()
		trips += 1
	var minutes: float = (bot.game_time() - t0) / 60.0
	print("  first purchase affordable after %.2f min, %d trips" % [minutes, trips])
	bot.check(progress().acorns >= price, "earned %d acorns for the scraper" % price)
	# The bot never hesitates; a person looks around and walks less straight, roughly 1.5-2x slower.
	bot.check(minutes > 0.3 and minutes < 1.2, "first purchase in %.2f min for the bot, ~1 min for a person" % minutes)


func _shop_esc_while_opening() -> void:
	await bot.walk_to(marker("ShopCounter"), 0.5, 10.0)
	await bot.look_flat(marker("ConveyorEnd"))
	await bot.shot("workshop_interior")
	await bot.frames(2)
	bot.check("Talk" in bot.prompt_texts(), "prompt 'Talk' at the counter")
	await bot.tap(KEY_E)
	bot.check(main.mode == main.Mode.SHOP and main.shop.is_open(), "E opens the shop")
	await bot.shop_key(KEY_ESCAPE)
	await bot.seconds(1.0)
	bot.check(main.mode == main.Mode.WALK and not main.shop.is_open(), "ESC during the opening animation closes the shop")
	bot.check(main.mouse_captured, "mouse captured again after the shop")
	var p: Vector3 = bot.player().global_position
	await bot.press_for(KEY_S, 0.4)
	bot.check(bot.player().global_position.distance_to(p) > 0.3, "can walk after closing the shop")


func _buy_scraper() -> void:
	await bot.walk_to(marker("ShopCounter"), 0.5, 10.0)
	await bot.tap(KEY_E)
	await bot.seconds(0.8)
	await bot.shot("shop")
	var before := progress().acorns
	main.shop.purchase_requested.emit("scraper")
	await bot.frames(2)
	bot.check(progress().has("scraper") and progress().acorns == before - Catalog.price("scraper"), "bought the scraper")
	bot.check(progress().equipped == "scraper", "scraper equipped")
	main.shop.purchase_requested.emit("scraper")
	await bot.frames(2)
	bot.check(progress().acorns == before - Catalog.price("scraper"), "buying twice does not charge twice")
	await bot.shop_key(KEY_ESCAPE)
	await bot.seconds(0.8)
	bot.check(main.mode == main.Mode.WALK, "back from the shop")


func _scraper_digs_faster() -> void:
	await go_outside()
	await bot.frames(20)
	bot.check(main.viewmodel.current == "scraper", "scraper in hands")
	var start: float = bot.game_time()
	await dig_until_full()
	var t: float = bot.game_time() - start
	var shovel_rate: float = Catalog.TOOLS["shovel"]["scoop"] / Catalog.TOOLS["shovel"]["swing"]
	var scraper_rate: float = Catalog.TOOLS["scraper"]["scoop"] / Catalog.TOOLS["scraper"]["swing"]
	print("  scraper filled %d units in %.1f s (shovel nominal %.1f/s, scraper %.1f/s)" % [progress().bucket_capacity(), t, shovel_rate, scraper_rate])
	bot.check(t < progress().bucket_capacity() / shovel_rate, "the scraper fills the bucket faster than the shovel could")
	await deliver()


func _exact_money() -> void:
	await bot.walk_to(marker("ShopCounter"), 0.5, 10.0)
	await bot.tap(KEY_E)
	await bot.seconds(0.5)
	var price := Catalog.price("bucket_1")
	progress().acorns = price - 1
	main.shop.purchase_requested.emit("bucket_1")
	await bot.frames(2)
	bot.check(not progress().has("bucket_1") and progress().acorns == price - 1, "one acorn short: no purchase")
	progress().acorns = price
	main.shop.purchase_requested.emit("bucket_1")
	await bot.frames(2)
	bot.check(progress().has("bucket_1") and progress().acorns == 0, "exactly enough acorns: bought, 0 left")
	bot.check(progress().bucket_capacity() == Catalog.BUCKET_CAPACITY["bucket_1"], "bucket capacity is %d" % Catalog.BUCKET_CAPACITY["bucket_1"])
	main.shop.equip_requested.emit("shovel")
	await bot.frames(2)
	bot.check(progress().equipped == "shovel", "equip the shovel again from the shop")
	main.shop.equip_requested.emit("scraper")
	await bot.shop_key(KEY_ESCAPE)
	await bot.seconds(0.6)


func _sled_run() -> void:
	await bot.walk_to(marker("ShopCounter"), 0.5, 10.0)
	await bot.tap(KEY_E)
	await bot.seconds(0.5)
	progress().acorns = Catalog.price("sled")
	main.shop.purchase_requested.emit("sled")
	await bot.shop_key(KEY_ESCAPE)
	await bot.seconds(0.6)
	bot.check(main.sled != null, "the sled appears after buying it")
	await go_outside()
	await dig_until_full(150.0)
	bot.check(progress().sled >= Catalog.SLED_CAPACITY - 0.5, "overflow went into the sled (%.0f)" % progress().sled)
	await bot.shot("sled_full")
	var expect := int(round((progress().bucket + progress().sled) * Catalog.ACORNS_PER_UNIT))
	var got := await deliver()
	bot.check(main.sled.global_position.distance_to(bot.player().global_position) < main.SLED_RANGE, "the sled followed inside the workshop")
	bot.check(got == expect, "bucket and sled pay together (%d of %d)" % [got, expect])


func _pressed_against_counter_and_door() -> void:
	# Push into the counter for a second, then E still works.
	var counter := marker("ShopCounter")
	await bot.walk_to(counter, 0.4, 10.0)
	var dross: Node3D = main.world.node("Drosselmeyer")
	await bot.look_flat(dross.global_position)
	await bot.press_for(KEY_W, 1.2)
	bot.check("Talk" in bot.prompt_texts(), "pressed against the counter: 'Talk' still offered")
	await bot.tap(KEY_E)
	bot.check(main.mode == main.Mode.SHOP, "pressed against the counter: E opens the shop")
	await bot.shop_key(KEY_ESCAPE)
	await bot.seconds(0.6)
	# Outside, push into the wall next to the door, then slide over and walk in.
	await go_outside()
	var door: Transform3D = main.world.marker("WorkshopDoor")
	var side := door.origin + door.basis.x * 2.2
	await bot.walk_to(side, 0.4, 8.0)
	await bot.look_flat(side - door.basis.z * 3.0)
	await bot.press_for(KEY_W, 1.0)
	await bot.press_for(KEY_A, 0.3)
	bot.check(await go_inside(), "after hugging the wall next to the door, can still walk in")
	await go_outside()


func _snowplow_run() -> void:
	progress().acorns = Catalog.price("snowplow")
	main._on_purchase_requested("snowplow")
	bot.check(main.machines.has("snowplow"), "snowplow parked after buying")
	var m: Machine = main.machines["snowplow"]
	await bot.walk_to(m.global_position, main.MACHINE_RANGE - 0.8, 25.0)
	await bot.frames(2)
	bot.check("Get in" in bot.prompt_texts(), "prompt 'Get in' at the snowplow")
	await bot.tap(KEY_E)
	bot.check(main.mode == main.Mode.DRIVE, "E gets into the snowplow")
	await bot.seconds(0.6)
	var ok := await drive_and_scoop(m, 40.0)
	bot.check(ok, "the snowplow scooped snow into its hopper (%.0f/%.0f)" % [m.hopper, m.capacity()])
	await bot.shot("snowplow")
	await drive_to(m, marker("MachineParking"), 2.0, 45.0)
	await drive_to(m, marker("IntakeHatch"), main.HATCH_RANGE - 0.6, 45.0)
	await bot.frames(2)
	bot.check("Unload" in bot.prompt_texts(), "prompt 'Unload' at the intake hatch (%s)" % [bot.prompt_texts()])
	var before := progress().acorns
	var expect := int(round(m.hopper * Catalog.ACORNS_PER_UNIT))
	await bot.tap(KEY_E)
	await bot.frames(3)
	bot.check(progress().acorns - before == expect and m.hopper == 0.0, "unloading pays %d acorns" % expect)
	await bot.frames(2)
	await bot.tap(KEY_E)
	await bot.seconds(0.6)
	bot.check(main.mode == main.Mode.WALK and bot.player().controls_enabled, "E gets out of the snowplow")
	var p: Vector3 = bot.player().global_position
	await bot.press_for(KEY_W, 0.5)
	bot.check(bot.player().global_position.distance_to(p) > 0.3, "can walk after getting out")


func drive_and_scoop(m: Machine, timeout: float) -> bool:
	var end: float = bot.game_time() + timeout
	while m.hopper < m.capacity() * 0.5 and bot.game_time() < end:
		var spot := snow_spot(m.global_position - m.global_basis.z * 3.0, 0.3, 3.5, m.global_position)
		await drive_to(m, spot, 1.0, 6.0)
		print("    drive ", m.name, " at ", m.global_position, " spot ", spot, " hopper ", m.hopper, " floor ", m.is_on_floor(), " wall ", m.is_on_wall())
	return m.hopper > 10.0


func drive_to(m: Machine, p: Vector3, tol: float, timeout := 25.0) -> bool:
	var end: float = bot.game_time() + timeout
	bot.key(KEY_W, true)
	var steer := KEY_NONE
	var stuck := 0.0
	while bot.game_time() < end:
		var d := p - m.global_position
		if Vector2(d.x, d.z).length() < tol:
			break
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
		# Stuck against something: back up a little, turning, like a driver would.
		if m.get_real_velocity().length() < 0.2:
			stuck += get_root().get_process_delta_time()
		else:
			stuck = 0.0
		if stuck > 1.0:
			stuck = 0.0
			bot.key(KEY_W, false)
			if steer != KEY_NONE:
				bot.key(steer, false)
			# Reverse while turning the other way, then carry on.
			var away := KEY_D if steer == KEY_A else KEY_A
			bot.key(away, true)
			await bot.press_for(KEY_S, 1.4)
			bot.key(away, false)
			steer = KEY_NONE
			bot.key(KEY_W, true)
	if steer != KEY_NONE:
		bot.key(steer, false)
	bot.key(KEY_W, false)
	await bot.seconds(0.8)
	return Vector2(p.x - m.global_position.x, p.z - m.global_position.z).length() < tol + 1.0


func _bulldozer_run() -> void:
	progress().acorns = Catalog.price("bulldozer")
	main._on_purchase_requested("bulldozer")
	var m: Machine = main.machines.get("bulldozer")
	bot.check(m != null, "bulldozer parked after buying")
	# the snowplow stays where it was left by the hatch, along the wall: walk round it on the open side
	await bot.walk_path([Vector3(14.0, 0, -31.0), Vector3(14.0, 0, -20.0)])
	var walked := await bot.walk_to(m.global_position, main.MACHINE_RANGE - 0.8, 25.0)
	await bot.frames(2)
	bot.check("Get in" in bot.prompt_texts(), "walked up to the bulldozer (walk ok %s), 'Get in' offered (%s, %.1f m, player at %s)" % [walked, bot.prompt_texts(), m.global_position.distance_to(bot.player().global_position), bot.player().global_position.snapped(Vector3.ONE * 0.1)])
	var eye_local: Vector3 = m.global_transform.affine_inverse() * main.cam.global_position
	bot.check(not m.local_box.grow(0.05).has_point(eye_local), "the camera is not inside the bulldozer at 'Get in'")
	await bot.shot("bulldozer_get_in")
	await bot.tap(KEY_E)
	bot.check(main.mode == main.Mode.DRIVE and main.driving == m, "E gets into the bulldozer")
	await bot.seconds(0.5)
	var ok := await drive_and_scoop(m, 30.0)
	bot.check(ok, "the bulldozer scooped snow (%.0f)" % m.hopper)
	await bot.shot("bulldozer")
	await drive_to(m, marker("MachineParking"), 2.0, 45.0)
	await drive_to(m, marker("IntakeHatch"), main.HATCH_RANGE - 0.6, 45.0)
	await bot.frames(2)
	print("    bulldozer at ", m.global_position, " snowplow at ", main.machines["snowplow"].global_position, " prompts ", bot.prompt_texts())
	await bot.tap(KEY_E)
	bot.check(m.hopper == 0.0, "bulldozer unloaded at the hatch")
	await bot.tap(KEY_E)
	await bot.seconds(0.5)
	bot.check(main.mode == main.Mode.WALK, "out of the bulldozer")


func _refill() -> void:
	var s: SnowField = main.snow
	var dug := -1
	for k in s.n * s.n:
		if s.rest[k] - s.heights[k] > 0.1:
			dug = k
			break
	if not bot.check(dug >= 0, "there is a dug spot to refill"):
		return
	var before := s.heights[dug]
	await bot.seconds(20.0)
	var expect := Catalog.REFILL_M_PER_MIN / 3.0
	bot.check(s.heights[dug] > before + expect * 0.7, "falling snow refills dug ground (%.3f -> %.3f m in 20 s)" % [before, s.heights[dug]])
	await bot.shot("end_town")


## Every game event made its sound (Audio counts each one-shot it plays).
func _sounds() -> void:
	print("  sounds: ", Audio.counts)
	for id in ["step_snow", "step_wood", "jump", "land_snow", "dig_shovel", "dig_scraper", "drop", "bucket_full",
			"bucket_place", "door", "notify", "furnace", "acorns", "acorn_tick", "shop_open", "shop_close", "buy", "deny",
			"equip", "get_in", "get_out", "plow_start", "dozer_start", "hopper", "unload", "music_box"]:
		bot.check(Audio.counts.get(id, 0) > 0, "sound '%s' played" % id)
