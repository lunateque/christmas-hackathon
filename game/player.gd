class_name Player
extends CharacterBody3D
## First-person nutcracker: walk, jump, look. Only the arms are ever seen (the viewmodel, drawn by the camera rig).

const SPEED := 4.8
const SPRINT_SPEED := 6.8
const ACCEL := 14.0
const AIR_ACCEL := 4.0
const JUMP_VELOCITY := 5.4
const GRAVITY := 15.0
const EYE_HEIGHT := 1.5
const MOUSE_SENSITIVITY := 0.0024
const JUMP_BUFFER := 0.15
const COYOTE_TIME := 0.12
const RADIUS := 0.32
const HEIGHT := 1.7

var yaw := 0.0
var pitch := 0.0
var controls_enabled := true
## Dazed by a firework (game/fireworks.gd): no walking or jumping, and a knock back slides out slowly.
var stunned := false
var sprinting := false
var move_speed := 0.0
var bob_phase := 0.0
var _jump_buffer := 0.0
var _coyote := 0.0


func _ready() -> void:
	collision_layer = 4
	# Buildings and props, the snow, and the parked machines (layer 8) so the camera never ends up inside one.
	collision_mask = 1 | SnowField.PHYSICS_LAYER | 8 | 32      # 32: small decor only the player bumps into (tools/build_scenes.gd walk_only)
	floor_max_angle = deg_to_rad(52.0)
	floor_snap_length = 0.45
	safe_margin = 0.02
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = RADIUS
	cap.height = HEIGHT
	cs.shape = cap
	cs.position.y = HEIGHT * 0.5
	add_child(cs)


func place(t: Transform3D) -> void:
	global_position = t.origin
	var fwd := -t.basis.z
	yaw = atan2(-fwd.x, -fwd.z)
	pitch = 0.0
	velocity = Vector3.ZERO


func look(relative: Vector2) -> void:
	yaw -= relative.x * MOUSE_SENSITIVITY
	pitch = clampf(pitch - relative.y * MOUSE_SENSITIVITY, deg_to_rad(-85.0), deg_to_rad(85.0))


func look_basis() -> Basis:
	return Basis.from_euler(Vector3(pitch, yaw, 0.0))


func eye_transform() -> Transform3D:
	return Transform3D(look_basis(), global_position + Vector3.UP * EYE_HEIGHT)


func flat_forward() -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


func _physics_process(delta: float) -> void:
	var input := Vector2.ZERO
	var want_sprint := false
	if controls_enabled and not stunned:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		want_sprint = (InputMap.has_action("sprint") and Input.is_action_pressed("sprint")) or Input.is_physical_key_pressed(KEY_SHIFT)
		if Input.is_action_just_pressed("jump"):
			_jump_buffer = JUMP_BUFFER
	sprinting = controls_enabled and not stunned and want_sprint and input.length() > 0.1 and input.y <= 0.1
	var wish := (Basis(Vector3.UP, yaw) * Vector3(input.x, 0.0, input.y))
	if wish.length() > 1.0:
		wish = wish.normalized()
	var on_floor := is_on_floor()
	_coyote = COYOTE_TIME if on_floor else maxf(0.0, _coyote - delta)
	_jump_buffer = maxf(0.0, _jump_buffer - delta)
	var accel := ACCEL if on_floor else AIR_ACCEL
	if stunned:
		accel = AIR_ACCEL * 0.6
	var max_speed := SPRINT_SPEED if sprinting else SPEED
	var target := wish * max_speed
	velocity.x = move_toward(velocity.x, target.x, accel * max_speed * delta)
	velocity.z = move_toward(velocity.z, target.z, accel * max_speed * delta)
	if not on_floor:
		velocity.y -= GRAVITY * delta
	if _jump_buffer > 0.0 and _coyote > 0.0:
		velocity.y = JUMP_VELOCITY
		_jump_buffer = 0.0
		_coyote = 0.0
		floor_snap_length = 0.0
	elif on_floor:
		floor_snap_length = 0.45
	move_and_slide()
	# Never fall out of the world if something goes wrong with collision.
	if global_position.y < -5.0:
		global_position.y = 2.0
		velocity = Vector3.ZERO
	var speed := Vector2(velocity.x, velocity.z).length()
	move_speed = speed
	if on_floor and speed > 0.5:
		bob_phase += delta * speed * (2.45 if sprinting else 2.2)
