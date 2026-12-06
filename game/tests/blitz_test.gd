extends "res://game/tests/pace_test.gd"
## Full automated Blitz (2 min) playthrough, headless:
##   godot --headless --fixed-fps 60 -s res://game/tests/blitz_test.gd
## Verifies Blitz rules (120 s clock, 4x economy, proportional event schedule, scaled Midnight Drama window)
## and plays from zero through Scraper -> Snowplow -> Bulldozer to a 90% win inside 85-115 seconds.

const BLITZ_PATH := ["scraper", "bucket_1", "snowplow", "bulldozer"]

var bought_at := {}
var _drama_seen := false
var _tension_peak := 0.0


func _initialize() -> void:
	Finale.blitz = true
	super._initialize()


func _run() -> void:
	while not main.ready_done:
		await process_frame
	bot.process_mode = Node.PROCESS_MODE_ALWAYS
	await bot.frames(10)

	_check_rules()

	main._capture_mouse(true)
	main.finale.enabled = true
	main.events.enabled = true
	vol0 = main.snow.total_volume()
	t0 = bot.game_time()
	print("Blitz snow at start: %.0f m3 (%.0f units), goal %.0f%%, midnight %.0f s" % [
		vol0, vol0 * Catalog.UNITS_PER_M3, main.finale.clear_goal() * 100.0, main.finale.duration()])
	_report_blitz()

	var next := 0
	var limit := Catalog.BLITZ_SECONDS + 20.0
	while elapsed() < limit and not main.finale.done:
		if next < BLITZ_PATH.size() and progress().acorns >= Catalog.price(BLITZ_PATH[next]):
			var to_buy: Array[String] = []
			var cash := progress().acorns
			var idx := next
			while idx < BLITZ_PATH.size() and cash >= Catalog.price(BLITZ_PATH[idx]):
				to_buy.append(BLITZ_PATH[idx])
				cash -= Catalog.price(BLITZ_PATH[idx])
				idx += 1
			await _buy_batch(to_buy)
			next = idx
			continue
		var m: Machine = null
		if main.machines.has("bulldozer"):
			m = main.machines["bulldozer"]
		elif main.machines.has("snowplow"):
			m = main.machines["snowplow"]
		if m != null:
			await _blitz_sweep_trip(m)
		else:
			if not await dig_until_full(40.0):
				print("  could not fill the bucket")
			if main.finale.done:
				break
			await deliver()
			if main.finale.done:
				break
			# Wait briefly for the belt payout if we can buy our next upgrade right away.
			if next < BLITZ_PATH.size() and main.receiver.is_busy():
				await bot.seconds(3.5)
			if next < BLITZ_PATH.size() and progress().acorns >= Catalog.price(BLITZ_PATH[next]):
				continue
			await go_outside()

	_report_blitz()
	print("\n  time   clock   acorns  cleared  owned")
	for r in _rows:
		print(r)
	print("\n  purchases (session s): %s" % [bought_at])
	print("  events fired: %s" % [main.events.fired])
	print("  drama warned: %s, peak tension: %.2f" % [_drama_seen, _tension_peak])
	print("  finale: done=%s won=%s session=%.1f s elapsed=%.1f s clock=%s cleared=%.1f%% close_call=%s" % [
		main.finale.done, main.finale.won, main.finale.time, elapsed(),
		Finale.clock_text(main.finale.end_hours if main.finale.done else main.finale.hours()),
		cleared() * 100.0, MidnightDrama.is_close_call(main.finale)])

	bot.check(bought_at.has("scraper"), "bought Scraper (at %.1f s)" % float(bought_at.get("scraper", -1.0)))
	bot.check(bought_at.has("snowplow"), "bought Wind-up Snowplow (at %.1f s)" % float(bought_at.get("snowplow", -1.0)))
	bot.check(bought_at.has("bulldozer"), "bought Steam Bulldozer (at %.1f s)" % float(bought_at.get("bulldozer", -1.0)))
	bot.check(main.finale.done and main.finale.won, "won Blitz mode before midnight")
	bot.check(main.finale.time >= 85.0 and main.finale.time <= 115.0,
		"Blitz win session time %.1f s is within 85-115 s target" % main.finale.time)
	bot.check(main.events.fired.has("blizzard") and main.events.fired.has("avalanche"),
		"scaled blizzard and avalanche fired in Blitz (%s)" % [main.events.fired])
	bot.check(_drama_seen and _tension_peak > 0.0,
		"Midnight Drama activated in the final stretch (peak tension %.2f)" % _tension_peak)

	Finale.blitz = false
	paused = false
	print("\nchecks: %d, failures: %d" % [bot.checks, bot.failures.size()])
	for f in bot.failures:
		print("FAILED: ", f)
	await Audio.shutdown()
	quit(1 if bot.failures.size() > 0 else 0)


func _check_rules() -> void:
	bot.check(main.is_blitz(), "main is running in Blitz mode")
	bot.check(is_equal_approx(main.finale.duration(), Catalog.BLITZ_SECONDS),
		"Blitz session lasts %.0f s" % main.finale.duration())
	bot.check(main.receiver.acorn_rate == Catalog.acorns_per_unit(true),
		"Blitz furnace rate is %d acorns/unit" % main.receiver.acorn_rate)
	var mid_h: float = Catalog.CLOCK_START_HOUR + (Catalog.BLITZ_SECONDS * 0.5) / main.finale.duration() * (24.0 - Catalog.CLOCK_START_HOUR)
	bot.check(is_equal_approx(mid_h, 20.0), "tower clock runs 4x faster (halfway = 8.00 pm, got %.2f)" % mid_h)
	var ratio := Catalog.BLITZ_SECONDS / Catalog.MIDNIGHT_SECONDS
	for e in Events.SCHEDULE:
		bot.check(is_equal_approx(main.events.scheduled_at(e), float(e["at"]) * ratio),
			"event %s scaled to %.2f s" % [e["id"], main.events.scheduled_at(e)])
	bot.check(main.drama.window() >= 35.0 and main.drama.window() <= 40.0,
		"Blitz Midnight Drama window is %.0f s (35-40 s)" % main.drama.window())
	var f_close := Finale.new()
	f_close.is_blitz = true
	f_close.session_seconds = Catalog.BLITZ_SECONDS
	f_close.won = true
	f_close.time = Catalog.BLITZ_SECONDS - 10.0
	bot.check(MidnightDrama.is_close_call(f_close), "Blitz close win triggers By a whisker")
	f_close.time = Catalog.BLITZ_SECONDS - 40.0
	bot.check(not MidnightDrama.is_close_call(f_close), "Blitz early win is not a close call")
	f_close.free()
	bot.check(Catalog.MIDNIGHT_SECONDS == 480.0 and Catalog.session_seconds(false) == 480.0 and Catalog.acorns_per_unit(false) == 10,
		"Normal mode constants remain untouched")
	main._capture_mouse(true)
	main.finale.enabled = true
	main.tutorial.active = true
	main.tutorial.step = Tutorial.Step.DIG
	bot.check(not main.finale.counting(), "Blitz clock pauses during early tutorial steps")
	main.tutorial.step = Tutorial.Step.CLOCK
	bot.check(main.finale.counting(), "Blitz clock starts counting once the tutorial reaches the clock step")
	main.tutorial.active = false
	main.finale.enabled = false
	# Blitz Co-op must always start the tutorial at match start, even if already seen before.
	var prev_save := Tutorial.save_path
	var tmp_save := "user://blitz_tut_check.cfg"
	Tutorial.save_path = tmp_save
	Tutorial.mark_seen()
	root.get_node("Net").online = true
	bot.check(main.should_start_tutorial(), "Blitz Co-op starts the tutorial at match start even after Tutorial.seen()")
	root.get_node("Net").online = false
	bot.check(not main.should_start_tutorial(), "Solo Blitz respects Tutorial.seen() once completed")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_save))
	Tutorial.save_path = prev_save


func _process(_delta: float) -> bool:
	if main != null and main.drama != null:
		if main.drama._warned:
			_drama_seen = true
		_tension_peak = maxf(_tension_peak, Audio.tension)
	if t0 <= 0.0 and vol0 <= 0.0:
		return false
	if won_at < 0.0 and main.finale.done:
		won_at = main.finale.time
		if main.finale.won:
			print("  >>> WON BLITZ at session %.1f s (elapsed %.1f s, cleared %.1f%%)" % [
				main.finale.time, elapsed(), cleared() * 100.0])
		return false
	if main.finale.done:
		return false
	if elapsed() >= _next_report:
		_report_blitz()
	return false


func _report_blitz() -> void:
	_next_report = (floorf(elapsed() / 15.0) + 1.0) * 15.0
	var owned := []
	for id in BLITZ_PATH:
		if progress().has(id):
			owned.append(id)
	var line := "  %4.0f s  %-7s %6d  %5.1f%%  %s" % [
		main.finale.time, Finale.clock_text(main.finale.hours()), progress().acorns, cleared() * 100.0, ", ".join(owned)]
	_rows.append(line)
	print(line)


func _buy_batch(ids: Array[String]) -> void:
	if main.mode == main.Mode.DRIVE:
		await bot.tap(KEY_E)
		await bot.seconds(0.4)
	if not main.world.is_inside(bot.player().global_position):
		await go_inside()
	await bot.walk_to(marker("ShopCounter"), 0.5, 15.0)
	await bot.tap(KEY_E)
	await bot.seconds(0.5)
	for id in ids:
		main.shop.purchase_requested.emit(id)
		await bot.frames(2)
		if progress().has(id):
			bought_at[id] = main.finale.time
			print("  >>> bought %s at session %.1f s (elapsed %.1f s)" % [id, main.finale.time, elapsed()])
		bot.check(progress().has(id), "bought " + id)
	await bot.shop_key(KEY_ESCAPE)
	await bot.seconds(0.4)
	await go_outside()


func _blitz_sweep_trip(m: Machine) -> void:
	if main.finale.done:
		return
	if main.driving != m:
		await bot.walk_to(m.global_position, main.MACHINE_RANGE - 0.8, 25.0)
		if main.finale.done:
			return
		await bot.frames(2)
		await bot.tap(KEY_E)
		await bot.seconds(0.4)
	if main.driving != m or main.finale.done:
		return
	if not main.snow.in_area(m.global_position.x, m.global_position.z) or m.global_position.z < -12.0:
		await leg(m, marker("MachineParking"), 2.0)
		if main.finale.done:
			return
		await leg(m, LANE_EAST, 2.0)
	if main.finale.done:
		return
	var t_start: float = main.finale.time
	await sweep(m, 60.0)
	if main.finale.done:
		return
	var t_full: float = main.finale.time
	var load := m.hopper
	await to_hatch(m)
	if main.finale.done:
		return
	await bot.frames(2)
	if "Unload" in bot.prompt_texts():
		await bot.tap(KEY_E)
		await bot.frames(3)
	if main.finale.done:
		return
	if BLITZ_PATH.any(func(id): return not progress().has(id) and progress().acorns >= Catalog.price(id)):
		await leg(m, marker("MachineParking"), 2.0)
	print("    %s: scooped %.0f units in %.1f s, unloaded in %.1f s" % [m.id, load, t_full - t_start, main.finale.time - t_full])
