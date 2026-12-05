extends "res://game/tests/play_test.gd"
## Shots of the snow effects for a look by eye (no checks): the snowfall, a dig burst just after the throw
## and as the powder hangs, and the blizzard.
##   godot --resolution 1280x720 --fixed-fps 60 -s res://game/tests/fx_shots.gd -- --shots <dir>


func _run() -> void:
	while not main.ready_done:
		await process_frame
	await bot.frames(10)
	var p: Vector3 = bot.player().global_position
	var spot := snow_spot(p, 0.3, 2.5)
	await bot.look_flat(spot)
	await bot.seconds(0.5)
	await bot.shot("fx_snowfall")
	for i in 3:
		var q := spot + Vector3(randf_range(-0.4, 0.4), 0.4, randf_range(-0.2, 0.2))
		main.fx.burst(q, Vector3(0, 1.0, 0.3), 18)
		await bot.seconds(0.12)
	await bot.shot("fx_dig_throw")
	await bot.seconds(0.35)
	await bot.shot("fx_dig_powder")
	main.events.start("blizzard")
	await bot.seconds(Events.BLIZZARD_RAMP + 1.0)
	await bot.shot("fx_blizzard")
	await Audio.shutdown()
	quit(0)
