class_name Npcs
extends Node3D
## The townsfolk: Nutcracker characters standing around the town, each busy with something (warming hands at a
## lantern, arguing, selling candy). Walk up and press E: a paper
## note at the bottom of the screen shows what they say, one line per press, round and round.
## They stand on the snow (their feet follow its surface as it is dug) and only the player bumps into them.

const TALK_RANGE := 2.8
const CARD_RANGE := 5.0             # walk further than this and the note goes away
const TURN_SPEED := 5.0
const SNOW_STEP := 0.25             # seconds between snow height checks
const WALK_ONLY_LAYER := 32         # see player.gd: small decor only the player bumps into
const FAIRY_HOVER := 0.35           # the Sugar Plum Fairy flies: her feet this far above the snow

## kind, display name, position (x, z), the point it faces (x, z)
const PEOPLE := [
	{"id": "clara", "name": "Clara", "pos": Vector2(-7.6, 26.0), "face": Vector2(-6.9, 27.0)},
	{"id": "soldier", "name": "Toy soldier", "pos": Vector2(3.2, -1.4), "face": Vector2(4.8, 0.2)},
	{"id": "mouse_king", "name": "Mouse King", "pos": Vector2(4.8, 0.2), "face": Vector2(3.2, -1.4)},
	{"id": "fairy", "name": "Sugar Plum Fairy", "pos": Vector2(-15.9, -0.5), "face": Vector2(-11.0, -0.5)},
]

const LINES := {
	"clara": [
		"The Mouse King buried our square and sent his mice after the Great Tree. Stop them before midnight!",
		"I asked for a pony. I got a wooden Nutcracker who battles a mouse army with a shovel.",
		"Whack those raiders with your shovel or throw a snowball with F when they rush the tree.",
	],
	"mouse_king": [
		"My snow, my square, and soon my Christmas Tree. Try shoveling faster, Nutcracker.",
		"Five golden crowns, seven heads, and not one of us remembered a scarf.",
		"My mice are just inspecting your buckets and your precious tree. Purely royal business.",
	],
	"soldier": [
		"The Mouse King's scouts are already eyeing the Great Tree. Hold the square, Nutcracker!",
		"They sent me from Karaganda to fight the Mouse King, and they gave me short sleeves.",
		"You call this blizzard a siege? In Karaganda we call this Tuesday.",
		"Knock the golden crowns right off his head when he marches in. My mom thinks I am a general.",
		"See those dark hills past the trees? Back home we climb terrikony before breakfast.",
		"One cup of hot tea with milk and a warm baursak, and I could clear this square alone.",
		"Someone parked a coal cart by the east house. Smells like home, honestly.",
		"A proper steppe wind would blow all this snow to the next town by noon.",
	],
	"fairy": [
		"Sugar plums, two acorns each. No, I don't know what a sugar plum is either.",
		"Forty years of ballet and now I sell candy in the cold. Same shoes.",
		"The card machine froze. Acorns only.",
	],
}

var main: Node
var people: Array = []              # {id, name, fig, root, parts, yaw, home_yaw, line, t, ...}
var talking: Dictionary = {}        # the one whose note is up
var _snow_t := 0.0
var _card: NpcCard
var _dressed := false


func setup(main_node: Node) -> void:
	main = main_node
	for p in PEOPLE:
		var fig := NpcFigures.build(p["id"])
		var root: Node3D = fig["root"]
		add_child(root)
		var pos := Vector3(p["pos"].x, 0.0, p["pos"].y)
		var d: Vector2 = p["face"] - p["pos"]
		var yaw := atan2(-d.x, -d.y)          # faces -Z at yaw 0
		root.position = pos
		root.rotation.y = yaw
		var body := StaticBody3D.new()
		body.collision_layer = WALK_ONLY_LAYER
		body.collision_mask = 0
		var shape := CollisionShape3D.new()
		var cap := CylinderShape3D.new()
		cap.radius = 0.35
		cap.height = 1.6
		shape.shape = cap
		shape.position.y = 0.8
		body.add_child(shape)
		root.add_child(body)
		var anim: AnimationPlayer = fig["parts"].get("anim")
		if anim != null and anim.has_animation("idle"):
			anim.get_animation("idle").loop_mode = Animation.LOOP_LINEAR
			anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL   # advanced in _animate
			anim.play("idle")
		people.append({"id": p["id"], "name": p["name"], "root": root, "parts": fig["parts"], "fig": fig,
				"yaw": yaw, "home_yaw": yaw, "line": -1, "t": float(people.size()) * 2.7, "snow_y": 0.0})
	_card = NpcCard.new()
	_card.name = "NpcCard"
	main.add_child(_card)
	_follow_snow(true)


## The one close enough to talk to, or an empty dictionary. Two close together (the arguing pair): the one
## the player looks at more directly.
func nearest(from: Vector3, look := Vector3.ZERO) -> Dictionary:
	var best := {}
	var best_score := INF
	for p in people:
		var r: Node3D = p["root"]
		if not r.visible:
			continue
		var to := Vector2(r.global_position.x - from.x, r.global_position.z - from.z)
		var d := to.length()
		if d >= TALK_RANGE:
			continue
		var score := d
		var flat := Vector2(look.x, look.z)
		if flat.length() > 0.01 and d > 0.01:
			score -= flat.normalized().dot(to / d) * 1.5      # looking straight at one counts more than a step closer
		if score < best_score:
			best_score = score
			best = p
	return best


## E: the next line (the first time, the first one).
func talk(p: Dictionary) -> void:
	var lines: Array = LINES.get(p["id"], [])
	if lines.is_empty():
		return
	p["line"] = (int(p["line"]) + 1) % lines.size()
	talking = p
	_card.say(tr(p["name"]), tr(lines[p["line"]]))
	Audio.play("tab")


func update(delta: float) -> void:
	if not _dressed:
		_dressed = true
		for p in people:
			if p["id"] == "mouse_king":
				NpcFigures.dress_mouse_king(p["fig"])
	_snow_t -= delta
	if _snow_t <= 0.0:
		_snow_t = SNOW_STEP
		_follow_snow(false)
	var player_pos: Vector3 = main.player.global_position
	var ev: Events = main.get("events")
	var king_away: bool = ev != null and (ev.boss_active() or ev.boss_defeated or (ev.mouse_king != null and ev.mouse_king.is_retreating()))
	for p in people:
		p["t"] = float(p["t"]) + delta
		var r: Node3D = p["root"]
		if p["id"] == "mouse_king":
			if r.visible == king_away:
				r.visible = not king_away
				for body in r.find_children("*", "StaticBody3D", true, false):
					(body as StaticBody3D).collision_layer = 0 if king_away else WALK_ONLY_LAYER
			if king_away:
				continue
		r.position.y = lerpf(r.position.y, float(p["snow_y"]), minf(1.0, delta * 6.0))
		var target: float = p["home_yaw"]
		var listening: bool = talking == p and _card.showing()
		if listening:
			var d := player_pos - r.global_position
			target = atan2(-d.x, -d.z)
		p["yaw"] = lerp_angle(float(p["yaw"]), target, minf(1.0, delta * TURN_SPEED))
		r.rotation.y = p["yaw"]
		_animate(p, float(p["t"]), listening, delta)
	if not talking.is_empty():
		var r: Node3D = talking["root"]
		var far := Vector2(r.global_position.x - player_pos.x, r.global_position.z - player_pos.z).length() > CARD_RANGE
		if far or main.mode != main.Mode.WALK or main.shop.is_open() or main.finale.done or main.snow_map.is_open():
			_card.hide_card()
		if not _card.showing():
			talking = {}


func _follow_snow(snap: bool) -> void:
	var snow: SnowField = main.snow
	if snow == null:
		return
	for p in people:
		var r: Node3D = p["root"]
		var x := r.position.x
		var z := r.position.z
		var y := snow.depth_at(x, z) if snow.in_area(x, z) else 0.0
		p["snow_y"] = maxf(0.0, y - 0.04)      # a little sunk in, not floating on it
		if snap:
			r.position.y = p["snow_y"]


# ------------------------------------------------------------------ what each one does
## Bones are posed in skeleton space. A Tripo character faces +X there, its left is -Z and up is +Y.
## So: arm down from the T-pose is a turn about X, a swing forward is a turn about Z, inward about Y.
func _animate(p: Dictionary, t: float, listening: bool, delta: float) -> void:
	var parts: Dictionary = p["parts"]
	var skel: Skeleton3D = p["fig"].get("skel")
	# whose turn it is in the argument: 1 = the soldier talks, 0 = the Mouse King; eased, never a jump
	var soldier_turn := 1.0 if fmod(t, 6.0) < 3.0 else 0.0
	if listening:
		soldier_turn = 1.0 if p["id"] == "mouse_king" else 0.0      # whoever listens to the player keeps still
	p["w"] = move_toward(float(p.get("w", soldier_turn)), soldier_turn, delta * 2.0)
	var w := smoothstep(0.0, 1.0, float(p["w"]))
	if p["id"] == "mouse_king":     # the thief's idle animation; on his turn he leans in and waves his head about
		var anim: AnimationPlayer = parts.get("anim")
		if anim != null:
			anim.advance(delta)
		if skel != null:
			var k := 1.0 - w
			_bone(skel, "Spine", _fwd(9.0 * k) * _yaw(sin(t * 3.0) * 8.0 * k))
			_bone(skel, "Head", _side(sin(t * 4.5) * 9.0 * k))
		return
	if skel == null:
		return
	skel.reset_bone_poses()
	var calm := 0.3 if listening else 1.0
	match p["id"]:
		"clara":     # rubs her hands in front of the lantern, shifts from foot to foot
			var rub := sin(t * 9.0) * 9.0 * calm
			_bone(skel, "Spine", _fwd(4.0) * _side(sin(t * 1.3) * 3.0))
			if listening:
				_arms_down(skel, 0.0)
			else:
				_arm(skel, "Left", 70.0, 60.0, 28.0 + rub, 35.0)
				_arm(skel, "Right", 70.0, 60.0, 28.0 - rub, 35.0)
			_bone(skel, "Head", _yaw(sin(t * 0.45) * 12.0) * _nod(6.0 + sin(t * 0.7) * 4.0))
		"fairy":     # hovers by her stall flapping her wings, offering a sugar plum to whoever passes
			var cycle := fmod(t, 4.0)
			var offer := smoothstep(0.0, 0.6, cycle) * (1.0 - smoothstep(2.6, 3.4, cycle))
			if listening:
				offer = 1.0
			# resting, the arm is held out clear of the puffy skirt; offering, it reaches forward
			_arm(skel, "Right", lerpf(58.0, 80.0, offer), lerpf(8.0, 75.0, offer), lerpf(-10.0, 10.0, offer), lerpf(15.0, 20.0, offer))
			_arm(skel, "Left", 45.0 + 8.0 * sin(t * 1.1), 10.0, -8.0, 25.0)       # held out, like on stage
			(parts["body"] as Node3D).position.y = FAIRY_HOVER + sin(t * 2.2) * 0.06
			_bone(skel, "Spine", _side(sin(t * 1.6) * 3.0))
			_bone(skel, "Head", _yaw(sin(t * 0.8) * 16.0) * _side(sin(t * 1.6) * 5.0))
			var flap := sin(t * 16.0) * 28.0
			_bone(skel, "WingL", Basis(Vector3.UP, deg_to_rad(12.0 + flap)))
			_bone(skel, "WingR", Basis(Vector3.UP, deg_to_rad(-12.0 - flap)))
			for leg in ["LeftUpLeg", "RightUpLeg"]:      # toes pointed down, legs a little apart in the air
				_bone(skel, leg, _fwd(-8.0))
		"soldier":   # cold: shoulders up, every few seconds a shudder; argues with the Mouse King in turns
			var c := fmod(t + 1.3, 4.2)
			var burst := smoothstep(0.0, 0.15, c) * (1.0 - smoothstep(0.7, 1.0, c))
			var shiver := sin(t * 21.0) * 2.2 * burst
			_bone(skel, "Spine", _side(shiver))
			_bone(skel, "LeftShoulder", Basis(Vector3.RIGHT, deg_to_rad(7.0 + 4.0 * burst)))     # hunched up
			_bone(skel, "RightShoulder", Basis(Vector3.RIGHT, deg_to_rad(-7.0 - 4.0 * burst)))
			# blends between jabbing a finger at the Mouse King (w = 1) and arms crossed tight on the chest (w = 0)
			var jab := sin(t * 5.0) * 10.0 * w
			var rub := sin(t * 3.0) * 5.0 * (1.0 - w)
			_arm(skel, "Right", 80.0 + 5.0 * w, lerpf(18.0, 80.0, w) + jab, lerpf(8.0, 0.0, w), lerpf(95.0, 10.0, w), lerpf(78.0 + rub, 0.0, w))
			_arm(skel, "Left", 80.0, lerpf(22.0, 15.0, w), lerpf(8.0, 0.0, w), lerpf(95.0, 30.0, w), lerpf(70.0 - rub, 0.0, w))
			_bone(skel, "Head", _nod(10.0 * (1.0 - w)) * _side(sin(t * 3.0) * 6.0 * w + shiver))


## One arm: lowered from the T-pose by `down` degrees, swung forward, turned inward across the body; the forearm
## bent forward and up by `bend`, then turned inward across the body by `fore_in`.
func _arm(skel: Skeleton3D, side: String, down: float, forward: float, inward: float, bend: float, fore_in := 0.0) -> void:
	var s := -1.0 if side == "Left" else 1.0       # the left arm lies along -Z
	_bone(skel, side + "Arm", Basis(Vector3.UP, deg_to_rad(inward) * s) * Basis(Vector3.BACK, deg_to_rad(forward)) * Basis(Vector3.RIGHT, deg_to_rad(down) * s))
	_bone(skel, side + "ForeArm", Basis(Vector3.UP, deg_to_rad(fore_in) * s) * Basis(Vector3.BACK, deg_to_rad(bend)))


func _arms_down(skel: Skeleton3D, forward: float) -> void:
	_arm(skel, "Left", 82.0, forward, 0.0, 8.0)
	_arm(skel, "Right", 82.0, forward, 0.0, 8.0)


func _fwd(deg: float) -> Basis:      # lean forward (top towards +X)
	return Basis(Vector3.BACK, deg_to_rad(-deg))


func _nod(deg: float) -> Basis:      # head down
	return Basis(Vector3.BACK, deg_to_rad(-deg))


func _side(deg: float) -> Basis:     # lean to a side
	return Basis(Vector3.RIGHT, deg_to_rad(deg))


func _yaw(deg: float) -> Basis:      # turn left
	return Basis(Vector3.UP, deg_to_rad(deg))


## Turns a bone by `d` (in skeleton space) on top of its current pose (the rest pose after reset_bone_poses, or
## the frame of an animation) and what it inherits from its parent.
func _bone(skel: Skeleton3D, bone: String, d: Basis) -> void:
	var i := skel.find_bone("mixamorig_" + bone)
	if i < 0:
		return
	var parent := skel.get_bone_parent(i)
	var pg := skel.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis.IDENTITY
	var g := d * pg * Basis(skel.get_bone_pose_rotation(i))
	skel.set_bone_pose_rotation(i, (pg.inverse() * g).get_rotation_quaternion())
