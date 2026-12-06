class_name RemotePlayers
extends Node3D
## The other players in an online game: a blocky wooden nutcracker with the name above it, the tool or bucket
## in its hands, and its sled and machines. Driven by the state each player sends (Main.state_for_net()):
##   p: position, y: body yaw, i: item in hand ("shovel", "scraper", "bucket", ""), b: bucket look,
##   d: id of the machine it drives ("" walking), m: {machine id: [position, yaw]}, s: sled position or null,
##   z: dazed by a firework (stars spin over the head and the body sways).
## Positions are smoothed towards the latest state.

const SMOOTH := 12.0
const ANIM_BLEND := 18.0
const THROW_LEN := 0.42
const STAGGER_LEN := 0.55
const C_WOOD := Color("6f4528")

var names := {}       # id -> name
var fx: SnowFx
var _time := 0.0
var _avatars := {}    # id -> avatar state dictionary
var _snow_ball_mesh: SphereMesh


func apply(id: int, data: Dictionary) -> void:
	var a: Dictionary = _avatars.get(id, {})
	if a.is_empty():
		a = _make(id)
		_avatars[id] = a
		a["root"].global_position = data.get("p", Vector3.ZERO)
		a["last_pos"] = a["root"].global_position
	a["target"] = data.get("p", a["target"])
	a["yaw"] = float(data.get("y", a["yaw"]))
	var driving := str(data.get("d", ""))
	(a["body"] as Node3D).visible = driving == ""
	var item_id := str(data.get("i", ""))
	a["item_id"] = item_id
	var item := item_id + "|" + str(data.get("b", ""))
	if item != a["item"]:
		a["item"] = item
		_hold(a, item_id, str(data.get("b", "")))
	var was_dazed: bool = a["dazed"]
	var now_dazed := bool(data.get("z", false))
	var was_kd: bool = a["knocked"]
	var now_kd := bool(data.get("k", false))
	var prev_charge: float = a["charge"]
	var now_charge := clampf(float(data.get("c", 0.0)), 0.0, 1.0)
	a["dazed"] = now_dazed
	a["knocked"] = now_kd
	a["charge"] = now_charge
	if now_dazed and not was_dazed:
		trigger_stagger(id, 0.85)
	if now_kd and not was_kd:
		a["kd_age"] = 0.0
		a["kd_dir"] = float(a["stagger_dir"])
		if fx != null:
			fx.burst((a["root"] as Node3D).global_position + Vector3.UP * 0.35, Vector3.UP, 20)
	elif not now_kd and was_kd:
		a["stand_t"] = 0.45
	if prev_charge > 0.08 and now_charge <= 0.01 and (now_dazed or now_kd):
		var cb := a["charge_ball"] as Node3D
		if fx != null and cb != null:
			fx.burst(cb.global_position, Vector3.UP * 0.8, 22)
	a["sprinting"] = bool(data.get("r", false))
	_sync_sled(a, data.get("s"))
	_sync_machines(a, data.get("m", {}))


## Plays a forward throw lunge on another player's nutcracker (snowball or firework).
func trigger_throw(id: int, _vel := Vector3.ZERO) -> void:
	var a: Dictionary = _avatars.get(id, {})
	if a.is_empty():
		return
	a["throw_t"] = THROW_LEN


## Plays a crisp impact stagger kick on another player's nutcracker.
func trigger_stagger(id: int, strength := 1.0, push_dir := Vector3.ZERO) -> void:
	var a: Dictionary = _avatars.get(id, {})
	if a.is_empty():
		return
	a["stagger_t"] = STAGGER_LEN
	a["stagger_amp"] = maxf(float(a["stagger_amp"]), clampf(strength, 0.25, 1.2))
	var flat := Vector3(push_dir.x, 0.0, push_dir.z)
	if flat.length() > 0.05:
		var yaw := (a["root"] as Node3D).rotation.y
		var right := Vector3(cos(yaw), 0.0, -sin(yaw))
		a["stagger_dir"] = -1.0 if flat.dot(right) < 0.0 else 1.0
	else:
		a["stagger_dir"] = -float(a["stagger_dir"])


func remove(id: int) -> void:
	var a: Dictionary = _avatars.get(id, {})
	if a.is_empty():
		return
	(a["root"] as Node).queue_free()
	if a["sled"] != null:
		(a["sled"] as Node).queue_free()
	for m in a["machines"].values():
		(m["node"] as Node).queue_free()
	_avatars.erase(id)


func count() -> int:
	return _avatars.size()


func ids() -> Array:
	return _avatars.keys()


func position_of(id: int) -> Vector3:
	return (_avatars[id]["root"] as Node3D).global_position if _avatars.has(id) else Vector3.INF


func _process(delta: float) -> void:
	var k := 1.0 - exp(-SMOOTH * delta)
	var ak := 1.0 - exp(-ANIM_BLEND * delta)
	var sk := 1.0 - exp(-10.0 * delta)
	_time += delta
	for a in _avatars.values():
		var root := a["root"] as Node3D
		root.global_position = root.global_position.lerp(a["target"], k)
		root.rotation.y = lerp_angle(root.rotation.y, a["yaw"], k)
		var dp: Vector3 = root.global_position - (a["last_pos"] as Vector3)
		a["last_pos"] = root.global_position
		var vel_xz := Vector3(dp.x, 0.0, dp.z) / maxf(delta, 0.0001)
		if dp.length() > 3.5:
			vel_xz = Vector3.ZERO
		var inst_speed := vel_xz.length()
		var fwd := Vector3(-sin(root.rotation.y), 0.0, -cos(root.rotation.y))
		a["speed"] = lerpf(float(a["speed"]), inst_speed, sk)
		a["fwd_speed"] = lerpf(float(a["fwd_speed"]), vel_xz.dot(fwd), sk)
		if float(a["throw_t"]) > 0.0:
			a["throw_t"] = maxf(0.0, float(a["throw_t"]) - delta)
		if float(a["stagger_t"]) > 0.0:
			a["stagger_t"] = maxf(0.0, float(a["stagger_t"]) - delta)
			if float(a["stagger_t"]) <= 0.0:
				a["stagger_amp"] = 0.0
		_animate_avatar(a, delta, ak)
		if a["sled"] != null:
			var s := a["sled"] as Node3D
			s.global_position = s.global_position.lerp(a["sled_target"], k)
			var d: Vector3 = a["target"] - s.global_position
			if Vector2(d.x, d.z).length() > 0.2:
				s.rotation.y = lerp_angle(s.rotation.y, atan2(d.x, d.z), k)
		for m in a["machines"].values():
			var n := m["node"] as Node3D
			n.global_position = n.global_position.lerp(m["pos"], k)
			n.rotation.y = lerp_angle(n.rotation.y, m["yaw"], k)


func _animate_avatar(a: Dictionary, delta: float, ak: float) -> void:
	var body := a["body"] as Node3D
	var stars := a["stars"] as Node3D
	var charge_ball := a["charge_ball"] as Node3D
	var is_dazed: bool = a["dazed"]
	var is_knocked: bool = a["knocked"]
	var charge: float = a["charge"]
	stars.visible = (is_dazed or is_knocked) and body.visible
	if not body.visible:
		charge_ball.visible = false
		return

	var leg_l := a["leg_l"] as Node3D
	var leg_r := a["leg_r"] as Node3D
	var upper := a["upper"] as Node3D
	var arm_l := a["arm_l"] as Node3D
	var arm_r := a["arm_r"] as Node3D
	var head := a["head"] as Node3D
	var hand := a["hand"] as Node3D
	var wind_key := a["wind_key"] as Node3D

	if float(a["stand_t"]) > 0.0:
		a["stand_t"] = maxf(0.0, float(a["stand_t"]) - delta)

	var speed: float = a["speed"]
	var t := _time + float(a["idle_seed"])
	var walk_k := clampf(speed / Player.SPEED, 0.0, 1.0)
	var run_k := clampf((speed - 4.4) / 2.2, 0.0, 1.0)
	if bool(a["sprinting"]) and speed > 2.2:
		run_k = maxf(run_k, clampf(speed / 5.0, 0.0, 1.0))

	if not is_dazed and not is_knocked and speed > 0.2:
		var stride_dir := -1.0 if float(a["fwd_speed"]) < -0.4 else 1.0
		var cadence := lerpf(2.35, 2.75, run_k)
		a["stride"] = float(a["stride"]) + delta * speed * cadence * stride_dir

	var phase: float = a["stride"]
	var s := sin(phase)
	var idle_k := 1.0 - walk_k

	# Base locomotion pose: rhythmic wooden-soldier stride, bounce, and forward sprint lean.
	var body_y := absf(s) * lerpf(0.08, 0.135, run_k) * walk_k + sin(t * 2.1) * 0.012 * idle_k
	var body_rot := Vector3.ZERO
	var leg_amp := lerpf(0.62, 0.96, run_k) * walk_k
	var leg_l_rot := Vector3(s * leg_amp, 0.0, -0.05 * walk_k)
	var leg_r_rot := Vector3(-s * leg_amp, 0.0, 0.05 * walk_k)
	var upper_rot := Vector3(
		-lerpf(0.07, 0.26, run_k) * walk_k,
		-s * lerpf(0.11, 0.20, run_k) * walk_k,
		s * lerpf(0.055, 0.095, run_k) * walk_k)
	var head_rot := Vector3(
		-upper_rot.x * 0.55 + cos(phase * 2.0) * 0.04 * walk_k,
		-upper_rot.y * 0.4 + sin(t * 0.9) * 0.11 * idle_k,
		-upper_rot.z * 0.35)

	var arm_amp := lerpf(0.68, 1.08, run_k) * walk_k
	var arm_l_rot := Vector3(-s * arm_amp + sin(t * 2.1) * 0.04 * idle_k, 0.0, -0.11 - 0.11 * run_k * walk_k)
	var arm_r_rot := Vector3(s * arm_amp - sin(t * 2.1) * 0.04 * idle_k, 0.0, 0.11 + 0.11 * run_k * walk_k)
	var item_id: String = a["item_id"]
	if item_id == "bucket":
		arm_r_rot = Vector3(0.48 + s * arm_amp * 0.34, 0.0, 0.12)
	elif item_id == "shovel" or item_id == "scraper":
		arm_r_rot = Vector3(0.32 + s * arm_amp * 0.78, 0.0, 0.09 + 0.09 * run_k * walk_k)

	# Packing a giant snowball: both arms cup forward around the swelling snow sphere.
	if not is_dazed and not is_knocked and charge > 0.04:
		var pat := sin(t * 14.0) * 0.06
		charge_ball.visible = true
		charge_ball.position = Vector3(0.0, 0.24, -0.40 - 0.14 * charge)
		charge_ball.scale = Vector3.ONE * lerpf(0.85, 2.85, charge) * (1.0 + pat)
		arm_l_rot = Vector3(0.92 + pat * 2.0, 0.0, 0.28 - 0.12 * charge)
		arm_r_rot = Vector3(0.92 - pat * 2.0, 0.0, -0.28 + 0.12 * charge)
		upper_rot.x -= 0.12 * charge
	else:
		charge_ball.visible = false

	# Throw lunge: snappy wind-up, forward whip, and smooth follow-through.
	var throw_t: float = a["throw_t"]
	if throw_t > 0.0 and not is_knocked:
		var u := 1.0 - clampf(throw_t / THROW_LEN, 0.0, 1.0)
		var arm_add := 0.0
		var torso_pitch := 0.0
		var torso_yaw := 0.0
		var left_add := 0.0
		if u < 0.26:
			var w := sin((u / 0.26) * PI * 0.5)
			arm_add = -0.82 * w
			torso_pitch = 0.14 * w
			torso_yaw = -0.30 * w
			left_add = 0.42 * w
		elif u < 0.62:
			var f := smoothstep(0.26, 0.56, u)
			arm_add = lerpf(-0.82, 1.38, f)
			torso_pitch = lerpf(0.14, -0.34, f)
			torso_yaw = lerpf(-0.30, 0.38, f)
			left_add = lerpf(0.42, -0.58, f)
			body_y += sin(f * PI) * 0.11
		else:
			var r := 1.0 - smoothstep(0.62, 1.0, u)
			arm_add = 1.38 * r
			torso_pitch = -0.34 * r
			torso_yaw = 0.38 * r
			left_add = -0.58 * r
		arm_r_rot.x += arm_add
		arm_r_rot.z += 0.18 * (1.0 - absf(u * 2.0 - 1.0))
		arm_l_rot.x += left_add
		upper_rot.x += torso_pitch
		upper_rot.y += torso_yaw
		head_rot.x -= torso_pitch * 0.45

	# Sustained dizzy wobble when hit/dazed (standing).
	if is_dazed and not is_knocked:
		stars.rotation.y += delta * 6.5
		stars.position = Vector3(-sin(t * 6.8) * 0.14, 1.80 + sin(t * 5.0) * 0.07, 0.0)
		body_y = absf(sin(t * 6.8)) * 0.05
		body_rot = Vector3(cos(t * 4.5) * 0.18, 0.0, sin(t * 6.8) * 0.28 + cos(t * 3.1) * 0.08)
		upper_rot = Vector3(cos(t * 4.5 - 0.4) * 0.15, sin(t * 3.8) * 0.24, sin(t * 6.8 - 0.55) * 0.20)
		head_rot = Vector3(sin(t * 5.2) * 0.22, cos(t * 4.1) * 0.22, sin(t * 6.8 - 1.1) * 0.28)
		arm_l_rot = Vector3(0.38 + cos(t * 6.4) * 0.48, 0.0, -0.74 + sin(t * 8.2) * 0.34)
		arm_r_rot = Vector3(0.38 + sin(t * 6.1) * 0.48, 0.0, 0.74 + cos(t * 7.8) * 0.34)
		leg_l_rot = Vector3(sin(t * 6.8) * 0.26, 0.0, -0.10)
		leg_r_rot = Vector3(-sin(t * 6.8) * 0.26, 0.0, 0.10)

	# Full snow knockdown: nutcracker topples onto its side/back in the snow with stars circling above.
	if is_knocked:
		a["kd_age"] = float(a["kd_age"]) + delta
		var kd_age: float = a["kd_age"]
		var fall := ease(clampf(kd_age / 0.24, 0.0, 1.0), 1.8)
		var kd_dir: float = a["kd_dir"]
		var bounce := sin(((kd_age - 0.20) / 0.22) * PI) * 0.08 if (kd_age > 0.20 and kd_age < 0.42) else 0.0
		body_y = lerpf(0.0, 0.24, fall) + bounce
		body_rot = Vector3(deg_to_rad(30.0) * fall, 0.0, kd_dir * deg_to_rad(78.0) * fall)
		upper_rot = Vector3(deg_to_rad(14.0) * fall, sin(t * 4.0) * 0.12 * fall, kd_dir * 0.14 * fall)
		head_rot = Vector3(deg_to_rad(18.0) * fall, sin(t * 5.2) * 0.22 * fall, -kd_dir * 0.24 * fall)
		leg_l_rot = Vector3(0.36 * fall, 0.0, -0.22 * fall)
		leg_r_rot = Vector3(-0.24 * fall, 0.0, 0.26 * fall)
		arm_l_rot = Vector3(0.55 * fall + sin(t * 5.0) * 0.14, 0.0, -0.95 * fall)
		arm_r_rot = Vector3(0.45 * fall + cos(t * 5.0) * 0.14, 0.0, 0.85 * fall)
		stars.rotation.y += delta * 6.5
		stars.position = Vector3(-kd_dir * 0.92 * fall, lerpf(1.80, 0.84, fall) + sin(t * 5.0) * 0.05, 0.28 * fall)

	# Crisp impact stagger kick (snowball hit, firework blast, or earmuff flinch).
	var stagger_t: float = a["stagger_t"]
	if stagger_t > 0.0 and not is_knocked:
		var su := clampf(stagger_t / STAGGER_LEN, 0.0, 1.0)
		var kick := (sin(su * PI) * 0.65 + su * su * 0.55) * float(a["stagger_amp"])
		var sdir: float = a["stagger_dir"]
		body_rot.x += kick * 0.24
		body_rot.z += kick * 0.28 * sdir
		upper_rot.x += kick * 0.24
		head_rot.x += kick * 0.26
		arm_l_rot.x += kick * 0.72
		arm_l_rot.z -= kick * 0.62
		arm_r_rot.x += kick * 0.82
		arm_r_rot.z += kick * 0.62

	var body_k := (1.0 - exp(-7.5 * delta)) if float(a["stand_t"]) > 0.0 else ak
	body.position.y = lerpf(body.position.y, body_y, body_k)
	body.rotation = body.rotation.lerp(body_rot, body_k)
	leg_l.rotation = leg_l.rotation.lerp(leg_l_rot, ak)
	leg_r.rotation = leg_r.rotation.lerp(leg_r_rot, ak)
	upper.rotation = upper.rotation.lerp(upper_rot, ak)
	arm_l.rotation = arm_l.rotation.lerp(arm_l_rot, ak)
	arm_r.rotation = arm_r.rotation.lerp(arm_r_rot, ak)
	head.rotation = head.rotation.lerp(head_rot, ak)
	# Keep a carried bucket hanging mostly level instead of tipping with the arm.
	var bucket_counter := -arm_r.rotation.x * 0.68 if item_id == "bucket" else 0.0
	hand.rotation.x = lerpf(hand.rotation.x, bucket_counter, ak)
	# Spin the clockwork wind-up key faster when running, backwards when dazed/knocked down.
	if is_dazed or is_knocked:
		wind_key.rotation.z -= delta * 9.0
	else:
		wind_key.rotation.z += delta * (0.9 + speed * 1.45 + run_k * 3.0)


# ------------------------------------------------------------------ building
func _make(id: int) -> Dictionary:
	var root := Node3D.new()
	root.name = "Remote%d" % id
	add_child(root)
	var body := Node3D.new()
	root.add_child(body)
	var toy := NutcrackerToy.build()
	body.add_child(toy)
	var leg_l := toy.get_node("LegL") as Node3D
	var leg_r := toy.get_node("LegR") as Node3D
	var upper := toy.get_node("Upper") as Node3D
	var arm_l := upper.get_node("ArmL") as Node3D
	var arm_r := upper.get_node("ArmR") as Node3D
	var head := upper.get_node("Head") as Node3D
	var wind_key := upper.get_node("WindKey") as Node3D
	var hand := Node3D.new()
	hand.position = Vector3(0.02, -0.42, -0.16)
	arm_r.add_child(hand)
	if _snow_ball_mesh == null:
		_snow_ball_mesh = SphereMesh.new()
		_snow_ball_mesh.radius = 0.11
		_snow_ball_mesh.height = 0.22
		_snow_ball_mesh.radial_segments = 8
		_snow_ball_mesh.rings = 4
		var smat := StandardMaterial3D.new()
		smat.albedo_color = Color("e8f2ff")
		smat.roughness = 0.96
		_snow_ball_mesh.material = smat
	var charge_ball := MeshInstance3D.new()
	charge_ball.name = "ChargeBall"
	charge_ball.mesh = _snow_ball_mesh
	charge_ball.position = Vector3(0.0, 0.24, -0.44)
	charge_ball.visible = false
	upper.add_child(charge_ball)
	var label := Label3D.new()
	var pname: String = names.get(id, "Nutcracker")
	label.text = tr(pname) if pname == "Nutcracker" else pname
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = false
	label.fixed_size = false
	label.pixel_size = 0.006
	label.font = UiStyle.display()
	label.font_size = 40
	label.outline_size = 8
	label.modulate = Color("f3e7d3")
	label.outline_modulate = Color(0.06, 0.04, 0.08)
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	label.position = Vector3(0, 2.2, 0)
	root.add_child(label)
	# Dazed by a firework: brass stars circling over the shako.
	var stars := Node3D.new()
	stars.position = Vector3(0, 1.80, 0)
	stars.visible = false
	root.add_child(stars)
	var star_mesh := _star_mesh()
	for i in 4:
		var s := MeshInstance3D.new()
		s.mesh = star_mesh
		var ang := TAU * float(i) / 4.0
		s.position = Vector3(cos(ang) * 0.42, 0.06 * float(i % 2), sin(ang) * 0.42)
		stars.add_child(s)
	return {"root": root, "body": body, "toy": toy, "leg_l": leg_l, "leg_r": leg_r, "upper": upper,
		"arm_l": arm_l, "arm_r": arm_r, "head": head, "wind_key": wind_key, "hand": hand, "charge_ball": charge_ball,
		"item": "", "item_id": "", "label": label, "target": Vector3.ZERO, "last_pos": Vector3.ZERO,
		"yaw": 0.0, "speed": 0.0, "fwd_speed": 0.0, "stride": 0.0, "sprinting": false,
		"idle_seed": float(id % 17) * 1.13, "throw_t": 0.0, "stagger_t": 0.0, "stagger_amp": 0.0,
		"stagger_dir": 1.0, "knocked": false, "kd_age": 0.0, "kd_dir": 1.0, "stand_t": 0.0, "charge": 0.0,
		"sled": null, "sled_target": Vector3.ZERO, "machines": {}, "stars": stars, "dazed": false}


func _hold(a: Dictionary, item: String, look: String) -> void:
	var hand := a["hand"] as Node3D
	for c in hand.get_children():
		c.queue_free()
	var n: Node3D = null
	match item:
		"shovel", "scraper":
			var path := "res://assets/models/%s.glb" % item
			if ResourceLoader.exists(path):
				n = (load(path) as PackedScene).instantiate() as Node3D
				n.rotation_degrees = Vector3(-35, 0, 0)
				n.position = Vector3(0, 0.1, -0.1)
		"bucket":
			n = Art.bucket(look)
			n.scale = Vector3.ONE * 0.8
	if n != null:
		hand.add_child(n)


func _sync_sled(a: Dictionary, pos) -> void:
	if pos == null:
		if a["sled"] != null:
			(a["sled"] as Node).queue_free()
			a["sled"] = null
		return
	if a["sled"] == null:
		var s := Art.sled()
		add_child(s)
		s.global_position = pos
		a["sled"] = s
	a["sled_target"] = pos


func _sync_machines(a: Dictionary, ms: Dictionary) -> void:
	var have: Dictionary = a["machines"]
	for id in have.keys():
		if not ms.has(id):
			(have[id]["node"] as Node).queue_free()
			have.erase(id)
	for id in ms:
		if not Catalog.is_machine(str(id)):
			continue
		var v: Array = ms[id]
		if not have.has(id):
			var n := Art.machine(str(id))
			add_child(n)
			n.global_position = v[0]
			n.rotation.y = float(v[1])
			have[id] = {"node": n}
		have[id]["pos"] = v[0]
		have[id]["yaw"] = float(v[1])


## A flat four-pointed brass star that always faces the camera (the dazed stars).
static func _star_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var pts: Array[Vector3] = []
	for k in 8:
		var a := TAU * float(k) / 8.0 + PI * 0.5
		var r := 0.13 if k % 2 == 0 else 0.045
		pts.append(Vector3(cos(a) * r, sin(a) * r, 0.0))
	for k in 8:
		verts.append(Vector3.ZERO)
		verts.append(pts[(k + 1) % 8])
		verts.append(pts[k])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color("f2c14e")
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED   # always face the camera
	mesh.surface_set_material(0, m)
	return mesh
