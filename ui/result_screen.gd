class_name ResultScreen
extends CanvasLayer
## The end of a session, over the frozen town: Christmas is saved (the snow cleared before midnight) or ruined.
## Shows the clock time, the snow melted, the acorns earned and how much of the square was cleared, and two choices
## like the main menu: Play again (a new session from nothing) and Main menu.
## Keyboard: Left/Right (or Up/Down, A/D, W/S) to pick, Enter/Space/E to choose. Mouse: hover and click.

signal play_again
signal main_menu

const C_PLATE := Color("8f1f29")
const C_PLATE_LO := Color("4a1018")

var won := false
var stats := {}       # hours, melted, earned, cleared (0..1), mice, machines, record_id, titles, online

var _ui: Control
var _rows: Array = []     # [{node, label, do}]
var _sel := 0
var _chosen := false
var _age := 0.0          # seconds on screen
var _reveal: Array = []    # [{label, value, target, fmt}] shown one after another
var _name_edit: LineEdit
var _place_label: Label
var _records_rev := -1
var _close_call: Label


func _init() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS


## Call before adding the screen to the tree: the pixel view must exist before its first resize (see UiStyle).
func setup(win: bool, s: Dictionary) -> void:
	won = win
	stats = s
	_build()


func _ready() -> void:
	if _ui == null:
		_build()
	_ui.modulate.a = 0.0
	create_tween().tween_property(_ui, "modulate:a", 1.0, 0.6)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _build() -> void:
	_ui = UiStyle.pixel_root(self, Control.MOUSE_FILTER_PASS)
	var shade := ColorRect.new()
	shade.color = Color(0.05, 0.03, 0.07, 0.74)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_ui.add_child(shade)

	var col := VBoxContainer.new()
	col.name = "Column"
	col.add_theme_constant_override("separation", 10)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(col)

	col.add_child(_centered(_flourish(true)))
	var title := UiStyle.label(tr("Christmas is saved") if won else tr("Christmas is ruined"), UiStyle.display(), 64,
		UiStyle.C_BRASS_HI if won else UiStyle.C_TEXT)
	title.name = "Title"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	var lose_sub := tr("The Mouse King and his mice broke the Nutcracker.") if stats.get("defeated_by_mice", false) \
		else tr("The clock struck twelve and the square is still under snow.")
	var sub := UiStyle.label(tr("The square was cleared before midnight. Konfetenburg can celebrate.") if won
		else lose_sub, UiStyle.text("medium"), 22, UiStyle.C_DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(sub)
	col.add_child(_centered(_flourish(false)))
	var standings: Array = stats.get("standings", [])
	if standings.size() > 1:
		sub.visible = false      # the podium needs the room at 720p
		col.add_child(_centered(_podium(standings, int(stats.get("me", 0)))))

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.box("panel", 26, Vector4(34, 24, 34, 24)))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.custom_minimum_size.x = 460
	var grid := GridContainer.new()
	grid.name = "Stats"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 40)
	grid.add_theme_constant_override("v_separation", 8)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(grid)
	var cleared := int(floorf(float(stats.get("cleared", 0.0)) * 100.0))
	# [name, final text, number to count up to (-1 none), format]
	for r in [["Time", Finale.clock_text(float(stats.get("hours", 24.0))), -1.0, ""],
			["Snow melted", "", roundf(float(stats.get("melted", 0.0))), "int"],
			["Acorns earned", "", float(stats.get("earned", 0)), "int"],
			["Mice caught", "", float(stats.get("mice", 0)), "int"],
			["Machines bought", "", float(stats.get("machines", 0)), "int"],
			["Square cleared", "", float(cleared), "pct"]]:
		var l := UiStyle.label(tr(r[0]), UiStyle.text("bold"), 22, UiStyle.C_DIM)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(l)
		var v := UiStyle.label(r[1] if r[2] < 0.0 else _fmt(r[2], r[3]), UiStyle.display(), 28)
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		v.name = r[0].replace(" ", "")
		grid.add_child(v)
		l.modulate.a = 0.0
		v.modulate.a = 0.0
		_reveal.append({"label": l, "value": v, "target": r[2], "fmt": r[3]})
	var titles: Array = stats.get("titles", [])
	if titles.is_empty():
		col.add_child(_centered(panel))
	else:
		var pair := HBoxContainer.new()
		pair.add_theme_constant_override("separation", 24)
		pair.alignment = BoxContainer.ALIGNMENT_CENTER
		pair.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pair.add_child(panel)
		pair.add_child(_titles_panel(titles))
		col.add_child(pair)
	_build_record(col)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 24)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(Control.new())   # a little air above the choices
	col.add_child(buttons)
	var choices := [["Play again", _do_play_again], ["Main menu", _do_main_menu]]
	if stats.get("online", false):
		choices.pop_front()     # the room is gone after the game: a new party starts from the menu
	for e in choices:
		var row := PanelContainer.new()
		row.custom_minimum_size = Vector2(240, 52)
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		var l := UiStyle.label(tr(e[0]), UiStyle.display(), 30)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(l)
		buttons.add_child(row)
		var rec := {"node": row, "label": l, "do": e[1]}
		_rows.append(rec)
		row.mouse_entered.connect(func(): _select(_rows.find(rec)))
		row.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				_select(_rows.find(rec))
				_choose())
	_refresh()

	if won:
		var seal := UiStyle.tex_rect(UiStyle.tex("seal"), Vector2(68, 68))
		seal.size = Vector2(68, 68)
		title.add_child(seal)
		title.resized.connect(func():
			var w := UiStyle.display().get_string_size(title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x
			seal.position = Vector2(roundf((title.size.x + w) / 4.0) * 2.0 + 12.0, -14.0))
	if won and stats.get("close_call", false):
		# a stamp left of the title, the screen has no room for another row at 720p
		_close_call = UiStyle.label(tr("By a whisker!"), UiStyle.display(), 34, UiStyle.C_RED)
		_close_call.name = "CloseCall"
		_close_call.rotation = deg_to_rad(-9.0)
		title.add_child(_close_call)
		title.resized.connect(func():
			var w := UiStyle.display().get_string_size(title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x
			var cw := UiStyle.display().get_string_size(_close_call.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x
			_close_call.position = Vector2(roundf((title.size.x - w) / 4.0) * 2.0 - cw - 18.0, 36.0))



## The party race podium: second, first, third, the plinths in brass, my name in raspberry. Below it my place
## when I am not on it.
func _podium(list: Array, me: int) -> Control:
	var box := VBoxContainer.new()
	box.name = "Podium"
	box.add_theme_constant_override("separation", 4)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(row)
	var stands := {}
	for place in [2, 1, 3]:
		if place > list.size():
			continue
		var e: Dictionary = list[place - 1]
		var mine := int(e["id"]) == me
		var stand := VBoxContainer.new()
		stand.add_theme_constant_override("separation", 0)
		stand.alignment = BoxContainer.ALIGNMENT_END
		stand.custom_minimum_size.x = 190
		stand.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var who := UiStyle.label(str(e["name"]), UiStyle.display(), 24 if place == 1 else 20,
			UiStyle.C_BRASS_HI if place == 1 else UiStyle.C_TEXT)
		who.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		who.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		who.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		who.clip_text = true
		if mine:
			UiStyle.set_label_color(who, Color("e86a76"))
		stand.add_child(who)
		var snow := UiStyle.label(tr("%d snow") % int(roundf(float(e["snow"]))), UiStyle.text("bold"), 16, UiStyle.C_DIM)
		snow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		stand.add_child(snow)
		var plinth := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = UiStyle.C_BRASS if place == 1 else (C_PLATE if mine else UiStyle.C_BRASS_LO)
		sb.border_color = UiStyle.C_BRASS_HI if place == 1 else UiStyle.C_BRASS
		sb.set_border_width_all(2)
		plinth.add_theme_stylebox_override("panel", sb)
		plinth.custom_minimum_size = Vector2(150, {1: 56, 2: 40, 3: 28}[place])
		plinth.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		plinth.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var num := UiStyle.label("%d" % place, UiStyle.display(), 26 if place == 1 else 22, UiStyle.C_INK, false)
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		plinth.add_child(num)
		stand.add_child(plinth)
		row.add_child(stand)
		stand.modulate.a = 0.0
		stands[place] = stand
	for place in [3, 2, 1]:      # the winner last
		if stands.has(place):
			_reveal.append({"label": stands[place], "value": null, "target": -1.0, "fmt": ""})
	var p := PartyRace.place_of(list, me)
	if p > 3:
		var mine_l := UiStyle.label(tr("Place %d of %d") % [p, list.size()], UiStyle.text("bold"), 18, UiStyle.C_DIM)
		mine_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(mine_l)
	return box


## Who did what: [[title, name, note], ...] from Titles, revealed after the numbers.
func _titles_panel(titles: Array) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "Titles"
	panel.add_theme_stylebox_override("panel", UiStyle.box("panel", 26, Vector4(30, 18, 30, 18)))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.custom_minimum_size.x = 460
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 0)
	list.alignment = BoxContainer.ALIGNMENT_CENTER
	list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(list)
	for t in titles:
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 16)
		head.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var title := UiStyle.label(str(t[0]), UiStyle.display(), 22, UiStyle.C_BRASS_HI)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(title)
		var who := UiStyle.label(str(t[1]), UiStyle.display(), 22)
		who.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		head.add_child(who)
		list.add_child(head)
		var note := UiStyle.label(str(t[2]), UiStyle.text("medium"), 16, UiStyle.C_DIM)
		list.add_child(note)
		head.modulate.a = 0.0
		note.modulate.a = 0.0
		_reveal.append({"label": head, "value": note, "target": -1.0, "fmt": ""})
	return panel


## The place on the records board and the name burnt into it (typed here, Enter keeps it).
func _build_record(col: VBoxContainer) -> void:
	var id := str(stats.get("record_id", ""))
	if id == "":
		return
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place_label = UiStyle.label(_place_text(), UiStyle.text("bold"), 22, UiStyle.C_BRASS_HI)
	row.add_child(_place_label)
	var e := LineEdit.new()
	e.name = "NameEdit"
	e.custom_minimum_size = Vector2(230, 40)
	e.max_length = Records.NAME_MAX
	e.placeholder_text = tr("Your name")
	e.text = str(GameSettings.get_value("name"))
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
	e.text_submitted.connect(func(_t: String):
		_keep_name()
		e.release_focus())
	e.gui_input.connect(func(ev: InputEvent):
		if ev.is_action_pressed("ui_cancel"):
			e.accept_event()
			e.release_focus())
	_name_edit = e
	row.add_child(e)
	col.add_child(row)
	var hint := UiStyle.label(tr("Your name goes on the board by the workshop door"), UiStyle.text("medium"), 18, UiStyle.C_DIM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(hint)


func _place_text() -> String:
	var p := Records.place(str(stats.get("record_id", "")))
	if p == 1:
		return tr("First place on the board!")
	if p > 0:
		return tr("Place %d of %d") % [p, Records.board().size()]
	return tr("Kept on the board")


## Stores the typed name for the record and as the player's name (the co-op menu uses the same one).
func _keep_name() -> void:
	if _name_edit == null:
		return
	var n := _name_edit.text.strip_edges()
	if n != str(GameSettings.get_value("name")):
		GameSettings.set_value("name", n)
	Records.rename(str(stats.get("record_id", "")), n)


func _fmt(v: float, kind: String) -> String:
	if kind == "pct":
		return "%d%%" % int(v)
	return UiStyle.fmt_int(int(roundf(v)))


func _centered(c: Control) -> CenterContainer:
	var cc := CenterContainer.new()
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cc.add_child(c)
	return cc


## A brass line with a diamond in the middle, like the main menu title.
func _flourish(top: bool) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(440, 28)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var y := 14.0
	for seg in [[40.0, 196.0], [244.0, 400.0]]:
		var line := ColorRect.new()
		line.color = UiStyle.C_BRASS
		line.position = Vector2(seg[0], y)
		line.size = Vector2(seg[1] - seg[0], 2)
		c.add_child(line)
	for x in [30.0, 406.0]:
		var dot := ColorRect.new()
		dot.color = UiStyle.C_BRASS_HI
		dot.position = Vector2(x, y - 2)
		dot.size = Vector2(6, 6)
		c.add_child(dot)
	var cx := 220.0
	var r := 12.0 if top else 9.0
	var d := Polygon2D.new()
	d.polygon = PackedVector2Array([Vector2(cx, y - r), Vector2(cx + r, y + 1), Vector2(cx, y + r + 2), Vector2(cx - r, y + 1)])
	d.color = UiStyle.C_BRASS_HI
	c.add_child(d)
	var inner := Polygon2D.new()
	inner.polygon = PackedVector2Array([Vector2(cx, y - r + 5), Vector2(cx + r - 5, y + 1), Vector2(cx, y + r - 3), Vector2(cx - r + 5, y + 1)])
	inner.color = C_PLATE
	c.add_child(inner)
	return c


func _plate(on: bool) -> StyleBox:
	var sb := StyleBoxFlat.new()
	if not on:
		sb.bg_color = Color(0.09, 0.07, 0.11, 0.6)
		sb.border_color = UiStyle.C_BRASS_LO
		sb.set_border_width_all(2)
		return sb
	sb.bg_color = C_PLATE
	sb.border_color = UiStyle.C_BRASS
	sb.set_border_width_all(2)
	sb.shadow_color = C_PLATE_LO
	return sb


func _refresh() -> void:
	for i in _rows.size():
		var on := i == _sel
		(_rows[i]["node"] as PanelContainer).add_theme_stylebox_override("panel", _plate(on))
		UiStyle.set_label_color(_rows[i]["label"], UiStyle.C_TEXT if on else UiStyle.C_DIM)


func _select(i: int) -> void:
	if i < 0 or i >= _rows.size() or i == _sel:
		return
	_sel = i
	Audio.play("move")
	_refresh()


func _choose() -> void:
	if _chosen:
		return
	_chosen = true
	Audio.play("equip")
	(_rows[_sel]["do"] as Callable).call()


func _process(delta: float) -> void:
	_age += delta
	# the numbers come in one after another, counting up, with a tick each
	for i in _reveal.size():
		var r: Dictionary = _reveal[i]
		var k := clampf((_age - 0.5 - i * 0.35) / 0.5, 0.0, 1.0)
		if k <= 0.0:
			continue
		if r["label"].modulate.a == 0.0:
			Audio.play("move")
		r["label"].modulate.a = minf(1.0, k * 2.0)
		if r["value"] != null:
			r["value"].modulate.a = minf(1.0, k * 2.0)
		if r["target"] >= 0.0:
			(r["value"] as Label).text = _fmt(r["target"] * (ease(k, 0.4) if k < 1.0 else 1.0), r["fmt"])
	if _place_label != null and _records_rev != Records.changed_count:
		_records_rev = Records.changed_count
		_place_label.text = _place_text()
	if _close_call != null:
		_close_call.pivot_offset = _close_call.size * 0.5
		_close_call.scale = Vector2.ONE * (1.0 + 0.06 * absf(sin(_age * 5.0)))


func _unhandled_input(event: InputEvent) -> void:
	if _chosen or _age < 0.7:   # a jump or E still held as it comes up picks nothing
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).physical_keycode
		if k in [KEY_LEFT, KEY_UP, KEY_A, KEY_W]:
			_select(0)
		elif k in [KEY_RIGHT, KEY_DOWN, KEY_D, KEY_S]:
			_select(1)
		elif k in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_E]:
			_choose()
		else:
			return
		get_viewport().set_input_as_handled()


func _do_play_again() -> void:
	_keep_name()
	play_again.emit()


func _do_main_menu() -> void:
	_keep_name()
	main_menu.emit()
