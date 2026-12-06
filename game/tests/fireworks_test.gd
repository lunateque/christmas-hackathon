extends "res://game/tests/play_test.gd"
## The firework pranks, headless:
##   godot --headless --fixed-fps 60 -s res://game/tests/fireworks_test.gd
## Buying rockets and earmuffs, throwing with G, a rocket at your own feet dazes you (no walking, no digging,
## the Space prompt), tapping Space shortens the daze, no daze again right after one, earmuffs soak up a bang,
## a far burst does nothing, and a rocket knocks out the Mouse King's thieves.


func _run() -> void:
	while not main.ready_done:
		await process_frame
	await bot.frames(10)
	for step in [_buy, _throw, _daze, _mash, _immune_then_muffs, _far_burst, _thieves]:
		print("\n== ", step.get_method())
		await step.call()
	print("\nchecks: %d, failures: %d" % [bot.checks, bot.failures.size()])
	for f in bot.failures:
		print("FAILED: ", f)
	await Audio.shutdown()
	quit(1 if bot.failures.size() > 0 else 0)


func fw():  # untyped: the class needs the Net autoload, which a -s script compiles before
	return main.fireworks


func _wait_calm(timeout := 12.0) -> void:
	var end: float = bot.game_time() + timeout
	while (fw().dazed() or fw().immune_t > 0.0 or fw().cooling() or not fw()._rockets.is_empty()) and bot.game_time() < end:
		await bot.frames(1)


func _wait_burst(timeout := 3.0) -> void:
	var end: float = bot.game_time() + timeout
	while not fw()._rockets.is_empty() and bot.game_time() < end:
		await bot.frames(1)


func _buy() -> void:
	var p := progress()
	p.add_acorns(5000)
	var before := p.acorns
	main._on_purchase_requested("firecracker")
	bot.check(p.count("firecracker") == 1 and p.acorns == before - Catalog.price("firecracker"),
		"a rocket costs %d acorns and goes into the pocket" % Catalog.price("firecracker"))
	bot.check(not p.has("firecracker"), "a rocket is not 'owned': it can be bought again")
	for i in 10:
		main._on_purchase_requested("firecracker")
	bot.check(p.count("firecracker") == 5, "the pocket holds at most 5 rockets (%d)" % p.count("firecracker"))
	var items := Catalog.shop_items(p.stock)
	var pocket := ""
	for it in items:
		if it["id"] == "firecracker":
			for s in it["stats"]:
				if s["label"] == "In your pocket":
					pocket = s["value"]
	bot.check(pocket == "5 / 5", "the shop shows how many are in the pocket (%s)" % pocket)
	await bot.frames(2)
	bot.check("Firework x5" in bot.prompt_texts(), "the HUD offers G: %s" % [bot.prompt_texts()])


func _throw() -> void:
	var pl := bot.player()
	await bot.look_flat(pl.global_position + pl.flat_forward() * 20.0 + Vector3.UP * 3.0)
	await bot.look_at_point(main.cam.global_position + pl.flat_forward() * 10.0 + Vector3.UP * 2.0)
	var n0 := progress().count("firecracker")
	var bangs0 := int(Audio.counts.get("fw_bang", 0))
	await bot.tap(KEY_G)
	bot.check(progress().count("firecracker") == n0 - 1, "G throws one rocket")
	bot.check(fw()._rockets.size() == 1, "the rocket is in the air")
	await bot.tap(KEY_G)
	bot.check(progress().count("firecracker") == n0 - 1, "no second throw during the cooldown")
	var end: float = bot.game_time() + 3.0
	while not fw()._rockets.is_empty() and bot.game_time() < end:
		await bot.frames(1)
	bot.check(fw()._rockets.is_empty(), "the rocket bursts within its fuse")
	bot.check(int(Audio.counts.get("fw_bang", 0)) > bangs0, "with a bang")
	bot.check(not fw().dazed(), "a rocket thrown far away does not daze the thrower")


func _daze() -> void:
	await _wait_calm()
	var pl := bot.player()
	# straight down at the snow in front of the boots
	await bot.look_at_point(pl.global_position + pl.flat_forward() * 0.8)
	var at0 := pl.global_position
	await bot.tap(KEY_G)
	var end: float = bot.game_time() + 2.0
	while not fw().dazed() and bot.game_time() < end:
		await bot.frames(1)
	bot.check(fw().dazed(), "a rocket at your own feet dazes you")
	bot.check(pl.stunned, "the player is stunned")
	await bot.frames(2)
	bot.check("Shake it off!" in bot.prompt_texts(), "the HUD says to tap Space: %s" % [bot.prompt_texts()])
	bot.check(main.state_for_net().get("z", false), "the other players are told (stars over the head)")
	await bot.seconds(0.6)
	var mid := pl.global_position
	bot.check(bot.xz_dist(mid, at0) > 0.3, "the bang throws you back (%.2f m)" % bot.xz_dist(mid, at0))
	var bucket0 := progress().bucket
	bot.mouse(MOUSE_BUTTON_LEFT, true)
	bot.key(KEY_W, true)
	await bot.seconds(0.8)
	bot.key(KEY_W, false)
	bot.mouse(MOUSE_BUTTON_LEFT, false)
	bot.check(bot.xz_dist(pl.global_position, mid) < 0.6, "no walking while dazed (%.2f m)" % bot.xz_dist(pl.global_position, mid))
	bot.check(progress().bucket == bucket0, "no digging while dazed")
	var end2: float = bot.game_time() + 4.0
	while fw().dazed() and bot.game_time() < end2:
		await bot.frames(1)
	bot.check(not fw().dazed() and not pl.stunned, "the daze wears off")
	bot.check(fw().immune_t > 0.0, "and leaves a few seconds of no-daze")


func _mash() -> void:
	await _wait_calm()
	var pl := bot.player()
	await bot.look_at_point(pl.global_position + pl.flat_forward() * 0.8)
	await bot.tap(KEY_G)
	var end: float = bot.game_time() + 2.0
	while not fw().dazed() and bot.game_time() < end:
		await bot.frames(1)
	var t0_ := bot.game_time()
	while fw().dazed() and bot.game_time() < t0_ + 5.0:
		await bot.tap(KEY_SPACE)
		await bot.frames(4)
	var took := bot.game_time() - t0_
	bot.check(took < float(Catalog.FIREWORK["stun"]) * 0.7,
		"tapping Space shakes it off sooner (%.2f s of %.1f)" % [took, Catalog.FIREWORK["stun"]])


func _immune_then_muffs() -> void:
	# right after a daze a second bang does nothing
	var pl := bot.player()
	var me := pl.global_position + Vector3.UP
	fw().launch(77, me + Vector3.UP * 0.3, Vector3.DOWN * 3.0)
	await _wait_burst()
	bot.check(not fw().dazed(), "no daze again right after one (no stun lock)")
	await _wait_calm()
	main._on_purchase_requested("earmuffs")
	bot.check(progress().count("earmuffs") == 1, "earmuffs bought")
	var ring0 := int(Audio.counts.get("fw_ring", 0))
	fw().launch(77, pl.global_position + Vector3.UP * 1.3, Vector3.DOWN * 3.0)
	await _wait_burst()
	bot.check(not fw().dazed(), "the earmuffs soak up the bang")
	bot.check(progress().count("earmuffs") == 0, "and are used up")
	bot.check(int(Audio.counts.get("fw_ring", 0)) == ring0, "no ringing in the ears")
	await _wait_calm()
	fw().launch(77, pl.global_position + Vector3.UP * 1.3, Vector3.DOWN * 3.0)
	await _wait_burst()
	bot.check(fw().dazed(), "without earmuffs another player's rocket dazes you")
	await _wait_calm()


func _far_burst() -> void:
	var pl := bot.player()
	fw().launch(77, pl.global_position + pl.flat_forward() * 12.0 + Vector3.UP * 1.0, Vector3.DOWN * 3.0)
	await _wait_burst()
	bot.check(fw()._rockets.is_empty(), "a far rocket bursts")
	bot.check(not fw().dazed(), "a burst %.0f m away does not daze" % 12.0)


func _thieves() -> void:
	await _wait_calm()
	var ev: Events = main.events
	ev.start("thieves")
	await bot.frames(5)
	var m: MouseThief = ev.thieves[0]
	var n0 := ev.thieves.size()
	var acorns0 := progress().acorns
	fw().launch(fw()._me(), m.global_position + Vector3.UP * 0.5, Vector3.DOWN * 4.0)
	await _wait_burst()
	bot.check(ev.thieves.size() < n0, "a rocket knocks out the thieves near it (%d -> %d)" % [n0, ev.thieves.size()])
	bot.check(progress().acorns > acorns0, "with the bonus acorns")
