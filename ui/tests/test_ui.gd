extends SceneTree
## Headless API test: godot --headless --path . --script res://ui/tests/test_ui.gd

var fails := 0

func check(cond: bool, what: String) -> void:
	if not cond:
		fails += 1
		push_error("FAIL: " + what)
	else:
		print("ok   ", what)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# instantiate everything off-tree first: API must not crash before add_child
	var hud: Hud = load("res://ui/hud.tscn").instantiate()
	hud.set_objective("Off tree", 1, 2)
	hud.set_currency(5)
	hud.set_prompts([{"keys": ["E"], "text": "x"}])
	hud.show_notification("off tree")
	hud.set_crosshair(false)
	hud.set_world_marker(true, Vector2(10, 10), "")
	hud.set_hud_visible(false)
	root.add_child(hud)
	hud.set_hud_visible(true)

	for args in [["", 0, 0], ["Collect snow", 0, 10], ["Full", 10, 10], ["Over", 25, 10], ["Neg", -5, 10],
			["Huge", 1e12, 1e13], ["Frac", 2.5, 7.5], ["x".repeat(500), 1, 1], ["Hidden bar", 3, -1]]:
		hud.set_objective(args[0], args[1], args[2])
	check(not hud._obj_row.visible, "max_value <= 0 hides bar")
	hud.set_objective("Collect snow", 3, 10)
	check(hud._obj_row.visible and hud._obj_value.text == "3 / 10", "objective value text")
	for v in [0, 1, 240, 2147483647, 9223372036854775807, -50, 0]:
		hud.set_currency(v)
	check(UiStyle.fmt_int(1234567) == "1,234,567", "fmt_int")
	check(UiStyle.fmt_int(-1200) == "-1,200", "fmt_int negative")
	check(UiStyle.fmt_int(-9223372036854775807 - 1) == "-9,223,372,036,854,775,808", "fmt_int min int")
	for p in [[], [{"keys": [], "text": ""}], [{"keys": ["LMB"], "text": "Dig"}, {"keys": ["RMB"], "text": "Drop snow"}],
			[{"keys": ["UP", "down", "Left", "RIGHT", "esc", "space", "enter", "MMB", "", "F12"], "text": "y".repeat(400)}],
			["not a dict", 5, null], [{"text": "no keys"}], [{"keys": ["Q"]}]]:
		hud.set_prompts(p)
	hud.set_prompts([])
	check(hud._prompts.get_child_count() == 0 or hud._prompts.get_children().all(func(c): return c.is_queued_for_deletion()), "empty prompts hide row")
	for i in 6:
		hud.show_notification("Note %d %s" % [i, "z".repeat(i * 80)], "res://does/not/exist.png" if i % 2 else "")
	hud.show_notification("")
	check(hud._toasts.get_child_count() <= 3, "at most 3 notifications")
	hud.set_crosshair(true, true)
	hud.set_crosshair(true, false)
	hud.set_world_marker(true, Vector2(-1e9, 1e9), "res://missing.png")
	hud.set_world_marker(true, Vector2(640, 360), "res://ui/textures/acorn.png")
	hud.set_world_marker(false)
	hud.set_hud_visible(false)
	hud.set_hud_visible(true)

	# the tower clock, top centre: the day of the party and the time of day
	check(not hud._clock_box.visible, "clock hidden until the game turns it on")
	for a in [[16.0, 0.0, 0], [19.25, 0.42, 1], [23.99, 1.7, 2], [24.0, -1.0, 3], [0.0, 0.5, 40]]:
		hud.set_clock(true, a[0], a[1], a[2])
	hud.set_clock(true, 21.5, 0.826, 1)
	check(hud._clock_box.visible and hud._clock_time.text == "9.30 pm" and hud._clock_day.text == "Day 2" and hud._clock_pct.text == "82%", "clock, day and goal text (%s, %s, %s)" % [hud._clock_time.text, hud._clock_day.text, hud._clock_pct.text])
	hud.set_clock(true, 24.0, 1.0, 0)
	check(hud._clock_time.text == "Midnight" and hud._clock_day.text == "Day 1" and hud._clock_pct.text == "100%", "midnight and a reached goal")
	hud.set_clock(false)
	check(not hud._clock_box.visible, "clock hides")
	check(Finale.clock_text(16.0) == "4.00 pm" and Finale.clock_text(23.0 + 59.0 / 60.0) == "11.59 pm", "clock text")

	# the day cycle: day 14 min from 8 am, evening 4 min, night 6 min, then the next day at 8 am
	check(Finale.clock_text(Finale.hours_of(0.0)) == "8.00 am" and Finale.phase_of(0.0) == "day", "a party starts at 8 am, by day")
	check(Finale.clock_text(Finale.hours_of(840.0)) == "6.00 pm" and Finale.phase_of(840.0) == "evening", "the evening comes at 6 pm")
	check(Finale.clock_text(Finale.hours_of(1080.0)) == "9.00 pm" and Finale.phase_of(1080.0) == "night", "the night comes at 9 pm")
	check(Finale.clock_text(Finale.hours_of(1440.0)) == "8.00 am" and Finale.day_of(1440.0) == 1, "the next day starts at 8 am")
	check(Finale.darkness_of(300.0) == 0.0 and Finale.darkness_of(1300.0) == 1.0, "light by day, dark at night")
	check(Finale.duration_text(2520.0) == "42 min" and Finale.duration_text(7500.0) == "2 h 05 min", "play time text")

	# the result screen of the Christmas morning, a short and a long party
	for days in [1, 3]:
		var won := true
		var rs := ResultScreen.new()
		rs.setup(won, {"seconds": 1380.0 if days == 1 else 3000.0, "days": days, "party": 1 if days == 1 else 4,
			"melted": 1234.5, "earned": 6170, "cleared": 1.0})
		root.add_child(rs)
		await process_frame
		var title := rs.find_child("Title", true, false) as Label
		check(title != null and title.text == "Christmas is saved", "result title (%s)" % [title.text if title else "none"])
		var got := []
		for c in rs.find_child("Stats", true, false).get_children():
			got.append((c as Label).text)
		var want_time := "23 min" if days == 1 else "50 min, day 3"
		var want_team := "1" if days == 1 else "4"
		check(got == ["Time", want_time, "Team", want_team, "Snow melted", "1,235", "Acorns earned", "6,170", "Mice caught", "0",
			"Machines bought", "0"], "result stats %s" % [got])
		rs.queue_free()
	var shop: Shop = load("res://ui/shop.tscn").instantiate()
	check(not shop.is_open(), "shop closed after instantiate")
	shop.open([], 0, {}, "")    # empty catalog off-tree
	shop.close()
	root.add_child(shop)
	var got := {"buy": [], "equip": [], "closed": 0}
	shop.purchase_requested.connect(func(id): got.buy.append(id))
	shop.equip_requested.connect(func(id): got.equip.append(id))
	shop.closed.connect(func(): got.closed += 1)
	var cat := [
		{"id": "shovel", "tab": "tools", "name": "Shovel", "description": "d", "price": 0, "icon": "res://assets/ui/icons/shovel.png", "stats": [{"icon": "volume", "label": "Per scoop", "value": 1}]},
		{"id": "scraper", "tab": "tools", "name": "Scraper", "description": "d".repeat(600), "price": 150, "icon": "res://nope.png", "stats": [{"icon": "unknown", "label": "", "value": ""}]},
		{"id": "bulldozer", "tab": "tools", "name": "N".repeat(300), "description": "", "price": 9223372036854775807, "icon": "", "stats": "bad"},
		{"id": "sled", "tab": "transport", "name": "Sled", "price": 400, "icon": "res://assets/ui/icons/sled.png"},
		{"id": "bucket_1", "tab": "upgrades", "name": "Bigger Bucket I", "price": 250},
		{"id": "weird", "tab": "cosmetics", "name": "Unknown tab goes to tools"},
		"garbage", 42,
	]
	shop.open(cat, 200, {"shovel": true}, "shovel")
	check(shop.is_open(), "open")
	check(shop._row_items.size() == 4, "tools tab has 4 rows (unknown tab folded in)")
	check(shop._selected_id() == "shovel", "starts on equipped item")
	check(shop._state(cat[0]) == "equipped", "equipped state")
	check(shop._state(cat[1]) == "buy", "affordable state")
	check(shop._state(cat[2]) == "poor", "unaffordable state")
	await process_frame
	await create_timer(0.2).timeout
	OS.delay_msec(300)   # the shop ignores the opener key (E) for 250 ms after opening
	_key(KEY_S); _key(KEY_ENTER)
	check(got.buy == ["scraper"], "S + Enter buys scraper")
	_key(KEY_DOWN); _key(KEY_SPACE)
	check(got.buy == ["scraper"], "no purchase when unaffordable")
	shop.refresh(50, {"shovel": true, "scraper": 1}, "shovel")
	_key(KEY_UP); _key(KEY_ENTER)
	check(got.equip == ["scraper"], "Enter on owned tool equips")
	shop.refresh(50, {"shovel": true, "scraper": true}, "scraper")
	check(shop._state(cat[1]) == "equipped", "refresh -> equipped")
	_key(KEY_E)
	check(shop._tab == 1 and shop._row_items.size() == 1, "E -> transport")
	for i in Shop.TABS.size() - 1:
		_key(KEY_E)
	check(shop._tab == 0, "E wraps")
	_key(KEY_Q)
	check(shop._tab == Shop.TABS.size() - 1, "Q wraps back")
	# mouse goes through the pixel SubViewport: click the Buy button of an affordable item
	_key(KEY_E)   # last tab -> back to tools (tab 0)
	shop.refresh(5000, {"shovel": true, "scraper": true}, "scraper")
	shop._catalog[2]["price"] = 10   # make the bulldozer affordable
	shop._set_sel(2)
	shop._rebuild_list(); shop._update_detail(false)
	await process_frame
	await process_frame
	var r: Rect2 = shop._buy.get_global_rect()
	var before: int = got.buy.size()
	_click(r.get_center())
	check(got.buy.size() == before + 1 and got.buy[-1] == "bulldozer", "mouse click on Buy through the SubViewport")
	_click(shop._rows[0].get_global_rect().get_center())
	check(shop._sel == 0, "mouse click selects a row")
	_key(KEY_E); _key(KEY_E)   # upgrades tab
	shop.refresh(999999, {"bucket_1": true}, "")
	check(shop._state(cat[4]) == "owned", "owned non-equippable upgrade")
	for i in 30:
		_key(KEY_S)
	check(shop._sel == shop._row_items.size() - 1, "selection clamps")
	_key(KEY_ESCAPE)
	check(not shop.is_open() and got.closed == 1, "ESC closes and emits closed")
	shop.close()
	check(got.closed == 1, "second close is a no-op")
	# right after opening: E (the opener) is ignored, a quick ESC still closes
	shop.open(cat, 200, {"shovel": true}, "shovel")
	var t0: int = shop._tab
	_key(KEY_E)
	check(shop._tab == t0, "E right after open is ignored")
	_key(KEY_ESCAPE)
	check(not shop.is_open(), "quick ESC right after open closes")
	# objective title shrinks before it is cut
	hud.set_objective("Bring the snow to the workshop", 1, 2)
	var fs: int = hud._obj_title.label_settings.font_size
	check(fs < 32 and fs >= 22, "long objective title steps down a size (%d)" % fs)
	hud.set_objective("Dig", 1, 2)
	check(hud._obj_title.label_settings.font_size == 32, "short title keeps full size")
	# world marker stays out of the HUD corners
	hud.show_notification("zone test")
	hud.set_prompts([{"keys": ["E"], "text": "Place bucket"}])
	await process_frame
	await process_frame
	hud.set_world_marker(true, hud._obj_box.get_rect().get_center(), "")
	var mrect := Rect2(hud._marker.position + Vector2(-26, -72), Vector2(52, 72))
	check(not mrect.intersects(hud._obj_box.get_rect()) and not mrect.intersects(hud._toasts.get_rect()), "marker avoids objective + notifications")
	hud.set_world_marker(true, hud._prompts.get_rect().get_center(), "")
	mrect = Rect2(hud._marker.position + Vector2(-26, -72), Vector2(52, 72))
	check(not mrect.intersects(hud._prompts.get_rect()), "marker avoids key prompts")
	hud.set_world_marker(true, hud._plate.get_rect().get_center(), "")
	mrect = Rect2(hud._marker.position + Vector2(-26, -72), Vector2(52, 72))
	check(not mrect.intersects(hud._plate.get_rect()), "marker avoids acorn plate")
	shop.open([], -5, {}, "")
	check(shop._row_items.is_empty(), "empty catalog")
	_key(KEY_ENTER); _key(KEY_S); _key(KEY_Q)
	shop.refresh(0, {}, "")
	shop.close()

	var prev: Node = load("res://ui/ui_preview.tscn").instantiate()
	root.add_child(prev)
	await process_frame
	for st in prev.STATES:
		prev._apply(st)
		await process_frame
	check(true, "preview states apply")
	await create_timer(0.5).timeout
	print("RESULT: ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	quit(1 if fails else 0)


func _click(pos: Vector2) -> void:
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = pos
		e.global_position = pos
		root.push_input(e, true)


func _key(code: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = true
	root.push_input(e)
	var r := InputEventKey.new()
	r.physical_keycode = code
	r.keycode = code
	r.pressed = false
	root.push_input(r)
