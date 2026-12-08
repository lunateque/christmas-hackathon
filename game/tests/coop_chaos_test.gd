extends "res://game/tests/play_test.gd"
## Snowballs and the result screen titles, headless:
##   godot --headless --fixed-fps 60 -s res://game/tests/coop_chaos_test.gd      (with a window: -- --shots <dir>)


func _run() -> void:
	while not main.ready_done:
		await process_frame
	await bot.frames(10)
	for step in [_titles, _snowball_mouse, _snowball_hit, _snowball_knockdown, _snowball_giant_charge,
			_snowball_giant_vs_boss, _snowball_charge_cancel_on_hit, _remote_knockdown_and_charge, _result_screen]:
		print("\n== ", step.get_method())
		await step.call()
	print("\nchecks: %d, failures: %d" % [bot.checks, bot.failures.size()])
	for f in bot.failures:
		print("FAILED: ", f)
	await Audio.shutdown()
	quit(1 if bot.failures.size() > 0 else 0)


func _titles() -> void:
	TranslationServer.set_locale("en")
	var score := {
		1: {"snow": 900.0, "hits": 2, "taken": 0, "stolen": 0.0},
		2: {"snow": 40.0, "hits": 7, "taken": 1, "stolen": 30.0},
		3: {"snow": 300.0, "hits": 0, "taken": 8, "stolen": 0.0}}
	var names := {1: "Anna", 2: "Bek", 3: "Dana"}
	var t := Titles.coop(score, names)
	var got := {}
	for e in t:
		got[e[0]] = e[1]
	bot.check(got.get("Chief pest") == "Bek", "chief pest has the most hits (%s)" % [t])
	bot.check(got.get("Did it all for everyone") == "Anna", "the most snow did it all")
	bot.check(got.get("Tourist") == "Bek", "the least snow is the tourist")
	bot.check(got.get("Walking target") == "Dana", "the most hit is the target")
	bot.check(got.get("Mouse feeder") == "Bek", "the most stolen feeds the mice")
	var quiet := Titles.coop({1: {"snow": 0.0, "hits": 0, "taken": 0, "stolen": 0.0}}, {1: "Anna"})
	bot.check(quiet.is_empty(), "nothing done, no titles (%s)" % [quiet])
	var s1 := Titles.solo({"won": true, "melted": 500.0}, "Anna")
	bot.check(s1.size() == 1 and s1[0][0] == "Did it all for everyone", "solo win (%s)" % [s1])
	var s2 := Titles.solo({"won": false, "melted": 100.0, "stolen": 80.0}, "Anna")
	bot.check(s2[0][0] == "Mouse feeder" and "80" in s2[0][2], "solo robbed (%s)" % [s2])
	var s3 := Titles.solo({"cleared": 0.1, "melted": 10.0}, "Anna")
	bot.check(s3[0][0] == "Tourist", "solo idle (%s)" % [s3])
	TranslationServer.set_locale("ru")
	var r := Titles.coop(score, names)
	bot.check(r.any(func(e): return e[0] == "Сделал всё за всех"), "titles are translated (%s)" % [r])
	TranslationServer.set_locale("en")


func _snowball_mouse() -> void:
	main._capture_mouse(true)
	var ev: Events = main.events
	ev.start("thieves")
	await bot.frames(2)
	var m: MouseThief = ev.thieves[0]
	var me := bot.player()
	var spot := me.global_position + me.flat_forward() * 6.0
	spot.y = main.snow.depth_at(spot.x, spot.z) + 0.05
	m.global_position = spot
	for o in ev.thieves:
		if o != m:
			o.age = Events.THIEF_GIVE_UP + 1.0
	await bot.look_at_point(spot + Vector3.UP * 0.35)
	var caught: int = ev.mice_caught
	var thrown: int = main.snowballs.thrown
	bot.check(bot.prompt_texts().any(func(p): return "Snowball" in p), "F is offered with thieves about (%s)" % [bot.prompt_texts()])
	m.global_position = spot
	await bot.tap(KEY_F)
	await bot.frames(2)
	bot.check(main.snowballs.thrown == thrown + 1, "F throws a snowball")
	await bot.shot("snowball_flying")
	var end := bot.game_time() + 2.0
	while bot.game_time() < end and ev.mice_caught == caught:
		m.global_position = spot
		await bot.frames(1)
	bot.check(ev.mice_caught == caught + 1 and main.snowballs.hits == 1, "the snowball knocks the mouse out (%d)" % ev.mice_caught)
	for o in ev.thieves.duplicate():
		ev._remove(o)


func _snowball_hit() -> void:
	var p: Progress = main.progress
	var me := bot.player()
	await bot.seconds(0.8)
	p.bucket = 20.0
	var vol0: float = main.snow.total_volume()
	var at := me.global_position + Vector3.UP * 0.9
	var from := at - me.flat_forward() * 3.0
	main.snowballs.launch(77, from, (at - from).normalized() * 16.0)
	var end := bot.game_time() + 1.0
	while bot.game_time() < end and not main.snowballs.stunned():
		await bot.frames(1)
	bot.check(main.snowballs.stunned() and me.stunned, "another player's snowball stuns")
	bot.check(p.bucket < 20.0 and p.bucket > 10.0, "part of the bucket spills (%.1f left)" % p.bucket)
	await bot.frames(3)
	bot.check(main.snow.total_volume() > vol0 + 0.05, "the spilled snow lies on the field (%.2f -> %.2f m3)" % [vol0, main.snow.total_volume()])
	bot.check(main.state_for_net()["z"] == true, "the others see the stars")
	await bot.shot("snowball_hit")
	await bot.seconds(1.2)
	bot.check(not main.snowballs.stunned() and not me.stunned, "the stun wears off after a second")
	await bot.seconds(0.5)


func _snowball_knockdown() -> void:
	var sb = main.snowballs
	var me := bot.player()
	var reg_chance: float = sb.knockdown_chance_for(0.0)
	var big_chance: float = sb.knockdown_chance_for(1.0)
	bot.check(reg_chance >= 0.25 and reg_chance <= 0.35, "regular snowball knockdown chance is ~30%% (%.2f)" % reg_chance)
	bot.check(big_chance >= 0.90, "full-charge snowball knockdown chance is >=90%% (%.2f)" % big_chance)
	sb.force_knockdown = 1
	var at := me.global_position + Vector3.UP * 0.9
	var from := at + me.flat_forward() * 3.0
	sb.launch(77, from, (at - from).normalized() * 16.0, 0.0)
	var end := bot.game_time() + 1.0
	while bot.game_time() < end and not sb.knocked_down():
		await bot.frames(1)
	sb.force_knockdown = -1
	bot.check(sb.knocked_down(), "snowball knockdown triggers")
	bot.check(main.state_for_net().get("k", false) == true, "net state broadcasts knockdown")
	await bot.seconds(0.32)
	var eye_y := me.global_position.y + Player.EYE_HEIGHT
	bot.check(main.cam.global_position.y < eye_y - 0.5, "knockdown lowers camera into snow (%.2f vs %.2f)" % [main.cam.global_position.y, eye_y])
	bot.check(absf(main.cam.global_basis.x.y) > 0.45, "knockdown rolls camera onto its side (%.2f)" % absf(main.cam.global_basis.x.y))
	await bot.shot("snowball_knockdown")
	await bot.seconds(1.35)
	bot.check(not sb.knocked_down() and not sb.stunned(), "knockdown recovers smoothly")
	bot.check(main.cam.global_position.y > me.global_position.y + Player.EYE_HEIGHT - 0.2, "camera stands back up")


func _snowball_giant_charge() -> void:
	var sb = main.snowballs
	var p: Progress = main.progress
	var me := bot.player()
	await bot.seconds(0.7)
	# Quick tap F throws a standard fast snowball.
	var thrown0: int = sb.thrown
	await bot.tap(KEY_F)
	bot.check(sb.thrown == thrown0 + 1 and sb.last_thrown_charge < 0.05, "quick tap F throws a regular snowball (charge %.2f)" % sb.last_thrown_charge)
	await bot.seconds(0.7)
	# Holding F packs a growing giant snowball.
	bot.key(KEY_F, true)
	await bot.seconds(1.45)
	bot.check(sb.charging() and sb.charge_ratio() >= 0.95, "holding F charges giant snowball (%.2f)" % sb.charge_ratio())
	bot.check(main.viewmodel._charge_ball.visible, "growing snowball is visible in hand")
	bot.check(float(main.state_for_net().get("c", 0.0)) >= 0.9, "net state syncs giant snowball charge")
	await bot.shot("snowball_charging")
	bot.key(KEY_F, false)
	await bot.frames(2)
	bot.check(not sb.charging() and sb.thrown == thrown0 + 2 and sb.last_thrown_charge >= 0.95, "releasing F throws the giant snowball (charge %.2f)" % sb.last_thrown_charge)
	bot.check(not sb._balls.is_empty() and (sb._balls[-1]["node"] as Node3D).scale.x > 2.5, "flying giant snowball is scaled up")
	await bot.shot("snowball_giant_flying")
	# Incoming full-charge snowball spills ~55% of bucket and knocks victim down.
	await bot.seconds(0.8)
	p.bucket = 20.0
	var at := me.global_position + Vector3.UP * 0.9
	var from := at - me.flat_forward() * 3.0
	sb.launch(77, from, (at - from).normalized() * 14.0, 1.0)
	var end := bot.game_time() + 1.0
	while bot.game_time() < end and not sb.stunned():
		await bot.frames(1)
	bot.check(sb.knocked_down(), "full-charge snowball knocks the player down")
	bot.check(p.bucket <= 10.5, "giant snowball spills ~55%% of bucket (%.1f left of 20)" % p.bucket)
	await bot.seconds(1.8)
	bot.check(not sb.stunned() and not sb.knocked_down(), "recovered from giant snowball hit")


func _snowball_giant_vs_boss() -> void:
	var sb = main.snowballs
	var ev: Events = main.events
	var me := bot.player()
	# Giant charged snowball knocks out a mouse thief too.
	ev.start("thieves")
	await bot.frames(2)
	var m: MouseThief = ev.thieves[0]
	var t_spot := me.global_position + me.flat_forward() * 5.0
	t_spot.y = main.snow.depth_at(t_spot.x, t_spot.z) + 0.05
	m.global_position = t_spot
	for o in ev.thieves:
		if o != m:
			o.age = Events.THIEF_GIVE_UP + 1.0
	var caught0: int = ev.mice_caught
	var hits0: int = sb.hits
	var launch_pos := me.global_position + Vector3.UP * 1.4
	sb.launch(sb._me(), launch_pos, (t_spot + Vector3.UP * 0.35 - launch_pos).normalized() * 14.0, 1.0)
	var end := bot.game_time() + 1.5
	while bot.game_time() < end and ev.mice_caught == caught0:
		m.global_position = t_spot
		await bot.frames(1)
	bot.check(ev.mice_caught == caught0 + 1 and sb.hits == hits0 + 1, "giant charged snowball knocks out mouse thief")
	for o in ev.thieves.duplicate():
		ev._remove(o)
	# Giant charged snowball hits the Mouse King boss and knocks off a crown.
	ev.start("mouse_king")
	await bot.frames(2)
	var mk = ev.mouse_king
	var b_spot := me.global_position + me.flat_forward() * 6.0
	b_spot.y = main.snow.depth_at(b_spot.x, b_spot.z)
	mk.global_position = b_spot
	var crowns0: int = ev.boss_crowns()
	var hits1: int = sb.hits
	sb.launch(sb._me(), launch_pos, (b_spot + Vector3.UP * 1.35 - launch_pos).normalized() * 14.0, 1.0)
	var end2 := bot.game_time() + 1.8
	while bot.game_time() < end2 and ev.boss_crowns() == crowns0:
		mk.global_position = b_spot
		await bot.frames(1)
	bot.check(ev.boss_crowns() == crowns0 - 1 and sb.hits == hits1 + 1,
		"giant charged snowball hits Mouse King and knocks off a crown (%d -> %d)" % [crowns0, ev.boss_crowns()])
	mk.park()
	await bot.frames(2)


func _snowball_charge_cancel_on_hit() -> void:
	var sb = main.snowballs
	var me := bot.player()
	# 1) Enemy snowball hits while player holds F -> cancels charge and shatters snowball.
	await bot.seconds(0.7)
	var thrown0: int = sb.thrown
	var canceled0: int = sb.charges_canceled
	bot.key(KEY_F, true)
	await bot.seconds(0.65)
	bot.check(sb.charging() and sb.charge_ratio() > 0.3, "charging giant snowball before incoming snowball")
	var at := me.global_position + Vector3.UP * 0.9
	var from := at + me.flat_forward() * 3.0
	sb.launch(77, from, (at - from).normalized() * 16.0, 0.0)
	var end := bot.game_time() + 1.0
	while bot.game_time() < end and not sb.stunned():
		await bot.frames(1)
	bot.check(not sb.charging() and sb.charges_canceled == canceled0 + 1, "snowball hit immediately cancels giant charge")
	bot.key(KEY_F, false)
	await bot.frames(3)
	bot.check(sb.thrown == thrown0, "releasing F after interrupted charge does not throw")
	await bot.seconds(1.6)
	# 2) Enemy firework hits while player holds F -> cancels charge too.
	main.fireworks.immune_t = 0.0
	var canceled1: int = sb.charges_canceled
	bot.key(KEY_F, true)
	await bot.seconds(0.65)
	bot.check(sb.charging() and sb.charge_ratio() > 0.3, "charging giant snowball before incoming firework")
	main.fireworks.launch(77, me.global_position + Vector3.UP * 1.4, Vector3.DOWN * 6.0)
	var end2 := bot.game_time() + 1.5
	while bot.game_time() < end2 and not main.fireworks.dazed():
		await bot.frames(1)
	bot.check(not sb.charging() and sb.charges_canceled == canceled1 + 1, "firework hit immediately cancels giant charge")
	bot.key(KEY_F, false)
	await bot.frames(2)
	bot.check(sb.thrown == thrown0, "firework-interrupted charge does not throw on release")
	main.fireworks.dazed_t = 0.0
	main.fireworks._recover()
	main.fireworks.immune_t = 0.0


func _remote_knockdown_and_charge() -> void:
	var rp := RemotePlayers.new()
	main.world.add_child(rp)
	var p := bot.player().global_position + bot.player().flat_forward() * 4.0
	rp.apply(88, {"p": p, "y": 0.0, "i": "shovel", "b": "", "d": "", "z": false, "k": false, "c": 1.0, "g": 0, "t": 0})
	await bot.frames(6)
	var av: Dictionary = rp._avatars[88]
	var skel: Skeleton3D = av.get("skel")
	bot.check(skel != null and skel.find_bone("mixamorig_RightHand") >= 0, "remote player uses hero Mixamo Skeleton3D")
	var model_node: Node3D = av.get("model")
	bot.check(model_node != null and model_node.find_children("*", "AnimationPlayer", true, false).is_empty(),
		"hero nutcracker AnimationPlayer removed so procedural poses stay authoritative")
	bot.check(skel != null and not skel.find_children("*", "BoneAttachment3D", true, false).is_empty(),
		"held tool attaches via BoneAttachment3D on mixamorig_RightHand")
	var cb: Node3D = av["charge_ball"]
	bot.check(cb.visible and cb.scale.x > 2.0, "remote player shows growing giant snowball in hands (scale %.2f)" % cb.scale.x)
	rp.apply(88, {"p": p, "y": 0.0, "i": "shovel", "b": "", "d": "", "z": false, "k": false, "c": 0.0, "g": 1, "t": 0})
	await bot.frames(8)
	bot.check(float(av["dig_t"]) > 0.0, "incrementing dig counter 'g' triggers remote Mixamo dig swing")
	rp.apply(88, {"p": p, "y": 0.0, "i": "shovel", "b": "", "d": "", "z": true, "k": true, "c": 0.0, "g": 1, "t": 0})
	await bot.seconds(0.45)
	var body: Node3D = av["body"]
	var stars: Node3D = av["stars"]
	bot.check(absf(body.rotation.z) > 0.9 and stars.visible and not cb.visible,
		"remote player topples into snow with stars on knockdown (roll %.2f)" % body.rotation.z)
	rp.apply(88, {"p": p, "y": 0.0, "i": "shovel", "b": "", "d": "", "z": false, "k": false, "c": 0.0, "g": 1, "t": 0})
	await bot.seconds(0.75)
	bot.check(absf(body.rotation.z) < 0.25, "remote player smoothly stands back up (roll %.2f)" % body.rotation.z)
	rp.queue_free()


func _result_screen() -> void:
	var r := ResultScreen.new()
	r.setup(true, {"seconds": 5400.0, "days": 4, "party": 3, "melted": 1200.0, "earned": 3000, "cleared": 1.0, "mice": 2, "machines": 1,
		"online": true, "titles": Titles.coop({
			1: {"snow": 900.0, "hits": 2, "taken": 0, "stolen": 0.0},
			2: {"snow": 40.0, "hits": 7, "taken": 1, "stolen": 30.0},
			3: {"snow": 300.0, "hits": 0, "taken": 8, "stolen": 0.0}}, {1: "Anna", 2: "Bek", 3: "Dana"})})
	main.add_child(r)
	await bot.seconds(6.0)
	bot.check(r.find_child("Titles", true, false) != null, "the titles show on the result screen")
	bot.check(r._rows.size() == 1, "online offers only the main menu")
	await bot.shot("result_titles")
	r.queue_free()
	await bot.frames(2)
	TranslationServer.set_locale("ru")
	var s := ResultScreen.new()
	s.setup(true, {"seconds": 2710.0, "days": 2, "party": 1, "melted": 1200.0, "earned": 3000, "cleared": 1.0, "mice": 2, "machines": 1,
		"titles": Titles.solo({"won": true, "melted": 1200.0}, "Anna")})
	main.add_child(s)
	await bot.seconds(4.0)
	await bot.shot("result_titles_solo")
	s.queue_free()
	TranslationServer.set_locale("en")
