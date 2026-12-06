extends Label3D
## Shrinks a translated sign text that would not fit on its board. English keeps its size.

@export var max_width := 0.0   # metres

var _base_px := 0.0


func _ready() -> void:
	_base_px = pixel_size
	_fit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _base_px > 0.0:   # also fires before _ready
		_fit()


func _fit() -> void:
	var w := font.get_multiline_string_size(tr(text), HORIZONTAL_ALIGNMENT_CENTER, -1, font_size).x
	var en := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size).x
	var limit := maxf(max_width, en * _base_px)
	pixel_size = minf(_base_px, limit / w)
