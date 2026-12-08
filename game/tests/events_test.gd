extends "res://game/tests/play_test.gd"
## The Mouse King's events, headless:
##   godot --headless --fixed-fps 60 -s res://game/tests/events_test.gd      (with a window: -- --shots <dir>)
## The blizzard closes in (fog, storm snow, wind) and fills dug ground back fast, then lifts; the avalanche drops
## its share of snow on the most cleared quarter and shakes the camera; the schedule fires on the session clock.


func _run() -> void:
	while not main.ready_done:
		await process_frame
	await bot.frames(10)
	for step in [_blizzard, _avalanche, _thieves, _schedule]:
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


func _blizzard() -> void:
	var s: SnowField = main.snow
	# dig a patch bare so the refill shows
	var spot := snow_spot(bot.player().global_position, 0.3, 3.0)
	var before_dig := s.depth_at(spot.x, spot.z)
	s.dig(spot, 1.2, 9999.0)
	var dug := s.depth_at(spot.x, spot.z)
	var density0: float = main._env.fog_density
	await bot.look_flat(spot)
	ev().start("blizzard")
	bot.check(ev().blizzard_active(), "the blizzard starts")
	var toasts: Array = main.hud._toasts.get_children().map(func(c): return str(c.find_children("*", "Label", true, false)[0].text))
	bot.check(toasts.any(func(t): return "blizzard" in t), "it is announced (%s)" % [toasts])
	bot.check(toasts.all(func(t): return _no_dash_colon(t)), "the texts have no dashes or colons")
	await bot.seconds(Events.BLIZZARD_RAMP + 1.0)
	bot.check(ev().storm > 0.95, "it blows at full strength (%.2f)" % ev().storm)
	bot.check(main._env.fog_density > density0 and main._env.fog_depth_end < 40.0, "the fog closes in (opacity %.2f -> %.2f, thick by %.0f m)" % [density0, main._env.fog_density, main._env.fog_depth_end])
	bot.check(main.fx.storm_on(), "the storm snow is falling")
	bot.check(s.storm_refill > 0.02, "dug ground fills back fast (%.2f m/min)" % s.storm_refill)
	var storm_db: float = Audio._inst._loops["storm"].volume_db
	bot.check(storm_db > -20.0, "the storm howls (%.1f dB)" % storm_db)
	await bot.shot("event_blizzard")
	await bot.seconds(12.0)
	var refilled := s.depth_at(spot.x, spot.z)
	print("    depth: %.3f before, %.3f dug, %.3f after 18 s of storm" % [before_dig, dug, refilled])
	bot.check(refilled - dug > 0.006, "the hole fills back in the storm (+%.3f m)" % (refilled - dug))
	var end: float = bot.game_time() + Events.BLIZZARD_LEN
	while ev().blizzard_active() and bot.game_time() < end:
		await bot.frames(10)
	await bot.seconds(1.0)
	bot.check(not ev().blizzard_active() and ev().storm < 0.01, "the blizzard lifts (%.2f)" % ev().storm)
	bot.check(absf(main._env.fog_density - density0) < 0.0005 and main._env.fog_depth_end > 300.0, "the fog is back to the night (%.2f, %.0f m)" % [main._env.fog_density, main._env.fog_depth_end])
	bot.check(not main.fx.storm_on() and s.storm_refill == 0.0, "the storm snow and the fast refill stop")


func _avalanche() -> void:
	var s: SnowField = main.snow
	# clear the quarter far from the workshop on the east: the wave goes where the work was done, on the
	# mountain side, never over the way to the intake hatch
	var a: Rect2 = s.area
	var far := 0.5 if main.world.marker("IntakeHatch").origin.z < a.get_center().y else 0.0
	var q := Rect2(a.position + a.size * Vector2(0.5, far), a.size * 0.5)
	for j in s.n:
		for i in s.n:
			var w := s.sample_world(i, j)
			if q.has_point(Vector2(w.x, w.z)):
				s.heights[j * s.n + i] = 0.0
	s._tex_dirty = true
	s._shape_dirty = true
	await bot.frames(3)
	var v0 := s.total_volume()
	var start: float = main.finale.start_volume
	bot.player().global_position = Vector3(q.get_center().x, 0.5, q.get_center().y)
	await bot.frames(5)
	await bot.look_flat(Vector3(q.get_center().x, 0, q.position.y))
	ev().start("avalanche")
	bot.check(ev().avalanche_active(), "the avalanche starts")
	var r := ev().avalanche_rect()
	bot.check(q.grow(0.01).encloses(r) and is_equal_approx(r.size.x, Events.AVALANCHE_WIDTH), "a tongue of snow in the most cleared quarter (%s, cleared %s)" % [r, q])
	await bot.seconds(Events.AVALANCHE_WARN + 0.3)
	bot.check(main.shake > 0.2, "the ground shakes (%.2f)" % main.shake)
	bot.check(Audio.counts.get("avalanche", 0) > 0, "the mountain rumbles")
	await bot.seconds(Events.AVALANCHE_LEN * 0.5)
	await bot.shot("event_avalanche")
	await bot.seconds(Events.AVALANCHE_LEN * 0.5 + 1.0)
	bot.check(not ev().avalanche_active(), "the wave has passed")
	var added := s.total_volume() - v0
	var want := Events.AVALANCHE_SHARE * start
	print("    added %.1f m3, want %.1f (start %.0f)" % [added, want, start])
	bot.check(added > want * 0.75 and added < want * 1.1, "it drops about %.0f%% of the start snow (%.1f%%)" % [Events.AVALANCHE_SHARE * 100.0, added / start * 100.0])
	var over := 0
	for k in s.heights.size():
		if s.heights[k] > s.rest[k] + 0.001:
			over += 1
	bot.check(over == 0, "it only fills dug ground back, no piles above the old snow (%d cells over)" % over)
	var in_q := 0.0
	var all_new := 0.0
	await bot.frames(2)
	await bot.seconds(1.5)
	bot.check(main.shake < 0.05, "the shaking stops (%.2f)" % main.shake)
	var p0 := bot.player().global_position
	bot.check(p0.y >= s.depth_at(p0.x, p0.z) - 0.15, "the player is on top of the new snow, not inside it (y %.2f, snow %.2f)" % [p0.y, s.depth_at(p0.x, p0.z)])
	var walked := await bot.walk_to(p0 + Vector3(0, 0, 6), 1.0, 8.0)
	bot.check(walked, "the player walks off the pile")
	await bot.shot("event_avalanche_after")


func _thieves() -> void:
	var p: Progress = main.progress
	main._capture_mouse(true)
	await bot.walk_to(main.world.marker("PlayerSpawn").origin if main.world.node("PlayerSpawn") != null else bot.player().global_position, 1.0, 10.0)
	p.acorns = 1000
	p.bucket = 4.0
	ev().start("thieves")
	bot.check(ev().thieves.size() == Events.THIEF_COUNT, "%d thieves come (%d)" % [Events.THIEF_COUNT, ev().thieves.size()])
	var toasts: Array = main.hud._toasts.get_children().map(func(c): return str(c.find_children("*", "Label", true, false)[0].text))
	bot.check(toasts.any(func(t): return "thieves" in t), "they are announced (%s)" % [toasts])
	bot.check(toasts.all(func(t): return _no_dash_colon(t)), "the texts have no dashes or colons")
	var first := ev().thieves[1]
	await bot.look_flat(first.global_position)
	await bot.seconds(2.0)
	await bot.shot("event_thieves")
	# stand still and let one reach us
	var end := bot.game_time() + 25.0
	var close_shot := false
	while bot.game_time() < end and not ev().thieves.any(func(m): return m.state == MouseThief.State.FLEE):
		await bot.frames(5)
		for m in ev().thieves:
			if not close_shot and bot.xz_dist(m.global_position, bot.player().global_position) < 3.5:
				close_shot = true
				await bot.look_at_point(m.global_position + Vector3.UP * 0.4)
				await bot.shot("event_thief_close")
	var thief: MouseThief = null
	for m in ev().thieves:
		if m.state == MouseThief.State.FLEE:
			thief = m
	bot.check(thief != null, "a mouse reaches the player and runs off with the loot")
	if thief == null:
		return
	bot.check(p.bucket == 0.0 and thief.loot_snow > 3.9, "it took the snow in the bucket (%.1f)" % thief.loot_snow)
	bot.check(p.acorns == 850 and thief.loot_acorns == 150, "it took 15%% of the acorns (%d left, %d taken)" % [p.acorns, thief.loot_acorns])
	await bot.seconds(0.6)
	await bot.shot("event_thief_runs")
	# the others take nothing more (the bucket is empty) but still steal acorns: keep them off, chase this one
	for m in ev().thieves:
		if m != thief:
			m.age = Events.THIEF_GIVE_UP + 1.0
	end = bot.game_time() + 15.0
	var hit := false
	while bot.game_time() < end and is_instance_valid(thief):
		var tp := thief.global_position
		if bot.xz_dist(bot.player().global_position, tp) > 2.2:
			bot.key(KEY_W, true)
			await bot.look_flat(tp)
			await bot.frames(2)
		else:
			bot.key(KEY_W, false)
			await bot.look_at_point(tp + Vector3.UP * 0.5)
			Input.action_press("dig")
			await bot.frames(3)
			Input.action_release("dig")
			await bot.seconds(0.7)
	bot.key(KEY_W, false)
	hit = not is_instance_valid(thief) or not ev().thieves.has(thief)
	bot.check(hit, "the shovel knocks the thief out")
	var want := 850 + 150 + maxi(Events.THIEF_BONUS_MIN, int(150 * Events.THIEF_BONUS))
	bot.check(p.acorns == want, "it gives the acorns back with a bonus (%d, want %d)" % [p.acorns, want])
	bot.check(p.bucket > 3.9, "and the snow (%.1f)" % p.bucket)
	bot.check(Audio.counts.get("mouse_bonk", 0) > 0, "bonk")
	end = bot.game_time() + 20.0
	while bot.game_time() < end and ev().thieves_active():
		await bot.frames(10)
	bot.check(not ev().thieves_active(), "the others give up and run off")


func _schedule() -> void:
	var f: Finale = main.finale
	ev().fired.clear()
	f.enabled = true
	main._capture_mouse(true)
	f.time = Events.SCHEDULE[0]["at"] - 0.5
	await bot.seconds(1.5)
	bot.check(ev().fired.has("blizzard"), "the blizzard comes at %.0f s into the first day" % Events.SCHEDULE[0]["at"])
	f.time = Events.SCHEDULE[1]["at"] + 1.0
	await bot.seconds(1.0)
	bot.check(not ev().fired.has("avalanche"), "no avalanche on a blizzard day")
	f.time = Catalog.DAY_SECONDS + Events.SCHEDULE[1]["at"] - 0.5
	await bot.seconds(1.5)
	bot.check(ev().fired.has("avalanche"), "the avalanche comes on the second day at %.0f s" % Events.SCHEDULE[1]["at"])
	f.time = Catalog.DAY_SECONDS + Events.SCHEDULE[0]["at"] + 1.0
	await bot.seconds(1.0)
	bot.check(not ev().fired.has("blizzard"), "no blizzard on the second day: it blows every other day")
	f.time = Catalog.DAY_SECONDS * 2.0 + Events.SCHEDULE[0]["at"] - 0.5
	await bot.seconds(1.5)
	bot.check(ev().fired.has("blizzard"), "the blizzard comes back on the third day")
	for e in Events.SCHEDULE:
		if e["id"] in ["thieves", "tree_raid", "mouse_king"]:
			bot.check(Finale.phase_of(float(e["at"])) != "day", "%s comes in the evening or at night" % e["id"])
	# a clock that stands still holds the events back
	ev().fired.clear()
	var t := f.time
	main.open_shop()
	await bot.seconds(1.0)
	bot.check(f.time == t, "the clock stands in the shop")
	main.shop.close()
	await bot.seconds(0.5)
	f.enabled = false
