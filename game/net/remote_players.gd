class_name RemotePlayers
extends Node3D
## The other players in an online game: the hero Nutcracker model (res://assets/models/nutcracker.glb) with its
## Mixamo Skeleton3D animated procedurally around rest poses, the name above it, held tools/buckets attached to
## mixamorig_RightHand, and its sled and machines. Driven by Main.state_for_net():
##   p: position, y: body yaw, i: item in hand ("shovel", "scraper", "bucket", ""), b: bucket look,
##   d: id of the machine it drives ("" walking), m: {machine id: [position, yaw]}, s: sled position or null,
##   z: dazed by a firework or stunned, r: sprinting, k: knocked down, c: snowball charge (0..1),
##   g: dig sequence counter, t: throw sequence counter.
## Positions are smoothed towards the latest state.

const NUTCRACKER_SCENE := "res://assets/models/nutcracker.glb"
const TARGET_HEIGHT := 1.78
const SMOOTH := 12.0
const ANIM_BLEND := 20.0
const DIG_LEN := 0.56
const THROW_LEN := 0.46
const STAGGER_LEN := 0.55

## Parent-before-child Mixamo bones posed every frame from their immutable rest transforms.
const BONE_ORDER := [
	"Hips",
	"Spine", "Spine1", "Spine2", "Neck", "Head",
	"LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand",
	"RightShoulder", "RightArm", "RightForeArm", "RightHand",
	"LeftUpLeg", "LeftLeg", "LeftFoot",
	"RightUpLeg", "RightLeg", "RightFoot",
]

const BONE_PARENT := {
	"Hips": "",
	"Spine": "Hips",
	"Spine1": "Spine",
	"Spine2": "Spine1",
	"Neck": "Spine2",
	"Head": "Neck",
	"LeftShoulder": "Spine2",
	"LeftArm": "LeftShoulder",
	"LeftForeArm": "LeftArm",
	"LeftHand": "LeftForeArm",
	"RightShoulder": "Spine2",
	"RightArm": "RightShoulder",
	"RightForeArm": "RightArm",
	"RightHand": "RightForeArm",
	"LeftUpLeg": "Hips",
	"LeftLeg": "LeftUpLeg",
	"LeftFoot": "LeftLeg",
	"RightUpLeg": "Hips",
	"RightLeg": "RightUpLeg",
	"RightFoot": "RightLeg",
}

## Skeleton-space basis aligning a right-hand socket so that when the arm hangs down 90 deg from T-pose,
## socket +X is right, +Y is up along the forearm, and -Z is forward (avatar space).
const HAND_ARM_ALIGN := Basis(Vector3(0.0, 1.0, 0.0), Vector3(0.0, 0.0, -1.0), Vector3(-1.0, 0.0, 0.0))

var names := {}       # id -> name
var fx: SnowFx
var _time := 0.0
var _avatars := {}    # id -> avatar state dictionary
var _snow_ball_mesh: SphereMesh
var _nutcracker_scene: PackedScene


func apply(id: int, data: Dictionary) -> void:
	var a: Dictionary = _avatars.get(id, {})
	var is_new := a.is_empty()
	if is_new:
		a = _make(id)
		_avatars[id] = a
		a["root"].global_position = data.get("p", Vector3.ZERO)
		a["last_pos"] = a["root"].global_position
		a["dig_seq"] = int(data.get("g", 0))
		a["throw_seq"] = int(data.get("t", 0))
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
	if not is_new:
		var dig_seq := int(data.get("g", a["dig_seq"]))
		if dig_seq != int(a["dig_seq"]):
			a["dig_seq"] = dig_seq
			trigger_dig(id)
		var throw_seq := int(data.get("t", a["throw_seq"]))
		if throw_seq != int(a["throw_seq"]):
			a["throw_seq"] = throw_seq
			if float(a["throw_t"]) < THROW_LEN * 0.5:
				trigger_throw(id)
	if now_dazed and not was_dazed:
		trigger_stagger(id, 0.85)
	if now_kd and not was_kd:
		a["kd_age"] = 0.0
		a["kd_dir"] = float(a["stagger_dir"])
		if fx != null:
			fx.burst((a["root"] as Node3D).global_position + Vector3.UP * 0.35, Vector3.UP, 20)
	elif not now_kd and was_kd:
		a["stand_t"] = 0.52
	if prev_charge > 0.08 and now_charge <= 0.01 and (now_dazed or now_kd):
		var cb := a["charge_ball"] as Node3D
		if fx != null and cb != null:
			fx.burst(cb.global_position, Vector3.UP * 0.8, 22)
	a["sprinting"] = bool(data.get("r", false))
	_sync_sled(a, data.get("s"))
	_sync_machines(a, data.get("m", {}))


## Plays an energetic shovel/scraper dig jab, scoop, and toss on another player's nutcracker.
func trigger_dig(id: int) -> void:
	var a: Dictionary = _avatars.get(id, {})
	if a.is_empty():
		return
	a["dig_t"] = DIG_LEN


## Plays a big overhand throw wind-up, forward whip, and follow-through (snowball or firework).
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
		if float(a["dig_t"]) > 0.0:
			a["dig_t"] = maxf(0.0, float(a["dig_t"]) - delta)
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


# ------------------------------------------------------------------ procedural Mixamo skeletal animation
func _animate_avatar(a: Dictionary, delta: float, ak: float) -> void:
	var root := a["root"] as Node3D
	var body := a["body"] as Node3D
	var stars := a["stars"] as Node3D
	var charge_ball := a["charge_ball"] as Node3D
	var hand_items := a["hand_items"] as Node3D
	var is_dazed: bool = a["dazed"]
	var is_knocked: bool = a["knocked"]
	var charge: float = a["charge"]
	stars.visible = (is_dazed or is_knocked) and body.visible
	if not body.visible:
		charge_ball.visible = false
		return

	if float(a["stand_t"]) > 0.0:
		a["stand_t"] = maxf(0.0, float(a["stand_t"]) - delta)

	var speed: float = a["speed"]
	var t := _time + float(a["idle_seed"])
	var walk_k := clampf(speed / Player.SPEED, 0.0, 1.0)
	var run_k := clampf((speed - 4.4) / 2.2, 0.0, 1.0)
	if bool(a["sprinting"]) and speed > 2.2:
		run_k = maxf(run_k, clampf(speed / 5.0, 0.0, 1.0))

	if not is_dazed and not is_knocked and speed > 0.15:
		var stride_dir := -1.0 if float(a["fwd_speed"]) < -0.4 else 1.0
		var cadence := lerpf(2.35, 2.85, run_k)
		a["stride"] = float(a["stride"]) + delta * speed * cadence * stride_dir

	var phase: float = a["stride"]
	var s := sin(phase)
	var c := cos(phase)
	var idle_k := 1.0 - walk_k
	var item_id: String = a["item_id"]

	# Whole-body root offset/tilt (used for dazed sway, impact stagger, and snow knockdown).
	var body_y := 0.0
	var body_rot := Vector3.ZERO

	# Skeleton-space pose parameters (degrees, hips_dy in skeleton units ~0.56 world metres/unit).
	var hips_dy := absf(s) * lerpf(0.030, 0.056, run_k) * walk_k + sin(t * 2.1) * 0.005 * idle_k
	var hips_fwd := lerpf(2.0, 6.0, run_k) * walk_k
	var hips_yaw := s * lerpf(6.0, 11.0, run_k) * walk_k
	var hips_side := s * lerpf(2.5, 5.0, run_k) * walk_k

	var spine_fwd := lerpf(6.0, 17.0, run_k) * walk_k + (1.5 + sin(t * 2.1) * 2.2) * idle_k
	var spine_yaw := -s * lerpf(6.0, 12.0, run_k) * walk_k
	var spine_side := -s * lerpf(2.0, 4.5, run_k) * walk_k

	var spine2_fwd := lerpf(4.0, 11.0, run_k) * walk_k + sin(t * 2.1) * 1.6 * idle_k
	var spine2_yaw := -s * lerpf(7.0, 14.0, run_k) * walk_k
	var spine2_side := -s * lerpf(2.0, 4.0, run_k) * walk_k

	var head_nod := -(spine_fwd + spine2_fwd) * 0.58 + cos(phase * 2.0) * 3.0 * walk_k + sin(t * 1.4) * 3.0 * idle_k
	var head_yaw := -(spine_yaw + spine2_yaw) * 0.52 + sin(t * 0.85) * 11.0 * idle_k
	var head_side := -(spine_side + spine2_side) * 0.4 + sin(t * 0.65) * 2.5 * idle_k

	# Legs: clear forward/back thigh swing + anatomical backward knee flexion + ankle compensation.
	var leg_amp := lerpf(34.0, 56.0, run_k) * walk_k
	var l_hip_fwd := s * leg_amp
	var r_hip_fwd := -s * leg_amp
	var l_hip_out := -3.0 * walk_k
	var r_hip_out := 3.0 * walk_k
	var l_knee := -(lerpf(10.0, 20.0, run_k) + maxf(0.0, -s * 0.55 + c * 0.85) * lerpf(36.0, 62.0, run_k)) * walk_k
	var r_knee := -(lerpf(10.0, 20.0, run_k) + maxf(0.0, s * 0.55 - c * 0.85) * lerpf(36.0, 62.0, run_k)) * walk_k
	var l_foot := -l_knee * 0.32 - l_hip_fwd * 0.18
	var r_foot := -r_knee * 0.32 - r_hip_fwd * 0.18

	# Arms: lowered cleanly from T-pose (76 deg clears the wooden coat) with bent elbows & counter-swing.
	var arm_amp := lerpf(36.0, 62.0, run_k) * walk_k
	var breath_arm := sin(t * 2.1) * 3.0 * idle_k
	var l_down := lerpf(75.0, 64.0, run_k * walk_k) - breath_arm * 0.5
	var l_fwd := -s * arm_amp + 4.0 + breath_arm
	var l_in := lerpf(2.0, 10.0, run_k * walk_k)
	var l_bend := lerpf(16.0, 54.0, walk_k * (0.45 + 0.55 * run_k)) + maxf(0.0, -s) * lerpf(16.0, 32.0, run_k) * walk_k
	var l_fore_in := lerpf(4.0, 14.0, run_k * walk_k)

	var r_down := lerpf(75.0, 64.0, run_k * walk_k) - breath_arm * 0.5
	var r_fwd := s * arm_amp + 4.0 - breath_arm
	var r_in := lerpf(2.0, 10.0, run_k * walk_k)
	var r_bend := lerpf(16.0, 54.0, walk_k * (0.45 + 0.55 * run_k)) + maxf(0.0, s) * lerpf(16.0, 32.0, run_k) * walk_k
	var r_fore_in := lerpf(4.0, 14.0, run_k * walk_k)

	if item_id == "bucket":
		# Carrying a snow bucket cleanly beside/in front of the right hip, left arm balancing.
		r_down = 64.0
		r_fwd = 22.0 + s * arm_amp * 0.25
		r_in = -10.0
		r_bend = 24.0 + run_k * 10.0 * walk_k
		r_fore_in = 0.0
		l_down = 68.0 - 6.0 * walk_k
	elif item_id == "shovel" or item_id == "scraper":
		# Holding shovel/scraper forward at a jaunty ready angle while walking or standing.
		r_down = lerpf(68.0, 62.0, run_k * walk_k)
		r_fwd = 28.0 + s * arm_amp * 0.55
		r_in = 8.0
		r_bend = 34.0 + lerpf(8.0, 22.0, run_k) * walk_k + maxf(0.0, s) * 12.0 * walk_k
		r_fore_in = 10.0

	# --- Digging animation ('g' increment): windup -> dramatic downward jab -> energetic scoop & toss! ---
	var dig_t: float = a["dig_t"]
	if dig_t > 0.0 and not is_dazed and not is_knocked and charge <= 0.04:
		var u := 1.0 - clampf(dig_t / DIG_LEN, 0.0, 1.0)
		var dig_w := 1.0
		var d_spine_f := 0.0
		var d_spine_y := 0.0
		var d_hip_dy := 0.0
		var d_knee := 0.0
		var dr_down := 68.0
		var dr_fwd := 28.0
		var dr_in := 12.0
		var dr_bend := 34.0
		var dr_fore_in := 12.0
		var dl_down := 68.0
		var dl_fwd := 26.0
		var dl_in := 24.0
		var dl_bend := 36.0
		var dl_fore_in := 22.0
		if u < 0.24:
			# Wind-up: raise shovel high & twist right to load the jab.
			var w := smoothstep(0.0, 0.24, u)
			dig_w = w
			d_spine_f = -12.0
			d_spine_y = -24.0
			d_hip_dy = 0.015
			dr_down = 48.0
			dr_fwd = 72.0
			dr_in = 14.0
			dr_bend = 78.0
			dr_fore_in = 18.0
			dl_down = 58.0
			dl_fwd = 54.0
			dl_in = 34.0
			dl_bend = 62.0
			dl_fore_in = 28.0
		elif u < 0.48:
			# Downward jab into the snow: bend torso forward, dip knees, thrust both arms straight down!
			var f := smoothstep(0.24, 0.46, u)
			d_spine_f = lerpf(-12.0, 38.0, f)
			d_spine_y = lerpf(-24.0, 12.0, f)
			d_hip_dy = lerpf(0.015, -0.055, f)
			d_knee = lerpf(0.0, -18.0, f)
			dr_down = lerpf(48.0, 76.0, f)
			dr_fwd = lerpf(72.0, 26.0, f)
			dr_in = lerpf(14.0, 22.0, f)
			dr_bend = lerpf(78.0, 14.0, f)
			dr_fore_in = lerpf(18.0, 12.0, f)
			dl_down = lerpf(58.0, 74.0, f)
			dl_fwd = lerpf(54.0, 22.0, f)
			dl_in = lerpf(34.0, 42.0, f)
			dl_bend = lerpf(62.0, 22.0, f)
			dl_fore_in = lerpf(28.0, 26.0, f)
		elif u < 0.78:
			# Scoop & toss: heave the shovel up and across to fling snow off the blade!
			var s_u := smoothstep(0.48, 0.74, u)
			d_spine_f = lerpf(38.0, -8.0, s_u)
			d_spine_y = lerpf(12.0, 28.0, s_u)
			d_hip_dy = lerpf(-0.055, 0.025, s_u)
			d_knee = lerpf(-18.0, 0.0, s_u)
			dr_down = lerpf(76.0, 36.0, s_u)
			dr_fwd = lerpf(26.0, 108.0, s_u)
			dr_in = lerpf(22.0, 26.0, s_u)
			dr_bend = lerpf(14.0, 64.0, s_u)
			dr_fore_in = lerpf(12.0, 24.0, s_u)
			dl_down = lerpf(74.0, 46.0, s_u)
			dl_fwd = lerpf(22.0, 82.0, s_u)
			dl_in = lerpf(42.0, 28.0, s_u)
			dl_bend = lerpf(22.0, 56.0, s_u)
			dl_fore_in = lerpf(26.0, 20.0, s_u)
		else:
			# Smooth return to ready pose.
			var r_u := 1.0 - smoothstep(0.78, 1.0, u)
			dig_w = r_u
			d_spine_f = -8.0
			d_spine_y = 28.0
			d_hip_dy = 0.025
			dr_down = 36.0
			dr_fwd = 108.0
			dr_in = 26.0
			dr_bend = 64.0
			dr_fore_in = 24.0
			dl_down = 46.0
			dl_fwd = 82.0
			dl_in = 28.0
			dl_bend = 56.0
			dl_fore_in = 20.0
		spine_fwd += d_spine_f * 0.55 * dig_w
		spine2_fwd += d_spine_f * 0.45 * dig_w
		spine_yaw += d_spine_y * 0.4 * dig_w
		spine2_yaw += d_spine_y * 0.6 * dig_w
		head_nod += d_spine_f * 0.25 * dig_w
		hips_dy += d_hip_dy * dig_w
		l_knee += d_knee * dig_w
		r_knee += d_knee * dig_w
		r_down = lerpf(r_down, dr_down, dig_w)
		r_fwd = lerpf(r_fwd, dr_fwd, dig_w)
		r_in = lerpf(r_in, dr_in, dig_w)
		r_bend = lerpf(r_bend, dr_bend, dig_w)
		r_fore_in = lerpf(r_fore_in, dr_fore_in, dig_w)
		l_down = lerpf(l_down, dl_down, dig_w)
		l_fwd = lerpf(l_fwd, dl_fwd, dig_w)
		l_in = lerpf(l_in, dl_in, dig_w)
		l_bend = lerpf(l_bend, dl_bend, dig_w)
		l_fore_in = lerpf(l_fore_in, dl_fore_in, dig_w)

	# --- Packing a giant snowball ('c' > 0.04): both arms raised & patting/cupping the growing sphere! ---
	var packing := not is_dazed and not is_knocked and charge > 0.04
	if packing:
		var pat := sin(t * 14.0)
		charge_ball.visible = true
		charge_ball.position = Vector3(0.0, 0.96 + pat * 0.015, -0.49 - 0.14 * charge)
		charge_ball.scale = Vector3.ONE * lerpf(0.85, 2.85, charge) * (1.0 + pat * 0.05)
		var cup_in := lerpf(28.0, 2.0, charge)
		l_down = 58.0
		l_fwd = 62.0 + pat * 9.0
		l_in = cup_in + pat * 6.0
		l_bend = 54.0 - 14.0 * charge
		l_fore_in = 30.0 - 14.0 * charge
		r_down = 58.0
		r_fwd = 62.0 - pat * 9.0
		r_in = cup_in - pat * 6.0
		r_bend = 54.0 - 14.0 * charge
		r_fore_in = 30.0 - 14.0 * charge
		spine_fwd += 8.0 * charge
		spine2_fwd += 6.0 * charge
		head_nod += 14.0 * charge
	else:
		charge_ball.visible = false
	if hand_items != null:
		hand_items.visible = not packing

	# --- Overhand throw (snowball or firework): big windup -> explosive whip -> follow-through! ---
	var throw_t: float = a["throw_t"]
	if throw_t > 0.0 and not is_knocked:
		var u := 1.0 - clampf(throw_t / THROW_LEN, 0.0, 1.0)
		var tw := 1.0
		var t_spine_f := 0.0
		var t_spine_y := 0.0
		var tr_down := 32.0
		var tr_fwd := 152.0
		var tr_in := -28.0
		var tr_bend := 78.0
		var tl_down := 52.0
		var tl_fwd := 74.0
		var tl_bend := 24.0
		if u < 0.28:
			# Wind-up: cock right arm high & back behind shoulder, point left arm at target, twist torso right.
			var w := smoothstep(0.0, 0.24, u)
			tw = w
			t_spine_f = -14.0
			t_spine_y = -42.0
			tr_down = 30.0
			tr_fwd = 152.0
			tr_in = -28.0
			tr_bend = 78.0
			tl_down = 50.0
			tl_fwd = 74.0
			tl_bend = 22.0
		elif u < 0.60:
			# Explosive forward whip: snap torso & right arm straight forward-down, left arm sweeps back.
			var f := smoothstep(0.28, 0.56, u)
			t_spine_f = lerpf(-14.0, 26.0, f)
			t_spine_y = lerpf(-42.0, 38.0, f)
			hips_dy += sin(f * PI) * 0.045
			tr_down = lerpf(30.0, 56.0, f)
			tr_fwd = lerpf(152.0, 74.0, f)
			tr_in = lerpf(-28.0, 20.0, f)
			tr_bend = lerpf(78.0, 12.0, f)
			tl_down = lerpf(50.0, 66.0, f)
			tl_fwd = lerpf(74.0, -48.0, f)
			tl_bend = lerpf(22.0, 38.0, f)
		else:
			# Follow-through return.
			var r_u := 1.0 - smoothstep(0.60, 1.0, u)
			tw = r_u
			t_spine_f = 26.0
			t_spine_y = 38.0
			tr_down = 56.0
			tr_fwd = 74.0
			tr_in = 20.0
			tr_bend = 12.0
			tl_down = 66.0
			tl_fwd = -48.0
			tl_bend = 38.0
		spine_fwd += t_spine_f * 0.45 * tw
		spine2_fwd += t_spine_f * 0.55 * tw
		spine_yaw += t_spine_y * 0.4 * tw
		spine2_yaw += t_spine_y * 0.6 * tw
		head_nod -= t_spine_f * 0.35 * tw
		head_yaw -= t_spine_y * 0.4 * tw
		r_down = lerpf(r_down, tr_down, tw)
		r_fwd = lerpf(r_fwd, tr_fwd, tw)
		r_in = lerpf(r_in, tr_in, tw)
		r_bend = lerpf(r_bend, tr_bend, tw)
		l_down = lerpf(l_down, tl_down, tw)
		l_fwd = lerpf(l_fwd, tl_fwd, tw)
		l_bend = lerpf(l_bend, tl_bend, tw)

	# --- Standing dazed wobble ('z'): spinning stars overhead, drunken sway & flailing arms! ---
	if is_dazed and not is_knocked:
		stars.rotation.y += delta * 6.5
		stars.position = Vector3(-sin(t * 6.8) * 0.14, 1.88 + sin(t * 5.0) * 0.06, 0.0)
		body_y = absf(sin(t * 6.8)) * 0.04
		body_rot = Vector3(cos(t * 4.5) * 0.17, 0.0, sin(t * 6.8) * 0.26 + cos(t * 3.1) * 0.08)
		hips_dy = 0.0
		spine_fwd = cos(t * 4.5 - 0.4) * 14.0
		spine_yaw = sin(t * 3.8) * 18.0
		spine_side = sin(t * 6.8 - 0.55) * 14.0
		spine2_fwd = sin(t * 5.0) * 10.0
		spine2_yaw = cos(t * 4.2) * 16.0
		head_nod = sin(t * 5.2) * 16.0
		head_yaw = cos(t * 4.1) * 20.0
		head_side = sin(t * 6.8 - 1.1) * 22.0
		l_down = 34.0 + sin(t * 8.2) * 20.0
		l_fwd = 26.0 + cos(t * 6.4) * 32.0
		l_in = -8.0
		l_bend = 36.0 + sin(t * 7.0) * 18.0
		r_down = 34.0 + cos(t * 7.8) * 20.0
		r_fwd = 26.0 + sin(t * 6.1) * 32.0
		r_in = -8.0
		r_bend = 36.0 + cos(t * 6.8) * 18.0
		l_hip_fwd = sin(t * 6.8) * 18.0
		r_hip_fwd = -sin(t * 6.8) * 18.0
		l_knee = -18.0 - absf(sin(t * 6.8)) * 14.0
		r_knee = -18.0 - absf(cos(t * 6.8)) * 14.0

	# --- Full snow knockdown ('k'): tips over sideways/backward into snow with flailing limbs & stars! ---
	var kd_fall := 0.0
	if is_knocked:
		a["kd_age"] = float(a["kd_age"]) + delta
		var kd_age: float = a["kd_age"]
		kd_fall = ease(clampf(kd_age / 0.24, 0.0, 1.0), 1.8)
		var kd_dir: float = a["kd_dir"]
		var bounce := sin(((kd_age - 0.20) / 0.22) * PI) * 0.08 if (kd_age > 0.20 and kd_age < 0.42) else 0.0
		body_y = lerpf(0.0, 0.30, kd_fall) + bounce
		body_rot = Vector3(deg_to_rad(28.0) * kd_fall, 0.0, kd_dir * deg_to_rad(80.0) * kd_fall)
		hips_dy = 0.0
		spine_fwd = -14.0 * kd_fall
		spine_yaw = sin(t * 4.0) * 10.0 * kd_fall
		spine_side = kd_dir * 12.0 * kd_fall
		spine2_fwd = -10.0 * kd_fall
		head_nod = -18.0 * kd_fall
		head_yaw = sin(t * 5.2) * 18.0 * kd_fall
		head_side = -kd_dir * 18.0 * kd_fall
		l_hip_fwd = 36.0 * kd_fall + sin(t * 5.5) * 6.0 * kd_fall
		l_hip_out = -14.0 * kd_fall
		l_knee = -42.0 * kd_fall
		r_hip_fwd = -14.0 * kd_fall + cos(t * 5.5) * 6.0 * kd_fall
		r_hip_out = 16.0 * kd_fall
		r_knee = -28.0 * kd_fall
		l_down = lerpf(74.0, 24.0, kd_fall)
		l_fwd = 44.0 * kd_fall + sin(t * 5.0) * 12.0 * kd_fall
		l_in = -18.0 * kd_fall
		l_bend = 46.0 * kd_fall
		r_down = lerpf(74.0, 28.0, kd_fall)
		r_fwd = 36.0 * kd_fall + cos(t * 5.0) * 12.0 * kd_fall
		r_in = -16.0 * kd_fall
		r_bend = 52.0 * kd_fall
		stars.rotation.y += delta * 6.5
		stars.position = Vector3(-kd_dir * 0.90 * kd_fall, lerpf(1.88, 0.86, kd_fall) + sin(t * 5.0) * 0.05, 0.26 * kd_fall)
	elif float(a["stand_t"]) > 0.0:
		# Smoothly pushing back up off the snow.
		var su := clampf(float(a["stand_t"]) / 0.52, 0.0, 1.0)
		spine_fwd += 24.0 * su
		l_knee -= 28.0 * su
		r_knee -= 28.0 * su
		hips_dy -= 0.06 * su
		l_down = lerpf(l_down, 56.0, su)
		l_fwd = lerpf(l_fwd, 52.0, su)
		r_down = lerpf(r_down, 56.0, su)
		r_fwd = lerpf(r_fwd, 52.0, su)

	# --- Crisp impact stagger kick (snowball hit, firework blast, or earmuff flinch) ---
	var stagger_t: float = a["stagger_t"]
	if stagger_t > 0.0 and not is_knocked:
		var su := clampf(stagger_t / STAGGER_LEN, 0.0, 1.0)
		var kick := (sin(su * PI) * 0.65 + su * su * 0.55) * float(a["stagger_amp"])
		var sdir: float = a["stagger_dir"]
		body_rot.x += kick * 0.22
		body_rot.z += kick * 0.26 * sdir
		spine_fwd -= kick * 22.0
		spine2_fwd -= kick * 16.0
		head_nod -= kick * 24.0
		l_down = maxf(18.0, l_down - kick * 42.0)
		l_fwd += kick * 46.0
		l_bend = maxf(l_bend, kick * 44.0)
		r_down = maxf(18.0, r_down - kick * 42.0)
		r_fwd += kick * 52.0
		r_bend = maxf(r_bend, kick * 44.0)

	# Smooth whole-body transform (stand-up eases gently).
	var body_k := (1.0 - exp(-7.5 * delta)) if float(a["stand_t"]) > 0.0 else ak
	body.position.y = lerpf(body.position.y, body_y, body_k)
	body.rotation = body.rotation.lerp(body_rot, body_k)

	# Compute fresh target skeleton-space delta rotations for every Mixamo bone (never accumulating!).
	var deltas := {
		"Hips": _yaw(hips_yaw) * _side(hips_side) * _fwd(hips_fwd),
		"Spine": _yaw(spine_yaw) * _side(spine_side) * _fwd(spine_fwd),
		"Spine1": _fwd(spine2_fwd * 0.35),
		"Spine2": _yaw(spine2_yaw) * _side(spine2_side) * _fwd(spine2_fwd * 0.65),
		"Neck": _nod(head_nod * 0.35) * _yaw(head_yaw * 0.3),
		"Head": _yaw(head_yaw * 0.7) * _side(head_side) * _nod(head_nod * 0.65),
		"LeftShoulder": Basis.IDENTITY,
		"LeftArm": _arm_basis(-1.0, l_down, l_fwd, l_in),
		"LeftForeArm": _forearm_basis(-1.0, l_bend, l_fore_in),
		"LeftHand": Basis.IDENTITY,
		"RightShoulder": Basis.IDENTITY,
		"RightArm": _arm_basis(1.0, r_down, r_fwd, r_in),
		"RightForeArm": _forearm_basis(1.0, r_bend, r_fore_in),
		"RightHand": Basis.IDENTITY,
		"LeftUpLeg": Basis(Vector3.BACK, deg_to_rad(l_hip_fwd)) * Basis(Vector3.RIGHT, deg_to_rad(l_hip_out)),
		"LeftLeg": Basis(Vector3.BACK, deg_to_rad(minf(0.0, l_knee))),
		"LeftFoot": Basis(Vector3.BACK, deg_to_rad(l_foot)),
		"RightUpLeg": Basis(Vector3.BACK, deg_to_rad(r_hip_fwd)) * Basis(Vector3.RIGHT, deg_to_rad(r_hip_out)),
		"RightLeg": Basis(Vector3.BACK, deg_to_rad(minf(0.0, r_knee))),
		"RightFoot": Basis(Vector3.BACK, deg_to_rad(r_foot)),
	}
	var pose_k := 1.0 if not bool(a["posed_once"]) else ak
	a["posed_once"] = true
	_apply_skeleton_pose(a, deltas, hips_dy, pose_k)

	# Keep a carried bucket hanging upright from its bail pivot in the swinging hand instead of tipping sideways.
	if item_id == "bucket" and hand_items != null and hand_items.visible:
		var bucket_pivot := hand_items.get_child(0) as Node3D if hand_items.get_child_count() > 0 else null
		if bucket_pivot != null:
			var sway := s * 0.14 * walk_k * (1.0 + 0.5 * run_k)
			var upright := Basis(Vector3.UP, root.rotation.y) * Basis(Vector3.RIGHT, sway)
			var hand_socket := a["hand"] as Node3D
			var target_b := upright.orthonormalized() if kd_fall < 0.25 else hand_socket.global_basis.orthonormalized()
			var cur_b := bucket_pivot.global_basis.orthonormalized()
			var next_b := Basis(cur_b.get_rotation_quaternion().slerp(target_b.get_rotation_quaternion(), ak))
			bucket_pivot.global_basis = next_b


## Applies fresh skeleton-space delta rotations around immutable rest poses in topological order,
## smoothly slerping each bone's local quaternion so poses blend cleanly with zero frame-to-frame drift.
func _apply_skeleton_pose(a: Dictionary, deltas: Dictionary, hips_dy: float, blend: float) -> void:
	var skel: Skeleton3D = a.get("skel")
	if skel == null:
		return
	var bone_idx: Dictionary = a["bone_idx"]
	var rest_basis: Dictionary = a["rest_basis"]
	var pose_q: Dictionary = a["pose_q"]
	var target_global := {}
	for bname in BONE_ORDER:
		if not bone_idx.has(bname):
			continue
		var idx: int = bone_idx[bname]
		var pname: String = BONE_PARENT[bname]
		var pg: Basis = target_global[pname] if (pname != "" and target_global.has(pname)) else Basis.IDENTITY
		var rb: Basis = rest_basis[bname]
		var d: Basis = deltas.get(bname, Basis.IDENTITY)
		var want_g := (d * pg * rb).orthonormalized()
		var target_local_q := (pg.inverse() * want_g).orthonormalized().get_rotation_quaternion()
		target_global[bname] = want_g
		var cur_q: Quaternion = pose_q[bname]
		var next_q := target_local_q if blend >= 0.999 else cur_q.slerp(target_local_q, blend)
		pose_q[bname] = next_q
		skel.set_bone_pose_rotation(idx, next_q)
	if bone_idx.has("Hips"):
		var hips_i: int = bone_idx["Hips"]
		var rest_hips: Vector3 = a["rest_hips_pos"]
		var want_pos := rest_hips + Vector3(0.0, hips_dy, 0.0)
		var cur_pos: Vector3 = a["hips_pos"]
		var next_pos := want_pos if blend >= 0.999 else cur_pos.lerp(want_pos, blend)
		a["hips_pos"] = next_pos
		skel.set_bone_pose_position(hips_i, next_pos)


static func _arm_basis(side_sign: float, down_deg: float, fwd_deg: float, in_deg: float) -> Basis:
	return Basis(Vector3.UP, deg_to_rad(in_deg) * side_sign) \
		* Basis(Vector3.BACK, deg_to_rad(fwd_deg)) \
		* Basis(Vector3.RIGHT, deg_to_rad(down_deg) * side_sign)


static func _forearm_basis(side_sign: float, bend_deg: float, fore_in_deg: float) -> Basis:
	return Basis(Vector3.UP, deg_to_rad(fore_in_deg) * side_sign) \
		* Basis(Vector3.BACK, deg_to_rad(maxf(0.0, bend_deg)))


static func _fwd(deg: float) -> Basis:
	return Basis(Vector3.BACK, deg_to_rad(-deg))


static func _nod(deg: float) -> Basis:
	return Basis(Vector3.BACK, deg_to_rad(-deg))


static func _side(deg: float) -> Basis:
	return Basis(Vector3.RIGHT, deg_to_rad(deg))


static func _yaw(deg: float) -> Basis:
	return Basis(Vector3.UP, deg_to_rad(deg))


# ------------------------------------------------------------------ building
func _make(id: int) -> Dictionary:
	var root := Node3D.new()
	root.name = "Remote%d" % id
	add_child(root)
	var body := Node3D.new()
	body.name = "Body"
	root.add_child(body)

	var model: Node3D = null
	var skel: Skeleton3D = null
	var model_scale := 1.0
	if _nutcracker_scene == null and ResourceLoader.exists(NUTCRACKER_SCENE):
		_nutcracker_scene = load(NUTCRACKER_SCENE) as PackedScene
	if _nutcracker_scene != null:
		model = _nutcracker_scene.instantiate() as Node3D
		for ap in model.find_children("*", "AnimationPlayer", true, false):
			ap.get_parent().remove_child(ap)
			ap.free()
		# The model faces +X in its GLB space: rotate +90 deg around Y to face -Z of the avatar root.
		model.rotation.y = PI * 0.5
		var aabb := _local_aabb(model)
		model_scale = TARGET_HEIGHT / maxf(aabb.size.y, 0.01)
		model.scale = Vector3.ONE * model_scale
		var center := aabb.get_center()
		model.position = Vector3(-center.x * model_scale, -aabb.position.y * model_scale, -center.z * model_scale)
		body.add_child(model)
		var skels := model.find_children("*", "Skeleton3D", true, false)
		if not skels.is_empty():
			skel = skels[0] as Skeleton3D
			skel.reset_bone_poses()

	var bone_idx := {}
	var rest_basis := {}
	var pose_q := {}
	var rest_hips_pos := Vector3.ZERO
	if skel != null:
		for bname in BONE_ORDER:
			var idx := skel.find_bone("mixamorig_" + bname)
			if idx >= 0:
				bone_idx[bname] = idx
				var rest := skel.get_bone_rest(idx)
				var rb := rest.basis.orthonormalized()
				rest_basis[bname] = rb
				pose_q[bname] = rb.get_rotation_quaternion()
				if bname == "Hips":
					rest_hips_pos = rest.origin

	# Attach held tools and buckets directly to the animated right hand via BoneAttachment3D.
	var hand := Node3D.new()
	hand.name = "HandSocket"
	var hand_items := Node3D.new()
	hand_items.name = "HandItems"
	if skel != null and bone_idx.has("RightHand"):
		var att := BoneAttachment3D.new()
		att.name = "RightHandAttachment"
		att.bone_name = "mixamorig_RightHand"
		skel.add_child(att)
		var rh_grest := skel.get_bone_global_rest(bone_idx["RightHand"]).basis.orthonormalized()
		hand.basis = (rh_grest.inverse() * HAND_ARM_ALIGN).orthonormalized()
		att.add_child(hand)
		hand_items.scale = Vector3.ONE / model_scale
		hand.add_child(hand_items)
	else:
		hand.position = Vector3(0.32, 0.92, -0.18)
		body.add_child(hand)
		hand.add_child(hand_items)

	if _snow_ball_mesh == null:
		_snow_ball_mesh = SphereMesh.new()
		_snow_ball_mesh.radius = 0.11
		_snow_ball_mesh.height = 0.22
		_snow_ball_mesh.radial_segments = 10
		_snow_ball_mesh.rings = 5
		var smat := StandardMaterial3D.new()
		smat.albedo_color = Color("e8f2ff")
		smat.roughness = 0.94
		_snow_ball_mesh.material = smat
	var charge_ball := MeshInstance3D.new()
	charge_ball.name = "ChargeBall"
	charge_ball.mesh = _snow_ball_mesh
	charge_ball.position = Vector3(0.0, 1.06, -0.48)
	charge_ball.visible = false
	body.add_child(charge_ball)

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
	label.position = Vector3(0, 2.08, 0)
	root.add_child(label)

	# Dazed by a firework or knocked down: brass stars circling over the shako.
	var stars := Node3D.new()
	stars.name = "Stars"
	stars.position = Vector3(0, 1.88, 0)
	stars.visible = false
	root.add_child(stars)
	var star_mesh := _star_mesh()
	for i in 4:
		var s := MeshInstance3D.new()
		s.mesh = star_mesh
		var ang := TAU * float(i) / 4.0
		s.position = Vector3(cos(ang) * 0.42, 0.06 * float(i % 2), sin(ang) * 0.42)
		stars.add_child(s)

	return {
		"root": root, "body": body, "model": model, "skel": skel, "model_scale": model_scale,
		"bone_idx": bone_idx, "rest_basis": rest_basis, "pose_q": pose_q,
		"rest_hips_pos": rest_hips_pos, "hips_pos": rest_hips_pos, "posed_once": false,
		"hand": hand, "hand_items": hand_items, "charge_ball": charge_ball,
		"item": "", "item_id": "", "label": label, "target": Vector3.ZERO, "last_pos": Vector3.ZERO,
		"yaw": 0.0, "speed": 0.0, "fwd_speed": 0.0, "stride": 0.0, "sprinting": false,
		"idle_seed": float(id % 17) * 1.13,
		"dig_seq": 0, "dig_t": 0.0, "throw_seq": 0, "throw_t": 0.0,
		"stagger_t": 0.0, "stagger_amp": 0.0, "stagger_dir": 1.0,
		"knocked": false, "kd_age": 0.0, "kd_dir": 1.0, "stand_t": 0.0, "charge": 0.0,
		"sled": null, "sled_target": Vector3.ZERO, "machines": {}, "stars": stars, "dazed": false,
	}


func _hold(a: Dictionary, item: String, look: String) -> void:
	var hand_items := a["hand_items"] as Node3D
	for c in hand_items.get_children():
		c.queue_free()
	var n: Node3D = null
	match item:
		"shovel":
			var path := "res://assets/models/shovel.glb"
			if ResourceLoader.exists(path):
				n = (load(path) as PackedScene).instantiate() as Node3D
				# Grip the shaft cleanly outside the forearm so the blade reaches forward-down without crossing the face.
				n.scale = Vector3.ONE * 0.82
				n.rotation_degrees = Vector3(-58.0, 0.0, -10.0)
				n.position = Vector3(0.06, -0.18, -0.14)
		"scraper":
			var path := "res://assets/models/scraper.glb"
			if ResourceLoader.exists(path):
				n = (load(path) as PackedScene).instantiate() as Node3D
				n.scale = Vector3.ONE * 0.85
				n.rotation_degrees = Vector3(-56.0, 0.0, -10.0)
				n.position = Vector3(0.06, -0.22, -0.16)
		"bucket":
			var hang := Node3D.new()
			hang.name = "BucketPivot"
			var b := Art.bucket(look)
			b.scale = Vector3.ONE * 0.78
			# Offset down from the bail pivot so the handle sits in the Nutcracker's palm.
			b.position = Vector3(0.0, -0.44, 0.0)
			hang.add_child(b)
			n = hang
	if n != null:
		hand_items.add_child(n)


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


## Bounding box of all meshes under `n` in its parent's space (including `n.transform`), safe before tree entry.
static func _local_aabb(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		var b := _rel_xform(m, n) * m.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return n.transform * out if not first else out


static func _rel_xform(node: Node3D, top: Node) -> Transform3D:
	var t := node.transform
	var p := node.get_parent()
	while p != null and p != top:
		if p is Node3D:
			t = (p as Node3D).transform * t
		p = p.get_parent()
	return t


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
