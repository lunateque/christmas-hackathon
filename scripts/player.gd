class_name SnowPlayer
extends Node3D

signal snowball_thrown(origin: Vector3, velocity: Vector3, radius: float, icy: bool, small: bool)
signal snow_dug(pos: Vector3, is_melt: bool, count: int, jet_dir: Vector3)
signal steam_emitted(pos: Vector3)
signal plow_sweep(pos: Vector3, radius: float)

const EYE_HEIGHT := 1.58
const ARENA_LIMIT := 13.4
const BASE_SPEED := 4.8
const JUMP_VELOCITY := 5.4
const GRAVITY := 14.5
const MAX_STEP := 0.78
const MOUSE_SENS := 0.0023
const KEY_TURN_SPEED := 2.35
const TREE_BLOCK_RADIUS := 1.75

var snow: SnowField = null
var audio: Node = null

var camera: Camera3D
var view_rig: Node3D
var _tool_models: Dictionary = {}
var _blower_auger: Node3D
var _cannon_model: Node3D
var _cannon_drum: Node3D
var _sleeve_mat: StandardMaterial3D
var _lantern_rig: Node3D
var _lantern_light: OmniLight3D
var _lantern_flame: MeshInstance3D
var _hand_ball: MeshInstance3D

var velocity := Vector3.ZERO
var yaw: float = 0.0
var pitch: float = -0.14
var roll_charge: float = 0.0
var _rmb_hold_time: float = 0.0
var _cannon_cd: float = 0.0
var _cannon_recoil: float = 0.0
var lantern_on: bool = true
var sliding: bool = false
var grounded: bool = true
var near_shop: bool = false
var near_recharge: bool = false
var winding_up: bool = false
var shop_open: bool = false

var _dig_cooldown: float = 0.0
var _swing: float = 0.0
var _shake: float = 0.0
var _bob: float = 0.0
var _cam_roll: float = 0.0
var _steam_cd: float = 0.0
var _wind_tick_cd: float = 0.0
var _hint_cd: float = 0.0
var _cell_send_cd: Dictionary = {}
var _was_rmb: bool = false
var _was_keys: Dictionary = {}


func _ready() -> void:
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.fov = 70.0
	camera.near = 0.08
	camera.far = 110.0
	camera.position = Vector3(0.0, EYE_HEIGHT, 0.0)
	camera.current = true
	add_child(camera)

	view_rig = Node3D.new()
	view_rig.name = "ViewRig"
	camera.add_child(view_rig)
	_build_viewmodels()

	GameState.tool_changed.connect(_on_tool_changed)
	GameState.cosmetic_changed.connect(_on_cosmetic_changed)
	GameState.outfit_changed.connect(_on_outfit_changed)
	GameState.cannon_toggled.connect(_on_cannon_toggled)
	GameState.frozen_changed.connect(_on_frozen_changed)
	GameState.player_stunned.connect(_on_player_stunned)
	_on_tool_changed(GameState.current_tool)
	position = Vector3(0.0, 0.0, 12.2)

	get_tree().root.window_input.connect(_on_window_input)


func setup(p_snow: SnowField, p_audio: Node) -> void:
	snow = p_snow
	audio = p_audio


func _mat(col: Color, metal: float = 0.0, rough: float = 0.78, emit: Color = Color.BLACK, emit_e: float = 1.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metal
	m.roughness = rough
	if emit != Color.BLACK:
		m.emission_enabled = true
		m.emission = emit
		m.emission_energy_multiplier = emit_e
	return m


func _part(parent: Node3D, mesh: Mesh, mat: StandardMaterial3D, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = scl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _cyl(r_top: float, r_bot: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = 8
	c.rings = 1
	return c


func _box(sz: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = sz
	return b


func _sphere(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 10
	s.rings = 6
	return s


func _build_viewmodels() -> void:
	var silver := _mat(Color(0.84, 0.87, 0.92), 0.45, 0.25)
	var steel := _mat(Color(0.62, 0.66, 0.74), 0.55, 0.35)
	var brass := _mat(Color(0.88, 0.66, 0.26), 0.55, 0.30)
	var wood := _mat(Color(0.46, 0.28, 0.14), 0.0, 0.82)
	var crimson := _mat(Color(0.78, 0.16, 0.22), 0.1, 0.52)
	var gold_paint := _mat(Color(0.92, 0.68, 0.18), 0.2, 0.45)
	var dark_iron := _mat(Color(0.14, 0.14, 0.18), 0.45, 0.48)
	var flame := _mat(Color(1.0, 0.76, 0.32), 0.0, 1.0, Color(1.0, 0.66, 0.22), 2.2)

	var spoon := Node3D.new()
	spoon.position = Vector3(0.26, -0.25, -0.44)
	_part(spoon, _cyl(0.008, 0.012, 0.32), silver, Vector3.ZERO, Vector3(-78.0, 0.0, 0.0))
	_part(spoon, _sphere(0.048), silver, Vector3(0.0, 0.035, -0.18), Vector3.ZERO, Vector3(1.0, 0.42, 1.5))
	_part(spoon, _sphere(0.014), brass, Vector3(0.0, -0.02, 0.14))
	_tool_models[GameState.ToolId.SPOON] = spoon

	var shovel := Node3D.new()
	shovel.position = Vector3(0.28, -0.32, -0.46)
	_part(shovel, _cyl(0.015, 0.015, 0.58), wood, Vector3(0.0, 0.0, 0.05), Vector3(-74.0, 0.0, 0.0))
	_part(shovel, _cyl(0.022, 0.022, 0.07), brass, Vector3(0.0, 0.07, -0.22), Vector3(-74.0, 0.0, 0.0))
	_part(shovel, _box(Vector3(0.23, 0.022, 0.25)), steel, Vector3(0.0, 0.10, -0.37), Vector3(-16.0, 0.0, 0.0))
	_part(shovel, _box(Vector3(0.24, 0.024, 0.028)), brass, Vector3(0.0, 0.135, -0.49), Vector3(-16.0, 0.0, 0.0))
	_tool_models[GameState.ToolId.SHOVEL] = shovel

	var scraper := Node3D.new()
	scraper.position = Vector3(0.0, -0.38, -0.62)
	_part(scraper, _cyl(0.015, 0.015, 0.55), wood, Vector3(-0.18, 0.04, 0.18), Vector3(-70.0, 12.0, 0.0))
	_part(scraper, _cyl(0.015, 0.015, 0.55), wood, Vector3(0.18, 0.04, 0.18), Vector3(-70.0, -12.0, 0.0))
	_part(scraper, _box(Vector3(0.76, 0.18, 0.04)), dark_iron, Vector3(0.0, 0.02, -0.14), Vector3(-18.0, 0.0, 0.0))
	_part(scraper, _box(Vector3(0.78, 0.03, 0.05)), brass, Vector3(0.0, 0.11, -0.11), Vector3(-18.0, 0.0, 0.0))
	_part(scraper, _box(Vector3(0.78, 0.03, 0.05)), silver, Vector3(0.0, -0.07, -0.16), Vector3(-18.0, 0.0, 0.0))
	_tool_models[GameState.ToolId.SCRAPER] = scraper

	var blower := Node3D.new()
	blower.position = Vector3(0.0, -0.42, -0.72)
	_part(blower, _box(Vector3(0.56, 0.24, 0.36)), crimson, Vector3.ZERO)
	_part(blower, _box(Vector3(0.60, 0.05, 0.38)), brass, Vector3(0.0, 0.13, 0.0))
	_part(blower, _cyl(0.06, 0.07, 0.26), dark_iron, Vector3(0.12, 0.22, -0.05), Vector3(0.0, 0.0, -25.0))
	_part(blower, _cyl(0.06, 0.06, 0.14), brass, Vector3(0.20, 0.32, -0.05), Vector3(0.0, 0.0, -68.0))
	_blower_auger = Node3D.new()
	_blower_auger.position = Vector3(0.0, -0.04, -0.22)
	blower.add_child(_blower_auger)
	_part(_blower_auger, _cyl(0.04, 0.04, 0.58), steel, Vector3.ZERO, Vector3(0.0, 0.0, 90.0))
	for bi in range(4):
		_part(_blower_auger, _box(Vector3(0.03, 0.16, 0.05)), brass, Vector3(-0.21 + float(bi) * 0.14, 0.0, 0.0), Vector3(float(bi) * 45.0, 0.0, 0.0))
	_tool_models[GameState.ToolId.BLOWER] = blower

	var dozer := Node3D.new()
	dozer.position = Vector3(0.0, -0.48, -0.82)
	_part(dozer, _box(Vector3(1.06, 0.28, 0.07)), gold_paint, Vector3.ZERO, Vector3(-14.0, 0.0, 0.0))
	_part(dozer, _box(Vector3(1.08, 0.05, 0.09)), crimson, Vector3(0.0, 0.15, 0.01), Vector3(-14.0, 0.0, 0.0))
	_part(dozer, _box(Vector3(1.08, 0.04, 0.08)), brass, Vector3(0.0, -0.14, -0.02), Vector3(-14.0, 0.0, 0.0))
	_part(dozer, _cyl(0.055, 0.042, 0.30), dark_iron, Vector3(-0.34, 0.22, 0.26))
	_part(dozer, _cyl(0.07, 0.055, 0.06), brass, Vector3(-0.34, 0.37, 0.26))
	_part(dozer, _box(Vector3(0.08, 0.08, 0.48)), crimson, Vector3(-0.38, 0.04, 0.28))
	_part(dozer, _box(Vector3(0.08, 0.08, 0.48)), crimson, Vector3(0.38, 0.04, 0.28))
	_tool_models[GameState.ToolId.BULLDOZER] = dozer

	for tid: int in _tool_models:
		var m: Node3D = _tool_models[tid]
		m.visible = false
		view_rig.add_child(m)

	# 5. Clockwork Snowball Cannon (toggle [Q] when bought!)
	_cannon_model = Node3D.new()
	_cannon_model.position = Vector3(0.24, -0.26, -0.52)
	_part(_cannon_model, _cyl(0.068, 0.048, 0.44), brass, Vector3(0.0, 0.02, -0.16), Vector3(90.0, 0.0, 0.0))
	_part(_cannon_model, _cyl(0.085, 0.068, 0.08), crimson, Vector3(0.0, 0.02, -0.38), Vector3(90.0, 0.0, 0.0))
	_part(_cannon_model, _box(Vector3(0.11, 0.14, 0.24)), crimson, Vector3(0.0, -0.04, 0.06))
	_cannon_drum = Node3D.new()
	_cannon_drum.position = Vector3(0.0, 0.05, -0.02)
	_cannon_model.add_child(_cannon_drum)
	_part(_cannon_drum, _cyl(0.075, 0.075, 0.10), dark_iron, Vector3.ZERO, Vector3(90.0, 0.0, 0.0))
	for si in range(4):
		var a := float(si) * PI * 0.5
		_part(_cannon_drum, _sphere(0.028), _mat(Color(0.92, 0.96, 1.0)), Vector3(cos(a) * 0.06, sin(a) * 0.06, 0.0))
	_cannon_model.visible = false
	view_rig.add_child(_cannon_model)

	# Cozy visible outfit sleeve cuff on right forearm (updates live with Outfit!)
	_sleeve_mat = _mat(GameState.get_outfit_color(), 0.0, 0.85)
	_part(view_rig, _cyl(0.052, 0.062, 0.22), _sleeve_mat, Vector3(0.28, -0.38, -0.24), Vector3(-68.0, 0.0, 0.0))
	_part(view_rig, _cyl(0.060, 0.060, 0.045), _mat(Color(0.94, 0.94, 0.97)), Vector3(0.27, -0.33, -0.32), Vector3(-68.0, 0.0, 0.0))

	_lantern_rig = Node3D.new()
	_lantern_rig.position = Vector3(-0.36, -0.27, -0.50)
	view_rig.add_child(_lantern_rig)
	_part(_lantern_rig, _cyl(0.048, 0.056, 0.020), brass, Vector3(0.0, -0.055, 0.0))
	_part(_lantern_rig, _cyl(0.012, 0.056, 0.042), brass, Vector3(0.0, 0.068, 0.0))
	for corner: Vector2 in [Vector2(-0.036, -0.036), Vector2(0.036, -0.036), Vector2(-0.036, 0.036), Vector2(0.036, 0.036)]:
		_part(_lantern_rig, _box(Vector3(0.008, 0.11, 0.008)), dark_iron, Vector3(corner.x, 0.005, corner.y))
	_lantern_flame = _part(_lantern_rig, _sphere(0.024), flame, Vector3(0.0, 0.004, 0.0), Vector3.ZERO, Vector3(1.0, 1.45, 1.0))
	_lantern_light = OmniLight3D.new()
	_lantern_light.light_color = GameState.get_cosmetic_color()
	_lantern_light.omni_range = 8.5
	_lantern_light.omni_attenuation = 1.55
	_lantern_light.light_energy = 0.88
	_lantern_light.shadow_enabled = false
	_lantern_light.position = Vector3(0.0, 0.06, -0.15)
	_lantern_rig.add_child(_lantern_light)

	_hand_ball = _part(view_rig, _sphere(1.0), _mat(Color(0.86, 0.91, 0.98), 0.0, 0.9), Vector3(-0.22, -0.20, -0.52))
	_hand_ball.visible = false


func _on_tool_changed(tool_id: int) -> void:
	for id: int in _tool_models:
		var model: Node3D = _tool_models[id]
		model.visible = (id == tool_id) and not GameState.cannon_equipped
	if _cannon_model != null:
		_cannon_model.visible = GameState.cannon_equipped
	_swing = 0.65


func _on_cannon_toggled(eq: bool) -> void:
	for id: int in _tool_models:
		var model: Node3D = _tool_models[id]
		model.visible = (id == GameState.current_tool) and not eq
	if _cannon_model != null:
		_cannon_model.visible = eq
	_swing = 0.55


func _on_outfit_changed(_oid: String, col: Color) -> void:
	if _sleeve_mat != null:
		_sleeve_mat.albedo_color = col


func _on_frozen_changed(frozen: bool) -> void:
	if frozen and audio != null and audio.has_method("play_freeze"):
		audio.call("play_freeze")
	elif not frozen and audio != null and audio.has_method("play_lantern_lit"):
		audio.call("play_lantern_lit")


func _on_cosmetic_changed(_cos_id: String, color: Color) -> void:
	if _lantern_light != null:
		_lantern_light.light_color = color
	if _lantern_flame != null and _lantern_flame.material_override is StandardMaterial3D:
		var fm := _lantern_flame.material_override as StandardMaterial3D
		fm.albedo_color = color.lightened(0.2)
		fm.emission = color


func _on_player_stunned(knock_dir: Vector3) -> void:
	velocity.x = knock_dir.x * 7.5
	velocity.z = knock_dir.z * 7.5
	velocity.y = 3.2
	grounded = false
	_shake = 1.0


func _on_window_input(event: InputEvent) -> void:
	if GameState.game_phase != "playing" or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		yaw -= motion.relative.x * MOUSE_SENS
		pitch = clampf(pitch - motion.relative.y * MOUSE_SENS, -1.35, 1.35)


func _key_pressed_once(keycode: Key) -> bool:
	var down := Input.is_physical_key_pressed(keycode)
	var was: bool = _was_keys.get(keycode, false)
	_was_keys[keycode] = down
	return down and not was


func _process(delta: float) -> void:
	if snow == null:
		return
	if GameState.game_phase != "playing":
		var t := Time.get_ticks_msec() / 1000.0
		rotation = Vector3(0.0, sin(t * 0.22) * 0.14, 0.0)
		camera.rotation = Vector3(-0.10, 0.0, 0.0)
		return

	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var cfg := GameState.get_tool_cfg()

	_dig_cooldown = maxf(0.0, _dig_cooldown - delta)
	_cannon_cd = maxf(0.0, _cannon_cd - delta)
	_cannon_recoil = maxf(0.0, _cannon_recoil - delta * 6.0)
	_steam_cd = maxf(0.0, _steam_cd - delta)
	_wind_tick_cd = maxf(0.0, _wind_tick_cd - delta)
	_hint_cd = maxf(0.0, _hint_cd - delta)
	for key: Vector2i in _cell_send_cd.keys():
		_cell_send_cd[key] = float(_cell_send_cd[key]) - delta
		if float(_cell_send_cd[key]) <= 0.0:
			_cell_send_cd.erase(key)

	_update_look(delta)
	var moving := false
	if not GameState.is_frozen and not GameState.inside_shelter:
		moving = _update_movement(delta, cfg)
	else:
		velocity = Vector3.ZERO

	# Check Shop & Tree proximity (warms you up & recharges clockwork spring!)
	near_shop = Vector2(position.x - SnowField.SHOP_POS.x, position.z - SnowField.SHOP_POS.z).length() < 4.5
	var near_tree := Vector2(position.x - SnowField.TREE_POS.x, position.z - SnowField.TREE_POS.z).length() < 3.8
	near_recharge = near_shop or near_tree
	GameState.near_heat_source = near_recharge

	# Clockwork Windup Recharge (or hold [R] to struggle out of ice if frozen!)
	winding_up = (not shop_open) and Input.is_physical_key_pressed(KEY_R) and (GameState.windup < GameState.windup_max or GameState.is_frozen)
	if winding_up:
		if GameState.is_frozen:
			GameState.frozen_solo_timer += delta * 1.4
		else:
			GameState.recharge_windup(GameState.get_windup_recharge_rate() * delta)
		if _wind_tick_cd <= 0.0:
			_wind_tick_cd = 0.13
			if audio != null and audio.has_method("play_windup"):
				audio.call("play_windup")
	elif near_recharge and GameState.windup < GameState.windup_max:
		GameState.recharge_windup(GameState.get_windup_recharge_rate() * 1.4 * delta)

	# Action: Snowball Cannon [Q] rapid fire OR Snow Clearing!
	if not shop_open and not winding_up and not GameState.is_frozen:
		if GameState.cannon_equipped:
			if (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)) and _cannon_cd <= 0.0:
				_fire_cannon_pellet()
		else:
			if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and _dig_cooldown <= 0.0:
				_dig_from_camera(cfg)
			elif bool(cfg["auto_push"]) and moving and _dig_cooldown <= 0.0:
				_dig_at(position + _flat_forward() * 1.85, cfg, false)
			_update_snowball(delta, captured)

	if not shop_open and not GameState.is_frozen and not GameState.cannon_equipped and GameState.current_tool >= GameState.ToolId.SCRAPER and moving:
		plow_sweep.emit(position + _flat_forward() * 1.2, 1.85)

	if lantern_on and not GameState.cannon_equipped and GameState.current_tool == GameState.ToolId.BULLDOZER and _steam_cd <= 0.0:
		_steam_cd = 0.22
		steam_emitted.emit(camera.global_position + _flat_forward() * 0.9 + Vector3(-0.35, -0.1, 0.0))

	_handle_keys()
	_update_view(delta, moving)

	Net.send_pose(position, yaw, pitch, lantern_on, sliding)


func _flat_forward() -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


func _update_look(delta: float) -> void:
	var turn := 0.0
	if Input.is_physical_key_pressed(KEY_LEFT):
		turn += 1.0
	if Input.is_physical_key_pressed(KEY_RIGHT):
		turn -= 1.0
	yaw += turn * KEY_TURN_SPEED * delta
	rotation = Vector3(0.0, yaw, 0.0)


func _blocked(x: float, z: float) -> bool:
	if Vector2(x - SnowField.TREE_POS.x, z - SnowField.TREE_POS.z).length() < TREE_BLOCK_RADIUS:
		return true
	if Vector2(x - (SnowField.SHOP_POS.x + 2.2), z - (SnowField.SHOP_POS.z + 1.4)).length() < 2.8:
		return true
	return false


func _can_enter(x: float, z: float) -> bool:
	if absf(x) > ARENA_LIMIT or absf(z) > ARENA_LIMIT or _blocked(x, z):
		return false
	return snow.sample_height(x, z) - position.y <= MAX_STEP


func _update_movement(delta: float, cfg: Dictionary) -> bool:
	var input_dir := Vector2.ZERO
	if Input.is_action_pressed("move_forward"): input_dir.y += 1.0
	if Input.is_action_pressed("move_back"):    input_dir.y -= 1.0
	if Input.is_action_pressed("move_left"):    input_dir.x -= 1.0
	if Input.is_action_pressed("move_right"):   input_dir.x += 1.0
	input_dir = input_dir.limit_length(1.0)

	var fwd := _flat_forward()
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var wish := fwd * input_dir.y + right * input_dir.x

	sliding = grounded and snow.is_on_ice(position.x, position.z)
	var speed := BASE_SPEED * float(cfg["speed_mult"]) * GameState.get_speed_mult()
	if winding_up:
		speed *= 0.45
	var accel := 13.0
	if sliding:
		speed *= float(cfg["ice_drift"])
		accel = 2.4
	elif not grounded:
		accel = 4.2
	var target := wish * speed
	# Physical crosswind push reduced by warm winter Outfits!
	if GameState.blizzard_active:
		var wind_str := (0.95 + float(GameState.blizzard_intensity) * 0.55) * GameState.get_wind_mult()
		target.x += wind_str
		target.z += wind_str * 0.28
	var k := minf(1.0, accel * delta)
	velocity.x = lerpf(velocity.x, target.x, k)
	velocity.z = lerpf(velocity.z, target.z, k)

	var nx := position.x + velocity.x * delta
	var nz := position.z + velocity.z * delta
	if _can_enter(nx, position.z): position.x = nx
	else: velocity.x *= -0.15
	if _can_enter(position.x, nz): position.z = nz
	else: velocity.z *= -0.15

	var ground := snow.sample_height(position.x, position.z)
	if grounded and Input.is_action_pressed("jump"):
		velocity.y = JUMP_VELOCITY
		grounded = false
	if grounded:
		if position.y - ground > 0.35:
			grounded = false
		else:
			position.y = ground
			velocity.y = 0.0
	if not grounded:
		velocity.y -= GRAVITY * delta
		position.y += velocity.y * delta
		if position.y <= ground:
			position.y = ground
			velocity.y = 0.0
			grounded = true

	var horiz := Vector2(velocity.x, velocity.z).length()
	_bob += delta * horiz * (0.65 if sliding else 2.2)
	var lateral := velocity.dot(right)
	_cam_roll = lerpf(_cam_roll, -lateral * 0.022 if sliding else 0.0, minf(1.0, delta * 6.0))
	return input_dir.length() > 0.1


func _dig_from_camera(cfg: Dictionary) -> void:
	var origin := camera.global_position
	var dir := -camera.global_transform.basis.z
	var hit := snow.raycast_snow(origin, dir, 5.8)
	if bool(hit["hit"]):
		_dig_at(hit["pos"], cfg, true)
	else:
		_dig_at(position + _flat_forward() * 1.75, cfg, true)


func _dig_at(pos: Vector3, cfg: Dictionary, animate: bool) -> void:
	_dig_cooldown = float(cfg["cooldown"])
	var wcost := float(cfg["windup_cost"])
	if wcost > 0.0 and not GameState.consume_windup(wcost):
		if _hint_cd <= 0.0:
			_hint_cd = 2.8
			GameState.emit_toast(GameState.tr_key("hint_low_windup"), Color(1.0, 0.72, 0.34))
			if audio != null and audio.has_method("play_windup"):
				audio.call("play_windup")
		return

	var is_melt := lantern_on and (bool(cfg["melt_trail"]) or Input.is_physical_key_pressed(KEY_SHIFT))
	var radius := float(cfg["radius"]) * GameState.get_radius_mult()
	var amount := float(cfg["dig_amount"])
	var tier := int(cfg["tier"])

	var res := snow.dig_circle_tiered(pos.x, pos.z, radius, amount, tier, is_melt)
	var removed := float(res["removed"])
	var weighted := float(res["weighted"])
	var blocked := int(res["blocked_tier"])

	if blocked > 0 and _hint_cd <= 0.0:
		_hint_cd = 4.0
		var hkey := "hint_ice_layer" if blocked >= 2 else "hint_hard_layer"
		GameState.emit_toast(GameState.tr_key(hkey), Color(0.62, 0.88, 1.0))
		if audio != null and audio.has_method("play_clink"):
			audio.call("play_clink")

	if removed <= 0.002:
		if animate: _swing = 0.55
		return

	var earned := GameState.add_snow_reward(weighted)
	_send_cell(pos, is_melt)
	plow_sweep.emit(pos, radius * 0.9)

	var p_count := 14 if GameState.current_tool >= GameState.ToolId.BLOWER else 8
	var jet := Vector3.ZERO
	if GameState.current_tool == GameState.ToolId.BLOWER:
		jet = Vector3(cos(yaw), 0.7, -sin(yaw))
	snow_dug.emit(pos, is_melt, p_count, jet)

	if animate:
		_swing = 1.0
	_shake = minf(1.0, _shake + (0.26 if GameState.current_tool >= GameState.ToolId.BLOWER else 0.15))
	if audio != null:
		if audio.has_method("play_dig"):
			audio.call("play_dig", is_melt, GameState.combo_count)
		if earned > 0 and audio.has_method("play_nut"):
			audio.call("play_nut")


func _send_cell(pos: Vector3, is_melt: bool) -> void:
	var cell := Vector2i(int(round((pos.x + 14.0) / 1.75)), int(round((pos.z + 14.0) / 1.75)))
	if _cell_send_cd.has(cell):
		return
	_cell_send_cd[cell] = 0.15
	Net.send_cell_update(cell.x, cell.y, "melted" if is_melt else "snow", snow.sample_height(pos.x, pos.z))


func _update_snowball(delta: float, _captured: bool) -> void:
	var rmb := (not shop_open) and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	if rmb:
		_rmb_hold_time += delta
		if _rmb_hold_time > 0.22:
			roll_charge = minf(1.0, roll_charge + delta * 0.95)
	elif _was_rmb:
		if _rmb_hold_time < 0.24:
			_throw_small_snowball()
		else:
			_throw_big_snowball()
		_rmb_hold_time = 0.0
	_was_rmb = rmb


func _throw_small_snowball() -> void:
	var dir := -camera.global_transform.basis.z
	var origin := camera.global_position + dir * 0.65 + Vector3(0.14, -0.06, 0.0)
	var vel := dir * 23.0 + Vector3.UP * 1.4
	var icy := sliding or GameState.has_icy_outfit() or snow.is_on_ice(position.x, position.z)
	snowball_thrown.emit(origin, vel, 0.14, icy, true)
	Net.send_snowball(origin, vel, 0.14, icy, true)
	if audio != null and audio.has_method("play_pellet"):
		audio.call("play_pellet")
	roll_charge = 0.0
	_swing = 0.45


func _throw_big_snowball() -> void:
	var radius := 0.28 + 0.34 * roll_charge
	var dir := -camera.global_transform.basis.z
	var origin := camera.global_position + dir * 0.78
	var vel := dir * (10.5 + roll_charge * 8.5) + Vector3.UP * 2.2
	var icy := sliding or GameState.has_icy_outfit() or snow.is_on_ice(position.x, position.z)
	snowball_thrown.emit(origin, vel, radius, icy, false)
	Net.send_snowball(origin, vel, radius, icy, false)
	if audio != null and audio.has_method("play_throw"):
		audio.call("play_throw")
	roll_charge = 0.0
	_swing = 0.75


func _fire_cannon_pellet() -> void:
	_cannon_cd = 0.18
	if not GameState.consume_windup(1.4):
		if _hint_cd <= 0.0:
			_hint_cd = 2.6
			GameState.emit_toast(GameState.tr_key("hint_low_windup"), Color(1.0, 0.72, 0.34))
		return
	var dir := (-camera.global_transform.basis.z + Vector3(randf_range(-0.025, 0.025), randf_range(-0.02, 0.02), 0.0)).normalized()
	var origin := camera.global_position + dir * 0.75 + Vector3(0.18, -0.10, 0.0)
	var vel := dir * 27.0 + Vector3.UP * 1.0
	var icy := GameState.has_icy_outfit() or sliding
	snowball_thrown.emit(origin, vel, 0.15, icy, true)
	Net.send_snowball(origin, vel, 0.15, icy, true)
	_cannon_recoil = 1.0
	_shake = minf(1.0, _shake + 0.14)
	if audio != null and audio.has_method("play_pellet"):
		audio.call("play_pellet")


func _handle_keys() -> void:
	if _key_pressed_once(KEY_F):
		lantern_on = not lantern_on
	if _key_pressed_once(KEY_B) and not shop_open:
		GameState.buy_upgrade("snowman")
	if _key_pressed_once(KEY_Q) and not shop_open:
		if GameState.cannon_owned:
			GameState.buy_or_toggle_cannon()
		else:
			GameState.emit_toast("Купи Снежкомёт в Лавке [Tab] (%d орехов)!" % GameState.CANNON_COST, Color(1.0, 0.82, 0.38))
	# Funny Kazakh Squad Emotes [1..5]! (work even while frozen!)
	var ekeys: Array[Key] = [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5]
	for i in range(ekeys.size()):
		if _key_pressed_once(ekeys[i]) and not shop_open:
			Net.send_emote(GameState.KAZAKH_EMOTES[i])
			if audio != null and audio.has_method("play_emote_babble"):
				audio.call("play_emote_babble")


func _update_view(delta: float, moving: bool) -> void:
	_swing = maxf(0.0, _swing - delta * 4.5)
	_shake = maxf(0.0, _shake - delta * 3.5)
	var t := Time.get_ticks_msec() / 1000.0

	camera.rotation = Vector3(pitch, 0.0, _cam_roll)
	camera.position.y = EYE_HEIGHT + sin(_bob * 2.8) * 0.032
	camera.h_offset = (randf() - 0.5) * _shake * 0.035
	camera.v_offset = (randf() - 0.5) * _shake * 0.035

	var shiver := sin(t * 50.0) * 0.015 if (GameState.is_frozen or GameState.warmth < 30.0) else 0.0
	var w_jitter := (sin(t * 42.0) * 0.012 if winding_up else 0.0) + shiver
	view_rig.position = Vector3(sin(_bob * 1.4) * 0.011 + w_jitter, absf(sin(_bob * 2.8)) * -0.014, 0.0)
	if _cannon_model != null and _cannon_model.visible:
		_cannon_model.position.z = -0.52 + _cannon_recoil * 0.08
		if _cannon_drum != null:
			_cannon_drum.rotation.z += delta * (12.0 if _cannon_recoil > 0.1 else 1.5)
	var tid := GameState.current_tool
	var model: Node3D = _tool_models.get(tid)
	if model != null:
		var sc := sin(_swing * PI)
		if tid == GameState.ToolId.SPOON:
			model.rotation = Vector3(-sc * 1.05, sin(t * 28.0) * _swing * 0.28, sc * 0.35)
		elif tid == GameState.ToolId.SHOVEL:
			model.rotation = Vector3(-sc * 0.85, 0.0, sc * 0.22)
		elif tid == GameState.ToolId.SCRAPER:
			model.position.z = -0.62 - sc * 0.10
			model.rotation = Vector3(-sc * 0.14, 0.0, 0.0)
		elif tid == GameState.ToolId.BLOWER:
			model.position.y = -0.42 + sin(t * 24.0) * (0.006 if moving else 0.002)
			if _blower_auger != null:
				_blower_auger.rotation.x -= delta * (14.0 if (moving or _swing > 0.05) else 3.0)
		elif tid == GameState.ToolId.BULLDOZER:
			model.position.y = -0.48 + sin(t * 19.0) * 0.007 - sc * 0.025

	_lantern_rig.position.y = -0.27 + sin(t * 2.1) * 0.008
	_lantern_light.visible = lantern_on
	_lantern_flame.visible = lantern_on
	if lantern_on:
		_lantern_light.light_energy = 0.88 * (0.92 + sin(t * 11.0) * 0.05 + sin(t * 5.7) * 0.04)

	_hand_ball.visible = roll_charge > 0.03
	_hand_ball.scale = Vector3.ONE * (0.04 + roll_charge * 0.11)
	_hand_ball.rotation.x += delta * roll_charge * 6.0
