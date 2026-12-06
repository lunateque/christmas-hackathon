class_name MouseKing
extends CharacterBody3D
## The Mouse King boss (game/events.gd sends him into the square). Built from the toy mouse mesh at towering
## scale with five gleaming golden crowns in a royal halo, a crimson ermine-trimmed cape, and a toy saber.
## Every hit knocks a golden crown spinning into the snow; after five hits he retreats in defeat.
## Faces -Z, origin at the feet.

const MODEL := "res://assets/models/mouse_thief.glb"
const HEIGHT := 2.45
const MAX_CROWNS := 5
const MARCH_SPEED := 2.6
const RETREAT_SPEED := 6.2
const GRAVITY := 15.0
const FEET_X := 0.15
const HIT_RADIUS := 1.15

const GOLD := Color("f0c85a")
const GOLD_HI := Color("fff0a8")
const GOLD_DEEP := Color("96691c")
const CRIMSON := Color("7a121e")
const CRIMSON_DARK := Color("420810")
const ERMINE := Color("f2e2c6")
const INK := Color("17131c")
const RUBY := Color("e0384a")
const STEEL := Color("cfd6f0")
const SPARK_COLORS := [Color("f0c85a"), Color("fff0a8"), Color("e0384a"), Color("f6e6cf")]

# Knock-off order: outer left, outer right, inner left, inner right, grand centre crown last.
const CROWN_ORDER := [0, 4, 1, 3, 2]
const CROWN_SLOTS := [
	{"pos": Vector3(-0.74, 0.04, 0.08), "tilt": 0.48, "scale": 0.74},
	{"pos": Vector3(-0.39, 0.22, 0.04), "tilt": 0.24, "scale": 0.86},
	{"pos": Vector3(0.0, 0.28, -0.02), "tilt": 0.0, "scale": 1.10},
	{"pos": Vector3(0.39, 0.22, 0.04), "tilt": -0.24, "scale": 0.86},
	{"pos": Vector3(0.74, 0.04, 0.08), "tilt": -0.48, "scale": 0.74},
]

enum State { MARCH, BESIEGE_TREE, STAGGER, RETREAT, GONE }

var state := State.GONE
var target := Vector3.ZERO
var home := Vector3.ZERO
var crowns := MAX_CROWNS
var age := 0.0
var hit_cool := 0.0
var machine_cool := 0.0
var pile_timer := 0.0
var snow_piled := 0.0
var reached_tree := false

var _model: Node3D
var _anim: AnimationPlayer
var _skel: Skeleton3D
var _head_bone := -1
var _hand_r := -1
var _anim_now := ""
var _anim_acc := 0.0
var _crown_rig: Node3D
var _crown_nodes: Array[Node3D] = []
var _cape_pivot: Node3D
var _saber: Node3D
var _aura_light: OmniLight3D
var _stagger_t := 0.0
var _flash_t := 0.0
var _step_t := 0.0
var _stuck_t := 0.0
var _steer_t := 0.0
var _steer_sign := 1.0
var _phase_t := 0.0
var _jump_cool := 0.0
var _flying_crowns: Array = []       # {node, vel, spin, t}
var _flash_mat: StandardMaterial3D
var _body_meshes: Array[MeshInstance3D] = []
const ANIM_STEP := 1.0 / 18.0


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1 | 2
	floor_max_angle = deg_to_rad(65.0)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.34
	capsule.height = HEIGHT
	shape.shape = capsule
	shape.position.y = HEIGHT * 0.5
	add_child(shape)

	_model = _load_model()
	add_child(_model)
	for mi in _model.find_children("*", "MeshInstance3D", true, false):
		_body_meshes.append(mi as MeshInstance3D)
	_anim = _model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim != null:
		_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_skel = _find_skeleton(_model)
	_run_in_place()
	if _skel != null:
		for b in _skel.get_bone_count():
			var bn := _skel.get_bone_name(b)
			if bn.ends_with("Head"):
				_head_bone = b
			elif bn.ends_with("RightHand"):
				_hand_r = b

	_build_cape()
	_build_crowns()
	_build_saber()
	_build_aura()
	_flash_mat = StandardMaterial3D.new()
	_flash_mat.albedo_color = Color(1.0, 0.92, 0.65, 0.55)
	_flash_mat.emission_enabled = true
	_flash_mat.emission = GOLD_HI
	_flash_mat.emission_energy_multiplier = 1.6
	_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_play("run")


## The mouse's run clip carries the hips about 0.4 model units forward of their rest (almost a metre at the
## king's size), so the running body left his root behind: the hit test, the collision capsule and the crowns
## all stayed a metre back. The king gets his own copy of the clips (the thieves share the model) with the hips
## held over the rest spot in the ground plane; the bob up and down stays.
func _run_in_place() -> void:
	if _anim == null or _skel == null or not _anim.has_animation_library(""):
		return
	var lib := _anim.get_animation_library("").duplicate(true) as AnimationLibrary
	_anim.remove_animation_library("")
	_anim.add_animation_library("", lib)
	for an in lib.get_animation_list():
		var a := lib.get_animation(an)
		for t in a.get_track_count():
			if a.track_get_type(t) != Animation.TYPE_POSITION_3D:
				continue
			var bone := _skel.find_bone(str(a.track_get_path(t).get_concatenated_subnames()))
			if bone < 0 or _skel.get_bone_parent(bone) != -1:
				continue
			var rest := _skel.get_bone_rest(bone).origin
			for k in a.track_get_key_count(t):
				var v: Vector3 = a.track_get_key_value(t, k)
				a.track_set_key_value(t, k, Vector3(rest.x, v.y, rest.z))


func _find_skeleton(n: Node) -> Skeleton3D:
	for c in n.find_children("*", "Skeleton3D", true, false):
		return c as Skeleton3D
	return null


func _load_model() -> Node3D:
	if ResourceLoader.exists(MODEL):
		var m: Node3D = (load(MODEL) as PackedScene).instantiate()
		var aabb := _aabb(m)
		var s := HEIGHT / maxf(aabb.size.y, 0.01)
		m.scale = Vector3.ONE * s
		m.position.y = -aabb.position.y * s
		m.rotation.y = PI * 0.5
		m.position.z += FEET_X * s
		return m
	var root := Node3D.new()
	var body := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.95, HEIGHT * 0.85, 0.8)
	box.material = _mat(Color("5d5a6a"))
	body.mesh = box
	body.position.y = HEIGHT * 0.425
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


# ------------------------------------------------------------------ royal regalia
func _build_cape() -> void:
	# The mantle and the cloak ride the chest bone, so they lean, bob and turn with the running body instead of
	# hanging still beside it. The holder puts them back in the king's own space at the rest pose, so the
	# positions below are in metres from the feet, like everything else here.
	var chest := _bone_holder("Spine2")
	# Sleek ermine shoulder mantle + royal brass & ruby chest clasp, round the neck
	var mantle := Node3D.new()
	mantle.name = "Mantle"
	mantle.position = Vector3(0.0, 1.48, 0.04)
	chest.add_child(mantle)
	_cyl(mantle, 0.34, 0.44, 0.16, Vector3(0.0, 0.0, 0.06), ERMINE, 10)
	for i in 8:
		var a := TAU * float(i) / 8.0
		_box(mantle, Vector3(0.04, 0.06, 0.04), Vector3(cos(a) * 0.40, -0.01, 0.06 + sin(a) * 0.40), INK)
	# Gold shoulder pauldrons
	for side in [-1.0, 1.0]:
		_box(mantle, Vector3(0.18, 0.07, 0.22), Vector3(side * 0.40, 0.04, 0.02), GOLD, 0.65, 0.45)
	# Chest clasp
	_cyl(mantle, 0.09, 0.09, 0.05, Vector3(0.0, -0.02, -0.35), GOLD, 8, 0.7, 0.55).rotation_degrees.x = 90.0
	_box(mantle, Vector3(0.055, 0.055, 0.065), Vector3(0.0, -0.02, -0.37), RUBY, 0.2, 1.4)

	# Draped pleated royal crimson cloak hinged behind the shoulders
	_cape_pivot = Node3D.new()
	_cape_pivot.name = "RoyalCape"
	_cape_pivot.position = Vector3(0.0, 1.44, 0.26)     # on the shoulders, against the back
	chest.add_child(_cape_pivot)
	var cloak := MeshInstance3D.new()
	cloak.mesh = _cloak_mesh()
	var cmat := StandardMaterial3D.new()
	cmat.vertex_color_use_as_albedo = true
	cmat.roughness = 0.92
	cmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	cloak.material_override = cmat
	_cape_pivot.add_child(cloak)


## A node that follows `bone` (BoneAttachment3D) but whose own space is the king's at the rest pose. Without a
## skeleton (the fallback block body) it is the king itself.
func _bone_holder(bone: String) -> Node3D:
	if _skel == null:
		return self
	var idx := -1
	for b in _skel.get_bone_count():
		if _skel.get_bone_name(b).ends_with(bone):
			idx = b
			break
	if idx < 0:
		return self
	var att := BoneAttachment3D.new()
	att.name = "Attach" + bone
	att.bone_name = _skel.get_bone_name(idx)
	_skel.add_child(att)
	var holder := Node3D.new()
	holder.name = bone + "Space"
	att.add_child(holder)
	# king space -> skeleton space -> the bone at rest; the holder undoes it
	var skel_in_king := global_transform.affine_inverse() * _skel.global_transform
	holder.transform = (skel_in_king * _skel.get_bone_global_rest(idx)).affine_inverse()
	return holder


func _cloak_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Sleek pleated royal cloak hanging gracefully from shoulders (y = 0) down to ankles (y = -1.32)
	var rows := [
		{"y": 0.0, "w": 0.44, "z": 0.0, "col": CRIMSON},
		{"y": -0.42, "w": 0.54, "z": 0.12, "col": CRIMSON},
		{"y": -0.92, "w": 0.64, "z": 0.24, "col": CRIMSON.darkened(0.14)},
		{"y": -1.20, "w": 0.70, "z": 0.32, "col": CRIMSON_DARK},
		{"y": -1.32, "w": 0.72, "z": 0.36, "col": ERMINE},
	]
	var segs := 8
	for r in rows.size() - 1:
		var a: Dictionary = rows[r]
		var b: Dictionary = rows[r + 1]
		var col: Color = b["col"]
		for s in segs:
			var t0 := float(s) / float(segs)
			var t1 := float(s + 1) / float(segs)
			var u0 := (t0 - 0.5) * 2.0
			var u1 := (t1 - 0.5) * 2.0
			# Vertical fabric pleats along the cloak
			var pleat0 := sin(t0 * PI * 4.0) * 0.055 * (float(r) / 4.0)
			var pleat1 := sin(t1 * PI * 4.0) * 0.055 * (float(r) / 4.0)
			var pleat0_b := sin(t0 * PI * 4.0) * 0.055 * (float(r + 1) / 4.0)
			var pleat1_b := sin(t1 * PI * 4.0) * 0.055 * (float(r + 1) / 4.0)
			var bow0 := (1.0 - u0 * u0) * 0.14
			var bow1 := (1.0 - u1 * u1) * 0.14
			var p00 := Vector3(u0 * a["w"], a["y"], a["z"] + bow0 + pleat0)
			var p10 := Vector3(u1 * a["w"], a["y"], a["z"] + bow1 + pleat1)
			var p11 := Vector3(u1 * b["w"], b["y"], b["z"] + bow1 + pleat1_b)
			var p01 := Vector3(u0 * b["w"], b["y"], b["z"] + bow0 + pleat0_b)
			var fold_shade := 0.82 + 0.20 * cos((t0 + t1) * PI * 2.0)
			var c := Color(col.r * fold_shade, col.g * fold_shade, col.b * fold_shade)
			if r == rows.size() - 2 and s % 2 == 0:
				c = c.lerp(INK, 0.18)    # subtle ermine flecking along the bottom hem
			var n := (p01 - p00).cross(p10 - p00).normalized()
			st.set_normal(n)
			st.set_color(c)
			for v in [p00, p10, p11, p00, p11, p01]:
				st.add_vertex(v)
	return st.commit()


func _build_crowns() -> void:
	_crown_rig = Node3D.new()
	_crown_rig.name = "CrownHalo"
	_crown_rig.position = Vector3(0.0, HEIGHT * 0.94, 0.0)
	add_child(_crown_rig)
	_crown_nodes.clear()
	for i in MAX_CROWNS:
		var slot: Dictionary = CROWN_SLOTS[i]
		var c := _make_crown(float(slot["scale"]))
		c.name = "Crown%d" % i
		c.position = slot["pos"]
		c.rotation.z = float(slot["tilt"])
		_crown_rig.add_child(c)
		_crown_nodes.append(c)


static func _make_crown(sc: float) -> Node3D:
	var root := Node3D.new()
	root.scale = Vector3.ONE * sc
	# Base ring
	_cyl(root, 0.19, 0.16, 0.11, Vector3(0.0, 0.05, 0.0), GOLD, 8, 0.65, 0.65)
	_cyl(root, 0.20, 0.19, 0.03, Vector3(0.0, 0.01, 0.0), GOLD_DEEP, 8, 0.65, 0.35)
	# Velvet inner cap
	_cyl(root, 0.14, 0.14, 0.12, Vector3(0.0, 0.07, 0.0), CRIMSON, 8)
	# Five tall golden spikes with tips
	for k in 5:
		var a := TAU * float(k) / 5.0 - PI * 0.5
		var rx := cos(a) * 0.155
		var rz := sin(a) * 0.155
		var h := 0.16 if k == 0 else 0.13
		_box(root, Vector3(0.055, h, 0.045), Vector3(rx, 0.11 + h * 0.45, rz), GOLD, 0.65, 0.7)
		var orb := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.032
		sm.height = 0.064
		sm.radial_segments = 6
		sm.rings = 3
		sm.material = _mat(GOLD_HI, 0.5, 1.0)
		orb.mesh = sm
		orb.position = Vector3(rx, 0.12 + h, rz)
		root.add_child(orb)
	# Front ruby jewel
	_box(root, Vector3(0.065, 0.075, 0.035), Vector3(0.0, 0.06, -0.18), RUBY, 0.2, 1.4)
	return root


func _build_saber() -> void:
	_saber = Node3D.new()
	_saber.name = "RoyalSaber"
	_saber.top_level = true
	add_child(_saber)
	# Pommel + grip + brass guard + gleaming blade pointing along +Y / -Z
	_cyl(_saber, 0.045, 0.045, 0.22, Vector3(0.0, 0.0, 0.0), INK, 6)
	_box(_saber, Vector3(0.09, 0.06, 0.28), Vector3(0.0, 0.12, -0.02), GOLD, 0.65, 0.6)
	_box(_saber, Vector3(0.04, 1.05, 0.11), Vector3(0.0, 0.66, -0.02), STEEL, 0.7, 0.35)
	_box(_saber, Vector3(0.035, 0.22, 0.07), Vector3(0.0, 1.24, -0.01), STEEL, 0.7, 0.35)


func _build_aura() -> void:
	_aura_light = OmniLight3D.new()
	_aura_light.name = "BossAura"
	_aura_light.light_color = Color("ff7a5c")
	_aura_light.light_energy = 1.6
	_aura_light.omni_range = 8.0
	_aura_light.omni_attenuation = 1.2
	_aura_light.position = Vector3(0.0, HEIGHT * 0.74, -0.65)
	add_child(_aura_light)


# ------------------------------------------------------------------ lifecycle
func park() -> void:
	state = State.GONE
	visible = false
	if _aura_light != null:
		_aura_light.visible = false
	if _saber != null:
		_saber.visible = false
	_clear_flying_crowns()
	_set_flash(false)
	set_physics_process(false)
	process_mode = Node.PROCESS_MODE_DISABLED
	global_position = Vector3(0.0, -60.0, 0.0)
	velocity = Vector3.ZERO


func spawn_at(pos: Vector3, march_target: Vector3) -> void:
	process_mode = Node.PROCESS_MODE_INHERIT
	visible = true
	if _aura_light != null:
		_aura_light.visible = true
	if _saber != null:
		_saber.visible = true
	_clear_flying_crowns()
	state = State.MARCH
	crowns = MAX_CROWNS
	age = 0.0
	hit_cool = 0.0
	machine_cool = 0.0
	pile_timer = 0.0
	snow_piled = 0.0
	reached_tree = false
	_stagger_t = 0.0
	_flash_t = 0.0
	_step_t = 0.0
	_stuck_t = 0.0
	_steer_t = 0.0
	_steer_sign = 1.0
	_phase_t = 0.0
	_jump_cool = 0.0
	collision_mask = 1 | 2
	home = pos
	target = march_target
	global_position = pos
	var d := march_target - pos
	d.y = 0.0
	if d.length() > 0.1:
		rotation.y = atan2(-d.x, -d.z)
	velocity = Vector3.ZERO
	for c in _crown_nodes:
		c.visible = true
	_set_flash(false)
	_play("run")
	_position_saber()


func is_active() -> bool:
	return state in [State.MARCH, State.BESIEGE_TREE, State.STAGGER] and crowns > 0


func is_retreating() -> bool:
	return state == State.RETREAT


## Knocks one golden crown off the Mouse King. Returns true when a hit landed.
func take_hit(from_dir: Vector3, is_machine := false) -> bool:
	if not is_active():
		return false
	if hit_cool > 0.0 or (is_machine and machine_cool > 0.0):
		return false
	hit_cool = 0.35
	if is_machine:
		machine_cool = 1.0
	var lost_idx := MAX_CROWNS - crowns
	crowns = maxi(0, crowns - 1)
	_launch_crown(lost_idx, from_dir)
	_flash_t = 0.22
	_set_flash(true)
	var push := Vector3(from_dir.x, 0.0, from_dir.z)
	if push.length() > 0.05:
		push = push.normalized()
		velocity.x = push.x * 4.5
		velocity.z = push.z * 4.5
		velocity.y = 2.6
	if crowns <= 0:
		state = State.RETREAT
		age = 0.0
		_stagger_t = 0.0
		target = home
	else:
		state = State.STAGGER
		_stagger_t = 0.42
	return true


func _launch_crown(order_idx: int, from_dir: Vector3) -> void:
	if order_idx < 0 or order_idx >= CROWN_ORDER.size():
		return
	var slot_idx: int = CROWN_ORDER[order_idx]
	var orig: Node3D = _crown_nodes[slot_idx]
	var start_xf := orig.global_transform
	orig.visible = false
	var parent := get_parent()
	if parent == null:
		return
	var flyer := _make_crown(float(CROWN_SLOTS[slot_idx]["scale"]))
	parent.add_child(flyer)
	flyer.global_transform = start_xf
	var side := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).normalized()
	var away := Vector3(from_dir.x, 0.0, from_dir.z)
	away = away.normalized() if away.length() > 0.1 else side
	var vel := (away * 3.8 + side * 1.8) + Vector3.UP * randf_range(5.2, 6.8)
	var spin := Vector3(randf_range(-9.0, 9.0), randf_range(-11.0, 11.0), randf_range(-9.0, 9.0))
	_flying_crowns.append({"node": flyer, "vel": vel, "spin": spin, "t": 0.0})
	_spark_burst(start_xf.origin, 32 if crowns > 0 else 64)


func _spark_burst(pos: Vector3, count: int) -> void:
	var parent := get_parent()
	if parent == null:
		return
	var holder := Node3D.new()
	parent.add_child(holder)
	holder.global_position = pos
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.94
	p.amount = count
	p.lifetime = 0.95
	p.mesh = _spark_mesh(0.16)
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 3.5
	p.initial_velocity_max = 8.5
	p.damping_min = 2.0
	p.damping_max = 4.0
	p.gravity = Vector3(0.0, -6.5, 0.0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.3
	var colors := Gradient.new()
	colors.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	colors.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.75])
	colors.colors = PackedColorArray(SPARK_COLORS)
	p.color_initial_ramp = colors
	var fade := Gradient.new()
	fade.set_color(0, Color.WHITE)
	fade.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = fade
	holder.add_child(p)
	p.emitting = true
	get_tree().create_timer(1.2, false).timeout.connect(holder.queue_free)


func _clear_flying_crowns() -> void:
	for fc in _flying_crowns:
		var n: Node = fc["node"]
		if is_instance_valid(n):
			n.queue_free()
	_flying_crowns.clear()


func _set_flash(on: bool) -> void:
	for mi in _body_meshes:
		if is_instance_valid(mi):
			mi.material_overlay = _flash_mat if on else null


# ------------------------------------------------------------------ frame step
func step(delta: float, fx: SnowFx = null, snow: SnowField = null) -> void:
	_step_flying_crowns(delta)
	if state == State.GONE:
		return
	age += delta
	hit_cool = maxf(0.0, hit_cool - delta)
	machine_cool = maxf(0.0, machine_cool - delta)
	_jump_cool = maxf(0.0, _jump_cool - delta)
	_steer_t = maxf(0.0, _steer_t - delta)
	if _phase_t > 0.0:
		_phase_t = maxf(0.0, _phase_t - delta)
		if _phase_t <= 0.0:
			collision_mask = 1 | 2
	if _flash_t > 0.0:
		_flash_t = maxf(0.0, _flash_t - delta)
		if _flash_t <= 0.0:
			_set_flash(false)

	var speed := 0.0
	match state:
		State.MARCH:
			speed = MARCH_SPEED
		State.RETREAT:
			speed = RETREAT_SPEED
		State.STAGGER:
			_stagger_t -= delta
			if _stagger_t <= 0.0:
				state = State.BESIEGE_TREE if reached_tree else State.MARCH
		State.BESIEGE_TREE:
			speed = 0.0

	var d := target - global_position
	d.y = 0.0
	var v := Vector3.ZERO
	if state == State.STAGGER:
		velocity.x = move_toward(velocity.x, 0.0, delta * 10.0)
		velocity.z = move_toward(velocity.z, 0.0, delta * 10.0)
	else:
		if speed > 0.0 and d.length() > 0.35:
			var move_dir := d.normalized()
			if _steer_t > 0.0 and _phase_t <= 0.0:
				move_dir = move_dir.rotated(Vector3.UP, _steer_sign * 1.12)
			v = move_dir * speed
			var yaw := atan2(-v.x, -v.z)
			rotation.y = lerp_angle(rotation.y, yaw, minf(1.0, delta * 7.0))
		elif state == State.BESIEGE_TREE and d.length() > 0.1:
			var yaw := atan2(-d.x, -d.z)
			rotation.y = lerp_angle(rotation.y, yaw, minf(1.0, delta * 5.0))
		velocity.x = v.x
		velocity.z = v.z

	if _phase_t > 0.0 and speed > 0.0 and d.length() > 0.35:
		# Unstoppable royal vault/glide over blocking benches, stalls, or fences
		var pdir := d.normalized()
		global_position.x += pdir.x * speed * delta
		global_position.z += pdir.z * speed * delta
		var ground_y := snow.depth_at(global_position.x, global_position.z) if snow != null else 0.0
		var arc := sin(clampf(_phase_t / 0.75, 0.0, 1.0) * PI) * 0.45
		global_position.y = lerpf(global_position.y, maxf(0.0, ground_y) + arc, minf(1.0, delta * 14.0))
		velocity = Vector3.ZERO
	else:
		velocity.y = 0.0 if is_on_floor() else velocity.y - GRAVITY * delta
		move_and_slide()
		if global_position.y < -1.5:
			global_position.y = 0.8
			velocity.y = 0.0
		if is_on_floor() and is_on_wall() and v.length() > 0.1 and _jump_cool <= 0.0:
			velocity.y = 3.2
			_jump_cool = 0.85

	# Keep inside the playable snow square so knockback never traps the boss behind perimeter walls
	if snow != null and snow.area.size.x > 4.0:
		var inner := snow.area.grow(-1.2)
		global_position.x = clampf(global_position.x, inner.position.x, inner.end.x)
		global_position.z = clampf(global_position.z, inner.position.y, inner.end.y)

	# 2-stage obstacle unstuck: first steer laterally around props, then phase-vault cleanly over
	var moved := Vector2(get_real_velocity().x, get_real_velocity().z).length()
	if _phase_t <= 0.0 and speed > 0.0 and d.length() > 0.5 and (is_on_wall() or moved < speed * 0.35):
		_stuck_t += delta
		if _stuck_t > 0.14 and _steer_t <= 0.0:
			var wn := get_wall_normal()
			if wn.length() > 0.1:
				var tangent := Vector3(-wn.z, 0.0, wn.x)
				_steer_sign = 1.0 if tangent.dot(d) >= 0.0 else -1.0
			else:
				_steer_sign = -_steer_sign
			_steer_t = 0.55
		if _stuck_t > 0.55:
			_stuck_t = 0.0
			_steer_t = 0.0
			_phase_t = 0.75
			collision_mask = 2
			if fx != null:
				fx.dust(global_position, 1.0)
	else:
		_stuck_t = maxf(0.0, _stuck_t - delta * 2.0)

	var moving := v.length() > 0.1 or _phase_t > 0.0
	_play("run" if moving or state == State.RETREAT else "idle")
	if _anim != null:
		_anim_acc += delta * (1.35 if state == State.RETREAT else 0.8)
		if _anim_acc >= ANIM_STEP:
			_anim.advance(_anim_acc)
			_anim_acc = 0.0

	# Crown halo bob + gentle floating shimmer cleanly above hat and ears
	if _crown_rig != null:
		var head_y := HEIGHT * 1.01
		if _skel != null and _head_bone >= 0:
			var gp := _skel.global_transform * _skel.get_bone_global_pose(_head_bone).origin
			head_y = maxf(HEIGHT * 0.96, gp.y - global_position.y + 0.56)
		_crown_rig.position.y = lerpf(_crown_rig.position.y, head_y, minf(1.0, delta * 12.0))
		for i in _crown_nodes.size():
			var c := _crown_nodes[i]
			if not c.visible:
				continue
			var slot: Dictionary = CROWN_SLOTS[i]
			var base_p: Vector3 = slot["pos"]
			var bob := sin(age * 3.4 + float(i) * 1.1) * (0.025 if i == 2 else 0.05)
			c.position = base_p + Vector3(0.0, bob, 0.0)
			if i != 2:
				c.rotation.y = sin(age * 2.2 + float(i)) * 0.18

	# Royal crimson cape billow (negative X turns -Y backward toward +Z, clear of the legs)
	if _cape_pivot != null:
		var want_billow := 0.45 if state in [State.STAGGER, State.RETREAT] else (0.18 + sin(age * 6.0) * 0.08 if moving else 0.08 + sin(age * 2.6) * 0.04)
		_cape_pivot.rotation.x = lerpf(_cape_pivot.rotation.x, -want_billow, minf(1.0, delta * 8.0))

	# Pulsing crimson aura light
	if _aura_light != null:
		var pulse := 0.85 + 0.25 * sin(age * 5.0)
		_aura_light.light_energy = (2.8 if _flash_t > 0.0 else 1.5) * pulse * (0.4 if state == State.RETREAT else 1.0)

	# Heavy snow stomps while marching
	if fx != null and moving and is_on_floor():
		_step_t += delta
		if _step_t >= 0.42:
			_step_t = 0.0
			fx.dust(global_position, 0.85)

	_position_saber()


func _step_flying_crowns(delta: float) -> void:
	for fc in _flying_crowns.duplicate():
		var n: Node3D = fc["node"]
		if not is_instance_valid(n):
			_flying_crowns.erase(fc)
			continue
		var vel: Vector3 = fc["vel"]
		vel.y -= 13.0 * delta
		fc["vel"] = vel
		n.global_position += vel * delta
		var spin: Vector3 = fc["spin"]
		n.rotation += spin * delta
		if n.global_position.y < 0.2:
			n.global_position.y = 0.2
			vel.y = absf(vel.y) * 0.35
			vel.x *= 0.65
			vel.z *= 0.65
			fc["vel"] = vel
		fc["t"] = float(fc["t"]) + delta
		if float(fc["t"]) > 2.2:
			n.queue_free()
			_flying_crowns.erase(fc)


func _position_saber() -> void:
	if _saber == null or not _saber.visible:
		return
	var hand_pos := global_position + global_basis * Vector3(0.62, HEIGHT * 0.48, -0.35)
	if _skel != null and _hand_r >= 0:
		hand_pos = _skel.global_transform * _skel.get_bone_global_pose(_hand_r).origin
	var sway := sin(age * 5.0) * 0.16 if state != State.BESIEGE_TREE else sin(age * 9.0) * 0.28
	var b := Basis(Vector3.UP, rotation.y) * Basis(Vector3.RIGHT, -0.72 + sway) * Basis(Vector3.FORWARD, -0.18)
	_saber.global_transform = Transform3D(b, hand_pos)


# ------------------------------------------------------------------ geometry helpers
static func _mat(c: Color, metal := 0.0, emit := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = 0.32 if metal > 0.4 else 0.85
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emit
	return m


static func _cyl(parent: Node3D, top: float, bottom: float, h: float, pos: Vector3, c: Color,
		segs := 8, metal := 0.0, emit := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top
	cm.bottom_radius = bottom
	cm.height = h
	cm.radial_segments = segs
	cm.rings = 1
	cm.material = _mat(c, metal, emit)
	mi.mesh = cm
	mi.position = pos
	parent.add_child(mi)
	return mi


static func _box(parent: Node3D, size: Vector3, pos: Vector3, c: Color, metal := 0.0, emit := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = _mat(c, metal, emit)
	mi.mesh = bm
	mi.position = pos
	parent.add_child(mi)
	return mi


## A golden glint of light (shaders/spark_glow.gdshader, the fireworks' sparks): the particle colour gives the hue.
static func _spark_mesh(size: float) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2.ONE * size * 2.2
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/spark_glow.gdshader")
	m.set_shader_parameter("twinkle", 0.35)
	m.set_shader_parameter("glint", 0.8)
	q.material = m
	return q
