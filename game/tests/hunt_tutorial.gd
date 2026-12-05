extends "res://game/tests/play_test.gd"
## Bug hunt: first-steps notes and machine notes out of order. Headless:
##   godot --headless --fixed-fps 60 -s res://game/tests/hunt_tutorial.gd
## A failed check = a confirmed bug (the check states the expected, correct behaviour).

const TEST_SAVE := "user://hunt_tutorial.cfg"


func _run() -> void:
	while not main.ready_done:
		await process_frame
	Tutorial.save_path = TEST_SAVE
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	main.tips_enabled = true
	await bot.frames(10)
	var steps := [_h_belt_skipped, _h_map_mid_step, _h_slide_killed, _h_clock_frozen, _h_drive_overlap,
			_h_online_clock, _h_machine_tips_lost, _h_win_under_note]
	var only := OS.get_cmdline_user_args().find("--only")
	if only >= 0:
		steps = steps.filter(func(c): return c.get_method() == OS.get_cmdline_user_args()[only + 1])
	for step in steps:
		print("\n== ", step.get_method())
		await step.call()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	print("\nchecks: %d, failures: %d" % [bot.checks, bot.failures.size()])
	for f in bot.failures:
		print("FAILED: ", f)
	await Audio.shutdown()
	quit(1 if bot.failures.size() > 0 else 0)


func card() -> TutorialCard:
	return main.hud.tutorial_card()


func tut() -> Tutorial:
	return main.tutorial


func teleport(p: Vector3) -> void:
	var pl: Player = main.player
	pl.global_position = p
	pl.velocity = Vector3.ZERO
	await bot.frames(2)


func reset_tut(step: int) -> void:
	tut().active = false
	await bot.seconds(2.0)     # any pending stamp coroutine returns
	tut().start(0.0)
	tut().step = step as Tutorial.Step
	await bot.seconds(0.8)


# H1: the bucket goes on the belt while note 2 ("carry") is still stamping -> note 3 never shows, back to "fill"
func _h_belt_skipped() -> void:
	var door := marker("WorkshopDoor")
	var belt := marker("ConveyorStart")
	print("door->belt %.1f m (walk %.2f s at %.1f m/s)" % [bot.xz_dist(door, belt), bot.xz_dist(door, belt) / Player.SPEED, Player.SPEED])
	progress().bucket = float(progress().bucket_capacity())
	await reset_tut(Tutorial.Step.CARRY)
	await teleport(belt + (door - belt).normalized() * 1.5 + Vector3.UP * 0.2)
	bot.check(main.world.is_inside(main.player.global_position), "H1 setup: player stands inside by the belt")
	await bot.seconds(0.3)       # note 2 is being stamped now
	print("H1 step=%d completing=%s" % [tut().step, tut()._completing])
	main._place_bucket()         # what E at the belt does
	await bot.seconds(2.5)
	bot.check(tut().step != Tutorial.Step.DIG, "H1 bucket placed during note 2's stamp still counts (step=%d, title '%s')" % [tut().step, card()._title.text])


# H2: the map opened while a note is stamping -> the next note slides in over the open map
func _h_map_mid_step() -> void:
	await teleport(marker("PlayerSpawn") + Vector3.UP * 0.3)
	progress().bucket = 0.0
	await reset_tut(Tutorial.Step.DIG)
	progress().bucket = float(progress().bucket_capacity())
	await bot.frames(2)
	await bot.tap(KEY_M)
	await bot.seconds(0.2)
	var map_open: bool = main.snow_map.is_open()
	await bot.seconds(2.0)
	print("H2 map_open=%s step=%d card.visible=%s card.modulate.a=%.2f" % [map_open, tut().step, card().visible, card().modulate.a])
	bot.check(not (map_open and main.snow_map.is_open() and card().visible and card().modulate.a > 0.5),
		"H2 the next note stays hidden while the map is open")
	if main.snow_map.is_open():
		await bot.tap(KEY_M)
	await bot.seconds(0.3)


# H3: a step that is already done when its note slides in: complete() kills the slide, the note is off screen
func _h_slide_killed() -> void:
	progress().bucket = float(progress().bucket_capacity())
	tut().active = false
	await bot.seconds(2.0)
	card().visible = false
	tut().start(0.0)
	await bot.frames(3)
	var x: float = card()._card.position.x
	print("H3 completing=%s card x=%.0f" % [tut()._completing, x])
	bot.check(x > -100.0, "H3 the note is on screen while its done-seal is stamped (x=%.0f)" % x)
	await bot.seconds(2.0)


# H4: the session clock stands still for the whole tutorial, even while the player just plays (skips T)
func _h_clock_frozen() -> void:
	main.finale.enabled = true
	await reset_tut(Tutorial.Step.CLOCK)
	var t0_: float = main.finale.time
	var acorns0 := progress().acorns
	main._feed(30.0)       # the player keeps delivering snow meanwhile
	await bot.seconds(5.0)
	print("H4 clock %.2f -> %.2f, acorns %d -> %d, counting=%s" % [t0_, main.finale.time, acorns0, progress().acorns, main.finale.counting()])
	bot.check(main.finale.time > t0_ + 1.0 or progress().acorns == acorns0,
		"H4 the clock runs while the player earns acorns with the 'look at the clock' note ignored")


# H5: driving a machine while a first-steps note is up: objective and note both drawn top-left
func _h_drive_overlap() -> void:
	progress().acorns = Catalog.price("snowplow")
	main._on_purchase_requested("snowplow")
	await bot.seconds(0.5)
	print("H5 machine_tips.active=%s (tutorial active=%s step=%d)" % [main.machine_tips.active, tut().active, tut().step])
	var m: Machine = main.machines.get("snowplow")
	main._enter_machine(m)
	await bot.seconds(1.0)
	var obj: bool = main.hud._obj_box.visible
	var a: Rect2 = main.hud._obj_box.get_rect()
	var b: Rect2 = card().card_rect()
	print("H5 obj visible=%s rect=%s card visible=%s rect=%s" % [obj, a, card().visible, b])
	bot.check(not (obj and card().visible and a.intersects(b)), "H5 objective and note do not overlap while driving")
	main._exit_machine()
	await bot.seconds(1.0)


# H6: online T never turns the camera, so "Look at the clock tower" can never close
func _h_online_clock() -> void:
	tut().step = Tutorial.Step.CLOCK
	root.get_node("Net").online = true
	bot.key(KEY_T, true)
	await bot.seconds(2.0)
	var blend: float = main.clock_blend
	bot.key(KEY_T, false)
	await bot.seconds(1.5)
	root.get_node("Net").online = false
	print("H6 online: can_look=%s clock_blend=%.2f step=%d" % [main.can_look_at_clock(), blend, tut().step])
	bot.check(tut().step != Tutorial.Step.CLOCK, "H6 the clock note can be closed in an online game")


# H7: the first machine bought while the first steps run never gets its notes
func _h_machine_tips_lost() -> void:
	tut().step = Tutorial.Step.CLOCK
	await bot.seconds(0.5)
	bot.key(KEY_T, true)
	await bot.seconds(1.5)
	bot.key(KEY_T, false)
	await bot.seconds(2.0)
	print("H7 step after T: %d" % tut().step)
	progress().acorns = Catalog.price("sled")
	main._on_purchase_requested("sled")
	await bot.seconds(4.0)
	print("H7 tutorial active=%s, machine owned=%s, machine_tips active=%s seen=%s" % [tut().active,
		main.machines.has("snowplow"), main.machine_tips.active, MachineTips.seen()])
	bot.check(main.machine_tips.active or MachineTips.seen(), "H7 the snowplow bought during the first steps still gets its notes")


# H8: the win arrives with a first-steps note up: the forced clock camera closes note 4 behind the result
func _h_win_under_note() -> void:
	await reset_tut(Tutorial.Step.CLOCK)
	main.finale.enabled = true
	main.finale._end(true)
	await create_timer(4.5, true).timeout     # the result screen pauses the tree: wait on a process-always timer
	print("H8 after win: tutorial active=%s step=%d card visible=%s result=%s paused=%s" % [tut().active, tut().step,
		card().visible, main.result != null, paused])
	bot.check(tut().step == Tutorial.Step.CLOCK, "H8 the note does not advance on its own after the session ended")
	paused = false
