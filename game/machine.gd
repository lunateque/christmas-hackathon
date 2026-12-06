class_name Machine
extends CharacterBody3D
## A drivable snow machine (wind-up snowplow or steam bulldozer). Its blade scoops snow into the hopper while it drives.

signal scooped(pos: Vector3, dir: Vector3)

const GRAVITY := 15.0
const TURN_RATE := 1.6
const ACCEL := 5.0
const LOOK_SENSITIVITY := 0.0024

var id := ""
var stats := {}
var hopper := 0.0
var driven := false
var look_yaw := 0.0
var look_pitch := -0.15
var snow: SnowField
var visual: Node3D
var _speed := 0.0
var _hopper_node: Node3D
var _seat: Node3D
var _wheels: Array[Node3D] = []
var _front := 1.6
var _fx_timer := 0.0
var _half_len := 1.0
var _blade: Node3D
var _half_wid := 0.7
var _turn_rate := TURN_RATE
var _accel := ACCEL
var _dig_radius := 0.5
## The machine's visual bounds in its own space, used to keep the walking camera out of it.
var local_box := AABB()


func setup(machine_id: String, snow_field: SnowField, blitz := false) -> void:
	id = machine_id
	stats = Catalog.machine_stats(id, blitz)
	_turn_rate = TURN_RATE * (Catalog.BLITZ_MACHINE_TURN_SCALE if blitz else 1.0)
	_accel = ACCEL * (Catalog.BLITZ_MACHINE_SPEED_SCALE if blitz else 1.0)
	_dig_radius = Catalog.BLITZ_MACHINE_DIG_RADIUS if blitz else 0.5
	snow = snow_field
	name = id.capitalize()
	collision_layer = 8
	# Machines ride on top of the snow (their height follows the snow surface), so they only
	# collide with buildings, props, the player, each other (8) and the workshop's machine gate (16).
	collision_mask = 1 | 4 | 8 | 16
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	visual = Art.machine(id)
	add_child(visual)
	_hopper_node = Art.find(visual, "Hopper") as Node3D
	_seat = Art.find(visual, "Seat") as Node3D
	_blade = Art.find(visual, "Blade") as Node3D
	for n in visual.find_children("*", "Node3D", true, false):
		var nm := String(n.name).to_lower()
		# Wheels and track hubs spin about their own X axis (the art puts their origin on the axle).
		if nm.contains("wheel") or nm.contains("hub"):
			_wheels.append(n)
	var box := _local_aabb()
	local_box = box
	_front = -box.position.z
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = clampf(minf(box.size.x, box.size.y) * 0.4, 0.4, 1.0)
	cap.height = maxf(box.size.z * 0.8, cap.radius * 2.0 + 0.1)
	cs.shape = cap
	cs.rotation_degrees.x = 90.0
	cs.position = Vector3(0.0, cap.radius + 0.15, box.get_center().z)
	_half_len = box.size.z * 0.4
	_half_wid = box.size.x * 0.4
	add_child(cs)
	_update_hopper()


func _local_aabb() -> AABB:
	var box := AABB(Vector3(-0.8, 0, -1.2), Vector3(1.6, 1.5, 2.4))
	var first := true
	for mi in visual.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		var t := _transform_to_self(m)
		var b: AABB = t * m.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


func _transform_to_self(n: Node3D) -> Transform3D:
	var t := n.transform
	var p := n.get_parent()
	while p != null and p != self:
		if p is Node3D:
			t = (p as Node3D).transform * t
		p = p.get_parent()
	return t


## Pushes `body` sideways out of the machine's bounds when its eye at `eye` would be inside them.
func push_out(body: CharacterBody3D, eye: Vector3, margin: float) -> void:
	var inv := global_transform.affine_inverse()
	var l: Vector3 = inv * eye
	var b := local_box.grow(margin)
	if not b.has_point(l):
		return
	var dx_neg := l.x - b.position.x
	var dx_pos := b.end.x - l.x
	var dz_neg := l.z - b.position.z
	var dz_pos := b.end.z - l.z
	var m := minf(minf(dx_neg, dx_pos), minf(dz_neg, dz_pos))
	var push := Vector3.ZERO
	if m == dx_neg:
		push.x = -dx_neg
	elif m == dx_pos:
		push.x = dx_pos
	elif m == dz_neg:
		push.z = -dz_neg
	else:
		push.z = dz_pos
	body.global_position += global_basis * push


func capacity() -> float:
	return float(stats["hopper"])


func is_full() -> bool:
	return hopper >= capacity() - 0.01


func seat_transform() -> Transform3D:
	var local := _seat.position if _seat != null else Vector3(0, 2, 0)
	local += stats.get("eye_offset", Vector3.ZERO)
	var b := Basis(Vector3.UP, global_rotation.y) * Basis.from_euler(Vector3(look_pitch, look_yaw, 0.0))
	return Transform3D(b, visual.global_transform * local)


func look(relative: Vector2) -> void:
	look_yaw = clampf(look_yaw - relative.x * LOOK_SENSITIVITY, deg_to_rad(-100.0), deg_to_rad(100.0))
	look_pitch = clampf(look_pitch - relative.y * LOOK_SENSITIVITY, deg_to_rad(-60.0), deg_to_rad(40.0))


func _physics_process(delta: float) -> void:
	var throttle := 0.0
	var steer := 0.0
	if driven:
		throttle = Input.get_axis("move_back", "move_forward")
		steer = Input.get_axis("move_right", "move_left")
	var max_speed: float = stats["speed"]
	var target := throttle * max_speed * (1.0 if throttle >= 0.0 else 0.5)
	_speed = move_toward(_speed, target, _accel * delta)
	if absf(_speed) > 0.05 and steer != 0.0:
		var turn := steer * _turn_rate * delta * signf(_speed) * clampf(absf(_speed) / 2.0, 0.3, 1.0)
		rotate_y(turn)
	var fwd := -global_basis.z
	velocity = Vector3(fwd.x * _speed, 0.0, fwd.z * _speed)
	move_and_slide()
	_ride_surface(delta)
	for w in _wheels:
		w.rotate_object_local(Vector3.RIGHT, -_speed * delta / 0.45)
	var scooping := _speed > 0.3 and not is_full()
	if scooping:
		_scoop(delta)
	# The blade drops to the snow while scooping and lifts when idle or full (pivot at its hinge).
	if _blade != null:
		_blade.rotation.x = lerpf(_blade.rotation.x, 0.0 if scooping else 0.3, minf(1.0, delta * 5.0))
	_fx_timer = maxf(0.0, _fx_timer - delta)


## Sits on the snow surface and tilts the body with it.
func _ride_surface(delta: float) -> void:
	var f := global_position - global_basis.z * _half_len
	var b := global_position + global_basis.z * _half_len
	var l := global_position - global_basis.x * _half_wid
	var r := global_position + global_basis.x * _half_wid
	var hf := snow.depth_at(f.x, f.z) if snow.in_area(f.x, f.z) else 0.0
	var hb := snow.depth_at(b.x, b.z) if snow.in_area(b.x, b.z) else 0.0
	var hl := snow.depth_at(l.x, l.z) if snow.in_area(l.x, l.z) else 0.0
	var hr := snow.depth_at(r.x, r.z) if snow.in_area(r.x, r.z) else 0.0
	var target := maxf((hf + hb + hl + hr) * 0.25, 0.0)
	global_position.y = lerpf(global_position.y, target, minf(1.0, delta * 6.0))
	var pitch := atan2(hf - hb, _half_len * 2.0)
	var roll := atan2(hl - hr, _half_wid * 2.0)
	visual.rotation.x = lerp_angle(visual.rotation.x, pitch, minf(1.0, delta * 6.0))
	visual.rotation.z = lerp_angle(visual.rotation.z, -roll, minf(1.0, delta * 6.0))


func _scoop(delta: float) -> void:
	var width: float = stats["blade"]
	var k := maxi(2, ceili(width / _dig_radius))
	var factor := clampf(_speed / float(stats["speed"]), 0.0, 1.0)
	var units := float(stats["rate"]) * factor * delta
	units = minf(units, capacity() - hopper)
	var per := units / Catalog.UNITS_PER_M3 / float(k)
	var got := 0.0
	var right := global_basis.x
	var center := global_position - global_basis.z * (_front + 0.25)
	for i in k:
		var off := (float(i) / float(k - 1) - 0.5) * width
		got += snow.dig(center + right * off, _dig_radius, per)
	if got > 0.0:
		hopper = minf(capacity(), hopper + got * Catalog.UNITS_PER_M3)
		_update_hopper()
		if _fx_timer <= 0.0:
			_fx_timer = 0.12
			scooped.emit(center + Vector3.UP * 0.4, Vector3.UP * 1.2 - global_basis.z * 0.4)


func take_all() -> float:
	var u := hopper
	hopper = 0.0
	_update_hopper()
	return u


func _update_hopper() -> void:
	if _hopper_node != null:
		var r := hopper / capacity()
		_hopper_node.scale.y = maxf(0.001, r)
		_hopper_node.visible = r > 0.01
