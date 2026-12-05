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
	var menu: MainMenu = load("res://scenes/menu.tscn").instantiate()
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
	await Audio.shutdown()
	print("\nchecks done, failures: %d" % fails)
	quit(1 if fails > 0 else 0)
