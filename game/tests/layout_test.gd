extends SceneTree
## UI at other window sizes (web build). Headless, run once per --resolution:
##   godot --headless --path . --resolution 1024x768 --fixed-fps 60 -s res://game/tests/layout_test.gd
## For the menu (main, co-op, settings), the HUD with everything up, the map, the shop and the result screen it checks:
##   - every visible label / panel / button / text field lies inside the visible canvas,
##   - visible labels of different widgets do not overlap,
##   - each pixel_root SubViewport covers the whole window (size_2d_override == container size),
##   - a click with a free mouse reaches the game (nothing in the HUD/map eats it) and captures the mouse.

var fails := 0
var notes: Array[String] = []


func check(ok: bool, what: String) -> bool:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1
	return ok


## Headless ignores --resolution (the window stays 64x64), so the root viewport is sized by hand, like a browser
## canvas would be. Sizes: --resolution WxH, or `-- --sizes 1280x720,1920x1080,...` for several in one run.
var sizes: Array[Vector2i] = []


func _initialize() -> void:
	var args := OS.get_cmdline_args()
	var ua := OS.get_cmdline_user_args()
	var i := ua.find("--sizes")
	if i >= 0 and i + 1 < ua.size():
		for t in ua[i + 1].split(","):
			sizes.append(Vector2i(int(t.split("x")[0]), int(t.split("x")[1])))
	else:
		var j := args.find("--resolution")
		var t := args[j + 1] if j >= 0 and j + 1 < args.size() else "1280x720"
		sizes.append(Vector2i(int(t.split("x")[0]), int(t.split("x")[1])))
	_all.call_deferred()


func _all() -> void:
	var total := 0
	for sz in sizes:
		root.size = sz
		await frames(2)
		print("\n========== window ", sz)
		fails = 0
		notes.clear()
		await _run()
		total += fails
	print("\nALL SIZES: failures: %d" % total)
	await Audio.shutdown()
	quit(1 if total > 0 else 0)


func frames(n := 1) -> void:
	for i in n:
		await process_frame


func _vis() -> Rect2:
	return root.get_visible_rect()


## Effective visibility: in the tree, visible, and not faded out (modulate along the chain).
func _shown(c: CanvasItem) -> bool:
	if not c.is_visible_in_tree():
		return false
	var n: Node = c
	var a := 1.0
	while n != null:
		if n is CanvasItem:
			a *= (n as CanvasItem).modulate.a * ((n as CanvasItem).self_modulate.a if n == c else 1.0)
		if n is CanvasLayer:
			if not (n as CanvasLayer).visible:
				return false
			break
		n = n.get_parent()
	return a > 0.05


func _items(top: Node) -> Array:
	var out := []
	for n in top.find_children("*", "Control", true, false):
		var c := n as Control
		if not _shown(c):
			continue
		if c is Label and (c as Label).text.strip_edges() != "":
			out.append(c)
		elif c is LineEdit or c is Button:
			out.append(c)
		elif c is PanelContainer:
			out.append(c)
	return out


func _desc(c: Control) -> String:
	var t := ""
	if c is Label:
		t = "'%s'" % (c as Label).text.left(30)
	return "%s %s %s" % [c.get_class(), t, c.get_global_rect()]


func _check_inside(screen: String, top: Node) -> void:
	var vis := _vis().grow(1.0)
	var bad := []
	for c in _items(top):
		var r: Rect2 = (c as Control).get_global_rect()
		if r.size.x <= 0 or r.size.y <= 0:
			continue
		if not vis.encloses(r):
			bad.append(_desc(c))
	check(bad.is_empty(), "%s: everything inside the %s canvas %s" % [screen, _vis().size, bad])


## Labels of unrelated widgets must not overlap (a label inside a panel is not an overlap with that panel).
func _check_overlap(screen: String, tops: Array) -> void:
	var labels := []
	for t in tops:
		for c in _items(t):
			if c is Label:
				labels.append(c)
	var bad := []
	for i in labels.size():
		for j in range(i + 1, labels.size()):
			var a: Control = labels[i]
			var b: Control = labels[j]
			if a.is_ancestor_of(b) or b.is_ancestor_of(a):
				continue
			var ra := a.get_global_rect().grow(-2.0)
			var rb := b.get_global_rect().grow(-2.0)
			if ra.intersects(rb):
				bad.append("%s  x  %s" % [_desc(a), _desc(b)])
	check(bad.is_empty(), "%s: no overlapping labels %s" % [screen, bad])


## Truncated texts (ellipsis / clip) are worth a note, not a failure.
func _note_clipped(screen: String, top: Node) -> void:
	for c in _items(top):
		if c is Label:
			var l := c as Label
			if l.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING or l.clip_text:
				var fs := l.label_settings.font_size if l.label_settings else 16
				var f: Font = l.label_settings.font if l.label_settings and l.label_settings.font else l.get_theme_font("font")
				var w := f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				if l.autowrap_mode == TextServer.AUTOWRAP_OFF and w > l.size.x + 1:
					notes.append("%s: clipped %s (needs %.0f)" % [screen, _desc(l), w])


func _check_pixel_views(screen: String, top: Node) -> void:
	for n in top.find_children("PixelView", "SubViewportContainer", true, false):
		var box := n as SubViewportContainer
		if not box.is_visible_in_tree():
			continue
		var vp := box.get_child(0) as SubViewport
		var ok := box.get_global_rect().encloses(_vis()) and Vector2(vp.size_2d_override) == box.size.round()
		check(ok, "%s: pixel view covers the window (box %s, vp %s, override %s, canvas %s)" % [screen, box.get_global_rect(),
			vp.size, vp.size_2d_override, _vis().size])


func _screen(screen: String, top: Node, extra_tops := []) -> void:
	_check_pixel_views(screen, top)
	_check_inside(screen, top)
	_check_overlap(screen, [top] + extra_tops)
	_note_clipped(screen, top)


func _run() -> void:
	print("root size %s, visible canvas %s, content scale %s / %s" % [root.size,
		_vis().size, root.content_scale_size, root.content_scale_factor])
	# ---------------------------------------------------------------- menu
	var menu = load("res://scenes/menu.tscn").instantiate()
	root.add_child(menu)
	await frames(10)
	for s in ["main", "coop", "settings"]:
		menu.show_screen(s)
		await frames(4)
		_screen("menu/" + s, menu)
	# the co-op status line ("Could not reach the lobby..."), the longest one
	menu.show_screen("coop")
	menu._status.text = "Could not reach the lobby service. Check the connection and try again."
	await frames(3)
	_screen("menu/coop+status", menu)
	menu.queue_free()
	await frames(3)

	# ---------------------------------------------------------------- game HUD
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	while not main.ready_done:
		await process_frame
	await frames(10)
	var hud: Hud = main.hud
	main.finale.enabled = true
	main.tutorial.start(0.0)
	await frames(30)
	hud.show_notification("The bucket is full. Bring it to the workshop! A long one to wrap over the lines.", Catalog.icon_path("bucket_1"))
	hud.show_notification("+1234 acorns", Catalog.icon_path("acorn"))
	main._capture_mouse(false)   # "Click to play" + "Main menu" prompts too
	await frames(20)
	print("  hud items checked: ", _items(hud).size())
	# the clock on top with the tutorial note (step CLOCK), then with the longest objective after the tutorial
	main.tutorial.step = Tutorial.Step.BUY
	main.finale.time = Catalog.DAY_SECONDS * 2.0 + 600.0      # day 3, 3.08 pm
	await frames(30)
	_screen("hud+clock+note", hud)
	main.tutorial.active = false
	main.tutorial._card.dismiss()
	main._capture_mouse(true)
	await frames(40)
	hud.set_objective("Unload at the hatch", 1234, 1500)
	await frames(5)
	print("  clock visible: ", hud._clock_box.visible, " ", hud._clock_box.get_global_rect(), " objective ", hud._obj_box.get_global_rect())
	_screen("hud+clock+objective", hud)
	main.finale.time = 0.0
	main.tutorial.active = true
	main.tutorial.step = Tutorial.Step.DIG
	main._capture_mouse(false)
	await frames(10)
	# a browser window resized mid-game (canvasResizePolicy 2 follows the page): the HUD must follow
	var keep := root.size
	for live in [Vector2i(1024, 768), Vector2i(2560, 1080), keep]:
		root.size = live
		await frames(6)
		_screen("hud/live-resize %s" % live, hud)
	print("  prompts: ", main._last_prompts)
	_screen("hud", hud)

	# a click with a free mouse must reach the game and capture it
	var c := _vis().get_center()
	for at in [c, Vector2(c.x, _vis().size.y - 40), Vector2(80, 80)]:
		main._capture_mouse(false)
		main._esc_block = 0.0
		await frames(2)
		_click(at)
		await frames(3)
		check(main.mouse_captured, "hud: click at %s captures the mouse" % at)
		main._click_consumed = false

	# the "Click to play / ESC Main menu" state (mouse freed by Esc, tab switch, lost pointer lock) looks like a pause:
	# does the tower clock stop there? (it does stop in the shop)
	main.tutorial.active = false
	main._capture_mouse(false)
	var t0: float = main.finale.time
	for i in 120:
		await process_frame
	var ran: float = main.finale.time - t0
	check(ran < 0.1, "freed mouse ('Click to play'): the tower clock waits (ran %.2f s)" % ran)
	main._capture_mouse(true)

	# ---------------------------------------------------------------- map
	main.snow_map.open()
	await frames(20)
	_screen("map", main.snow_map, [hud])
	main._capture_mouse(false)
	await frames(2)
	_click(c)
	await frames(3)
	check(main.mouse_captured, "map: a click on the open map captures the mouse")
	main.snow_map.close()
	await frames(5)

	# ---------------------------------------------------------------- shop
	main.open_shop()
	await frames(40)
	_screen("shop", main.shop)
	main.shop.visible = false
	main._on_shop_closed()
	await frames(5)

	# ---------------------------------------------------------------- result
	for days in [1, 12]:
		var won := true
		var res := ResultScreen.new()
		res.setup(won, {"seconds": 1380.0 if days == 1 else 16500.0, "days": days, "party": 16 if days > 1 else 1,
			"melted": 123456.0, "earned": 98765, "cleared": 1.0})
		root.add_child(res)
		await frames(60)
		_screen("result/day%d" % days, res)
		res.queue_free()
		await frames(2)

	print("\nnotes:")
	for n in notes:
		print("  ", n)
	print("\nchecks done at %s, failures: %d" % [_vis().size, fails])
	main.queue_free()
	await frames(5)


func _click(at: Vector2) -> void:
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = at
		e.global_position = at
		root.push_input(e)
