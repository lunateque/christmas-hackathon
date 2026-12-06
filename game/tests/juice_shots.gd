extends "res://game/tests/play_test.gd"
## Frames of the action feedback: a dig with its powder and +N, acorns flying to the counter, a mouse hit flash.
##   godot --resolution 1280x720 --fixed-fps 60 -s res://game/tests/juice_shots.gd -- --shots <dir>


func _run() -> void:
	while not main.ready_done:
		await process_frame
	await bot.frames(10)
	var spot := snow_spot(bot.player().global_position)
	var dir: Vector3 = spot - bot.player().global_position
	dir.y = 0
	await bot.walk_to(spot - dir.normalized() * 1.5, 0.5, 12.0)
	await bot.look_at_point(spot)
	bot.mouse(MOUSE_BUTTON_LEFT, true)
	await bot.seconds(0.45)
	for i in 4:
		await _grab("dig_%d" % i)
		await bot.seconds(0.08)
	bot.mouse(MOUSE_BUTTON_LEFT, false)
	await dig_until_full()
	await go_inside()
	var belt := marker("ConveyorStart")
	await bot.walk_to(belt, main.BELT_RANGE - 0.7, 10.0)
	await bot.look_at_point(belt)
	await bot.frames(3)
	var before := progress().acorns
	await bot.tap(KEY_E)
	var end: float = bot.game_time() + 8.0
	while progress().acorns == before and bot.game_time() < end:
		await bot.frames(1)
	for i in 5:
		await _grab("pay_%d" % i)
		await bot.seconds(0.12)
	await go_outside()
	var p: Vector3 = bot.player().global_position
	var m := MouseThief.new()
	main.world.add_child(m)
	var at := p + bot.player().flat_forward() * 2.5
	at.y = main.snow.depth_at(at.x, at.z) + 0.2
	m.global_position = at
	m.home = at
	m.loot_acorns = 60
	main.events.thieves.append(m)
	await bot.look_at_point(at + Vector3.UP * 0.4)
	await bot.frames(5)
	main.events.knock_out(m)
	await _grab("mouse_hit_0")
	for i in 3:
		await bot.seconds(0.12)
		await _grab("mouse_hit_%d" % (i + 1))
	await Audio.shutdown()
	quit(0)


func _grab(file_name: String) -> void:
	if bot.shots_dir == "":
		return
	await process_frame
	RenderingServer.force_draw(false, 0.0)
	get_root().get_viewport().get_texture().get_image().save_png(bot.shots_dir.path_join(file_name + ".png"))
	print("  shot ", file_name)
