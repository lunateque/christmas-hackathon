extends "res://game/tests/play_test.gd"
## The notes for the first machine: get in, fill the hopper, unload at the hatch. Plus the map with the machine pin.
##   godot --headless --fixed-fps 60 -s res://game/tests/machine_tips_test.gd   (with a window: -- --shots <dir>)

const TEST_SAVE := "user://tutorial_test.cfg"


func _run() -> void:
	while not main.ready_done:
		await process_frame
	Tutorial.save_path = TEST_SAVE
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	main.tips_enabled = true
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
	while main.machine_tips.step != step and bot.game_time() < end:
		await bot.frames(1)
	await bot.seconds(0.7)
	return main.machine_tips.step == step


func _steps() -> void:
	var tips: MachineTips = main.machine_tips
	progress().acorns = Catalog.price("snowplow")
	main._on_purchase_requested("snowplow")
	await bot.seconds(1.0)
	var m: Machine = main.machines["snowplow"]
	bot.check(tips.active and card().visible, "buying the first machine brings up its notes")
	bot.check(card()._head.text == "NEW MACHINE", "the note says NEW MACHINE (%s)" % card()._head.text)
	bot.check(tips.marker() != null, "the marker shows where the machine is parked")
	await bot.look_flat(m.global_position)
	await bot.shot("tips_1_get_in")

	await bot.tap(KEY_M)
	await bot.seconds(0.6)
	await bot.shot("tips_map_machine")
	await bot.tap(KEY_M)
	await bot.seconds(0.3)

	await bot.walk_to(m.global_position, main.MACHINE_RANGE - 0.8, 25.0)
	await bot.frames(2)
	await bot.tap(KEY_E)
	bot.check(await wait_step(MachineTips.Step.FILL), "getting in closes note 1")
	await bot.shot("tips_2_fill")
	var end: float = bot.game_time() + 60.0
	while not m.is_full() and bot.game_time() < end:
		var spot := snow_spot(m.global_position - m.global_basis.z * 3.0, 0.3, 3.5, m.global_position)
		await drive_to(m, spot, 1.0, 6.0)
	bot.check(await wait_step(MachineTips.Step.UNLOAD, 6.0), "a full hopper closes note 2 (%.0f/%.0f)" % [m.hopper, m.capacity()])
	bot.check(tips.marker() != null, "note 3 points at the hatch")
	await drive_to(m, marker("MachineParking"), 2.0, 45.0)
	await drive_to(m, marker("IntakeHatch"), main.HATCH_RANGE - 0.6, 45.0)
	await bot.shot("tips_3_unload")
	var before := progress().acorns
	await bot.tap(KEY_E)
	await bot.frames(3)
	bot.check(progress().acorns > before, "unloading pays acorns")
	await bot.seconds(3.0)
	bot.check(not tips.active and not card().visible, "the notes go away after unloading")
	bot.check(MachineTips.seen(), "the machine notes are remembered")
