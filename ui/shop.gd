class_name Shop
extends CanvasLayer
## Drosselmeyer's shop screen, drawn over the dimmed workshop (Drosselmeyer stays visible on the left third).
## Gameplay: open(catalog, currency, owned, equipped) -> listen to purchase_requested / equip_requested / closed
## -> after changing its state call refresh(currency, owned, equipped). The shop never changes money itself.

signal purchase_requested(item_id: String)
signal equip_requested(item_id: String)
signal closed

const TABS := ["tools", "transport", "upgrades", "pranks"]
const TAB_NAMES := {"tools": "Tools", "transport": "Transport", "upgrades": "Upgrades", "pranks": "Pranks"}
const TAB_ICONS := {"tools": "tab_tools", "transport": "tab_transport", "upgrades": "tab_upgrades", "pranks": "tab_pranks"}
const STAT_ICONS := {"volume": "stat_volume", "speed": "stat_speed", "capacity": "stat_capacity", "wind": "stat_wind"}
const ROW_H := 92.0
const DETAIL_W := 300.0
const NOTE_W := 364.0
const NOTE_INK := Color("3b2418")
const NOTE_INK_SOFT := Color("6f4528")
const DROSSELMEYER_LINES := [
	"Bring me the Mouse King's snow, Nutcracker. We will save the Great Tree before midnight.",
	"Snow melts faster when you mix in a shovel of Karaganda coal. Best heat I ever bought.",
	"That tin soldier from Karaganda hung a sign on the east house. Nobody had the heart to take it down.",
	"Warm your hands by the furnace. If I had a kettle of Kazakh tea, I would pour you a bowl.",
	"My workshop clock runs fine here, though a Karaganda frost once froze the brass gears solid.",
	"I tuned the steam bulldozer with a miner from Karaganda. He said it was cute, for a toy.",
	"Good timber, honest brass, and snow from the steppe. That is how you build a proper winter.",
]

var _built := false
var _open := false
var _catalog: Array = []
var _currency := 0
var _owned: Dictionary = {}
var _equipped := ""
var _tab := 0
var _sel := 0
var _hover := -1
var _warming := false
var _opened_us := 0   # real time (Time.get_ticks_usec ignores pause and time_scale)
var _shown_currency := 0.0
var _count_tween: Tween

var _root: Control
var _content: Control
var _col: VBoxContainer
var _tab_boxes: Array[PanelContainer] = []
var _tab_labels: Array[Label] = []
var _list_scroll: ScrollContainer
var _list: VBoxContainer
var _list_empty: Label
var _more_arrow: TextureRect
var _rows: Array[PanelContainer] = []
var _row_items: Array = []
var _detail_box: VBoxContainer
var _d_icon: TextureRect
var _d_name: Label
var _d_desc: Label
var _d_stats: VBoxContainer
var _buy: PanelContainer
var _buy_label: Label
var _buy_price: HBoxContainer
var _buy_price_label: Label
var _buy_note: Label
var _plate: PanelContainer
var _plate_count: Label
var _hint_bar: HBoxContainer
var _speech_box: PanelContainer
var _speech_who: Label
var _speech_line: Label
var _speech_idx := -1
var _buy_hover := false
var _styles := {}


func _init() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build()


# ================================================================== API
func open(catalog: Array, currency: int, owned: Dictionary, equipped: String) -> void:
	_build()
	_catalog = []
	for it in catalog:
		if typeof(it) == TYPE_DICTIONARY:
			_catalog.append(it)
	_currency = currency
	_owned = owned.duplicate()
	_equipped = equipped
	_shown_currency = currency
	_plate_count.text = UiStyle.fmt_int(currency)
	# start on the first tab that has items, on the equipped item if it is there
	_tab = 0
	for i in TABS.size():
		if not _items_in(TABS[i]).is_empty():
			_tab = i
			break
	_sel = 0
	var items := _items_in(TABS[_tab])
	for i in items.size():
		if str(items[i].get("id", "")) == equipped:
			_sel = i
	_open = true
	visible = true
	if not _warming:
		Audio.play("shop_open")
	_opened_us = Time.get_ticks_usec()
	_rebuild_tabs()
	_rebuild_list()
	_update_detail(false)
	_next_speech(false)
	if is_inside_tree() and not _warming:
		_root.modulate.a = 0.0
		_col.position.x = 18.0
		var t := create_tween().set_parallel()
		t.tween_property(_root, "modulate:a", 1.0, 0.2)
		t.tween_property(_col, "position:x", 0.0, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		_root.modulate.a = 1.0


## Lays out and draws the shop once, nearly transparent, at the start: the first open froze a browser for ~150 ms.
func prewarm(catalog: Array, currency: int, owned: Dictionary, equipped: String) -> void:
	if not is_inside_tree():
		return
	_warming = true
	open(catalog, currency, owned, equipped)
	_warming = false
	_open = false
	_speech_idx = -1
	_root.modulate.a = 0.01
	for _i in 2:
		if not is_inside_tree():
			return
		await get_tree().process_frame
	if not is_inside_tree():
		return
	if not _open:
		visible = false


## catalog: a new item list (the pranks show how many are in the pocket); empty keeps the one from open().
func refresh(currency: int, owned: Dictionary, equipped: String, catalog: Array = []) -> void:
	_build()
	if not catalog.is_empty():
		_catalog = catalog
	var newly: Array = []
	for k in owned.keys():
		if _is_truthy(owned[k]) and not _is_owned(str(k)):
			newly.append(str(k))
	var old_currency := _currency
	_currency = currency
	_owned = owned.duplicate()
	var equip_changed := equipped != _equipped
	_equipped = equipped
	if currency != old_currency:
		_animate_currency(currency)
	if not _open:
		_plate_count.text = UiStyle.fmt_int(currency)
		return
	_rebuild_list()
	_update_detail(false)
	var sel_id := _selected_id()
	if sel_id != "" and (sel_id in newly or (equip_changed and sel_id == equipped)):
		_pop(_d_icon, 1.12)
		if _sel < _rows.size():
			_pop(_rows[_sel], 1.03)
	if not newly.is_empty():
		_next_speech(true)


func close() -> void:
	if not _open:
		return
	_open = false
	Audio.play("shop_close")
	if is_inside_tree():
		var t := create_tween()
		t.tween_property(_root, "modulate:a", 0.0, 0.15)
		t.tween_callback(_hide_if_closed)
	else:
		visible = false
	closed.emit()


func is_open() -> bool:
	return _open


func _hide_if_closed() -> void:
	if not _open:
		visible = false


# ================================================================== input
func _input(event: InputEvent) -> void:
	if not _open:
		return
	if event is InputEventKey:
		var k := event as InputEventKey
		get_viewport().set_input_as_handled()   # the shop owns the keyboard while open
		if not k.pressed:
			return
		# only the key that opened the shop (E, or a held key's auto-repeat) is ignored right after opening;
		# ESC and every other fresh press work immediately
		var fresh := Time.get_ticks_usec() - _opened_us < 250000
		if fresh and (k.echo or k.physical_keycode == KEY_E or k.keycode == KEY_E):
			return
		var code := k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode
		match code:
			KEY_ESCAPE:
				if not k.echo:
					close()
			KEY_Q:
				if not k.echo:
					_switch_tab(-1)
			KEY_E:
				if not k.echo:
					_switch_tab(1)
			KEY_W, KEY_UP:
				_move(-1)
			KEY_S, KEY_DOWN:
				_move(1)
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				if not k.echo:
					_activate()


func _switch_tab(d: int) -> void:
	var n := TABS.size()
	_tab = (_tab + d + n) % n
	Audio.play("tab")
	_sel = 0
	_rebuild_tabs()
	_rebuild_list()
	_update_detail(true)


func _select_tab(i: int) -> void:
	if i == _tab:
		return
	_tab = i
	Audio.play("tab")
	_sel = 0
	_rebuild_tabs()
	_rebuild_list()
	_update_detail(true)


func _move(d: int) -> void:
	var n := _row_items.size()
	if n == 0:
		return
	var s := clampi(_sel + d, 0, n - 1)
	if s != _sel:
		_set_sel(s)


func _set_sel(i: int) -> void:
	_sel = i
	Audio.play("move")
	_restyle_rows()
	_update_detail(true)
	if _sel < _rows.size():
		_list_scroll.ensure_control_visible(_rows[_sel])


func _activate() -> void:
	var it := _selected()
	if it.is_empty():
		return
	var id := str(it.get("id", ""))
	match _state(it):
		"buy":
			purchase_requested.emit(id)
		"equip":
			equip_requested.emit(id)
		"poor":
			Audio.play("deny")
			_shake(_buy)
		_:
			_pop(_buy, 1.03)


# ================================================================== state
func _items_in(tab: String) -> Array:
	var out: Array = []
	for it in _catalog:
		var t := str(it.get("tab", "tools"))
		if t == tab or (tab == "tools" and not t in TABS):
			out.append(it)
	return out


func _selected() -> Dictionary:
	if _sel >= 0 and _sel < _row_items.size():
		return _row_items[_sel]
	return {}


func _selected_id() -> String:
	return str(_selected().get("id", ""))


static func _is_truthy(v) -> bool:
	match typeof(v):
		TYPE_NIL: return false
		TYPE_BOOL: return v
		TYPE_INT, TYPE_FLOAT: return v > 0
	return true


func _is_owned(id: String) -> bool:
	return _owned.has(id) and _is_truthy(_owned[id])


func _equippable(it: Dictionary) -> bool:
	if Catalog.is_machine(str(it.get("id", ""))):
		return false          # machines are driven, not held: "Owned"
	if it.has("equippable"):
		return _is_truthy(it["equippable"])
	return str(it.get("tab", "tools")) == "tools"


## "buy" | "poor" | "equip" | "equipped" | "owned"
func _state(it: Dictionary) -> String:
	var id := str(it.get("id", ""))
	if _is_owned(id):
		if _equippable(it):
			return "equipped" if id == _equipped else "equip"
		return "owned"
	return "buy" if _currency >= int(it.get("price", 0)) else "poor"


# ================================================================== building
func _build() -> void:
	if _built:
		return
	_built = true
	_styles = {
		"row": UiStyle.box("row", 12, Vector4(10, 8, 18, 8)),
		"row_hover": UiStyle.box("row_hover", 12, Vector4(10, 8, 18, 8)),
		"row_sel": UiStyle.box("row_sel", 12, Vector4(10, 8, 18, 8)),
		"tab": UiStyle.box("tab", 12, Vector4(16, 6, 18, 8)),
		"tab_sel": UiStyle.box("tab_sel", 12, Vector4(16, 6, 18, 8)),
		"button": UiStyle.box("button", 14, Vector4(22, 8, 22, 10)),
		"button_hover": UiStyle.box("button_hover", 14, Vector4(22, 8, 22, 10)),
		"button_off": UiStyle.box("button_off", 14, Vector4(22, 8, 22, 10)),
		"panel": UiStyle.box("panel", 26, Vector4(26, 26, 26, 26)),
		"plaque": UiStyle.box("plaque", 24, Vector4(26, 16, 26, 18)),
		"slot": UiStyle.box("slot", 8, Vector4(4, 4, 4, 4)),
	}
	_root = UiStyle.pixel_root(self, Control.MOUSE_FILTER_STOP)

	# dimmer: light over Drosselmeyer on the left, darker behind the panels
	var dim := TextureRect.new()
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.3, 0.6, 1.0])
	g.colors = PackedColorArray([Color(0.05, 0.03, 0.05, 0.25), Color(0.05, 0.03, 0.05, 0.3),
		Color(0.05, 0.03, 0.05, 0.62), Color(0.05, 0.03, 0.05, 0.72)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 256
	gt.height = 4
	dim.texture = gt
	dim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	dim.stretch_mode = TextureRect.STRETCH_SCALE
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)

	# title plaque, top-left above Drosselmeyer
	var plaque := PanelContainer.new()
	plaque.add_theme_stylebox_override("panel", _styles.plaque)
	plaque.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	plaque.position = Vector2(40, 40)
	plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(plaque)
	var gear := UiStyle.tex_rect(UiStyle.tex("gear"), Vector2(38, 38))
	gear.size = Vector2(38, 38)
	_root.add_child(gear)
	_root.move_child(gear, plaque.get_index())   # behind the sign, peeking over its top edge
	plaque.resized.connect(func(): gear.position = (plaque.position + Vector2(plaque.size.x * 0.5 - 19, -24)).snapped(Vector2(2, 2)))
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", -4)
	pv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plaque.add_child(pv)
	var small := UiStyle.label(tr("DROSSELMEYER'S"), UiStyle.text("bold"), 18, UiStyle.C_BRASS_HI)
	small.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pv.add_child(small)
	var big := UiStyle.label(tr("Toy & Tool Shop"), UiStyle.display(), 34)
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pv.add_child(big)

	# acorn plate, top-right
	_plate = PanelContainer.new()
	_plate.add_theme_stylebox_override("panel", Hud._plate_box())
	_plate.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate.anchor_left = 1.0
	_plate.anchor_right = 1.0
	_plate.offset_right = -40
	_plate.offset_left = -210
	_plate.offset_top = 26
	_plate.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_root.add_child(_plate)
	var ph := HBoxContainer.new()
	ph.add_theme_constant_override("separation", 12)
	ph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate.add_child(ph)
	var acorn := UiStyle.tex_rect(UiStyle.acorn_icon(), Vector2(26, 30))
	acorn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ph.add_child(acorn)
	_plate_count = UiStyle.label("0", UiStyle.display(), 28)
	_plate_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_plate_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_plate_count.custom_minimum_size.x = 80
	ph.add_child(_plate_count)

	# content block, anchored to the right so Drosselmeyer keeps the left side on any aspect
	_content = Control.new()
	_content.anchor_left = 1.0
	_content.anchor_right = 1.0
	_content.anchor_bottom = 1.0
	_content.offset_left = -860
	_content.offset_right = -40
	_content.offset_top = 96
	_content.offset_bottom = -78
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_content)
	var col := VBoxContainer.new()
	_col = col
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.add_theme_constant_override("separation", 12)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(col)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 10)
	tabs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(tabs)
	var q := UiStyle.key_cap("Q")
	q.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tabs.add_child(q)
	for i in TABS.size():
		var tb := PanelContainer.new()
		tb.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size.y = 48
		tb.mouse_filter = Control.MOUSE_FILTER_STOP
		tb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tb.gui_input.connect(_on_tab_input.bind(i))
		var thb := HBoxContainer.new()
		thb.alignment = BoxContainer.ALIGNMENT_CENTER
		thb.add_theme_constant_override("separation", 10)
		thb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tb.add_child(thb)
		var ic := UiStyle.tex_rect(UiStyle.tex(TAB_ICONS[TABS[i]]), Vector2(32, 32))
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		thb.add_child(ic)
		var tl := UiStyle.label(tr(TAB_NAMES[TABS[i]]), UiStyle.display(), 24)
		thb.add_child(tl)
		tabs.add_child(tb)
		_tab_boxes.append(tb)
		_tab_labels.append(tl)
	var e := UiStyle.key_cap("E")
	e.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tabs.add_child(e)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(body)

	# item list
	var lp := PanelContainer.new()
	lp.add_theme_stylebox_override("panel", _styles.panel)
	lp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	lp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lp.mouse_filter = Control.MOUSE_FILTER_PASS
	body.add_child(lp)
	var lwrap := Control.new()
	lwrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lp.add_child(lwrap)
	_list_scroll = ScrollContainer.new()
	_list_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_list_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	_list_scroll.get_v_scroll_bar().value_changed.connect(func(_v): _update_more_arrow())
	lwrap.add_child(_list_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	_list.mouse_filter = Control.MOUSE_FILTER_PASS
	_list_scroll.add_child(_list)
	_list_empty = UiStyle.label(tr("Nothing here yet."), UiStyle.text("medium"), 20, UiStyle.C_DIM)
	_list_empty.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_list_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_list_empty.visible = false
	lwrap.add_child(_list_empty)
	_more_arrow = UiStyle.tex_rect(UiStyle.tex("marker_arrow"), Vector2(18, 12))
	_more_arrow.anchor_left = 0.5
	_more_arrow.anchor_right = 0.5
	_more_arrow.anchor_top = 1.0
	_more_arrow.anchor_bottom = 1.0
	_more_arrow.offset_left = -9
	_more_arrow.offset_right = 9
	_more_arrow.offset_top = 2
	_more_arrow.offset_bottom = 14
	_more_arrow.visible = false
	lwrap.add_child(_more_arrow)

	# detail panel
	var dp := PanelContainer.new()
	dp.add_theme_stylebox_override("panel", _styles.panel)
	dp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	dp.custom_minimum_size.x = DETAIL_W
	dp.mouse_filter = Control.MOUSE_FILTER_PASS
	body.add_child(dp)
	_detail_box = VBoxContainer.new()
	_detail_box.add_theme_constant_override("separation", 6)
	_detail_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dp.add_child(_detail_box)
	_d_icon = UiStyle.tex_rect(null, Vector2(DETAIL_W - 52, 128))
	_detail_box.add_child(_d_icon)
	_d_name = UiStyle.label("", UiStyle.display(), 30)
	_d_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_d_name.clip_text = true
	_d_name.custom_minimum_size = Vector2(10, 40)
	_detail_box.add_child(_d_name)
	_d_desc = UiStyle.label("", UiStyle.text("medium"), 20, UiStyle.C_DIM)
	_d_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_d_desc.max_lines_visible = 3
	_d_desc.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_d_desc.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_d_desc.custom_minimum_size = Vector2(10, 20)
	_detail_box.add_child(_d_desc)
	_detail_box.add_child(_divider())
	_d_stats = VBoxContainer.new()
	_d_stats.add_theme_constant_override("separation", 0)
	_d_stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail_box.add_child(_d_stats)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail_box.add_child(spacer)
	_buy_note = UiStyle.label("", UiStyle.text("medium"), 18, UiStyle.C_RED)
	_buy_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail_box.add_child(_buy_note)
	_buy = PanelContainer.new()
	_buy.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_buy.custom_minimum_size.y = 56
	_buy.mouse_filter = Control.MOUSE_FILTER_STOP
	_buy.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_buy.gui_input.connect(_on_buy_input)
	_buy.mouse_entered.connect(_on_buy_hover.bind(true))
	_buy.mouse_exited.connect(_on_buy_hover.bind(false))
	_detail_box.add_child(_buy)
	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 10)
	bh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_buy.add_child(bh)
	_buy_label = UiStyle.label(tr("Buy"), UiStyle.display(), 26)
	_buy_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bh.add_child(_buy_label)
	_buy_price = HBoxContainer.new()
	_buy_price.add_theme_constant_override("separation", 8)
	_buy_price.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bh.add_child(_buy_price)
	var bi := UiStyle.tex_rect(UiStyle.acorn_icon(), Vector2(26, 30))
	bi.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_buy_price.add_child(bi)
	_buy_price_label = UiStyle.label("", UiStyle.display(), 26)
	_buy_price.add_child(_buy_price_label)

	# Drosselmeyer's note card, bottom-left over the counter edge (click to cycle his lines)
	_speech_box = PanelContainer.new()
	_speech_box.add_theme_stylebox_override("panel", UiStyle.box("note", 16, Vector4(18, 10, 18, 12)))
	_speech_box.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_speech_box.mouse_filter = Control.MOUSE_FILTER_STOP
	_speech_box.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_speech_box.custom_minimum_size.x = NOTE_W
	_speech_box.gui_input.connect(_on_speech_input)
	_speech_box.resized.connect(_place_speech)
	_root.resized.connect(_place_speech)
	_root.add_child(_speech_box)
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 2)
	sv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speech_box.add_child(sv)
	_speech_who = UiStyle.label("", UiStyle.text("bold"), 14, NOTE_INK_SOFT, false)
	sv.add_child(_speech_who)
	_speech_line = UiStyle.label("", UiStyle.display(), 18, NOTE_INK, false)
	_speech_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_speech_line.custom_minimum_size.x = NOTE_W - 36.0
	sv.add_child(_speech_line)

	# key hints, bottom-left (under Drosselmeyer, like the concept's "ESC Back")
	_hint_bar = HBoxContainer.new()
	_hint_bar.add_theme_constant_override("separation", 18)
	_hint_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_bar.anchor_top = 1.0
	_hint_bar.anchor_bottom = 1.0
	_hint_bar.offset_left = 40
	_hint_bar.offset_top = -66
	_hint_bar.offset_bottom = -34
	_root.add_child(_hint_bar)


func _divider() -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.custom_minimum_size.y = 14
	for i in 3:
		if i == 1:
			var d := UiStyle.tex_rect(UiStyle.tex("diamond"), Vector2(6, 6))
			d.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			hb.add_child(d)
		else:
			var line := ColorRect.new()
			line.color = Color(UiStyle.C_BRASS_LO, 0.8)
			line.custom_minimum_size = Vector2(0, 2)
			line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			line.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hb.add_child(line)
	return hb


func _rebuild_tabs() -> void:
	_fit_tabs()
	for i in _tab_boxes.size():
		var on := i == _tab
		_tab_boxes[i].add_theme_stylebox_override("panel", _styles.tab_sel if on else _styles.tab)
		UiStyle.set_label_color(_tab_labels[i], UiStyle.C_TEXT if on else UiStyle.C_DIM)


## The tab row must fit the content block: long names (Russian, Kazakh) pushed the whole shop off the right
## edge. The names step down a size until the row fits, and the icons go as a last resort.
func _fit_tabs() -> void:
	if _tab_labels.is_empty():
		return
	var row := _tab_boxes[0].get_parent() as HBoxContainer
	var avail := _content.offset_right - _content.offset_left
	var pad := maxf(_styles.tab.get_minimum_size().x, _styles.tab_sel.get_minimum_size().x)
	var sep := float(row.get_theme_constant("separation"))
	var fixed := sep * float(row.get_child_count() - 1)
	for c in row.get_children():
		if not (c is PanelContainer and _tab_boxes.has(c as PanelContainer)):
			fixed += (c as Control).get_combined_minimum_size().x
	var font := UiStyle.display()
	for icons in [true, false]:
		for size in [24, 22, 20, 18]:
			var need := fixed + 2.0
			for l in _tab_labels:
				need += font.get_string_size(l.atr(l.text), HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + pad + (42.0 if icons else 0.0)
			if need <= avail or (not icons and size == 18):
				for i in _tab_labels.size():
					var l := _tab_labels[i]
					l.label_settings = UiStyle.settings(font, size, l.label_settings.font_color)
					l.get_parent().get_child(0).visible = icons
				return


func _rebuild_list() -> void:
	var keep_scroll := _list_scroll.scroll_vertical
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	_rows.clear()
	_row_items = _items_in(TABS[_tab])
	_sel = clampi(_sel, 0, maxi(0, _row_items.size() - 1))
	_hover = -1
	for i in _row_items.size():
		var r := _make_row(_row_items[i], i)
		_list.add_child(r)
		_rows.append(r)
	_list_empty.visible = _row_items.is_empty()
	_restyle_rows()
	_list_scroll.scroll_vertical = keep_scroll
	_update_more_arrow.call_deferred()


func _make_row(it: Dictionary, i: int) -> PanelContainer:
	var r := PanelContainer.new()
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	r.custom_minimum_size.y = ROW_H
	r.mouse_filter = Control.MOUSE_FILTER_PASS
	r.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	r.gui_input.connect(_on_row_input.bind(i))
	r.mouse_entered.connect(_on_row_hover.bind(i, true))
	r.mouse_exited.connect(_on_row_hover.bind(i, false))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	r.add_child(hb)
	var slot := PanelContainer.new()
	slot.add_theme_stylebox_override("panel", _styles.slot)
	slot.custom_minimum_size = Vector2(72, 72)
	slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(slot)
	var id := str(it.get("id", ""))
	slot.add_child(UiStyle.tex_rect(UiStyle.pixel_icon(UiStyle.item_icon(str(it.get("icon", "")), id), 64), Vector2(64, 64)))
	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	tv.add_theme_constant_override("separation", 0)
	hb.add_child(tv)
	var nm := UiStyle.label(str(it.get("name", id.capitalize())), UiStyle.display(), 22)
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nm.clip_text = true
	nm.custom_minimum_size = Vector2(10, 30)
	tv.add_child(nm)
	var ds := UiStyle.label(str(it.get("description", "")), UiStyle.text("medium"), 18, UiStyle.C_DIM)
	ds.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ds.max_lines_visible = 2
	ds.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	ds.custom_minimum_size = Vector2(10, 0)
	ds.visible = ds.text != ""
	tv.add_child(ds)
	var st := _state(it)
	var right := HBoxContainer.new()
	right.add_theme_constant_override("separation", 8)
	right.custom_minimum_size.x = 96
	right.alignment = BoxContainer.ALIGNMENT_END
	hb.add_child(right)
	match st:
		"buy", "poor":
			var ai := UiStyle.tex_rect(UiStyle.acorn_icon(), Vector2(26, 30))
			ai.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			right.add_child(ai)
			right.add_child(UiStyle.label(UiStyle.fmt_int(int(it.get("price", 0))), UiStyle.display(), 22,
				UiStyle.C_TEXT if st == "buy" else UiStyle.C_RED))
		"equipped":
			right.add_child(UiStyle.label(tr("EQUIPPED"), UiStyle.text("bold"), 16, UiStyle.C_BRASS_HI))
		"equip":
			right.add_child(UiStyle.label(tr("OWNED"), UiStyle.text("bold"), 16, UiStyle.C_DIM))
		_:
			right.add_child(UiStyle.label(tr("OWNED"), UiStyle.text("bold"), 16, UiStyle.C_DIM))
	UiStyle.ignore_mouse(hb)
	return r


func _restyle_rows() -> void:
	for i in _rows.size():
		var key := "row_sel" if i == _sel else ("row_hover" if i == _hover else "row")
		_rows[i].add_theme_stylebox_override("panel", _styles[key])


func _update_more_arrow() -> void:
	var sb := _list_scroll.get_v_scroll_bar()
	_more_arrow.visible = sb.max_value - sb.page > 1.0 and sb.value < sb.max_value - sb.page - 1.0


func _update_detail(animate: bool) -> void:
	var it := _selected()
	_detail_box.visible = not it.is_empty()
	_update_hints(it)
	if it.is_empty():
		return
	var id := str(it.get("id", ""))
	var icon_tex := UiStyle.item_icon(str(it.get("icon", "")), id)
	var tw := icon_tex.get_width() if icon_tex else 128
	_d_icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	_d_icon.texture = _scaled(icon_tex, 2) if tw <= 48 else UiStyle.pixel_icon(icon_tex, 128)
	_d_name.text = str(it.get("name", id.capitalize()))
	# long names step down one size before they get an ellipsis
	var avail := DETAIL_W - 52.0
	var nsize := 30 if UiStyle.display().get_string_size(_d_name.text, 0, -1, 30).x <= avail else 24
	_d_name.label_settings = UiStyle.settings(UiStyle.display(), nsize, UiStyle.C_TEXT)
	_d_desc.text = str(it.get("description", ""))
	_d_desc.visible = _d_desc.text != ""
	for c in _d_stats.get_children():
		_d_stats.remove_child(c)
		c.queue_free()
	var stats = it.get("stats", [])
	if typeof(stats) == TYPE_ARRAY:
		for s in stats:
			if typeof(s) == TYPE_DICTIONARY:
				_d_stats.add_child(_stat_row(s))
	var st := _state(it)
	var price := int(it.get("price", 0))
	_buy_price.visible = st in ["buy", "poor"]
	_buy_price_label.text = UiStyle.fmt_int(price)
	UiStyle.set_label_color(_buy_price_label, UiStyle.C_RED if st == "poor" else UiStyle.C_TEXT)
	_buy_label.text = tr({"buy": "Buy", "poor": "Buy", "equip": "Equip", "equipped": "Equipped", "owned": "Owned"}[st])
	_buy_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if _buy_price.visible else HORIZONTAL_ALIGNMENT_CENTER
	UiStyle.set_label_color(_buy_label, {"buy": UiStyle.C_TEXT, "equip": UiStyle.C_TEXT,
		"poor": UiStyle.C_DIM, "equipped": UiStyle.C_BRASS_HI, "owned": UiStyle.C_DIM}[st])
	_buy_note.text = tr("Need %s more acorns") % UiStyle.fmt_int(price - _currency) if st == "poor" else ""
	_buy_note.visible = st == "poor"
	_update_buy_style()
	if animate and is_inside_tree():
		_detail_box.modulate.a = 0.4
		create_tween().tween_property(_detail_box, "modulate:a", 1.0, 0.14)
		_pop(_d_icon, 1.06)


func _update_buy_style() -> void:
	var it := _selected()
	var active := not it.is_empty() and _state(it) in ["buy", "equip"]
	_buy.add_theme_stylebox_override("panel", (_styles.button_hover if _buy_hover else _styles.button) if active else _styles.button_off)


func _stat_row(s: Dictionary) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	hb.custom_minimum_size.y = 36
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(hb)
	var icon_name: String = STAT_ICONS.get(str(s.get("icon", "")), "diamond")
	var ic := UiStyle.tex_rect(UiStyle.tex(icon_name), Vector2(26, 26))
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(ic)
	var l := UiStyle.label(str(s.get("label", "")), UiStyle.text("medium"), 20)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.clip_text = true
	l.custom_minimum_size.x = 10
	hb.add_child(l)
	var val := UiStyle.label(str(s.get("value", "")), UiStyle.text("bold"), 20, UiStyle.C_BRASS_HI)
	hb.add_child(val)
	var line := ColorRect.new()
	line.color = Color(UiStyle.C_BRASS_LO, 0.45)
	line.custom_minimum_size.y = 2
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(line)
	return v


func _update_hints(it: Dictionary) -> void:
	for c in _hint_bar.get_children():
		_hint_bar.remove_child(c)
		c.queue_free()
	var items := [[["ESC"], "Back"]]
	if not it.is_empty():
		var st := _state(it)
		if st == "buy":
			items.append([["ENTER"], "Buy"])
		elif st == "equip":
			items.append([["ENTER"], "Equip"])
	for p in items:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 10)
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(UiStyle.key_group(p[0], 30))
		hb.add_child(UiStyle.label(tr(p[1]), UiStyle.text("bold"), 22))
		_hint_bar.add_child(hb)


# ================================================================== mouse
func _on_row_input(event: InputEvent, i: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if i != _sel:
			_set_sel(i)
		elif event.double_click:
			_activate()


func _on_row_hover(i: int, entered: bool) -> void:
	if entered:
		_hover = i
	elif _hover == i:
		_hover = -1
	_restyle_rows()


func _on_buy_hover(on: bool) -> void:
	_buy_hover = on
	_update_buy_style()


func _on_tab_input(event: InputEvent, i: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_select_tab(i)


func _on_buy_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_activate()


func _on_speech_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		Audio.play("tab")
		_next_speech(true)


func _next_speech(animate: bool) -> void:
	if _speech_box == null or DROSSELMEYER_LINES.is_empty():
		return
	_speech_idx = (_speech_idx + 1) % DROSSELMEYER_LINES.size()
	_speech_who.text = tr("Drosselmeyer").to_upper()
	_speech_line.text = tr(DROSSELMEYER_LINES[_speech_idx])
	_speech_box.reset_size()
	_place_speech.call_deferred()
	if animate:
		_pop(_speech_box, 1.03)


func _place_speech() -> void:
	if _root == null or _speech_box == null:
		return
	var h := _speech_box.get_combined_minimum_size().y
	_speech_box.size = Vector2(NOTE_W, h)
	_speech_box.position = Vector2(40.0, round(_root.size.y - 84.0 - h))


# ================================================================== animation
func _animate_currency(target: int) -> void:
	if not is_inside_tree() or not _open:
		_shown_currency = target
		_plate_count.text = UiStyle.fmt_int(target)
		return
	if _count_tween:
		_count_tween.kill()
	_count_tween = create_tween()
	_count_tween.tween_method(_set_shown_currency, _shown_currency, float(target), 0.5) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_pop(_plate, 1.08)


static var _scaled_cache := {}

## Integer nearest upscale for small pixel-art fallbacks (keeps pixels square in the big detail slot).
static func _scaled(t: Texture2D, f: int) -> Texture2D:
	if _scaled_cache.has(t):
		return _scaled_cache[t]
	var img := t.get_image()
	if img == null:
		return t
	img = img.duplicate()
	if img.is_compressed():
		img.decompress()
	img.resize(img.get_width() * f, img.get_height() * f, Image.INTERPOLATE_NEAREST)
	var out := ImageTexture.create_from_image(img)
	_scaled_cache[t] = out
	return out


func _set_shown_currency(v: float) -> void:
	_shown_currency = v
	_plate_count.text = UiStyle.fmt_int(int(roundf(v)))


func _pop(c: Control, amount: float) -> void:
	if not is_inside_tree() or c == null:
		return
	c.pivot_offset = c.size * 0.5
	var t := create_tween()
	t.tween_property(c, "scale", Vector2.ONE * amount, 0.08).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.tween_property(c, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _shake(c: Control) -> void:
	if not is_inside_tree():
		return
	var x0 := c.position.x
	var t := create_tween()
	for d in [-5.0, 5.0, -3.0, 3.0, 0.0]:
		t.tween_property(c, "position:x", x0 + d, 0.04)
