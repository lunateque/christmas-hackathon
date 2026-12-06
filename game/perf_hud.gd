class_name PerfHud
extends CanvasLayer
## F3: frame rate, frame time (average, 95th percentile and the worst frame of the last two seconds), draw calls.

const WINDOW := 120

var _label: Label
var _times := PackedFloat32Array()
var _next := 0
var _last_us := 0
var _refresh := 0.0


func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	_times.resize(WINDOW)
	_label = Label.new()
	_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_label.position.y = 6
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.04, 0.08, 0.7)
	bg.set_content_margin_all(6)
	_label.add_theme_stylebox_override("normal", bg)
	_label.add_theme_font_size_override("font_size", 14)
	_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.8))
	_label.add_theme_color_override("font_outline_color", Color(0.1, 0.05, 0.1))
	_label.add_theme_constant_override("outline_size", 4)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	visible = false
	set_process(false)


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k and k.pressed and not k.echo and k.keycode == KEY_F3:
		visible = not visible
		set_process(visible)
		_times.fill(0.0)
		_last_us = Time.get_ticks_usec()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	var now := Time.get_ticks_usec()
	_times[_next] = (now - _last_us) / 1000.0
	_next = (_next + 1) % WINDOW
	_last_us = now
	_refresh -= delta
	if _refresh > 0.0:
		return
	_refresh = 0.25
	var sorted := _times.duplicate()
	sorted.sort()
	var sum := 0.0
	var count := 0
	for t in sorted:
		if t > 0.0:
			sum += t
			count += 1
	if count == 0:
		return
	var avg := sum / count
	var p95 := sorted[clampi(int(WINDOW - count + count * 0.95), 0, WINDOW - 1)]
	_label.text = "%d fps  %.1f ms\np95 %.1f ms  worst %.1f ms\ndraws %d  objects %d\n%s" % [
		Engine.get_frames_per_second(), avg, p95, sorted[WINDOW - 1],
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		tr("Graphics: %s") % tr(GameSettings.quality_name())]
