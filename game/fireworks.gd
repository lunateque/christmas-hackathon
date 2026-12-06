class_name Fireworks
extends Node3D
## Pranks between teammates: firework rockets bought in the shop for acorns.
##   G throws a rocket along the view. It flies in an arc with a whistle and a trail of sparks and bursts when it
##   hits something, someone, or its fuse runs out. Every nutcracker close to the burst (the thrower too) is dazed:
##   thrown back, can't walk or dig for a moment, the view wobbles, stars spin over the head.
## Counterplay, all small:
##   - the rocket is slow and loud: see it, hear it, step aside (or hide in a machine: the cab keeps you safe);
##   - earmuffs (also in the shop) soak up one burst;
##   - tapping Space while dazed shakes it off sooner;
##   - after a daze nobody can be dazed again for a few seconds (no stun lock).
## Online every client flies every rocket itself (the throw is sent to all) and each player decides only about
## being dazed itself. In solo play the rockets knock out the Mouse King's thieves.
## All the numbers are in Catalog.FIREWORK.

const ROCKET := "firecracker"
const MUFFS := "earmuffs"
const GRAVITY := 9.0
const HIT_PLAYER := 0.75          # metres from a body's middle that set a rocket off
const SELF_SAFE := 0.35           # seconds before a rocket can hit its own thrower
const BODY_MID := 0.9

## Toy palette for the sparks: crimson, brass, cream, mint, violet.
const SPARK_COLORS := [Color("e0384a"), Color("f2c14e"), Color("fff1d6"), Color("7fd8b0"), Color("9d7cf0")]

var main: Node
var dazed_t := 0.0                # seconds of daze left
var immune_t := 0.0               # seconds of no-daze left after a daze
var times_dazed := 0              # (read by the tests)
var _cool := 0.0
var _rockets: Array = []          # {node, vel, t, owner}
var _time := 0.0
var _daze_len := 1.0
var _overlay: CanvasLayer
var _flash: ColorRect
var _banner: Label
var _whistle: AudioStream


func setup(main_node: Node) -> void:
	main = main_node
	_build_overlay()
	var path := Audio.DIR + "fw_whistle.wav"
	if ResourceLoader.exists(path):
		_whistle = load(path)


func dazed() -> bool:
	return dazed_t > 0.0


func cooling() -> bool:
	return _cool > 0.0


# ------------------------------------------------------------------ throwing
## G: throws a rocket from the eyes along the view. Returns false when there is none or it is too soon.
func throw() -> bool:
	if dazed() or _cool > 0.0:
		return false
	var p: Progress = main.progress
	if not p.use(ROCKET):
		Audio.play("deny")
		main.hud.show_notification(tr("No fireworks left. The shop has more."), Catalog.icon_path(ROCKET))
		return false
	_cool = float(Catalog.FIREWORK["cooldown"])
	var cam: Camera3D = main.cam
	var fwd := -cam.global_basis.z
	var origin := cam.global_position + fwd * 0.7 - cam.global_basis.y * 0.15
	var vel := fwd * float(Catalog.FIREWORK["speed"]) + Vector3.UP * 2.5
	vel += Vector3(main.player.velocity.x, 0.0, main.player.velocity.z) * 0.5
	launch(_me(), origin, vel)
	Net.send_firework(origin, vel)
	return true


## A rocket in the air: ours, or one another player threw (Net.firework).
func launch(owner: int, origin: Vector3, vel: Vector3) -> void:
	if not origin.is_finite() or not vel.is_finite():
		return
	vel = vel.limit_length(float(Catalog.FIREWORK["speed"]) * 2.0)
	var n := build_rocket()
	n.scale = Vector3.ONE * 1.5     # the toy rocket is small: bigger in the air so it can be seen coming
	add_child(n)
	n.global_position = origin
	_aim(n, vel)
	n.add_child(_trail())
	if _whistle != null:
		var s := AudioStreamPlayer3D.new()
		s.stream = _whistle
		s.volume_db = -6.0
		s.max_distance = 30.0
		s.unit_size = 4.0
		s.pitch_scale = randf_range(0.92, 1.08)
		s.bus = &"SFX"
		n.add_child(s)
		s.play()
	_rockets.append({"node": n, "vel": vel, "t": 0.0, "owner": owner})


func _aim(n: Node3D, vel: Vector3) -> void:
	if vel.length() > 0.01:
		n.basis = Basis(Quaternion(Vector3.UP, vel.normalized())).scaled(n.scale)


# ------------------------------------------------------------------ every frame
func update(delta: float) -> void:
	_time += delta
	_cool = maxf(0.0, _cool - delta)
	immune_t = maxf(0.0, immune_t - delta)
	for r in _rockets.duplicate():
		_fly(r, delta)
	if dazed_t > 0.0:
		if main.mouse_captured and Input.is_action_just_pressed("jump"):
			dazed_t -= float(Catalog.FIREWORK["mash"])
			main.shake = maxf(main.shake, 0.25)
		dazed_t -= delta
		if dazed_t <= 0.0:
			_recover()
	var k := clampf(dazed_t / 0.5, 0.0, 1.0)
	_banner.visible = dazed_t > 0.0
	_banner.modulate.a = k
	_banner.scale = Vector2.ONE * (1.0 + 0.06 * sin(_time * 9.0))


func _fly(r: Dictionary, delta: float) -> void:
	var n := r["node"] as Node3D
	var from := n.global_position
	var vel: Vector3 = r["vel"]
	vel.y -= GRAVITY * delta
	r["vel"] = vel
	r["t"] += delta
	var to := from + vel * delta
	var t: float = r["t"]
	var owner: int = r["owner"]
	# Buildings, props and parked machines (layers 1 and 8).
	var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 8)
	if main.player != null:
		q.exclude = [main.player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		_burst(r, hit.position)
		return
	var snow: SnowField = main.snow
	var ground := 0.0
	if snow != null and snow.in_area(to.x, to.z):
		ground = snow.depth_at(to.x, to.z)
	if to.y <= ground:
		_burst(r, Vector3(to.x, ground + 0.1, to.z))
		return
	for p in _bodies():
		if p["id"] == owner and t < SELF_SAFE:
			continue
		if (p["pos"] as Vector3).distance_to(to) < HIT_PLAYER:
			_burst(r, to)
			return
	var ev_fly: Events = main.events
	if ev_fly != null and ev_fly.boss_active():
		var bc: Vector3 = ev_fly.mouse_king.global_position + Vector3.UP * (MouseKing.HEIGHT * 0.5)
		if bc.distance_to(to) < MouseKing.HIT_RADIUS + 0.25:
			_burst(r, to)
			return
	n.global_position = to
	_aim(n, vel)
	if t >= float(Catalog.FIREWORK["fuse"]):
		_burst(r, to)


## Every nutcracker body: [{id, pos}] (the middle of the body).
func _bodies() -> Array:
	var out := []
	if main.mode == main.Mode.WALK:
		out.append({"id": _me(), "pos": main.player.global_position + Vector3.UP * BODY_MID})
	var rp: RemotePlayers = main.remotes
	if rp != null:
		for id in rp.ids():
			out.append({"id": id, "pos": rp.position_of(id) + Vector3.UP * BODY_MID})
	return out


# ------------------------------------------------------------------ the burst
func _burst(r: Dictionary, pos: Vector3) -> void:
	_rockets.erase(r)
	(r["node"] as Node).queue_free()
	var owner: int = r["owner"]
	_boom_fx(pos)
	Audio.play_at("fw_bang", pos)
	var radius := float(Catalog.FIREWORK["radius"])
	var me: Vector3 = main.player.global_position + Vector3.UP * BODY_MID
	var d := me.distance_to(pos)
	if d < radius * 2.5:
		main.shake = maxf(main.shake, 0.55 * (1.0 - d / (radius * 2.5)))
	if d < radius:
		_hit_me(owner, pos)
	# Solo: the Mouse King's thieves and the Mouse King himself take the bang.
	var ev: Events = main.events
	if ev != null and owner == _me():
		for m in ev.thieves.duplicate():
			if is_instance_valid(m) and m.global_position.distance_to(pos) < radius:
				ev.knock_out(m)
		if ev.boss_active() and ev.mouse_king.global_position.distance_to(pos) < radius + 1.4:
			ev.hit_boss("firework", pos)


func _hit_me(owner: int, pos: Vector3) -> void:
	if main.mode != main.Mode.WALK:
		return                    # in a machine's cab: only the shake
	if dazed() or immune_t > 0.0:
		return
	var p: Progress = main.progress
	if p.use(MUFFS):
		Audio.play("fw_muffled")
		main.hud.show_notification(tr("Your earmuffs took the bang! (%d left)") % p.count(MUFFS), Catalog.icon_path(MUFFS))
		Net.send_dazed(owner, true)
		immune_t = float(Catalog.FIREWORK["immune"])
		return
	_daze_len = float(Catalog.FIREWORK["stun"])
	dazed_t = _daze_len
	times_dazed += 1
	main.player.stunned = true
	var away: Vector3 = main.player.global_position - pos
	away.y = 0.0
	away = away.normalized() if away.length() > 0.05 else -main.player.flat_forward()
	main.player.velocity = away * float(Catalog.FIREWORK["knock"]) + Vector3.UP * 4.5
	main.shake = maxf(main.shake, 0.8)
	_flash.color.a = 0.85
	create_tween().tween_property(_flash, "color:a", 0.0, 0.6)
	Audio.play("fw_ring")
	if owner == _me():
		main.hud.show_notification(tr("Dazed by your own firework! Tap Space to shake it off."), Catalog.icon_path(ROCKET))
	else:
		main.hud.show_notification(tr("Dazed by %s's firework! Tap Space to shake it off.") % name_of(owner), Catalog.icon_path(ROCKET))
	Net.send_dazed(owner, false)


func _recover() -> void:
	dazed_t = 0.0
	immune_t = float(Catalog.FIREWORK["immune"])
	main.player.stunned = false


## Another player told everyone it was hit (Net.dazed_report). Only the thrower hears about it.
func on_dazed_report(victim: int, thrower: int, blocked: bool) -> void:
	if thrower != _me() or victim == _me():
		return
	if blocked:
		main.hud.show_notification(tr("%s's earmuffs held. Next time!") % name_of(victim), Catalog.icon_path(MUFFS))
	else:
		main.hud.show_notification(tr("Boom! %s is seeing stars.") % name_of(victim), Catalog.icon_path(ROCKET))


func name_of(id: int) -> String:
	var rp: RemotePlayers = main.remotes
	if rp != null and rp.names.has(id):
		return str(rp.names[id])
	return tr("Someone")


func _me() -> int:
	return Net.my_id() if Net.online else 0


## The dazed view: a slow drunken roll and sway, fading out with the daze.
func wobble(t: Transform3D) -> Transform3D:
	if dazed_t <= 0.0:
		return t
	var k := clampf(dazed_t / 0.6, 0.0, 1.0)
	var roll := sin(_time * 4.2) * 0.16 * k
	var sway := sin(_time * 2.7) * 0.07 * k
	t.basis = t.basis.rotated(t.basis.z.normalized(), roll).rotated(Vector3.UP, sway)
	return t


# ------------------------------------------------------------------ looks
## The rocket: a red paper tube with cream stripes, a brass cone and a wooden stick. Points along +Y.
static func build_rocket() -> Node3D:
	var root := Node3D.new()
	root.name = "Rocket"
	_cyl(root, 0.065, 0.065, 0.42, Vector3(0, 0.0, 0), Color("c62f3b"))
	for y in [-0.12, 0.0, 0.12]:
		_cyl(root, 0.069, 0.069, 0.035, Vector3(0, y, 0), Color("f6e6cf"))
	_cyl(root, 0.0, 0.075, 0.16, Vector3(0, 0.29, 0), Color("dca93a"))
	_cyl(root, 0.075, 0.075, 0.025, Vector3(0, 0.21, 0), Color("dca93a"))
	var stick := _box(root, Vector3(0.025, 0.55, 0.025), Vector3(0.075, -0.4, 0), Color("6b3b2a"))
	stick.name = "Stick"
	_cyl(root, 0.02, 0.03, 0.05, Vector3(0, -0.235, 0), Color("17131c"))      # fuse end
	return root


## Earmuffs: two fluffy cream muffs on a crimson band.
static func build_earmuffs() -> Node3D:
	var root := Node3D.new()
	root.name = "Earmuffs"
	for side in [-1.0, 1.0]:
		var muff := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.11
		s.height = 0.2
		s.radial_segments = 8
		s.rings = 4
		s.material = _mat(Color("fff1d6"))
		muff.mesh = s
		muff.position = Vector3(0.2 * side, 0, 0)
		muff.scale = Vector3(0.7, 1, 1)
		root.add_child(muff)
		_cyl(root, 0.06, 0.06, 0.04, Vector3(0.165 * side, 0, 0), Color("c62f3b")).rotation_degrees.z = 90
	for i in 13:
		var a := PI * float(i) / 12.0
		var b := _box(root, Vector3(0.07, 0.04, 0.07), Vector3(cos(a) * 0.2, sin(a) * 0.24 + 0.03, 0),
			Color("c62f3b"))
		b.rotation.z = a + PI * 0.5
	return root


static func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.85
	return m


static func _cyl(parent: Node3D, top: float, bottom: float, h: float, pos: Vector3, c: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top
	cm.bottom_radius = bottom
	cm.height = h
	cm.radial_segments = 8
	cm.rings = 1
	cm.material = _mat(c)
	mi.mesh = cm
	mi.position = pos
	parent.add_child(mi)
	return mi


static func _box(parent: Node3D, size: Vector3, pos: Vector3, c: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = _mat(c)
	mi.mesh = bm
	mi.position = pos
	parent.add_child(mi)
	return mi


static func _spark_mesh(size: float) -> BoxMesh:
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE * size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	bm.material = m
	return bm


func _trail() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 30
	p.lifetime = 0.4
	p.local_coords = false
	p.mesh = _spark_mesh(0.08)
	p.position = Vector3(0, -0.24, 0)
	p.direction = Vector3.DOWN
	p.spread = 25.0
	p.initial_velocity_min = 0.5
	p.initial_velocity_max = 1.5
	p.gravity = Vector3(0, -2.0, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var g := Gradient.new()
	g.set_color(0, Color("fff1d6"))
	g.set_color(1, Color(0.95, 0.5, 0.2, 0.0))
	p.color_ramp = g
	return p


func _boom_fx(pos: Vector3) -> void:
	var holder := Node3D.new()
	add_child(holder)
	holder.global_position = pos
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = 140
	p.lifetime = 1.3
	p.mesh = _spark_mesh(0.22)
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 6.0
	p.initial_velocity_max = 12.0
	p.damping_min = 3.0
	p.damping_max = 5.0
	p.gravity = Vector3(0, -3.5, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.3
	var colors := Gradient.new()
	colors.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	colors.offsets = PackedFloat32Array([0.0, 0.2, 0.4, 0.6, 0.8])
	colors.colors = PackedColorArray(SPARK_COLORS)
	p.color_initial_ramp = colors
	var fade := Gradient.new()
	fade.set_color(0, Color.WHITE)
	fade.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = fade
	holder.add_child(p)
	p.emitting = true
	# a bright core that pops and fades
	var core := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 8
	sm.rings = 4
	var cm := StandardMaterial3D.new()
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cm.albedo_color = Color(1.0, 0.95, 0.8, 0.9)
	sm.material = cm
	core.mesh = sm
	holder.add_child(core)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.8, 0.55)
	light.light_energy = 8.0
	light.omni_range = 12.0
	holder.add_child(light)
	var tw := create_tween().set_parallel()
	tw.tween_property(light, "light_energy", 0.0, 0.8).set_ease(Tween.EASE_OUT)
	tw.tween_property(core, "scale", Vector3.ONE * 2.2, 0.25).set_ease(Tween.EASE_OUT)
	tw.tween_property(cm, "albedo_color:a", 0.0, 0.25)
	get_tree().create_timer(1.6, false).timeout.connect(holder.queue_free)


func _build_overlay() -> void:
	_overlay = CanvasLayer.new()
	_overlay.layer = 5
	add_child(_overlay)
	_flash = ColorRect.new()
	_flash.color = Color(1.0, 0.96, 0.86, 0.0)
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(_flash)
	_banner = Label.new()
	_banner.text = tr("* DAZED *")
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_theme_font_override("font", UiStyle.display())
	_banner.add_theme_font_size_override("font_size", 46)
	_banner.add_theme_color_override("font_color", Color("f2c14e"))
	_banner.add_theme_color_override("font_outline_color", Color(0.06, 0.04, 0.08))
	_banner.add_theme_constant_override("outline_size", 10)
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_banner.offset_top = 120
	_banner.offset_left = -300
	_banner.offset_right = 300
	_banner.pivot_offset = Vector2(300, 40)
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.visible = false
	_overlay.add_child(_banner)
	var hint := Label.new()
	hint.text = tr("tap SPACE to shake it off")
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_override("font", UiStyle.text("bold"))
	hint.add_theme_font_size_override("font_size", 22)
	hint.add_theme_color_override("font_color", Color("fff1d6"))
	hint.add_theme_color_override("font_outline_color", Color(0.06, 0.04, 0.08))
	hint.add_theme_constant_override("outline_size", 8)
	hint.position = Vector2(0, 58)
	hint.size = Vector2(600, 30)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.add_child(hint)
