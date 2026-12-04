extends Control

# Main scene root:
# - Crisp 640x360 retro SubViewport scaled 2x with Nearest filter + cozy warm Bayer 4x4 shader!
# - Full-resolution Drosselmeyer Shop & clean HUD outside SubViewportContainer!
var _viewport_container: SubViewportContainer
var _viewport: SubViewport
var _ps1_mat: ShaderMaterial

var _snow: SnowField
var _player: SnowPlayer
var _world: WorldManager
var _audio: AudioSynth
var _hud: HudLayer
var _storm_fx: float = 0.0
var _freeze_fx: float = 0.0
var _cozy_fx: float = 0.0
var _damage_flash: float = 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	_viewport_container = SubViewportContainer.new()
	_viewport_container.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_viewport_container.position = Vector2.ZERO
	_viewport_container.stretch = false
	_viewport_container.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_viewport_container.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_ps1_mat = ShaderMaterial.new()
	_ps1_mat.shader = load("res://shaders/ps1_post.gdshader")
	_ps1_mat.set_shader_parameter("enabled", GameState.ps1_enabled)
	_ps1_mat.set_shader_parameter("low_res", Vector2(640.0, 360.0))
	_viewport_container.material = _ps1_mat
	add_child(_viewport_container)

	_viewport = SubViewport.new()
	_viewport.size = Vector2i(640, 360)
	_viewport.size_2d_override_stretch = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.handle_input_locally = false
	_viewport_container.add_child(_viewport)

	get_tree().root.size_changed.connect(_fit_viewport)
	_fit_viewport()

	_audio = AudioSynth.new()
	add_child(_audio)

	_snow = SnowField.new()
	_snow.name = "SnowField"
	_viewport.add_child(_snow)

	_player = SnowPlayer.new()
	_player.name = "SnowPlayer"
	_viewport.add_child(_player)

	_world = WorldManager.new()
	_world.name = "WorldManager"
	_viewport.add_child(_world)

	_player.setup(_snow, _audio)
	_world.setup(_snow, _player, _audio)

	_player.snowball_thrown.connect(_world.spawn_snowball)
	_player.snow_dug.connect(_world.spawn_dig_burst)
	_player.steam_emitted.connect(_world.spawn_steam_puff)
	_player.plow_sweep.connect(func(p: Vector3, r: float): _world.try_bonk_mouse_near(p, r, 2))

	_hud = HudLayer.new()
	add_child(_hud)
	_hud.start_solo_pressed.connect(_on_start_solo)
	_hud.start_coop_pressed.connect(_on_start_coop)
	_hud.purchase_succeeded.connect(func(is_steam: bool): _audio.play_upgrade(is_steam))
	_hud.drink_bought.connect(func(): _audio.play_sip())
	_hud.next_night_pressed.connect(_on_next_night)

	GameState.ps1_toggled.connect(_on_ps1_toggled)
	GameState.player_damaged.connect(func(amt: float): _damage_flash = maxf(_damage_flash, amt))
	GameState.reset_requested.connect(_on_reset_world)


func _process(delta: float) -> void:
	if _hud != null and _player != null:
		_hud.near_shop = _player.near_shop
		_player.shop_open = _hud.shop_open
	# Drive Blizzard Frost, Hypothermia Ice Rim, Cozy Fireplace Glow & Damage Flash uniforms!
	var target_storm := (0.45 + float(GameState.blizzard_intensity) * 0.18) if GameState.blizzard_active else 0.0
	var target_freeze := 1.0 if GameState.is_frozen else clampf((45.0 - GameState.warmth) / 45.0, 0.0, 0.85)
	var target_cozy := 1.0 if GameState.inside_shelter else 0.0
	_storm_fx = lerpf(_storm_fx, target_storm, minf(1.0, delta * 2.2))
	_freeze_fx = lerpf(_freeze_fx, target_freeze, minf(1.0, delta * 3.0))
	_cozy_fx = lerpf(_cozy_fx, target_cozy, minf(1.0, delta * 3.5))
	_damage_flash = maxf(0.0, _damage_flash - delta * 2.6)
	if _ps1_mat != null:
		_ps1_mat.set_shader_parameter("storm_fx", _storm_fx)
		_ps1_mat.set_shader_parameter("freeze_fx", _freeze_fx)
		_ps1_mat.set_shader_parameter("cozy_warmth", _cozy_fx)
		_ps1_mat.set_shader_parameter("damage_flash", _damage_flash)


func _fit_viewport() -> void:
	var win := Vector2(get_viewport().get_visible_rect().size)
	if win.x < 10.0 or win.y < 10.0:
		return
	var target_h := 360 if GameState.ps1_enabled else mini(720, int(win.y))
	var aspect := win.x / win.y
	var target_w := maxi(320, int(round(float(target_h) * aspect)))
	_viewport.size = Vector2i(target_w, target_h)
	_ps1_mat.set_shader_parameter("low_res", Vector2(float(target_w), float(target_h)))
	_viewport_container.size = Vector2(float(target_w), float(target_h))
	_viewport_container.scale = Vector2(win.x / float(target_w), win.y / float(target_h))


func _on_ps1_toggled(enabled: bool) -> void:
	_ps1_mat.set_shader_parameter("enabled", enabled)
	_viewport_container.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if enabled else CanvasItem.TEXTURE_FILTER_LINEAR
	_fit_viewport()


func _on_start_solo(nick: String) -> void:
	Net.start_solo(nick)
	GameState.reset_run()
	_audio.start_music()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	GameState.emit_toast(GameState.tr_key("hint_welcome"), Color(1.0, 0.86, 0.44))


func _on_start_coop(room: String, nick: String) -> void:
	Net.connect_coop(room, nick)
	GameState.reset_run()
	_audio.start_music()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	GameState.emit_toast(GameState.tr_key("hint_welcome"), Color(1.0, 0.86, 0.44))


func _on_next_night() -> void:
	GameState.start_next_night()
	_player.position = Vector3(0.0, 0.0, 12.2)
	_player.yaw = 0.0
	_player.pitch = -0.14
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_reset_world() -> void:
	_snow.reset_mountain(1)
	_player.position = Vector3(0.0, 0.0, 12.2)
	_player.yaw = 0.0
	_player.pitch = -0.14


func _unhandled_input(event: InputEvent) -> void:
	if GameState.game_phase != "playing":
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if not _hud.shop_open and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_TAB or event.keycode == KEY_E:
			_hud.set_shop_open(not _hud.shop_open)
		elif event.keycode == KEY_ESCAPE:
			if _hud.shop_open:
				_hud.set_shop_open(false)
			else:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
		elif event.keycode == KEY_M:
			_audio.set_muted(not _audio._muted)
		elif event.keycode == KEY_P:
			GameState.set_ps1(not GameState.ps1_enabled)
		elif event.keycode == KEY_L:
			GameState.cycle_locale()
		elif event.keycode == KEY_K:
			GameState.spawn_mouse_king_now()
		elif event.keycode == KEY_G:
			GameState.trigger_blizzard_now()
			GameState.trigger_grinch_now()
		elif event.keycode == KEY_H:
			GameState.trigger_santa_now()
