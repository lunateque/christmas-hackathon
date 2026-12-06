extends "res://game/tests/play_test.gd"
## Plays the economy from zero to the steam bulldozer, buying each upgrade as soon as it is affordable:
##   godot --headless --fixed-fps 60 -s res://game/tests/economy_test.gd
## Prints the game time of every purchase. The bot plays without hesitation; a person is ~1.5-2x slower.

const ORDER := ["scraper", "bucket_1", "sled", "bucket_2", "snowplow", "bulldozer"]

var _log := []


func _run() -> void:
	while not main.ready_done:
		await process_frame
	await bot.frames(10)
	t0 = bot.game_time()
	var next := 0
	var guard := 0
	if OS.get_cmdline_user_args().has("--rich"):
		progress().acorns = 9000
		for id in ["scraper", "bucket_1", "sled", "bucket_2"]:
			progress().owned[id] = true
		progress().equipped = "scraper"
		next = 4
	while next < ORDER.size() and guard < 400 and bot.game_time() - t0 < 40.0 * 60.0:
		guard += 1
		var id: String = ORDER[next]
		if progress().acorns >= Catalog.price(id):
			await buy(id)
			next += 1
			continue
		if main.machines.has("snowplow"):
			await machine_trip(main.machines["snowplow"])
		else:
			if not await dig_until_full(120.0):
				print("  could not fill the bucket")
			await deliver()
			await go_outside()
	var total: float = (bot.game_time() - t0) / 60.0
	for line in _log:
		print(line)
	bot.check(next == ORDER.size(), "bought everything up to the bulldozer")
	if not OS.get_cmdline_user_args().has("--rich"):
		bot.check(total > 2.5 and total < 6.0, "bulldozer after %.1f min for the bot (~4-5 min for a person)" % total)
	print("\nchecks: %d, failures: %d" % [bot.checks, bot.failures.size()])
	await Audio.shutdown()
	quit(1 if bot.failures.size() > 0 else 0)


func buy(id: String) -> void:
	if main.mode == main.Mode.DRIVE:
		await bot.tap(KEY_E)
		await bot.seconds(0.5)
	if not main.world.is_inside(bot.player().global_position):
		if bot.player().global_position.x > 6.5 and bot.player().global_position.z < -12.0:
			await bot.walk_to(Vector3(bot.player().global_position.x, 0.0, -10.5), 0.8, 12.0)
		await go_inside()
	await bot.walk_to(marker("ShopCounter"), 0.5, 15.0)
	await bot.tap(KEY_E)
	await bot.seconds(0.6)
	main.shop.purchase_requested.emit(id)
	await bot.frames(2)
	await bot.shop_key(KEY_ESCAPE)
	await bot.seconds(0.5)
	var line := "  %5.2f min  bought %-9s (%d acorns)" % [(bot.game_time() - t0) / 60.0, id, Catalog.price(id)]
	_log.append(line)
	print(line)
	bot.check(progress().has(id), "bought " + id)
	await go_outside()


func machine_trip(m: Machine) -> void:
	if main.driving != m:
		await bot.walk_to(m.global_position, main.MACHINE_RANGE - 0.8, 40.0)
		await bot.frames(2)
		await bot.tap(KEY_E)
		await bot.seconds(0.5)
	if main.driving != m:
		print("  could not get into ", m.name)
		return
	if not main.snow.in_area(m.global_position.x, m.global_position.z):
		await drive_to(m, marker("MachineParking"), 2.0, 45.0)
	var end: float = bot.game_time() + 60.0
	while not m.is_full() and bot.game_time() < end:
		var spot := snow_spot(m.global_position - m.global_basis.z * 3.0, 0.3, 3.5, m.global_position)
		await drive_to(m, spot, 1.0, 6.0)
	await drive_to(m, marker("MachineParking"), 2.0, 45.0)
	await drive_to(m, marker("IntakeHatch"), main.HATCH_RANGE - 0.6, 45.0)
	await bot.frames(2)
	if "Unload" in bot.prompt_texts():
		await bot.tap(KEY_E)
		await bot.frames(3)
