class_name Intro
extends CanvasLayer
## The story before the game: a black screen, one line at a time, each line comes out of a blur.
## Space, Enter or a click: next line (or finish the line that is still appearing). Esc: skip the whole story.
## After the last line the black fades into the town. `finished(by_input)` fires when the player is let in;
## by_input is true when a key or a click ended it (a browser lets the game lock the pointer only then).

signal finished(by_input: bool)

const LINES := [
	"On Christmas Eve the Mouse King\nburied Konfetenburg in snow\nand marched on the Great Christmas Tree.",
	"By dusk his mice prowled the square,\ndimming the tree lights and piling drifts\naround the market and the tree.",
	"You are the town's Nutcracker.\nClear the square and beat back\nthe Mouse King's army before midnight.",
	"Old Drosselmeyer pays acorns\nfor every scoop brought to his furnace.\nTake your shovel and defend the tree.",
]
const LINE_IN := 1.1        # seconds for a line to come out of the blur
const LINE_OUT := 0.35
const FADE_TO_GAME := 1.4
const BLUR_PX := 10.0       # blur radius at the start of a line, in UI pixels

const BLUR_SHADER := """
shader_type canvas_item;
uniform float blur = 0.0;   // radius in texels
uniform float alpha = 1.0;
void fragment() {
	vec4 sum = vec4(0.0);
	float wsum = 0.0;
	for (int x = -3; x <= 3; x++) {
		for (int y = -3; y <= 3; y++) {
			vec2 o = vec2(float(x), float(y)) / 3.0;
			float w = exp(-dot(o, o) * 1.5);
			sum += texture(TEXTURE, UV + o * blur * TEXTURE_PIXEL_SIZE) * w;
			wsum += w;
		}
	}
	vec4 c = sum / wsum;
	COLOR = vec4(c.rgb, c.a * alpha);
}
"""

var _black: ColorRect
var _text_view: SubViewportContainer
var _text_mat: ShaderMaterial
var _line: Label
var _prompts: Control
var _index := -1
var _tween: Tween
var _done := false


## The story shows when the game starts normally; test and capture scripts (run with -s, so the main loop is a
## scripted SceneTree) go straight to the game.
static func wanted() -> bool:
	var loop := Engine.get_main_loop()
	return loop != null and loop.get_script() == null


func _init() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_black = ColorRect.new()
	_black.color = Color.BLACK
	_black.mouse_filter = Control.MOUSE_FILTER_STOP
	_black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_black)

	var text_root := UiStyle.pixel_root(self, Control.MOUSE_FILTER_IGNORE)
	_text_view = text_root.get_parent().get_parent() as SubViewportContainer
	_text_mat = ShaderMaterial.new()
	_text_mat.shader = Shader.new()
	_text_mat.shader.code = BLUR_SHADER
	_text_view.material = _text_mat
	_line = UiStyle.label("", UiStyle.display(), 28)
	_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_line.offset_left = 40
	_line.offset_right = -40
	_line.offset_bottom = -20
	text_root.add_child(_line)

	var prompt_root := UiStyle.pixel_root(self, Control.MOUSE_FILTER_IGNORE)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 26)
	hb.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	hb.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	hb.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hb.offset_right = -40
	hb.offset_bottom = -30
	for p in [[["SPACE"], "Continue"], [["ESC"], "Skip"]]:
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 10)
		item.add_child(UiStyle.key_group(p[0], 30))
		item.add_child(UiStyle.label(tr(p[1]), UiStyle.text("bold"), 22, UiStyle.C_DIM))
		hb.add_child(item)
	UiStyle.ignore_mouse(hb)
	prompt_root.add_child(hb)
	_prompts = hb
	_prompts.modulate.a = 0.0
	create_tween().tween_property(_prompts, "modulate:a", 1.0, 0.6).set_delay(1.2)

	_next()


func _input(event: InputEvent) -> void:
	if _done:
		return
	var pressed := false
	if event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).keycode
		if k == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_finish(true)
			return
		pressed = k in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_E]
	elif event is InputEventMouseButton and event.pressed:
		pressed = true
	if not pressed:
		return
	get_viewport().set_input_as_handled()
	if _tween != null and _tween.is_running():
		_tween.custom_step(LINE_IN)      # still appearing: show it whole at once
	else:
		_next()


func _next() -> void:
	_index += 1
	if _index >= LINES.size():
		_finish(true)
		return
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	if _index > 0:
		_tween.tween_method(_set_look, 0.0, 1.0, LINE_OUT)   # blur the old line away
	_tween.tween_callback(func(): _line.text = tr(LINES[_index]))
	_tween.tween_method(_set_look, 1.0, 0.0, LINE_IN).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)


## 0 = sharp and fully shown, 1 = blurred and gone.
func _set_look(t: float) -> void:
	_text_mat.set_shader_parameter("blur", BLUR_PX * t)
	_text_mat.set_shader_parameter("alpha", 1.0 - t)


func _finish(by_input: bool) -> void:
	if _done:
		return
	_done = true
	if _tween != null:
		_tween.kill()
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	finished.emit(by_input)
	var t := create_tween().set_parallel()
	t.tween_method(_set_look, _text_mat.get_shader_parameter("blur") / BLUR_PX, 1.0, LINE_OUT)
	t.tween_property(_prompts, "modulate:a", 0.0, LINE_OUT)
	t.tween_property(_black, "color:a", 0.0, FADE_TO_GAME).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	t.chain().tween_callback(queue_free)
