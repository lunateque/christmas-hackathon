class_name MenuBackdrop
extends Control
## The live 3D picture behind the main menu: the real town at night, seen from a snowdrift at its edge, with a
## foreground still life (lamp post, candy cane, shovel stuck in the snow, presents). Nothing here is a painted
## picture: it is the game's own models, rendered through the same low-resolution screen and post pass as the game.

const RENDER_SHRINK := 2

## Where the camera stands and what it looks at (town coordinates). The menu column sits on the left, so the
## camera aims left of the tree: the tree and the clock tower end up in the right two thirds of the frame.
const CAM_POS := Vector3(9.0, 1.3, 15.5)
const CAM_LOOK := Vector3(-6.0, 2.6, -4.0)
const CAM_FOV := 58.0
## Slow breathing sway of the camera, metres and seconds.
const SWAY := Vector3(0.18, 0.08, 0.0)
const SWAY_PERIOD := 14.0

## Foreground still life, placed in camera space: x right, y up, z forward (metres). y is the height above the
## ground under that point. scale multiplies the model's own size; yaw turns it around its up axis (degrees).
const STILL_LIFE := [
	{"model": "sled", "at": Vector3(1.3, 0.0, 3.7), "yaw": 75.0, "scale": 1.0},
	{"model": "present_red", "at": Vector3(1.05, 0.42, 3.6), "yaw": 15.0, "scale": 0.5, "clean": true},
	{"model": "present_green", "at": Vector3(1.65, 0.42, 3.9), "yaw": -20.0, "scale": 0.45, "clean": true},
	{"model": "present_cream", "at": Vector3(1.3, 0.75, 3.7), "yaw": 40.0, "scale": 0.36, "clean": true},
	{"model": "shovel", "at": Vector3(0.55, 0.3, 3.0), "yaw": -15.0, "scale": 1.0, "tilt": 12.0, "clean": true},
	{"model": "table_lantern", "at": Vector3(0.85, 0.0, 2.55), "yaw": 30.0, "scale": 1.2, "clean": true},
	{"model": "lamp_post", "at": Vector3(2.9, 0.0, 3.3), "yaw": -60.0, "scale": 0.95},
	{"model": "present_red", "at": Vector3(-1.75, 0.0, 2.0), "yaw": -25.0, "scale": 0.5, "clean": true},
	{"model": "present_green", "at": Vector3(-1.35, 0.0, 1.6), "yaw": 30.0, "scale": 0.38, "clean": true},
	{"model": "env_snowman", "at": Vector3(-2.3, -0.05, 11.0), "yaw": 160.0, "scale": 1.0},
	# The hero, sitting in the drift and leaning back, like in the concept. The model faces +X, hence the extra 90.
	{"model": "nutcracker", "at": Vector3(-0.15, -0.64, 2.95), "yaw": 290.0, "scale": 2.0, "pose": "sit", "clean": true},
]
## Soft snowdrifts in the foreground: camera-space centre (y above the snow) and radii (x, height, z).
const DRIFTS := [
	{"at": Vector3(2.0, -0.15, 3.4), "size": Vector3(3.0, 0.5, 1.6)},
	{"at": Vector3(-2.6, -0.15, 3.0), "size": Vector3(2.4, 0.45, 1.5)},
	{"at": Vector3(1.2, -0.25, 2.2), "size": Vector3(1.6, 0.4, 0.9)},
	{"at": Vector3(-0.1, -0.2, 3.35), "size": Vector3(1.1, 0.55, 0.7)},   # the drift the nutcracker leans on
]

var world: World
var cam: Camera3D
var post: ShaderMaterial
var _view: SubViewport
var _fx: SnowFx
var _t := 0.0
var _cam_base := Transform3D.IDENTITY
var _snow: SnowField


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var screen := SubViewportContainer.new()
	screen.name = "Screen"
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.stretch = true
	screen.stretch_shrink = RENDER_SHRINK
	screen.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post = ShaderMaterial.new()
	post.shader = load("res://shaders/post.gdshader")
	screen.material = post
	add_child(screen)
	_view = SubViewport.new()
	_view.name = "WorldView"
	_view.msaa_3d = Viewport.MSAA_DISABLED
	screen.add_child(_view)

	world = World.new()
	world.name = "World"
	_view.add_child(world)
	world.build()
	_setup_env()
	_snow_caps()

	cam = Camera3D.new()
	cam.fov = CAM_FOV
	cam.near = 0.05
	cam.far = 400.0
	world.add_child(cam)
	_cam_base = Transform3D(Basis.IDENTITY, CAM_POS).looking_at(CAM_LOOK, Vector3.UP)
	cam.global_transform = _cam_base
	cam.make_current()

	_fx = SnowFx.new()
	world.add_child(_fx)
	_build_snow.call_deferred()


## The same diggable snow cover as in the game (it needs the town collision in the physics space first).
func _build_snow() -> void:
	for _i in 2:
		if not is_inside_tree():
			return
		await get_tree().physics_frame
	if not is_inside_tree() or not is_instance_valid(world):
		return
	var snow := SnowField.new()
	snow.name = "Snow"
	world.add_child(snow)
	var area := world.snow_area()
	snow.setup(area["center"], area["size"], [], [world.interior_box], world.get_world_3d().direct_space_state)
	snow.set_physics_process(false)   # nobody digs here: no refill needed
	_snow = snow
	_build_still_life()


func _process(delta: float) -> void:
	_t += delta
	var a := TAU * _t / SWAY_PERIOD
	var off := _cam_base.basis * Vector3(sin(a) * SWAY.x, sin(a * 2.0) * SWAY.y, 0.0)
	cam.global_transform = Transform3D(_cam_base.basis, _cam_base.origin + off)
	_fx.follow(cam.global_position, world.interior_box)
	post.set_shader_parameter("low_res", Vector2(_view.size))


func _setup_env() -> void:
	for we in world.town.find_children("*", "WorldEnvironment", true, false):
		var env := (we as WorldEnvironment).environment
		if env != null and not env.fog_enabled:
			env.fog_enabled = true
			env.fog_light_color = Color(0.16, 0.16, 0.32)
			env.fog_density = 0.018
			env.fog_sky_affect = 0.4


## The town models are snow-free; this shader caps everything facing the sky, like in the game.
func _snow_caps() -> void:
	var cover := ShaderMaterial.new()
	cover.shader = load("res://shaders/snow_cover.gdshader")
	cover.set_shader_parameter("box_min", world.interior_box.position)
	cover.set_shader_parameter("box_max", world.interior_box.end)
	for mi in world.town.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.material_overlay == null and m.name != "Ground":
			m.material_overlay = cover


## Camera-space point (x right, y up from the ground, z forward) to a town position on the ground plane.
func _ground_point(local: Vector3) -> Vector3:
	var b := _cam_base.basis
	var fwd := Vector3(-b.z.x, 0.0, -b.z.z).normalized()
	var right := Vector3(b.x.x, 0.0, b.x.z).normalized()
	var p := CAM_POS + right * local.x + fwd * local.z
	var ground := _snow.depth_at(p.x, p.z) if _snow != null and _snow.in_area(p.x, p.z) else 0.0
	p.y = ground + local.y
	return p


func _build_still_life() -> void:
	var cover := ShaderMaterial.new()
	cover.shader = load("res://shaders/snow_cover.gdshader")
	var holder := Node3D.new()
	holder.name = "StillLife"
	world.add_child(holder)
	var yaw0 := _cam_base.basis.get_euler().y
	for s in STILL_LIFE:
		var path := "res://assets/models/%s.glb" % s["model"]
		if not ResourceLoader.exists(path):
			push_warning("MenuBackdrop: missing model " + path)
			continue
		var n := (load(path) as PackedScene).instantiate() as Node3D
		holder.add_child(n)
		if s.get("pose", "") == "sit":
			_sit(n)
		n.global_position = _ground_point(s["at"])
		n.rotation = Vector3(deg_to_rad(s.get("tilt", 0.0)), yaw0 + deg_to_rad(s["yaw"]), 0.0)
		n.scale = Vector3.ONE * float(s["scale"])
		if not s.get("clean", false):
			for mi in n.find_children("*", "MeshInstance3D", true, false):
				(mi as MeshInstance3D).material_overlay = cover
	for d in DRIFTS:
		var mi := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radial_segments = 14
		sphere.rings = 7
		sphere.radius = 1.0
		sphere.height = 2.0
		mi.mesh = sphere
		mi.material_override = Art.snow_material()
		holder.add_child(mi)
		mi.global_position = _ground_point(d["at"])
		mi.rotation.y = yaw0
		mi.scale = d["size"]
	# A warm lamp glow over the still life, like the lantern light in the concept.
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.72, 0.42)
	glow.light_energy = 1.6
	glow.omni_range = 4.5
	holder.add_child(glow)
	glow.global_position = _ground_point(Vector3(0.55, 0.55, 2.6))


## Bends a Mixamo-rigged character (facing +X, standing) into the concept pose: sitting in the snow, legs out
## front with the left knee up, leaning back, arms down at the sides. Angles are turns in the model's own space.
const SIT_POSE := [
	["RightUpLeg", Vector3.BACK, 105.0], ["RightUpLeg", Vector3.UP, -18.0], ["RightLeg", Vector3.BACK, -25.0],
	["LeftUpLeg", Vector3.BACK, 125.0], ["LeftUpLeg", Vector3.UP, 18.0], ["LeftLeg", Vector3.BACK, -95.0],
	["RightFoot", Vector3.BACK, -10.0], ["LeftFoot", Vector3.BACK, -5.0],
	["Spine", Vector3.BACK, 22.0], ["Spine2", Vector3.BACK, 8.0], ["Head", Vector3.BACK, -4.0], ["Head", Vector3.UP, 8.0],
	["LeftArm", Vector3.RIGHT, -68.0], ["RightArm", Vector3.RIGHT, 68.0],
	["LeftForeArm", Vector3.UP, 20.0], ["RightForeArm", Vector3.UP, -20.0],
]


static func _sit(model: Node3D) -> void:
	var found := model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return
	var sk := found[0] as Skeleton3D
	for ap in model.find_children("*", "AnimationPlayer", true, false):
		ap.get_parent().remove_child(ap)   # a still pose: nothing may play over it
		ap.free()
	for step in SIT_POSE:
		var i := sk.find_bone("mixamorig_" + step[0])
		if i < 0:
			continue
		var turn := Basis(step[1], deg_to_rad(step[2]))
		var parent := _bone_basis(sk, sk.get_bone_parent(i))
		var want := turn * _bone_basis(sk, i)
		sk.set_bone_pose_rotation(i, (parent.inverse() * want).get_rotation_quaternion())


## A bone's rotation in skeleton space, from the local poses up the chain (the skeleton's own global pose cache
## is only refreshed when it is drawn, so it cannot be read between two turns).
static func _bone_basis(sk: Skeleton3D, i: int) -> Basis:
	var b := Basis.IDENTITY
	while i >= 0:
		b = Basis(sk.get_bone_pose_rotation(i)) * b
		i = sk.get_bone_parent(i)
	return b
