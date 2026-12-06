class_name Viewmodel
extends Node3D
## The nutcracker's arms and what they hold, attached to the camera. Procedural sway, walk bob and the dig swing.

signal impact

const LAYER := 1 << 19
const SWAP_TIME := 0.22
const THROW_TIME := 0.34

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
	var sm := SphereMesh.new()
	sm.radius = 0.075
	sm.height = 0.15
	sm.radial_segments = 10
	sm.rings = 5
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("f0f7ff")
	mat.emission_enabled = true
	mat.emission = Color("86b8e8")
	mat.emission_energy_multiplier = 0.28
	mat.roughness = 0.92
	sm.material = mat
	_charge_ball.mesh = sm
	_charge_ball.layers = LAYER
	_charge_ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_charge_ball.visible = false
	_pivot.add_child(_charge_ball)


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


## Snappy 1st-person throw lunge when tossing a snowball or firework.
func throw_lunge(power := 1.0) -> void:
	_throw_t = 0.0
	_throw_power = clampf(power, 0.8, 1.6)


## Quick flinch jolt on snowball or firework impact.
func hit_jolt(strength := 1.0) -> void:
	_hit_jolt = maxf(_hit_jolt, clampf(strength, 0.2, 1.2))
	_hit_side = -_hit_side


## Shows and grows a packed snowball right in front of the nutcracker hands while holding F.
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

	var stride_damp := 0.35 if _swing_t >= 0.0 else 1.0
	var carry := 0.72 if current == "bucket" else 1.0
	var idle_k := 1.0 - _move_blend
	var s := sin(bob_phase)
	var c := cos(bob_phase)
	var c2 := cos(bob_phase * 2.0)

	# Alive idle breathing + rhythmic walk stride + energetic sprint pump.
	var pos := Vector3(
		cos(_idle_t * 1.3) * 0.003 * idle_k - _sway.x,
		sin(_idle_t * 1.9) * 0.005 * idle_k + _sway.y,
		0.0)
	var rot := Vector3(
		sin(_idle_t * 1.9) * 0.008 * idle_k,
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
				rot.x += lerpf(key_rot[k], key_rot[k + 1], f)
				pos.z += lerpf(key_z[k], key_z[k + 1], f)
				pos.y += lerpf(key_y[k], key_y[k + 1], f)
				rot.z += sin(t * PI) * 0.12
				break
		if not _impact_sent and t >= 0.45:
			_impact_sent = true
			impact.emit()
		if _swing_t >= 1.0:
			_swing_t = -1.0

	if _throw_t >= 0.0:
		_throw_t += delta / THROW_TIME
		var u := minf(_throw_t, 1.0)
		var pw := _throw_power
		if u < 0.28:
			var w := smoothstep(0.0, 0.28, u)
			pos.z += 0.05 * w * pw
			pos.y += 0.04 * w * pw
			rot.x += 0.18 * w * pw
		elif u < 0.62:
			var f := smoothstep(0.28, 0.58, u)
			pos.z += lerpf(0.05, -0.13, f) * pw
			pos.y += lerpf(0.04, -0.06, f) * pw
			rot.x += lerpf(0.18, -0.28, f) * pw
			rot.z += sin(f * PI) * 0.16 * pw
		else:
			var r := 1.0 - smoothstep(0.62, 1.0, u)
			pos.z += -0.13 * r * pw
			pos.y += -0.06 * r * pw
			rot.x += -0.28 * r * pw
		if _throw_t >= 1.0:
			_throw_t = -1.0

	if _charge_active and _charge_ball != null:
		var pat := sin(_idle_t * 14.0)
		var shake := sin(_idle_t * 38.0) * 0.008 * maxf(0.0, _charge_ratio - 0.7) / 0.3
		pos.y += pat * 0.012 - 0.02 * _charge_ratio
		pos.z += 0.04 * _charge_ratio
		rot.z += pat * 0.032 + shake * 2.0
		rot.x += 0.08 * _charge_ratio
		_charge_ball.position = Vector3(
			lerpf(0.22, 0.19, _charge_ratio) + shake,
			lerpf(-0.27, -0.25, _charge_ratio) + pat * 0.012,
			lerpf(-0.56, -0.76, _charge_ratio))
		var sc := lerpf(0.7, 2.05, _charge_ratio)
		_charge_ball.scale = Vector3(sc * (1.0 + pat * 0.05), sc * (1.0 - pat * 0.05), sc)
		_charge_ball.rotation = Vector3(_idle_t * 1.4, _idle_t * 2.1, 0.0)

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
