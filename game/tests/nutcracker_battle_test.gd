extends "res://game/tests/play_test.gd"
## Nutcracker vs Mouse King battle test, headless:
##   godot --headless --fixed-fps 60 -s res://game/tests/nutcracker_battle_test.gd
## With a window and `-- --shots <dir>` it saves frames of the Tree Defense raid and the Mouse King boss battle.


func _run() -> void:
	while not main.ready_done:
		await process_frame
	await bot.frames(10)
	for step in [_tree_raid_and_defense, _mouse_king_boss, _schedule_and_story, _hp_and_defeat]:
		print("\n== ", step.get_method())
		await step.call()
	print("\nchecks: %d, failures: %d" % [bot.checks, bot.failures.size()])
	for f in bot.failures:
		print("FAILED: ", f)
	await Audio.shutdown()
	quit(1 if bot.failures.size() > 0 else 0)


func ev() -> Events:
	return main.events


func _no_dash_colon(txt: String) -> bool:
	return not (":" in txt or "—" in txt or "–" in txt or " - " in txt)


func _toasts() -> Array:
	var out := []
	for c in main.hud._toasts.get_children():
		var ls: Array = (c as Node).find_children("*", "Label", true, false)
		if not ls.is_empty():
			out.append(str((ls[0] as Label).text))
	return out


func _tree_snow_volume() -> float:
	var s: SnowField = main.snow
	var tp := ev().tree_pos()
	var sum := 0.0
	var area := s.cell * s.cell
	for j in s.n:
		for i in s.n:
			var w := s.sample_world(i, j)
			var d := Vector2(w.x - tp.x, w.z - tp.z).length()
			if d >= 3.0 and d <= 7.2:
				sum += s.heights[j * s.n + i] * area
	return sum


func _visible_crowns() -> int:
	var n := 0
	for c in ev().mouse_king._crown_nodes:
		if c.visible:
			n += 1
	return n


func _tree_raid_and_defense() -> void:
	main._capture_mouse(true)
	main.finale.enabled = true
	main.finale.time = 48.0
	var tp := ev().tree_pos()
	# Clear a ring around the tree so snow piling back around it reads unmistakably
	for k in 10:
		var a := TAU * float(k) / 10.0
		main.snow.dig(tp + Vector3(cos(a) * 4.5, 0.0, sin(a) * 4.5), 1.5, 10.0)
	await bot.frames(3)
	var vol_before := _tree_snow_volume()
	var light_base := ev()._tree_light_energy

	# Stand in the square looking toward the Great Christmas Tree
	var view_pos := tp + Vector3(6.8, 0.0, 9.2)
	view_pos.y = main.snow.depth_at(view_pos.x, view_pos.z) + 0.1
	bot.player().place(Transform3D(Basis.IDENTITY, view_pos))
	await bot.look_at_point(tp + Vector3(0.0, 2.6, 0.0))
	await bot.frames(3)

	bot.check(not main.hud.raid_alert_visible(), "raid alert hidden before raid")
	ev().start("tree_raid")
	await bot.frames(4)
	bot.check(ev().thieves.size() == Events.RAID_COUNT, "%d raiders spawn for tree_raid (%d)" % [Events.RAID_COUNT, ev().thieves.size()])
	bot.check(ev().tree_raiders_active(), "raiders are rushing the Great Christmas Tree")
	bot.check(main.hud.raid_alert_visible(), "HUD raid alert is shown")
	var toasts := _toasts()
	bot.check(toasts.any(func(t): return "Mice are raiding the Tree!" in t), "tree raid toast announced (%s)" % [toasts])
	bot.check(toasts.all(func(t): return _no_dash_colon(t)), "raid toasts have no colons or dashes")

	# Wait for raiders to reach the tree, dim its lights, and pile snow around it
	var end := bot.game_time() + 14.0
	while bot.game_time() < end and not ev().tree_under_raid():
		await bot.frames(4)
	bot.check(ev().tree_under_raid(), "raiders reached the Great Christmas Tree")
	await bot.seconds(2.2)
	bot.check(ev().tree_dim > 0.6, "tree lights dim under raid (tree_dim=%.2f)" % ev().tree_dim)
	if ev()._tree_light != null:
		bot.check(ev()._tree_light.light_energy < light_base * 0.7, "TreeLight dimmed (%.2f vs %.2f)" % [ev()._tree_light.light_energy, light_base])
	var vol_after := _tree_snow_volume()
	bot.check(vol_after > vol_before + 0.25, "snow piles back around the Tree (%.2f -> %.2f m3)" % [vol_before, vol_after])
	await bot.look_at_point(tp + Vector3(0.0, 2.8, 0.0))
	await bot.shot("tree_defense_raid")

	# Defend the tree: knock out one raider with a snowball [F], another with the shovel
	var acorns0 := progress().acorns
	var caught0 := ev().mice_caught
	var raiders := ev().thieves.filter(func(m): return m.raider)
	bot.check(raiders.size() >= 2, "at least 2 tree raiders active (%d)" % raiders.size())
	var target1: MouseThief = raiders[0]
	var aim_stand := target1.global_position + Vector3(0.0, 0.0, 4.5)
	aim_stand.y = main.snow.depth_at(aim_stand.x, aim_stand.z) + 0.1
	bot.player().place(Transform3D(Basis.IDENTITY, aim_stand))
	await bot.frames(2)
	await bot.look_at_point(target1.global_position + Vector3.UP * 0.45)
	await bot.tap(KEY_F)
	var wait_sb := bot.game_time() + 2.0
	while bot.game_time() < wait_sb and ev().thieves.has(target1):
		await bot.frames(1)
	bot.check(not ev().thieves.has(target1), "snowball [F] knocks out tree raider")

	# Knock out remaining raiders with shovel swing
	for m: MouseThief in ev().thieves.duplicate():
		if not is_instance_valid(m):
			continue
		var close: Vector3 = m.global_position + Vector3(0.0, 0.0, 1.8)
		close.y = main.snow.depth_at(close.x, close.z) + 0.1
		bot.player().place(Transform3D(Basis.IDENTITY, close))
		await bot.frames(2)
		await bot.look_at_point(m.global_position + Vector3.UP * 0.45)
		var swing_end := bot.game_time() + 3.0
		while bot.game_time() < swing_end and ev().thieves.has(m):
			Input.action_press("dig")
			await bot.frames(3)
			Input.action_release("dig")
			await bot.seconds(0.65)
		bot.check(not ev().thieves.has(m), "shovel knocks out mouse %s" % m.name)

	bot.check(ev().mice_caught >= caught0 + Events.RAID_COUNT, "all raiders knocked out (%d -> %d)" % [caught0, ev().mice_caught])
	bot.check(progress().acorns > acorns0, "defending the Tree awards acorns (%d -> %d)" % [acorns0, progress().acorns])
	await bot.seconds(1.2)
	bot.check(not ev().tree_under_raid(), "tree is no longer under raid")
	bot.check(ev().tree_dim < 0.05, "tree lights restored (tree_dim=%.2f)" % ev().tree_dim)
	bot.check(not main.hud.raid_alert_visible(), "raid alert hides once tree is safe")
	if ev()._tree_light != null:
		bot.check(ev()._tree_light.light_energy >= light_base * 0.95, "TreeLight glow restored (%.2f)" % ev()._tree_light.light_energy)
	bot.player().place(Transform3D(Basis.IDENTITY, view_pos))
	await bot.look_at_point(tp + Vector3(0.0, 2.8, 0.0))
	await bot.shot("tree_defense_restored")
	main.finale.enabled = false


func _mouse_king_boss() -> void:
	main._capture_mouse(true)
	ev().fired.append("blizzard")
	main.finale.enabled = true
	main.finale.time = 180.0
	bot.check(not ev().boss_active() and not main.hud.boss_visible(), "boss bar hidden before Mouse King arrives")

	ev().start("mouse_king")
	await bot.frames(5)
	var mk := ev().mouse_king
	bot.check(ev().boss_active(), "Mouse King boss spawns and is active")
	bot.check(mk.visible and ev().boss_crowns() == MouseKing.MAX_CROWNS, "Mouse King starts with %d golden crowns (%d)" % [MouseKing.MAX_CROWNS, ev().boss_crowns()])
	bot.check(_visible_crowns() == MouseKing.MAX_CROWNS, "all %d 3D crowns visible on Mouse King" % MouseKing.MAX_CROWNS)
	bot.check(mk.find_child("RoyalCape", true, false) != null, "Mouse King wears his royal crimson cape")
	bot.check(main.hud.boss_visible(), "HUD boss bar appears ONLY while Mouse King is active")
	var toasts := _toasts()
	bot.check(toasts.any(func(t): return "Mouse King" in t), "Mouse King entrance announced (%s)" % [toasts])
	bot.check(toasts.all(func(t): return _no_dash_colon(t)), "boss entrance toasts have no colons or dashes")

	# Move Mouse King into the open square right in front of the Great Christmas Tree, facing the player
	var tp := ev().tree_pos()
	var battle_spot := tp + Vector3(4.2, 0.0, 2.4)
	battle_spot.y = main.snow.depth_at(battle_spot.x, battle_spot.z) + 0.1
	var cam_spot := battle_spot + Vector3(3.4, 0.0, 4.2)
	cam_spot.y = main.snow.depth_at(cam_spot.x, cam_spot.z) + 0.1
	mk.global_position = battle_spot
	mk.state = MouseKing.State.BESIEGE_TREE
	mk.reached_tree = true
	mk.target = cam_spot
	mk.rotation.y = atan2(-(cam_spot.x - battle_spot.x), -(cam_spot.z - battle_spot.z))
	bot.player().place(Transform3D(Basis.IDENTITY, cam_spot))
	await bot.frames(6)
	await bot.look_at_point(mk.global_position + Vector3.UP * 1.45)
	await bot.frames(4)
	await bot.shot("mouse_king_boss")
	# Side-three-quarters angle to verify his royal crimson cape silhouette as well
	var side_spot := battle_spot + Vector3(4.6, 0.0, -1.6)
	side_spot.y = main.snow.depth_at(side_spot.x, side_spot.z) + 0.1
	bot.player().place(Transform3D(Basis.IDENTITY, side_spot))
	await bot.frames(4)
	await bot.look_at_point(mk.global_position + Vector3.UP * 1.35)
	await bot.frames(2)
	await bot.shot("mouse_king_side")
	bot.player().place(Transform3D(Basis.IDENTITY, cam_spot))
	await bot.frames(3)

	# Hit 1: Snowball [F]
	var acorns0 := progress().acorns
	await bot.look_at_point(mk.global_position + Vector3.UP * 1.35)
	await bot.tap(KEY_F)
	var end := bot.game_time() + 2.5
	while bot.game_time() < end and ev().boss_crowns() == 5:
		await bot.frames(1)
	bot.check(ev().boss_crowns() == 4, "Hit 1 (snowball [F]) knocks off a golden crown (crowns=%d)" % ev().boss_crowns())
	bot.check(_visible_crowns() == 4, "4 visible 3D crowns left on Mouse King (%d)" % _visible_crowns())
	bot.check(progress().acorns == acorns0 + Events.BOSS_HIT_ACORNS, "Hit 1 awards %d bonus acorns" % Events.BOSS_HIT_ACORNS)
	await bot.frames(6)
	await bot.shot("mouse_king_hit")

	# Hit 2: Shovel swing
	await bot.seconds(0.6)
	var melee_spot := mk.global_position + Vector3(0.0, 0.0, 2.3)
	melee_spot.y = main.snow.depth_at(melee_spot.x, melee_spot.z) + 0.1
	bot.player().place(Transform3D(Basis.IDENTITY, melee_spot))
	await bot.frames(2)
	await bot.look_at_point(mk.global_position + Vector3.UP * 1.2)
	Input.action_press("dig")
	await bot.frames(3)
	Input.action_release("dig")
	end = bot.game_time() + 1.5
	while bot.game_time() < end and ev().boss_crowns() == 4:
		await bot.frames(1)
	bot.check(ev().boss_crowns() == 3, "Hit 2 (shovel) knocks off crown 2 (crowns=%d)" % ev().boss_crowns())

	# Hit 3: Scraper swing
	await bot.seconds(0.6)
	progress().owned["scraper"] = true
	progress().equip("scraper")
	await bot.seconds(0.45)
	melee_spot = mk.global_position + Vector3(0.0, 0.0, 2.3)
	melee_spot.y = main.snow.depth_at(melee_spot.x, melee_spot.z) + 0.1
	bot.player().place(Transform3D(Basis.IDENTITY, melee_spot))
	await bot.frames(2)
	await bot.look_at_point(mk.global_position + Vector3.UP * 1.2)
	Input.action_press("dig")
	await bot.frames(3)
	Input.action_release("dig")
	end = bot.game_time() + 1.5
	while bot.game_time() < end and ev().boss_crowns() == 3:
		await bot.frames(1)
	bot.check(ev().boss_crowns() == 2, "Hit 3 (scraper) knocks off crown 3 (crowns=%d)" % ev().boss_crowns())

	# Hit 4: Firework [G] (step back outside blast radius so the player stays steady)
	await bot.seconds(0.6)
	var safe_spot := mk.global_position + Vector3(0.0, 0.0, 6.2)
	safe_spot.y = main.snow.depth_at(safe_spot.x, safe_spot.z) + 0.1
	bot.player().place(Transform3D(Basis.IDENTITY, safe_spot))
	await bot.frames(2)
	main.fireworks.launch(main.fireworks._me(), mk.global_position + Vector3(0.0, 1.8, 0.0), Vector3.DOWN * 5.0)
	end = bot.game_time() + 2.0
	while bot.game_time() < end and ev().boss_crowns() == 2:
		await bot.frames(1)
	bot.check(ev().boss_crowns() == 1, "Hit 4 (firework) knocks off crown 4 (crowns=%d)" % ev().boss_crowns())
	bot.check(_visible_crowns() == 1, "only the central golden crown remains (%d)" % _visible_crowns())

	# Hit 5 (defeating blow): Snowplow vehicle ram!
	await bot.seconds(0.6)
	progress().acorns += Catalog.price("snowplow")
	main._on_purchase_requested("snowplow")
	var plow: Machine = main.machines["snowplow"]
	var plow_pos := mk.global_position + Vector3(0.0, 0.0, 4.5)
	plow_pos.y = main.snow.depth_at(plow_pos.x, plow_pos.z) + 0.1
	plow.global_position = plow_pos
	plow.global_rotation = Vector3.ZERO
	main._enter_machine(plow)
	var bells_before: int = Audio.counts.get("bells_win", 0)
	var acorns_before_defeat := progress().acorns
	bot.key(KEY_W, true)
	end = bot.game_time() + 4.0
	while bot.game_time() < end and ev().boss_active():
		await bot.frames(1)
	bot.key(KEY_W, false)
	main._exit_machine()
	await bot.frames(4)

	bot.check(ev().boss_crowns() == 0, "Hit 5 (vehicle) knocks off the final crown (crowns=%d)" % ev().boss_crowns())
	bot.check(not ev().boss_active() and ev().boss_defeated, "Mouse King is defeated after 5 hits")
	bot.check(mk.is_retreating() or mk.state == MouseKing.State.GONE, "Mouse King retreats in defeat")
	bot.check(not main.hud.boss_visible(), "HUD boss bar hides after Mouse King is defeated")
	bot.check(Audio.counts.get("bells_win", 0) > bells_before, "celebratory bells ring on defeat")
	bot.check(progress().acorns >= acorns_before_defeat + Events.BOSS_DEFEAT_ACORNS,
		"defeat awards acorn burst (+%d)" % (progress().acorns - acorns_before_defeat))
	var win_toasts := _toasts()
	var victory_toasts := win_toasts.filter(func(t): return "defeated" in t)
	bot.check(not victory_toasts.is_empty(), "victory notification shown (%s)" % [win_toasts])
	bot.check(victory_toasts.all(func(t): return _no_dash_colon(t)), "victory toast has no dashes or colons")
	await bot.shot("mouse_king_defeated")

	# Wait for him to retreat and park cleanly
	end = bot.game_time() + 8.0
	while bot.game_time() < end and mk.state != MouseKing.State.GONE:
		await bot.frames(4)
	bot.check(mk.state == MouseKing.State.GONE and not mk.visible, "Mouse King completes retreat and leaves the square")
	main.finale.enabled = false


func _schedule_and_story() -> void:
	# Verify schedule compatibility with events_test and early raid / boss timings
	bot.check(Events.SCHEDULE[0]["id"] == "blizzard", "SCHEDULE[0] stays blizzard for events_test")
	bot.check(Events.SCHEDULE[1]["id"] == "avalanche", "SCHEDULE[1] stays avalanche for events_test")
	var raid_at := -1.0
	var boss_at := -1.0
	for e in Events.SCHEDULE:
		if e["id"] == "tree_raid":
			raid_at = float(e["at"])
		elif e["id"] == "mouse_king":
			boss_at = float(e["at"])
	bot.check(Finale.phase_of(raid_at) == "evening", "the tree raid comes in the evening (%.0f s into the day)" % raid_at)
	bot.check(Finale.phase_of(boss_at) == "night", "the Mouse King comes at night (%.0f s into the day)" % boss_at)

	# Trigger both via session clock
	ev().fired.clear()
	main.finale.enabled = true
	main._capture_mouse(true)
	main.finale.time = raid_at - 0.5
	await bot.seconds(1.2)
	bot.check(ev().fired.has("tree_raid"), "tree_raid triggers on the session clock at %.0f s" % raid_at)
	for m in ev().thieves.duplicate():
		ev()._remove(m)
	main.finale.time = boss_at - 0.5
	await bot.seconds(1.2)
	bot.check(ev().fired.has("mouse_king"), "mouse_king triggers on the session clock at %.0f s" % boss_at)
	ev().mouse_king.park()
	main.finale.enabled = false

	# Verify Nutcracker story framing and EN/RU/KK translations
	var joined_intro := " ".join(Intro.LINES)
	bot.check("Mouse King" in joined_intro and "Great Christmas Tree" in joined_intro, "Intro frames Mouse King vs Great Christmas Tree")
	bot.check(not ("—" in joined_intro or "–" in joined_intro or "“" in joined_intro or "”" in joined_intro), "Intro has no em-dashes or curly quotes")
	for lang in ["en", "ru", "kk"]:
		TranslationServer.set_locale(lang)
		var alert := TranslationServer.translate("Mice are raiding the Tree!")
		bot.check(alert != "" and (lang == "en" or alert != "Mice are raiding the Tree!"), "%s tree raid alert translated (%s)" % [lang, alert])
	TranslationServer.set_locale("en")


func _hp_and_defeat() -> void:
	main.hp = main.MAX_HP
	main._invuln_t = 0.0
	var out_spot: Vector3 = main.world.marker("PlayerSpawn").origin + Vector3.UP * 0.2
	bot.player().place(Transform3D(Basis.IDENTITY, out_spot))
	await bot.frames(2)
	bot.check(main.damage_player(1, out_spot + Vector3(0, 0, -1.5), true), "boss hit damages player on foot")
	bot.check(main.hp == main.MAX_HP - 1, "hp decremented to %d" % main.hp)
	bot.check(not main.damage_player(1, out_spot + Vector3(0, 0, -1.5), true), "invuln blocks immediate repeat hit")

	# No damage indoors + workshop recovers hearts
	var in_spot: Vector3 = main.world.marker("ShopCounter").origin + Vector3(0, 0.2, 1.4)
	bot.player().place(Transform3D(Basis.IDENTITY, in_spot))
	main._invuln_t = 0.0
	await bot.frames(2)
	bot.check(not main.damage_player(1, in_spot + Vector3(0, 0, -1), false), "player is safe inside workshop")
	main._update_hp(main.HEAL_INTERVAL + 0.1, true)
	bot.check(main.hp == main.MAX_HP, "workshop restores hp back to %d" % main.hp)

	# Co-op reaching 0 HP knocks down & spills half bucket without ending the shared room
	bot.player().place(Transform3D(Basis.IDENTITY, out_spot))
	await bot.frames(2)
	root.get_node("Net").online = true
	main.progress.bucket = 20.0
	main.hp = 1
	main._invuln_t = 0.0
	main.damage_player(1, out_spot + Vector3(0, 0, -1.5), true)
	bot.check(not main.finale.done and main.hp == main.MAX_HP and main.progress.bucket <= 10.1,
		"co-op 0 hp spills half bucket and recovers without ending room")
	root.get_node("Net").online = false

	# Solo reaching 0 HP knocks down the same way: the party never ends on a lost fight
	main.finale.enabled = true
	main.progress.bucket = 20.0
	main.hp = 1
	main._invuln_t = 0.0
	main.damage_player(1, out_spot + Vector3(0, 0, -1.5), true)
	bot.check(not main.finale.done and main.hp == main.MAX_HP and main.progress.bucket <= 10.1,
		"solo 0 hp spills half bucket and recovers, the party goes on")
	main.finale.enabled = false
