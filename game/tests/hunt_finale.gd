extends "res://game/tests/play_test.gd"
## Bug hunt: the finale and the tower clock (headless).
##   godot --headless --fixed-fps 60 -s res://game/tests/hunt_finale.gd
## Every check states the CORRECT behaviour: a FAIL is a bug.

var _ended_count := 0


func _run() -> void:
	while not main.ready_done:
		await process_frame
	bot.process_mode = Node.PROCESS_MODE_ALWAYS
	await bot.frames(10)
	for step in [_h_mouse_free_clock, _h_clock_then_map, _h_midnight_map_open_then_replay, _h_midnight_driving,
			_h_free_during_delay]:
		print("\n== ", step.get_method())
		await step.call()
	Engine.time_scale = 1.0
	print("\nchecks: %d, failures: %d" % [bot.checks, bot.failures.size()])
	for f in bot.failures:
		print("FAILED: ", f)
	paused = false
	await bot.seconds(14.0)
	await Audio.shutdown()
	quit(1 if bot.failures.size() > 0 else 0)


func fin() -> Finale:
	return main.finale


func _fresh_after(old_id: int) -> Node:
	var end: float = bot.game_time() + 10.0
	var main_script := load("res://game/main.gd")
	while bot.game_time() < end:
		await bot.frames(1)
		for c in root.get_children():
			if c.get_instance_id() != old_id and c.get_script() == main_script and not c.is_queued_for_deletion():
				return c
	return null


## H1: Esc frees the mouse ("Click to play / Main menu" on the HUD): does the midnight clock keep running?
func _h_mouse_free_clock() -> void:
	fin().enabled = true
	fin().time = 100.0
	main._capture_mouse(false)
	await bot.frames(3)
	print("  prompts while free: ", main._last_prompts)
	var t0: float = fin().time
	await bot.seconds(3.0)
	print("  clock advanced %.2f s while the mouse was free" % (fin().time - t0))
	bot.check(fin().time - t0 < 0.1, "H1 the clock does not run while the HUD says 'Click to play' (ran %.2f s)" % (fin().time - t0))
	main._capture_mouse(true)
	await bot.frames(3)


## H2: T held, then M: the map opens and the clock look ends; may the player walk under the open map?
func _h_clock_then_map() -> void:
	main._capture_mouse(true)
	bot.key(KEY_T, true)
	await bot.seconds(1.2)
	bot.check(main.clock_looking, "T is looking at the clock")
	await bot.tap(KEY_M)
	await bot.frames(3)
	bot.check(main.snow_map.is_open(), "M opened the map while T was held")
	var p0: Vector3 = bot.player().global_position
	bot.key(KEY_W, true)
	await bot.seconds(1.0)
	bot.key(KEY_W, false)
	bot.key(KEY_T, false)
	var moved: float = bot.xz_dist(bot.player().global_position, p0)
	print("  controls_enabled=%s, moved %.2f m with the map open" % [bot.player().controls_enabled, moved])
	bot.check(moved < 0.05, "H2 the player stands still while the map is open (moved %.2f m)" % moved)
	await bot.tap(KEY_M)
	await bot.frames(3)


## H3: midnight with the map open; one ending only; then Play again: do the twelve strokes leak into the new session?
func _h_midnight_map_open_then_replay() -> void:
	var f := fin()
	f.enabled = true
	_ended_count = 0
	f.ended.connect(func(_w): _ended_count += 1)
	await bot.tap(KEY_M)
	bot.check(main.snow_map.is_open(), "map open before midnight")
	f.time = Catalog.MIDNIGHT_SECONDS - 0.5
	var end: float = bot.game_time() + 5.0
	while not f.done and bot.game_time() < end:
		await bot.frames(1)
	await bot.frames(2)
	bot.check(f.done and not f.won, "midnight lost")
	bot.check(not main.snow_map.is_open(), "the map closes at midnight")
	await bot.seconds(main.RESULT_DELAY + 0.5)
	bot.check(_ended_count == 1, "exactly one ending (%d)" % _ended_count)
	bot.check(main.result != null and paused, "the result screen is up")
	var old_id: int = main.get_instance_id()
	var strikes_before: int = Audio.counts.get("clock_strike", 0)
	await create_timer(0.8, true, false, true).timeout   # the result screen ignores keys for its first 0.7 s
	await bot.tap(KEY_ENTER)    # Play again, ~3.3 s after midnight
	var fresh: Node = await _fresh_after(old_id)
	if not bot.check(fresh != null, "Play again made a new session"):
		return
	main = fresh
	bot.main = fresh
	while not main.ready_done:
		await process_frame
	var strikes_at_start: int = Audio.counts.get("clock_strike", 0)
	print("  strikes between Play again and the new session ready: %d" % (strikes_at_start - strikes_before))
	await bot.seconds(11.0)
	var leaked: int = Audio.counts.get("clock_strike", 0) - strikes_before
	print("  new session clock %s, %d midnight strikes played after Play again" % [Finale.clock_text(fin().hours()), leaked])
	bot.check(leaked == 0, "H3 no midnight strikes in the new session (%d leaked)" % leaked)


## H4: midnight while driving a machine with W held.
func _h_midnight_driving() -> void:
	var f := fin()
	f.enabled = true
	main.progress.acorns = Catalog.price("snowplow")
	main._on_purchase_requested("snowplow")
	var m: Machine = main.machines.get("snowplow")
	if not bot.check(m != null, "snowplow bought"):
		return
	main._enter_machine(m)
	await bot.frames(3)
	bot.key(KEY_W, true)
	await bot.seconds(1.0)
	f.time = Catalog.MIDNIGHT_SECONDS - 0.3
	var end: float = bot.game_time() + 5.0
	while not f.done and bot.game_time() < end:
		await bot.frames(1)
	await bot.seconds(1.0)
	var p0: Vector3 = m.global_position
	await bot.seconds(0.5)
	var drift: float = bot.xz_dist(m.global_position, p0)
	print("  after midnight: mode=%d driven=%s drift %.2f m in 0.5 s, prompts %s" % [main.mode, m.driven, drift, main._last_prompts])
	bot.check(drift < 0.05, "H4 the machine stops at midnight (moved %.2f m)" % drift)
	bot.key(KEY_W, false)
	await bot.seconds(main.RESULT_DELAY)
	bot.check(main.result != null, "the result screen is up after midnight in a machine")
	var old_id: int = main.get_instance_id()
	await bot.tap(KEY_ENTER)
	var fresh: Node = await _fresh_after(old_id)
	if not bot.check(fresh != null, "Play again from a machine"):
		return
	main = fresh
	bot.main = fresh
	while not main.ready_done:
		await process_frame
	await bot.frames(5)
	bot.check(main.mode == main.Mode.WALK and main.player.controls_enabled, "the new session starts on foot")


## H5: the session ends, the player leaves (Esc Esc -> menu) during RESULT_DELAY: the awaiting coroutine on a freed main.
func _h_free_during_delay() -> void:
	var f := fin()
	f.enabled = true
	f.time = Catalog.MIDNIGHT_SECONDS - 0.2
	var end: float = bot.game_time() + 5.0
	while not f.done and bot.game_time() < end:
		await bot.frames(1)
	await bot.seconds(1.0)
	print("  H5 freeing main 1 s after midnight (what _to_menu does), watch stderr for 'class instance is gone'")
	main.queue_free()
	await bot.seconds(3.8)
	print("  H5 done; paused=%s" % paused)
	bot.check(not paused, "H5 leaving during the midnight pause does not leave the tree paused")
