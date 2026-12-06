class_name Viewmodel
extends Node3D
## The nutcracker's arms and what they hold, attached to the camera. Procedural sway, walk bob, crisp dig swings,
## snowball packing and energetic throw lunges.

signal impact

const LAYER := 1 << 19
const SWAP_TIME := 0.22
const THROW_TIME := 0.38

var current := ""
var _items := {}
var _pivot := Node3D.new()
var _swing_t := -1.0
var _swing_len := 0.6
var _impact_sent := false
var _throw_t := -1.0
var _throw_power := 1.0
var _hit_jolt := 0.0
var _hit_side := 1.0
var _kd_fall := 0.0
var _kd_side := 1.0
var _charge_ball: MeshInstance3D
var _charge_ratio := 0.0
var _charge_active := false
var _charge_vis := 0.0
var _swap := 0.0          # 0 = shown, 1 = lowered out of view
var _pending := ""
var _sway := Vector2.ZERO
var _fill := 0.0
var _bucket_look := ""
var _idle_t := 0.0
var _move_blend := 0.0
var _sprint_blend := 0.0


func _ready() -> void:
	add_child(_pivot)
	_charge_ball = MeshInstance3D.new()
	_charge_ball.name = "ChargeSnowball"
	_charge_ball.mesh = _build_snowball_mesh(0.075)
	_charge_ball.layers = LAYER
	_charge_ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_charge_ball.visible = false
	# Child of Viewmodel (not _pivot) so dipping the held tool aside while packing keeps the growing snowball visible!
	add_child(_charge_ball)


func show_item(id: String) -> void:
	if id == current and _pending == "":
		return
	if id == _pending:
		return
	_pending = id
	_swing_t = -1.0


func is_swinging() -> bool:
	return _swing_t >= 0.0


## Starts a dig swing; `impact` fires at the moment the blade bites the snow.
func swing(duration: float) -> bool:
	if is_swinging() or _pending != "" or current == "bucket" or current == "":
		return false
	_swing_len = maxf(0.15, duration)
	_swing_t = 0.0
	_impact_sent = false
	return true


func set_fill(ratio: float) -> void:
	_fill = clampf(ratio, 0.0, 1.0)


func add_sway(mouse_delta: Vector2) -> void:
	_sway += mouse_delta * 0.0006


## Crisp 1st-person overhand throw lunge when tossing a snowball [F] or firework [G].
func throw_lunge(power := 1.0) -> void:
	_throw_t = 0.0
	_throw_power = clampf(power, 0.85, 1.6)


## Quick flinch jolt on snowball or firework impact.
func hit_jolt(strength := 1.0) -> void:
	_hit_jolt = maxf(_hit_jolt, clampf(strength, 0.2, 1.2))
	_hit_side = -_hit_side


## Shows and grows a packed snowball right in front of the player's hands while holding F.
func set_snowball_charge(ratio: float, active: bool) -> void:
	_charge_ratio = clampf(ratio, 0.0, 1.0)
	_charge_active = active
	if _charge_ball != null:
		_charge_ball.visible = active


## Tilts and lowers the hands while knocked down in the snow.
func set_knockdown(fall: float, side: float) -> void:
	_kd_fall = clampf(fall, 0.0, 1.0)
	_kd_side = side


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


func update_pose(delta: float, bob_phase: float, move_speed: float, sprinting := false, on_floor := true) -> void:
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

	_idle_t += delta
	_sway = _sway.lerp(Vector2.ZERO, minf(1.0, delta * 8.0))
	_sway = _sway.clamp(Vector2(-0.06, -0.06), Vector2(0.06, 0.06))
	var blend_k := 1.0 - exp(-10.0 * delta)
	var move_target := clampf(move_speed / Player.SPEED, 0.0, 1.0) * (1.0 if on_floor else 0.18)
	var sprint_target := 1.0 if (on_floor and move_speed > 3.4 and (sprinting or move_speed > Player.SPEED * 1.12)) else 0.0
	_move_blend = lerpf(_move_blend, move_target, blend_k)
	_sprint_blend = lerpf(_sprint_blend, sprint_target, blend_k)
	_charge_vis = lerpf(_charge_vis, 1.0 if _charge_active else 0.0, 1.0 - exp(-14.0 * delta))

	# Dampen locomotion bob during dig swings and throws so action animations always read cleanly.
	var stride_damp := 0.25 if (_swing_t >= 0.0 or _throw_t >= 0.0) else 1.0
	var carry := 0.72 if current == "bucket" else 1.0
	var idle_k := 1.0 - _move_blend
	var s := sin(bob_phase)
	var c := cos(bob_phase)
	var c2 := cos(bob_phase * 2.0)

	# Alive idle breathing + rhythmic walk stride + energetic sprint pump.
	var pos := Vector3(
		cos(_idle_t * 1.3) * 0.004 * idle_k - _sway.x,
		sin(_idle_t * 1.9) * 0.006 * idle_k + _sway.y,
		0.0)
	var rot := Vector3(
		sin(_idle_t * 1.9) * 0.010 * idle_k,
		-_sway.x * 0.6,
		_sway.x * 0.9)

	var wb := _move_blend * stride_damp
	var sb := _sprint_blend * stride_damp * carry
	pos.x += (s * 0.032 * wb) + (s * 0.034 * sb)
	pos.y += (-absf(c) * 0.034 + sin(bob_phase * 2.0) * 0.008) * wb + (-absf(c) * 0.026 + sin(bob_phase * 2.0) * 0.012 - 0.010) * sb
	pos.z += (c * 0.014 * wb) + (c * 0.028 - 0.020) * sb
	rot.x += (c2 * 0.024 * wb) + (-0.09 + c2 * 0.046) * sb
	rot.y += (s * 0.028 * wb) + (0.075 + s * 0.056) * sb
	rot.z += (-s * 0.048 * wb) + (0.095 - s * 0.068) * sb

	pos.y -= ease(_swap, 2.0) * 0.6

	# Crisp shovel/scraper dig swing: cock back & lift -> punchy thrust into snow -> vigorous scoop & toss -> settle.
	if _swing_t >= 0.0:
		_swing_t += delta / _swing_len
		var t := minf(_swing_t, 1.0)
		var times := [0.0, 0.22, 0.45, 0.74, 1.0]
		var key_rx := [0.0, 0.30, -0.24, 0.28, 0.0]
		var key_ry := [0.0, -0.14, 0.16, 0.24, 0.0]
		var key_rz := [0.0, -0.16, 0.26, 0.30, 0.0]
		var key_x := [0.0, 0.06, -0.10, -0.09, 0.0]
		var key_y := [0.0, 0.10, -0.04, 0.14, 0.0]
		var key_z := [0.0, 0.11, -0.26, -0.10, 0.0]
		for k in 4:
			if t <= times[k + 1]:
				var f := smoothstep(times[k], times[k + 1], t)
				rot.x += lerpf(key_rx[k], key_rx[k + 1], f)
				rot.y += lerpf(key_ry[k], key_ry[k + 1], f)
				rot.z += lerpf(key_rz[k], key_rz[k + 1], f)
				pos.x += lerpf(key_x[k], key_x[k + 1], f)
				pos.y += lerpf(key_y[k], key_y[k + 1], f)
				pos.z += lerpf(key_z[k], key_z[k + 1], f)
				break
		if not _impact_sent and _swing_t >= 0.45:
			_impact_sent = true
			impact.emit()
		if _swing_t >= 1.0:
			_swing_t = -1.0

	# Energetic 1st-person throw lunge (snowball [F] or firework [G]): cock back -> snappy whip -> follow-through.
	if _throw_t >= 0.0:
		_throw_t += delta / THROW_TIME
		var u := minf(_throw_t, 1.0)
		var pw := _throw_power
		if u < 0.24:
			var w := smoothstep(0.0, 0.24, u)
			pos.x += 0.08 * w * pw
			pos.y += 0.12 * w * pw
			pos.z += 0.12 * w * pw
			rot.x += 0.28 * w * pw
			rot.y -= 0.18 * w * pw
			rot.z -= 0.20 * w * pw
		elif u < 0.56:
			var f := smoothstep(0.24, 0.54, u)
			pos.x += lerpf(0.08, -0.04, f) * pw
			pos.y += lerpf(0.12, 0.04, f) * pw
			pos.z += lerpf(0.12, -0.18, f) * pw
			rot.x += lerpf(0.28, -0.22, f) * pw
			rot.y += lerpf(-0.18, 0.20, f) * pw
			rot.z += lerpf(-0.20, 0.28, f) * pw
		else:
			var r := 1.0 - smoothstep(0.56, 1.0, u)
			pos.x += -0.04 * r * pw
			pos.y += 0.04 * r * pw
			pos.z += -0.18 * r * pw
			rot.x += -0.22 * r * pw
			rot.y += 0.20 * r * pw
			rot.z += 0.28 * r * pw
		if _throw_t >= 1.0:
			_throw_t = -1.0

	# Packing a giant snowball: dip held tool slightly aside and show the swelling snowball below the crosshair!
	if _charge_vis > 0.005:
		var pat := sin(_idle_t * 14.0)
		var shake := sin(_idle_t * 38.0) * 0.009 * maxf(0.0, _charge_ratio - 0.65) / 0.35
		pos.x += (0.06 + pat * 0.014) * _charge_vis
		pos.y += (-0.06 + pat * 0.016 - 0.02 * _charge_ratio) * _charge_vis
		pos.z += (0.04 * _charge_ratio) * _charge_vis
		rot.z += (-0.10 + pat * 0.042 + shake * 2.0) * _charge_vis
		rot.x += (-0.06 + 0.06 * _charge_ratio) * _charge_vis
	if _charge_active and _charge_ball != null:
		var pat := sin(_idle_t * 14.0)
		var shake := sin(_idle_t * 38.0) * 0.008 * maxf(0.0, _charge_ratio - 0.65) / 0.35
		var bob_y := (-absf(c) * 0.012) * _move_blend
		_charge_ball.position = Vector3(
			lerpf(0.14, 0.05, _charge_ratio) + shake - _sway.x * 0.5,
			lerpf(-0.25, -0.23, _charge_ratio) + pat * 0.012 + bob_y + _sway.y * 0.5,
			lerpf(-0.62, -0.78, _charge_ratio))
		var sc := lerpf(0.70, 1.55, _charge_ratio)
		_charge_ball.scale = Vector3(sc * (1.0 + pat * 0.05), sc * (1.0 - pat * 0.05), sc)
		_charge_ball.rotation = Vector3(_idle_t * 1.4, _idle_t * 2.1, pat * 0.12)

	if _hit_jolt > 0.0:
		_hit_jolt = move_toward(_hit_jolt, 0.0, delta * 2.8)
		var j := _hit_jolt * _hit_jolt
		pos.y -= j * 0.11
		pos.z += j * 0.09
		rot.x += j * 0.24
		rot.z += j * 0.22 * _hit_side

	if _kd_fall > 0.0:
		pos.y -= 0.14 * _kd_fall
		rot.z += _kd_side * 0.34 * _kd_fall
		rot.x += 0.16 * _kd_fall

	_pivot.position = pos
	_pivot.rotation = rot


## Hand-packed lumpy snowball mesh with crisp warm-white top & frosty-blue underside shading for the viewmodel layer.
static func _build_snowball_mesh(radius: float) -> ArrayMesh:
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 12
	sm.rings = 6
	var arr := sm.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var cols := PackedColorArray()
	cols.resize(verts.size())
	for i in verts.size():
		var n := norms[i]
		# Gentle hand-packed lumpiness so the snowball visibly turns as the player packs it.
		var lump := 1.0 + 0.055 * sin(n.x * 5.0 + n.y * 3.0) + 0.045 * cos(n.z * 6.0 - n.y * 4.0)
		verts[i] = verts[i] * lump
		var lit := clampf(n.dot(Vector3(0.42, 0.78, 0.46)) * 0.5 + 0.5, 0.0, 1.0)
		cols[i] = Color("7ea8d8").lerp(Color("ffffff"), ease(lit, 0.75))
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_COLOR] = cols
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.96
	mesh.surface_set_material(0, mat)
	return mesh
