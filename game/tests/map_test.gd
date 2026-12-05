extends "res://game/tests/play_test.gd"
## The snow map on M, through real input, headless:
##   godot --headless --fixed-fps 60 -s res://game/tests/map_test.gd
## With a window and `-- --shots <dir>` it saves the map at the start and after digging.


func _run() -> void:
	while not main.ready_done:
		await process_frame
	await bot.frames(10)
	for step in [_open_close, _stands_still, _hole_fades_on_map]:
		print("\n== ", step.get_method())
		await step.call()
	print("\nchecks: %d, failures: %d" % [bot.checks, bot.failures.size()])
	for f in bot.failures:
		print("FAILED: ", f)
	await Audio.shutdown()
	quit(1 if bot.failures.size() > 0 else 0)


func map() -> SnowMap:
	return main.snow_map


func _prompt_texts() -> Array:
	var out := []
	for p in main._last_prompts:
		out.append(p["text"])
	return out


func _open_close() -> void:
	bot.check("Map" in _prompt_texts(), "walking shows the [M] Map hint (%s)" % [_prompt_texts()])
	bot.check(map().cleared_fraction() < 0.01, "nothing cleared at the start (%.3f)" % map().cleared_fraction())
	await bot.tap(KEY_M)
	bot.check(map().is_open() and map().visible, "M opens the map")
	bot.check(not ("Map" in _prompt_texts()), "no Map hint while the map is open")
	bot.check(not paused, "time keeps running with the map open")
	await bot.seconds(0.3)
	await bot.shot("map_start")
	await bot.tap(KEY_M)
	bot.check(not map().is_open() and not map().visible, "M again closes the map")
	bot.check(main.mouse_captured, "the mouse stays captured")
	await bot.tap(KEY_M)
	bot.check(map().is_open(), "M opens it again")
	await bot.tap(KEY_ESCAPE)
	bot.check(not map().is_open(), "Esc closes the map")
	bot.check(main.mouse_captured, "Esc on the map does not free the mouse")
	await bot.seconds(0.5)
	bot.check(is_instance_valid(main) and main.is_inside_tree(), "Esc on the map does not leave for the menu")


func _stands_still() -> void:
	await bot.tap(KEY_M)
	var p0 := bot.player().global_position
	var t0_ := bot.game_time()
	await bot.press_for(KEY_W, 1.0)
	await bot.press_for(KEY_D, 0.5)
	await bot.frames(10)
	bot.check(bot.player().global_position.distance_to(p0) < 0.05,
		"W/D do not move the player while the map is open (%.2f m)" % bot.player().global_position.distance_to(p0))
	bot.check(bot.game_time() - t0_ > 1.4, "game time went on")
	await bot.click(MOUSE_BUTTON_LEFT)
	bot.check(not main.viewmodel.is_swinging(), "no digging with the map open")
	await bot.tap(KEY_M)
	await bot.press_for(KEY_W, 0.4)
	bot.check(bot.player().global_position.distance_to(p0) > 0.3, "the player walks again after closing the map")


## Digs a hole in deep snow with the shovel and checks the map paints that place weaker.
func _hole_fades_on_map() -> void:
	var spot := snow_spot(bot.player().global_position, 0.5, 4.0, marker("PlayerSpawn"))
	bot.check(spot != Vector3.INF, "deep snow to dig (%s)" % spot)
	await bot.tap(KEY_M)
	await bot.frames(3)
	var before := map().snow_shown_at(spot)
	bot.check(before > 0.5, "deep snow shows bright on the map (%.2f)" % before)
	await bot.tap(KEY_M)

	var dir: Vector3 = spot - bot.player().global_position
	dir.y = 0
	await bot.walk_to(spot - dir.normalized() * 1.6, 0.5, 15.0)
	# a hole about a metre across: the centre and four points around it
	for off in [Vector3.ZERO, Vector3(0.45, 0, 0), Vector3(-0.45, 0, 0), Vector3(0, 0, 0.45), Vector3(0, 0, -0.45)]:
		var p: Vector3 = spot + off
		var end: float = bot.game_time() + 12.0
		bot.mouse(MOUSE_BUTTON_LEFT, true)
		while main.snow.depth_at(p.x, p.z) > 0.05 and bot.game_time() < end:
			progress().bucket = 0.0     # the test empties the bucket, so only the digging counts
			p.y = main.snow.depth_at(p.x, p.z)
			await bot.look_at_point(p)
			await bot.seconds(0.3)
		bot.mouse(MOUSE_BUTTON_LEFT, false)
		await bot.frames(2)
	bot.check(main.snow.depth_at(spot.x, spot.z) < 0.1, "dug a hole (%.2f m left)" % main.snow.depth_at(spot.x, spot.z))
	progress().bucket = 0.0

	await bot.walk_to(spot + Vector3(0, 0, 4.0), 0.6, 8.0)    # step back, so the arrow does not cover the hole
	await bot.look_at_point(spot)
	await bot.tap(KEY_M)
	await bot.frames(3)
	var after := map().snow_shown_at(spot)
	bot.check(after < before * 0.6, "the hole shows weaker on the map (%.2f -> %.2f)" % [before, after])
	bot.check(map().cleared_fraction() > 0.0, "the cleared share went up (%.4f)" % map().cleared_fraction())
	await bot.seconds(0.6)     # the picture refreshes on its own while open
	await bot.shot("map_after_dig")
	await bot.tap(KEY_M)
	await bot.shot("walk_hint")
	if bot.shots_dir != "":
		await _cleared_street_shot()


## Windowed runs only: how the map looks late in the night, with whole streets cleared. The snow is taken straight
## from the field (as a long digging session would), so the frame shows big clean areas next to leftover patches.
func _cleared_street_shot() -> void:
	var s: SnowField = main.snow
	var r := s.area
	for k in 260:
		var t := float(k) / 260.0
		var x := lerpf(r.position.x + 2.0, r.end.x - 2.0, fposmod(t * 3.0, 1.0))
		var z := lerpf(r.position.y + 3.0, r.end.y - 3.0, floorf(t * 3.0) / 2.0 * 0.8 + 0.1)
		for dz in [-1.6, -0.8, 0.0, 0.8, 1.6]:
			s.dig(Vector3(x, 0, z + dz), 1.0, 2.0)
	for k in 120:
		var x := lerpf(r.position.x + 2.0, r.end.x - 2.0, float(k % 12) / 11.0)
		var z := lerpf(r.position.y + 2.0, r.end.y - 2.0, float(k / 12) / 9.0)
		if k % 3 != 0:
			s.dig(Vector3(x, 0, z), 1.3, 3.0)
	await bot.frames(5)
	await bot.tap(KEY_M)
	await bot.seconds(0.6)
	await bot.shot("map_late")
	await bot.tap(KEY_M)
