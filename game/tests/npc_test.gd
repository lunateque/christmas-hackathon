extends "res://game/tests/play_test.gd"
## The townsfolk (game/npcs.gd): each one stands in the town, offers "Talk to ..." up close, and E shows its line.
##   godot --headless --fixed-fps 60 -s res://game/tests/npc_test.gd
## With a window and `-- --shots <dir>` it saves a frame of each one (the note up on the first).


func _run() -> void:
	while not main.ready_done:
		await process_frame
	await bot.frames(10)
	var npcs: Npcs = main.npcs
	bot.check(npcs != null and npcs.people.size() == Npcs.PEOPLE.size(), "the townsfolk are in the town")
	for p in npcs.people:
		var r: Node3D = p["root"]
		var fwd := -r.global_basis.z
		var side := r.global_basis.x
		var pair: bool = p["id"] in ["soldier", "mouse_king"]
		# from the front, three quarters; the arguing pair face each other, so from the side
		var stand := r.global_position + (fwd * 0.9 + side * 1.8 if pair else fwd * 2.0 + side * 0.8)
		if p["id"] == "clara":      # she faces the stall lantern: from her side, a step back
			stand = r.global_position - fwd * 0.6 - side * 2.0
		npcs._card.hide_card()
		stand.y = main.snow.depth_at(stand.x, stand.z) + 0.1
		bot.player().place(Transform3D(Basis.looking_at(r.global_position - stand, Vector3.UP), stand))
		await bot.frames(4)
		var aim_at := r.global_position + Vector3.UP * 0.9
		var d: Vector3 = aim_at - main.cam.global_position
		bot.player().yaw = atan2(-d.x, -d.z)
		bot.player().pitch = atan2(d.y, Vector2(d.x, d.z).length())
		await bot.frames(2)
		await bot.look_at_point(aim_at)
		await bot.frames(20)
		bot.check(("Talk to " + str(p["name"])) in bot.prompt_texts(), "%s: Talk prompt (%s)" % [p["name"], bot.prompt_texts()])
		await bot.shot("npc_%s_0" % p["id"])
		if p["id"] == "fairy" and bot.shots_dir != "":     # her wings, from behind and to the side
			for k in 3:
				var eye := r.global_position - fwd * 1.6 + side * 1.4
				bot.player().place(Transform3D(Basis.looking_at(r.global_position - eye, Vector3.UP), eye))
				var aim2: Vector3 = r.global_position + Vector3.UP * 1.2
				var d2: Vector3 = aim2 - main.cam.global_position
				bot.player().yaw = atan2(-d2.x, -d2.z)
				bot.player().pitch = atan2(d2.y, Vector2(d2.x, d2.z).length())
				await bot.frames(4 + k * 5)
				await bot.shot("npc_fairy_back_%d" % k)
			bot.player().place(Transform3D(Basis.looking_at(r.global_position - stand, Vector3.UP), stand))
			await bot.frames(4)
			await bot.look_at_point(aim_at)
		await bot.tap(KEY_E)
		await bot.frames(30)
		var lines: Array = Npcs.LINES[p["id"]]
		bot.check(npcs.talking == p and npcs._card.showing() and npcs._card._line.text == lines[0], "%s says the first line" % p["name"])
		await bot.shot("npc_%s" % p["id"])
		await bot.tap(KEY_E)
		await bot.frames(3)
		bot.check(npcs._card._line.text == lines[1], "%s: E again gives the next line" % p["name"])
		for l in lines:
			bot.check(not ("-" in l or ":" in l or "—" in l), "no dashes or colons: " + l)
	# walking away puts the note down
	var far: Vector3 = main.world.marker("PlayerSpawn").origin
	bot.player().place(Transform3D(Basis.IDENTITY, far + Vector3.UP * 0.5))
	await bot.frames(40)
	bot.check(not npcs._card.showing(), "the note goes away when the player walks off")
	print("\nchecks: %d, failures: %d" % [bot.checks, bot.failures.size()])
	for f in bot.failures:
		print("FAILED: ", f)
	await Audio.shutdown()
	quit(0 if bot.failures.is_empty() else 1)
