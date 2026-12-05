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
var stats := {}       # hours, melted, earned, cleared (0..1)

var _ui: Control
var _rows: Array = []     # [{node, label, do}]
var _sel := 0
var _chosen := false
var _age := 0.0          # seconds on screen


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
	var title := UiStyle.label("Christmas is saved" if won else "Christmas is ruined", UiStyle.display(), 64,
		UiStyle.C_BRASS_HI if won else UiStyle.C_TEXT)
	title.name = "Title"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	var sub := UiStyle.label("The square is clear before midnight. Konfetenburg can celebrate." if won
		else "The clock struck twelve and the square is still under snow.", UiStyle.text("medium"), 22, UiStyle.C_DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(sub)
	col.add_child(_centered(_flourish(false)))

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
	for r in [["Time", Finale.clock_text(float(stats.get("hours", 24.0)))],
			["Snow melted", UiStyle.fmt_int(int(roundf(float(stats.get("melted", 0.0)))))],
			["Acorns earned", UiStyle.fmt_int(int(stats.get("earned", 0)))],
			["Square cleared", "%d%%" % cleared]]:
		var l := UiStyle.label(r[0], UiStyle.text("bold"), 22, UiStyle.C_DIM)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(l)
		var v := UiStyle.label(r[1], UiStyle.display(), 28)
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		v.name = r[0].replace(" ", "")
		grid.add_child(v)
	col.add_child(_centered(panel))

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 24)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(Control.new())   # a little air above the choices
	col.add_child(buttons)
	for e in [["Play again", _do_play_again], ["Main menu", _do_main_menu]]:
		var row := PanelContainer.new()
		row.custom_minimum_size = Vector2(240, 52)
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		var l := UiStyle.label(e[0], UiStyle.display(), 30)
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
	play_again.emit()


func _do_main_menu() -> void:
	main_menu.emit()
