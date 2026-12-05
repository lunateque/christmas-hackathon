extends "res://game/tests/play_test.gd"
## The race to midnight, headless:
##   godot --headless --fixed-fps 60 -s res://game/tests/finale_test.gd
## T flies the camera to the tower clock and back with the HUD on screen; midnight (sped up) loses; Play again
## starts a clean session; clearing the snow wins. With a window and `-- --shots <dir>` it saves the T view and both
## result screens.


func _run() -> void:
	while not main.ready_done:
		await process_frame
	bot.process_mode = Node.PROCESS_MODE_ALWAYS     # the result screen pauses the game; the bot keeps going
	await bot.frames(10)
	for step in [_clock_look, _lose_at_midnight, _play_again, _win]:
		print("\n== ", step.get_method())
		await step.call()
	Engine.time_scale = 1.0
	print("\nchecks: %d, failures: %d" % [bot.checks, bot.failures.size()])
	for f in bot.failures:
		print("FAILED: ", f)
	paused = false
	await bot.seconds(14.0)     # the last strokes of midnight finish (their timers would leak at exit)
	await Audio.shutdown()
	quit(1 if bot.failures.size() > 0 else 0)


func finale() -> Finale:
	return main.finale


func hud_shown() -> bool:
	var h: Hud = main.hud
	return h._hud_visible and h._root.modulate.a > 0.99 and h._plate.is_visible_in_tree() and h._clock_box.visible


func _clock_look() -> void:
	finale().enabled = true
	await bot.frames(3)
	bot.check(main.can_look_at_clock(), "T is offered on foot")
	bot.check("Clock" in str(main._last_prompts), "the HUD prompts [T] Clock (%s)" % [main._last_prompts])
	finale().time = 150.0     # 6.30 pm on the HUD clock for the frame
	await bot.look_at_point(finale().town_face()["pos"])     # the tower far over the square
	await bot.shot("finale_hud")
	var face := finale().town_face()
	bot.check(not face.is_empty(), "the tower has clock faces")
	var p0: Vector3 = bot.player().global_position
	var eye0: Vector3 = main.cam.global_position
	var d0: float = eye0.distance_to(face["pos"])
	bot.key(KEY_T, true)
	bot.key(KEY_W, true)      # walking keys do nothing while looking at the clock
	await bot.seconds(0.4)
	var mid: float = main.cam.global_position.distance_to(face["pos"])
	bot.check(mid < d0 - 1.0 and mid > main.CLOCK_VIEW_DIST + 1.0, "the camera glides toward the clock (%.0f m of %.0f)" % [mid, d0])
	await bot.seconds(1.0)
	var d1: float = main.cam.global_position.distance_to(face["pos"])
	bot.check(d1 < main.CLOCK_VIEW_DIST + 4.0, "T held: the camera is in front of the dial (%.1f m)" % d1)
	var to_face: Vector3 = (face["pos"] - main.cam.global_position).normalized()
	bot.check((-main.cam.global_basis.z).dot(to_face) > 0.97, "and looks at it")
	bot.check(hud_shown(), "the HUD stays on screen")
	bot.check(not main.viewmodel.visible, "the hands are hidden meanwhile")
	bot.check(bot.xz_dist(bot.player().global_position, p0) < 0.05, "the player stands still")
	await bot.shot("finale_clock_view")
	bot.key(KEY_W, false)
	bot.key(KEY_T, false)
	await bot.seconds(1.2)
	bot.check(main.cam.global_position.distance_to(bot.player().eye_transform().origin) < 0.05, "T released: back to the first-person view")
	bot.check(main.clock_blend == 0.0 and main.viewmodel.visible and bot.player().controls_enabled, "hands and controls are back")
	bot.check(hud_shown(), "the HUD is still there")


func _lose_at_midnight() -> void:
	var f := finale()
	main.receiver.feed(20.0)          # something melted, something earned
	await bot.seconds(3.0)
	main.progress.acorns += 500
	bot.check(f.melted >= 19.9 and f.earned > 0, "melted snow and acorns are counted (%.0f, %d)" % [f.melted, f.earned])
	bot.check(f.cleared < Catalog.CLEAR_GOAL, "the square is still under snow (%.0f%%)" % (f.cleared * 100.0))
	f.time = Catalog.MIDNIGHT_SECONDS - 60.0     # 11 pm
	await bot.frames(2)
	bot.check(main.hud._clock_time.text == "11.00 pm", "the HUD shows the clock (%s)" % main.hud._clock_time.text)
	var strikes: int = Audio.counts.get("clock_strike", 0)
	Engine.time_scale = 12.0          # the last clock hour in five seconds
	var end: float = bot.game_time() + 90.0
	while not f.done and bot.game_time() < end:
		await bot.frames(1)
	Engine.time_scale = 1.0
	bot.check(f.done and not f.won, "midnight ends the session as lost")
	bot.check(Finale.clock_text(f.end_hours) == "Midnight", "at midnight (%s)" % Finale.clock_text(f.end_hours))
	bot.check(not bot.player().controls_enabled, "the player stops")
	await bot.seconds(1.5)
	bot.check(Audio.counts.get("clock_strike", 0) > strikes, "the bell strikes")
	await bot.seconds(main.RESULT_DELAY)
	bot.check(main.result != null and paused, "the result screen is up and the town waits")
	if main.result == null:
		return
	await bot.seconds(0.8)
	var title: Label = main.result.find_child("Title", true, false) as Label
	bot.check(title != null and title.text == "Christmas is ruined", "it says Christmas is ruined")
	var stats: Node = main.result.find_child("Stats", true, false)
	var texts := []
	for c in stats.get_children():
		texts.append((c as Label).text)
	print("  stats ", texts)
	bot.check("Midnight" in texts and "Snow melted" in texts and "Acorns earned" in texts and "Square cleared" in texts,
		"time, snow melted, acorns earned and the share cleared are shown")
	for t in texts + [title.text]:
		bot.check(not (":" in t or "—" in t or "–" in t), "no colon or dash in '%s'" % t)
	bot.check(Audio.counts.get("clock_strike", 0) >= strikes + 4, "the bell keeps striking (%d)" % (Audio.counts.get("clock_strike", 0) - strikes))
	await bot.shot("finale_lose")


func _play_again() -> void:
	var old: Node = main
	bot.check(main.progress.acorns > 0, "the lost session had acorns (%d)" % main.progress.acorns)
	await bot.tap(KEY_ENTER)          # Play again is the first choice
	var end: float = bot.game_time() + 10.0
	var fresh: Node = null
	var main_script := load("res://game/main.gd")
	while fresh == null and bot.game_time() < end:
		await bot.frames(1)
		for c in root.get_children():
			if c != old and c.get_script() == main_script and not c.is_queued_for_deletion():
				fresh = c
	if not bot.check(fresh != null, "Play again starts a new game"):
		return
	main = fresh
	bot.main = fresh
	while not main.ready_done:
		await process_frame
	await bot.frames(5)
	bot.check(not is_instance_valid(old), "the old session is gone")
	bot.check(not paused, "the game runs again")
	bot.check(main.progress.acorns == 0 and main.progress.owned.size() == 1, "the new session starts with 0 acorns and only the shovel")
	bot.check(main.hud._currency == 0, "the HUD shows 0 acorns")
	bot.check(finale().time == 0.0 and not finale().done and finale().melted == 0.0, "the clock is back at 4 pm")
	bot.check(not Finale.replay, "the replay flag is used up")
	bot.check(main.player.controls_enabled and main.clock_blend == 0.0, "the player can play")


func _win() -> void:
	var f := finale()
	f.enabled = true
	main.receiver.feed(60.0)
	await bot.seconds(2.0)
	# the last moment: the snow goes right before midnight, after the last regular count. The verdict must count again.
	f.time = Catalog.MIDNIGHT_SECONDS - 0.05
	var s: SnowField = main.snow
	for k in s.heights.size():
		s.heights[k] = 0.0
	s._tex_dirty = true
	s._shape_dirty = true
	f._check = 100.0
	var end: float = bot.game_time() + 5.0
	while not f.done and bot.game_time() < end:
		await bot.frames(1)
	bot.check(f.done and f.won, "clearing the snow before midnight wins (%.0f%% cleared)" % (f.cleared * 100.0))
	bot.check(main.cleared_fraction() >= Catalog.CLEAR_GOAL, "main.cleared_fraction() reports it")
	bot.check(main.hud._clock_pct.text == "100%", "the HUD shows 100%% of the goal (%s)" % main.hud._clock_pct.text)
	bot.check(Audio.counts.get("bells_win", 0) > 0, "the town bells ring")
	await bot.seconds(main.RESULT_DELAY + 1.0)
	if not bot.check(main.result != null, "the result screen is up"):
		return
	var title: Label = main.result.find_child("Title", true, false) as Label
	bot.check(title.text == "Christmas is saved", "it says Christmas is saved")
	bot.check("100%" in str(_texts(main.result)), "the result counts like the HUD: 100%% of the goal")
	await bot.tap(KEY_RIGHT)
	bot.check(main.result._sel == 1, "Right picks Main menu")
	await bot.tap(KEY_LEFT)
	await bot.shot("finale_win")


func _texts(result: Node) -> Array:
	var out := []
	for c in result.find_child("Stats", true, false).get_children():
		out.append((c as Label).text)
	return out
