class_name NpcCard
extends CanvasLayer
## What a townsperson says: a pinned paper note low in the middle of the screen (the same paper as the first-steps
## card), the speaker's name in small caps and the line in the display serif. It stays a few seconds, longer for
## longer lines, or until the player walks away (game/npcs.gd).

const WIDTH := 440.0
const INK := Color("3b2418")
const INK_SOFT := Color("6f4528")

var _root: Control
var _card: PanelContainer
var _name: Label
var _line: Label
var _left := 0.0
var _tween: Tween


func _ready() -> void:
	layer = 2
	_root = UiStyle.pixel_root(self, Control.MOUSE_FILTER_IGNORE)
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", UiStyle.box("note", 16, Vector4(22, 12, 22, 14)))
	_card.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_card.custom_minimum_size.x = WIDTH
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_card)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(vb)
	_name = UiStyle.label("", UiStyle.text("bold"), 13, INK_SOFT, false)
	vb.add_child(_name)
	_line = UiStyle.label("", UiStyle.display(), 18, INK, false)
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line.custom_minimum_size.x = WIDTH - 44.0
	vb.add_child(_line)
	_card.visible = false
	_root.resized.connect(_place)


func say(who: String, txt: String) -> void:
	_name.text = who.to_upper()
	_line.text = txt
	_left = 3.0 + txt.length() * 0.055
	_card.visible = true
	_card.reset_size()
	_place.call_deferred()
	if _tween:
		_tween.kill()
	_card.modulate.a = 0.0
	_card.scale = Vector2.ONE * 0.96
	_tween = create_tween().set_parallel()
	_tween.tween_property(_card, "modulate:a", 1.0, 0.15)
	_tween.tween_property(_card, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func showing() -> bool:
	return _card != null and _card.visible


func hide_card() -> void:
	if not showing() or _left <= -1.0:
		return
	_left = -1.0
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_card, "modulate:a", 0.0, 0.2)
	_tween.tween_callback(func(): _card.visible = false)


func _process(delta: float) -> void:
	if not showing() or _left < 0.0:
		return
	_left -= delta
	if _left <= 0.0:
		hide_card()


func _place() -> void:
	if _root == null:
		return
	var sz := _root.size
	_card.pivot_offset = _card.size * 0.5
	_card.position = Vector2(round((sz.x - _card.size.x) * 0.5), round(sz.y * 0.8 - _card.size.y * 0.5))
