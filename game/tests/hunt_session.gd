extends SceneTree
## Bug hunt: main menu, intro, result screen, Play again / Main menu, state between sessions. Real scene changes
## (the menu is the current scene, like in the game).
##   godot --headless --fixed-fps 60 -s res://game/tests/hunt_session.gd

var fails := 0
var checks := 0


func check(ok: bool, what: String) -> bool:
	checks += 1
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1
	return ok


func wait_frames(n: int) -> void:
	for i in n:
		await process_frame


func wait_s(t: float) -> void:
	await wait_frames(int(ceil(t * 60.0)))


func key(code: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = pressed
	Input.parse_input_event(e)


func tap(code: Key) -> void:
	key(code, true)
	key(code, false)
	await wait_frames(3)


func game() -> Node:
	var s := current_scene
	if s != null and s.get_script() == load("res://game/main.gd"):
		return s
	return null


func wait_game() -> Node:
	for i in 600:
		var g := game()
		if g != null and g.ready_done:
			return g
		await process_frame
	return null


func orphans() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))


func nodes() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var menu: Node = load("res://scenes/menu.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	await wait_frames(10)

	print("\n== menu_keyboard_coop")
	await tap(KEY_DOWN)
	await tap(KEY_ENTER)
	check(menu._screen == "coop", "Down+Enter opens Co-op")
	for rep in 3:
		await tap(KEY_UP)
		var ne: LineEdit = menu._name_edit
		print("  rep %d: after Up sel=%d name focus=%s editing=%s" % [rep, menu._sel, ne.has_focus(), ne.is_editing()])
		await tap(KEY_DOWN)
		print("  rep %d: after Down sel=%d name focus=%s editing=%s code focus=%s" % [rep, menu._sel, ne.has_focus(), ne.is_editing(), menu._code_edit.has_focus()])
		if rep == 0:
			check(not menu._code_edit.has_focus() or menu._sel == 3, "the Code field is focused only when its row is selected (sel=%d)" % menu._sel)
		check(menu._sel == 1, "rep %d: Down from the Name field moves the selection to Find a game (sel=%d)" % [rep, menu._sel])
		if menu._sel != 1:
			await tap(KEY_DOWN)
			print("  rep %d: after a 2nd Down sel=%d" % [rep, menu._sel])
		menu._select(1)
		await wait_frames(2)
	menu._select(3)    # Join by code: the Code field
	await wait_frames(2)
	print("  before Esc on Code: sel=%d code focus=%s" % [menu._sel, menu._code_edit.has_focus()])
	await tap(KEY_ESCAPE)
	check(menu._screen == "main", "Esc with the Code field selected goes back (screen=%s)" % menu._screen)
	if menu._screen == "main":
		await tap(KEY_DOWN)
		await tap(KEY_ENTER)
	await tap(KEY_UP)
	await wait_frames(2)
	print("  before Esc: sel=%d name focus=%s editing=%s" % [menu._sel, menu._name_edit.has_focus(), menu._name_edit.is_editing()])
	await tap(KEY_ESCAPE)
	check(menu._screen == "main", "Esc with the Name field selected goes back to the main screen (screen=%s)" % menu._screen)
	if menu._screen != "main":
		await tap(KEY_ESCAPE)
		print("  after a second Esc: screen=%s" % menu._screen)
		menu.show_screen("main")
		await wait_frames(2)

	print("\n== menu_play_twice")
	menu._sel = 0
	menu._refresh()
	menu._choose()
	menu._choose()     # a double press in the same frame
	await wait_frames(3)
	var g := await wait_game()
	if not check(g != null, "Play opens the game"):
		quit(1)
		return
	var mains := 0
	for c in root.get_children():
		if c.get_script() == load("res://game/main.gd"):
			mains += 1
	check(mains == 1, "one game under the root after a double Play (%d)" % mains)
	await wait_frames(10)
	var orph0 := orphans()
	var nodes0 := nodes()
	print("  nodes %d, orphans %d" % [nodes0, orph0])

	print("\n== intro_esc")
	var env_start: Color = g._env_out.get("ambient", Color.BLACK)
	var fog_start: Color = g._env_out.get("fog", Color.BLACK)
	g._start_intro()
	await wait_frames(5)
	check(paused, "the story pauses the town")
	await tap(KEY_ESCAPE)
	check(not paused, "Esc skips the story and unpauses")
	check(g.mouse_captured, "the mouse is captured after the story")
	await wait_s(0.5)
	check(g.mouse_captured, "the Esc that skipped the story did not also free the mouse")

	print("\n== warmth_then_play_again")
	g._apply_warmth(1.0)      # standing in the workshop when the session ends
	g.progress.acorns = 777
	var f: Finale = g.finale
	f.enabled = true
	f.time = Catalog.MIDNIGHT_SECONDS - 0.05
	var strikes0: int = Audio.counts.get("clock_strike", 0)
	await wait_frames(10)
	check(f.done and not f.won, "midnight ends the session")
	await wait_s(g.RESULT_DELAY + 0.3)
	check(g.result != null and paused, "the result screen is up and paused")
	var old_id := g.get_instance_id()
	await create_timer(0.8, true, false, true).timeout   # the result screen ignores keys for its first 0.7 s
	await tap(KEY_ENTER)        # Play again, as soon as the screen is up
	g = null
	f = null
	await wait_frames(5)
	var g2 := await wait_game()
	if not check(g2 != null and g2.get_instance_id() != old_id, "Play again starts a fresh game"):
		quit(1)
		return
	var strikes_at_start: int = Audio.counts.get("clock_strike", 0)
	print("  strikes before the new session %d" % (strikes_at_start - strikes0))
	await wait_s(11.0)
	var late: int = Audio.counts.get("clock_strike", 0) - strikes_at_start
	check(late == 0, "no midnight strikes in the new session (%d struck, Audio node live: %s)" % [late, Audio._inst != null])
	check(not paused and Engine.time_scale == 1.0, "not paused, normal time scale")
	check(g2.progress.acorns == 0 and g2.finale.time < 12.0 and not g2.finale.done, "acorns 0, clock restarted")
	var amb2: Color = g2._env_out.get("ambient", Color.BLACK)
	var fog2: Color = g2._env_out.get("fog", Color.BLACK)
	check(amb2.is_equal_approx(env_start) and fog2.is_equal_approx(fog_start),
		"night lighting is the same as in the first session (ambient %s vs %s, fog %s vs %s)" % [amb2, env_start, fog2, fog_start])
	check(g2._env.ambient_light_color.is_equal_approx(env_start) or g2._warmth > 0.0,
		"outdoors the environment is the night one (%s)" % g2._env.ambient_light_color)

	print("\n== esc_to_menu_during_result_delay")
	var f2: Finale = g2.finale
	f2.enabled = true
	f2.time = Catalog.MIDNIGHT_SECONDS - 0.05
	await wait_frames(10)
	check(f2.done, "session 2 over")
	f2 = null
	await tap(KEY_ESCAPE)        # frees the mouse
	await wait_s(0.4)
	await tap(KEY_ESCAPE)        # to the menu, before the result screen
	g2 = null
	await wait_s(4.0)
	check(current_scene != null and current_scene.scene_file_path == "res://scenes/menu.tscn", "back in the menu (%s)" % current_scene)
	check(not paused, "the menu is not paused")
	var stray := 0
	for c in root.get_children():
		if c is ResultScreen:
			stray += 1
	check(stray == 0, "no result screen in the menu")

	print("\n== cycles")
	for k in 3:
		await tap(KEY_ENTER)        # Play (first entry)
		var gg := await wait_game()
		if not check(gg != null, "cycle %d: Play from the menu with Enter" % k):
			break
		check(gg._env_out.get("ambient", Color.BLACK).is_equal_approx(env_start), "cycle %d: night lighting intact" % k)
		await wait_frames(20)
		await tap(KEY_ESCAPE)
		await wait_s(0.4)
		await tap(KEY_ESCAPE)
		gg = null
		await wait_frames(30)
		check(current_scene != null and current_scene.scene_file_path == "res://scenes/menu.tscn", "cycle %d: Esc Esc returns to the menu" % k)
	await wait_frames(30)
	print("  nodes %d (was %d with a game), orphans %d (was %d)" % [nodes(), nodes0, orphans(), orph0])
	check(orphans() <= orph0 + 5, "no orphan nodes pile up over sessions")

	print("\nchecks: %d, failures: %d" % [checks, fails])
	await Audio.shutdown()
	quit(1 if fails > 0 else 0)
