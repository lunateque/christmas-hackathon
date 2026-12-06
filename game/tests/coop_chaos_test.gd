extends "res://game/tests/play_test.gd"
## Snowballs and the result screen titles, headless:
##   godot --headless --fixed-fps 60 -s res://game/tests/coop_chaos_test.gd      (with a window: -- --shots <dir>)


func _run() -> void:
	while not main.ready_done:
		await process_frame
	await bot.frames(10)
	for step in [_titles, _snowball_mouse, _snowball_hit, _result_screen]:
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


func _result_screen() -> void:
	var r := ResultScreen.new()
	r.setup(false, {"hours": 24.0, "melted": 1200.0, "earned": 3000, "cleared": 0.6, "mice": 2, "machines": 1,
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
	s.setup(true, {"hours": 23.5, "melted": 1200.0, "earned": 3000, "cleared": 1.0, "mice": 2, "machines": 1,
		"titles": Titles.solo({"won": true, "melted": 1200.0}, "Anna")})
	main.add_child(s)
	await bot.seconds(4.0)
	await bot.shot("result_titles_solo")
	s.queue_free()
	TranslationServer.set_locale("en")
