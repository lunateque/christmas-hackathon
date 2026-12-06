class_name TutorialCard
extends Control
## The "first steps" note in the top-left corner: a pinned paper card with one task, its key and, for tasks with
## an amount, a small progress bar. Done tasks get a strike and a wax seal, then the next card slides in.
## Lives inside the HUD's half-resolution pixel root, so sizes are canvas units (2 per UI pixel).

const WIDTH := 400.0
const SEAL_ROOM := 114.0    # the right part of the title row stays free for the wax seal
const INK := Color("3b2418")       # brown ink on the paper
const INK_SOFT := Color("6f4528")
const RED := Color("b02a31")

signal stamped        # the seal landed (the step is shown as done)

var _card: PanelContainer
var _pips: Control
var _head: Label
var _title: Label
var _hint_row: HBoxContainer
var _hint_keys: HBoxContainer
var _hint: Label
var _bar_row: HBoxContainer
var _bar: Control
var _value: Label
var _strike: Control
var _seal: TextureRect
var _pin: TextureRect

var _index := 0
var _title_size := 28
var _total := 1
var _key := ""
var _bar_shown := 0.0
var _bar_target := 0.0
var _strike_t := 0.0
var _anim: Tween


## The map is open: the card keeps working but stays out of sight (see Hud.set_map_open).
var hidden_by_map := false

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	visible = false


## Shows a task. Same values again: nothing happens, so it is safe to call every frame.
func show_step(index: int, total: int, title: String, keys: Array, hint: String, value := 0.0, max_value := 0.0) -> void:
	var has_bar := max_value > 0.0
	_bar_target = clampf(value / max_value, 0.0, 1.0) if has_bar else 0.0
	if _bar_row.visible != has_bar:
		_bar_row.visible = has_bar
		_fit.call_deferred()
	_value.text = "%s / %s" % [UiStyle.fmt_num(value), UiStyle.fmt_num(max_value)] if has_bar else ""
	var key := "%d|%s|%s|%s" % [index, title, var_to_str(keys), hint]
	if key == _key:
		return
	var new_card := index != _index or not visible or _title.text != title
	_key = key
	_index = index
	_total = total
	_title.text = title
	_fit_title()
	_hint.text = hint
	for c in _hint_keys.get_children():
		c.queue_free()
	if not keys.is_empty():
		_hint_keys.add_child(UiStyle.key_group(keys, 30))
	_hint_keys.visible = not keys.is_empty()
	_pips.queue_redraw()
	_fit.call_deferred()
	if new_card:
		_bar_shown = _bar_target
		_strike_t = 0.0
		_strike.queue_redraw()
		_seal.visible = false
		_slide_in()


## The small caps line on top ("FIRST STEPS", "NEW MACHINE").
func set_header(txt: String) -> void:
	if _head.text != txt:
		_head.text = txt


## The task is done: strike the title, press the seal. `stamped` fires when the seal lands.
func complete() -> void:
	if _anim:
		_anim.kill()
	_card.position.x = 0.0      # done right as it slid in: the seal lands on a card in view
	_bar_target = 1.0 if _bar_row.visible else 0.0
	_anim = create_tween()
	_anim.tween_method(_set_strike, 0.0, 1.0, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_anim.tween_callback(func():
		_seal.visible = true
		_seal.modulate.a = 0.0
		_seal.scale = Vector2.ONE * 2.0
		Audio.play("equip"))
	_anim.tween_property(_seal, "modulate:a", 1.0, 0.08)
	_anim.parallel().tween_property(_seal, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_anim.tween_callback(func():
		_shake()
		stamped.emit())


## Slides the card away (the last task is done).
func dismiss() -> void:
	if _anim:
		_anim.kill()
	_anim = create_tween()
	_anim.tween_property(_card, "position:x", -WIDTH - 80.0, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	_anim.parallel().tween_property(self, "modulate:a", 0.0, 0.45).set_delay(0.15)
	_anim.tween_callback(func():
		visible = false
		_key = "")


func card_rect() -> Rect2:
	return Rect2(position + _card.position, _card.size) if visible else Rect2()


func _process(delta: float) -> void:
	if not visible:
		return
	queue_redraw()
	_place_decor()
	if absf(_bar_shown - _bar_target) > 0.0005:
		_bar_shown = lerpf(_bar_shown, _bar_target, 1.0 - exp(-delta * 10.0))
		_bar.queue_redraw()


func _slide_in() -> void:
	visible = true
	modulate.a = 0.0 if hidden_by_map else 1.0
	if _anim:
		_anim.kill()
	if not is_inside_tree():
		_card.position.x = 0.0
		return
	_card.position.x = -WIDTH - 80.0
	_anim = create_tween()
	_anim.tween_property(_card, "position:x", 0.0, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Audio.play("tab")


func _shake() -> void:
	var t := create_tween()
	for dx in [6.0, -4.0, 2.0, 0.0]:
		t.tween_property(_card, "position:x", dx, 0.04)


func _set_strike(v: float) -> void:
	_strike_t = v
	_strike.queue_redraw()


# ------------------------------------------------------------------ build
func _build() -> void:
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", UiStyle.box("note", 16, Vector4(24, 20, 30, 18)))
	_card.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_card.custom_minimum_size.x = WIDTH
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(vb)

	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(head)
	_head = UiStyle.label(tr("FIRST STEPS"), UiStyle.text("bold"), 16, INK_SOFT, false)
	head.add_child(_head)

	var title_box := Control.new()
	title_box.custom_minimum_size = Vector2(0, 36)
	title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(title_box)
	_title = UiStyle.label("", UiStyle.display(), 28, INK, false)
	_title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_box.add_child(_title)
	_strike = Control.new()
	_strike.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_strike.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strike.draw.connect(_draw_strike)
	title_box.add_child(_strike)

	_hint_row = HBoxContainer.new()
	_hint_row.add_theme_constant_override("separation", 10)
	_hint_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(_hint_row)
	_hint_keys = HBoxContainer.new()
	_hint_keys.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_row.add_child(_hint_keys)
	_hint = UiStyle.label("", UiStyle.text("medium"), 20, INK_SOFT, false)
	_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hint_row.add_child(_hint)

	_bar_row = HBoxContainer.new()
	_bar_row.add_theme_constant_override("separation", 12)
	_bar_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(_bar_row)
	_bar = Control.new()
	_bar.custom_minimum_size = Vector2(230, 20)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.draw.connect(_draw_bar)
	_bar_row.add_child(_bar)
	_value = UiStyle.label("", UiStyle.text("bold"), 18, INK, false)
	_bar_row.add_child(_value)

	# which task of the set: a segmented strip along the bottom of the note
	_pips = Control.new()
	_pips.custom_minimum_size = Vector2(0, 18)
	_pips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pips.draw.connect(_draw_pips)
	vb.add_child(_pips)

	_pin = UiStyle.tex_rect(UiStyle.tex("pin"), Vector2(18, 18))
	_pin.size = Vector2(18, 18)
	# the pin and the seal ride with the card but stay out of its layout
	add_child(_pin)

	_seal = UiStyle.tex_rect(UiStyle.tex("seal"), Vector2(68, 68))
	_seal.size = Vector2(68, 68)
	_seal.pivot_offset = Vector2(34, 34)
	_seal.visible = false
	add_child(_seal)
	_place_decor()


## A container keeps its old height when rows hide: shrink the note to its content (same bottom margin always).
func _fit() -> void:
	_card.reset_size()
	_card.size.x = WIDTH


## Long titles step down a size so they end before the seal's corner.
func _fit_title() -> void:
	var avail := WIDTH - SEAL_ROOM
	_title_size = 20
	for sz in [28, 24, 22]:
		if UiStyle.display().get_string_size(_title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x <= avail:
			_title_size = sz
			break
	_title.label_settings = UiStyle.settings(UiStyle.display(), _title_size, INK, false)


func _place_decor() -> void:
	_pin.position = _card.position + Vector2(WIDTH * 0.5 - 9, -8)
	_seal.position = _card.position + Vector2(WIDTH - 92, 10)


func _draw() -> void:
	# a soft dark slab under the paper, offset down-right, so it lifts off the snow
	_draw_shadow_at(_card.position + Vector2(6, 6))


func _draw_shadow_at(p: Vector2) -> void:
	draw_rect(Rect2(p, _card.size), Color(0.05, 0.03, 0.06, 0.35))


func _draw_pips() -> void:
	# one segment per task: done = red ink, current = brass, ahead = an empty slot in the paper
	var gap := 8.0
	var w := floorf((_pips.size.x - gap * (_total - 1)) / _total / 2.0) * 2.0
	var y := 6.0
	for i in _total:
		var r := Rect2(i * (w + gap), y, w, 10)
		_pips.draw_rect(r, INK)
		var inner := r.grow(-2)
		if i < _index:
			_pips.draw_rect(inner, RED)
			_pips.draw_rect(Rect2(inner.position, Vector2(inner.size.x, 2)), Color("cf4a44"))
		elif i == _index:
			_pips.draw_rect(inner, UiStyle.C_BRASS)
			_pips.draw_rect(Rect2(inner.position, Vector2(inner.size.x, 2)), UiStyle.C_BRASS_HI)
		else:
			_pips.draw_rect(inner, Color("d9ae8e"))


func _draw_strike() -> void:
	if _strike_t <= 0.0:
		return
	var w := UiStyle.display().get_string_size(_title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, _title_size).x + 8.0
	var y := floorf(_strike.size.y * 0.5 / 2.0) * 2.0
	var len := floorf(w * _strike_t / 2.0) * 2.0
	_strike.draw_rect(Rect2(-4, y, len, 4), RED)
	_strike.draw_rect(Rect2(-4, y + 4, len, 2), Color(RED.darkened(0.35), 0.8))


func _draw_bar() -> void:
	# recessed paper slot, red-ink fill, brass ends
	var w := floorf(_bar.size.x / 2.0) * 2.0
	var y := 6.0
	_bar.draw_rect(Rect2(0, y, w, 10), INK)
	_bar.draw_rect(Rect2(2, y + 2, w - 4, 6), Color("d9ae8e"))
	var fw := floorf((w - 4) * _bar_shown / 2.0) * 2.0
	if fw >= 2.0:
		_bar.draw_rect(Rect2(2, y + 2, fw, 2), Color("cf4a44"))
		_bar.draw_rect(Rect2(2, y + 4, fw, 4), RED)
