extends "res://game/tests/play_test.gd"
## Bug hunt: the map (M) and the HUD state, headless:
##   godot --headless --fixed-fps 60 -s res://game/tests/hunt_map_hud.gd
## Each check states the CORRECT behaviour; a FAIL is a confirmed bug.

const TEST_SAVE := "user://hunt_map_hud_tutorial.cfg"


func _run() -> void:
	while not main.ready_done:
		await process_frame
	bot.process_mode = Node.PROCESS_MODE_ALWAYS
	Tutorial.save_path = TEST_SAVE
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	await bot.frames(10)
	for step in [_t_then_m, _mouse_look_behind_map, _esc_prompt_on_map, _tutorial_card_over_map, _pins,
			_percent_agrees, _m_after_finale, _stale_walk_prompts_after_finale, _stale_drive_prompts_after_finale]:
		print("\n== ", step.get_method())
		await step.call()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	print("\nchecks: %d, failures: %d" % [bot.checks, bot.failures.size()])
	for f in bot.failures:
		print("FAILED: ", f)
	paused = false
	await Audio.shutdown()
	quit(1 if bot.failures.size() > 0 else 0)


func map() -> SnowMap:
	return main.snow_map


func texts() -> Array:
	var out := []
	for p in main._last_prompts:
		out.append(p["text"])
	return out


## Hold T (clock view), press M while still holding T: the map opens, and the player must stay frozen.
func _t_then_m() -> void:
	bot.key(KEY_T, true)
	await bot.seconds(1.0)
	bot.check(main.clock_looking and not bot.player().controls_enabled, "T held: clock view, controls off")
	await bot.tap(KEY_M)
	await bot.frames(2)
	bot.check(map().is_open(), "M while T held opens the map (%s)" % map().is_open())
	bot.check(not bot.player().controls_enabled,
		"T+M: player controls stay OFF while the map is open (controls_enabled=%s)" % bot.player().controls_enabled)
	var p0 := bot.player().global_position
	await bot.press_for(KEY_W, 1.0)
	await bot.frames(5)
	var moved := bot.xz_dist(bot.player().global_position, p0)
	bot.check(moved < 0.05, "T+M: W does not walk the player behind the open map (moved %.2f m)" % moved)
	bot.key(KEY_T, false)
	await bot.frames(2)
	await bot.tap(KEY_M)
	await bot.seconds(1.0)
	bot.check(not map().is_open() and bot.player().controls_enabled and main.clock_blend == 0.0, "back to normal after")


## Informational: the mouse still turns the player while the map is open (T blocks it, the map does not).
func _mouse_look_behind_map() -> void:
	await bot.tap(KEY_M)
	var y0: float = bot.player().yaw
	for i in 10:
		bot.move_mouse(Vector2(30, 0))
		await bot.frames(1)
	var dy: float = absf(bot.player().yaw - y0)
	print("  info mouse motion with the map open turned the player by %.2f rad" % dy)
	await bot.tap(KEY_M)
	bot.player().yaw = y0


## Esc frees the mouse; M opens the map anyway; the HUD then offers "[ESC] Main menu", but Esc only closes the map.
func _esc_prompt_on_map() -> void:
	await bot.seconds(0.5)          # closing the map blocks Esc for 0.3 s
	await bot.tap(KEY_ESCAPE)
	await bot.seconds(0.5)
	bot.check(not main.mouse_captured, "Esc freed the mouse")
	await bot.tap(KEY_M)
	await bot.frames(2)
	print("  info map open with a free mouse: %s; prompts %s" % [map().is_open(), texts()])
	if map().is_open():
		var lies := "Main menu" in texts()
		await bot.tap(KEY_ESCAPE)
		await bot.frames(3)
		var still_here: bool = is_instance_valid(main) and main.is_inside_tree() and not map().is_open()
		bot.check(not (lies and still_here),
			"map open + free mouse: the HUD must not promise '[ESC] Main menu' when Esc only closes the map (prompted=%s, Esc closed map=%s)" % [lies, still_here])
	await bot.seconds(0.5)
	await bot.click(MOUSE_BUTTON_LEFT)
	await bot.frames(3)
	bot.check(main.mouse_captured and not map().is_open(), "click re-captures the mouse")


## A tutorial step that advances while the map is open: the next note must not slide in over the map.
func _tutorial_card_over_map() -> void:
	var tut: Tutorial = main.tutorial
	var card: TutorialCard = main.hud.tutorial_card()
	progress().bucket = 4.0
	tut.start(0.0)
	tut.step = Tutorial.Step.BELT
	await bot.seconds(0.8)
	bot.check(card.visible and card.modulate.a > 0.9, "BELT note on screen")
	tut.on_bucket_placed()            # the bucket went on the belt: seal, then the CLOCK note slides in after ~1.2 s
	await bot.frames(2)
	await bot.tap(KEY_M)
	bot.check(map().is_open() and card.modulate.a < 0.01, "M hides the note under the map")
	await bot.seconds(2.0)
	print("  info tutorial step now %d, card visible %s alpha %.2f" % [tut.step, card.visible, card.modulate.a])
	bot.check(tut.step == Tutorial.Step.CLOCK, "the tutorial moved on to the CLOCK step meanwhile")
	bot.check(not (card.visible and card.modulate.a > 0.01),
		"the next tutorial note stays hidden while the map is open (visible=%s alpha=%.2f)" % [card.visible, card.modulate.a])
	await bot.tap(KEY_M)
	await bot.frames(2)
	bot.check(card.visible and card.modulate.a > 0.99, "after closing the map the note is back")
	tut.active = false
	card.visible = false
	progress().bucket = 0.0
	await bot.frames(3)


## Where the map pins land: the player at the spawn, in the workshop at the belt, the workshop door, the hatch.
func _pins() -> void:
	await bot.tap(KEY_M)
	await bot.frames(3)
	var size: Vector2 = map()._marks.size
	var inside := func(p: Vector2) -> bool: return p.x >= 0 and p.y >= 0 and p.x <= size.x and p.y <= size.y
	var town: Vector2 = map()._town.size
	var snowr: Vector2 = map()._snow_rect.size
	print("  info map area %s, town picture %s, snow picture %s, pins drawn on a %d square" % [size, town, snowr, int(SnowMap.MAP_UNITS)])
	bot.check(absf(town.x - town.y) < 1.0 and absf(snowr.x - snowr.y) < 1.0,
		"the map picture is square, as the pins assume (town %s, snow %s)" % [town, snowr])
	var f: Vector2 = map()._to_map01(bot.player().global_position)
	var pin_y: float = map()._to_screen(bot.player().global_position).y
	var pic_y: float = f.y * snowr.y
	bot.check(absf(pin_y - pic_y) < 4.0, "player pin sits on the player's spot in the picture (pin y %.0f, picture y %.0f)" % [pin_y, pic_y])
	var spawn: Vector2 = map()._to_screen(bot.player().global_position)
	bot.check(inside.call(spawn), "player pin at the spawn is on the map (%s of %s)" % [spawn, size])
	for n in ["ConveyorStart", "ShopCounter", "WorkshopDoor", "IntakeHatch"]:
		var p: Vector2 = map()._to_screen(marker(n))
		print("  info %s -> map %s (on map: %s)" % [n, p, inside.call(p)])
	# the arrow: yaw 0 looks along -Z, which is up on the map
	print("  info player yaw %.2f, map arrow rot %.2f" % [bot.player().yaw, -bot.player().yaw])
	await bot.tap(KEY_M)


## Map % and HUD clock % read the same number.
func _percent_agrees() -> void:
	main.finale.enabled = true
	main.finale.time = 60.0
	var s: SnowField = main.snow
	var r := s.area
	for k in 40:
		s.dig(Vector3(lerpf(r.position.x + 2, r.end.x - 2, float(k) / 40.0), 0, r.get_center().y), 1.0, 2.0)
	await bot.seconds(1.2)
	await bot.tap(KEY_M)
	await bot.seconds(1.1)
	var a: String = map()._percent.text
	var b: String = main.hud._clock_pct.text
	bot.check(a == b, "map %% (%s) == HUD clock %% (%s)" % [a, b])
	await bot.tap(KEY_M)
	main.finale.enabled = false


## After the session is over M must do nothing (it opened the map for a frame and played the sound twice).
func _m_after_finale() -> void:
	main.finale.done = true
	await bot.frames(2)
	var ev := InputEventAction.new()
	ev.action = "map"
	ev.pressed = true
	var took: bool = main._map_input(ev)
	var opened: bool = map().is_open()
	await bot.frames(2)
	bot.check(not took and not opened, "M after the finale does not open the map (took=%s opened=%s)" % [took, opened])
	main.finale.done = false
	bot.player().controls_enabled = true
	await bot.frames(3)


## The state at the finale on foot, aiming at snow: no "[LMB] Dig" / "[E] ..." prompts may stay on screen.
func _stale_walk_prompts_after_finale() -> void:
	var spot := snow_spot(bot.player().global_position, 0.3)
	await bot.walk_to(spot + (bot.player().global_position - spot).normalized() * 1.6, 0.6, 10.0)
	spot.y = main.snow.depth_at(spot.x, spot.z)
	await bot.look_at_point(spot)
	await bot.frames(3)
	print("  info prompts before the finale: %s" % [texts()])
	main.finale.done = true          # what Finale._end sets; the result screen is not wanted here
	bot.player().controls_enabled = false
	await bot.seconds(0.5)
	var stale := "Dig" in texts() or "Drop snow" in texts() or "Talk" in texts() or "Place bucket" in texts()
	bot.check(not stale, "after the finale no action prompts stay on the HUD (%s)" % [texts()])
	main.finale.done = false
	bot.player().controls_enabled = true
	await bot.frames(3)


## The finale strikes while driving: "[E] Get out", "[W S] Drive", "[A D] Steer" stay on screen, and E does nothing.
func _stale_drive_prompts_after_finale() -> void:
	progress().acorns = Catalog.price("snowplow")
	main._on_purchase_requested("snowplow")
	var m: Machine = main.machines["snowplow"]
	main._enter_machine(m)
	await bot.seconds(1.0)
	bot.check(main.mode == main.Mode.DRIVE, "driving")
	print("  info prompts while driving: %s" % [texts()])
	main.finale.enabled = true
	main.finale._end(true)
	await bot.seconds(0.6)
	var t := texts()
	bot.check(not ("Get out" in t or "Drive" in t or "Steer" in t), "after the finale the drive prompts are gone (%s)" % [t])
	await bot.tap(KEY_E)
	await bot.frames(3)
	print("  info E after the finale while driving: mode %d (2 = DRIVE)" % main.mode)
	await bot.seconds(3.0)
	bot.check(main.result != null and paused, "result screen came")
