class_name MainMenu
extends Node
## The start screen: the live 3D town behind, the game title and a column of entries on the left (see
## References/03_main_menu.webp). Mouse and keyboard: Up/Down or hover to pick, Enter or click to choose,
## Left/Right to change a setting, Esc to go back. Screens: main, coop, settings.

const GAME_SCENE := "res://scenes/main.tscn"

const COL_X := 72.0          # left edge of the menu column, canvas units (1280x720)
const TITLE_Y := 40.0
const LIST_Y := 300.0
const ROW_H := 60.0
const ROW_W := 300.0
const ITEM_SIZE := 30
const C_PLATE := Color("8f1f29")
const C_PLATE_LO := Color("4a1018")

const SFX := {"move": "ui_move", "open": "ui_open", "close": "ui_close", "deny": "ui_deny"}

var _ui: Control
var _list: Control
var _arrow: Polygon2D
var _status: Label
var _rows: Array = []        # [{node, label, value, kind, do, key}]
var _sel := 0
var _screen := "main"
var _name_edit: LineEdit
var _code_edit: LineEdit
var _panel: PanelContainer   # party members / found parties, right of the column
var _rooms: Array = []       # last list from the lobby service


func _ready() -> void:
	if Net.is_server_process():
		return   # the lobby and room servers switch to their own scene
	if OS.get_cmdline_user_args().has("--bench"):
		GameSettings.load_and_apply()
		if OS.get_cmdline_user_args().has("--low"):
			GameSettings.values["quality"] = "low"
		get_tree().change_scene_to_file.call_deferred(GAME_SCENE)
		return
	GameSettings.load_and_apply()
	var back := MenuBackdrop.new()
	back.name = "Backdrop"
	add_child(back)
	var layer := CanvasLayer.new()
	layer.layer = 10
	# Build the pixel view before the layer enters the tree: its first resize sets the canvas size.
	_ui = UiStyle.pixel_root(layer, Control.MOUSE_FILTER_PASS)
	_build_shade()
	_build_title()
	_list = Control.new()
	_list.position = Vector2(COL_X, LIST_Y)
	_list.mouse_filter = Control.MOUSE_FILTER_PASS
	_ui.add_child(_list)
	_arrow = Polygon2D.new()
	_arrow.polygon = PackedVector2Array([Vector2(0, 0), Vector2(14, 10), Vector2(0, 20)])
	_arrow.color = UiStyle.C_BRASS_HI
	_list.add_child(_arrow)
	_status = UiStyle.label("", UiStyle.text("medium"), 20, UiStyle.C_DIM)
	_status.position = Vector2(COL_X + 16, 660)
	_ui.add_child(_status)
	_panel = PanelContainer.new()
	_panel.position = Vector2(600, LIST_Y - 8)
	_panel.custom_minimum_size = Vector2(380, 0)
	_panel.add_theme_stylebox_override("panel", UiStyle.box("panel", 26, Vector4(26, 22, 26, 22)))
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = false
	_ui.add_child(_panel)
	add_child(layer)
	_start_sounds()
	Net.lobby_reply.connect(_on_lobby_reply)
	Net.party_changed.connect(_on_party_changed)
	Net.game_starting.connect(_on_game_starting)
	Net.session_ended.connect(_on_session_ended)
	if Net.online:
		Net.leave()   # back from an online game
	if Net.last_error != "":
		show_screen("coop")
		_status.text = tr(Net.last_error)
		Net.last_error = ""
	else:
		show_screen("main")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _exit_tree() -> void:
	if Net.lobby_reply.is_connected(_on_lobby_reply):
		Net.lobby_reply.disconnect(_on_lobby_reply)
	if Net.party_changed.is_connected(_on_party_changed):
		Net.party_changed.disconnect(_on_party_changed)
	if Net.game_starting.is_connected(_on_game_starting):
		Net.game_starting.disconnect(_on_game_starting)
	if Net.session_ended.is_connected(_on_session_ended):
		Net.session_ended.disconnect(_on_session_ended)


# ------------------------------------------------------------------ layout
func _build_shade() -> void:
	var g := Gradient.new()
	g.set_color(0, Color(0.06, 0.04, 0.09, 0.78))
	g.set_color(1, Color(0.06, 0.04, 0.09, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(1, 0)
	gt.width = 64
	gt.height = 4
	var shade := TextureRect.new()
	shade.texture = gt
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	# full height whatever the window shape (a tall browser window is more than 720 units high)
	shade.anchor_bottom = 1.0
	shade.offset_left = 0
	shade.offset_top = 0
	shade.offset_right = 640
	shade.offset_bottom = 0
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(shade)


## Two-line title from the project name ("Christmas Shovel", or "Title: Subtitle"), framed by brass flourishes.
func _build_title() -> void:
	var full := str(ProjectSettings.get_setting("application/config/name", "Christmas Shovel"))
	var parts := full.split(":", false, 1)
	var top := parts[0].strip_edges()
	var sub := parts[1].strip_edges() if parts.size() > 1 else ""
	var box := VBoxContainer.new()
	box.position = Vector2(COL_X - 8, TITLE_Y)
	box.add_theme_constant_override("separation", 0)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(box)
	# the brass lines span the title: 440 for the old two-line name, wider for a long one-line name
	var w := maxf(440.0, UiStyle.display().get_string_size(top, HORIZONTAL_ALIGNMENT_LEFT, -1, 76).x + 30.0)
	box.add_child(_flourish(true, w))
	box.add_child(UiStyle.label(top, UiStyle.display(), 76, UiStyle.C_TEXT))
	if sub != "":
		var s := UiStyle.label(sub, UiStyle.display(), 46, UiStyle.C_TEXT)
		s.position.x = 24
		box.add_child(s)
	box.add_child(_flourish(false, w))


## A brass line with a diamond in the middle and dots at the ends; the top one carries a small star.
func _flourish(top: bool, w := 440.0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(w, 28)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var y := 14.0
	var cx := roundf(w * 0.5)
	for seg in [[40.0, cx - 24.0], [cx + 24.0, w - 40.0]]:
		var line := ColorRect.new()
		line.color = UiStyle.C_BRASS
		line.position = Vector2(seg[0], y)
		line.size = Vector2(seg[1] - seg[0], 2)
		c.add_child(line)
	for x in [30.0, w - 34.0]:
		var dot := ColorRect.new()
		dot.color = UiStyle.C_BRASS_HI
		dot.position = Vector2(x, y - 2)
		dot.size = Vector2(6, 6)
		c.add_child(dot)
	var d := Polygon2D.new()
	var r := 12.0 if top else 9.0
	d.polygon = PackedVector2Array([Vector2(cx, y - r), Vector2(cx + r, y + 1), Vector2(cx, y + r + 2), Vector2(cx - r, y + 1)])
	d.color = UiStyle.C_BRASS_HI
	c.add_child(d)
	var inner := Polygon2D.new()
	inner.polygon = PackedVector2Array([Vector2(cx, y - r + 5), Vector2(cx + r - 5, y + 1), Vector2(cx, y + r - 3), Vector2(cx - r + 5, y + 1)])
	inner.color = C_PLATE
	c.add_child(inner)
	return c


# ------------------------------------------------------------------ screens
func show_screen(id: String) -> void:
	_screen = id
	_status.text = ""
	if _panel != null:
		_panel.visible = false
	match id:
		"main":
			var entries := [
				{"label": "Play", "do": _play},
				{"label": "Co-op", "do": show_screen.bind("coop")},
				{"label": "Mode", "kind": "mode"},
				{"label": "Settings", "do": show_screen.bind("settings")},
			]
			if not OS.has_feature("web"):
				entries.append({"label": "Exit", "do": func(): get_tree().quit()})
			_set_rows(entries)
		"coop":
			_set_rows([
				{"label": "Name", "kind": "input", "key": "name"},
				{"label": "Find a game", "do": _find},
				{"label": "Create a party", "do": _create},
				{"label": "Join by code", "kind": "input", "key": "code", "do": _join_code},
				{"label": "Mode", "kind": "mode"},
				{"label": "Back", "do": show_screen.bind("main")},
			])
		"search":
			var rows := []
			for r in _rooms.slice(0, 5):
				var tag := ("  " + tr("Blitz")) if bool(r.get("blitz", false)) else ""
				rows.append({"label": "%s  %d/%d%s" % [str(r["host"]).left(12), int(r["players"]), int(r["max"]), tag],
					"do": _resolve.bind(str(r["code"]))})
			rows.append({"label": "Quick join", "do": _quick})
			rows.append({"label": "Refresh", "do": _find})
			rows.append({"label": "Back", "do": show_screen.bind("coop")})
			_set_rows(rows)
			_show_rooms_panel()
		"party":
			var rows := []
			if Net.is_host():
				rows.append({"label": "Start", "do": func(): _status.text = tr("Starting..."); Net.start_game()})
				rows.append({"label": "Mode", "kind": "mode", "get": func(): return bool(Net.party.get("blitz", false)),
					"set": func(v: bool): Net.set_blitz(v)})
				rows.append({"label": "Open to search", "kind": "toggle", "get": func(): return bool(Net.party.get("public", false)),
					"set": func(v: bool): Net.set_public(v)})
			rows.append({"label": "Leave", "do": _leave_party})
			_set_rows(rows)
			_show_party_panel()
			if not Net.is_host():
				_status.text = tr("Waiting for the host to start...")
		"settings":
			var s := [
				{"label": "Music", "kind": "percent", "key": "music"},
				{"label": "Sound", "kind": "percent", "key": "sound"},
				{"label": "Language", "kind": "choice", "key": "language"},
				{"label": "Camera shake", "kind": "toggle", "key": "camera_shake"},
				{"label": "Graphics", "kind": "choice", "key": "quality"},
			]
			if not OS.has_feature("web"):
				s.append({"label": "Fullscreen", "kind": "toggle", "key": "fullscreen"})
			s.append({"label": "Back", "do": show_screen.bind("main")})
			_set_rows(s)


func _set_rows(entries: Array) -> void:
	for r in _rows:
		(r["node"] as Node).queue_free()
	_rows.clear()
	_name_edit = null
	_code_edit = null
	for i in entries.size():
		var e: Dictionary = entries[i]
		var row := PanelContainer.new()
		row.position = Vector2(28, i * ROW_H)
		row.custom_minimum_size = Vector2(ROW_W, ROW_H - 8)
		row.size = row.custom_minimum_size
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 16)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(h)
		var l := UiStyle.label(tr(e["label"]), UiStyle.display(), ITEM_SIZE)
		h.add_child(l)
		var value: Control = null
		var kind: String = e.get("kind", "button")
		if kind == "input":
			value = _make_edit(e["key"])
			l.custom_minimum_size.x = 96 if e["key"] == "name" else 0
		elif kind in ["percent", "toggle", "choice", "mode"]:
			var spacer := Control.new()
			spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_child(spacer)
			value = UiStyle.label("", UiStyle.display(), ITEM_SIZE - 4, UiStyle.C_BRASS_HI)
		if value != null:
			h.add_child(value)
		_list.add_child(row)
		var rec := {"node": row, "label": l, "value": value, "kind": kind, "do": e.get("do"), "key": e.get("key", ""),
			"get": e.get("get"), "set": e.get("set")}
		_rows.append(rec)
		row.mouse_entered.connect(func(): _select(_rows.find(rec), true))
		row.gui_input.connect(_on_row_input.bind(rec))
	_sel = 1 if _screen == "coop" else 0
	_refresh()


func _make_edit(key: String) -> LineEdit:
	var e := LineEdit.new()
	# a text field eats Up/Down/Esc inside the pixel viewport: hand them to the menu, which moves the selection
	e.gui_input.connect(func(ev: InputEvent):
		if ev.is_action_pressed("ui_up") or ev.is_action_pressed("ui_down") or ev.is_action_pressed("ui_cancel"):
			e.accept_event()
			_unhandled_input(ev))
	e.custom_minimum_size = Vector2(150 if key == "code" else 220, 40)
	e.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	e.add_theme_font_override("font", UiStyle.display())
	e.add_theme_font_size_override("font_size", 24)
	e.add_theme_color_override("font_color", UiStyle.C_TEXT)
	e.add_theme_color_override("font_placeholder_color", UiStyle.C_FAINT)
	e.add_theme_color_override("caret_color", UiStyle.C_BRASS_HI)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.07, 0.11, 0.85)
	sb.border_color = UiStyle.C_BRASS_LO
	sb.set_border_width_all(2)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	e.add_theme_stylebox_override("normal", sb)
	var sf := sb.duplicate() as StyleBoxFlat
	sf.border_color = UiStyle.C_BRASS_HI
	e.add_theme_stylebox_override("focus", sf)
	if key == "name":
		e.max_length = 16
		e.placeholder_text = tr("Nutcracker")
		e.text = str(GameSettings.get_value("name"))
		e.text_changed.connect(func(t: String): GameSettings.set_value("name", t.strip_edges()))
		_name_edit = e
	else:
		e.max_length = 4
		e.placeholder_text = tr("CODE")
		e.text_changed.connect(func(t: String):
			var up := t.to_upper()
			if up != t:
				var c := e.caret_column
				e.text = up
				e.caret_column = c)
		e.text_submitted.connect(func(_t): _choose())
		_code_edit = e
	return e


func _refresh() -> void:
	for i in _rows.size():
		var r: Dictionary = _rows[i]
		var on := i == _sel
		var row := r["node"] as PanelContainer
		row.add_theme_stylebox_override("panel", _plate(on))
		UiStyle.set_label_color(r["label"], UiStyle.C_TEXT if on else UiStyle.C_DIM)
		match r["kind"]:
			"percent":
				(r["value"] as Label).text = "<  %d%%  >" % roundi(float(GameSettings.get_value(r["key"])) * 100.0)
			"toggle":
				(r["value"] as Label).text = "<  %s  >" % (tr("On") if _toggle_value(r) else tr("Off"))
			"mode":
				(r["value"] as Label).text = "<  %s  >" % (tr("Blitz (2 min)") if _toggle_value(r) else tr("Normal (8 min)"))
				row.reset_size()
			"choice":
				if r["key"] == "quality":
					(r["value"] as Label).text = "<  %s  >" % tr(GameSettings.quality_name())
				else:
					(r["value"] as Label).text = "<  %s  >" % GameSettings.LANGUAGE_NAMES[GameSettings.language()]
	if _sel >= 0 and _sel < _rows.size():
		_arrow.visible = true
		_arrow.position = Vector2(0, _sel * ROW_H + (ROW_H - 8) * 0.5 - 10)
		var r: Dictionary = _rows[_sel]
		# the text fields live in the pixel viewport: ask that one, not the root
		var vp := _list.get_viewport()
		if r["kind"] == "input":
			(r["value"] as LineEdit).grab_focus()
		elif vp.gui_get_focus_owner() is LineEdit:
			vp.gui_get_focus_owner().release_focus()
	else:
		_arrow.visible = false


## The chosen entry sits on a crimson plate with a brass rim, like the concept; the others have none.
func _plate(on: bool) -> StyleBox:
	var sb := StyleBoxFlat.new()
	sb.content_margin_left = 22
	sb.content_margin_right = 18
	if not on:
		sb.bg_color = Color(0, 0, 0, 0)
		return sb
	sb.bg_color = C_PLATE
	sb.border_color = UiStyle.C_BRASS
	sb.set_border_width_all(2)
	sb.shadow_color = C_PLATE_LO
	sb.shadow_size = 0
	sb.expand_margin_left = 2
	sb.expand_margin_right = 2
	return sb


# ------------------------------------------------------------------ input
func _select(i: int, _by_mouse := false) -> void:
	if i < 0 or i >= _rows.size() or i == _sel:
		return
	_sel = i
	_sfx("move")
	_refresh()


func _on_row_input(event: InputEvent, rec: Dictionary) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_select(_rows.find(rec), true)
		if rec["kind"] in ["percent", "toggle", "choice", "mode"]:
			var local_x: float = (event as InputEventMouseButton).position.x
			_change(-1 if local_x < ROW_W * 0.72 and rec["kind"] == "percent" else 1)
		elif rec["kind"] != "input" or rec["do"] != null:
			_choose()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_down") or event.is_action_pressed("move_back"):
		_select(wrapi(_sel + 1, 0, _rows.size()))
	elif event.is_action_pressed("ui_up") or event.is_action_pressed("move_forward"):
		_select(wrapi(_sel - 1, 0, _rows.size()))
	elif event.is_action_pressed("ui_left"):
		_change(-1)
	elif event.is_action_pressed("ui_right"):
		_change(1)
	elif event.is_action_pressed("ui_accept"):
		_choose()
	elif event.is_action_pressed("ui_cancel") and _screen != "main":
		_sfx("close")
		if _screen == "party":
			_leave_party()
		else:
			show_screen("coop" if _screen == "search" else "main")
	else:
		return
	if is_inside_tree():
		get_viewport().set_input_as_handled()


func _change(dir: int) -> void:
	if _sel < 0 or _sel >= _rows.size():
		return
	var r: Dictionary = _rows[_sel]
	match r["kind"]:
		"percent":
			var v := clampf(snappedf(float(GameSettings.get_value(r["key"])) + 0.1 * dir, 0.1), 0.0, 1.0)
			GameSettings.set_value(r["key"], v)
		"toggle", "mode":
			if r["set"] is Callable:
				(r["set"] as Callable).call(not _toggle_value(r))
			elif r["kind"] == "mode":
				Finale.blitz = not Finale.blitz
			else:
				GameSettings.set_value(r["key"], not GameSettings.get_value(r["key"]))
		"choice":
			if r["key"] == "quality":
				var q: Array = GameSettings.QUALITIES
				GameSettings.set_value("quality", q[posmod(q.find(GameSettings.quality()) + dir, q.size())])
			else:
				var langs: Array = GameSettings.LANGUAGES
				GameSettings.set_value("language", langs[posmod(langs.find(GameSettings.language()) + dir, langs.size())])
			_sfx("move")
			var keep := _sel
			show_screen("settings")
			_sel = keep
			_refresh()
			return
		_:
			return
	_sfx("move")
	_refresh()


func _choose() -> void:
	if _sel < 0 or _sel >= _rows.size():
		return
	var r: Dictionary = _rows[_sel]
	if r["kind"] in ["percent", "toggle", "choice", "mode"]:
		_change(1)
		return
	if r["do"] is Callable:
		_sfx("open")
		(r["do"] as Callable).call()


func _play() -> void:
	get_tree().change_scene_to_file.call_deferred(GAME_SCENE)   # the menu still finishes handling this key


func _toggle_value(r: Dictionary) -> bool:
	if r["get"] is Callable:
		return bool((r["get"] as Callable).call())
	if r["kind"] == "mode":
		return Finale.blitz
	return bool(GameSettings.get_value(r["key"]))


# ------------------------------------------------------------------ online
func _ask(msg: Dictionary, what: String) -> void:
	if Net.busy():
		return
	_status.text = what
	Net.request(msg)


func _find() -> void:
	if _screen != "search":
		_rooms = []
		show_screen("search")
	_ask({"op": "list"}, tr("Looking for parties..."))


func _create() -> void:
	_ask({"op": "create", "public": false, "blitz": Finale.blitz}, tr("Creating a party..."))


func _quick() -> void:
	_ask({"op": "quick", "blitz": Finale.blitz}, tr("Finding a party..."))


func _resolve(code: String) -> void:
	_ask({"op": "resolve", "code": code}, tr("Looking for party %s...") % code)


func _join_code() -> void:
	var code := _code_edit.text.strip_edges().to_upper() if _code_edit != null else ""
	if code.length() != LobbyServer.CODE_LEN:
		_sfx("deny")
		_status.text = tr("A party code has %d letters.") % LobbyServer.CODE_LEN
		return
	_resolve(code)


func _on_lobby_reply(r: Dictionary) -> void:
	match str(r.get("op", "")):
		"room":
			_status.text = tr("Joining party %s...") % r.get("code", "")
			Net.join(str(r["url"]))
		"rooms":
			_rooms = r.get("rooms", [])
			show_screen("search")
			_status.text = tr("No open parties right now.") if _rooms.is_empty() else ""
		_:
			_sfx("deny")
			_status.text = _lobby_msg(str(r.get("msg", "Something went wrong.")))


## The lobby sends its errors in English.
func _lobby_msg(msg: String) -> String:
	var m := RegEx.create_from_string("^No party with code (.+)[.]$").search(msg)
	if m != null:
		return tr("No party with code %s.") % m.get_string(1)
	return tr(msg)


func _on_party_changed(_state: Dictionary) -> void:
	if Net.party.get("started", false):
		return
	var keep := _sel
	show_screen("party")
	_select(clampi(keep, 0, _rows.size() - 1))


func _on_game_starting() -> void:
	_status.text = tr("The game begins...")
	get_tree().change_scene_to_file.call_deferred(GAME_SCENE)


func _on_session_ended(why: String) -> void:
	show_screen("coop")
	_sfx("deny")
	_status.text = tr(why)


func _leave_party() -> void:
	Net.leave()
	show_screen("coop")


func _panel_box() -> VBoxContainer:
	for c in _panel.get_children():
		c.queue_free()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(v)
	_panel.visible = true
	_panel.size = Vector2.ZERO
	return v


func _show_party_panel() -> void:
	var v := _panel_box()
	v.add_child(UiStyle.label(tr("Party code"), UiStyle.text("bold"), 18, UiStyle.C_BRASS_HI))
	v.add_child(UiStyle.label(str(Net.party.get("code", "....")), UiStyle.display(), 52))
	var is_blitz := bool(Net.party.get("blitz", false))
	v.add_child(UiStyle.label(tr("Mode"), UiStyle.text("bold"), 18, UiStyle.C_BRASS_HI))
	v.add_child(UiStyle.label(tr("Blitz (2 min)") if is_blitz else tr("Normal (8 min)"), UiStyle.display(), 24))
	var list: Array = Net.party.get("players", [])
	v.add_child(UiStyle.label(tr("Players %d/%d") % [list.size(), int(Net.party.get("max", 16))], UiStyle.text("bold"), 18,
		UiStyle.C_BRASS_HI))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(grid)
	for p in list:
		var nm := str(p["name"])
		if nm == "Nutcracker":
			nm = tr(nm)
		if int(p["id"]) == int(Net.party.get("host", -1)):
			nm += " *"
		var me := int(p["id"]) == Net.my_id()
		var name_label := UiStyle.label(nm, UiStyle.display(), 22, UiStyle.C_TEXT if me else UiStyle.C_DIM)
		name_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED   # or a player named "Map" shows up translated
		grid.add_child(name_label)


func _show_rooms_panel() -> void:
	if _rooms.is_empty():
		return
	var v := _panel_box()
	v.add_child(UiStyle.label(tr("Open parties"), UiStyle.text("bold"), 18, UiStyle.C_BRASS_HI))
	v.add_child(UiStyle.label(tr("Pick one to join, or Quick join."), UiStyle.text("medium"), 18, UiStyle.C_DIM))


# ------------------------------------------------------------------ sound
var _ui_player: AudioStreamPlayer


func _start_sounds() -> void:
	_ui_player = AudioStreamPlayer.new()
	_ui_player.bus = &"UI"
	_ui_player.volume_db = -12.0
	add_child(_ui_player)
	for loop in [["music_bed", "Music", -16.0], ["amb_wind", "Ambience", -21.0]]:
		var p := AudioStreamPlayer.new()
		var s := load("res://assets/audio/%s.ogg" % loop[0]) as AudioStreamOggVorbis
		if s == null:
			continue
		s = s.duplicate() as AudioStreamOggVorbis
		s.loop = true
		p.stream = s
		p.bus = loop[1]
		p.volume_db = loop[2]
		add_child(p)
		p.play()


func _sfx(id: String) -> void:
	var s := load("res://assets/audio/%s.ogg" % SFX[id]) as AudioStream
	if s != null and _ui_player != null:
		_ui_player.stream = s
		_ui_player.play()
