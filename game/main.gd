extends Node
## Game root: builds the low-resolution 3D screen with the post pass, the world, the player and the UI,
## and runs the loop: dig snow -> carry it to the workshop -> the receiver pays acorns -> buy better tools.

enum Mode { WALK, SHOP, DRIVE }

const RENDER_SHRINK := 2
const REACH := 3.4
const COUNTER_RANGE := 1.8
const BELT_RANGE := 2.6
const MACHINE_RANGE := 3.4
const HATCH_RANGE := 5.5
const SLED_RANGE := 9.0
const DROP_UNITS := 2.0
const DROP_INTERVAL := 0.18
const CAMERA_BLEND := 0.45
const MAX_HP := 5
const HIT_INVULN := 1.6
const HEAL_INTERVAL := 2.4
const CLOCK_BLEND := 0.8           # seconds for the camera to fly to the tower clock (T) and back
const CLOCK_VIEW_DIST := 15.0      # metres in front of the dial
const RESULT_DELAY := 2.8          # seconds of looking at the clock before the result screen
const HUD_SCENE := "res://ui/hud.tscn"
const SHOP_SCENE := "res://ui/shop.tscn"

var progress := Progress.new()
var mode := Mode.WALK
var world: World
var snow: SnowField
var player: Player
var viewmodel: Viewmodel
var fx: SnowFx
var receiver: Receiver
var sled: Sled
var machines := {}
var driving: Machine
var hud: CanvasLayer
var shop: CanvasLayer
var snow_map: SnowMap
var audio: Audio
var cam: Camera3D
var vm_cam: Camera3D
var screen: SubViewportContainer
var world_view: SubViewport
var vm_view: SubViewport
var vm_rect: TextureRect
var post: ShaderMaterial
var snow_cover_material: ShaderMaterial
var ready_done := false
var mouse_captured := false
const WEB_LOCK_WAIT := 0.6      # seconds a browser may take to grant the pointer lock
var _lock_wait := 0.0
var actions: Array = []
var aim := {}

var _cam_from := Transform3D.IDENTITY
var _cam_blend := 1.0
var _drop_timer := 0.0
var _esc_block := 0.0
var _warmth := 0.0
# Night outside, warm lamplight in the workshop: the town environment blends to these inside.
const INSIDE_AMBIENT := Color(0.62, 0.42, 0.26)
const INSIDE_FOG := Color(0.24, 0.14, 0.07)
# The hands have their own environment: no fog, a soft neutral ambient so the red sleeves and painted
# wood read at night, and a grey reflection so the steel blade stays steel instead of mirroring the blue sky.
const HANDS_AMBIENT_OUT := Color(0.64, 0.62, 0.70)
const HANDS_AMBIENT_IN := Color(0.86, 0.66, 0.48)
var _env: Environment
var _env_out := {}
var _moon: DirectionalLight3D
var _moon_energy := 0.0
var _hands_env: Environment
var _last_prompts: Array = []
var _last_objective := []
var _hopper_full_told := false
var _marker_shown := false
var _click_consumed := false   # the click that re-captured the mouse must not dig or drop
var tutorial: Tutorial
var machine_tips: MachineTips
var tips_enabled := false      # the machine notes run in a real game, not in the tests
var finale: Finale
var drama: MidnightDrama
var events: Events
var fireworks: Fireworks         # the firework pranks (G)
var snowballs: Snowballs         # F
var npcs: Npcs                   # the townsfolk (E to talk)
var board: RecordBoard           # the records board on the workshop facade (E to read it)
var board_looking := false       # the camera is at the board (E, Esc or a step leaves)
var _race_seen := -1             # Net.stats_count the race plate last drew
var _race_place := 0             # my place in the party race, 0 before the first standings
var _race_toast_t := 0.0         # seconds until the next overtake notification may show
const STORM_FOG := Color(0.42, 0.42, 0.55)
const STORM_FOG_DENSITY := 0.97      # depth fog: its opacity at the far end
const STORM_FOG_END := 26.0
## Camera shake, 0..1 (the avalanche); fades by itself.
var shake := 0.0
var _storm := 0.0
var hp := MAX_HP
var _invuln_t := 0.0
var _heal_t := 0.0
var clock_blend := 0.0           # 0 = first-person view, 1 = looking at the tower clock
var clock_looking := false
var result: ResultScreen
var _clock_view := Transform3D.IDENTITY
var _clock_forced := false       # the session ended: the camera goes to the clock on its own
var cinematics_enabled := false  # dramatic camera spotlight on Mouse Raid / Mouse King (on in real games)
var _spot_t := 0.0
var _spot_hold := 1.4
var _spot_in := 0.36
var _spot_out := 0.36
var _spot_blend := 0.0
var _spot_node: Node3D
var _spot_fallback := Vector3.ZERO
var _spot_focus_y := 1.5
var _spot_dist := 5.5
var _spot_cam_y := 1.9
var _spot_fov := 52.0
var _spot_base_fov := 70.0
var _spot_face_target := true
var remotes: RemotePlayers       # the other players (online only)
var juice: Juice
var _state_t := 0.0
var _dig_seq := 0
var _throw_seq := 0
const MENU_SCENE := "res://scenes/menu.tscn"


func _ready() -> void:
	if GameSettings.values.is_empty():
		GameSettings.load_and_apply()
	if OS.get_cmdline_user_args().has("--bench") and ResourceLoader.exists("res://game/tests/perf_probe.gd"):
		var probe: Node = load("res://game/tests/perf_probe.gd").new()
		probe.main = self
		add_child.call_deferred(probe)
	_build_screen()
	world = World.new()
	world.name = "World"
	world_view.add_child(world)
	world.build()
	_ensure_fog()
	cam = Camera3D.new()
	cam.name = "ViewCamera"
	cam.fov = 72.0
	cam.near = 0.05
	cam.far = 400.0
	cam.cull_mask = 0xFFFFF & ~Viewmodel.LAYER
	world.add_child(cam)
	cam.make_current()
	viewmodel = Viewmodel.new()
	cam.add_child(viewmodel)
	# A soft fill that lights only the hands, so they read in the dark like in the concept art.
	var hand_light := OmniLight3D.new()
	hand_light.light_cull_mask = Viewmodel.LAYER
	hand_light.light_color = Color(1.0, 0.86, 0.7)
	hand_light.light_energy = 1.1
	hand_light.omni_range = 3.0
	hand_light.position = Vector3(0.4, 0.6, 0.3)
	cam.add_child(hand_light)
	viewmodel.impact.connect(_on_swing_impact)
	vm_cam = Camera3D.new()
	vm_cam.fov = 62.0
	vm_cam.near = 0.03
	vm_cam.far = 10.0
	vm_cam.cull_mask = Viewmodel.LAYER
	vm_view.add_child(vm_cam)
	vm_cam.make_current()
	_setup_lighting()
	apply_quality()
	add_child(PerfHud.new())
	fx = SnowFx.new()
	world.add_child(fx)

	# The snow mask needs the art collision in the physics space.
	await get_tree().physics_frame
	await get_tree().physics_frame
	snow = world.make_snow()
	_apply_snow_cover()

	player = Player.new()
	player.name = "Player"
	world.add_child(player)
	player.place(world.marker("PlayerSpawn"))
	receiver = Receiver.new()
	receiver.name = "Receiver"
	world.add_child(receiver)
	receiver.setup(world)
	receiver.paid.connect(_on_receiver_paid)
	receiver.show_rate(progress.bucket_capacity())

	hud = (load(HUD_SCENE) as PackedScene).instantiate() as CanvasLayer
	add_child(hud)
	juice = Juice.new()
	juice.name = "Juice"
	add_child(juice)
	juice.setup(self)
	shop = (load(SHOP_SCENE) as PackedScene).instantiate() as CanvasLayer
	add_child(shop)
	shop.purchase_requested.connect(_on_purchase_requested)
	shop.equip_requested.connect(_on_equip_requested)
	shop.closed.connect(_on_shop_closed)
	snow_map = SnowMap.new()
	snow_map.name = "SnowMap"
	add_child(snow_map)
	snow_map.setup(self)
	progress.acorns_changed.connect(hud.set_currency)
	# Every session starts from nothing: no acorns, only the shovel (the old save is not loaded any more).
	hud.set_currency(progress.acorns)
	finale = Finale.new()
	finale.name = "Finale"
	add_child(finale)
	finale.setup(self)
	receiver.acorn_rate = Catalog.acorns_per_unit(finale.is_blitz)
	receiver.show_rate(progress.bucket_capacity())
	tutorial = Tutorial.new(self)
	machine_tips = MachineTips.new(self)
	tips_enabled = Intro.wanted()
	cinematics_enabled = Intro.wanted()
	_spot_base_fov = cam.fov if cam != null else 70.0
	# First steps: runs for new players and at the start of every Blitz Co-op match (never in headless tests).
	if Intro.wanted() and should_start_tutorial():
		tutorial.start(0.2 if (Net.online and finale.is_blitz) else Tutorial.START_DELAY)
	drama = MidnightDrama.new()
	drama.name = "MidnightDrama"
	add_child(drama)
	drama.setup(self)
	events = Events.new()
	events.name = "Events"
	add_child(events)
	events.setup(self)
	fireworks = Fireworks.new()
	fireworks.name = "Fireworks"
	world.add_child(fireworks)
	fireworks.setup(self)
	snowballs = Snowballs.new()
	snowballs.name = "Snowballs"
	world.add_child(snowballs)
	snowballs.setup(self)
	npcs = Npcs.new()
	npcs.name = "Npcs"
	world.add_child(npcs)
	npcs.setup(self)
	_place_board()
	if DisplayServer.get_name() != "headless":
		var warm := Warmup.new()
		warm.name = "Warmup"
		add_child(warm)
		warm.setup(self)
	# the test scripts play longer than a session and turn it on themselves
	finale.enabled = Intro.wanted()
	finale.ended.connect(_on_finale_ended)
	_clock_view = _make_clock_view()
	audio = Audio.new()
	audio.name = "Audio"
	add_child(audio)
	audio.attach(self)

	viewmodel.show_item(progress.equipped)
	_cam_from = player.eye_transform()
	if Net.online:
		_join_online()
	ready_done = true
	var replay := Finale.replay
	Finale.replay = false
	if Intro.wanted() and not Net.online and not replay:
		_start_intro()
	else:
		# A browser locks the pointer only on a click, so the web build starts with a free mouse and asks for one.
		_capture_mouse(not OS.has_feature("web"))


## The story on a black screen before the first look at the town. The game waits (paused) underneath.
func _start_intro() -> void:
	_capture_mouse(false)
	var intro := Intro.new()
	add_child(intro)
	get_tree().paused = true
	intro.finished.connect(func(by_input: bool):
		get_tree().paused = false
		# a key or a click ended the story: the browser allows the pointer lock right now
		if by_input:
			_capture_mouse(true))


func _build_screen() -> void:
	screen = SubViewportContainer.new()
	screen.name = "Screen"
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.stretch = true
	screen.stretch_shrink = RENDER_SHRINK
	screen.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post = ShaderMaterial.new()
	post.shader = load("res://shaders/post.gdshader")
	screen.material = post
	var holder := Control.new()
	holder.name = "ScreenHolder"
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	holder.add_child(screen)
	world_view = SubViewport.new()
	world_view.name = "WorldView"
	world_view.msaa_3d = Viewport.MSAA_DISABLED
	world_view.audio_listener_enable_3d = true
	screen.add_child(world_view)
	vm_view = SubViewport.new()
	vm_view.name = "ViewmodelView"
	vm_view.transparent_bg = true
	vm_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vm_view.gui_disable_input = true
	world_view.add_child(vm_view)
	vm_rect = TextureRect.new()
	vm_rect.name = "Viewmodel"
	vm_rect.texture = vm_view.get_texture()
	vm_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vm_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	world_view.add_child(vm_rect)


func _setup_lighting() -> void:
	for we in world.town.find_children("*", "WorldEnvironment", true, false):
		_env = (we as WorldEnvironment).environment
	if _env != null:
		_env_out = {"ambient": _env.ambient_light_color, "energy": _env.ambient_light_energy,
			"sky": _env.ambient_light_sky_contribution, "fog": _env.fog_light_color, "density": _env.fog_density,
			"begin": _env.fog_depth_begin, "end": _env.fog_depth_end,
			"reflect": _env.reflected_light_source}
	for d in world.town.find_children("*", "DirectionalLight3D", true, false):
		_moon = d as DirectionalLight3D
		_moon_energy = _moon.light_energy
		# Two cascades, not four: the shadow pass drew the town four times (~640 of ~860 draw calls a frame).
		# At 640x360 the long moon shadows look the same.
		_moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		_moon.directional_shadow_max_distance = 30.0
		break
	_hands_env = Environment.new()
	_hands_env.background_mode = Environment.BG_COLOR
	_hands_env.background_color = Color(0.42, 0.42, 0.45)
	_hands_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_hands_env.ambient_light_color = HANDS_AMBIENT_OUT
	_hands_env.ambient_light_energy = 0.85
	_hands_env.reflected_light_source = Environment.REFLECTION_SOURCE_BG
	_hands_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_hands_env.tonemap_exposure = 1.1
	vm_cam.environment = _hands_env


## Low (Settings), for laptops without a graphics card: no moon shadows, the town drawn at a third of the
## window size.
func apply_quality() -> void:
	var low := GameSettings.quality() == "low"
	screen.stretch_shrink = RENDER_SHRINK + 1 if low else RENDER_SHRINK
	if _moon != null:
		_moon.shadow_enabled = not low


## 0 = outdoors at night, 1 = inside the warm workshop.
func _apply_warmth(w: float) -> void:
	if _env != null:
		_env.ambient_light_color = (_env_out["ambient"] as Color).lerp(INSIDE_AMBIENT, w)
		_env.ambient_light_energy = lerpf(_env_out["energy"], 0.75, w)
		_env.ambient_light_sky_contribution = lerpf(_env_out["sky"], 0.0, w)
		# the blizzard closes in outdoors: thick grey-violet fog (game/events.gd)
		var fog_out := (_env_out["fog"] as Color).lerp(STORM_FOG, _storm)
		_env.fog_light_color = fog_out.lerp(INSIDE_FOG, w)
		_env.fog_density = lerpf(lerpf(_env_out["density"], STORM_FOG_DENSITY, _storm), 0.003, w)
		# depth fog: in the storm it starts close and is thick by STORM_FOG_END metres
		_env.fog_depth_begin = lerpf(_env_out["begin"], 1.5, _storm * (1.0 - w))
		_env.fog_depth_end = lerpf(_env_out["end"], STORM_FOG_END, _storm * (1.0 - w))
		# Indoors nothing mirrors the night sky (it tinted the plank walls purple).
		_env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED if w > 0.5 else _env_out["reflect"]
	if _moon != null:
		_moon.light_energy = _moon_energy * (1.0 - 0.85 * w)
	_hands_env.ambient_light_color = HANDS_AMBIENT_OUT.lerp(HANDS_AMBIENT_IN, w)


## The blizzard's strength, 0..1 (Events): the fog outdoors follows it.
func set_storm(k: float) -> void:
	_storm = k
	_apply_warmth(smoothstep(0.0, 1.0, _warmth))


func _ensure_fog() -> void:
	for we in world.town.find_children("*", "WorldEnvironment", true, false):
		var env := (we as WorldEnvironment).environment
		if env != null and not env.fog_enabled:
			env.fog_enabled = true
			env.fog_light_color = Color(0.16, 0.16, 0.32)
			env.fog_density = 0.018
			env.fog_sky_affect = 0.4


## Snow caps for the snow-free town models: everything facing the sky gets covered.
func _apply_snow_cover() -> void:
	var cover := ShaderMaterial.new()
	snow_cover_material = cover
	cover.shader = load("res://shaders/snow_cover.gdshader")
	cover.set_shader_parameter("box_min", world.interior_box.position)
	cover.set_shader_parameter("box_max", world.interior_box.end)
	for mi in world.town.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		# The flat ground has its own look (and lies under the diggable snow anyway).
		if m.material_overlay == null and m.name != "Ground":
			m.material_overlay = cover


func _capture_mouse(on: bool) -> void:
	mouse_captured = on
	_lock_wait = WEB_LOCK_WAIT
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE


## In a browser the pointer lock can be refused or dropped by the page (Esc, switching tabs). Follow the real state,
## so the view never turns with a visible cursor and the next click locks the pointer again.
func _sync_web_mouse(delta: float) -> void:
	if not OS.has_feature("web") or not mouse_captured:
		return
	_lock_wait = maxf(0.0, _lock_wait - delta)
	if _lock_wait <= 0.0 and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		mouse_captured = false


func _input(event: InputEvent) -> void:
	if not ready_done:
		return
	if event is InputEventKey and event.pressed and not event.echo and spotlight_active():
		if event.keycode == KEY_SPACE or event.keycode == KEY_ENTER:
			_skip_spotlight()
			return
	if event is InputEventMouseMotion and mouse_captured and not clock_looking and clock_blend <= 0.0 and not spotlight_active():
		var rel := (event as InputEventMouseMotion).screen_relative
		if mode == Mode.WALK:
			player.look(rel)
			viewmodel.add_sway(rel)
		elif mode == Mode.DRIVE:
			driving.look(rel)


func _unhandled_input(event: InputEvent) -> void:
	if not ready_done or mode == Mode.SHOP:
		return
	if _map_input(event):
		get_viewport().set_input_as_handled()
		return
	if board_looking and (event.is_action_pressed("interact") or event.is_action_pressed("ui_cancel") or event.is_action_pressed("move_forward")
			or event.is_action_pressed("move_back") or event.is_action_pressed("move_left") or event.is_action_pressed("move_right")):
		board_looking = false
		_esc_block = 0.3
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel") and _esc_block <= 0.0:
		if mouse_captured:
			_capture_mouse(false)
			_esc_block = 0.3
		else:
			_to_menu()   # a second Esc with the mouse already free
	elif event is InputEventMouseButton and event.pressed and not mouse_captured:
		_capture_mouse(true)
		_click_consumed = true
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not ready_done:
		return
	_esc_block = maxf(0.0, _esc_block - delta)
	_sync_web_mouse(delta)
	if finale.done and snow_map.is_open():
		snow_map.close()       # midnight or the win takes over the screen
	if vm_view.size != world_view.size:
		vm_view.size = world_view.size
		vm_rect.size = Vector2(world_view.size)
	if not finale.done:     # after midnight (or the win) the town only waits for the result screen
		match mode:
			Mode.WALK:
				_walk(delta)
			Mode.DRIVE:
				_drive()
	tutorial.update(delta)
	machine_tips.update(delta)
	finale.update(delta)
	events.update(delta)
	drama.update(delta)
	fireworks.update(delta)
	snowballs.update(delta)
	npcs.update(delta)
	_update_spotlight(delta)
	_update_clock_look(delta)
	_update_camera(delta)
	var speed := Vector2(player.velocity.x, player.velocity.z).length() if mode == Mode.WALK else 0.0
	viewmodel.update_pose(delta, player.bob_phase, speed, mode == Mode.WALK and player.sprinting, mode == Mode.WALK and player.is_on_floor())
	fx.follow(cam.global_position, world.interior_box)
	if sled != null:
		sled.follow(player.global_position, delta)
		sled.set_fill(progress.sled / float(Catalog.SLED_CAPACITY))
	var inside := world.is_inside(cam.global_position - Vector3.UP * 0.5)
	_update_hp(delta, inside)
	var w := move_toward(_warmth, 1.0 if inside else 0.0, delta * 1.5)
	if w != _warmth:
		_apply_warmth(smoothstep(0.0, 1.0, w))
	_warmth = w
	post.set_shader_parameter("warmth", _warmth)
	post.set_shader_parameter("low_res", Vector2(world_view.size))
	_update_hud(inside)
	if Net.online:
		_send_state(delta)


# --- Map: M shows the town from above with the snow still left (ui/snow_map.gd) ---------

## M opens and closes the map, Esc closes it too (the mouse stays captured; a browser drops its lock on Esc by itself,
## _sync_web_mouse follows that). Time keeps running; the player stands still. Returns true if it took the event.
func _map_input(event: InputEvent) -> bool:
	if snow_map.is_open() and (event.is_action_pressed("map") or event.is_action_pressed("ui_cancel")):
		snow_map.close()
		player.controls_enabled = mode == Mode.WALK
		_esc_block = 0.3
		return true
	if event.is_action_pressed("map") and mode == Mode.WALK and not finale.done:
		snowballs.cancel_charge(false)
		snow_map.open()
		player.controls_enabled = false
		return true
	return false


# --- Walking: dig, drop, carry, interact -------------------------------------------------

func _walk(delta: float) -> void:
	if snow_map.is_open() or clock_looking or clock_blend > 0.0 or spotlight_active():
		aim = {"hit": false}
		actions = []
		return
	aim = _aim()
	actions = _walk_actions()
	var item := progress.equipped
	var inside := world.is_inside(player.global_position)
	if progress.bucket > 0.0 and (inside or not can_collect()) and not events.thief_near(player.global_position, 7.0) and not events.boss_near(player.global_position, 9.0):
		item = "bucket"
	viewmodel.set_bucket_look(progress.bucket_look())
	if not (item == "bucket" and viewmodel.is_swinging()):
		viewmodel.show_item(item)
	viewmodel.set_fill(progress.bucket / float(progress.bucket_capacity()))

	var can_act := mouse_captured and not _click_consumed and not fireworks.dazed() and not snowballs.stunned()
	if can_act and Input.is_action_just_pressed("throw") and not snowballs.charging():
		fireworks.throw()
	if can_act and Input.is_action_just_pressed("snowball"):
		if snowballs.begin_charge() and not Input.is_action_pressed("snowball"):
			snowballs.release_throw()
	elif snowballs.charging():
		if not can_act:
			snowballs.cancel_charge(fireworks.dazed() or snowballs.stunned())
		elif Input.is_action_just_released("snowball") or not Input.is_action_pressed("snowball"):
			snowballs.release_throw()
	if _click_consumed and not Input.is_action_pressed("dig") and not Input.is_action_pressed("drop"):
		_click_consumed = false
	if can_act and Input.is_action_just_pressed("interact"):
		_run_first_action("E")
	if can_act and (Input.is_action_pressed("dig") or Input.is_action_just_pressed("dig")):
		var swing_t: float = Catalog.tool_stats(progress.equipped, is_blitz())["swing"]
		if events.mouse_in_reach(cam.global_position, -cam.global_basis.z, REACH) != null \
				or events.boss_in_reach(cam.global_position, -cam.global_basis.z, REACH):
			if viewmodel.swing(swing_t):     # a mouse or the Mouse King in reach: swing at it, full bucket or not
				_on_dig_started()
		elif not can_collect():
			if Input.is_action_just_pressed("dig"):
				Audio.play("notify")
				hud.show_notification(tr("The bucket is full. Bring it to the snow melter!"), Catalog.icon_path("bucket_1"))
		elif viewmodel.swing(swing_t):
			_on_dig_started()
	_drop_timer = maxf(0.0, _drop_timer - delta)
	if can_act and (Input.is_action_pressed("drop") or Input.is_action_just_pressed("drop")) and _drop_timer <= 0.0:
		_drop_snow()


## Room for more snow: the bucket, or the sled if it is close by.
func can_collect() -> bool:
	if not progress.bucket_full():
		return true
	return _sled_near() and progress.sled < float(Catalog.SLED_CAPACITY) - 0.01


func _sled_near() -> bool:
	return sled != null and sled.global_position.distance_to(player.global_position) < SLED_RANGE


func carried_load() -> float:
	return progress.bucket + (progress.sled if _sled_near() else 0.0)


func _aim() -> Dictionary:
	var from := cam.global_position
	var dir := -cam.global_basis.z
	# Props and buildings through physics; the snow surface by marching the heightfield itself
	# (the physics heightfield ray sometimes slips through a cell next to a dug hole).
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * REACH, 1)
	q.exclude = [player.get_rid()]
	var hit := world.get_world_3d().direct_space_state.intersect_ray(q)
	var reach := REACH if hit.is_empty() else from.distance_to(hit.position)
	var snow_t := snow.ray_hit(from, dir, reach)
	if snow_t < 0.0 and hit.is_empty():
		return {"hit": false}
	var p: Vector3 = from + dir * snow_t if snow_t >= 0.0 else hit.position
	var in_area := snow.in_area(p.x, p.z) and not world.is_inside(p)
	# a wall or a prop hit high above the snow is not the snow at its foot
	var on_snow := snow_t >= 0.0 or p.y - snow.depth_at(p.x, p.z) < 0.25
	return {"hit": true, "pos": p, "in_area": in_area, "snow": in_area and on_snow and snow.depth_at(p.x, p.z) > 0.03}


func _near(marker_name: String, range_m: float) -> bool:
	var n := world.node(marker_name) as Node3D
	if n == null:
		return false
	var d := n.global_position - player.global_position
	return Vector2(d.x, d.z).length() < range_m and absf(d.y) < 2.5


func _walk_actions() -> Array:
	var out := []
	if carried_load() > 0.0 and not world.is_inside(player.global_position) and _near("IntakeHatch", HATCH_RANGE):
		out.append({"keys": ["E"], "text": tr("Load snow melter"), "do": _load_melter})
	if carried_load() > 0.0 and _near("ConveyorStart", BELT_RANGE):
		out.append({"keys": ["E"], "text": tr("Place bucket"), "do": _place_bucket})
	if board != null and _board_near():
		out.append({"keys": ["E"], "text": tr("Read the records"), "do": _look_at_board})
	if _near("ShopCounter", COUNTER_RANGE):
		out.append({"keys": ["E"], "text": tr("Talk"), "do": open_shop})
	var nearest := _nearest_machine()
	if nearest != null:
		out.append({"keys": ["E"], "text": tr("Get in"), "do": _enter_machine.bind(nearest)})
	var npc := npcs.nearest(player.global_position, -cam.global_basis.z) if npcs != null else {}
	if not npc.is_empty():
		out.append({"keys": ["E"], "text": tr("Talk to {name}").format({"name": tr(npc["name"])}), "do": npcs.talk.bind(npc)})
	# Only the first E action is offered; the rest would be confusing.
	var e_seen := false
	var filtered := []
	for a in out:
		if not e_seen:
			filtered.append(a)
			e_seen = true
	if aim.get("snow", false) and can_collect():
		filtered.append({"keys": ["LMB"], "text": tr("Dig")})
	if progress.bucket > 0.0 and aim.get("in_area", false):
		filtered.append({"keys": ["RMB"], "text": tr("Drop snow")})
	if fireworks.dazed():
		return [{"keys": ["SPACE"], "text": tr("Shake it off!")}]
	if progress.count(Fireworks.ROCKET) > 0:
		filtered.append({"keys": ["G"], "text": tr("Firework x%d") % progress.count(Fireworks.ROCKET)})
	if Net.online or events.thieves_active() or events.boss_active():
		filtered.append({"keys": ["F"], "text": tr("Snowball")})
	return filtered


func _nearest_machine() -> Machine:
	var best: Machine = null
	var best_d := MACHINE_RANGE
	for id in machines:
		var m: Machine = machines[id]
		var d := m.global_position.distance_to(player.global_position)
		if d < best_d:
			best_d = d
			best = m
	return best


func _run_first_action(key: String) -> void:
	for a in actions:
		if key in a["keys"] and a.has("do"):
			(a["do"] as Callable).call()
			return


func _on_swing_impact() -> void:
	if events.hit_mouse(cam.global_position, -cam.global_basis.z, REACH):
		return
	var a := _aim()
	if not a.get("snow", false):
		return
	var t := Catalog.tool_stats(progress.equipped, is_blitz())
	var room := float(progress.bucket_capacity()) - progress.bucket
	if _sled_near():
		room += float(Catalog.SLED_CAPACITY) - progress.sled
	var want := minf(float(t["scoop"]), room)
	if want <= 0.0:
		return
	var was_full := progress.bucket_full()
	var removed := snow.dig(a["pos"], t["radius"], want / Catalog.UNITS_PER_M3)
	var units := removed * Catalog.UNITS_PER_M3
	var left := units - progress.add_to_bucket(units)
	if left > 0.0 and _sled_near():
		progress.add_to_sled(left)
	Audio.play("dig_" + progress.equipped)
	juice.dig(a["pos"], t, units)
	if progress.bucket_full() and not was_full:
		Audio.play("bucket_full")
	var to_cam: Vector3 = (cam.global_position - a["pos"]).normalized()
	fx.burst(a["pos"] + Vector3.UP * 0.1, Vector3.UP * 1.4 + to_cam * 0.5, 16 if t["scoop"] < 3.0 else 26)


func _drop_snow() -> void:
	if progress.bucket <= 0.0 or not aim.get("in_area", false):
		return
	_drop_timer = DROP_INTERVAL
	var units := minf(DROP_UNITS, progress.bucket)
	var placed := snow.pile(aim["pos"], 0.5, units / Catalog.UNITS_PER_M3)
	progress.bucket = maxf(0.0, progress.bucket - placed * Catalog.UNITS_PER_M3)
	Audio.play("drop")
	if progress.bucket < 0.01:
		progress.bucket = 0.0
	fx.burst(aim["pos"] + Vector3.UP * 0.4, Vector3.DOWN + Vector3.UP * 0.3, 10)


func _load_melter() -> void:
	var units := progress.bucket
	if _sled_near():
		units += progress.sled
		progress.sled = 0.0
	progress.bucket = 0.0
	if units <= 0.0:
		return
	Audio.play("bucket_place")
	Audio.play("belt_ding")
	_feed(units)
	tutorial.on_bucket_placed()


func _place_bucket() -> void:
	var units := progress.bucket
	if _sled_near():
		units += progress.sled
		progress.sled = 0.0
	progress.bucket = 0.0
	if Net.online:
		Net.send_bucket(units, progress.bucket_look())   # the room puts it on every player's belt
	else:
		receiver.place_bucket(units, progress.bucket_look())
	Audio.play("bucket_place")
	Audio.play("belt_ding")
	hud.show_notification(tr("The bucket rides into the furnace..."))
	tutorial.on_bucket_placed()


## Online the furnace pays every bucket on every screen; each player takes only its own.
func _owner_id() -> int:
	return Net.my_id() if Net.online else 0


func _on_receiver_paid(acorns: int, _units: float, owner: int) -> void:
	if acorns <= 0 or owner != _owner_id():
		return
	var pay_pos: Vector3 = receiver.last_pay_pos if receiver.last_pay_pos != Vector3.ZERO else world.marker("ConveyorEnd").origin
	juice.pay(acorns, pay_pos)
	progress.add_acorns(acorns)
	Audio.pay_out(acorns)
	hud.show_notification(tr("+%d acorns") % acorns, Catalog.icon_path("acorn"))
	if shop.is_open():      # a bucket still on the belt pays while the shop is open: the prices update at once
		shop.refresh(progress.acorns, progress.owned, progress.equipped)


# --- Shop --------------------------------------------------------------------------------

func open_shop() -> void:
	if mode != Mode.WALK:
		return
	snowballs.cancel_charge(false)
	mode = Mode.SHOP
	player.controls_enabled = false
	_capture_mouse(false)
	_blend_camera()
	viewmodel.show_item("")
	hud.set_prompts([])
	_last_prompts = []
	hud.set_hud_visible(false)
	shop.open(Catalog.shop_items(progress.stock, is_blitz()), progress.acorns, progress.owned, progress.equipped)


func _on_shop_closed() -> void:
	if mode != Mode.SHOP:
		return
	mode = Mode.WALK
	player.controls_enabled = true
	_esc_block = 0.3
	_blend_camera()
	hud.set_hud_visible(true)
	_capture_mouse(true)


func _on_purchase_requested(id: String) -> void:
	var err := progress.buy(id)
	if err != "":
		Audio.play("deny")
		hud.show_notification(err)
	else:
		Audio.play("buy")
		_apply_purchase(id)
		tutorial.on_purchase()
	if shop.is_open():
		shop.refresh(progress.acorns, progress.owned, progress.equipped, Catalog.shop_items(progress.stock, is_blitz()))


func _on_equip_requested(id: String) -> void:
	if Catalog.is_machine(id) and machines.has(id):
		hud.show_notification(tr("The %s waits by the workshop.") % Catalog.item(id)["name"])
	if progress.equip(id):
		Audio.play("equip")
	if shop.is_open():
		shop.refresh(progress.acorns, progress.owned, progress.equipped)


func _apply_purchase(id: String) -> void:
	var item_name: String = Catalog.item(id)["name"]
	if Catalog.is_consumable(id):
		hud.show_notification(tr("Bought: %s (%d in your pocket)") % [item_name, progress.count(id)], Catalog.icon_path(id))
		return
	if Catalog.BUCKET_CAPACITY.has(id):
		receiver.show_rate(progress.bucket_capacity())
	elif id == "sled":
		sled = Sled.new()
		sled.name = "Sled"
		world.add_child(sled)
		sled.start_at(player.global_position - player.flat_forward() * 1.5)
	elif Catalog.is_machine(id):
		_spawn_machine(id)
		if tips_enabled:
			machine_tips.on_machine_bought(id)
		hud.show_notification(tr("Bought: %s (parked outside)") % item_name, Catalog.icon_path(id))
		return
	hud.show_notification(tr("Bought: %s") % item_name, Catalog.icon_path(id))


## Puts back what a save says the player owns: the sled, the machines at their parking spots, the bucket rate.
## Not called any more (every session starts from nothing); kept for an endless mode and menu_test.
func _restore_progress() -> void:
	if not progress.load_saved():
		return
	receiver.show_rate(progress.bucket_capacity())
	if progress.has("sled"):
		sled = Sled.new()
		sled.name = "Sled"
		world.add_child(sled)
		sled.start_at(player.global_position - player.flat_forward() * 1.5)
	for id in Catalog.MACHINES:
		if progress.has(id):
			_spawn_machine(id)


func _feed(units: float) -> void:
	if Net.online:
		Net.send_feed(units)
	else:
		receiver.feed(units)


## Machines park side by side; online each player has two spots of its own (by its slot in the party).
func _parking_spot(index: int) -> Transform3D:
	if Net.online:
		return world.online_parking(int(Net.players.get(Net.my_id(), {}).get("slot", 0)), index)
	return world.parking_spot(index)


# --- Online ------------------------------------------------------------------------------

func _join_online() -> void:
	remotes = RemotePlayers.new()
	remotes.name = "RemotePlayers"
	remotes.fx = fx
	world.add_child(remotes)
	for id in Net.players:
		remotes.names[int(id)] = Net.players[id]["name"]
	snow.refill_scale = Net.refill_scale
	snow.edited.connect(Net.send_snow)
	Net.snow_op.connect(snow.apply_remote)
	Net.snow_rows.connect(snow.decode_rows)
	Net.belt_bucket.connect(_on_net_belt_bucket)
	Net.belt_feed.connect(_on_net_belt_feed)
	Net.player_state.connect(remotes.apply)
	Net.firework.connect(fireworks.launch)
	Net.dazed_report.connect(fireworks.on_dazed_report)
	Net.snowball.connect(snowballs.launch)
	Net.snowball_hit.connect(snowballs.on_hit_report)
	Net.player_left.connect(remotes.remove)
	Net.session_ended.connect(_on_session_ended)
	# Spread the party out a little around the spawn so nobody starts inside another player.
	var slot := int(Net.players.get(Net.my_id(), {}).get("slot", 0))
	var spawn := world.marker("PlayerSpawn")
	spawn.origin += spawn.basis.x * (float(slot % 4) - 1.5) * 1.2 + spawn.basis.z * float(slot / 4) * 1.2
	player.place(spawn)
	Net.send_ready()


func _on_net_belt_bucket(owner: int, units: float, look: String) -> void:
	if is_instance_valid(receiver):
		receiver.place_bucket(units, look, owner)


func _on_net_belt_feed(owner: int, units: float) -> void:
	if is_instance_valid(receiver):
		receiver.feed(units, owner)


func _exit_tree() -> void:
	if snow != null and Net.snow_op.is_connected(snow.apply_remote):
		Net.snow_op.disconnect(snow.apply_remote)
	if snow != null and Net.snow_rows.is_connected(snow.decode_rows):
		Net.snow_rows.disconnect(snow.decode_rows)
	if Net.belt_bucket.is_connected(_on_net_belt_bucket):
		Net.belt_bucket.disconnect(_on_net_belt_bucket)
	if Net.belt_feed.is_connected(_on_net_belt_feed):
		Net.belt_feed.disconnect(_on_net_belt_feed)
	if remotes != null and Net.player_state.is_connected(remotes.apply):
		Net.player_state.disconnect(remotes.apply)
	if remotes != null and Net.player_left.is_connected(remotes.remove):
		Net.player_left.disconnect(remotes.remove)
	if fireworks != null and Net.firework.is_connected(fireworks.launch):
		Net.firework.disconnect(fireworks.launch)
	if fireworks != null and Net.dazed_report.is_connected(fireworks.on_dazed_report):
		Net.dazed_report.disconnect(fireworks.on_dazed_report)
	if snowballs != null and Net.snowball.is_connected(snowballs.launch):
		Net.snowball.disconnect(snowballs.launch)
	if snowballs != null and Net.snowball_hit.is_connected(snowballs.on_hit_report):
		Net.snowball_hit.disconnect(snowballs.on_hit_report)
	if Net.session_ended.is_connected(_on_session_ended):
		Net.session_ended.disconnect(_on_session_ended)


## What the other players need to draw this one (see RemotePlayers).
func state_for_net() -> Dictionary:
	var item := ""
	if mode == Mode.WALK:
		item = progress.equipped
		if progress.bucket > 0.0 and (world.is_inside(player.global_position) or not can_collect()):
			item = "bucket"
	var ms := {}
	for id in machines:
		var m: Machine = machines[id]
		ms[id] = [m.global_position, m.global_rotation.y]
	var pos := driving.global_position if mode == Mode.DRIVE else player.global_position
	return {"p": pos, "y": player.yaw, "i": item, "b": progress.bucket_look(),
		"d": driving.id if mode == Mode.DRIVE else "", "m": ms,
		"s": sled.global_position if sled != null else null, "z": fireworks.dazed() or snowballs.stunned(),
		"r": mode == Mode.WALK and player.sprinting,
		"k": mode == Mode.WALK and snowballs.knocked_down(),
		"c": snappedf(snowballs.charge_ratio(), 0.05) if mode == Mode.WALK else 0.0,
		"g": _dig_seq,
		"t": _throw_seq}


func _on_dig_started() -> void:
	_dig_seq += 1
	if Net.online:
		_state_t = minf(_state_t, 0.01)


func notify_throw() -> void:
	_throw_seq += 1
	if Net.online:
		_state_t = minf(_state_t, 0.01)


func _send_state(delta: float) -> void:
	_state_t -= delta
	if _state_t <= 0.0:
		_state_t = 1.0 / float(NetConfig.get_value("state_rate"))
		Net.send_state(state_for_net())


## Back to the main menu (leaves the party when online). Progress is already saved.
func _to_menu() -> void:
	if Net.online:
		Net.leave()
	_capture_mouse(false)
	get_tree().paused = false
	get_tree().change_scene_to_file.call_deferred(MENU_SCENE)


func _on_session_ended(_why: String) -> void:
	_capture_mouse(false)
	get_tree().paused = false
	get_tree().change_scene_to_file.call_deferred(MENU_SCENE)


func _spawn_machine(id: String) -> void:
	var m := Machine.new()
	world.add_child(m)
	m.setup(id, snow, is_blitz())
	var t := _parking_spot(machines.size())
	for i in 8:            # a machine may stand on its spot already: take the first free one
		var c := _parking_spot(i)
		var taken := false
		for other in machines.values():
			if (other as Node3D).global_position.distance_to(c.origin) < 3.5:
				taken = true
		if not taken:
			t = c
			break
	t.origin.y += 0.3
	m.global_transform = t
	m.scooped.connect(func(p: Vector3, d: Vector3):
		fx.burst(p, d, 14)
		juice.scooped(m))
	machines[id] = m


# --- Machines ----------------------------------------------------------------------------

func _enter_machine(m: Machine) -> void:
	snowballs.cancel_charge(false)
	mode = Mode.DRIVE
	driving = m
	m.driven = true
	m.look_yaw = 0.0
	Audio.play("get_in")
	Audio.play("plow_start" if m.id == "snowplow" else "dozer_start")
	player.controls_enabled = false
	player.process_mode = Node.PROCESS_MODE_DISABLED
	player.collision_layer = 0
	_blend_camera()
	viewmodel.show_item("")


func _exit_machine() -> void:
	var m := driving
	m.driven = false
	m._speed = 0.0         # an empty machine does not roll on and scoop by itself
	driving = null
	mode = Mode.WALK
	Audio.play("get_out")
	player.process_mode = Node.PROCESS_MODE_INHERIT
	player.collision_layer = 4
	player.controls_enabled = true
	player.global_position = _free_spot_beside(m)
	player.velocity = Vector3.ZERO
	player.yaw = m.global_rotation.y
	player.pitch = 0.0
	_blend_camera()


func _free_spot_beside(m: Machine) -> Vector3:
	var space := world.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = Player.RADIUS
	cap.height = Player.HEIGHT
	q.shape = cap
	q.collision_mask = 1 | 8
	var from := m.global_position + Vector3.UP * 1.0
	var inside := world.is_inside(m.global_position)
	# Left, right, behind, in front: the first spot that is free and in plain reach (no wall
	# in between, so a machine parked against the workshop never drops the player indoors).
	for off in [Vector3(-2.2, 0, 0), Vector3(2.2, 0, 0), Vector3(0, 0, 3.0), Vector3(0, 0, -3.4)]:
		var p: Vector3 = m.global_position + m.global_basis * off
		p.y = maxf(p.y, snow.depth_at(p.x, p.z)) + 0.1
		if world.is_inside(p) != inside:
			continue
		var ray := PhysicsRayQueryParameters3D.create(from, p + Vector3.UP * 0.9, 1)
		if not space.intersect_ray(ray).is_empty():
			continue
		q.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP * (Player.HEIGHT * 0.5 + 0.05))
		if space.intersect_shape(q, 1).is_empty():
			return p
	return m.global_position + Vector3.UP * 2.5


func _drive() -> void:
	if spotlight_active():
		actions = []
		return
	var m := driving
	if m.is_full() and not _hopper_full_told:
		_hopper_full_told = true
		Audio.play("notify")
		hud.show_notification(tr("The hopper is full. Unload it at the snow melter!"), Catalog.icon_path(m.id))
	elif not m.is_full():
		_hopper_full_told = false
	actions = []
	if m.hopper >= 0.5 and not world.is_inside(m.global_position) \
			and _near_point(world.marker("IntakeHatch").origin, m.global_position, HATCH_RANGE):
		actions.append({"keys": ["E"], "text": tr("Unload"), "do": _unload_machine})
	else:
		actions.append({"keys": ["E"], "text": tr("Get out"), "do": _exit_machine})
	actions.append({"keys": ["W", "S"], "text": tr("Drive")})
	actions.append({"keys": ["A", "D"], "text": tr("Steer")})
	if Input.is_action_just_pressed("interact"):
		_run_first_action("E")


func _near_point(a: Vector3, b: Vector3, range_m: float) -> bool:
	return Vector2(a.x - b.x, a.z - b.z).length() < range_m


func _unload_machine() -> void:
	var units := driving.take_all()
	_feed(units)
	machine_tips.on_unload()
	Audio.play("unload")


# --- Camera and HUD ----------------------------------------------------------------------

func _blend_camera() -> void:
	_cam_from = cam.global_transform
	_cam_blend = 0.0


func _update_camera(delta: float) -> void:
	var target: Transform3D
	match mode:
		Mode.WALK:
			# Never let the eye end up inside a parked machine (its blade and chimney stick out of
			# the collision capsule).
			for m in machines.values():
				(m as Machine).push_out(player, player.eye_transform().origin, cam.near + 0.12)
			target = player.eye_transform()
		Mode.DRIVE:
			target = driving.seat_transform()
		Mode.SHOP:
			target = world.marker("ShopCamera")
	var t := target
	if _cam_blend < 1.0:
		_cam_blend = minf(1.0, _cam_blend + delta / CAMERA_BLEND)
		t = _cam_from.interpolate_with(target, ease(_cam_blend, -2.0))
	if clock_blend > 0.0:
		t = t.interpolate_with(_look_view(), smoothstep(0.0, 1.0, clock_blend))
	elif _spot_blend > 0.0:
		t = t.interpolate_with(_spotlight_view(), smoothstep(0.0, 1.0, _spot_blend))
	if shake > 0.0:
		shake = maxf(0.0, shake - delta * 0.8)
		var a := shake * shake * 0.18 if Juice.shake_on() else 0.0
		t.origin += Vector3(randf_range(-a, a), randf_range(-a, a) * 0.6, randf_range(-a, a))
		t.basis = t.basis.rotated(t.basis.z.normalized(), randf_range(-a, a) * 0.15)
	t = juice.camera(t, delta)
	if mode == Mode.WALK and _spot_blend <= 0.01:
		t = fireworks.wobble(t)
		t = snowballs.camera(t)
	cam.global_transform = t
	cam.fov = lerpf(_spot_base_fov, _spot_fov, smoothstep(0.0, 1.0, _spot_blend))
	vm_cam.global_transform = t
	vm_cam.fov = cam.fov
	viewmodel.visible = mode == Mode.WALK and clock_blend <= 0.0 and _spot_blend < 0.15


func _update_hud(inside: bool) -> void:
	if mode == Mode.SHOP:
		return
	var title := tr("Collect snow")
	var value := progress.bucket
	var cap := float(progress.bucket_capacity())
	if sled != null:
		value += progress.sled
		cap += Catalog.SLED_CAPACITY
	if mode == Mode.DRIVE:
		title = tr("Unload at the melter") if driving.is_full() else tr("Fill the hopper")
		value = driving.hopper
		cap = driving.capacity()
	elif inside and carried_load() > 0.0:
		title = tr("Put it on the belt")
	elif not can_collect():
		title = tr("Load the snow melter")
	var objective := [title, roundf(value), cap]
	if tutorial.showing() or machine_tips.showing():
		objective = ["", 0.0, 0.0]     # the tutorial note stands in for the objective
	if objective != _last_objective:
		_last_objective = objective
		hud.set_objective(objective[0], objective[1], objective[2])

	var prompts := []
	if finale.done:
		pass
	elif not mouse_captured and mode != Mode.SHOP and not snow_map.is_open():
		prompts.append({"keys": ["LMB"], "text": tr("Click to play")})
		prompts.append({"keys": ["ESC"], "text": tr("Main menu")})
	for a in ([] if finale.done else actions):     # nothing to do once the session ended
		prompts.append({"keys": a["keys"], "text": a["text"]})
	var clock_known := Net.online or not tutorial.active or tutorial.step >= Tutorial.Step.CLOCK   # online shares the room clock from the start
	if can_look_at_clock() and not finale.done and clock_known and not snow_map.is_open() and not board_looking:
		prompts.append({"keys": ["T"], "text": tr("Clock")})
	if mode == Mode.WALK and mouse_captured and not snow_map.is_open() and not finale.done and clock_blend <= 0.0:
		prompts.append({"keys": ["M"], "text": tr("Map")})
	if prompts != _last_prompts:
		_last_prompts = prompts
		hud.set_prompts(prompts)

	hud.set_clock(finale.enabled and clock_known, finale.hours(), finale.goal_progress(), drama.active())
	_update_race()
	hud.set_hp(hp, MAX_HP, _invuln_t > 0.0)
	hud.set_boss(events.boss_active(), tr("Mouse King"), events.boss_crowns(), MouseKing.MAX_CROWNS)
	hud.set_raid_alert(not events.boss_active() and (events.tree_under_raid() or events.tree_raiders_active()), tr("Mice are raiding the Tree!"))
	var target_hit: bool = events.mouse_in_reach(cam.global_position, -cam.global_basis.z, REACH) != null \
			or events.boss_in_reach(cam.global_position, -cam.global_basis.z, REACH)
	var highlight: bool = aim.get("snow", false) or target_hit or actions.any(func(a): return "E" in a["keys"])
	hud.set_crosshair(mode == Mode.WALK and clock_blend <= 0.0 and _spot_blend <= 0.05 and not snow_map.is_open(), mode == Mode.WALK and highlight)

	var viewer_pos: Vector3 = driving.global_position if mode == Mode.DRIVE and driving != null else player.global_position
	var marker_at = null
	var marker_urgent := false
	var icon := Catalog.icon_path("bucket_1")
	var tut_at = tutorial.marker() if mode == Mode.WALK and clock_blend <= 0.0 else null
	var tips_at = machine_tips.marker() if clock_blend <= 0.0 else null
	if tips_at != null:
		marker_at = tips_at
		icon = Catalog.icon_path(machine_tips.machine_id)
	elif tut_at != null:
		marker_at = tut_at
		if tutorial.step == Tutorial.Step.BUY:
			icon = Catalog.icon_path("acorn")
	elif clock_blend > 0.0:
		pass
	elif events.boss_active() and viewer_pos.distance_to(events.mouse_king.global_position) > 5.5:
		marker_at = events.mouse_king.global_position + Vector3.UP * (MouseKing.HEIGHT + 0.8)
		icon = Catalog.icon_path("acorn")
		marker_urgent = true
	elif (events.tree_under_raid() or events.tree_raiders_active()) and viewer_pos.distance_to(events.tree_pos()) > 9.0:
		marker_at = events.tree_pos() + Vector3.UP * 5.2
		icon = Catalog.icon_path("acorn")
		marker_urgent = true
	elif mode == Mode.WALK and carried_load() > 0.0 and inside:
		marker_at = world.marker("ConveyorStart").origin + Vector3.UP * 0.6
	elif mode == Mode.WALK and not can_collect():
		marker_at = world.marker("IntakeHatch").origin + Vector3.UP * 1.9
	elif mode == Mode.DRIVE and driving.hopper > 0.0:    # any snow aboard: show where it goes
		marker_at = world.marker("IntakeHatch").origin + Vector3.UP * 1.9
		icon = Catalog.icon_path(driving.id)
	if snow_map.is_open():
		marker_at = null
	if marker_at != null and world_view.size.x > 0 and world_view.size.y > 0 and (not cam.is_position_behind(marker_at) or marker_urgent):
		var screen_pos: Vector2
		if not cam.is_position_behind(marker_at):
			var scale := screen.size / Vector2(world_view.size)
			screen_pos = screen.global_position + cam.unproject_position(marker_at) * scale
		else:
			var local_dir: Vector3 = cam.global_transform.affine_inverse() * marker_at
			var edge_x := screen.size.x - 64.0 if local_dir.x >= 0.0 else 64.0
			screen_pos = screen.global_position + Vector2(edge_x, screen.size.y * 0.48)
		hud.set_world_marker(true, screen_pos, icon)
		_marker_shown = true
	elif _marker_shown:
		hud.set_world_marker(false)
		_marker_shown = false


# --- The tower clock and the end of the session ----------------------------------------

## Share of the snow that lay in the SnowArea at the start of the session which is gone now, 0..1. It can fall
## again: dug ground fills back up. Measured twice a second (Finale.measure); the goal is Catalog.CLEAR_GOAL of it.
## The HUD shows cleared_fraction() / CLEAR_GOAL as "82%".
func cleared_fraction() -> float:
	return finale.cleared if finale != null else 0.0


## T works on foot, offline (online the clock does not run yet).
## For the scripts that compile before the autoloads (Tutorial): Net through main.
func is_online() -> bool:
	return Net.online


func is_blitz() -> bool:
	return finale != null and finale.is_blitz


func should_start_tutorial() -> bool:
	return not Tutorial.seen() or (Net.online and is_blitz())


func can_look_at_clock() -> bool:
	return mode == Mode.WALK and not Net.online and _clock_view != Transform3D.IDENTITY


## Where the camera flies while clock_blend rises: the records board when reading it, the tower clock otherwise.
func _look_view() -> Transform3D:
	return board.view() if board_looking and board != null else _clock_view


## Hangs the records board on the workshop facade, left of the door past the window: a ray finds the wall.
func _place_board() -> void:
	board = RecordBoard.new()
	board.finale = finale
	board.name = "RecordBoard"
	world.add_child(board)
	var door := world.marker("WorkshopDoor").origin
	var at := door + Vector3(-6.42, 1.62, 0.0)
	board.global_transform = Transform3D(Basis.IDENTITY, Vector3(at.x, at.y, world.interior_box.end.z + 0.25))
	Records.fetch()
	# the wall's colliders are in the physics space after a physics step
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_instance_valid(board):
		return
	var q := PhysicsRayQueryParameters3D.create(at + Vector3(0, 0, 3.0), at + Vector3(0, 0, -6.0), 1)
	var hit := world.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		board.global_position.z = hit.position.z + 0.02


func _board_near() -> bool:
	var d := board.global_position - player.global_position
	if Vector2(d.x, d.z).length() > 2.6:
		return false
	return (-cam.global_basis.z).dot((board.global_position - cam.global_position).normalized()) > 0.6


func _look_at_board() -> void:
	board_looking = true


## A spot in front of the town-facing dial, a little below its centre, looking up at it.
func _make_clock_view() -> Transform3D:
	var f := finale.town_face()
	if f.is_empty():
		return Transform3D.IDENTITY
	var n: Vector3 = f["normal"]
	var p: Vector3 = f["pos"]
	var eye := p + Vector3(n.x, 0.0, n.z).normalized() * CLOCK_VIEW_DIST + Vector3.DOWN * 3.0
	return Transform3D(Basis.looking_at(p - eye, Vector3.UP), eye)


func spotlight_active() -> bool:
	return _spot_t > 0.0 or _spot_blend > 0.01


## Brief dramatic camera zoom & letterbox banner for Tree Raid and Mouse King arrival.
func start_spotlight(target_node: Node3D, fallback_pos: Vector3, focus_y: float, dist: float, cam_y: float,
		hold_sec: float, title: String, subtitle: String, gold_accent: bool = false, fov_target: float = 52.0,
		force: bool = false) -> void:
	if not force and not cinematics_enabled:
		return
	if finale.done or mode == Mode.SHOP or snow_map.is_open() or _clock_forced or clock_looking:
		return
	_spot_node = target_node
	_spot_fallback = fallback_pos
	_spot_focus_y = focus_y
	_spot_dist = dist
	_spot_cam_y = cam_y
	_spot_hold = maxf(0.4, hold_sec)
	_spot_fov = fov_target
	_spot_face_target = target_node is MouseKing
	_spot_t = _spot_in + _spot_hold + _spot_out
	snowballs.cancel_charge(false)
	if mode == Mode.WALK:
		player.controls_enabled = false
		player.velocity.x = 0.0
		player.velocity.z = 0.0
	elif mode == Mode.DRIVE and driving != null:
		driving._speed = 0.0
	hud.set_cinema_banner(true, title, subtitle, gold_accent)


func _skip_spotlight() -> void:
	if _spot_t > _spot_out:
		_spot_t = _spot_out


func _cancel_spotlight() -> void:
	if _spot_t <= 0.0 and _spot_blend <= 0.0:
		return
	_spot_t = 0.0
	_spot_blend = 0.0
	_spot_node = null
	hud.set_cinema_banner(false)
	if mode == Mode.WALK and not finale.done and not snow_map.is_open() and not clock_looking:
		player.controls_enabled = true


func _update_spotlight(delta: float) -> void:
	if _spot_t <= 0.0:
		if _spot_blend > 0.0:
			_spot_blend = 0.0
			hud.set_cinema_banner(false)
		return
	if mode == Mode.SHOP or snow_map.is_open() or finale.done or _clock_forced:
		_cancel_spotlight()
		return
	_spot_t = maxf(0.0, _spot_t - delta)
	var total := _spot_in + _spot_hold + _spot_out
	var elapsed := total - _spot_t
	if elapsed < _spot_in:
		_spot_blend = clampf(elapsed / _spot_in, 0.0, 1.0)
	elif _spot_t < _spot_out:
		_spot_blend = clampf(_spot_t / _spot_out, 0.0, 1.0)
		hud.set_cinema_banner(false)
	else:
		_spot_blend = 1.0
	if _spot_t <= 0.0:
		_spot_blend = 0.0
		_spot_node = null
		hud.set_cinema_banner(false)
		if mode == Mode.WALK and not finale.done and not snow_map.is_open() and not clock_looking:
			player.controls_enabled = true


func _spotlight_view() -> Transform3D:
	var base_pos := _spot_fallback
	var forward := Vector3(0.45, 0.0, 0.89).normalized()
	if _spot_node != null and is_instance_valid(_spot_node) and _spot_node.visible:
		if _spot_face_target:
			base_pos = _spot_node.global_position
			# Heroic front-3/4 angle facing the Mouse King so his face, saber, and 5 crowns fill the shot
			var king_fwd := -_spot_node.global_basis.z
			king_fwd.y = 0.0
			if king_fwd.length() > 0.1:
				forward = king_fwd.normalized().rotated(Vector3.UP, 0.34)
		else:
			# Frame both the Great Christmas Tree and the rushing raiders together
			var mid := _spot_fallback.lerp(_spot_node.global_position, 0.38)
			base_pos = mid
			var to_raider := _spot_node.global_position - _spot_fallback
			to_raider.y = 0.0
			if to_raider.length() > 0.2:
				forward = to_raider.normalized().rotated(Vector3.UP, 0.38)
	var focus := base_pos + Vector3.UP * _spot_focus_y
	var eye := base_pos + forward * _spot_dist + Vector3.UP * _spot_cam_y
	if snow != null:
		eye.y = maxf(eye.y, snow.depth_at(eye.x, eye.z) + 1.1)
	if eye.distance_to(focus) < 0.25:
		eye = focus + Vector3(0.0, 1.5, 4.0)
	return Transform3D(Basis.looking_at(focus - eye, Vector3.UP), eye)


func _update_clock_look(delta: float) -> void:
	if board_looking and (mode != Mode.WALK or finale.done or snow_map.is_open()):
		board_looking = false
	var want := _clock_forced or board_looking or (can_look_at_clock() and Input.is_action_pressed("look_clock") and not finale.done and not snow_map.is_open())
	if want != clock_looking:
		clock_looking = want
		if mode == Mode.WALK:
			player.controls_enabled = not want and not finale.done and not snow_map.is_open()
		if want:
			player.velocity.x = 0.0
			player.velocity.z = 0.0
	clock_blend = move_toward(clock_blend, 1.0 if clock_looking else 0.0, delta / CLOCK_BLEND)
	if clock_blend >= 0.95 and not finale.done and not board_looking:     # the forced fly to the clock at the end is not the tutorial step
		tutorial.on_clock_looked()


## The party race (co-op): my place on the HUD plate and a ding or a thud when someone is overtaken.
func _update_race() -> void:
	_race_toast_t = maxf(0.0, _race_toast_t - get_process_delta_time())
	if not Net.online or finale.done or Net.players.size() < 2:
		if _race_place != 0:
			hud.set_race(false)
			_race_place = 0
			_race_seen = -1
		return
	if _race_seen == Net.stats_count:
		return
	_race_seen = Net.stats_count
	var list := PartyRace.standings(Net.session_stats, PartyRace.names())
	var me := Net.my_id()
	var p := PartyRace.place_of(list, me)
	if p == 0:
		hud.set_race(false)
		return
	hud.set_race(true, p, list.size(), PartyRace.gap_text(list, me))
	var mine := float(list[p - 1]["snow"])
	if _race_place != 0 and p != _race_place and _race_toast_t <= 0.0:
		if p < _race_place and mine > 0.0 and p < list.size():
			Audio.play("overtake")
			hud.show_notification(tr("You overtook %s") % str(list[p]["name"]))
			_race_toast_t = 4.0
		elif p > _race_place and float(list[p - 2]["snow"]) > 0.0:
			Audio.play("overtaken")
			hud.show_notification(tr("%s overtook you") % str(list[p - 2]["name"]))
			_race_toast_t = 4.0
	_race_place = p


## Deals damage to the player on foot from mice or the Mouse King's saber.
func damage_player(amount: int, from_pos: Vector3, is_boss: bool = false) -> bool:
	if amount <= 0 or finale.done or mode != Mode.WALK or spotlight_active() or _invuln_t > 0.0:
		return false
	if world.is_inside(player.global_position):
		return false
	hp = maxi(0, hp - amount)
	_invuln_t = HIT_INVULN
	_heal_t = 0.0
	shake = maxf(shake, 0.52 if is_boss else 0.30)
	hud.flash_damage(is_boss)
	Audio.play("mouse_bonk")
	var push := player.global_position - from_pos
	push.y = 0.0
	if push.length() < 0.05:
		push = -player.flat_forward()
	push = push.normalized()
	player.velocity.x = push.x * (6.2 if is_boss else 4.0)
	player.velocity.z = push.z * (6.2 if is_boss else 4.0)
	player.velocity.y = maxf(player.velocity.y, 2.2)
	if hp <= 0:
		if Net.online:
			# In co-op, drop half your bucket snow and get knocked down briefly instead of ending the room for everyone
			progress.bucket = maxf(0.0, progress.bucket * 0.5)
			hp = MAX_HP
			_invuln_t = 3.2
			hud.show_notification(tr("The Mouse King knocked you down!") if is_boss else tr("The mice overwhelmed you!"))
		else:
			if finale.enabled:
				finale.fail_by_defeat()
	elif is_boss:
		hud.show_notification(tr("The Mouse King struck you! Retreat to the workshop to recover."))
	return true


func _update_hp(delta: float, inside: bool) -> void:
	if _invuln_t > 0.0:
		_invuln_t = maxf(0.0, _invuln_t - delta)
	if inside and hp < MAX_HP and not finale.done:
		_heal_t += delta
		if _heal_t >= HEAL_INTERVAL:
			_heal_t = 0.0
			hp = mini(MAX_HP, hp + 1)
			Audio.play("notify")
	else:
		_heal_t = 0.0


func _on_finale_ended(won: bool) -> void:
	_cancel_spotlight()
	snowballs.cancel_charge(false)
	actions = []           # _walk/_drive stop: their last prompts would stay up doing nothing
	player.controls_enabled = false
	if driving != null:
		driving.driven = false
		driving._speed = 0.0
	_clock_forced = _clock_view != Transform3D.IDENTITY
	var end_msg := tr("Christmas is saved!") if won else (
		tr("Defeated by the Mouse King!") if finale.defeated_by_mice else tr("Midnight. The clock strikes twelve."))
	hud.show_notification(end_msg)
	var machines_bought := 0
	for id in progress.owned:
		if Catalog.is_machine(id):
			machines_bought += 1
	var stats := {"hours": finale.end_hours, "melted": finale.melted, "earned": finale.earned,
		"cleared": finale.goal_progress(), "mice": events.mice_caught, "machines": machines_bought,
		"close_call": MidnightDrama.is_close_call(finale), "defeated_by_mice": finale.defeated_by_mice}
	if stats["close_call"]:
		Audio.play("close_call")
	if Net.online:
		var names := {}
		for id in Net.players:
			names[int(id)] = str(Net.players[id]["name"])
		stats["titles"] = Titles.coop(Net.session_stats, names)
		stats["online"] = true
		stats["standings"] = PartyRace.standings(Net.session_stats, names)
		stats["me"] = Net.my_id()
	else:
		stats["titles"] = Titles.solo({"won": won, "cleared": finale.goal_progress(), "melted": finale.melted,
			"stolen": events.stolen, "hits": snowballs.hits, "thrown": snowballs.thrown}, Net.player_name())
	# a solo session goes on the records board by the workshop door; a party goes once, by the race winner's
	# client, under the winner's name and marked with the party size
	var standings: Array = stats.get("standings", [])
	var party_winner := Net.online and standings.size() > 1 and PartyRace.place_of(standings, Net.my_id()) == 1
	if not Net.online or party_winner:
		var e := stats.duplicate()
		e.erase("titles")
		e.erase("standings")
		e.erase("me")
		e.erase("online")
		e["won"] = won
		e["name"] = str(GameSettings.get_value("name"))
		if party_winner:
			e["party"] = standings.size()
		stats["record_id"] = Records.add(e)["id"]
	await get_tree().create_timer(RESULT_DELAY).timeout
	if not is_inside_tree():
		return
	# the share stays as it was at the verdict, and reads like the HUD: progress toward the goal, 100% = saved
	result = ResultScreen.new()
	result.name = "Result"
	result.setup(won, stats)
	result.play_again.connect(_play_again)
	result.main_menu.connect(_to_menu)
	add_child(result)
	_capture_mouse(false)
	get_tree().paused = true


## A new session from nothing: the game scene again, without the story.
func _play_again() -> void:
	Finale.replay = true
	get_tree().paused = false
	if get_tree().current_scene == self:
		get_tree().reload_current_scene.call_deferred()
		return
	# test scripts add the game under the root themselves: swap this node for a fresh one
	var parent := get_parent()
	var fresh := (load(scene_file_path if scene_file_path != "" else "res://scenes/main.tscn") as PackedScene).instantiate()
	queue_free()
	parent.add_child.call_deferred(fresh)
