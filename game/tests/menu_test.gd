extends SceneTree
## Headless check of the main menu: it builds, keyboard moves the selection, settings change and persist,
## and "Play" opens the game scene.
##   godot --headless -s res://game/tests/menu_test.gd

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1


func key(action: String) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	Input.parse_input_event(e)


func _initialize() -> void:
	_run()


func _run() -> void:
	var menu = load("res://scenes/menu.tscn").instantiate()
	root.add_child(menu)
	for i in 10:
		await process_frame
	check(menu._screen == "main" and menu._rows.size() >= 3, "main screen has entries")
	check(menu._sel == 0, "Play is selected first")
	key("ui_down")
	await process_frame
	await process_frame
	check(menu._sel == 1, "Down moves to Co-op")
	key("ui_accept")
	await process_frame
	await process_frame
	check(menu._screen == "coop", "Enter opens the co-op screen")
	key("ui_cancel")
	await process_frame
	await process_frame
	check(menu._screen == "main", "Esc goes back")
	menu.show_screen("settings")
	var before: float = GameSettings.get_value("music")
	menu._sel = 0
	menu._change(-1)
	check(is_equal_approx(GameSettings.get_value("music"), clampf(before - 0.1, 0.0, 1.0)), "Left lowers music")
	var cfg := ConfigFile.new()
	check(cfg.load(GameSettings.PATH) == OK and is_equal_approx(cfg.get_value("settings", "music"), GameSettings.get_value("music")), "settings saved")
	menu._change(1)
	menu.show_screen("main")
	menu._sel = 0
	menu._choose()
	for i in 30:
		await process_frame
	check(current_scene != null and current_scene.scene_file_path == "res://scenes/main.tscn", "Play opens the game")
	var game = current_scene
	while not game.ready_done:
		await process_frame
	# A save with a sled and a snowplow comes back with both in the world.
	var had := FileAccess.file_exists(Progress.SAVE_PATH)
	var backup := FileAccess.get_file_as_string(Progress.SAVE_PATH) if had else ""
	var pr := Progress.new()
	pr.acorns = 1234
	pr.owned["sled"] = true
	pr.owned["snowplow"] = true
	pr.owned["scraper"] = true
	pr.equipped = "scraper"
	pr.save()
	game._restore_progress()
	check(game.progress.acorns == 1234 and game.progress.equipped == "scraper", "saved wallet and tool restored")
	check(game.sled != null and game.machines.has("snowplow"), "saved sled and snowplow are back in the town")
	if had:
		var f := FileAccess.open(Progress.SAVE_PATH, FileAccess.WRITE)
		f.store_string(backup)
		f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Progress.SAVE_PATH))
	await Audio.shutdown()
	print("\nchecks done, failures: %d" % fails)
	quit(1 if fails > 0 else 0)
