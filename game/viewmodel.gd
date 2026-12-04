class_name Viewmodel
extends Node3D
## The nutcracker's arms and what they hold, attached to the camera. Procedural sway, walk bob and the dig swing.

signal impact

const LAYER := 1 << 19
const SWAP_TIME := 0.22

var current := ""
var _items := {}
var _pivot := Node3D.new()
var _swing_t := -1.0
var _swing_len := 0.6
var _impact_sent := false
var _swap := 0.0          # 0 = shown, 1 = lowered out of view
var _pending := ""
var _sway := Vector2.ZERO
var _fill := 0.0
var _bucket_look := ""


func _ready() -> void:
	add_child(_pivot)


func show_item(id: String) -> void:
	if id == current and _pending == "":
		return
	if id == _pending:
		return
	_pending = id
	_swing_t = -1.0


func is_swinging() -> bool:
	return _swing_t >= 0.0


## Starts a swing; `impact` fires at the moment the blade bites the snow.
func swing(duration: float) -> bool:
	if is_swinging() or _pending != "" or current == "bucket" or current == "":
		return false
	_swing_len = duration
	_swing_t = 0.0
	_impact_sent = false
	return true


func set_fill(ratio: float) -> void:
	_fill = clampf(ratio, 0.0, 1.0)


func add_sway(mouse_delta: Vector2) -> void:
	_sway += mouse_delta * 0.0006


## Swaps the carried bucket model after a bucket upgrade (see Progress.bucket_look).
func set_bucket_look(look: String) -> void:
	if look == _bucket_look:
		return
	_bucket_look = look
	if _items.has("bucket"):
		var was_shown: bool = (_items["bucket"] as Node3D).visible
		_items["bucket"].queue_free()
		_items.erase("bucket")
		if was_shown:
			_item("bucket").visible = true
			_apply_fill()


func _item(id: String) -> Node3D:
	if not _items.has(id):
		var n := Art.hands(id, _bucket_look)
		Art.set_layers(n, LAYER)
		n.visible = false
		_pivot.add_child(n)
		_items[id] = n
	return _items[id]


func _apply_fill() -> void:
	if current != "bucket":
		return
	var fill := Art.find(_items["bucket"], "SnowFill") as Node3D
	if fill != null:
		fill.scale.y = maxf(0.001, _fill)
		fill.visible = _fill > 0.01


func update_pose(delta: float, bob_phase: float, move_speed: float) -> void:
	# Lower the old item, raise the new one.
	if _pending != "":
		_swap = minf(1.0, _swap + delta / SWAP_TIME)
		if _swap >= 1.0:
			if current != "":
				_item(current).visible = false
			current = _pending
			_pending = ""
			if current != "":
				_item(current).visible = true
	elif _swap > 0.0:
		_swap = maxf(0.0, _swap - delta / SWAP_TIME)
	_apply_fill()

	_sway = _sway.lerp(Vector2.ZERO, minf(1.0, delta * 8.0))
	_sway = _sway.clamp(Vector2(-0.06, -0.06), Vector2(0.06, 0.06))
	var bob := minf(move_speed / 4.8, 1.0)
	var pos := Vector3(sin(bob_phase) * 0.018 * bob - _sway.x, -absf(cos(bob_phase)) * 0.022 * bob + _sway.y, 0.0)
	var rot := Vector3.ZERO
	pos.y -= ease(_swap, 2.0) * 0.6

	if _swing_t >= 0.0:
		_swing_t += delta / _swing_len
		var t := _swing_t
		# Wind up, strike down and forward, then scoop up and back to rest.
		var key_rot := [0.0, 0.32, -0.55, 0.18, 0.0]
		var key_z := [0.0, 0.08, -0.2, -0.05, 0.0]
		var key_y := [0.0, 0.05, -0.12, 0.06, 0.0]
		var times := [0.0, 0.28, 0.45, 0.72, 1.0]
		for k in 4:
			if t <= times[k + 1]:
				var f := smoothstep(times[k], times[k + 1], t)
				rot.x = lerpf(key_rot[k], key_rot[k + 1], f)
				pos.z += lerpf(key_z[k], key_z[k + 1], f)
				pos.y += lerpf(key_y[k], key_y[k + 1], f)
				rot.z = sin(t * PI) * 0.12
				break
		if not _impact_sent and t >= 0.45:
			_impact_sent = true
			impact.emit()
		if _swing_t >= 1.0:
			_swing_t = -1.0
	_pivot.position = pos
	_pivot.rotation = rot
