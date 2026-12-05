class_name Npcs
extends Node3D
## The townsfolk: Nutcracker characters standing around the town, each busy with something (warming hands at a
## lantern, throwing snowballs, arguing, selling candy, sweeping, checking the clock). Walk up and press E: a paper
## note at the bottom of the screen shows what they say, one line per press, round and round.
## They stand on the snow (their feet follow its surface as it is dug) and only the player bumps into them.

const TALK_RANGE := 2.8
const CARD_RANGE := 5.0             # walk further than this and the note goes away
const TURN_SPEED := 5.0
const SNOW_STEP := 0.25             # seconds between snow height checks
const WALK_ONLY_LAYER := 32         # see player.gd: small decor only the player bumps into

## kind, display name, position (x, z), the point it faces (x, z)
const PEOPLE := [
	{"id": "clara", "name": "Clara", "pos": Vector2(-7.6, 26.0), "face": Vector2(-6.9, 27.0)},
	{"id": "fritz", "name": "Fritz", "pos": Vector2(12.2, 11.8), "face": Vector2(14.0, 13.5)},
	{"id": "soldier", "name": "Toy soldier", "pos": Vector2(3.2, -1.4), "face": Vector2(4.8, 0.2)},
	{"id": "mouse_king", "name": "Mouse King", "pos": Vector2(4.8, 0.2), "face": Vector2(3.2, -1.4)},
	{"id": "fairy", "name": "Sugar Plum Fairy", "pos": Vector2(-15.9, -0.5), "face": Vector2(-11.0, -0.5)},
	{"id": "gingerbread", "name": "Gingerbread man", "pos": Vector2(-2.6, -13.2), "face": Vector2(-1.0, -12.0)},
	{"id": "drosselmeyer", "name": "Drosselmeyer", "pos": Vector2(-7.4, -14.6), "face": Vector2(-2.0, -24.0)},
]

const LINES := {
	"clara": [
		"I asked for a pony. I got a man who cracks walnuts with his face.",
		"This lantern is the only one in town who gets me.",
		"You look tired. Have you tried not shoveling?",
	],
	"fritz": [
		"About your jaw. That was the old you. Let's not dig it up.",
		"I'm not throwing snowballs. I'm moving snow from here to your face.",
		"Mom says if I'm good I can break something new next year.",
	],
	"mouse_king": [
		"Those mice don't work for me. They work with me. It's a tax thing.",
		"Seven heads and not one of them remembered a scarf.",
		"I take your snow because you want it gone. I'm basically a contractor.",
	],
	"soldier": [
		"They sent me here from Karaganda to toughen up. I'm in short sleeves.",
		"You call this a blizzard? In Karaganda we call this Tuesday.",
		"My mom in Karaganda thinks I'm a general. Don't tell her about the shovel.",
	],
	"fairy": [
		"Sugar plums, two acorns each. No, I don't know what a sugar plum is either.",
		"Forty years of ballet and now I sell candy in the cold. Same shoes.",
		"The card machine froze. Acorns only.",
	],
	"gingerbread": [
		"I sweep so nobody sees the crumbs. Those are mine. That's my leg.",
		"Everyone wants a bite. Nobody wants to talk.",
		"Baked yesterday. Today I have a job and back pain.",
	],
	"drosselmeyer": [
		"I made that clock. Midnight comes when I say so. Hurry anyway.",
		"I built you, kid. The jaw is under warranty. The back isn't.",
		"The snow is imported. Kazakhstan had too much and we said yes.",
	],
}

var main: Node
var people: Array = []              # {id, name, fig, root, parts, yaw, home_yaw, line, t, ...}
var talking: Dictionary = {}        # the one whose note is up
var _snow_t := 0.0
var _ball: MeshInstance3D           # Fritz's snowball in flight
var _ball_t := -1.0
var _ball_from := Vector3.ZERO
var _ball_to := Vector3.ZERO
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
			anim.play("idle")
		people.append({"id": p["id"], "name": p["name"], "root": root, "parts": fig["parts"], "fig": fig,
				"yaw": yaw, "home_yaw": yaw, "line": -1, "t": randf() * 10.0, "snow_y": 0.0})
	_ball = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.075
	sm.height = 0.15
	sm.radial_segments = 8
	sm.rings = 4
	_ball.mesh = sm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("e9eef8")
	_ball.material_override = m
	_ball.visible = false
	add_child(_ball)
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
	_card.say(p["name"], lines[p["line"]])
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
	for p in people:
		p["t"] = float(p["t"]) + delta
		var r: Node3D = p["root"]
		r.position.y = lerpf(r.position.y, float(p["snow_y"]), minf(1.0, delta * 6.0))
		var target: float = p["home_yaw"]
		var listening: bool = talking == p and _card.showing()
		if listening:
			var d := player_pos - r.global_position
			target = atan2(-d.x, -d.z)
		p["yaw"] = lerp_angle(float(p["yaw"]), target, minf(1.0, delta * TURN_SPEED))
		r.rotation.y = p["yaw"]
		_animate(p, float(p["t"]), listening)
	_fly_ball(delta)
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
func _animate(p: Dictionary, t: float, listening: bool) -> void:
	var parts: Dictionary = p["parts"]
	var calm := 0.35 if listening else 1.0      # listening: the busy motion settles down
	match p["id"]:
		"clara":     # rubs her hands in front of the lantern, shifts from foot to foot
			var rub := sin(t * 9.0) * 8.0 * calm
			_rot(parts, "arm_l", Vector3(62.0, 0.0, -18.0 + rub))
			_rot(parts, "arm_r", Vector3(62.0, 0.0, 18.0 + rub))
			_rot(parts, "body", Vector3(0.0, 0.0, sin(t * 1.3) * 3.0))
			_rot(parts, "head", Vector3(-6.0 + sin(t * 0.7) * 4.0, sin(t * 0.45) * 10.0, 0.0))
		"fritz":
			_fritz(p, parts, t, listening)
		"soldier":   # shivers all the time; argues in turns with the Mouse King
			var shiver := sin(t * 47.0) * 1.6
			var mine := fmod(t, 6.0) < 3.0 and not listening
			_rot(parts, "body", Vector3(0.0, 0.0, shiver))
			if mine:
				var jab := sin(t * 8.0) * 12.0
				_rot(parts, "arm_r", Vector3(78.0 + jab, 0.0, 4.0))
				_rot(parts, "arm_l", Vector3(20.0, 0.0, -10.0))
				_rot(parts, "head", Vector3(0.0, 0.0, sin(t * 4.0) * 6.0))
			else:     # hugs himself
				_rot(parts, "arm_r", Vector3(70.0, 0.0, 48.0 + shiver))
				_rot(parts, "arm_l", Vector3(70.0, 0.0, -48.0 - shiver))
				_rot(parts, "head", Vector3(8.0, 0.0, shiver))
		"mouse_king":
			var turn := fmod(t, 6.0) >= 3.0 and not listening
			var body: Node3D = parts.get("body")
			if body != null:
				body.rotation_degrees = Vector3(-8.0 if turn else 2.0, sin(t * 5.0) * 10.0 if turn else 0.0, sin(t * 2.0) * 3.0)
			var cape: Node3D = parts.get("cape")
			if cape != null:
				cape.rotation_degrees.x = 8.0 + sin(t * 2.3) * 3.0
		"fairy":     # up on her toes, offering a sugar plum to whoever passes
			var cycle := fmod(t, 4.0)
			var offer := smoothstep(0.0, 0.6, cycle) * (1.0 - smoothstep(2.6, 3.4, cycle))
			if listening:
				offer = 1.0
			_rot(parts, "arm_r", Vector3(85.0 * offer, 0.0, 10.0 - 6.0 * offer))
			_rot(parts, "arm_l", Vector3(10.0, 0.0, -30.0 - 50.0 * (1.0 - offer)))
			var lift := (sin(t * 2.0) * 0.5 + 0.5) * 0.06
			_pos_y(parts, "body", 0.64 + lift)
			_pos_y(parts, "leg_l", 0.64 + lift)
			_pos_y(parts, "leg_r", 0.64 + lift)
			_rot(parts, "head", Vector3(0.0, sin(t * 0.8) * 14.0, sin(t * 1.6) * 5.0))
		"gingerbread":   # sweeps side to side, every few strokes straightens his back
			var stroke := sin(t * 3.2) * calm
			var rest := fmod(t, 9.0) > 7.5
			if rest or listening:
				_rot(parts, "broom", Vector3(10.0, 0.0, 0.0))
				_rot(parts, "body", Vector3(14.0, 0.0, 0.0))     # leans back, hand on the back
				_rot(parts, "arm_l", Vector3(-30.0, 0.0, -20.0))
				_rot(parts, "arm_r", Vector3(50.0, 0.0, 30.0))
				_rot(parts, "head", Vector3(10.0, 0.0, 0.0))
			else:
				_rot(parts, "broom", Vector3(25.0, 0.0, stroke * 30.0))
				_rot(parts, "body", Vector3(-12.0, stroke * 12.0, 0.0))
				_rot(parts, "arm_l", Vector3(55.0, 0.0, 30.0 + stroke * 12.0))
				_rot(parts, "arm_r", Vector3(55.0, 0.0, -30.0 + stroke * 12.0))
				_rot(parts, "head", Vector3(-6.0, -stroke * 8.0, 0.0))
		"drosselmeyer":   # checks his pocket watch against the town clock, taps a foot
			var c := fmod(t, 7.0)
			var watch := smoothstep(0.0, 0.5, c) * (1.0 - smoothstep(3.5, 4.0, c))
			if listening:
				watch = 0.0
			_rot(parts, "arm_l", Vector3(80.0 * watch, 0.0, -25.0 * watch))
			_rot(parts, "arm_r", Vector3(0.0, 0.0, 6.0))
			var look_up := smoothstep(2.0, 2.4, c) * (1.0 - smoothstep(3.4, 3.8, c))
			_rot(parts, "head", Vector3(-20.0 * watch * (1.0 - look_up) + 25.0 * look_up, 18.0 * watch * (1.0 - look_up), 0.0))
			var tap := maxf(0.0, sin(t * 7.0)) * 12.0 if c > 4.2 and c < 6.2 else 0.0
			_rot(parts, "leg_r", Vector3(-tap, 0.0, 0.0))


## Bends down, packs a snowball, winds up and throws it at the snowman. Round and round.
func _fritz(p: Dictionary, parts: Dictionary, t: float, listening: bool) -> void:
	var ball: Node3D = parts.get("ball")
	if listening:
		_rot(parts, "body", Vector3.ZERO)
		_rot(parts, "arm_r", Vector3(20.0, 0.0, 0.0))
		_rot(parts, "arm_l", Vector3(0.0, 0.0, -6.0))
		_rot(parts, "leg_l", Vector3.ZERO)
		_rot(parts, "leg_r", Vector3.ZERO)
		_pos_y(parts, "body", 0.45)
		if ball != null:
			ball.visible = true       # keeps it behind his back, sort of
		p["thrown"] = false
		return
	var c := fmod(t, 3.4)
	var bend := smoothstep(0.0, 0.5, c) * (1.0 - smoothstep(0.9, 1.3, c))
	_rot(parts, "body", Vector3(-55.0 * bend, 0.0, 0.0))
	_rot(parts, "leg_l", Vector3(25.0 * bend, 0.0, 0.0))
	_rot(parts, "leg_r", Vector3(25.0 * bend, 0.0, 0.0))
	_pos_y(parts, "body", 0.45 - 0.08 * bend)
	var arm_l := 40.0 * bend
	var arm_r := 40.0 * bend
	if c > 1.3 and c < 1.9:          # packs it with both hands
		var pack := sin((c - 1.3) * 30.0) * 8.0
		arm_l = 55.0 + pack
		arm_r = 55.0 - pack
	elif c >= 1.9 and c < 2.5:       # winds up
		var k := smoothstep(1.9, 2.4, c)
		arm_r = lerpf(55.0, -150.0, k)
		arm_l = lerpf(55.0, 30.0, k)
	elif c >= 2.5 and c < 2.8:       # throws
		var k := smoothstep(2.5, 2.62, c)
		arm_r = lerpf(-150.0, 70.0, k)
		arm_l = 30.0
	elif c >= 2.8:
		arm_r = lerpf(70.0, 0.0, smoothstep(2.8, 3.4, c))
		arm_l = lerpf(30.0, 0.0, smoothstep(2.8, 3.4, c))
	_rot(parts, "arm_l", Vector3(arm_l, 0.0, -6.0))
	_rot(parts, "arm_r", Vector3(arm_r, 0.0, 6.0))
	if ball != null:
		ball.visible = c > 0.9 and c < 2.56
	if c >= 2.56 and not p.get("thrown", false):
		p["thrown"] = true
		if ball != null:
			_throw_ball(ball.global_position, Vector3(14.0, (p["root"] as Node3D).position.y + 1.3, 13.5))
	elif c < 2.5:
		p["thrown"] = false


func _throw_ball(from: Vector3, to: Vector3) -> void:
	_ball_from = from
	_ball_to = to
	_ball_t = 0.0
	_ball.global_position = from
	_ball.visible = true


func _fly_ball(delta: float) -> void:
	if _ball_t < 0.0:
		return
	_ball_t += delta / 0.45
	if _ball_t >= 1.0:
		_ball_t = -1.0
		_ball.visible = false
		return
	var p := _ball_from.lerp(_ball_to, _ball_t)
	p.y += sin(_ball_t * PI) * 0.6
	_ball.global_position = p


func _rot(parts: Dictionary, part: String, deg: Vector3) -> void:
	var n: Node3D = parts.get(part)
	if n != null:
		n.rotation_degrees = deg


func _pos_y(parts: Dictionary, part: String, y: float) -> void:
	var n: Node3D = parts.get(part)
	if n != null:
		n.position.y = y
