class_name WorldManager
extends Node3D

# Living Cozy Hoffmann Plaza:
# - Ignitable buried street lamps (plaza literally lights up as you clear!)
# - Golden Blizzard swirling golden snowfall event (x2 nuts!)
# - Mischievous little loot mice (bonk with RMB Snowball or plow for +45 nuts!)
# - Buried Clockwork Gears (instant 100% Windup!) + 8 Holiday Gifts
# - Helper Snowmen + Midnight Fireworks + Night 2+ Prestige!

const SNOWFLAKE_COUNT := 260
const DIG_POOL_SIZE := 110
const STAR_COUNT := 140

var _snow: SnowField = null
var _player: Node3D = null
var _audio: Node = null
var _signals_connected: bool = false
var _time: float = 0.0

var _world_root: Node3D
var _dynamic_root: Node3D
var _env: Environment
var _tree_star: Node3D
var _lantern_lights: Array[OmniLight3D] = []
var _lantern_globes: Array[StandardMaterial3D] = []

# 4 buried ignitable street lamps: {light, globe_mat, halo, beacon, pos, lit}
var _buried_lamps: Array[Dictionary] = []

# Gifts, Clockwork Gears, Traps, Snowballs, Mice, Mouse King, Shockwaves, Santa, Grinch!
var _gift_nodes: Array[Dictionary] = []
var _gear_nodes: Array[Dictionary] = []
var _trap_nodes: Array[Dictionary] = []
var _snowballs: Array[Dictionary] = []
var _mice: Array[Dictionary] = []
var _mouse_spawn_cd: float = 8.0
var _king_node: Node3D = null
var _king_crowns_nodes: Array[Node3D] = []
var _king_pos: Vector3 = Vector3(0.0, 0.0, -5.5)
var _king_snow_cd: float = 3.8
var _king_hit_flash: float = 0.0
var _shockwaves: Array[Dictionary] = []

# Santa Sleigh Flyby & Falling Gift Drops
var _santa_node: Node3D = null
var _santa_t: float = 99.0
var _santa_drops_left: int = 0
var _santa_gifts: Array[Dictionary] = []

# Sneaky Green Grinch Cameo!
var _grinch_node: Node3D = null
var _grinch_heart: MeshInstance3D = null
var _grinch_pos: Vector3 = Vector3(-13.0, 0.0, -10.0)
var _grinch_hp: int = 3
var _grinch_state: String = "none" # "none" | "sneak" | "flee" | "redeemed"
var _grinch_t: float = 0.0

var _snowmen: Array[Dictionary] = []
var _smoke_puffs: Array[Dictionary] = []
var _dig_pool: Array[Dictionary] = []
var _dig_cursor: int = 0
var _remote_avatars: Dictionary = {}

# Falling snow MultiMesh
var _snow_mmi: MultiMeshInstance3D
var _snow_mmi_mat: StandardMaterial3D
var _snow_pos: PackedVector3Array = PackedVector3Array()
var _snow_spd: PackedFloat32Array = PackedFloat32Array()
var _snow_scl: PackedFloat32Array = PackedFloat32Array()

# Shared cached meshes & textures
var _tex_cobble: Texture2D
var _tex_facade: Texture2D
var _tex_roof: Texture2D
var _mesh_sphere: SphereMesh
var _mesh_box: BoxMesh
var _mat_snow: StandardMaterial3D
var _mat_ice: StandardMaterial3D
var _mat_gold: StandardMaterial3D
var _mat_spark: StandardMaterial3D
var _mat_wood_dark: StandardMaterial3D
var _mat_crimson: StandardMaterial3D
var _mat_pine: StandardMaterial3D
var _mat_steam: StandardMaterial3D
var _mat_mouse: StandardMaterial3D


func setup(p_snow: SnowField, p_player: Node3D, p_audio: Node) -> void:
	_snow = p_snow
	_player = p_player
	_audio = p_audio

	if _world_root == null:
		_init_resources()
		_world_root = Node3D.new()
		_world_root.name = "PlazaStatic"
		add_child(_world_root)

		_dynamic_root = Node3D.new()
		_dynamic_root.name = "PlazaDynamic"
		add_child(_dynamic_root)

		_build_environment()
		_build_plaza_ground()
		_build_christmas_tree()
		_build_fairytale_houses()
		_build_drosselmeyer_shop()
		_build_street_lanterns()
		_build_pine_forest()
		_build_falling_snow()
		_build_dig_pool()

	_rebuild_discoverables()
	_connect_signals()


func _connect_signals() -> void:
	if _signals_connected:
		return
	_signals_connected = true

	if _snow != null:
		_snow.gift_uncovered.connect(_on_gift_uncovered)
		_snow.lamp_uncovered.connect(_on_lamp_uncovered)
		_snow.gear_uncovered.connect(_on_gear_uncovered)
		_snow.trap_triggered_at.connect(_on_trap_triggered)
		_snow.trap_disarmed_at.connect(_on_trap_disarmed)
		_snow.ambush_triggered_at.connect(_on_ambush_triggered)

	GameState.cosmetic_changed.connect(_on_cosmetic_changed)
	GameState.snowman_requested.connect(_on_snowman_requested)
	GameState.blizzard_changed.connect(_on_blizzard_changed)
	GameState.mouse_king_spawned.connect(_on_mouse_king_spawned)
	GameState.mouse_king_defeated.connect(_on_mouse_king_defeated)
	GameState.santa_requested.connect(_start_santa_flyby)
	GameState.grinch_requested.connect(_spawn_grinch)
	GameState.fireworks_triggered.connect(_spawn_fireworks)
	GameState.night_started.connect(_on_night_started)
	GameState.reset_requested.connect(_on_reset_requested)

	Net.remote_pose.connect(_on_remote_pose)
	Net.remote_snowball.connect(_on_remote_snowball)
	Net.remote_emote.connect(_on_remote_emote)
	Net.remote_thawed.connect(_on_remote_thawed)
	Net.remote_left.connect(_on_remote_left)
	Net.remote_cell.connect(_on_remote_cell)


func _load_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null


func _init_resources() -> void:
	_tex_cobble = _load_tex("res://assets/textures/tex_cobble.png")
	_tex_facade = _load_tex("res://assets/textures/tex_wood_facade.png")
	_tex_roof = _load_tex("res://assets/textures/tex_roof_shingles.png")

	_mesh_sphere = SphereMesh.new()
	_mesh_sphere.radius = 1.0
	_mesh_sphere.height = 2.0
	_mesh_sphere.radial_segments = 10
	_mesh_sphere.rings = 6

	_mesh_box = BoxMesh.new()
	_mesh_box.size = Vector3.ONE

	_mat_snow = _make_mat(Color(0.80, 0.86, 0.94), 0.85)
	_mat_ice = _make_mat(Color(0.54, 0.84, 0.96), 0.16, 0.2, Color(0.38, 0.78, 0.96), 0.35)
	_mat_gold = _make_mat(Color(0.92, 0.73, 0.28), 0.30, 0.65, Color(1.0, 0.78, 0.26), 0.45)
	_mat_spark = _make_unshaded(Color(1.0, 0.88, 0.48))
	_mat_wood_dark = _make_mat(Color(0.24, 0.14, 0.09), 0.82)
	_mat_crimson = _make_mat(Color(0.76, 0.16, 0.22), 0.58)
	_mat_pine = _make_mat(Color(0.11, 0.26, 0.19), 0.88)
	_mat_steam = _make_unshaded(Color(0.92, 0.94, 0.98, 0.62), true)
	_mat_mouse = _make_mat(Color(0.46, 0.44, 0.52), 0.82)


func _make_mat(albedo: Color, rough: float = 0.8, metal: float = 0.0, emit: Color = Color.BLACK, emit_e: float = 0.0, alpha: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.roughness = rough
	m.metallic = metal
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = emit
		m.emission_energy_multiplier = emit_e
	if alpha:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


func _make_tex_mat(tex: Texture2D, tint: Color, uv_scale: Vector3, rough: float = 0.84) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.roughness = rough
	if tex != null:
		m.albedo_texture = tex
		m.uv1_scale = uv_scale
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	return m


func _make_unshaded(col: Color, alpha: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	if alpha:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


func _try_load_glb(model_name: String, scl: float = 1.0) -> Node3D:
	var path := "res://assets/models/%s.glb" % model_name
	if not ResourceLoader.exists(path):
		return null
	var res: Resource = load(path)
	if res is PackedScene:
		var inst: Node = (res as PackedScene).instantiate()
		if inst is Node3D:
			var n := inst as Node3D
			n.scale = Vector3.ONE * scl
			return n
	return null


func _add_mesh(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO, rot_deg: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE, shadows: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = scl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _cyl(r_top: float, r_bot: float, h: float, segs: int = 10) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = segs
	c.rings = 1
	return c


func _box(sz: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = sz
	return b


# ==============================================================================
# 1. COZY MIDNIGHT ENVIRONMENT & PLAZA ARCHITECTURE
# ==============================================================================

func _build_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.03, 0.05, 0.14)
	sky_mat.sky_horizon_color = Color(0.11, 0.14, 0.27)
	sky_mat.ground_bottom_color = Color(0.04, 0.05, 0.10)
	sky_mat.ground_horizon_color = Color(0.09, 0.12, 0.22)
	sky_mat.sky_curve = 0.22

	var sky := Sky.new()
	sky.sky_material = sky_mat

	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.24, 0.30, 0.48)
	_env.ambient_light_energy = 0.50
	_env.fog_enabled = true
	_env.fog_light_color = Color(0.11, 0.14, 0.25)
	_env.fog_density = 0.015
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC

	var we := WorldEnvironment.new()
	we.environment = _env
	_world_root.add_child(we)

	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.64, 0.76, 0.96)
	moon.light_energy = 0.58
	moon.shadow_enabled = true
	moon.shadow_blur = 1.6
	moon.rotation_degrees = Vector3(-44.0, 32.0, 0.0)
	_world_root.add_child(moon)

	_add_mesh(_world_root, _mesh_sphere, _make_unshaded(Color(1.0, 0.95, 0.78)), Vector3(-18.0, 26.0, -34.0), Vector3.ZERO, Vector3(2.2, 2.2, 2.2), false)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = STAR_COUNT
	var sm := BoxMesh.new()
	sm.size = Vector3(0.18, 0.18, 0.18)
	mm.mesh = sm
	for i in range(STAR_COUNT):
		var ang := float(i) * 2.39996
		var elev := 0.25 + fmod(float(i * 37), 100.0) / 140.0
		var dist := 46.0
		var sp := Vector3(cos(ang) * cos(elev) * dist, sin(elev) * dist + 6.0, sin(ang) * cos(elev) * dist)
		var sc := 0.55 + fmod(float(i * 19), 10.0) * 0.12
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * sc), sp))
	var stars := MultiMeshInstance3D.new()
	stars.multimesh = mm
	stars.material_override = _make_unshaded(Color(1.0, 0.96, 0.84, 0.9), true)
	stars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world_root.add_child(stars)


func _build_plaza_ground() -> void:
	var cobble_mat := _make_tex_mat(_tex_cobble, Color(0.86, 0.82, 0.78), Vector3(11.0, 11.0, 1.0), 0.88)
	_add_mesh(_world_root, _box(Vector3(33.0, 0.2, 33.0)), cobble_mat, Vector3(0.0, -0.11, 0.0), Vector3.ZERO, Vector3.ONE, false)

	var outer_snow := _make_mat(Color(0.42, 0.50, 0.68), 0.92)
	_add_mesh(_world_root, _box(Vector3(110.0, 0.2, 110.0)), outer_snow, Vector3(0.0, -0.22, 0.0), Vector3.ZERO, Vector3.ONE, false)

	var stone_mat := _make_mat(Color(0.32, 0.30, 0.34), 0.88)
	var iron_mat := _make_mat(Color(0.11, 0.12, 0.15), 0.5, 0.55)
	var curb_x := _box(Vector3(29.2, 0.42, 0.55))
	var curb_z := _box(Vector3(0.55, 0.42, 29.2))
	_add_mesh(_world_root, curb_x, stone_mat, Vector3(0.0, 0.18, -14.4))
	_add_mesh(_world_root, curb_x, stone_mat, Vector3(0.0, 0.18, 14.4))
	_add_mesh(_world_root, curb_z, stone_mat, Vector3(-14.4, 0.18, 0.0))
	_add_mesh(_world_root, curb_z, stone_mat, Vector3(14.4, 0.18, 0.0))

	var cap_x := _box(Vector3(29.0, 0.12, 0.48))
	var cap_z := _box(Vector3(0.48, 0.12, 29.0))
	_add_mesh(_world_root, cap_x, _mat_snow, Vector3(0.0, 0.43, -14.4), Vector3.ZERO, Vector3.ONE, false)
	_add_mesh(_world_root, cap_x, _mat_snow, Vector3(0.0, 0.43, 14.4), Vector3.ZERO, Vector3.ONE, false)
	_add_mesh(_world_root, cap_z, _mat_snow, Vector3(-14.4, 0.43, 0.0), Vector3.ZERO, Vector3.ONE, false)
	_add_mesh(_world_root, cap_z, _mat_snow, Vector3(14.4, 0.43, 0.0), Vector3.ZERO, Vector3.ONE, false)

	var post_mesh := _box(Vector3(0.45, 1.05, 0.45))
	for sx in [-14.4, -7.2, 0.0, 7.2, 14.4]:
		for sz in [-14.4, 14.4]:
			_add_mesh(_world_root, post_mesh, stone_mat, Vector3(sx, 0.52, sz))
			_add_mesh(_world_root, _mesh_sphere, _mat_gold, Vector3(sx, 1.15, sz), Vector3.ZERO, Vector3.ONE * 0.18, false)
	for sz in [-7.2, 0.0, 7.2]:
		for sx in [-14.4, 14.4]:
			_add_mesh(_world_root, post_mesh, stone_mat, Vector3(sx, 0.52, sz))
			_add_mesh(_world_root, _mesh_sphere, _mat_gold, Vector3(sx, 1.15, sz), Vector3.ZERO, Vector3.ONE * 0.18, false)
	_add_mesh(_world_root, _box(Vector3(28.8, 0.07, 0.07)), iron_mat, Vector3(0.0, 0.85, -14.4), Vector3.ZERO, Vector3.ONE, false)
	_add_mesh(_world_root, _box(Vector3(28.8, 0.07, 0.07)), iron_mat, Vector3(0.0, 0.85, 14.4), Vector3.ZERO, Vector3.ONE, false)
	_add_mesh(_world_root, _box(Vector3(0.07, 0.07, 28.8)), iron_mat, Vector3(-14.4, 0.85, 0.0), Vector3.ZERO, Vector3.ONE, false)
	_add_mesh(_world_root, _box(Vector3(0.07, 0.07, 28.8)), iron_mat, Vector3(14.4, 0.85, 0.0), Vector3.ZERO, Vector3.ONE, false)


func _build_christmas_tree() -> void:
	var root := Node3D.new()
	root.name = "GrandChristmasTree"
	root.position = SnowField.TREE_POS
	_world_root.add_child(root)

	var glb := _try_load_glb("tree", 1.2)
	if glb != null:
		root.add_child(glb)
	else:
		var plinth_mat := _make_mat(Color(0.36, 0.32, 0.34), 0.85)
		_add_mesh(root, _cyl(1.65, 1.85, 0.55, 8), plinth_mat, Vector3(0.0, 0.27, 0.0))
		_add_mesh(root, _cyl(1.72, 1.72, 0.12, 8), _mat_snow, Vector3(0.0, 0.57, 0.0), Vector3.ZERO, Vector3.ONE, false)
		_add_mesh(root, _cyl(0.28, 0.38, 1.5, 8), _mat_wood_dark, Vector3(0.0, 1.0, 0.0))

		var tiers := [
			{"y": 2.2, "r": 2.65, "h": 2.3},
			{"y": 3.7, "r": 2.15, "h": 2.1},
			{"y": 5.05, "r": 1.55, "h": 1.85},
			{"y": 6.15, "r": 0.95, "h": 1.45},
		]
		var bulb_warm := _make_unshaded(Color(1.0, 0.86, 0.42))
		var bulb_red := _make_unshaded(Color(1.0, 0.32, 0.30))
		var bulb_ice := _make_unshaded(Color(0.65, 0.92, 1.0))

		for t_idx in range(tiers.size()):
			var td: Dictionary = tiers[t_idx]
			var y: float = float(td["y"])
			var r: float = float(td["r"])
			var h: float = float(td["h"])
			_add_mesh(root, _cyl(0.08, r, h, 9), _mat_pine, Vector3(0.0, y, 0.0), Vector3(0.0, float(t_idx) * 20.0, 0.0))
			_add_mesh(root, _cyl(0.06, r * 0.52, h * 0.38, 9), _mat_snow, Vector3(0.0, y + h * 0.32, 0.0), Vector3(0.0, float(t_idx) * 20.0, 0.0), Vector3.ONE, false)
			var count := 10 - t_idx * 2
			for b in range(count):
				var a := (float(b) / float(count)) * TAU + float(t_idx) * 0.45
				var br := r * 0.82
				var by := y - h * 0.34 + sin(float(b) * 1.3) * 0.14
				var mat_b := bulb_warm if (b % 3 == 0) else (bulb_red if (b % 3 == 1) else bulb_ice)
				var sz := 0.13 if (b % 2 == 0) else 0.09
				_add_mesh(root, _mesh_sphere, mat_b, Vector3(cos(a) * br, by, sin(a) * br), Vector3.ZERO, Vector3.ONE * sz, false)

	_tree_star = Node3D.new()
	_tree_star.position = Vector3(0.0, 7.15, 0.0)
	root.add_child(_tree_star)
	var star_mat := _make_unshaded(Color(1.0, 0.90, 0.45))
	_add_mesh(_tree_star, _box(Vector3(0.55, 0.55, 0.16)), star_mat, Vector3.ZERO, Vector3(0.0, 0.0, 45.0), Vector3.ONE, false)
	_add_mesh(_tree_star, _box(Vector3(0.55, 0.55, 0.16)), star_mat, Vector3.ZERO, Vector3(0.0, 90.0, 45.0), Vector3.ONE, false)

	var tree_light := OmniLight3D.new()
	tree_light.light_color = Color(1.0, 0.74, 0.34)
	tree_light.light_energy = 1.45
	tree_light.omni_range = 12.5
	tree_light.omni_attenuation = 1.50
	tree_light.shadow_enabled = false
	tree_light.position = Vector3(0.0, 3.6, 0.0)
	root.add_child(tree_light)
	_lantern_lights.append(tree_light)


func _build_fairytale_houses() -> void:
	var specs: Array[Dictionary] = [
		{"pos": Vector3(-16.8, 0.0, -7.2), "rot": 88.0, "w": 5.2, "h": 4.2, "d": 4.6, "tint": Color(0.95, 0.90, 0.84)},
		{"pos": Vector3(-16.8, 0.0, 4.8),  "rot": 92.0, "w": 4.8, "h": 3.8, "d": 4.4, "tint": Color(0.90, 0.84, 0.80)},
		{"pos": Vector3(16.8, 0.0, -6.5),  "rot": -88.0, "w": 5.2, "h": 4.3, "d": 4.6, "tint": Color(0.96, 0.88, 0.82)},
		{"pos": Vector3(-6.8, 0.0, -16.8), "rot": 4.0,  "w": 5.6, "h": 4.6, "d": 4.8, "tint": Color(0.92, 0.86, 0.84)},
		{"pos": Vector3(6.8, 0.0, -16.8),  "rot": -4.0, "w": 5.4, "h": 4.4, "d": 4.6, "tint": Color(0.94, 0.89, 0.80)},
	]

	var roof_mat := _make_tex_mat(_tex_roof, Color(0.92, 0.84, 0.82), Vector3(2.4, 2.0, 1.0), 0.86)
	var win_glow := _make_unshaded(Color(1.0, 0.80, 0.38))
	var brick_mat := _make_mat(Color(0.46, 0.22, 0.18), 0.9)

	for idx in range(specs.size()):
		var sp: Dictionary = specs[idx]
		var w: float = float(sp["w"])
		var h: float = float(sp["h"])
		var d: float = float(sp["d"])

		var root := Node3D.new()
		root.position = sp["pos"]
		root.rotation_degrees = Vector3(0.0, float(sp["rot"]), 0.0)
		_world_root.add_child(root)

		var glb := _try_load_glb("house", 1.0)
		if glb != null:
			root.add_child(glb)
			continue

		var wall_mat := _make_tex_mat(_tex_facade, sp["tint"], Vector3(2.0, 1.5, 1.0), 0.86)
		_add_mesh(root, _box(Vector3(w, h, d)), wall_mat, Vector3(0.0, h * 0.5, 0.0))
		_add_mesh(root, _box(Vector3(w + 0.22, 0.55, d + 0.22)), _make_mat(Color(0.28, 0.25, 0.26), 0.9), Vector3(0.0, 0.27, 0.0))
		_add_mesh(root, _box(Vector3(w + 0.35, 0.22, d + 0.35)), _mat_wood_dark, Vector3(0.0, h - 0.05, 0.0))

		var r_rad := maxf(w, d) * 0.78
		_add_mesh(root, _cyl(0.08, r_rad, 2.8, 4), roof_mat, Vector3(0.0, h + 1.38, 0.0), Vector3(0.0, 45.0, 0.0))
		_add_mesh(root, _cyl(0.07, r_rad * 0.88, 2.3, 4), _mat_snow, Vector3(0.0, h + 1.68, 0.0), Vector3(0.0, 45.0, 0.0), Vector3.ONE, false)

		var chim_local := Vector3(w * 0.28, h + 2.1, -d * 0.14)
		_add_mesh(root, _box(Vector3(0.62, 1.6, 0.62)), brick_mat, chim_local)
		_add_mesh(root, _box(Vector3(0.76, 0.16, 0.76)), _mat_snow, chim_local + Vector3(0.0, 0.84, 0.0), Vector3.ZERO, Vector3.ONE, false)
		var chim_world := root.to_global(chim_local + Vector3(0.0, 1.0, 0.0))
		for s in range(4):
			var puff := _add_mesh(_dynamic_root, _mesh_sphere, _mat_steam, chim_world, Vector3.ZERO, Vector3.ONE * 0.25, false)
			_smoke_puffs.append({
				"node": puff,
				"origin": chim_world,
				"age": float(s) * 0.95,
				"life": 3.8,
				"drift": Vector3(0.28, 0.85, 0.12),
			})

		var zf := d * 0.5 + 0.04
		_add_framed_window(root, Vector3(-w * 0.26, h * 0.64, zf), Vector2(1.05, 1.15), win_glow)
		_add_framed_window(root, Vector3(w * 0.26, h * 0.64, zf), Vector2(1.05, 1.15), win_glow)
		_add_framed_window(root, Vector3(-w * 0.26, 1.35, zf), Vector2(0.95, 1.0), win_glow)

		_add_mesh(root, _box(Vector3(1.15, 2.0, 0.14)), _mat_wood_dark, Vector3(w * 0.22, 1.0, zf))
		_add_mesh(root, _box(Vector3(1.38, 0.18, 0.65)), roof_mat, Vector3(w * 0.22, 2.15, zf + 0.26), Vector3(14.0, 0.0, 0.0))
		_add_mesh(root, _mesh_sphere, _mat_gold, Vector3(w * 0.22 + 0.35, 1.05, zf + 0.10), Vector3.ZERO, Vector3.ONE * 0.08, false)


func _add_framed_window(parent: Node3D, pos: Vector3, sz: Vector2, glow_mat: Material) -> void:
	_add_mesh(parent, _box(Vector3(sz.x + 0.18, sz.y + 0.18, 0.10)), _mat_wood_dark, pos, Vector3.ZERO, Vector3.ONE, false)
	_add_mesh(parent, _box(Vector3(sz.x, sz.y, 0.12)), glow_mat, pos, Vector3.ZERO, Vector3.ONE, false)
	_add_mesh(parent, _box(Vector3(sz.x + 0.04, 0.08, 0.15)), _mat_wood_dark, pos, Vector3.ZERO, Vector3.ONE, false)
	_add_mesh(parent, _box(Vector3(0.08, sz.y + 0.04, 0.15)), _mat_wood_dark, pos, Vector3.ZERO, Vector3.ONE, false)
	_add_mesh(parent, _box(Vector3(sz.x + 0.26, 0.12, 0.24)), _mat_snow, pos + Vector3(0.0, -sz.y * 0.5 - 0.08, 0.07), Vector3.ZERO, Vector3.ONE, false)


func _build_drosselmeyer_shop() -> void:
	var root := Node3D.new()
	root.position = SnowField.SHOP_POS + Vector3(2.2, 0.0, 1.4)
	root.rotation_degrees = Vector3(0.0, -52.0, 0.0)
	_world_root.add_child(root)

	var glb := _try_load_glb("shop", 1.0)
	if glb != null:
		root.add_child(glb)
	else:
		var wall_mat := _make_tex_mat(_tex_facade, Color(0.95, 0.86, 0.76), Vector3(1.8, 1.4, 1.0), 0.84)
		var roof_mat := _make_tex_mat(_tex_roof, Color(0.96, 0.82, 0.78), Vector3(2.2, 2.0, 1.0), 0.84)
		var win_glow := _make_unshaded(Color(1.0, 0.84, 0.42))

		_add_mesh(root, _box(Vector3(5.2, 3.8, 4.2)), wall_mat, Vector3(0.0, 1.9, 0.0))
		_add_mesh(root, _cyl(0.08, 3.8, 2.4, 4), roof_mat, Vector3(0.0, 4.95, 0.0), Vector3(0.0, 45.0, 0.0))
		_add_mesh(root, _cyl(0.07, 3.3, 1.95, 4), _mat_snow, Vector3(0.0, 5.22, 0.0), Vector3(0.0, 45.0, 0.0), Vector3.ONE, false)
		_add_mesh(root, _box(Vector3(4.6, 0.16, 1.45)), _mat_crimson, Vector3(0.0, 2.55, 2.65), Vector3(18.0, 0.0, 0.0))
		_add_mesh(root, _box(Vector3(4.65, 0.12, 0.16)), _mat_gold, Vector3(0.0, 2.34, 3.32), Vector3.ZERO, Vector3.ONE, false)
		_add_framed_window(root, Vector3(-1.15, 1.35, 2.15), Vector2(1.7, 1.35), win_glow)
		_add_mesh(root, _cyl(0.52, 0.52, 0.12, 10), _mat_gold, Vector3(0.0, 3.35, 2.18), Vector3(90.0, 0.0, 0.0), Vector3.ONE, false)
		_add_mesh(root, _box(Vector3(1.15, 2.15, 0.14)), _mat_wood_dark, Vector3(1.25, 1.07, 2.14))
		_add_mesh(root, _box(Vector3(0.65, 0.85, 0.16)), win_glow, Vector3(1.25, 1.42, 2.15), Vector3.ZERO, Vector3.ONE, false)

	var shop_light := OmniLight3D.new()
	shop_light.light_color = Color(1.0, 0.72, 0.32)
	shop_light.light_energy = 1.50
	shop_light.omni_range = 11.5
	shop_light.omni_attenuation = 1.45
	shop_light.shadow_enabled = false
	shop_light.position = Vector3(0.0, 2.6, 3.5)
	root.add_child(shop_light)
	_lantern_lights.append(shop_light)


# ==============================================================================
# 2. STREET LANTERNS: 2 ALWAYS LIT + 4 BURIED UNLIT LAMPS PLAYER RESTORES!
# ==============================================================================

func _build_street_lanterns() -> void:
	var iron_mat := _make_mat(Color(0.11, 0.12, 0.16), 0.45, 0.6)
	_buried_lamps.clear()

	# 4 interactive buried lamps (start unlit -> burst to amber life when uncovered!)
	for lp in SnowField.BURIED_LAMPS:
		var lamp := Node3D.new()
		lamp.position = lp
		_world_root.add_child(lamp)

		_add_mesh(lamp, _cyl(0.18, 0.26, 0.55, 8), iron_mat, Vector3(0.0, 0.27, 0.0))
		_add_mesh(lamp, _cyl(0.07, 0.11, 3.2, 8), iron_mat, Vector3(0.0, 1.85, 0.0))
		var gmat := _make_unshaded(Color(0.28, 0.34, 0.46)) # Unlit frosty glass
		_add_mesh(lamp, _cyl(0.24, 0.16, 0.46, 6), gmat, Vector3(0.0, 3.55, 0.0), Vector3.ZERO, Vector3.ONE, false)
		_add_mesh(lamp, _cyl(0.03, 0.34, 0.28, 6), iron_mat, Vector3(0.0, 3.92, 0.0))
		var halo := _add_mesh(lamp, _mesh_sphere, _make_unshaded(Color(1.0, 0.78, 0.36, 0.22), true), Vector3(0.0, 3.55, 0.0), Vector3.ZERO, Vector3.ONE * 0.60, false)
		halo.visible = false
		# Gentle pulsing beacon near base showing this lamp needs clearing!
		var beacon := _add_mesh(lamp, _mesh_sphere, _make_unshaded(Color(0.55, 0.88, 1.0, 0.85), true), Vector3(0.0, 1.45, 0.0), Vector3.ZERO, Vector3.ONE * 0.16, false)

		var l := OmniLight3D.new()
		l.light_color = GameState.get_cosmetic_color()
		l.light_energy = 0.0
		l.omni_range = 13.0
		l.omni_attenuation = 1.50
		l.shadow_enabled = false
		l.position = Vector3(0.0, 3.4, 0.0)
		lamp.add_child(l)
		_lantern_lights.append(l)

		_buried_lamps.append({
			"light": l,
			"globe_mat": gmat,
			"halo": halo,
			"beacon": beacon,
			"pos": lp,
			"lit": false,
		})

	# 2 decorative always-lit entry lamps near spawn & east edge
	for ep in [Vector3(0.0, 0.0, 13.6), Vector3(12.5, 0.0, 0.0)]:
		var lamp := Node3D.new()
		lamp.position = ep
		_world_root.add_child(lamp)
		_add_mesh(lamp, _cyl(0.18, 0.26, 0.55, 8), iron_mat, Vector3(0.0, 0.27, 0.0))
		_add_mesh(lamp, _cyl(0.07, 0.11, 3.2, 8), iron_mat, Vector3(0.0, 1.85, 0.0))
		var gmat := _make_unshaded(Color(1.0, 0.84, 0.46))
		_lantern_globes.append(gmat)
		_add_mesh(lamp, _cyl(0.24, 0.16, 0.46, 6), gmat, Vector3(0.0, 3.55, 0.0), Vector3.ZERO, Vector3.ONE, false)
		_add_mesh(lamp, _cyl(0.03, 0.34, 0.28, 6), iron_mat, Vector3(0.0, 3.92, 0.0))
		_add_mesh(lamp, _mesh_sphere, _make_unshaded(Color(1.0, 0.78, 0.36, 0.22), true), Vector3(0.0, 3.55, 0.0), Vector3.ZERO, Vector3.ONE * 0.58, false)


func _reset_buried_lamps() -> void:
	for bl in _buried_lamps:
		bl["lit"] = false
		(bl["light"] as OmniLight3D).light_energy = 0.0
		(bl["globe_mat"] as StandardMaterial3D).albedo_color = Color(0.28, 0.34, 0.46)
		(bl["halo"] as MeshInstance3D).visible = false
		(bl["beacon"] as MeshInstance3D).visible = true


func _build_pine_forest() -> void:
	var dark_pine := _make_mat(Color(0.08, 0.19, 0.16), 0.92)
	var count := 28
	for i in range(count):
		var a := (float(i) / float(count)) * TAU + 0.11
		var rad := 21.5 + fmod(float(i * 7), 5.0) * 1.4
		var pos := Vector3(cos(a) * rad, 0.0, sin(a) * rad)
		var h_scl := 0.95 + fmod(float(i * 13), 10.0) * 0.09
		var pine := Node3D.new()
		pine.position = pos
		pine.scale = Vector3.ONE * h_scl
		_world_root.add_child(pine)

		_add_mesh(pine, _cyl(0.22, 0.32, 1.4, 6), _mat_wood_dark, Vector3(0.0, 0.7, 0.0), Vector3.ZERO, Vector3.ONE, false)
		_add_mesh(pine, _cyl(0.1, 2.2, 3.6, 7), dark_pine, Vector3(0.0, 2.8, 0.0), Vector3.ZERO, Vector3.ONE, false)
		_add_mesh(pine, _cyl(0.08, 1.65, 3.0, 7), dark_pine, Vector3(0.0, 4.9, 0.0), Vector3.ZERO, Vector3.ONE, false)
		_add_mesh(pine, _cyl(0.05, 1.05, 2.2, 7), _mat_snow, Vector3(0.0, 6.2, 0.0), Vector3.ZERO, Vector3.ONE, false)


func _build_falling_snow() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = SNOWFLAKE_COUNT
	var flake := BoxMesh.new()
	flake.size = Vector3(0.068, 0.068, 0.068)
	mm.mesh = flake

	_snow_pos.resize(SNOWFLAKE_COUNT)
	_snow_spd.resize(SNOWFLAKE_COUNT)
	_snow_scl.resize(SNOWFLAKE_COUNT)
	for i in range(SNOWFLAKE_COUNT):
		_snow_pos[i] = Vector3(randf_range(-17.0, 17.0), randf_range(0.5, 15.0), randf_range(-17.0, 17.0))
		_snow_spd[i] = randf_range(0.75, 1.65)
		_snow_scl[i] = randf_range(0.65, 1.35)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * _snow_scl[i]), _snow_pos[i]))

	_snow_mmi_mat = _make_unshaded(Color(0.95, 0.96, 1.0, 0.78), true)
	_snow_mmi = MultiMeshInstance3D.new()
	_snow_mmi.multimesh = mm
	_snow_mmi.material_override = _snow_mmi_mat
	_snow_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world_root.add_child(_snow_mmi)


func _build_dig_pool() -> void:
	_dig_pool.clear()
	for i in range(DIG_POOL_SIZE):
		var mi := _add_mesh(_dynamic_root, _mesh_sphere, _mat_snow, Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 0.1, false)
		mi.visible = false
		_dig_pool.append({
			"node": mi,
			"vel": Vector3.ZERO,
			"age": 99.0,
			"life": 0.6,
			"gravity": 9.5,
			"base_s": 0.12,
		})


# ==============================================================================
# 3. GIFTS, CLOCKWORK GEARS, MISCHIEVOUS MICE, SNOWMEN & FIREWORKS
# ==============================================================================

func _rebuild_discoverables() -> void:
	for g in _gift_nodes:
		if is_instance_valid(g["root"]): (g["root"] as Node).queue_free()
	_gift_nodes.clear()
	for gr in _gear_nodes:
		if is_instance_valid(gr["root"]): (gr["root"] as Node).queue_free()
	_gear_nodes.clear()
	for tr in _trap_nodes:
		if is_instance_valid(tr["root"]): (tr["root"] as Node).queue_free()
	_trap_nodes.clear()
	if _snow == null:
		return

	for item in _snow.gifts:
		var root := Node3D.new()
		root.position = item["pos"]
		_dynamic_root.add_child(root)
		var box_node := Node3D.new()
		root.add_child(box_node)
		var gcol: Color = item["color"]
		var box_mat := _make_mat(gcol, 0.45, 0.08, gcol, 0.18)
		_add_mesh(box_node, _box(Vector3(0.58, 0.50, 0.58)), box_mat, Vector3(0.0, 0.25, 0.0))
		_add_mesh(box_node, _box(Vector3(0.62, 0.52, 0.12)), _mat_gold, Vector3(0.0, 0.25, 0.0))
		_add_mesh(box_node, _box(Vector3(0.12, 0.52, 0.62)), _mat_gold, Vector3(0.0, 0.25, 0.0))
		_add_mesh(box_node, _mesh_sphere, _mat_gold, Vector3(0.0, 0.56, 0.0), Vector3.ZERO, Vector3(0.18, 0.12, 0.18), false)
		var glint := _add_mesh(root, _mesh_sphere, _mat_spark, Vector3(0.0, 1.35, 0.0), Vector3.ZERO, Vector3.ONE * 0.11, false)
		_gift_nodes.append({"item": item, "root": root, "box": box_node, "glint": glint, "popped": false, "pop_t": 0.0})

	for gr in _snow.gears:
		var root := Node3D.new()
		root.position = gr["pos"]
		_dynamic_root.add_child(root)
		var wheel := _add_mesh(root, _cyl(0.32, 0.32, 0.09, 8), _mat_gold, Vector3(0.0, 0.35, 0.0), Vector3(90.0, 0.0, 0.0), Vector3.ONE, false)
		_gear_nodes.append({"item": gr, "root": root, "wheel": wheel})

	# Hidden Frost Mousetraps: crimson warning glint peeks out when snow gets shallow!
	var trap_red := _make_unshaded(Color(1.0, 0.24, 0.26))
	var iron_m := _make_mat(Color(0.22, 0.24, 0.30), 0.4, 0.6)
	for tr in _snow.traps:
		var root := Node3D.new()
		root.position = tr["pos"]
		_dynamic_root.add_child(root)
		_add_mesh(root, _box(Vector3(0.56, 0.08, 0.42)), _mat_wood_dark, Vector3(0.0, 0.05, 0.0), Vector3.ZERO, Vector3.ONE, false)
		_add_mesh(root, _box(Vector3(0.46, 0.06, 0.06)), iron_m, Vector3(0.0, 0.12, 0.0), Vector3.ZERO, Vector3.ONE, false)
		var glint := _add_mesh(root, _mesh_sphere, trap_red, Vector3(0.0, 0.65, 0.0), Vector3.ZERO, Vector3.ONE * 0.11, false)
		glint.visible = false
		_trap_nodes.append({"item": tr, "root": root, "glint": glint})


func _spawn_mischievous_mouse(custom_pos: Variant = null) -> void:
	var max_m := 5 if (GameState.blizzard_active or GameState.king_active) else (4 if GameState.cleared_ratio > 0.35 else 3)
	if _mice.size() >= max_m:
		return
	var pos: Vector3
	if custom_pos is Vector3:
		pos = custom_pos
	else:
		var ang := randf() * TAU
		pos = Vector3(cos(ang) * 11.8, 0.0, sin(ang) * 11.8)
	var m := Node3D.new()
	m.position = pos
	_dynamic_root.add_child(m)

	var roles := ["piler", "pickpocket", "lamp_saboteur", "pickpocket"]
	var role: String = roles[randi() % roles.size()]
	var sack_mat := _mat_gold if role == "pickpocket" else (_mat_ice if role == "lamp_saboteur" else _mat_crimson)

	_add_mesh(m, _mesh_sphere, _mat_mouse, Vector3(0.0, 0.28, 0.0), Vector3.ZERO, Vector3(0.30, 0.26, 0.40))
	_add_mesh(m, _mesh_sphere, _mat_mouse, Vector3(0.0, 0.38, 0.34), Vector3.ZERO, Vector3(0.20, 0.18, 0.24))
	_add_mesh(m, _mesh_sphere, _mat_mouse, Vector3(-0.16, 0.54, 0.28), Vector3.ZERO, Vector3(0.12, 0.12, 0.05), false)
	_add_mesh(m, _mesh_sphere, _mat_mouse, Vector3(0.16, 0.54, 0.28), Vector3.ZERO, Vector3(0.12, 0.12, 0.05), false)
	# Angry glowing little eyes
	var red_eye := _make_unshaded(Color(1.0, 0.28, 0.28))
	_add_mesh(m, _mesh_sphere, red_eye, Vector3(-0.08, 0.42, 0.52), Vector3.ZERO, Vector3.ONE * 0.04, false)
	_add_mesh(m, _mesh_sphere, red_eye, Vector3(0.08, 0.42, 0.52), Vector3.ZERO, Vector3.ONE * 0.04, false)
	_add_mesh(m, _mesh_sphere, sack_mat, Vector3(0.0, 0.54, -0.10), Vector3.ZERO, Vector3(0.24, 0.26, 0.24))
	_add_mesh(m, _mesh_sphere, _mat_gold, Vector3(0.0, 0.76, -0.10), Vector3.ZERO, Vector3.ONE * 0.08, false)
	# Armor/HP indicator orb (hides after 1st hit so player sees mouse is hurt!)
	var hp_pip := _add_mesh(m, _mesh_sphere, _make_unshaded(Color(1.0, 0.35, 0.35)), Vector3(0.0, 0.96, 0.0), Vector3.ZERO, Vector3.ONE * 0.09, false)

	_mice.append({
		"node": m,
		"hp_pip": hp_pip,
		"hp": 2,
		"pos": pos,
		"target": Vector3(randf_range(-8.0, 8.0), 0.0, randf_range(-8.0, 8.0)),
		"role": role,
		"stolen": 0,
		"action_cd": 1.8,
		"hit_cd": 0.0,
		"bonked": false,
		"bonk_vel": Vector3.ZERO,
		"bonk_t": 0.0,
		"hop": randf() * TAU,
	})


# ==============================================================================
# CHRISTMAS CAMEOS: SANTA'S SLEIGH + RUDOLPH & SNEAKY GREEN GRINCH!
# ==============================================================================

func _start_santa_flyby() -> void:
	if _santa_node != null and is_instance_valid(_santa_node):
		_santa_node.queue_free()
	_santa_node = Node3D.new()
	_santa_node.name = "SantaSleigh"
	_dynamic_root.add_child(_santa_node)

	# Crimson & gold Santa sleigh
	_add_mesh(_santa_node, _box(Vector3(1.5, 0.7, 2.4)), _mat_crimson, Vector3(0.0, 0.0, 0.0), Vector3.ZERO, Vector3.ONE, false)
	_add_mesh(_santa_node, _box(Vector3(1.56, 0.14, 2.5)), _mat_gold, Vector3(0.0, 0.38, 0.0), Vector3.ZERO, Vector3.ONE, false)
	_add_mesh(_santa_node, _box(Vector3(0.10, 0.10, 3.0)), _mat_gold, Vector3(-0.72, -0.45, 0.1), Vector3.ZERO, Vector3.ONE, false)
	_add_mesh(_santa_node, _box(Vector3(0.10, 0.10, 3.0)), _mat_gold, Vector3(0.72, -0.45, 0.1), Vector3.ZERO, Vector3.ONE, false)
	# Santa Claus with white beard & festive red hat!
	_add_mesh(_santa_node, _mesh_sphere, _mat_crimson, Vector3(0.0, 0.65, -0.15), Vector3.ZERO, Vector3(0.45, 0.48, 0.42), false)
	_add_mesh(_santa_node, _mesh_sphere, _mat_snow, Vector3(0.0, 1.05, 0.08), Vector3.ZERO, Vector3(0.28, 0.25, 0.25), false)
	_add_mesh(_santa_node, _cyl(0.04, 0.24, 0.45, 7), _mat_crimson, Vector3(0.0, 1.38, -0.04), Vector3(-15.0, 0.0, 0.0), Vector3.ONE, false)
	# Reindeer Rudolph ahead with bright glowing RED nose!
	var deer_m := _make_mat(Color(0.52, 0.30, 0.16), 0.8)
	var rudolph_nose := _make_unshaded(Color(1.0, 0.12, 0.16))
	_add_mesh(_santa_node, _box(Vector3(0.55, 0.55, 1.2)), deer_m, Vector3(0.0, 0.0, 2.9), Vector3.ZERO, Vector3.ONE, false)
	_add_mesh(_santa_node, _mesh_sphere, deer_m, Vector3(0.0, 0.52, 3.55), Vector3.ZERO, Vector3(0.28, 0.26, 0.34), false)
	_add_mesh(_santa_node, _mesh_sphere, rudolph_nose, Vector3(0.0, 0.52, 3.92), Vector3.ZERO, Vector3.ONE * 0.14, false)
	# Warm sleigh headlight
	var sl := OmniLight3D.new()
	sl.light_color = Color(1.0, 0.86, 0.45)
	sl.light_energy = 2.2
	sl.omni_range = 16.0
	sl.shadow_enabled = false
	_santa_node.add_child(sl)

	_santa_t = 0.0
	_santa_drops_left = 3
	if _audio != null and _audio.has_method("play_sleigh_bells"):
		_audio.call("play_sleigh_bells")


func _spawn_santa_drop(from_pos: Vector3) -> void:
	var g := Node3D.new()
	g.position = from_pos
	_dynamic_root.add_child(g)
	_add_mesh(g, _box(Vector3(0.62, 0.56, 0.62)), _mat_crimson, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false)
	_add_mesh(g, _box(Vector3(0.66, 0.58, 0.14)), _mat_gold, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false)
	_add_mesh(g, _box(Vector3(0.14, 0.58, 0.66)), _mat_gold, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false)
	# Cute snowy parachute canopy above falling gift!
	var chute := _add_mesh(g, _mesh_sphere, _mat_snow, Vector3(0.0, 1.05, 0.0), Vector3.ZERO, Vector3(0.75, 0.35, 0.75), false)
	var beacon := _add_mesh(g, _cyl(0.06, 0.06, 3.2, 6), _make_unshaded(Color(1.0, 0.88, 0.42, 0.45), true), Vector3(0.0, 1.6, 0.0), Vector3.ZERO, Vector3.ONE, false)
	beacon.visible = false
	_santa_gifts.append({"node": g, "chute": chute, "beacon": beacon, "pos": from_pos, "landed": false, "age": 0.0})


func _spawn_grinch() -> void:
	if _grinch_node != null and is_instance_valid(_grinch_node):
		return
	var ang := randf() * TAU
	_grinch_pos = Vector3(cos(ang) * 12.6, 0.0, sin(ang) * 12.6)
	_grinch_hp = 3
	_grinch_state = "sneak"
	_grinch_t = 0.0

	_grinch_node = Node3D.new()
	_grinch_node.name = "SneakyGrinch"
	_grinch_node.position = _grinch_pos
	_dynamic_root.add_child(_grinch_node)

	var green_fur := _make_mat(Color(0.28, 0.72, 0.22), 0.82)
	var yellow_eye := _make_unshaded(Color(1.0, 0.92, 0.18))
	var sack_m := _make_mat(Color(0.45, 0.30, 0.18), 0.88)
	# Tall lanky sneaky Grinch body + crooked Santa hat + giant loot sack!
	_add_mesh(_grinch_node, _cyl(0.28, 0.42, 1.45, 8), green_fur, Vector3(0.0, 0.85, 0.0))
	_add_mesh(_grinch_node, _mesh_sphere, green_fur, Vector3(0.0, 1.82, 0.08), Vector3.ZERO, Vector3(0.32, 0.36, 0.32))
	_add_mesh(_grinch_node, _mesh_sphere, yellow_eye, Vector3(-0.11, 1.88, 0.34), Vector3.ZERO, Vector3.ONE * 0.06, false)
	_add_mesh(_grinch_node, _mesh_sphere, yellow_eye, Vector3(0.11, 1.88, 0.34), Vector3.ZERO, Vector3.ONE * 0.06, false)
	# Red Santa hat & trim
	_add_mesh(_grinch_node, _cyl(0.34, 0.36, 0.14, 8), _mat_snow, Vector3(0.0, 2.08, 0.05))
	_add_mesh(_grinch_node, _cyl(0.05, 0.30, 0.65, 8), _mat_crimson, Vector3(0.08, 2.42, -0.05), Vector3(-16.0, 0.0, -18.0))
	# Big stolen Christmas sack on back
	_add_mesh(_grinch_node, _mesh_sphere, sack_m, Vector3(0.0, 1.25, -0.45), Vector3.ZERO, Vector3(0.48, 0.56, 0.45))
	# Hidden glowing pink heart (grows 3 sizes when bonked 3 times!)
	_grinch_heart = _add_mesh(_grinch_node, _mesh_sphere, _make_unshaded(Color(1.0, 0.36, 0.58)), Vector3(0.0, 2.75, 0.0), Vector3.ZERO, Vector3.ONE * 0.28, false)
	_grinch_heart.visible = false

	if _audio != null and _audio.has_method("play_grinch_laugh"):
		_audio.call("play_grinch_laugh")


func _hit_grinch(dmg: int = 1) -> void:
	if _grinch_state == "none" or _grinch_state == "redeemed" or _grinch_node == null:
		return
	_grinch_hp -= dmg
	spawn_dig_burst(_grinch_pos + Vector3(0.0, 1.4, 0.0), false, 14)
	if _grinch_hp <= 0:
		_grinch_state = "redeemed"
		_grinch_t = 0.0
		if _grinch_heart != null:
			_grinch_heart.visible = true
		var rew := int(round(260.0 * GameState.get_night_mult()))
		GameState.add_nuts(rew, GameState.tr_key("grinch_redeemed"), true)
		_spawn_fireworks()
	else:
		if _audio != null and _audio.has_method("play_grinch_laugh"):
			_audio.call("play_grinch_laugh")


func _spawn_king_shockwave(origin: Vector3) -> void:
	var ring := _add_mesh(_dynamic_root, _cyl(1.0, 1.0, 0.22, 18), _make_unshaded(Color(0.55, 0.90, 1.0, 0.65), true), origin + Vector3(0.0, 0.25, 0.0), Vector3.ZERO, Vector3(1.2, 1.0, 1.2), false)
	_shockwaves.append({"node": ring, "origin": origin, "radius": 1.2, "hit_player": false})
	if _audio != null and _audio.has_method("play_king_attack"):
		_audio.call("play_king_attack")


func _spawn_mouse_king() -> void:
	if _king_node != null and is_instance_valid(_king_node):
		_king_node.queue_free()
	_king_crowns_nodes.clear()
	_king_pos = Vector3(0.0, 0.0, -6.2)
	_king_snow_cd = 3.2
	_king_hit_flash = 0.0

	_king_node = Node3D.new()
	_king_node.name = "FairytaleMouseKing"
	_king_node.position = _king_pos
	_dynamic_root.add_child(_king_node)

	var glb := _try_load_glb("mouse_king", 1.2)
	if glb != null:
		_king_node.add_child(glb)
	else:
		# Cozy storybook Mouse King in crimson velvet cloak & white ermine collar!
		var cloak := _make_mat(Color(0.68, 0.11, 0.18), 0.58)
		var fur := _make_mat(Color(0.38, 0.36, 0.44), 0.80)
		var eye_gold := _make_unshaded(Color(1.0, 0.85, 0.28))
		_add_mesh(_king_node, _cyl(0.55, 1.05, 1.85, 10), cloak, Vector3(0.0, 0.92, 0.0))
		_add_mesh(_king_node, _cyl(0.66, 0.70, 0.24, 10), _mat_snow, Vector3(0.0, 1.72, 0.0))
		_add_mesh(_king_node, _mesh_sphere, fur, Vector3(0.0, 2.22, 0.12), Vector3.ZERO, Vector3(0.62, 0.54, 0.72))
		_add_mesh(_king_node, _mesh_sphere, fur, Vector3(-0.48, 2.66, 0.04), Vector3.ZERO, Vector3(0.32, 0.32, 0.14))
		_add_mesh(_king_node, _mesh_sphere, fur, Vector3(0.48, 2.66, 0.04), Vector3.ZERO, Vector3(0.32, 0.32, 0.14))
		_add_mesh(_king_node, _mesh_sphere, eye_gold, Vector3(-0.22, 2.30, 0.72), Vector3.ZERO, Vector3.ONE * 0.09, false)
		_add_mesh(_king_node, _mesh_sphere, eye_gold, Vector3(0.22, 2.30, 0.72), Vector3.ZERO, Vector3.ONE * 0.09, false)
		# Golden royal scepter
		_add_mesh(_king_node, _cyl(0.05, 0.05, 1.9, 6), _mat_gold, Vector3(0.88, 1.15, 0.28), Vector3(12.0, 0.0, -10.0))
		_add_mesh(_king_node, _mesh_sphere, _mat_spark, Vector3(1.04, 2.08, 0.46), Vector3.ZERO, Vector3.ONE * 0.18, false)

	# Visible ring of golden crowns above his head (disappear 1 by 1 on Snowball hits!)
	var n_crowns := GameState.king_max_crowns
	for c in range(n_crowns):
		var a := (float(c) / float(n_crowns)) * TAU
		var cn := Node3D.new()
		cn.position = Vector3(cos(a) * 0.62, 2.98, sin(a) * 0.62)
		_add_mesh(cn, _cyl(0.16, 0.12, 0.22, 6), _mat_gold, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, false)
		_king_node.add_child(cn)
		_king_crowns_nodes.append(cn)

	spawn_dig_burst(_king_pos + Vector3(0, 1.0, 0), false, 20)
	if _audio != null and _audio.has_method("play_king_roar"):
		_audio.call("play_king_roar")


func try_bonk_mouse_near(world_pos: Vector3, radius: float, dmg: int = 2) -> bool:
	var hit_any := false
	for m in _mice:
		if m["bonked"] or float(m.get("hit_cd", 0.0)) > 0.0:
			continue
		var mp: Vector3 = m["pos"]
		if Vector2(mp.x - world_pos.x, mp.z - world_pos.z).length() <= radius:
			m["hit_cd"] = 0.35
			m["hp"] = int(m.get("hp", 2)) - dmg
			var away := (mp - world_pos)
			away.y = 0.0
			if away.length_squared() < 0.01:
				away = Vector3(1.0, 0.0, 0.0)
			if int(m["hp"]) <= 0:
				m["bonked"] = true
				m["bonk_t"] = 0.0
				m["bonk_vel"] = away.normalized() * 5.5 + Vector3.UP * 6.8
				spawn_dig_burst(mp + Vector3(0.0, 0.4, 0.0), false, 14)
				GameState.record_mouse_bonked(int(m.get("stolen", 0)))
				if _audio != null and _audio.has_method("play_mouse_bonk"):
					_audio.call("play_mouse_bonk")
			else:
				# Hurt but still fighting! Knock back & hide armor pip
				m["pos"] = mp + away.normalized() * 1.4
				if is_instance_valid(m.get("hp_pip")):
					(m["hp_pip"] as Node3D).visible = false
				spawn_dig_burst(mp + Vector3(0.0, 0.4, 0.0), true, 8)
				if _audio != null and _audio.has_method("play_mouse_attack"):
					_audio.call("play_mouse_attack")
			hit_any = true
	if _grinch_state == "sneak" or _grinch_state == "flee":
		if Vector2(_grinch_pos.x - world_pos.x, _grinch_pos.z - world_pos.z).length() <= radius + 0.7:
			_hit_grinch(dmg)
			hit_any = true
	return hit_any


func _spawn_fireworks() -> void:
	if _audio != null and _audio.has_method("play_firework"):
		_audio.call("play_firework")
	var colors := [
		_make_unshaded(Color(1.0, 0.86, 0.34)),
		_make_unshaded(Color(1.0, 0.38, 0.44)),
		_make_unshaded(Color(0.45, 0.96, 0.68)),
		_make_unshaded(Color(0.56, 0.88, 1.0)),
	]
	for b in range(3):
		var origin := Vector3(randf_range(-7.0, 7.0), randf_range(8.5, 11.5), randf_range(-7.0, 4.0))
		var mat_c: Material = colors[b % colors.size()]
		for k in range(16):
			var p: Dictionary = _dig_pool[_dig_cursor]
			_dig_cursor = (_dig_cursor + 1) % DIG_POOL_SIZE
			var mi: MeshInstance3D = p["node"]
			mi.visible = true
			mi.material_override = mat_c
			mi.position = origin
			var dir := Vector3(randf_range(-1.0, 1.0), randf_range(-0.6, 1.0), randf_range(-1.0, 1.0)).normalized()
			p["vel"] = dir * randf_range(3.5, 7.5)
			p["age"] = 0.0
			p["life"] = randf_range(0.85, 1.35)
			p["gravity"] = 4.5
			p["base_s"] = randf_range(0.14, 0.24)
			mi.scale = Vector3.ONE * float(p["base_s"])


func spawn_dig_burst(pos: Vector3, is_melt: bool, count: int = 8, jet_dir: Vector3 = Vector3.ZERO) -> void:
	var mat_use: Material = _mat_ice if is_melt else _mat_snow
	for i in range(count):
		var p: Dictionary = _dig_pool[_dig_cursor]
		_dig_cursor = (_dig_cursor + 1) % DIG_POOL_SIZE
		var mi: MeshInstance3D = p["node"]
		mi.visible = true
		var is_gold := (not is_melt) and (i == 0 or (GameState.blizzard_active and i == 1))
		mi.material_override = _mat_spark if is_gold else mat_use
		mi.position = pos + Vector3(randf_range(-0.28, 0.28), 0.14, randf_range(-0.28, 0.28))
		var v: Vector3
		if jet_dir.length_squared() > 0.05:
			v = jet_dir.normalized() * randf_range(3.8, 6.2) + Vector3(randf_range(-1.2, 1.2), randf_range(2.6, 4.4), randf_range(-1.2, 1.2))
		else:
			v = Vector3(randf_range(-2.4, 2.4), randf_range(2.2, 4.3), randf_range(-2.4, 2.4))
		p["vel"] = v
		p["age"] = 0.0
		p["life"] = randf_range(0.42, 0.72)
		p["gravity"] = 9.5
		p["base_s"] = 0.08 if is_gold else randf_range(0.09, 0.17)
		mi.scale = Vector3.ONE * float(p["base_s"])


func spawn_steam_puff(pos: Vector3) -> void:
	var p: Dictionary = _dig_pool[_dig_cursor]
	_dig_cursor = (_dig_cursor + 1) % DIG_POOL_SIZE
	var mi: MeshInstance3D = p["node"]
	mi.visible = true
	mi.material_override = _mat_steam
	mi.position = pos
	p["vel"] = Vector3(randf_range(-0.4, 0.4), randf_range(1.4, 2.3), randf_range(-0.4, 0.4))
	p["age"] = 0.0
	p["life"] = 0.85
	p["gravity"] = -0.6
	p["base_s"] = 0.22
	mi.scale = Vector3.ONE * 0.22


func spawn_snowball(origin: Vector3, vel: Vector3, radius: float, icy: bool, small: bool = false) -> void:
	var mi := _add_mesh(_dynamic_root, _mesh_sphere, _mat_ice if icy else _mat_snow, origin, Vector3.ZERO, Vector3.ONE * radius)
	_snowballs.append({
		"node": mi,
		"pos": origin,
		"vel": vel,
		"radius": maxf(0.12, radius),
		"icy": icy,
		"small": small,
		"age": 0.0,
	})


func spawn_snowman(world_pos: Vector3) -> void:
	var sm := Node3D.new()
	var clamped := Vector3(clampf(world_pos.x, -11.5, 11.5), 0.0, clampf(world_pos.z, -11.5, 11.5))
	sm.position = clamped
	_dynamic_root.add_child(sm)

	_add_mesh(sm, _mesh_sphere, _mat_snow, Vector3(0.0, 0.42, 0.0), Vector3.ZERO, Vector3.ONE * 0.46)
	_add_mesh(sm, _mesh_sphere, _mat_snow, Vector3(0.0, 0.96, 0.0), Vector3.ZERO, Vector3.ONE * 0.34)
	_add_mesh(sm, _mesh_sphere, _mat_snow, Vector3(0.0, 1.38, 0.0), Vector3.ZERO, Vector3.ONE * 0.24)
	_add_mesh(sm, _cyl(0.26, 0.28, 0.12, 8), _mat_crimson, Vector3(0.0, 1.18, 0.0))
	_add_mesh(sm, _cyl(0.01, 0.055, 0.24, 6), _make_mat(Color(0.95, 0.45, 0.12), 0.7), Vector3(0.0, 1.38, 0.26), Vector3(90.0, 0.0, 0.0), Vector3.ONE, false)
	var hat_m := _make_mat(Color(0.12, 0.13, 0.18), 0.75)
	_add_mesh(sm, _cyl(0.28, 0.28, 0.05, 8), hat_m, Vector3(0.0, 1.58, 0.0))
	_add_mesh(sm, _cyl(0.18, 0.18, 0.32, 8), hat_m, Vector3(0.0, 1.74, 0.0))
	_add_mesh(sm, _cyl(0.025, 0.025, 1.15, 6), _mat_wood_dark, Vector3(0.40, 0.75, 0.12), Vector3(0.0, 0.0, -14.0))
	_add_mesh(sm, _cyl(0.06, 0.18, 0.32, 7), _mat_gold, Vector3(0.52, 0.22, 0.12), Vector3(0.0, 0.0, -14.0))

	_snowmen.append({
		"node": sm,
		"pos": clamped,
		"angle": randf() * TAU,
		"dig_cd": 0.4,
		"bob": randf() * TAU,
	})
	spawn_dig_burst(clamped + Vector3(0, 0.6, 0), false, 14)


# ==============================================================================
# SIGNAL HANDLERS
# ==============================================================================

func _on_gift_uncovered(item: Dictionary) -> void:
	for g in _gift_nodes:
		if g["item"] == item:
			g["popped"] = true
			g["pop_t"] = 0.0
	spawn_dig_burst(item["pos"] + Vector3(0.0, 0.5, 0.0), false, 18)
	if _audio != null and _audio.has_method("play_gift"):
		_audio.call("play_gift")


func _on_gear_uncovered(pos: Vector3) -> void:
	for gr in _gear_nodes:
		if (gr["item"]["pos"] as Vector3).distance_to(pos) < 0.2:
			(gr["root"] as Node3D).visible = false
	spawn_dig_burst(pos + Vector3(0.0, 0.4, 0.0), false, 12)
	if _audio != null and _audio.has_method("play_lantern_lit"):
		_audio.call("play_lantern_lit")


func _on_lamp_uncovered(lamp_idx: int) -> void:
	if lamp_idx < 0 or lamp_idx >= _buried_lamps.size():
		return
	var bl: Dictionary = _buried_lamps[lamp_idx]
	bl["lit"] = true
	var col := GameState.get_cosmetic_color()
	var l: OmniLight3D = bl["light"]
	l.light_color = col
	l.light_energy = 1.45
	(bl["globe_mat"] as StandardMaterial3D).albedo_color = col.lightened(0.25)
	(bl["halo"] as MeshInstance3D).visible = true
	(bl["beacon"] as MeshInstance3D).visible = false
	spawn_dig_burst((bl["pos"] as Vector3) + Vector3(0.0, 3.2, 0.0), false, 16)
	if _audio != null and _audio.has_method("play_lantern_lit"):
		_audio.call("play_lantern_lit")


func _on_trap_triggered(pos: Vector3) -> void:
	for tr in _trap_nodes:
		if (tr["item"]["pos"] as Vector3).distance_to(pos) < 0.2:
			(tr["root"] as Node3D).visible = false
	spawn_dig_burst(pos + Vector3(0, 0.4, 0), true, 16)
	var away := Vector3(0.0, 0.0, 1.0)
	if _player != null:
		away = _player.position - pos
		away.y = 0.0
		if away.length_squared() < 0.01:
			away = Vector3(0.0, 0.0, 1.0)
	GameState.apply_trap_hit(away.normalized())
	if _audio != null and _audio.has_method("play_trap_snap"):
		_audio.call("play_trap_snap")


func _on_trap_disarmed(pos: Vector3) -> void:
	for tr in _trap_nodes:
		if (tr["item"]["pos"] as Vector3).distance_to(pos) < 0.2:
			(tr["root"] as Node3D).visible = false
	spawn_dig_burst(pos + Vector3(0, 0.4, 0), false, 14)
	if _audio != null and _audio.has_method("play_gift"):
		_audio.call("play_gift")


func _on_ambush_triggered(pos: Vector3) -> void:
	GameState.emit_toast(GameState.tr_key("ambush_alert"), Color(1.0, 0.62, 0.40))
	spawn_dig_burst(pos + Vector3(0, 0.4, 0), false, 16)
	_spawn_mischievous_mouse(pos + Vector3(-0.6, 0.0, 0.3))
	_spawn_mischievous_mouse(pos + Vector3(0.6, 0.0, -0.3))
	if _audio != null and _audio.has_method("play_mouse_bonk"):
		_audio.call("play_mouse_bonk")


func _on_mouse_king_spawned() -> void:
	_spawn_mouse_king()


func _on_mouse_king_defeated() -> void:
	if _king_node != null and is_instance_valid(_king_node):
		spawn_dig_burst(_king_pos + Vector3(0, 1.5, 0), false, 24)
		_king_node.queue_free()
		_king_node = null
		_king_crowns_nodes.clear()


func _on_blizzard_changed(active: bool, _intensity: int) -> void:
	if _snow_mmi_mat != null:
		_snow_mmi_mat.albedo_color = Color(1.0, 0.88, 0.42, 0.90) if active else Color(0.95, 0.96, 1.0, 0.78)
	if active and _audio != null and _audio.has_method("play_lantern_lit"):
		_audio.call("play_lantern_lit")


func _on_cosmetic_changed(_cos_id: String, color: Color) -> void:
	for l in _lantern_lights:
		if is_instance_valid(l) and l.light_energy > 0.05:
			l.light_color = color
	for gm in _lantern_globes:
		gm.albedo_color = color.lightened(0.25)
	for bl in _buried_lamps:
		if bl["lit"]:
			(bl["globe_mat"] as StandardMaterial3D).albedo_color = color.lightened(0.25)


func _on_snowman_requested() -> void:
	if _player != null:
		var fwd := -_player.global_transform.basis.z
		fwd.y = 0.0
		if fwd.length_squared() < 0.01:
			fwd = Vector3(0.0, 0.0, -1.0)
		spawn_snowman(_player.position + fwd.normalized() * 2.4)
	else:
		spawn_snowman(Vector3(randf_range(-5.0, 5.0), 0.0, randf_range(3.0, 8.0)))


func _on_night_started(night_num: int) -> void:
	for sb in _snowballs:
		if is_instance_valid(sb["node"]): (sb["node"] as Node).queue_free()
	_snowballs.clear()
	for m in _mice:
		if is_instance_valid(m["node"]): (m["node"] as Node).queue_free()
	_mice.clear()
	if _king_node != null and is_instance_valid(_king_node):
		_king_node.queue_free()
		_king_node = null
		_king_crowns_nodes.clear()
	_reset_buried_lamps()
	if _snow != null:
		_snow.reset_mountain(night_num)
	call_deferred("_rebuild_discoverables")


func _on_reset_requested() -> void:
	for sb in _snowballs:
		if is_instance_valid(sb["node"]): (sb["node"] as Node).queue_free()
	_snowballs.clear()
	for sm in _snowmen:
		if is_instance_valid(sm["node"]): (sm["node"] as Node).queue_free()
	_snowmen.clear()
	for m in _mice:
		if is_instance_valid(m["node"]): (m["node"] as Node).queue_free()
	_mice.clear()
	if _king_node != null and is_instance_valid(_king_node):
		_king_node.queue_free()
		_king_node = null
		_king_crowns_nodes.clear()
	_reset_buried_lamps()
	call_deferred("_rebuild_discoverables")


func _on_remote_pose(data: Dictionary) -> void:
	var pid := str(data.get("id", ""))
	if pid == "":
		return
	if not _remote_avatars.has(pid):
		var av := Node3D.new()
		_dynamic_root.add_child(av)
		var col := Color.hex((int(data.get("color", 0xd12b3e)) << 8) | 0xff)
		var coat_m := _make_mat(col, 0.6)
		_add_mesh(av, _cyl(0.22, 0.28, 0.85, 8), coat_m, Vector3(0.0, 0.85, 0.0))
		_add_mesh(av, _mesh_sphere, _make_mat(Color(0.95, 0.80, 0.68), 0.75), Vector3(0.0, 1.48, 0.0), Vector3.ZERO, Vector3.ONE * 0.24)
		_add_mesh(av, _cyl(0.20, 0.22, 0.35, 8), _make_mat(Color(0.12, 0.13, 0.18), 0.7), Vector3(0.0, 1.82, 0.0))
		# Translucent cyan Ice Block cube when Co-op friend is frozen!
		var ice_cube := _add_mesh(av, _box(Vector3(0.95, 2.05, 0.95)), _make_unshaded(Color(0.48, 0.86, 1.0, 0.45), true), Vector3(0.0, 1.05, 0.0), Vector3.ZERO, Vector3.ONE, false)
		ice_cube.visible = false
		var lbl := Label3D.new()
		lbl.text = str(data.get("name", "Дос"))
		lbl.position = Vector3(0.0, 2.30, 0.0)
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.font_size = 28
		lbl.pixel_size = 0.007
		lbl.modulate = Color(1.0, 0.92, 0.68)
		av.add_child(lbl)
		var em_lbl := Label3D.new()
		em_lbl.text = ""
		em_lbl.position = Vector3(0.0, 2.75, 0.0)
		em_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		em_lbl.font_size = 30
		em_lbl.pixel_size = 0.0075
		em_lbl.modulate = Color(0.95, 0.98, 1.0)
		em_lbl.outline_size = 8
		av.add_child(em_lbl)
		_remote_avatars[pid] = {
			"node": av, "coat_mat": coat_m, "ice_cube": ice_cube, "emote_lbl": em_lbl,
			"emote_t": 0.0, "target": Vector3.ZERO, "yaw": 0.0, "frozen": false, "thaw_cd": 0.0,
		}
	var rec: Dictionary = _remote_avatars[pid]
	rec["target"] = Vector3(float(data.get("x", 0.0)), float(data.get("y", 0.0)), float(data.get("z", 0.0)))
	rec["yaw"] = float(data.get("yaw", 0.0))
	var frz := bool(data.get("frozen", false))
	rec["frozen"] = frz
	(rec["ice_cube"] as Node3D).visible = frz
	var oid := str(data.get("outfit", "scarf"))
	if GameState.OUTFITS.has(oid):
		(rec["coat_mat"] as StandardMaterial3D).albedo_color = GameState.OUTFITS[oid]["color"]


func _on_remote_emote(pid: String, _sender_name: String, text: String) -> void:
	if _remote_avatars.has(pid):
		var rec: Dictionary = _remote_avatars[pid]
		(rec["emote_lbl"] as Label3D).text = text
		rec["emote_t"] = 4.2


func _on_remote_thawed(target_id: String, by_name: String) -> void:
	if target_id == Net.my_id:
		GameState.thaw_self(by_name)


func _on_remote_snowball(data: Dictionary) -> void:
	spawn_snowball(
		Vector3(float(data.get("x", 0.0)), float(data.get("y", 1.2)), float(data.get("z", 0.0))),
		Vector3(float(data.get("vx", 0.0)), float(data.get("vy", 1.5)), float(data.get("vz", -6.0))),
		float(data.get("radius", 0.28)),
		bool(data.get("icy", false)),
		bool(data.get("small", false))
	)


func _on_remote_left(pid: String) -> void:
	if _remote_avatars.has(pid):
		var av: Node3D = _remote_avatars[pid]["node"]
		if is_instance_valid(av):
			av.queue_free()
		_remote_avatars.erase(pid)


func _on_remote_cell(gx: int, gz: int, phase: String, depth: float) -> void:
	if _snow != null:
		_snow.apply_remote_cell(gx, gz, phase, depth)


# ==============================================================================
# MAIN FRAME UPDATE
# ==============================================================================

func _process(delta: float) -> void:
	_time += delta

	if _tree_star != null:
		_tree_star.rotation.y += delta * (2.2 if GameState.blizzard_active else 0.85)

	# Dramatic Blizzard Fog & Wind-Flickering Street Lanterns!
	if _env != null:
		var target_fog := (0.032 + float(GameState.blizzard_intensity) * 0.014) if GameState.blizzard_active else 0.015
		_env.fog_density = lerpf(_env.fog_density, target_fog, minf(1.0, delta * 2.5))
		var target_fcol := Color(0.24, 0.30, 0.44) if GameState.blizzard_active else Color(0.11, 0.14, 0.25)
		_env.fog_light_color = _env.fog_light_color.lerp(target_fcol, minf(1.0, delta * 2.5))
	if GameState.blizzard_active:
		var flick := 0.72 + 0.28 * sin(_time * 24.0 + sin(_time * 9.0) * 3.0)
		for l in _lantern_lights:
			if is_instance_valid(l) and l.light_energy > 0.1:
				l.light_energy = 1.45 * flick

	# Falling snow (whips sideways at x3.5 during Blizzard!)
	if _snow_mmi != null:
		var mm := _snow_mmi.multimesh
		var spd_m := (2.2 + float(GameState.blizzard_intensity) * 0.6) if GameState.blizzard_active else 1.0
		var wind_x := (5.5 + float(GameState.blizzard_intensity) * 2.2) if GameState.blizzard_active else 0.25
		for i in range(SNOWFLAKE_COUNT):
			var p := _snow_pos[i]
			p.y -= _snow_spd[i] * spd_m * delta
			p.x += (wind_x + sin(_time * 1.4 + float(i) * 0.3) * 0.4) * delta
			p.z += cos(_time * 0.8 + float(i) * 0.4) * 0.30 * delta
			if p.y < 0.1 or absf(p.x) > 18.0:
				p.y = 14.5
				p.x = randf_range(-17.0, 17.0)
				p.z = randf_range(-17.0, 17.0)
			_snow_pos[i] = p
			var sx := _snow_scl[i] * (2.4 if GameState.blizzard_active else 1.0)
			mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(sx, _snow_scl[i], _snow_scl[i])), p))

	# Pulse beacons on unlit buried lamps
	for bl in _buried_lamps:
		if not bl["lit"]:
			var b: MeshInstance3D = bl["beacon"]
			b.position.y = 1.45 + sin(_time * 3.5 + (bl["pos"] as Vector3).x) * 0.18
			b.scale = Vector3.ONE * (0.14 + 0.05 * sin(_time * 4.5))

	# Spin buried clockwork gears gently & blink crimson warning glints on shallow mousetraps
	for gr in _gear_nodes:
		var r: Node3D = gr["root"]
		if r.visible:
			var w: MeshInstance3D = gr["wheel"]
			w.rotation.y += delta * 2.2
			if _snow != null:
				w.position.y = _snow.sample_height(r.position.x, r.position.z) + 0.22

	if _snow != null:
		for tr in _trap_nodes:
			var r: Node3D = tr["root"]
			if not r.visible: continue
			var item: Dictionary = tr["item"]
			var glint: MeshInstance3D = tr["glint"]
			var sh := _snow.sample_height(r.position.x, r.position.z)
			if item["state"] == "armed" or sh < 0.88:
				glint.visible = true
				glint.position.y = sh + 0.28 + sin(_time * 8.0 + r.position.x) * 0.08
				glint.scale = Vector3.ONE * (0.10 + 0.05 * sin(_time * 10.0))
			else:
				glint.visible = false

	# Chimney smoke
	for smk in _smoke_puffs:
		var age: float = float(smk["age"]) + delta
		var life: float = float(smk["life"])
		if age >= life: age = 0.0
		smk["age"] = age
		var t := age / life
		var node: MeshInstance3D = smk["node"]
		var orig: Vector3 = smk["origin"]
		var dr: Vector3 = smk["drift"]
		node.position = orig + dr * age + Vector3(sin(_time + age * 2.0) * 0.18, 0.0, 0.0)
		var sc := lerpf(0.18, 0.75, t) * (1.0 - maxf(0.0, (t - 0.75) * 4.0))
		node.scale = Vector3.ONE * maxf(0.02, sc)

	# Gifts
	if _snow != null:
		for g in _gift_nodes:
			var root: Node3D = g["root"]
			var glint: MeshInstance3D = g["glint"]
			var box_node: Node3D = g["box"]
			if g["popped"]:
				var pt: float = float(g["pop_t"]) + delta
				g["pop_t"] = pt
				if pt < 1.1:
					box_node.position.y = sin(minf(1.0, pt * 1.4) * PI) * 1.65
					box_node.rotation.y += delta * 5.0
					box_node.scale = Vector3.ONE * maxf(0.01, 1.0 - maxf(0.0, (pt - 0.65) * 2.2))
					glint.visible = false
				else:
					root.visible = false
			else:
				var sh := _snow.sample_height(root.position.x, root.position.z)
				glint.position.y = sh + 0.35 + sin(_time * 3.0 + root.position.x) * 0.12
				glint.scale = Vector3.ONE * (0.08 + 0.05 * (0.5 + 0.5 * sin(_time * 4.2 + root.position.z)))
				box_node.rotation.y = sin(_time * 1.2 + root.position.x) * 0.15

	# Smarter Mischievous Mice (sabotage lamps, re-pile snow, steal windup/nuts!)
	if GameState.game_phase == "playing" and _snow != null:
		_mouse_spawn_cd -= delta
		if _mouse_spawn_cd <= 0.0:
			_mouse_spawn_cd = 9.0 if GameState.blizzard_active else 12.5
			_spawn_mischievous_mouse()

		for i in range(_mice.size() - 1, -1, -1):
			var m: Dictionary = _mice[i]
			var mnode: Node3D = m["node"]
			if m["bonked"]:
				m["bonk_t"] = float(m["bonk_t"]) + delta
				var bv: Vector3 = m["bonk_vel"]
				bv.y -= 16.0 * delta
				m["bonk_vel"] = bv
				m["pos"] = (m["pos"] as Vector3) + bv * delta
				mnode.position = m["pos"]
				mnode.rotation.x += delta * 10.0
				mnode.scale = Vector3.ONE * maxf(0.02, 1.0 - float(m["bonk_t"]) * 0.9)
				if float(m["bonk_t"]) > 1.0:
					mnode.queue_free()
					_mice.remove_at(i)
				continue

			var pos: Vector3 = m["pos"]
			var role: String = str(m.get("role", "piler"))
			m["action_cd"] = maxf(0.0, float(m.get("action_cd", 0.0)) - delta)
			m["hit_cd"] = maxf(0.0, float(m.get("hit_cd", 0.0)) - delta)

			# Pick smart mischievous target based on role (and FLEE to escape edge if carrying stolen nuts!)
			var tgt: Vector3 = m["target"]
			if int(m["stolen"]) > 0:
				var edge_dir := Vector3(pos.x, 0.0, pos.z)
				if edge_dir.length() < 0.1: edge_dir = Vector3(1.0, 0.0, 0.0)
				tgt = edge_dir.normalized() * 14.5
				if absf(pos.x) > 12.8 or absf(pos.z) > 12.8:
					GameState.emit_toast(GameState.tr_key("mouse_escaped"), Color(1.0, 0.45, 0.45))
					mnode.queue_free()
					_mice.remove_at(i)
					continue
			elif role == "pickpocket" and _player != null:
				tgt = _player.position
				if Vector2(pos.x - _player.position.x, pos.z - _player.position.z).length() < 1.45 and float(m["action_cd"]) <= 0.0:
					m["stolen"] = GameState.apply_mouse_steal()
					m["action_cd"] = 6.0
					if _audio != null and _audio.has_method("play_mouse_attack"):
						_audio.call("play_mouse_attack")
			elif role == "lamp_saboteur":
				var found_lit := -1
				for li in range(_buried_lamps.size()):
					if _buried_lamps[li]["lit"]:
						found_lit = li
						break
				if found_lit >= 0:
					tgt = _buried_lamps[found_lit]["pos"]
					if Vector2(pos.x - tgt.x, pos.z - tgt.z).length() < 1.5 and float(m["action_cd"]) <= 0.0:
						m["action_cd"] = 7.0
						var bl: Dictionary = _buried_lamps[found_lit]
						bl["lit"] = false
						(bl["light"] as OmniLight3D).light_energy = 0.0
						(bl["globe_mat"] as StandardMaterial3D).albedo_color = Color(0.28, 0.34, 0.46)
						(bl["halo"] as MeshInstance3D).visible = false
						(bl["beacon"] as MeshInstance3D).visible = true
						_snow.rebury_lamp(found_lit)
						spawn_dig_burst(tgt + Vector3(0, 0.5, 0), false, 10)
						if _audio != null and _audio.has_method("play_mouse_attack"):
							_audio.call("play_mouse_attack")
						m["target"] = Vector3(randf_range(-10.0, 10.0), 0.0, randf_range(-10.0, 10.0))

			var to_t := tgt - pos
			to_t.y = 0.0
			if to_t.length() < 1.2:
				if role == "piler" and float(m["action_cd"]) <= 0.0:
					m["action_cd"] = 4.2
					_snow.pile_snow_drift(pos.x, pos.z, 1.6, 0.55, false)
					spawn_dig_burst(pos + Vector3(0, 0.4, 0), false, 6)
				m["target"] = Vector3(randf_range(-10.0, 10.0), 0.0, randf_range(-10.0, 10.0))
			else:
				var dir := to_t.normalized()
				var m_spd := 3.8 if int(m["stolen"]) > 0 else 3.0
				pos += dir * m_spd * delta
				if Vector2(pos.x, pos.z).length() < 2.1:
					pos = Vector3(pos.x, 0.0, pos.z).normalized() * 2.2
				m["pos"] = pos
				m["hop"] = float(m["hop"]) + delta * 12.5
				var gh := _snow.sample_height(pos.x, pos.z)
				mnode.position = Vector3(pos.x, gh + absf(sin(float(m["hop"]))) * 0.24, pos.z)
				mnode.rotation.y = atan2(dir.x, dir.z)

	# Santa Sleigh gliding across starry sky & dropping parachute gifts!
	if _santa_node != null and is_instance_valid(_santa_node):
		_santa_t += delta
		var p_frac := _santa_t / 9.5
		if p_frac >= 1.0:
			_santa_node.queue_free()
			_santa_node = null
		else:
			var sx := lerpf(-26.0, 26.0, p_frac)
			var sz := -5.0 + sin(p_frac * PI) * 8.0
			var sy := 11.2 + sin(_santa_t * 3.0) * 0.55
			_santa_node.position = Vector3(sx, sy, sz)
			_santa_node.rotation_degrees = Vector3(0.0, 90.0 - cos(p_frac * PI) * 22.0, 0.0)
			if _santa_drops_left > 0 and p_frac > 0.25 + float(3 - _santa_drops_left) * 0.22:
				_santa_drops_left -= 1
				_spawn_santa_drop(Vector3(clampf(sx, -9.5, 9.5), sy - 0.8, clampf(sz, -8.5, 8.5)))

	# Landed & falling Santa Gifts (walk near to claim +110 nuts + 100% Windup!)
	for i in range(_santa_gifts.size() - 1, -1, -1):
		var sg: Dictionary = _santa_gifts[i]
		var gnode: Node3D = sg["node"]
		sg["age"] = float(sg["age"]) + delta
		var gp: Vector3 = sg["pos"]
		var gh := _snow.sample_height(gp.x, gp.z) if _snow != null else 0.0
		if not sg["landed"]:
			gp.y -= 2.9 * delta
			if gp.y <= gh + 0.32:
				gp.y = gh + 0.32
				sg["landed"] = true
				(sg["chute"] as Node3D).visible = false
				(sg["beacon"] as Node3D).visible = true
				spawn_dig_burst(gp, false, 10)
			sg["pos"] = gp
		else:
			gnode.rotation.y += delta * 1.8
		gnode.position = gp
		if _player != null and sg["landed"] and Vector2(_player.position.x - gp.x, _player.position.z - gp.z).length() < 2.2:
			var rew := int(round(110.0 * GameState.get_night_mult()))
			GameState.recharge_windup(GameState.windup_max)
			GameState.add_nuts(rew, "Подарок Санты! +%d и Завод 100%%" % rew, true)
			spawn_dig_burst(gp + Vector3(0, 0.5, 0), false, 16)
			if _audio != null and _audio.has_method("play_gift"):
				_audio.call("play_gift")
			gnode.queue_free()
			_santa_gifts.remove_at(i)
		elif float(sg["age"]) > 38.0:
			gnode.queue_free()
			_santa_gifts.remove_at(i)

	# Sneaky Green Grinch creeping toward the Christmas Tree!
	if _grinch_node != null and is_instance_valid(_grinch_node) and _snow != null:
		_grinch_t += delta
		if _grinch_state == "sneak":
			var to_tree := SnowField.TREE_POS - _grinch_pos
			to_tree.y = 0.0
			if to_tree.length() < 2.4:
				GameState.nuts = maxi(0, GameState.nuts - 60)
				GameState.emit_toast(GameState.tr_key("grinch_stole"), Color(0.50, 0.96, 0.45))
				GameState.state_changed.emit()
				if _audio != null and _audio.has_method("play_grinch_laugh"):
					_audio.call("play_grinch_laugh")
				_grinch_state = "flee"
			else:
				var d := to_tree.normalized()
				_grinch_pos += d * 2.15 * delta
				_grinch_node.rotation.y = atan2(d.x, d.z)
				var gh := _snow.sample_height(_grinch_pos.x, _grinch_pos.z)
				_grinch_node.position = Vector3(_grinch_pos.x, gh + absf(sin(_grinch_t * 6.5)) * 0.14, _grinch_pos.z)
		elif _grinch_state == "flee":
			var away := Vector3(_grinch_pos.x, 0.0, _grinch_pos.z).normalized()
			_grinch_pos += away * 4.2 * delta
			_grinch_node.rotation.y = atan2(away.x, away.z)
			_grinch_node.position = Vector3(_grinch_pos.x, _snow.sample_height(_grinch_pos.x, _grinch_pos.z), _grinch_pos.z)
			if _grinch_pos.length() > 14.5:
				_grinch_node.queue_free()
				_grinch_node = null
				_grinch_state = "none"
		elif _grinch_state == "redeemed":
			if _grinch_heart != null:
				_grinch_heart.scale = Vector3.ONE * (0.3 + sin(_grinch_t * 8.0) * 0.08 + minf(0.4, _grinch_t * 0.35))
			_grinch_node.rotation.y += delta * 4.0
			if _grinch_t > 2.4:
				_grinch_node.queue_free()
				_grinch_node = null
				_grinch_state = "none"

	# Fairytale Mouse King (spawns packed drifts + dodgeable Icy Shockwave Ring!)
	if GameState.king_active and _king_node != null and is_instance_valid(_king_node) and _snow != null:
		_king_hit_flash = maxf(0.0, _king_hit_flash - delta * 3.0)
		var orbit_a := _time * 0.38
		var desired := Vector3(cos(orbit_a) * 6.5, 0.0, sin(orbit_a) * 6.5)
		_king_pos = _king_pos.lerp(desired, minf(1.0, delta * 0.85))
		var kgh := _snow.sample_height(_king_pos.x, _king_pos.z)
		_king_node.position = Vector3(_king_pos.x, kgh + absf(sin(_time * 3.4)) * 0.16, _king_pos.z)
		if _player != null:
			var to_p := _player.position - _king_pos
			_king_node.rotation.y = atan2(to_p.x, to_p.z)
		for ci in range(_king_crowns_nodes.size()):
			var cn := _king_crowns_nodes[ci]
			cn.visible = ci < GameState.king_crowns
			cn.rotation.y += delta * 2.5

		_king_snow_cd -= delta
		if _king_snow_cd <= 0.0:
			_king_snow_cd = 4.0
			var drift_pos := _king_pos + Vector3(randf_range(-4.0, 4.0), 0.0, randf_range(-4.0, 4.0))
			_snow.pile_snow_drift(drift_pos.x, drift_pos.z, 2.4, 0.78, true)
			spawn_dig_burst(drift_pos + Vector3(0, 0.6, 0), false, 14)
			_spawn_king_shockwave(_king_pos)
			_spawn_mischievous_mouse(_king_pos + Vector3(1.2, 0.0, 0.5))

	# Expanding Mouse King Icy Shockwaves (Jump [Space] to dodge!)
	for i in range(_shockwaves.size() - 1, -1, -1):
		var sw: Dictionary = _shockwaves[i]
		var r: float = float(sw["radius"]) + 7.2 * delta
		sw["radius"] = r
		var node: MeshInstance3D = sw["node"]
		var orig: Vector3 = sw["origin"]
		node.scale = Vector3(r, 1.0, r)
		node.position.y = (_snow.sample_height(orig.x, orig.z) if _snow != null else 0.0) + 0.25
		if _player != null and not sw["hit_player"]:
			var dp := Vector2(_player.position.x - orig.x, _player.position.z - orig.z).length()
			if absf(dp - r) < 0.75:
				var p_gh := _snow.sample_height(_player.position.x, _player.position.z) if _snow != null else 0.0
				if _player.position.y < p_gh + 0.55:
					sw["hit_player"] = true
					var away := (_player.position - orig)
					away.y = 0.0
					if away.length_squared() < 0.01: away = Vector3(0, 0, 1)
					GameState.apply_king_wave_hit(away.normalized())
		if r > 14.5:
			node.queue_free()
			_shockwaves.remove_at(i)

	# Rolling Snowballs & Fast Small Snowball Pellets (bonk mice, Grinch, traps, Mouse King, and friends!)
	for i in range(_snowballs.size() - 1, -1, -1):
		var sb: Dictionary = _snowballs[i]
		var age: float = float(sb["age"]) + delta
		sb["age"] = age
		var pos: Vector3 = sb["pos"]
		var vel: Vector3 = sb["vel"]
		var rad: float = float(sb["radius"])
		var icy: bool = bool(sb["icy"])
		var small: bool = bool(sb.get("small", false))

		vel.y -= (6.2 if small else 13.5) * delta
		pos += vel * delta
		var sb_dmg := 2 if (icy or (not small and rad > 0.36)) else 1
		if try_bonk_mouse_near(pos, rad + 0.85, sb_dmg):
			(sb["node"] as Node).queue_free()
			_snowballs.remove_at(i)
			continue
		if _snow != null:
			_snow.disarm_traps_near(pos.x, pos.z, rad + 0.95)

		# Playful snowball slap on Co-op friends!
		var hit_friend := false
		for pid in _remote_avatars:
			var av: Node3D = _remote_avatars[pid]["node"]
			if av.position.distance_to(pos) < 1.1:
				spawn_dig_burst(pos, icy, 10)
				hit_friend = true
				break
		if hit_friend:
			(sb["node"] as Node).queue_free()
			_snowballs.remove_at(i)
			continue

		# Hit Mouse King with Snowball!
		var hit_king := false
		if GameState.king_active and _king_node != null and is_instance_valid(_king_node):
			var kd := Vector2(pos.x - _king_pos.x, pos.z - _king_pos.z).length()
			if kd < rad + 1.35 and pos.y < 3.4:
				hit_king = true
				var dmg := 2 if (icy and not small) else 1
				GameState.hit_mouse_king(dmg)
				_king_hit_flash = 1.0
				spawn_dig_burst(_king_pos + Vector3(0, 2.2, 0), icy, 18)
				if _audio != null and _audio.has_method("play_gift"):
					_audio.call("play_gift")

		if hit_king:
			(sb["node"] as Node).queue_free()
			_snowballs.remove_at(i)
			continue

		if _snow != null:
			var gh := _snow.sample_height(pos.x, pos.z)
			if pos.y - rad <= gh:
				if small:
					# Small snowballs splat cleanly on impact & clear a small puff!
					_snow.dig_circle_tiered(pos.x, pos.z, 0.75, 0.35, 1, icy)
					spawn_dig_burst(pos, icy, 6)
					(sb["node"] as Node).queue_free()
					_snowballs.remove_at(i)
					continue
				pos.y = gh + rad
				if vel.y < -1.5: vel.y *= -0.25
				else: vel.y = 0.0
				var on_ice := _snow.is_on_ice(pos.x, pos.z)
				var drag := 0.992 if (on_ice or icy) else 0.968
				vel.x *= pow(drag, delta * 60.0)
				vel.z *= pow(drag, delta * 60.0)
				if on_ice:
					vel.x *= 1.0 + delta * 0.75
					vel.z *= 1.0 + delta * 0.75
				if Vector2(vel.x, vel.z).length() > 1.2:
					var res := _snow.dig_circle_tiered(pos.x, pos.z, rad * 1.7, 0.65, 1, false)
					var rem: float = float(res["removed"])
					if rem > 0.01:
						rad = minf(0.92, rad + rem * 0.06)
						sb["radius"] = rad
						GameState.add_snow_reward(float(res["weighted"]) * 1.25)
						if randf() < 0.45:
							spawn_dig_burst(pos, false, 3)

		sb["pos"] = pos
		sb["vel"] = vel
		var node: MeshInstance3D = sb["node"]
		node.position = pos
		node.scale = Vector3.ONE * rad
		node.rotation.x += vel.z * delta * 2.0

		if absf(pos.x) > 14.5 or absf(pos.z) > 14.5 or age > (2.0 if small else 4.4) or (not small and age > 0.9 and Vector2(vel.x, vel.z).length() < 0.7):
			spawn_dig_burst(pos, icy, 8)
			if not small and rad > 0.38:
				GameState.add_nuts(int(round(rad * 18.0 * GameState.get_night_mult())), "", true)
			node.queue_free()
			_snowballs.remove_at(i)

	# Helper Snowmen (sweep snow & bonk nearby mice!)
	if _snow != null and GameState.game_phase == "playing":
		for sm in _snowmen:
			var snode: Node3D = sm["node"]
			var spos: Vector3 = sm["pos"]
			var ang: float = float(sm["angle"])
			sm["bob"] = float(sm["bob"]) + delta * 5.0
			var dir := Vector3(cos(ang), 0.0, sin(ang))
			var np := spos + dir * 1.85 * delta
			if absf(np.x) > 11.5 or absf(np.z) > 11.5 or Vector2(np.x, np.z).length() < 2.3:
				ang += randf_range(1.4, 2.8)
			else:
				spos = np
			sm["pos"] = spos
			sm["angle"] = ang
			var gh := _snow.sample_height(spos.x, spos.z)
			snode.position = Vector3(spos.x, gh + absf(sin(float(sm["bob"]))) * 0.08, spos.z)
			snode.rotation.y = atan2(dir.x, dir.z)
			try_bonk_mouse_near(spos, 1.35)

			var dcd: float = float(sm["dig_cd"]) - delta
			if dcd <= 0.0:
				dcd = 0.55
				var res := _snow.dig_circle_tiered(spos.x, spos.z, 1.55, 0.55, 1, false)
				if float(res["removed"]) > 0.01:
					GameState.add_snow_reward(float(res["weighted"]))
					spawn_dig_burst(snode.position + Vector3(0.0, 0.25, 0.0), false, 4)
				else:
					sm["angle"] = ang + randf_range(-0.9, 0.9)
			sm["dig_cd"] = dcd

	# Dig / Steam / Fireworks Particle Pool
	for p in _dig_pool:
		var age: float = float(p["age"])
		var life: float = float(p["life"])
		if age >= life:
			continue
		age += delta
		p["age"] = age
		var mi: MeshInstance3D = p["node"]
		if age >= life:
			mi.visible = false
			continue
		var v: Vector3 = p["vel"]
		v.y -= float(p["gravity"]) * delta
		p["vel"] = v
		mi.position += v * delta
		var sc := float(p["base_s"]) * (1.0 - age / life)
		mi.scale = Vector3.ONE * maxf(0.01, sc)

	# Smooth Co-op friends + Emote bubbles + Thaw rescue!
	for pid in _remote_avatars:
		var rec: Dictionary = _remote_avatars[pid]
		var av: Node3D = rec["node"]
		av.position = av.position.lerp(rec["target"], minf(1.0, delta * 10.0))
		av.rotation.y = lerp_angle(av.rotation.y, float(rec["yaw"]), minf(1.0, delta * 10.0))
		if float(rec["emote_t"]) > 0.0:
			rec["emote_t"] = float(rec["emote_t"]) - delta
			if float(rec["emote_t"]) <= 0.0:
				(rec["emote_lbl"] as Label3D).text = ""
		rec["thaw_cd"] = maxf(0.0, float(rec["thaw_cd"]) - delta)
		if bool(rec["frozen"]) and _player != null and not GameState.is_frozen and float(rec["thaw_cd"]) <= 0.0:
			if av.position.distance_to(_player.position) < 2.5:
				rec["thaw_cd"] = 3.0
				Net.send_thaw(pid)
				GameState.add_nuts(80, "Спас друга от обморожения! +80", true)
				if _audio != null and _audio.has_method("play_lantern_lit"):
					_audio.call("play_lantern_lit")
