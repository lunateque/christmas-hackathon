class_name MouseThief
extends CharacterBody3D
## One of the Mouse King's thieves (game/events.gd sends them). It runs at the player over the snow, snatches
## the snow in the bucket and a share of the acorns, and runs back to the edge of the town with them. A hit with
## the shovel (or a machine running it down) knocks it out: it drops what it carried and a few acorns of its own.
## Faces -Z, origin at the feet.

const MODEL := "res://assets/models/mouse_thief.glb"
const ACORN := "res://assets/models/acorn.glb"
const HEIGHT := 1.12                 # metres, clearly visible above snowdrifts (about half the Mouse King)
const CHASE_SPEED := 3.6             # the player walks 4.8: you can always catch one
const FLEE_SPEED := 3.0             # slowed by the bucket and the acorns: a chase you win
const GRAB_RANGE := 1.4
const GRAVITY := 15.0
const FEET_X := 0.15                 # model units: the middle of the feet along the model's +X
const RUN_HIPS_SHIFT := 0.388        # model units: run clip shifts mixamorig:Hips +X relative to idle

enum State { CHASE, FLEE, WAIT, GONE, RAID_TREE }

var state := State.CHASE
var target := Vector3.ZERO           # where it runs: the player, the tree, or its way out
var home := Vector3.ZERO             # the edge of the town it came from and runs back to
var loot_acorns := 0
var loot_snow := 0.0
var age := 0.0
var stuck := 0.0                     # seconds it has barely moved while running somewhere
var raider := false                  # true when sent to raid the Great Christmas Tree
var raid_slot := 0                   # angle slot around the tree so raiders spread out
var raid_pile_t := 0.0               # timer between snow piles kicked up at the tree

var _model: Node3D
var _anim: AnimationPlayer
var _bucket: Node3D                   # the stolen bucket, hanging from the right hand by its handle
var _acorn: Node3D                    # the stolen acorn, in the left hand
var _bucket_h := 0.0
var _skel: Skeleton3D
var _hand_r := -1
var _hand_l := -1
var _anim_now := ""
var _anim_acc := 0.0
var _model_scale := 1.0
var _base_y := 0.0
var _base_z := 0.0
var _jump_cool := 0.0
var _dust_t := 0.0
var _steer_t := 0.0
var _steer_sign := 1.0
var _phase_t := 0.0
static var _fingers_cut := false
const ANIM_STEP := 1.0 / 30.0         # crisp 30 Hz toy scurry (18 Hz far) without slow-mo glide
const ANIM_STEP_FAR := 1.0 / 18.0
const RUN_ANIM_RATE := 1.95           # matches the 1.27 s run cycle to the 3.6 m/s scurry speed
const FAR := 20.0
const FINGER_BONES := ["Thumb", "Index", "Middle", "Ring", "Pinky"]
var _hop := 0.0


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1 | 2           # the world and the snow: it runs over the snow and round the props
	floor_max_angle = deg_to_rad(65.0)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.25
	capsule.height = HEIGHT
	shape.shape = capsule
	shape.position.y = HEIGHT * 0.5
	add_child(shape)
	_model = _load_model()
	add_child(_model)
	_anim = _model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim != null:
		_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		_cut_finger_tracks()
	_skel = _find_skeleton(_model)
	if _skel != null:
		for b in _skel.get_bone_count():
			var bn := _skel.get_bone_name(b)
			if bn.ends_with("RightHand"):
				_hand_r = b
			elif bn.ends_with("LeftHand"):
				_hand_l = b
	_play("run")


## The fingers are 30 of the 67 bones and never seen at this size: their tracks go (once, the animations are
## shared by all the mice).
func _cut_finger_tracks() -> void:
	if _fingers_cut:
		return
	_fingers_cut = true
	for a in _anim.get_animation_list():
		var anim := _anim.get_animation(a)
		for t in range(anim.get_track_count() - 1, -1, -1):
			var path := str(anim.track_get_path(t))
			for f in FINGER_BONES:
				if f in path:
					anim.remove_track(t)
					break


func _find_skeleton(n: Node) -> Skeleton3D:
	for c in n.find_children("*", "Skeleton3D", true, false):
		return c as Skeleton3D
	return null


func _load_model() -> Node3D:
	if ResourceLoader.exists(MODEL):
		var m: Node3D = (load(MODEL) as PackedScene).instantiate()
		var aabb := _aabb(m)
		var s := HEIGHT / maxf(aabb.size.y, 0.01)
		_model_scale = s
		m.scale = Vector3.ONE * s
		_base_y = -aabb.position.y * s
		m.position.y = _base_y
		# Tripo's mouse faces +X (its tail points to -X, the arms of the T pose lie along Z) and stands
		# 0.15 m (model units) forward of its origin: turn it to face -Z and put its feet on the origin
		m.rotation.y = PI * 0.5
		_base_z = FEET_X * s
		m.position.z = _base_z
		return m
	# a stand-in until the model is there: a grey block with a crimson cap
	var root := Node3D.new()
	var body := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.4, HEIGHT * 0.8, 0.35)
	body.mesh = box
	body.position.y = HEIGHT * 0.4
	root.add_child(body)
	return root


func _aabb(n: Node) -> AABB:
	var out := AABB()
	var first := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var t := Transform3D.IDENTITY
		var p: Node = m
		while p != null and p != n:
			if p is Node3D:
				t = (p as Node3D).transform * t
			p = p.get_parent()
		var b := t * m.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out


func _play(name_part: String) -> void:
	if _anim == null or _anim_now == name_part:
		return
	for a in _anim.get_animation_list():
		if name_part in a.to_lower():
			var anim := _anim.get_animation(a)
			anim.loop_mode = Animation.LOOP_LINEAR
			_anim.play(a, 0.2)
			_anim_now = name_part
			return


## Holds what it stole: the bucket in the right hand by its handle, the acorn in the left hand. They are
## placed at the hand bones every frame (see _hold_in_hands), so they swing with the run.
func carry(bucket_scene: PackedScene, acorn_scene: PackedScene) -> void:
	drop_carry()
	if loot_snow > 0.0 and bucket_scene != null:
		_bucket = _sized(bucket_scene.instantiate() as Node3D, 0.36)
		_bucket_h = 0.36
	if loot_acorns > 0 and acorn_scene != null:
		_acorn = _sized(acorn_scene.instantiate() as Node3D, 0.22)
	_hold_in_hands()


## A holder node, top level (it follows the hand, not the body's turn), with `n` sized to `height` metres
## and its bottom middle at the holder's origin.
func _sized(n: Node3D, height: float) -> Node3D:
	var holder := Node3D.new()
	holder.top_level = true
	add_child(holder)
	holder.add_child(n)
	var b := _aabb(n)
	var s := height / maxf(b.size.y, 0.01)
	n.scale = Vector3.ONE * s
	n.position = Vector3(-b.get_center().x * s, -b.position.y * s, -b.get_center().z * s)
	return holder


func drop_carry() -> void:
	for n in [_bucket, _acorn]:
		if n != null:
			n.queue_free()
	_bucket = null
	_acorn = null


func _hand(idx: int) -> Vector3:
	if _skel == null or idx < 0:
		return global_position + Vector3(0, HEIGHT * 0.55, 0)
	return _skel.global_transform * _skel.get_bone_global_pose(idx).origin


func _hold_in_hands() -> void:
	var upright := Basis(Vector3.UP, rotation.y)
	if _bucket != null:
		var h := _hand(_hand_r)
		# the handle top sits in the hand, the bucket hangs under it with a little swing
		_bucket.global_transform = Transform3D(upright * Basis(Vector3.FORWARD, sin(age * 9.0) * 0.12), h - Vector3(0, _bucket_h + 0.05, 0))
	if _acorn != null:
		var h := _hand(_hand_l)
		_acorn.global_transform = Transform3D(upright, h - Vector3(0, 0.13, 0))


## Out of the game until sent: hidden, not moving, nothing carried.
func park() -> void:
	drop_carry()
	visible = false
	set_physics_process(false)
	process_mode = Node.PROCESS_MODE_DISABLED
	global_position = Vector3(0, -50, 0)
	velocity = Vector3.ZERO


## Back in the game at `pos`, ready to chase.
func unpark(pos: Vector3) -> void:
	process_mode = Node.PROCESS_MODE_INHERIT
	visible = true
	state = State.CHASE
	age = 0.0
	stuck = 0.0
	loot_acorns = 0
	loot_snow = 0.0
	raider = false
	raid_slot = 0
	raid_pile_t = 0.0
	_jump_cool = 0.0
	_dust_t = 0.0
	_steer_t = 0.0
	_steer_sign = 1.0
	_phase_t = 0.0
	collision_mask = 1 | 2
	global_position = pos
	velocity = Vector3.ZERO


func has_loot() -> bool:
	return loot_acorns > 0 or loot_snow > 0.0


## Moves towards `target` at its speed; the caller (Events) decides where that is.
func step(delta: float, fx: SnowFx = null) -> void:
	age += delta
	_jump_cool = maxf(0.0, _jump_cool - delta)
	_steer_t = maxf(0.0, _steer_t - delta)
	if _phase_t > 0.0:
		_phase_t = maxf(0.0, _phase_t - delta)
		if _phase_t <= 0.0:
			collision_mask = 1 | 2
	var speed := 0.0
	match state:
		State.CHASE:
			speed = CHASE_SPEED
		State.FLEE:
			speed = FLEE_SPEED
		State.RAID_TREE:
			speed = CHASE_SPEED
	var d := target - global_position
	d.y = 0.0
	var v := Vector3.ZERO
	if speed > 0.0 and d.length() > 0.25:
		var move_dir := d.normalized()
		if _steer_t > 0.0 and _phase_t <= 0.0:
			move_dir = move_dir.rotated(Vector3.UP, _steer_sign * 1.1)
		v = move_dir * speed
		var yaw := atan2(-v.x, -v.z)
		rotation.y = lerp_angle(rotation.y, yaw, minf(1.0, delta * 9.0))
	velocity.x = v.x
	velocity.z = v.z
	velocity.y = 0.0 if is_on_floor() or _phase_t > 0.0 else velocity.y - GRAVITY * delta
	move_and_slide()
	if _phase_t > 0.0 and global_position.y < 0.05:
		global_position.y = 0.05
	if global_position.y < -1.5:      # slipped through a gap in the floor: back on top
		global_position.y = 0.6
		velocity.y = 0.0
	# hops over a low obstacle once in a while without pogo-spamming against fences
	if is_on_floor() and is_on_wall() and v.length() > 0.1 and _jump_cool <= 0.0 and _phase_t <= 0.0:
		velocity.y = 3.2
		_jump_cool = 0.9
	var moved := Vector2(get_real_velocity().x, get_real_velocity().z).length()
	stuck = stuck + delta if v.length() > 0.1 and moved < 0.4 else 0.0
	if _phase_t <= 0.0 and stuck > 0.25 and _steer_t <= 0.0:
		var wn := get_wall_normal()
		if wn.length() > 0.1:
			var tangent := Vector3(-wn.z, 0.0, wn.x)
			_steer_sign = 1.0 if tangent.dot(d) >= 0.0 else -1.0
		else:
			_steer_sign = -_steer_sign
		_steer_t = 0.55
	if _phase_t <= 0.0 and stuck > 0.85:
		_phase_t = 0.65
		collision_mask = 2
		stuck = 0.0
	var running := v.length() > 0.1
	_play("run" if running else "idle")
	if _anim != null:
		var rate := RUN_ANIM_RATE if running else 1.15
		_anim_acc += delta * rate
		var cam := get_viewport().get_camera_3d()
		var far := cam != null and cam.global_position.distance_to(global_position) > FAR
		if _anim_acc >= (ANIM_STEP_FAR if far else ANIM_STEP):
			_anim.advance(_anim_acc)
			_anim_acc = 0.0
	if _model != null:
		# Compensate the run/idle Hips X shift smoothly and add an energetic toy-mouse scurry waddle
		var want_z := _base_z + (RUN_HIPS_SHIFT * _model_scale if _anim_now == "run" else 0.0)
		_model.position.z = lerpf(_model.position.z, want_z, minf(1.0, delta * 14.0))
		if running:
			_hop += delta * 15.0
			_model.position.y = _base_y + absf(sin(_hop)) * 0.055
			# Model is rotated +90 deg around Y: local Z is pitch (forward lean), local X is roll (scurry waddle)
			_model.rotation.z = lerpf(_model.rotation.z, -0.10, minf(1.0, delta * 10.0))
			_model.rotation.x = lerpf(_model.rotation.x, sin(_hop) * 0.08, minf(1.0, delta * 14.0))
		else:
			_model.position.y = lerpf(_model.position.y, _base_y, minf(1.0, delta * 10.0))
			_model.rotation.x = lerpf(_model.rotation.x, 0.0, minf(1.0, delta * 10.0))
			_model.rotation.z = lerpf(_model.rotation.z, 0.0, minf(1.0, delta * 10.0))
	if fx != null and running and is_on_floor():
		_dust_t += delta
		if _dust_t >= 0.32:
			_dust_t = 0.0
			fx.dust(global_position, 0.45)
	_hold_in_hands()
