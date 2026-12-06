extends "res://game/tests/finale_test.gd"
## The last minute before midnight, headless:
##   godot --headless --fixed-fps 60 -s res://game/tests/midnight_drama_test.gd
## Ticking, music and snow go up in the last minute, the bell counts the last ten seconds; a win in the last
## 30 seconds says By a whisker, an earlier one does not. With a window and `-- --shots <dir>` it saves frames,
## `--lang ru` for the Russian texts.


func _run() -> void:
	while not main.ready_done:
		await process_frame
	bot.process_mode = Node.PROCESS_MODE_ALWAYS
	var lang := OS.get_cmdline_user_args().find("--lang")
	if lang >= 0:
		TranslationServer.set_locale(OS.get_cmdline_user_args()[lang + 1])
	await bot.frames(10)
	for step in [_last_minute, _restart, _early_win, _restart, _close_win]:
		print("\n== ", step.get_method())
		await step.call()
	Engine.time_scale = 1.0
	print("\nchecks: %d, failures: %d" % [bot.checks, bot.failures.size()])
	for f in bot.failures:
		print("FAILED: ", f)
	paused = false
	await Audio.shutdown()
	quit(1 if bot.failures.size() > 0 else 0)


func _last_minute() -> void:
	var f := finale()
	f.enabled = true
	f.time = Catalog.MIDNIGHT_SECONDS - 90.0
	await bot.seconds(0.5)
	bot.check(Audio.tension == 0.0, "no drama before the last minute")
	f.time = Catalog.MIDNIGHT_SECONDS - 30.0
	await bot.seconds(1.0)
	bot.check(Audio.tension > 0.4, "the last minute builds up (%.2f)" % Audio.tension)
	bot.check(main.fx.storm_on(), "the snow falls thicker")
	bot.check(main.hud._toasts.get_child_count() > 0, "a note says one minute to midnight")
	var bells: int = Audio.counts.get("countdown_bell", 0)
	f.time = Catalog.MIDNIGHT_SECONDS - 4.5
	await bot.seconds(0.6)
	await bot.look_at_point(f.town_face()["pos"])
	await bot.shot("drama_last_seconds")
	bot.check(Audio.counts.get("countdown_bell", 0) - bells >= 6, "the bell counts the last seconds (%d)" % (Audio.counts.get("countdown_bell", 0) - bells))
	var end: float = bot.game_time() + 10.0
	while not f.done and bot.game_time() < end:
		await bot.frames(1)
	bot.check(f.done and not f.won, "midnight still ends it as before")
	bot.check(Audio.tension == 0.0, "the drama stops at midnight")
	bot.check(Audio.counts.get("countdown_bell", 0) - bells == 10, "ten bells in all (%d)" % (Audio.counts.get("countdown_bell", 0) - bells))
	await bot.seconds(main.RESULT_DELAY + 1.0)
	bot.check(main.result != null and main.result.find_child("CloseCall", true, false) == null, "a loss is no close call")


func _restart() -> void:
	main.progress.acorns += 10
	await _play_again()


func _clear_all() -> void:
	var s: SnowField = main.snow
	for k in s.heights.size():
		s.heights[k] = 0.0
	s._tex_dirty = true
	s._shape_dirty = true
	finale()._check = 0.0


func _early_win() -> void:
	var f := finale()
	f.enabled = true
	f.time = Catalog.MIDNIGHT_SECONDS - 45.0
	var close: int = Audio.counts.get("close_call", 0)
	_clear_all()
	await bot.seconds(main.RESULT_DELAY + 1.0)
	bot.check(f.won and main.result != null, "won with 45 seconds left")
	bot.check(main.result != null and main.result.find_child("CloseCall", true, false) == null, "no By a whisker 45 seconds out")
	bot.check(Audio.counts.get("close_call", 0) == close, "no close-call chime")
	await bot.seconds(2.5)
	await bot.shot("drama_early_win")


func _close_win() -> void:
	var f := finale()
	f.enabled = true
	f.time = Catalog.MIDNIGHT_SECONDS - 12.0
	var close: int = Audio.counts.get("close_call", 0)
	_clear_all()
	await bot.seconds(main.RESULT_DELAY + 1.5)
	bot.check(f.won and main.result != null, "won with 12 seconds left")
	var l := main.result.find_child("CloseCall", true, false) as Label if main.result != null else null
	bot.check(l != null and l.text == TranslationServer.translate("By a whisker!"), "the result says By a whisker")
	bot.check(Audio.counts.get("close_call", 0) == close + 1, "the close-call chime plays")
	await bot.seconds(2.5)
	await bot.shot("drama_close_call")
