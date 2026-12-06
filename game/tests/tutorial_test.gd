extends "res://game/tests/play_test.gd"
## Plays the first-steps tutorial through real input, headless:
##   godot --headless --fixed-fps 60 -s res://game/tests/tutorial_test.gd
## With a window and `-- --shots <dir>` it saves a frame of every note.

const TEST_SAVE := "user://tutorial_test.cfg"


func _run() -> void:
	while not main.ready_done:
		await process_frame
	Tutorial.save_path = TEST_SAVE
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	await bot.frames(10)
	await _steps()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	print("\nchecks: %d, failures: %d" % [bot.checks, bot.failures.size()])
	for f in bot.failures:
		print("FAILED: ", f)
	await Audio.shutdown()
	quit(1 if bot.failures.size() > 0 else 0)


func card() -> TutorialCard:
	return main.hud.tutorial_card()


func wait_step(step: int, timeout := 4.0) -> bool:
	var end: float = bot.game_time() + timeout
	while main.tutorial.step != step and bot.game_time() < end:
		await bot.frames(1)
	await bot.seconds(0.7)     # the next note slides in
	return main.tutorial.step == step


func _steps() -> void:
	var tut: Tutorial = main.tutorial
	bot.check(not tut.active, "tests start without the tutorial")
	main.finale.enabled = true     # a real session: the clock stands still under the first three notes
	tut.start(0.3)
	await bot.seconds(1.2)
	bot.check(card().visible and tut.step == Tutorial.Step.DIG, "note 1 is up: fill the bucket")
	bot.check(not main.hud._obj_box.visible, "the objective hides under the note")
	bot.check(card()._title.text == "Fill your bucket", "note 1 title (%s)" % card()._title.text)
	await bot.shot("tutorial_1_dig")

	await dig_until_full()
	bot.check(await wait_step(Tutorial.Step.CARRY), "a full bucket closes note 1")
	bot.check(tut.marker() != null, "note 2 points at the snow melter")
	await bot.look_flat(marker("IntakeHatch") + Vector3(0, 2, 0))
	await bot.shot("tutorial_2_carry")

	var hatch := marker("IntakeHatch")
	await bot.walk_path([marker("MachineParking"), hatch], main.HATCH_RANGE - 1.2)
	bot.check(await wait_step(Tutorial.Step.BELT), "walking to the snow melter closes note 2")
	await bot.look_at_point(hatch + Vector3(-1.2, 1.3, 0.0))
	await bot.frames(3)
	bot.check("Load snow melter" in bot.prompt_texts(), "prompt 'Load snow melter' at IntakeHatch (%s)" % [bot.prompt_texts()])
	await bot.shot("tutorial_3_belt")
	await bot.tap(KEY_E)
	await bot.seconds(0.4)
	await bot.shot("tutorial_3_stamp")
	bot.check(await wait_step(Tutorial.Step.CLOCK), "loading the snow melter closes note 3")
	bot.check(card()._title.text == "Look at the clock tower", "note 4 title (%s)" % card()._title.text)
	bot.check(card()._total == Tutorial.TOTAL and Tutorial.TOTAL == 5, "the strip has five steps")
	var prompts: Array = main.hud._prompts_key.split("\"T\"")
	bot.check(prompts.size() > 1, "the HUD offers [T] Clock")
	await bot.shot("tutorial_4_clock")
	var t_before: float = main.finale.time
	await bot.press_for(KEY_T, 0.3)     # a short tap does not reach the clock
	bot.check(main.tutorial.step == Tutorial.Step.CLOCK, "a short T tap does not close the note")
	await bot.seconds(1.0)
	bot.key(KEY_T, true)
	await bot.seconds(1.2)
	await bot.shot("tutorial_4_clock_view")
	bot.key(KEY_T, false)
	bot.check(await wait_step(Tutorial.Step.BUY), "holding T on the clock closes note 4")
	bot.check(main.finale.time > t_before, "the clock runs from the clock note on (%.1f s)" % (main.finale.time - t_before))
	await bot.seconds(4.0)    # the furnace pays
	bot.check(progress().acorns > 0, "paid for the first bucket (%d)" % progress().acorns)
	bot.check(card()._bar_row.visible, "note 5 counts acorns toward the tool")
	await bot.shot("tutorial_5_earn")

	progress().acorns = Catalog.price("scraper")
	await bot.frames(3)
	bot.check(card()._hint.text == "Talk to Drosselmeyer", "with enough acorns note 5 sends to the shop (%s)" % card()._hint.text)
	await bot.walk_to(marker("MachineParking"), 1.0, 15.0)
	await go_inside()
	await bot.walk_to(marker("ShopCounter"), 0.5, 10.0)
	await bot.look_at_point(marker("ShopCounter") + Vector3.UP * 1.0)
	await bot.shot("tutorial_5_shop")
	await bot.tap(KEY_E)
	await bot.seconds(0.8)
	main.shop.purchase_requested.emit("scraper")
	await bot.frames(3)
	bot.check(tut.step == Tutorial.Step.BUY, "the note waits for the shop to close")
	await bot.shop_key(KEY_ESCAPE)
	await bot.seconds(0.5)
	await bot.shot("tutorial_5_stamp")
	await bot.seconds(3.0)
	bot.check(not tut.active and not card().visible, "the last note goes away")
	bot.check(main.hud._obj_box.visible, "the objective is back")
	bot.check(Tutorial.seen(), "the tutorial is remembered as done")
	await bot.shot("tutorial_done")
