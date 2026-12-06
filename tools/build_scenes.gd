# Builds the art scenes in scenes/art/ from the processed models in assets/models/.
#   godot.sh 300 --headless --path ~/christmas-hackathon --script <abs path>/tools/build_scenes.gd [-- only=town,workshop]
# Re-run after any model changes. Hand edits to the generated .tscn files are overwritten.
extends SceneTree

const MD := "res://assets/models/"
const OUT := "res://scenes/art/"
const WS_ORIGIN := Vector3(0, 0, -26)     # workshop interior origin (floor centre) in the town
const WS_HALF := Vector2(7.0, 6.0)        # interior half size x, z
const WS_T := 0.35                        # wall thickness
const DOOR_W := 3.0
const DROSS_YAW := 0.0                    # the rigged Tripo model faces +X like the static one (checked in renders)

var only: Array = []


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("only="):
			only = a.substr(5).split(",")
	var jobs := {
		"hands": build_hands, "bucket": build_bucket, "town": build_town, "workshop": build_workshop,
		"snowplow": build_snowplow, "bulldozer": build_bulldozer, "sled": build_sled,
	}
	for k in jobs:
		if only.is_empty() or k in only:
			jobs[k].call()
	quit()


# ------------------------------------------------------------------ helpers

func glb(name: String) -> Node3D:
	var ps: PackedScene = load(MD + name + ".glb")
	assert(ps != null, "missing model " + name)
	var n: Node3D = ps.instantiate()
	return n


func add(parent: Node, n: Node, owner: Node, nm := "") -> Node:
	if nm != "":
		n.name = nm
	parent.add_child(n)
	n.owner = owner
	return n


func aabb_of(n: Node3D) -> AABB:
	var box := AABB()
	var first := true
	var stack := [[n, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var it = stack.pop_back()
		var node: Node = it[0]
		var t: Transform3D = it[1]
		if node is MeshInstance3D and node.mesh:
			var b: AABB = t * node.mesh.get_aabb()
			box = b if first else box.merge(b)
			first = false
		for c in node.get_children():
			if c is Node3D:
				stack.append([c, t * c.transform])
	return box


# Instance a glb inside a wrapper Node3D, scaled so that its size along `axis` (0 x, 1 y, 2 z) equals `size`,
# standing on y = 0 and centred in x/z. Returns the wrapper. collide: 0 none, else StaticBody box (shrunk by factor).
func fit(parent: Node, owner: Node, model: String, nm: String, size: float, axis: int, pos: Vector3,
		yaw_deg := 0.0, collide := 0.0) -> Node3D:
	var w := Node3D.new()
	add(parent, w, owner, nm)
	w.position = pos
	w.rotation_degrees.y = yaw_deg
	var inst := glb(model)
	var b := aabb_of(inst)
	var s := size / b.size[axis]
	inst.scale = Vector3.ONE * s
	var c := b.get_center()
	inst.position = Vector3(-c.x * s, -b.position.y * s, -c.z * s)
	add(w, inst, owner, "Model")
	if collide > 0.0:
		var body := StaticBody3D.new()
		add(w, body, owner, "Collision")
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(b.size.x * s * collide, b.size.y * s, b.size.z * s * collide)
		cs.shape = sh
		cs.position = Vector3(0, b.size.y * s / 2, 0)
		add(body, cs, owner, "Shape")
	return w


## Small decor (presents, the tree fence, canes, sacks) stops the player but not the machines: its collider goes on
## layer 32, which only the player's mask has. The machines plough past them as before.
func walk_only(w: Node3D) -> Node3D:
	var body := w.get_node_or_null("Collision") as StaticBody3D
	if body != null:
		body.collision_layer = 32
	return w


# Copy a glb's node tree into the scene as owned nodes (meshes embedded), so named parts are real children.
func flatten(src: Node, dst: Node, owner: Node, rename := {}) -> void:
	for c in src.get_children():
		var n: Node3D
		if c is MeshInstance3D:
			var m := MeshInstance3D.new()
			m.mesh = c.mesh.duplicate(true)
			n = m
		elif c is Node3D:
			n = Node3D.new()
		else:
			continue
		n.transform = c.transform
		add(dst, n, owner, rename.get(String(c.name), String(c.name)))
		flatten(c, n, owner, {})


func static_box(parent: Node, owner: Node, nm: String, size: Vector3, pos: Vector3, yaw_deg := 0.0) -> void:
	var body := StaticBody3D.new()
	add(parent, body, owner, nm)
	body.position = pos
	body.rotation_degrees.y = yaw_deg
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	add(body, cs, owner, "Shape")


func marker(parent: Node, owner: Node, nm: String, pos: Vector3, yaw_deg := 0.0) -> Marker3D:
	var m := Marker3D.new()
	add(parent, m, owner, nm)
	m.position = pos
	m.rotation_degrees.y = yaw_deg
	return m


func omni(parent: Node, owner: Node, nm: String, pos: Vector3, color: Color, energy: float, rng: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	add(parent, l, owner, nm)
	l.position = pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = rng
	l.omni_attenuation = 1.2
	return l


func tex_mat(path: String, uv_scale: Vector3) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(path)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	m.uv1_scale = uv_scale
	m.roughness = 1.0
	return m


func save(root: Node, file: String) -> void:
	var ps := PackedScene.new()
	var err := ps.pack(root)
	assert(err == OK)
	err = ResourceSaver.save(ps, OUT + file)
	print("SAVED ", OUT + file, " err=", err)
	root.free()


# ------------------------------------------------------------------ first-person viewmodels

func build_hands() -> void:
	for nm in ["hands_shovel", "hands_scraper", "hands_bucket", "hands_bucket_big", "hands_bucket_huge", "hands_empty"]:
		var root := Node3D.new()
		root.name = nm.to_pascal_case()
		var src := glb(nm)
		flatten(src, root, root)
		src.free()
		# viewmodels must not cast shadows onto the world
		for n in root.find_children("*", "MeshInstance3D", true, false):
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		save(root, nm + ".tscn")


## One bucket per upgrade level: bucket, bucket_big, bucket_huge (see Progress.bucket_look).
func build_bucket() -> void:
	for nm in ["bucket", "bucket_big", "bucket_huge"]:
		var root := Node3D.new()
		root.name = "Bucket"
		var src := glb(nm)
		flatten(src, root, root)
		src.free()
		save(root, nm + ".tscn")


# ------------------------------------------------------------------ machines (forward = -Z, like a Camera3D)

func machine(nm: String, body: String, length: float, lift: float, parts: String, hopper: String,
		hopper_pos: Vector3, seat: Vector3) -> void:
	var root := Node3D.new()
	root.name = nm
	var b := fit(root, root, body, "Body", length, 2, Vector3(0, lift, 0), 180.0)
	var turn := Node3D.new()   # parts are modelled facing +Z: copy them turned by 180 degrees
	var src := glb(parts)
	var tmp := Node3D.new()
	flatten(src, tmp, tmp, {"TrackL": "TrackR", "TrackR": "TrackL"})
	src.free()
	for c in tmp.get_children():
		var xf: Transform3D = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO) * c.transform
		tmp.remove_child(c)
		_own_tree(c, null)
		root.add_child(c)
		c.transform = xf
		_own_tree(c, root)
	tmp.free()
	var hs := glb(hopper)
	var htmp := Node3D.new()
	flatten(hs, htmp, htmp)
	hs.free()
	var hm: MeshInstance3D = htmp.get_child(0)
	htmp.remove_child(hm)
	hm.owner = null
	add(root, hm, root, "Hopper")
	hm.position = hopper_pos
	htmp.free()
	marker(root, root, "Seat", seat)
	save(root, nm.to_snake_case() + ".tscn")


func _own_tree(n: Node, owner: Node) -> void:
	n.owner = owner
	for c in n.get_children():
		_own_tree(c, owner)


func build_snowplow() -> void:
	machine("Snowplow", "snowplow_body", 2.4, 0.3, "snowplow_parts", "hopper_snowplow",
		Vector3(0, 0.78, 0.63), Vector3(0, 2.05, 0.45))


func build_bulldozer() -> void:
	machine("Bulldozer", "bulldozer_body", 3.6, 0.45, "bulldozer_parts", "hopper_bulldozer",
		Vector3(0, 1.1, 1.12), Vector3(0, 2.6, 0.1))


func build_sled() -> void:
	var root := Node3D.new()
	root.name = "Sled"
	var src := glb("sled")
	var model := Node3D.new()
	add(root, model, root, "Model")
	model.rotation_degrees.y = 180.0     # front faces -Z
	flatten(src, model, root)
	src.free()
	var hs := glb("hopper_sled")
	var htmp := Node3D.new()
	flatten(hs, htmp, htmp)
	hs.free()
	var hm: MeshInstance3D = htmp.get_child(0)
	htmp.remove_child(hm)
	hm.owner = null
	add(root, hm, root, "Hopper")
	hm.position = Vector3(0, 0.33, 0)
	htmp.free()
	marker(root, root, "TowPoint", Vector3(0, 0.35, -1.15))
	save(root, "sled.tscn")


# ------------------------------------------------------------------ town (environment pass)
# The square sits in a snowy valley: static snow terrain with rolling hills outside SnowArea, two rings of
# faceted snow-capped mountains, a fir forest and hillside houses with lit windows (MultiMesh), string lights,
# bunting, wreaths, market stalls, snowmen, chimney smoke, a round moon. Painted-snow scenery is drawn as
# MultiMeshInstance3D so the gameplay snow-cover overlay (applied to MeshInstance3D) skips it.

const TOWN_C := Vector2(0, 4)                      # centre of the valley (x, z)
const AREA := Rect2(-30, -18, 60, 50)              # SnowArea x/z rect
const CORE := Rect2(-33, -37, 66, 80)              # flat town floor; hills rise outside it
const WS_RECT := Rect2(-7.3, -32.4, 14.6, 12.8)    # workshop footprint (floor), terrain sinks under it
const BOUNDARY_R := 46.0
const MOON_DIR := Vector3(0.424, 0.53, -0.734)
const BULB_COLS := ["ffcf6a", "ffcf6a", "ffcf6a", "ffb84d", "f6e6cf", "cf4a44", "4e8f4c", "f0c85a"]

var noise_h := FastNoiseLite.new()
var noise_d := FastNoiseLite.new()
var bulbs: Array[Transform3D] = []
var bulb_cols: Array[Color] = []
var wires: Array[Transform3D] = []
var flags: Array[Transform3D] = []
var flag_cols: Array[Color] = []
var lrng := RandomNumberGenerator.new()


func rect_dist(x: float, z: float, r: Rect2) -> float:
	var dx := maxf(maxf(r.position.x - x, 0.0), x - r.end.x)
	var dz := maxf(maxf(r.position.y - z, 0.0), z - r.end.y)
	return sqrt(dx * dx + dz * dz)


func vhash(x: float, z: float) -> float:
	return fposmod(sin(x * 12.9898 + z * 78.233) * 43758.5453, 1.0)


func terrain_h(x: float, z: float) -> float:
	if WS_RECT.has_point(Vector2(x, z)):
		return -0.05
	var e := rect_dist(x, z, CORE)
	var r := Vector2(x, z).distance_to(TOWN_C)
	var n := noise_h.get_noise_2d(x, z) * 0.5 + 0.5
	var hills := smoothstep(3.0, 45.0, e) * (3.0 + 22.0 * n * n + 0.12 * maxf(0.0, e - 30.0))
	hills *= 1.0 - 0.5 * smoothstep(150.0, 205.0, r)
	hills += smoothstep(3.0, 30.0, e) * (vhash(x, z) - 0.5) * 0.8      # facet jitter
	var drift := (noise_d.get_noise_2d(x, z) * 0.5 + 0.5) * 0.5
	drift *= smoothstep(0.0, 3.0, rect_dist(x, z, AREA)) * smoothstep(1.0, 4.0, rect_dist(x, z, WS_RECT))
	return maxf(hills, 0.0) + drift + 0.015


func ground_min(x: float, z: float, rad: float) -> float:
	var m := terrain_h(x, z)
	for i in 6:
		var a := TAU * i / 6.0
		m = minf(m, terrain_h(x + cos(a) * rad, z + sin(a) * rad))
	return m


# mesh and its node transform from a glb (the first MeshInstance3D)
func glb_mesh(name: String) -> Array:
	var src := glb(name)
	var mi: MeshInstance3D = src.find_children("*", "MeshInstance3D", true, false)[0]
	var t := Transform3D.IDENTITY
	var n: Node = mi
	while n != src:
		t = (n as Node3D).transform * t
		n = n.get_parent()
	var m: Mesh = mi.mesh.duplicate(true)
	src.free()
	return [m, t]


func mm_node(parent: Node, owner: Node, nm: String, mesh: Mesh, xforms: Array, cols: Array = [],
		shadows := false) -> MultiMeshInstance3D:
	var mmi := MultiMeshInstance3D.new()
	mmi.set_script(load(OUT + "env_multimesh.gd"))
	var buf := PackedFloat32Array()
	for t in xforms:
		var tr: Transform3D = t
		for v in [tr.basis.x, tr.basis.y, tr.basis.z, tr.origin]:
			buf.append(v.x); buf.append(v.y); buf.append(v.z)
	mmi.set("mesh", mesh)
	mmi.set("xforms", buf)
	if not cols.is_empty():
		mmi.set("colors", PackedColorArray(cols))
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add(parent, mmi, owner, nm)
	mmi.add_to_group("scenery", true)
	return mmi


func faces_of(n: Node3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	var stack := [[n, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var it = stack.pop_back()
		var node: Node = it[0]
		var t: Transform3D = it[1]
		if node is MeshInstance3D and node.mesh:
			for p in (node.mesh as Mesh).get_faces():
				out.append(t * p)
		for c in node.get_children():
			if c is Node3D:
				stack.append([c, t * c.transform])
	return out


func ray_hit(faces: PackedVector3Array, from: Vector3, dir: Vector3) -> Variant:
	var best: Variant = null
	var bd := INF
	for i in range(0, faces.size(), 3):
		var h: Variant = Geometry3D.ray_intersects_triangle(from, dir, faces[i], faces[i + 1], faces[i + 2])
		if h != null:
			var d := from.distance_squared_to(h)
			if d < bd:
				bd = d
				best = h
	return best


func bulb_color() -> Color:
	return Color(BULB_COLS[lrng.randi() % BULB_COLS.size()])


func add_bulb(p: Vector3, col := Color(0, 0, 0, 0)) -> void:
	bulbs.append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * lrng.randf_range(0.85, 1.15)), p))
	bulb_cols.append(bulb_color() if col.a == 0.0 else col)


func add_wire(a: Vector3, b: Vector3) -> void:
	var d := b - a
	if d.length() < 0.01:
		return
	var up := Vector3.UP if absf(d.normalized().y) < 0.95 else Vector3.RIGHT
	var bas := Basis.looking_at(d, up).scaled(Vector3(1, 1, d.length()))
	wires.append(Transform3D(bas, (a + b) * 0.5))


# string of lights from a to b sagging by `sag` in the middle
func lights_span(a: Vector3, b: Vector3, sag: float, spacing := 0.55, wire := true) -> void:
	var n := maxi(2, int(a.distance_to(b) / spacing))
	var prev := a
	for i in range(n + 1):
		var t := float(i) / n
		var p := a.lerp(b, t) - Vector3.UP * sag * 4.0 * t * (1.0 - t)
		if wire and i > 0:
			add_wire(prev, p)
		if i > 0 and i < n or not wire:
			add_bulb(p - Vector3.UP * 0.07)
		prev = p


func lights_path(pts: Array, sag: float, spacing := 0.55) -> void:
	for i in pts.size() - 1:
		lights_span(pts[i], pts[i + 1], sag, spacing)


func bunting_span(a: Vector3, b: Vector3, sag: float, spacing := 0.7) -> void:
	var n := maxi(2, int(a.distance_to(b) / spacing))
	var dir := (b - a).normalized()
	var side := dir.cross(Vector3.UP).normalized()
	var cols := ["b02a31", "dca93a", "2f6b3a", "f6e6cf", "6e1620"]
	var prev := a
	for i in range(n + 1):
		var t := float(i) / n
		var p := a.lerp(b, t) - Vector3.UP * sag * 4.0 * t * (1.0 - t)
		if i > 0:
			add_wire(prev, p)
		if i > 0 and i < n:
			var bas := Basis(dir, Vector3.UP, side)
			flags.append(Transform3D(bas, p))
			flag_cols.append(Color(cols[i % cols.size()]))
		prev = p


func build_town() -> void:
	noise_h.seed = 3
	noise_h.frequency = 0.011
	noise_h.fractal_octaves = 3
	noise_d.seed = 8
	noise_d.frequency = 0.12
	lrng.seed = 2026
	bulbs.clear(); bulb_cols.clear(); wires.clear(); flags.clear(); flag_cols.clear()
	var root := Node3D.new()
	root.name = "Town"
	var o := root

	town_environment(root, o)

	# ground (cobblestones under the diggable snow) with collision at y = 0
	var ground := MeshInstance3D.new()
	add(root, ground, o, "Ground")
	var pm := PlaneMesh.new()
	pm.size = Vector2(AREA.size.x + 1.0, AREA.size.y + 1.0)
	ground.mesh = pm
	ground.position = Vector3(AREA.get_center().x, 0, AREA.get_center().y)
	ground.material_override = tex_mat("res://assets/textures/ground_cobble.png", Vector3(30, 25, 1))
	static_box(root, o, "GroundCollision", Vector3(480, 2, 480), Vector3(0, -1, 0))

	# markers
	marker(root, o, "PlayerSpawn", Vector3(0, 0, 10), 0.0)
	marker(root, o, "WorkshopDoor", WS_ORIGIN + Vector3(0, 0, WS_HALF.y + 2.6), 180.0)
	marker(root, o, "WorkshopInteriorOrigin", WS_ORIGIN)
	marker(root, o, "IntakeHatch", WS_ORIGIN + Vector3(WS_HALF.x + 2.4, 0, -2.0), -90.0)
	marker(root, o, "MachineParking", Vector3(11, 0, -15), 0.0)

	# diggable snow extent: x -30..30, z -18..32 (stops before the workshop door)
	var area := Area3D.new()
	add(root, area, o, "SnowArea")
	area.position = Vector3(0, 1.0, 7)
	var acs := CollisionShape3D.new()
	var abox := BoxShape3D.new()
	abox.size = Vector3(60, 2, 50)
	acs.shape = abox
	add(area, acs, o, "Shape")
	area.monitoring = false
	area.monitorable = false

	town_terrain(root, o)
	town_workshop_building(root, o)
	var props := Node3D.new()
	add(root, props, o, "Props")
	town_square(root, props, o)
	town_market_and_decor(root, props, o)
	town_skyline(root, o)
	town_forest(root, o)

	# all string lights, wires and bunting flags: three draw calls for the whole town
	var deco := Node3D.new()
	add(root, deco, o, "Garlands")
	var bm := SphereMesh.new()
	bm.radius = 0.085
	bm.height = 0.19
	bm.radial_segments = 6
	bm.rings = 3
	var bmat := ShaderMaterial.new()
	bmat.shader = load(OUT + "env_bulb.gdshader")
	bm.material = bmat
	mm_node(deco, o, "Bulbs", bm, bulbs, bulb_cols)
	var wm := BoxMesh.new()
	wm.size = Vector3(0.025, 0.025, 1.0)
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color("241c2b")
	wmat.roughness = 1.0
	wm.material = wmat
	mm_node(deco, o, "Wires", wm, wires)
	if not flags.is_empty():
		var fm := ArrayMesh.new()
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.24, 0, 0), Vector3(0, -0.46, 0), Vector3(0.24, 0, 0)])
		arr[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3(0, 0, 1), Vector3(0, 0, 1), Vector3(0, 0, 1)])
		fm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var fmat := StandardMaterial3D.new()
		fmat.vertex_color_use_as_albedo = true
		fmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		fmat.roughness = 1.0
		fm.surface_set_material(0, fmat)
		mm_node(deco, o, "Bunting", fm, flags, flag_cols)
	print("TOWN bulbs=", bulbs.size(), " wires=", wires.size(), " flags=", flags.size())
	save(root, "town.tscn")


func town_environment(root: Node3D, o: Node) -> void:
	var we := WorldEnvironment.new()
	add(root, we, o, "WorldEnvironment")
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = load(OUT + "night_sky.gdshader")
	sm.set_shader_parameter("moon_dir", MOON_DIR)
	sm.set_shader_parameter("draw_moon", false)
	sm.set_shader_parameter("horizon_color", Color("3b3a6e"))
	sm.set_shader_parameter("top_color", Color("141a33"))
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("5a6398")
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.1
	# depth fog: the town stays crisp, hills soften, the two mountain rings fade into the horizon in layers
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color("3b3a6e")
	env.fog_density = 0.72
	env.fog_depth_begin = 18.0
	env.fog_depth_end = 390.0
	env.fog_depth_curve = 1.9
	env.fog_sky_affect = 0.0
	env.glow_enabled = true
	env.glow_intensity = 0.85
	env.glow_bloom = 0.06
	env.glow_hdr_threshold = 0.85
	we.environment = env

	var moon := DirectionalLight3D.new()
	add(root, moon, o, "Moonlight")
	moon.light_color = Color("9aa3dc")
	moon.light_energy = 0.42
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 60.0
	moon.basis = Basis.looking_at(-MOON_DIR.normalized(), Vector3.UP)

	# the moon disc: 345 m away along the light direction, about 4 degrees wide, always round on screen
	var md := MeshInstance3D.new()
	add(root, md, o, "Moon")
	var q := QuadMesh.new()
	q.size = Vector2(34, 34)
	var mmat := ShaderMaterial.new()
	mmat.shader = load(OUT + "env_moon.gdshader")
	q.material = mmat
	md.mesh = q
	md.position = Vector3(TOWN_C.x, 0, TOWN_C.y) + MOON_DIR.normalized() * 345.0
	md.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	md.material_overlay = null
	md.add_to_group("scenery", true)


func town_terrain(root: Node3D, o: Node) -> void:
	var xs: Array[float] = []
	var zs: Array[float] = []
	var v := -205.0
	while v < -61.0:
		xs.append(v); zs.append(v); v += 6.0
	v = -61.0
	while v < 61.0:
		xs.append(v); v += 2.0
	v = 61.0
	while v <= 205.0:
		xs.append(v); v += 6.0
	v = -61.0
	while v < 71.0:
		zs.append(v); v += 2.0
	v = 71.0
	while v <= 211.0:
		zs.append(v); v += 6.0
	var hole := Rect2(AREA.position + Vector2(1, 1), AREA.size - Vector2(2, 2))
	var H := []
	for j in zs.size():
		var row := PackedFloat32Array()
		for i in xs.size():
			row.append(terrain_h(xs[i], zs[j]))
		H.append(row)
	var chunks := {}
	var col_faces := PackedVector3Array()
	for j in zs.size() - 1:
		for i in xs.size() - 1:
			var cx := (xs[i] + xs[i + 1]) * 0.5
			var cz := (zs[j] + zs[j + 1]) * 0.5
			if hole.has_point(Vector2(cx, cz)):
				continue
			if Vector2(cx, cz).distance_to(TOWN_C) > 214.0:
				continue
			var a := Vector3(xs[i], H[j][i], zs[j])
			var b := Vector3(xs[i + 1], H[j][i + 1], zs[j])
			var c := Vector3(xs[i + 1], H[j + 1][i + 1], zs[j + 1])
			var d := Vector3(xs[i], H[j + 1][i], zs[j + 1])
			var tris := [a, b, c, a, c, d] if vhash(cx, cz) < 0.5 else [a, b, d, b, c, d]   # clockwise from above = front
			var key := Vector2i(clampi(int((cx + 205.0) / 103.0), 0, 3), clampi(int((cz + 205.0) / 104.0), 0, 3))
			if not chunks.has(key):
				chunks[key] = PackedVector3Array()
			chunks[key].append_array(PackedVector3Array(tris))
			if Vector2(cx, cz).distance_to(TOWN_C) < 62.0:
				col_faces.append_array(PackedVector3Array(tris))
	var tm := ShaderMaterial.new()
	tm.shader = load(OUT + "env_snow_terrain.gdshader")
	tm.set_shader_parameter("snow_tex", load("res://assets/textures/snow_albedo.png"))
	var tn := Node3D.new()
	add(root, tn, o, "SnowTerrain")
	for key in chunks:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_smooth_group(-1)     # flat facets
		for p in chunks[key]:
			st.add_vertex(p)
		st.generate_normals()
		var mesh := st.commit()
		mesh.surface_set_material(0, tm)
		var mmi := mm_node(tn, o, "Chunk%d_%d" % [key.x, key.y], mesh, [Transform3D.IDENTITY], [], false)
	var body := StaticBody3D.new()
	add(root, body, o, "TerrainCollision")
	var cs := CollisionShape3D.new()
	var sh := ConcavePolygonShape3D.new()
	sh.set_faces(col_faces)
	cs.shape = sh
	add(body, cs, o, "Shape")
	# invisible fence around the valley: the player stays in the town
	var bnd := Node3D.new()
	add(root, bnd, o, "Boundary")
	var nseg := 24
	for k in nseg:
		var a0 := TAU * k / nseg
		var p := Vector3(TOWN_C.x + sin(a0) * BOUNDARY_R, 3.0, TOWN_C.y + cos(a0) * BOUNDARY_R)
		var w := 2.0 * BOUNDARY_R * tan(PI / nseg) + 0.6
		static_box(bnd, o, "Wall%d" % k, Vector3(w, 10.0, 0.5), p, rad_to_deg(a0))


func town_workshop_building(root: Node3D, o: Node) -> void:
	var shell := glb("workshop_shell")
	add(root, shell, o, "WorkshopBuilding")
	shell.position = WS_ORIGIN
	var hw := WS_HALF.x
	var hd := WS_HALF.y
	var wb := Node3D.new()
	add(root, wb, o, "WorkshopWalls")
	wb.position = WS_ORIGIN
	static_box(wb, o, "WallW", Vector3(WS_T, 5, 2 * hd + 2 * WS_T), Vector3(-(hw + WS_T / 2), 2.5, 0))
	static_box(wb, o, "WallE", Vector3(WS_T, 5, 2 * hd + 2 * WS_T), Vector3(hw + WS_T / 2, 2.5, 0))
	static_box(wb, o, "WallBack", Vector3(2 * hw + 2 * WS_T, 5, WS_T), Vector3(0, 2.5, -(hd + WS_T / 2)))
	var side := (2 * hw + 2 * WS_T - DOOR_W) / 2
	static_box(wb, o, "WallFrontL", Vector3(side, 5, WS_T + 0.2), Vector3(-(DOOR_W / 2 + side / 2), 2.5, hd + WS_T / 2))
	static_box(wb, o, "WallFrontR", Vector3(side, 5, WS_T + 0.2), Vector3(DOOR_W / 2 + side / 2, 2.5, hd + WS_T / 2))
	static_box(wb, o, "WallFrontTop", Vector3(DOOR_W, 1.6, WS_T), Vector3(0, 4.2, hd + WS_T / 2))
	static_box(wb, o, "Ceiling", Vector3(2 * hw + 1, 0.3, 2 * hd + 1), Vector3(0, 5.15, 0))
	static_box(wb, o, "Hatch", Vector3(1.2, 1.6, 1.9), Vector3(hw + WS_T + 0.5, 0.8, -2.0))
	# the doorway is wide enough for a machine: an invisible gate on the machines' own layer (16) keeps them out,
	# the player (mask 1|2|8) walks through it
	static_box(wb, o, "MachineGate", Vector3(DOOR_W + 0.6, 3.0, 0.6), Vector3(0, 1.5, hd + WS_T + 0.3))
	var gate := wb.get_node("MachineGate") as StaticBody3D
	gate.collision_layer = 16
	gate.collision_mask = 0
	omni(root, o, "DoorLight", WS_ORIGIN + Vector3(0, 4.6, hd + 1.4), Color("ffb84d"), 1.6, 9.0)

	# Drosselmeyer's shop front: name plaque over the door, hanging sign, wreath on the gable, door lanterns,
	# lights along the gable and the eave beam, chimney smoke
	var ext := Node3D.new()
	add(root, ext, o, "WorkshopFront")
	ext.position = WS_ORIGIN
	var oz := hd + WS_T            # front wall face
	var plaque := MeshInstance3D.new()
	add(ext, plaque, o, "NamePlaque")
	var pb := BoxMesh.new()
	pb.size = Vector3(3.5, 0.82, 0.1)
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color("6e1620")
	pmat.roughness = 1.0
	pb.material = pmat
	plaque.mesh = pb
	plaque.position = Vector3(0, 4.22, oz + 0.08)
	var pf := MeshInstance3D.new()
	add(ext, pf, o, "NamePlaqueFrame")
	var pfb := BoxMesh.new()
	pfb.size = Vector3(3.7, 1.0, 0.06)
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color("dca93a")
	gmat.roughness = 0.8
	pfb.material = gmat
	pf.mesh = pfb
	pf.position = Vector3(0, 4.22, oz + 0.04)
	var font: Font = sign_font()
	var nm := sign_label(ext, o, "NameText", "Drosselmeyer's Workshop", Vector3(0, 4.22, oz + 0.14), 0.0, font, 3.3)
	# hanging shop sign (real size: 1.95 m deep), mount on the wall at y 4.3; the board hangs below it
	var hs := fit(ext, o, "env_hanging_sign", "HangingSign", 1.95, 2, Vector3(5.9, 3.17, oz + 0.98), 0.0)
	for s in [-1, 1]:
		sign_label(hs, o, "SignText%d" % (s + 1), "Toys\n& Snow", Vector3(s * 0.06, 0.48, 0.12), 90.0 * s, font, 1.3)
	fit(ext, o, "env_wreath", "GableWreath", 1.3, 0, Vector3(0, 6.5, oz + 0.12), 0.0)
	for s in [-1, 1]:
		var lx: float = s * 2.15
		var br := MeshInstance3D.new()
		add(ext, br, o, "LanternBracket%d" % (s + 1))
		var bb := BoxMesh.new()
		bb.size = Vector3(0.08, 0.08, 0.5)
		var imat := StandardMaterial3D.new()
		imat.albedo_color = Color("17131c")
		bb.material = imat
		br.mesh = bb
		br.position = Vector3(lx, 3.05, oz + 0.25)
		fit(ext, o, "table_lantern", "DoorLantern%d" % (s + 1), 0.6, 1, Vector3(lx, 2.45, oz + 0.45), 0.0)
		walk_only(fit(ext, o, "candy_cane_big", "DoorCane%d" % (s + 1), 2.3, 1, Vector3(s * 3.0, 0, oz + 0.9), 90.0 - 90.0 * s, 0.85))
	# lights along the front roof edge (gable) and the eave beam
	var ox := hw + WS_T
	var zf := oz + 0.65
	var g := WS_ORIGIN
	lights_path([g + Vector3(-ox - 0.75, 4.55, zf), g + Vector3(0, 8.62, zf), g + Vector3(ox + 0.75, 4.55, zf)], 0.12, 0.5)
	lights_span(g + Vector3(-ox, 4.78, oz + 0.25), g + Vector3(-DOOR_W / 2 - 0.4, 4.78, oz + 0.25), 0.25, 0.5)
	lights_span(g + Vector3(DOOR_W / 2 + 0.4, 4.78, oz + 0.25), g + Vector3(ox, 4.78, oz + 0.25), 0.25, 0.5)
	# sacks and a sled of presents by the door
	walk_only(fit(ext, o, "env_sack", "Sack0", 0.95, 1, Vector3(-4.0, 0, oz + 0.55), 20.0, 0.85))
	walk_only(fit(ext, o, "env_sack", "Sack1", 0.8, 1, Vector3(-4.7, 0, oz + 0.9), -30.0, 0.85))
	walk_only(fit(ext, o, "env_sack", "Sack2", 0.85, 1, Vector3(4.3, 0, oz + 0.6), 60.0, 0.85))
	# chimney smoke (the chimney sits at Blender (-3.2, 2.5) in props.py: Godot (-3.2, top, -2.5))
	smoke(ext, o, "ChimneySmoke", Vector3(-3.2, 9.45, -2.5), 1.0)


func sign_font() -> Font:
	var v := FontVariation.new()
	v.base_font = load("res://ui/fonts/YoungSerif-Regular.ttf")
	v.fallbacks = [load("res://ui/fonts/PTSerif-Bold.ttf")]   # Young Serif has no Cyrillic
	return v


func sign_label(parent: Node, owner: Node, nm: String, text: String, pos: Vector3, yaw: float, font: Font,
		width_m: float) -> Label3D:
	var l := Label3D.new()
	l.set_script(load("res://scenes/art/sign_text.gd"))
	l.set("max_width", width_m)
	add(parent, l, owner, nm)
	l.text = text
	l.position = pos
	l.rotation_degrees.y = yaw
	if font:
		l.font = font
	l.font_size = 64
	l.pixel_size = width_m / (64.0 * 0.62 * maxf(6.0, float(text.split("\n")[0].length())))
	l.modulate = Color("f6e6cf")
	l.outline_size = 0
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	l.shaded = false
	l.double_sided = false
	l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	return l


func smoke(parent: Node, owner: Node, nm: String, pos: Vector3, scale_k: float) -> void:
	var p := CPUParticles3D.new()
	add(parent, p, owner, nm)
	p.position = pos
	p.amount = 14
	p.lifetime = 7.0
	p.preprocess = 7.0
	p.local_coords = false
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0) * scale_k
	var sm := ShaderMaterial.new()
	sm.shader = load(OUT + "env_smoke.gdshader")
	q.material = sm
	p.mesh = q
	p.direction = Vector3(0.25, 1, 0.1)
	p.spread = 12.0
	p.gravity = Vector3(0.35, 0.25, 0.1)
	p.initial_velocity_min = 0.7
	p.initial_velocity_max = 1.1
	p.damping_min = 0.05
	p.damping_max = 0.1
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.5))
	curve.add_point(Vector2(1, 2.6))
	p.scale_amount_curve = curve
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 0.9))
	grad.set_color(1, Color(1, 1, 1, 0.0))
	p.color_ramp = grad
	p.add_to_group("scenery", true)


func town_square(root: Node3D, props: Node3D, o: Node) -> void:
	# the big decorated Christmas tree: spiral of lights traced onto the model, a glowing star, presents
	var tree := fit(props, o, "christmas_tree", "ChristmasTree", 9.5, 1, Vector3(-9, 0, -6), 0.0, 0.35)
	omni(root, o, "TreeLight", Vector3(-9, 3.5, -3.2), Color("ffb84d"), 1.5, 11.0)
	var tf := faces_of(tree)
	var tb := aabb_of(tree)
	var top := tb.end.y
	var turns := 7.0
	var nb := 190
	for k in nb:
		var t := float(k) / nb
		var y := 0.9 + t * (top * 0.86 - 0.9)
		var a := t * turns * TAU
		var dir := Vector3(sin(a), 0, cos(a))
		var h: Variant = ray_hit(tf, Vector3(0, y, 0) + dir * 8.0, -dir)
		if h != null:
			add_bulb(tree.position + (h as Vector3) + dir * 0.06)
	for k in 70:   # a few loose bulbs between the spiral turns
		var y := lrng.randf_range(1.0, top * 0.82)
		var a := lrng.randf() * TAU
		var dir := Vector3(sin(a), 0, cos(a))
		var h: Variant = ray_hit(tf, Vector3(0, y, 0) + dir * 8.0, -dir)
		if h != null:
			add_bulb(tree.position + (h as Vector3) + dir * 0.06)
	var top_hit: Variant = ray_hit(tf, Vector3(0, top + 2.0, 0), Vector3.DOWN)
	var star_y: float = (top_hit as Vector3).y if top_hit != null else top
	fit(props, o, "env_star", "TreeStar", 1.25, 1, Vector3(-9, star_y - 0.3, -6), 0.0)
	var names := ["present_red", "present_green", "present_cream"]
	for i in 14:
		var a := TAU * i / 14.0 + lrng.randf_range(-0.15, 0.15)
		var r := lrng.randf_range(2.1, 3.4)
		walk_only(fit(props, o, names[i % 3], "TreePresent%d" % i, lrng.randf_range(0.42, 0.85), 0,
			Vector3(-9 + cos(a) * r, 0, -6 + sin(a) * r), lrng.randf_range(0, 360), 0.8))
	for i in 8:
		var a := TAU * i / 8.0
		walk_only(fit(props, o, "fence", "TreeFence%d" % i, 2.0, 0, Vector3(-9 + cos(a) * 4.6, 0, -6 + sin(a) * 4.6), -rad_to_deg(a) + 90.0, 0.9))

	# houses around the square, facing the centre (Tripo fronts face +X: yaw -90 turns them to +Z)
	var houses := [
		["house_a", Vector3(-24, 0, -10), 90.0], ["house_c", Vector3(-25, 0, 2), 90.0], ["house_b", Vector3(-24, 0, 15), 90.0],
		["house_b", Vector3(24, 0, -8), -90.0], ["candy_shop", Vector3(24, 0, 4), -90.0], ["house_a", Vector3(24, 0, 17), -90.0],
		["house_c", Vector3(-13, 0, 34), 180.0], ["house_b", Vector3(1, 0, 34), 180.0], ["house_a", Vector3(14, 0, 33), 180.0],
		["candy_shop", Vector3(-17, 0, -24), 0.0], ["house_c", Vector3(19, 0, -25), 0.0],
	]
	var heights := {"house_a": 8.5, "house_b": 10.0, "house_c": 7.5, "candy_shop": 6.5}
	var face_cache := {}
	var hi := 0
	for h in houses:
		var w := fit(props, o, h[0], "House%d_%s" % [hi, h[0]], heights[h[0]], 1, h[1], h[2] - 90.0, 0.9)
		if not face_cache.has(h[0]):
			face_cache[h[0]] = [faces_of(w), aabb_of(w)]
		house_lights(w, face_cache[h[0]][0], face_cache[h[0]][1], o, hi)
		hi += 1

	# lamp posts: 8 with real lights (GL Compatibility: max 8 lights per object), the rest glow only
	var lamps := [Vector3(-6, 0, 4), Vector3(6, 0, 4), Vector3(-6, 0, -12), Vector3(6, 0, -12), Vector3(-15, 0, 20), Vector3(15, 0, 20),
		Vector3(-18, 0, -6), Vector3(18, 0, -6), Vector3(0, 0, 26), Vector3(-4, 0, -17.5), Vector3(4, 0, -17.5)]
	for i in lamps.size():
		var yaw := 90.0 if lamps[i].x > 0 else -90.0
		var l := fit(props, o, "lamp_post", "LampPost%d" % i, 3.6, 1, lamps[i], yaw, 0.0)
		static_box(l, o, "Collision", Vector3(0.4, 3.6, 0.4), Vector3(0, 1.8, 0))
		if i < 6:
			var off := Vector3(-0.64, 2.95, 0).rotated(Vector3.UP, deg_to_rad(yaw))
			omni(root, o, "LampLight%d" % i, lamps[i] + off, Color("ffb84d"), 1.3, 9.0)
	# string lights between the posts (attached at the post tops) and from the tree top
	var tp := func(i: int) -> Vector3: return lamps[i] + Vector3(0, 3.5, 0)
	for pair in [[0, 1], [2, 3], [1, 3], [0, 4], [1, 5], [4, 8], [5, 8], [2, 9], [3, 10], [9, 10], [6, 2], [7, 3], [7, 1], [6, 0]]:
		lights_span(tp.call(pair[0]), tp.call(pair[1]), 0.9 if tp.call(pair[0]).distance_to(tp.call(pair[1])) > 9.0 else 0.5)
	var crown := Vector3(-9, top * 0.82, -6)
	for i in [0, 2, 6]:
		var dirv: Vector3 = (tp.call(i) - crown).normalized()
		lights_span(crown + Vector3(dirv.x, 0, dirv.z).normalized() * 0.9, tp.call(i), 0.5)
	# bunting, a little lower than the lights
	var bp := func(i: int) -> Vector3: return lamps[i] + Vector3(0, 3.15, 0)
	for pair in [[0, 1], [2, 3], [6, 2], [7, 3], [4, 8], [5, 8]]:
		bunting_span(bp.call(pair[0]), bp.call(pair[1]), 0.7)

	# a few snowy firs at the edges of the square, with trunk collision
	var close_firs := [
		["env_fir_a", Vector2(-28.5, -3.5), 1.0], ["env_fir_b", Vector2(-29.0, 9.0), 0.9], ["env_fir_a", Vector2(28.5, -2.0), 1.1],
		["env_fir_b", Vector2(29.0, 11.0), 0.85], ["env_fir_a", Vector2(-6.5, 37.5), 1.0], ["env_fir_b", Vector2(8.0, 37.5), 0.9],
		["env_fir_c", Vector2(-11.0, -21.5), 1.0], ["env_fir_c", Vector2(11.5, -21.8), 0.9], ["env_fir_c", Vector2(-20.5, 28.0), 0.9],
		["env_fir_c", Vector2(21.0, 27.5), 1.0], ["env_fir_b", Vector2(-27.0, 24.5), 0.8], ["env_fir_b", Vector2(27.5, -16.5), 0.8],
	]
	var groups := {}
	for f in close_firs:
		if not groups.has(f[0]):
			groups[f[0]] = []
		var p: Vector2 = f[1]
		var y := terrain_h(p.x, p.y) if not AREA.has_point(p) else 0.0
		groups[f[0]].append(Transform3D(Basis(Vector3.UP, lrng.randf() * TAU).scaled(Vector3.ONE * f[2]), Vector3(p.x, y - 0.1, p.y)))
		static_box(props, o, "FirTrunk%d" % close_firs.find(f), Vector3(0.7, 3.0, 0.7), Vector3(p.x, 1.5, p.y))
	for k in groups:
		var gm: Array = glb_mesh(k)
		var xs: Array = []
		for t in groups[k]:
			xs.append(t * gm[1])
		mm_node(props, o, "SquareFirs_" + k, gm[0], xs, [], true)


# Lights along the front roof edge of a Tripo house (traced on its mesh) and a wreath on the front.
# In the wrapper's local space the house front faces +X.
func house_lights(w: Node3D, faces: PackedVector3Array, b: AABB, o: Node, idx: int) -> void:
	var xf := w.transform
	var pts := []
	var n := 13
	for k in n:
		var z := lerpf(b.position.z + 0.25, b.end.z - 0.25, float(k) / (n - 1))
		var best: Variant = null
		var step := 0.0
		while step < b.size.x * 0.45 and best == null:
			var h: Variant = ray_hit(faces, Vector3(b.end.x - 0.1 - step, b.end.y + 3.0, z), Vector3.DOWN)
			if h != null and (h as Vector3).y > b.size.y * 0.38:
				best = h
			step += 0.35
		if best != null:
			pts.append(xf * ((best as Vector3) + Vector3(0.12, -0.08, 0)))
	if pts.size() >= 3:
		lights_path(pts, 0.1, 0.42)
	var hw: Variant = ray_hit(faces, Vector3(b.end.x + 5.0, b.size.y * 0.58, 0), Vector3.LEFT)
	if hw != null:
		var p: Vector3 = (hw as Vector3) + Vector3(0.12, 0, 0)
		var wr := fit(w.get_parent(), o, "env_wreath", "Wreath%d" % idx, 1.0, 0, xf * p, w.rotation_degrees.y + 90.0)
		wr.position.y -= 0.5    # fit() stands the model on its base: centre it on the hit point


func town_market_and_decor(root: Node3D, props: Node3D, o: Node) -> void:
	# Christmas market along the south edge, facing the square, with lights under the awnings
	var stalls := [Vector3(-11.5, 0, 27.6), Vector3(-5.8, 0, 27.6), Vector3(5.8, 0, 27.6), Vector3(11.5, 0, 27.6), Vector3(-17.4, 0, -0.5)]
	var yaws := [180.0, 180.0, 180.0, 180.0, 90.0]
	for i in stalls.size():
		var s := fit(props, o, "env_stall", "Stall%d" % i, 3.3, 0, stalls[i], yaws[i], 0.85)
		var bas := Basis(Vector3.UP, deg_to_rad(yaws[i]))
		# env_stall (tools/blender/props2.py): fir garland along the valance at z ~1.3, counter top at y 1.08
		var a: Vector3 = stalls[i] + bas * Vector3(-1.62, 2.6, 1.33)
		var b: Vector3 = stalls[i] + bas * Vector3(1.62, 2.6, 1.33)
		lights_span(a, b, 0.15, 0.36)
		fit(props, o, "table_lantern", "StallLantern%d" % i, 0.42, 1, stalls[i] + bas * Vector3(1.1, 1.08, 0.57), 0.0)
	omni(root, o, "MarketLight", Vector3(0, 3.2, 25.5), Color("ffb84d"), 1.3, 14.0)
	omni(root, o, "StallLight", Vector3(-15.8, 2.8, -0.5), Color("ffb84d"), 1.0, 7.0)

	# small decor: candy canes, lollipops, benches, presents, crates, snowmen, sleds of presents
	var deco := [
		["candy_cane_big", Vector3(-3, 0, 14), 2.2, 30.0], ["candy_cane_big", Vector3(9, 0, 12), 2.2, -60.0],
		["candy_cane_big", Vector3(-20.5, 0, 25.0), 2.4, 20.0], ["candy_cane_big", Vector3(20.5, 0, 24.5), 2.4, 160.0],
		["candy_cane_big", Vector3(-20.5, 0, -14.5), 2.4, -30.0], ["candy_cane_big", Vector3(20.5, 0, -12.5), 2.4, 200.0],
		["lollipop", Vector3(12, 0, -3), 2.6, 0.0], ["lollipop", Vector3(-14, 0, 9), 2.6, 45.0], ["lollipop", Vector3(16, 0, 26.0), 2.4, 10.0],
		["bench", Vector3(-6, 0, 1.5), 0.9, 90.0], ["bench", Vector3(6, 0, 1.5), 0.9, -90.0],
		["present_green", Vector3(10, 0, 8), 0.8, 20.0], ["present_red", Vector3(10.8, 0, 8.6), 0.6, 50.0],
		["present_cream", Vector3(9.4, 0, 8.9), 0.5, 10.0], ["present_red", Vector3(-8.2, 0, 25.4), 0.7, 25.0],
		["present_green", Vector3(-8.9, 0, 26.1), 0.55, -15.0], ["present_cream", Vector3(8.7, 0, 25.6), 0.6, 35.0],
		["crate", Vector3(-8, 0, -18), 1.0, 10.0], ["barrel", Vector3(-9.2, 0, -18.3), 0.9, 0.0],
		# behind the workshop's back corner: the side wall by the intake hatch stays free for the machines
		["crate", Vector3(9.2, 0, -33.4), 1.0, 0.0], ["crate", Vector3(9.2, 1.0, -33.4), 1.0, 25.0], ["barrel", Vector3(10.6, 0, -33.6), 0.9, 0.0],
		["env_snowman", Vector3(-15.5, 0, 21.5), 2.3, 150.0], ["env_snowman", Vector3(14.0, 0, 13.5), 2.1, -140.0],
		["env_snowman", Vector3(-19.5, 0, -12.0), 2.2, 60.0],
		["sled", Vector3(-12.8, 0, 22.6), 1.0, 120.0], ["sled", Vector3(18.6, 0, -11.0), 1.0, -40.0],
	]
	var di := 0
	for d in deco:
		var axis := 1 if d[0] in ["candy_cane_big", "lollipop", "barrel", "bench", "env_snowman"] else 0
		var size: float = d[2]
		if d[0] == "sled":
			axis = 2
			size = 2.2
		var w := fit(props, o, d[0], "Deco%d_%s" % [di, d[0]], size, axis, d[1], d[3], 0.85)
		if d[0] == "sled":
			var bas := Basis(Vector3.UP, deg_to_rad(d[3]))
			fit(props, o, "present_red", "SledPresent%dA" % di, 0.5, 0, d[1] + bas * Vector3(0.12, 0.42, -0.3), d[3] + 20.0)
			fit(props, o, "present_green", "SledPresent%dB" % di, 0.42, 0, d[1] + bas * Vector3(-0.1, 0.42, 0.35), d[3] - 10.0)
		di += 1


func town_skyline(root: Node3D, o: Node) -> void:
	var far := Node3D.new()
	add(root, far, o, "Skyline")
	var tower_y := ground_min(8, -72, 5.0)
	var tower := fit(far, o, "clock_tower", "ClockTower", 30.0, 1, Vector3(8, tower_y - 0.3, -72), -90.0, 0.0)
	clock_faces(tower, o)
	# a ring of Tripo houses just beyond the square, standing on the snow
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var far_spots: Array[Vector2] = [Vector2(8, -72)]
	for i in 18:
		var a := TAU * i / 18.0 + rng.randf_range(-0.06, 0.06)
		var r := rng.randf_range(52.0, 62.0)
		var p := Vector2(sin(a) * r, cos(a) * r) + TOWN_C
		if absf(p.x - 8) < 12 and p.y < -50:
			continue
		far_spots.append(p)
		var yaw := rad_to_deg(atan2(TOWN_C.x - p.x, TOWN_C.y - p.y))
		var m: String = ["house_a", "house_b", "house_c"][i % 3]
		fit(far, o, m, "FarHouse%d" % i, rng.randf_range(8.0, 12.0), 1, Vector3(p.x, ground_min(p.x, p.y, 3.5) - 0.2, p.y),
			yaw - 90.0 + rng.randf_range(-15, 15), 0.0)
	# hillside villages: simple houses with warm windows and snowy roofs (MultiMesh, 3 draw calls per type)
	var villages := [[200.0, 92.0, 7], [158.0, 112.0, 8], [95.0, 86.0, 6], [268.0, 88.0, 7], [38.0, 118.0, 7],
		[318.0, 104.0, 6], [0.0, 135.0, 6], [120.0, 132.0, 5], [235.0, 128.0, 6]]
	var kinds := ["env_far_house_a", "env_far_house_b", "env_far_house_c"]
	var chim := {"env_far_house_a": Vector3(-1.32, 8.25, -0.75), "env_far_house_b": Vector3(-1.01, 10.85, -0.69),
		"env_far_house_c": Vector3(-1.41, 9.25, -0.81)}
	var per_kind := {}
	var smoke_spots := []
	for v in villages:
		var ca := deg_to_rad(v[0])
		var cc: Vector2 = TOWN_C + Vector2(sin(ca), cos(ca)) * v[1]
		var placed := 0
		var tries := 0
		while placed < v[2] and tries < 80:
			tries += 1
			var p: Vector2 = cc + Vector2(rng.randf_range(-22, 22), rng.randf_range(-22, 22))
			var ok := true
			for q in far_spots:
				if p.distance_to(q) < 11.0:
					ok = false
					break
			if not ok:
				continue
			far_spots.append(p)
			placed += 1
			var k: String = kinds[rng.randi() % 3]
			var s := rng.randf_range(1.0, 1.35)
			var yaw := atan2(TOWN_C.x - p.x, TOWN_C.y - p.y) + rng.randf_range(-0.5, 0.5)
			var place := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), Vector3(p.x, ground_min(p.x, p.y, 3.5 * s) - 0.25, p.y))
			if not per_kind.has(k):
				per_kind[k] = []
			per_kind[k].append(place)
			smoke_spots.append([p.distance_to(TOWN_C), place * chim[k], s])
	for k in per_kind:
		var gm: Array = glb_mesh(k)
		var xs: Array = []
		for t in per_kind[k]:
			xs.append(t * gm[1])
		mm_node(far, o, "Village_" + k, gm[0], xs)
	smoke_spots.sort_custom(func(a, b): return a[0] < b[0])
	for i in mini(7, smoke_spots.size()):
		smoke(far, o, "VillageSmoke%d" % i, smoke_spots[i][1], 1.4 * smoke_spots[i][2])
	self.set_meta("far_spots", far_spots)
	# mountains: two faceted rings around the valley, fog layers them
	for m in ["env_mountains_mid", "env_mountains_far"]:
		var gm: Array = glb_mesh(m)
		mm_node(far, o, m.to_pascal_case(), gm[0], [Transform3D(Basis.IDENTITY, Vector3(TOWN_C.x, -1.0, TOWN_C.y)) * gm[1]])


## The tower's own painted dials have painted hands; a clock_face model (tools/blender/props2.py) covers each of the
## four, with moving Hour and Minute hands (game/finale.gd turns them). Dial centre: 57.6 % of the tower height,
## measured on the model; radius 2.1 m covers the painted ring.
const CLOCK_Y := 0.576
const CLOCK_SCALE := 2.1


func clock_faces(tower: Node3D, o: Node) -> void:
	var faces := faces_of(tower)
	var b := aabb_of(tower)
	var c := b.get_center()
	var yc := b.position.y + b.size.y * CLOCK_Y
	var r := 1.04 * CLOCK_SCALE
	var i := 0
	for d in [Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(-1, 0, 0)]:
		var side := Vector3.UP.cross(d)
		# the outermost surface under the whole dial, so the dial never sinks into the wall
		var out := -INF
		for sx in [-0.8, 0.0, 0.8]:
			for sy in [-0.8, 0.0, 0.8]:
				var from: Vector3 = Vector3(c.x, yc, c.z) + d * 20.0 + side * sx * r + Vector3.UP * sy * r
				var h: Variant = ray_hit(faces, from, -d)
				if h != null:
					out = maxf(out, ((h as Vector3) - c).dot(d))
		if out == -INF:
			push_warning("clock face %s: no wall found" % d)
			continue
		var face := glb("clock_face")
		add(tower, face, o, "ClockFace%d" % i)
		face.transform = Transform3D(Basis(side, Vector3.UP, d).scaled(Vector3.ONE * CLOCK_SCALE),
			Vector3(c.x, yc, c.z) + d * (out + 0.07 * CLOCK_SCALE))
		i += 1


func town_forest(root: Node3D, o: Node) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var fn := FastNoiseLite.new()
	fn.seed = 12
	fn.frequency = 0.02
	var avoid: Array = get_meta("far_spots") if has_meta("far_spots") else []
	var cell := 4.0
	var grid := {}
	var buckets := {}
	var count := 0
	for it in 9000:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf_range(44.0 * 44.0, 166.0 * 166.0))
		var p := TOWN_C + Vector2(sin(a), cos(a)) * r
		var near := r < 64.0
		var dens := fn.get_noise_2d(p.x, p.y) * 0.5 + 0.5
		if not near and dens < 0.42 + 0.12 * smoothstep(64.0, 190.0, r):
			continue
		var minsep := 3.4 if near else 4.6
		var clear := true
		for q in avoid:
			if p.distance_to(q) < (9.0 if (q as Vector2).distance_to(Vector2(8, -72)) < 1.0 else 7.5):
				clear = false
				break
		if not clear:
			continue
		var gk := Vector2i(floori(p.x / cell), floori(p.y / cell))
		for dx in range(-2, 3):
			for dz in range(-2, 3):
				for q in grid.get(gk + Vector2i(dx, dz), []):
					if p.distance_to(q) < minsep:
						clear = false
		if not clear:
			continue
		if not grid.has(gk):
			grid[gk] = []
		grid[gk].append(p)
		var kind: String
		if r > 105.0:
			kind = "env_fir_d"
		else:
			kind = ["env_fir_a", "env_fir_a", "env_fir_b", "env_fir_c"][rng.randi() % 4]
		var s := rng.randf_range(0.8, 1.35) * lerpf(1.0, 1.5, smoothstep(60.0, 180.0, r))
		var sector := int(fposmod(a + PI / 4, TAU) / (PI / 2)) % 4
		var key := "%s_%d" % [kind, sector]
		if not buckets.has(key):
			buckets[key] = []
		buckets[key].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s),
			Vector3(p.x, terrain_h(p.x, p.y) - 0.25, p.y)))
		count += 1
	var forest := Node3D.new()
	add(root, forest, o, "Forest")
	var meshes := {}
	for key in buckets:
		var kind: String = key.substr(0, key.rfind("_"))
		if not meshes.has(kind):
			meshes[kind] = glb_mesh(kind)
		var xs: Array = []
		for t in buckets[key]:
			xs.append(t * meshes[kind][1])
		mm_node(forest, o, key.to_pascal_case(), meshes[kind][0], xs, [], false)
	print("FOREST trees=", count, " multimeshes=", buckets.size())

# ------------------------------------------------------------------ workshop interior (origin = WorkshopInteriorOrigin)

func build_workshop() -> void:
	var root := Node3D.new()
	root.name = "Workshop"
	var o := root
	var hw := WS_HALF.x
	var hd := WS_HALF.y

	var floor := MeshInstance3D.new()
	add(root, floor, o, "Floor")
	var bm := BoxMesh.new()
	bm.size = Vector3(2 * hw, 0.1, 2 * hd)
	floor.mesh = bm
	floor.position = Vector3(0, -0.03, 0)
	floor.material_override = tex_mat("res://assets/textures/floorboards.png", Vector3(7, 6, 1))
	static_box(root, o, "FloorCollision", Vector3(2 * hw, 0.2, 2 * hd), Vector3(0, -0.08, 0))

	# conveyor along -Z into the furnace mouth
	var cx := 1.5
	var conv := Node3D.new()
	add(root, conv, o, "Conveyor")
	conv.position = Vector3(cx, 0, 0.9)
	var src := glb("conveyor")
	flatten(src, conv, o)
	src.free()
	var belt_src: MeshInstance3D = conv.get_node("Belt")
	conv.remove_child(belt_src)
	belt_src.owner = null
	add(root, belt_src, o, "ConveyorBelt")
	belt_src.position = conv.position + belt_src.position
	var bmat := ShaderMaterial.new()
	bmat.shader = load(OUT + "conveyor_belt.gdshader")
	bmat.set_shader_parameter("belt_texture", load("res://assets/textures/belt.png"))
	bmat.set_shader_parameter("scroll_speed", 0.0)
	belt_src.material_override = bmat
	static_box(root, o, "ConveyorCollision", Vector3(1.6, 0.95, 5.3), Vector3(cx, 0.475, 0.9 - 2.5))
	marker(root, o, "ConveyorStart", Vector3(cx, 0.95, 0.55))
	marker(root, o, "ConveyorEnd", Vector3(cx, 0.95, -4.15))

	# snow receiver furnace (Tripo, its own conveyor cut off by hand): front face at z = -4.1
	var rec := Node3D.new()
	add(root, rec, o, "SnowReceiver")
	var ri := glb("snow_receiver")
	var rb := aabb_of(ri)
	var rs := 3.6
	ri.scale = Vector3.ONE * rs
	ri.rotation_degrees.y = -90.0
	add(rec, ri, o, "Model")
	# model local: front at x = 0, mouth centre at local z = +0.108 (measured on the cut), bottom at rb.position.y
	rec.position = Vector3(cx + 0.108 * rs, -rb.position.y * rs, -4.1)
	static_box(root, o, "ReceiverCollision", Vector3(3.3, 3.4, 1.8), Vector3(cx + 0.39, 1.7, -5.0))
	omni(root, o, "FurnaceLight", Vector3(cx, 1.3, -3.4), Color("ef8a2b"), 2.4, 6.5)

	# Drosselmeyer behind his counter (left side), counter faces +X
	fit(root, o, "counter", "Counter", 3.4, 0, Vector3(-4.3, 0, -1.2), 90.0, 0.0)
	static_box(root, o, "CounterCollision", Vector3(1.0, 1.1, 3.6), Vector3(-4.3, 0.55, -1.2))
	var dm := "drosselmeyer_rigged" if ResourceLoader.exists(MD + "drosselmeyer_rigged.glb") else "drosselmeyer"
	var dr := fit(root, o, dm, "Drosselmeyer", 2.3, 1, Vector3(-5.5, 0, -1.2), DROSS_YAW, 0.0)
	dr.set_script(load(OUT + "play_idle.gd"))
	static_box(root, o, "DrosselmeyerCollision", Vector3(0.8, 2.2, 0.8), Vector3(-5.5, 1.1, -1.2))
	fit(root, o, "table_lantern", "CounterLantern", 0.55, 1, Vector3(-4.1, 1.05, -0.75), 20.0, 0.0)
	omni(root, o, "CounterLight", Vector3(-3.9, 1.5, -0.85), Color("ffb84d"), 1.5, 5.0)
	fit(root, o, "present_red", "CounterPresent", 0.4, 0, Vector3(-4.35, 1.05, 0.0), 15.0, 0.0)

	marker(root, o, "ShopCounter", Vector3(-2.7, 0, -1.2), 90.0)
	# shop view (like References/01): close over the counter, slightly to his left so he faces the camera,
	# turned right so he stands in the left third (the shop panel covers the right two thirds)
	var cam := marker(root, o, "ShopCamera", Vector3(-3.45, 1.9, -1.95))
	var head := Vector3(-5.5, 1.62, -1.2)
	var b := Basis.looking_at(head - cam.position, Vector3.UP)
	cam.basis = Basis(Vector3.UP, deg_to_rad(-43.0)) * b
	cam.set_meta("fov", 50.0)    # optional: a narrower lens frames him waist-up
	omni(root, o, "ShopFaceLight", Vector3(-4.1, 2.35, -0.7), Color("ffc06a"), 0.9, 3.5)

	# chalkboard with the exchange rate on the left wall
	var cb := Node3D.new()
	add(root, cb, o, "Chalkboard")
	# between the corner post (z = -4.6) and the left shelf (from z = -2.6): the 2.44 m board at 3/4 size fits
	cb.position = Vector3(-hw + 0.08, 2.35, -3.53)
	cb.rotation_degrees.y = 90.0
	cb.scale = Vector3.ONE * 0.75
	var csrc := glb("chalkboard")
	flatten(csrc, cb, o)
	csrc.free()
	var lbl := Label3D.new()
	add(cb, lbl, o, "RateLabel")
	lbl.position = Vector3(0, 0, 0.06)
	lbl.text = "RATE\n1 bucket = 10 acorns"
	lbl.font_size = 72
	lbl.pixel_size = 0.0027
	lbl.modulate = Color("f6e6cf")
	lbl.outline_size = 0
	lbl.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	lbl.width = 560
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.shaded = false

	# walls: windows, shelves, banner, gear, workbench, crates, barrels, presents, pipes
	fit(root, o, "window_interior", "WindowW", 1.6, 0, Vector3(-hw + 0.06, 2.6, 2.0), 90.0)
	fit(root, o, "window_interior", "WindowFL", 1.6, 0, Vector3(-4.4, 2.4, hd - 0.06), 180.0)
	fit(root, o, "window_interior", "WindowFR", 1.6, 0, Vector3(4.4, 2.4, hd - 0.06), 180.0)
	for n in ["WindowW", "WindowFL", "WindowFR"]:
		var wn: Node3D = root.get_node(n)
		wn.position.y = 1.6
	fit(root, o, "shelf", "ShelfBack", 2.4, 0, Vector3(-4.6, 0, -hd + 0.3), 0.0, 0.9)
	fit(root, o, "shelf", "ShelfRight", 2.4, 0, Vector3(hw - 0.3, 0, 1.0), -90.0, 0.9)
	fit(root, o, "banner", "Banner", 1.2, 0, Vector3(hw - 0.06, 1.8, -1.6), -90.0)
	var g := fit(root, o, "gear", "Gear", 1.8, 0, Vector3(5.0, 2.4, -hd + 0.15), 0.0)
	fit(root, o, "gear", "GearSmall", 1.0, 0, Vector3(3.95, 3.6, -hd + 0.2), 0.0)
	fit(root, o, "workbench", "Workbench", 2.4, 0, Vector3(hw - 0.55, 0, 3.8), -90.0, 0.9)
	fit(root, o, "pipe_set", "Pipe", 0.45, 0, Vector3(cx - 2.2, 0, -5.4), 0.0, 0.85)
	var stuff := [
		["crate", Vector3(5.4, 0, -3.6), 1.0, 10.0], ["crate", Vector3(5.6, 1.0, -3.7), 0.9, -15.0],
		["crate", Vector3(6.1, 0, -2.3), 0.9, 30.0], ["barrel", Vector3(4.3, 0, -4.9), 0.95, 0.0],
		["barrel", Vector3(6.2, 0, -0.6), 0.95, 0.0], ["crate", Vector3(-6.2, 0, 4.9), 1.0, 5.0],
		["barrel", Vector3(-6.3, 0, 3.6), 0.95, 0.0],
		["present_green", Vector3(-2.6, 0, -5.2), 0.8, 20.0], ["present_red", Vector3(-1.8, 0, -5.4), 0.6, -10.0],
		["present_cream", Vector3(-2.2, 0.0, -4.5), 0.45, 40.0],
	]
	var si := 0
	for s in stuff:
		var axis := 1 if s[0] == "barrel" else 0
		fit(root, o, s[0], "Prop%d_%s" % [si, s[0]], s[2], axis, s[1], s[3], 0.9)
		si += 1
	# hanging lanterns with warm lights
	var hang := [Vector3(-2.5, 3.6, 1.5), Vector3(3.5, 3.6, 2.0), Vector3(-1.0, 3.6, -3.5)]
	for i in hang.size():
		fit(root, o, "table_lantern", "HangingLantern%d" % i, 0.7, 1, hang[i], 0.0)
		omni(root, o, "LanternLight%d" % i, hang[i] + Vector3(0, 0.3, 0), Color("ffb84d"), 1.3, 8.0)

	workshop_dressing(root, o)
	marker(root, o, "WorkshopSpawn", Vector3(0, 0, hd - 1.5), 0.0)
	marker(root, o, "ExitDoor", Vector3(0, 0, hd - 0.2), 180.0)
	save(root, "workshop.tscn")


# ------------------------------------------------------------------ workshop dressing (environment pass)

var leaves: Array[Transform3D] = []
var leaf_cols: Array[Color] = []


func col_mat(hex: String, rough := 1.0, emit := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(hex)
	m.roughness = rough
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = Color(hex)
		m.emission_energy_multiplier = emit
	return m


func box_mesh(parent: Node, owner: Node, nm: String, size: Vector3, pos: Vector3, m: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	add(parent, mi, owner, nm)
	var b := BoxMesh.new()
	b.size = size
	b.material = m
	mi.mesh = b
	mi.position = pos
	mi.rotation_degrees = rot
	return mi


func pipe(parent: Node, owner: Node, nm: String, a: Vector3, b: Vector3, r: float, m: Material) -> void:
	var mi := MeshInstance3D.new()
	add(parent, mi, owner, nm)
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = a.distance_to(b)
	c.radial_segments = 8
	c.rings = 1
	c.material = m
	mi.mesh = c
	var d := (b - a).normalized()
	var up := Vector3.FORWARD if absf(d.y) > 0.95 else Vector3.UP
	var bas := Basis.looking_at(d, up)        # -Z along d
	mi.transform = Transform3D(bas * Basis(Vector3.RIGHT, -PI / 2), (a + b) * 0.5)   # cylinder Y -> along d


# fir garland: faceted green tufts along a sagging rope, with bulbs among them
func fir_garland(a: Vector3, b: Vector3, sag: float) -> void:
	var n := maxi(3, int(a.distance_to(b) / 0.16))
	var greens := ["1d4a2c", "2f6b3a", "12301f", "4e8f4c"]
	for i in range(n + 1):
		var t := float(i) / n
		var p := a.lerp(b, t) - Vector3.UP * sag * 4.0 * t * (1.0 - t)
		var s := lrng.randf_range(0.75, 1.2)
		var bas := Basis.from_euler(Vector3(lrng.randf() * TAU, lrng.randf() * TAU, lrng.randf() * TAU)).scaled(Vector3.ONE * s)
		leaves.append(Transform3D(bas, p + Vector3(lrng.randf_range(-0.04, 0.04), lrng.randf_range(-0.04, 0.04), 0)))
		leaf_cols.append(Color(greens[lrng.randi() % greens.size()]))
		if i % 3 == 1:
			add_bulb(p + Vector3(0, -0.09, 0.08))


# a long tool hung on a wall: its longest axis turned upright, flat against the wall (wall normal yaw)
func hang_tool(parent: Node, owner: Node, model: String, nm: String, length: float, pos: Vector3, yaw: float, tilt := 0.0) -> void:
	var w := Node3D.new()
	add(parent, w, owner, nm)
	w.position = pos
	w.rotation_degrees = Vector3(0, yaw, tilt)
	var inst := glb(model)
	var b := aabb_of(inst)
	var ax := 0
	for i in 3:
		if b.size[i] > b.size[ax]:
			ax = i
	var s := length / b.size[ax]
	var rot := Basis.IDENTITY
	if ax == 0:
		rot = Basis(Vector3.BACK, PI / 2)
	elif ax == 2:
		rot = Basis(Vector3.RIGHT, -PI / 2)
	var c := b.get_center()
	inst.transform = Transform3D(rot.scaled(Vector3.ONE * s), Vector3.ZERO)
	inst.position = -(inst.transform.basis * c)
	add(w, inst, owner, "Model")


func workshop_dressing(root: Node3D, o: Node) -> void:
	var hw := WS_HALF.x
	var hd := WS_HALF.y
	lrng.seed = 99
	bulbs.clear(); bulb_cols.clear(); wires.clear(); leaves.clear(); leaf_cols.clear()
	var d := Node3D.new()
	add(root, d, o, "Dressing")
	var wood_d := col_mat("55331f")
	var brass := col_mat("c08a26", 0.6)
	var crimson := col_mat("6e1620")
	var gold := col_mat("dca93a", 0.7)
	# ceiling beams and posts
	for z in [-4.6, -1.6, 1.4, 4.4]:
		box_mesh(d, o, "Beam%d" % int(z * 10), Vector3(2 * hw, 0.32, 0.36), Vector3(0, 4.62, z), wood_d)
	box_mesh(d, o, "RidgeBeam", Vector3(0.36, 0.32, 2 * hd), Vector3(0, 4.95, 0), wood_d)
	for x in [-hw + 0.2, hw - 0.2]:
		for z in [-4.6, 4.4]:
			box_mesh(d, o, "Post%d_%d" % [int(x), int(z)], Vector3(0.3, 4.6, 0.3), Vector3(x, 2.3, z), wood_d)
	# rug in front of the counter
	box_mesh(d, o, "Rug", Vector3(3.6, 0.02, 2.6), Vector3(-1.3, 0.025, 2.6), crimson)
	box_mesh(d, o, "RugBorder", Vector3(3.9, 0.015, 2.9), Vector3(-1.3, 0.02, 2.6), gold)

	# the receiver's name board, hung from the beam
	var sb := Node3D.new()
	add(d, sb, o, "ReceiverSign")
	sb.position = Vector3(1.5, 4.0, -4.35)
	box_mesh(sb, o, "Board", Vector3(3.0, 0.7, 0.1), Vector3.ZERO, col_mat("6e1620"))
	box_mesh(sb, o, "Frame", Vector3(3.2, 0.88, 0.06), Vector3(0, 0, -0.04), gold)
	for x in [-1.2, 1.2]:
		box_mesh(sb, o, "Chain%d" % int(x * 10), Vector3(0.04, 0.32, 0.04), Vector3(x, 0.5, 0), brass)
	var font: Font = sign_font()
	sign_label(sb, o, "Text", "Snow Receiver", Vector3(0, 0, 0.06), 0.0, font, 2.6)
	fit(sb, o, "gear", "SignGear", 0.55, 0, Vector3(0, 0.36, 0.02), 0.0)

	# pipes from the receiver up along the back wall and across the ceiling
	pipe(d, o, "PipeUp", Vector3(3.6, 0.0, -5.6), Vector3(3.6, 4.1, -5.6), 0.13, brass)
	pipe(d, o, "PipeAcross", Vector3(3.6, 4.1, -5.6), Vector3(-6.6, 4.1, -5.6), 0.13, brass)
	pipe(d, o, "PipeDown", Vector3(-6.6, 4.1, -5.6), Vector3(-6.6, 0.0, -5.6), 0.13, brass)
	pipe(d, o, "PipeThin", Vector3(-0.6, 3.6, -5.7), Vector3(-0.6, 0.0, -5.7), 0.07, col_mat("72758a", 0.6))
	for x in [3.6, -0.6, -6.6]:
		box_mesh(d, o, "Flange%d" % int(x * 10), Vector3(0.36, 0.12, 0.36), Vector3(x, 2.0, -5.6), gold)
	# gears on the back and east walls
	fit(d, o, "gear", "GearBackL", 1.4, 0, Vector3(-1.6, 2.0, -hd + 0.15), 0.0)
	fit(d, o, "gear", "GearBackL2", 0.8, 0, Vector3(-0.6, 2.95, -hd + 0.2), 0.0)
	fit(d, o, "gear", "GearEast", 1.2, 0, Vector3(hw - 0.15, 2.6, -3.5), -90.0)
	# a wall clock
	var clk := Node3D.new()
	add(d, clk, o, "WallClock")
	clk.position = Vector3(hw - 0.1, 3.3, -0.4)
	clk.rotation_degrees.y = -90.0
	var face := MeshInstance3D.new()
	add(clk, face, o, "Face")
	var cm := CylinderMesh.new()
	cm.top_radius = 0.42; cm.bottom_radius = 0.42; cm.height = 0.08; cm.radial_segments = 12
	cm.material = col_mat("f6e6cf")
	face.mesh = cm
	face.rotation_degrees.x = 90.0
	var rim := MeshInstance3D.new()
	add(clk, rim, o, "Rim")
	var rm := CylinderMesh.new()
	rm.top_radius = 0.5; rm.bottom_radius = 0.5; rm.height = 0.06; rm.radial_segments = 12
	rm.material = gold
	rim.mesh = rm
	rim.rotation_degrees.x = 90.0
	rim.position.z = -0.02
	box_mesh(clk, o, "HandH", Vector3(0.05, 0.26, 0.02), Vector3(0.05, 0.1, 0.06), col_mat("17131c"), Vector3(0, 0, -30))
	box_mesh(clk, o, "HandM", Vector3(0.04, 0.36, 0.02), Vector3(-0.07, 0.15, 0.07), col_mat("17131c"), Vector3(0, 0, 25))

	# tools on a pegboard over the workbench
	box_mesh(d, o, "Pegboard", Vector3(0.06, 1.7, 2.4), Vector3(hw - 0.05, 2.35, 3.8), col_mat("8c5a33"))
	hang_tool(d, o, "shovel", "WallShovel", 1.5, Vector3(hw - 0.2, 2.35, 3.1), -90.0, 8.0)
	hang_tool(d, o, "scraper", "WallScraper", 1.45, Vector3(hw - 0.2, 2.35, 3.85), -90.0, -6.0)
	hang_tool(d, o, "shovel", "WallShovel2", 1.3, Vector3(hw - 0.2, 2.3, 4.6), -90.0, 4.0)
	omni(d, o, "WorkbenchLight", Vector3(hw - 1.2, 2.6, 3.8), Color("ffb84d"), 1.0, 5.0)
	fit(d, o, "table_lantern", "WorkbenchLantern", 0.5, 1, Vector3(hw - 0.6, 1.0, 2.9), 0.0)

	# shelf with gifts behind Drosselmeyer, sacks, more crates and presents
	fit(d, o, "shelf", "ShelfLeft", 2.6, 0, Vector3(-hw + 0.3, 0, -1.3), 90.0, 0.9)
	var bits := [
		["env_sack", Vector3(-5.3, 0, 5.1), 0.9, 10.0], ["env_sack", Vector3(-4.6, 0, 5.35), 0.75, -40.0],
		["env_sack", Vector3(4.1, 0, -3.2), 0.85, 30.0], ["env_sack", Vector3(6.2, 0, 1.0 - 2.0), 0.8, 0.0],
		["crate", Vector3(-2.6, 0, -5.3), 0.75, -12.0], ["present_red", Vector3(-6.0, 1.0, 4.9), 0.45, 30.0],
		["present_green", Vector3(-6.2, 0.95, 3.6), 0.4, -20.0], ["present_cream", Vector3(5.5, 1.85, -3.6), 0.38, 10.0],
		["barrel", Vector3(2.6, 0, 5.2), 0.9, 0.0], ["crate", Vector3(3.6, 0, 5.3), 0.85, 20.0],
	]
	var bi := 0
	for b in bits:
		var axis := 1 if b[0] in ["env_sack", "barrel"] else 0
		fit(d, o, b[0], "Bit%d_%s" % [bi, b[0]], b[2], axis, b[1], b[3], 0.9 if b[1].y < 0.01 else 0.0)
		bi += 1
	# wreaths
	fit(d, o, "env_wreath", "WreathBack", 0.95, 0, Vector3(-3.6, 2.6, -hd + 0.12), 0.0)
	fit(d, o, "env_wreath", "WreathDoor", 0.9, 0, Vector3(0, 3.65, hd - 0.12), 180.0)
	# fir garlands with bulbs along the walls, under the beams
	fir_garland(Vector3(-hw + 0.25, 4.3, -hd + 0.2), Vector3(-0.5, 4.3, -hd + 0.2), 0.45)
	fir_garland(Vector3(-0.5, 4.3, -hd + 0.2), Vector3(hw - 0.25, 4.3, -hd + 0.2), 0.45)
	fir_garland(Vector3(-hw + 0.25, 4.3, hd - 0.2), Vector3(-1.8, 4.3, hd - 0.2), 0.5)
	fir_garland(Vector3(1.8, 4.3, hd - 0.2), Vector3(hw - 0.25, 4.3, hd - 0.2), 0.5)
	fir_garland(Vector3(-hw + 0.2, 4.3, -4.4), Vector3(-hw + 0.2, 4.3, 4.2), 0.6)
	fir_garland(Vector3(hw - 0.2, 4.3, -4.4), Vector3(hw - 0.2, 4.3, 4.2), 0.6)
	# string lights from beam to beam across the room
	lights_span(Vector3(-hw + 0.4, 4.4, -1.6), Vector3(hw - 0.4, 4.4, 1.4), 0.7, 0.45)
	lights_span(Vector3(-hw + 0.4, 4.4, 1.4), Vector3(hw - 0.4, 4.4, -1.6), 0.7, 0.45)
	lights_span(Vector3(-hw + 0.4, 4.4, 4.4), Vector3(hw - 0.4, 4.4, 4.4), 0.5, 0.45)

	var lm := SphereMesh.new()
	lm.radius = 0.13; lm.height = 0.2; lm.radial_segments = 5; lm.rings = 2
	var lmat := StandardMaterial3D.new()
	lmat.vertex_color_use_as_albedo = true
	lmat.roughness = 1.0
	lm.material = lmat
	mm_node(d, o, "GarlandLeaves", lm, leaves, leaf_cols)
	var bm := SphereMesh.new()
	bm.radius = 0.06; bm.height = 0.13; bm.radial_segments = 6; bm.rings = 3
	var bmat := ShaderMaterial.new()
	bmat.shader = load(OUT + "env_bulb.gdshader")
	bm.material = bmat
	mm_node(d, o, "Bulbs", bm, bulbs, bulb_cols)
	var wm := BoxMesh.new()
	wm.size = Vector3(0.02, 0.02, 1.0)
	wm.material = col_mat("241c2b")
	mm_node(d, o, "Wires", wm, wires)
	print("WORKSHOP bulbs=", bulbs.size(), " leaves=", leaves.size())
