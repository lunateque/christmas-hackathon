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

const SPARK_SHADER := preload("res://shaders/spark_glow.gdshader")
const ROCKET := "firecracker"
const MUFFS := "earmuffs"
const GRAVITY := 7.8
const HIT_PLAYER := 1.4           # metres from a body's middle that set a rocket off
const HIT_THIEF := 1.15           # metres from a mouse thief that set a rocket off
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
var _flash_glow: TextureRect
var _flash_fx: Control
var _flash_tween: Tween
var _flash_strength := 0.0
var _flash_age := 0.0
var _hit_kick := 0.0
var _hit_side := 1.0
var _banner: Label
var _whistle: AudioStream
var _smoke_mat: ShaderMaterial
var _spark_big: QuadMesh
var _ember_mesh: QuadMesh
var _ring_torus: TorusMesh
var _glow_tex: GradientTexture2D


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
	var vel := fwd * float(Catalog.FIREWORK["speed"]) + Vector3.UP * 2.0
	vel += Vector3(main.player.velocity.x, 0.0, main.player.velocity.z) * 0.5
	if main.viewmodel != null and main.viewmodel.has_method("throw_lunge"):
		main.viewmodel.throw_lunge(1.15)
	if main.has_method("notify_throw"):
		main.notify_throw()
	launch(_me(), origin, vel)
	Net.send_firework(origin, vel)
	return true


## A rocket in the air: ours, or one another player threw (Net.firework).
func launch(owner: int, origin: Vector3, vel: Vector3) -> void:
	if not origin.is_finite() or not vel.is_finite():
		return
	vel = vel.limit_length(float(Catalog.FIREWORK["speed"]) * 2.0)
	if main.remotes != null and owner != _me() and main.remotes.has_method("trigger_throw"):
		main.remotes.trigger_throw(owner, vel)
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
	_hit_kick = move_toward(_hit_kick, 0.0, delta * 2.0)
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
	if _flash_strength > 0.005 or dazed_t > 0.0:
		_flash_age += delta
		_flash_fx.visible = true
		_flash_fx.queue_redraw()
	elif _flash_fx.visible:
		_flash_fx.visible = false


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
		if _seg_dist(from, to, p["pos"] as Vector3) < HIT_PLAYER:
			_burst(r, to)
			return
	var ev: Events = main.events
	if ev != null and owner == _me():
		for m in ev.thieves:
			if is_instance_valid(m) and _seg_dist(from, to, m.global_position + Vector3.UP * MouseThief.HEIGHT * 0.5) < HIT_THIEF:
				_burst(r, to)
				return
	if ev != null and owner == _me() and ev.boss_active():
		var bc: Vector3 = ev.mouse_king.global_position + Vector3.UP * (MouseKing.HEIGHT * 0.5)
		if _seg_dist(from, to, bc) < MouseKing.HIT_RADIUS + 0.25:
			_burst(r, to)
			return
	n.global_position = to
	_aim(n, vel)
	if t >= float(Catalog.FIREWORK["fuse"]):
		_burst(r, to)


static func _seg_dist(a: Vector3, b: Vector3, p: Vector3) -> float:
	var ab := b - a
	var len_sq := ab.length_squared()
	if len_sq < 1e-6:
		return a.distance_to(p)
	var u := clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
	return (a + ab * u).distance_to(p)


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
		main.shake = maxf(main.shake, 0.65 * (1.0 - d / (radius * 2.5)))
	if d < radius:
		_hit_me(owner, pos)
	elif d < radius * 1.85 and (_flash_tween == null or not _flash_tween.is_running()):
		var near_k := 1.0 - (d - radius) / (radius * 0.85)
		_flash_glow.modulate = Color(1.0, 0.94, 0.72, maxf(_flash_glow.modulate.a, 0.24 * near_k))
		var near_tw := create_tween()
		near_tw.tween_property(_flash_glow, "modulate:a", 0.0, 0.38).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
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
	if main.snowballs != null and main.snowballs.has_method("cancel_charge"):
		main.snowballs.cancel_charge(true)
	var p: Progress = main.progress
	if p.use(MUFFS):
		Audio.play("fw_muffled")
		main.hud.show_notification(tr("Your earmuffs took the bang! (%d left)") % p.count(MUFFS), Catalog.icon_path(MUFFS))
		main.shake = maxf(main.shake, 0.28)
		if main.juice != null:
			main.juice.kick(0.32)
		_hit_kick = maxf(_hit_kick, 0.3)
		_hit_side = -1.0 if randf() < 0.5 else 1.0
		_trigger_flash(0.24, 0.06, 0.48, 0.36, 0.62)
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
	main.shake = maxf(main.shake, 0.95)
	if main.juice != null:
		main.juice.kick(1.0)
	if main.viewmodel != null and main.viewmodel.has_method("hit_jolt"):
		main.viewmodel.hit_jolt(1.0)
	_hit_kick = 1.0
	var side_dot := away.dot(main.cam.global_basis.x) if main.cam != null else 0.0
	_hit_side = -1.0 if side_dot < 0.0 else 1.0
	_trigger_flash(0.95, 0.28, 1.55, 0.96, 1.65)
	Audio.play("fw_ring")
	if owner == _me():
		main.hud.show_notification(tr("Dazed by your own firework! Tap Space to shake it off."), Catalog.icon_path(ROCKET))
	else:
		main.hud.show_notification(tr("Dazed by %s's firework! Tap Space to shake it off.") % name_of(owner), Catalog.icon_path(ROCKET))
	Net.send_dazed(owner, false)


func _trigger_flash(peak: float, hold: float, fade: float, glow_peak: float, glow_fade: float) -> void:
	if _flash_tween != null:
		_flash_tween.kill()
	_flash_age = 0.0
	_flash_strength = peak
	_flash.color = Color(1.0, 0.985, 0.91, peak * 0.85)
	_flash_glow.modulate = Color(1.0, 0.94, 0.72, glow_peak * 0.85)
	_flash_glow.pivot_offset = _flash_glow.size * 0.5
	_flash_glow.scale = Vector2.ONE * 0.88
	_flash_fx.visible = true
	_flash_fx.queue_redraw()
	_flash_tween = create_tween()
	# Fast white-gold peak.
	_flash_tween.tween_property(_flash, "color:a", peak, 0.05).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_flash_tween.parallel().tween_property(_flash_glow, "modulate:a", glow_peak, 0.05).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_flash_tween.parallel().tween_property(_flash_glow, "scale", Vector2.ONE * 1.04, 0.05).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	# Brief blinding hold that shifts gently toward luminous gold.
	_flash_tween.chain().tween_property(_flash, "color", Color(1.0, 0.92, 0.66, peak * 0.84), hold).set_trans(Tween.TRANS_SINE)
	_flash_tween.parallel().tween_property(_flash_glow, "modulate:a", glow_peak * 0.92, hold).set_trans(Tween.TRANS_SINE)
	_flash_tween.parallel().tween_property(_flash_glow, "scale", Vector2.ONE * 1.1, hold).set_trans(Tween.TRANS_SINE)
	_flash_tween.parallel().tween_property(self, "_flash_strength", peak * 0.82, hold)
	# Smooth flashbang afterglow fade.
	_flash_tween.chain().tween_property(_flash, "color:a", 0.0, fade).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_flash_tween.parallel().tween_property(_flash_glow, "modulate:a", 0.0, glow_fade).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_flash_tween.parallel().tween_property(_flash_glow, "scale", Vector2.ONE * 1.22, glow_fade).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_flash_tween.parallel().tween_property(self, "_flash_strength", 0.0, fade).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _recover() -> void:
	dazed_t = 0.0
	immune_t = float(Catalog.FIREWORK["immune"])
	main.player.stunned = false


## Another player told everyone it was hit (Net.dazed_report). Only the thrower hears about it.
func on_dazed_report(victim: int, thrower: int, blocked: bool) -> void:
	if main.remotes != null and victim != _me() and main.remotes.has_method("trigger_stagger"):
		main.remotes.trigger_stagger(victim, 0.35 if blocked else 1.0)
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


## The dazed view: energetic dizzy roll, nod and sway, fading out with the daze.
## Respects the camera_shake setting while keeping the flashbang overlay clear.
func wobble(t: Transform3D) -> Transform3D:
	if (dazed_t <= 0.0 and _hit_kick <= 0.0) or not Juice.shake_on():
		return t
	var k := clampf(dazed_t / 0.75, 0.0, 1.0)
	var kick := _hit_kick * _hit_kick
	var roll := (sin(_time * 4.8) * 0.20 + sin(_time * 8.3 + 0.7) * 0.065) * k + sin(_hit_kick * PI) * 0.16 * _hit_side
	var pitch := (cos(_time * 3.7) * 0.095 + sin(_time * 6.9) * 0.03) * k + kick * 0.13
	var sway := (sin(_time * 2.9 + 1.1) * 0.095 + cos(_time * 5.4) * 0.03) * k
	t.origin += t.basis.x * sin(_time * 4.8) * 0.055 * k + t.basis.y * cos(_time * 3.7) * 0.045 * k
	t.basis = t.basis.rotated(t.basis.z.normalized(), roll).rotated(t.basis.x.normalized(), pitch).rotated(Vector3.UP, sway)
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


## A camera-facing spark of light (shaders/spark_glow.gdshader): the particle colour gives its hue. The quad is
## larger than the old cube, its glow fades out to the edge. `twinkle` 0..1 makes it crackle on and off.
static func _spark_mesh(size: float, twinkle := 0.0) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2.ONE * size * 2.2
	var m := ShaderMaterial.new()
	m.shader = SPARK_SHADER
	m.set_shader_parameter("twinkle", twinkle)
	q.material = m
	return q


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
	if _spark_big == null:
		_spark_big = _spark_mesh(0.24)
	if _ember_mesh == null:
		_ember_mesh = _spark_mesh(0.14, 0.8)
	if _smoke_mat == null:
		_smoke_mat = ShaderMaterial.new()
		_smoke_mat.shader = load("res://shaders/snow_puff.gdshader")
		_smoke_mat.set_shader_parameter("softness", 0.78)
		_smoke_mat.set_shader_parameter("ragged", 0.35)
		_smoke_mat.set_shader_parameter("opacity", 0.65)
		_smoke_mat.set_shader_parameter("lit", Vector3(1.0, 0.95, 0.82))
		_smoke_mat.set_shader_parameter("shade", Vector3(0.62, 0.50, 0.44))
	if _ring_torus == null:
		_ring_torus = TorusMesh.new()
		_ring_torus.inner_radius = 0.84
		_ring_torus.outer_radius = 1.0
		_ring_torus.rings = 32
		_ring_torus.ring_segments = 6

	# Main festive spark burst.
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.96
	p.amount = 180
	p.lifetime = 1.45
	p.mesh = _spark_big
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 7.0
	p.initial_velocity_max = 15.0
	p.damping_min = 3.2
	p.damping_max = 5.4
	p.gravity = Vector3(0, -3.5, 0)
	p.scale_amount_min = 0.55
	p.scale_amount_max = 1.45
	var spark_curve := Curve.new()
	spark_curve.add_point(Vector2(0.0, 1.0))
	spark_curve.add_point(Vector2(0.65, 0.85))
	spark_curve.add_point(Vector2(1.0, 0.05))
	p.scale_amount_curve = spark_curve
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

	# Shimmering white-gold crackle embers that hang in the air.
	var embers := CPUParticles3D.new()
	embers.one_shot = true
	embers.explosiveness = 0.85
	embers.amount = 65
	embers.lifetime = 1.7
	embers.mesh = _ember_mesh
	embers.direction = Vector3.UP
	embers.spread = 180.0
	embers.initial_velocity_min = 2.5
	embers.initial_velocity_max = 7.5
	embers.damping_min = 2.2
	embers.damping_max = 4.0
	embers.gravity = Vector3(0, -1.4, 0)
	embers.scale_amount_min = 0.4
	embers.scale_amount_max = 1.15
	var ember_grad := Gradient.new()
	ember_grad.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
	ember_grad.colors = PackedColorArray([Color(1.0, 0.99, 0.88, 1.0), Color(0.98, 0.78, 0.34, 0.9), Color(0.95, 0.55, 0.2, 0.0)])
	embers.color_ramp = ember_grad
	holder.add_child(embers)
	embers.emitting = true

	# Celebratory warm powder-smoke plume.
	var smoke := CPUParticles3D.new()
	smoke.one_shot = true
	smoke.explosiveness = 0.88
	smoke.amount = 26
	smoke.lifetime = 1.6
	var smoke_quad := QuadMesh.new()
	smoke_quad.size = Vector2(0.85, 0.85)
	smoke_quad.material = _smoke_mat
	smoke.mesh = smoke_quad
	smoke.direction = Vector3.UP
	smoke.spread = 180.0
	smoke.initial_velocity_min = 1.5
	smoke.initial_velocity_max = 4.6
	smoke.damping_min = 2.4
	smoke.damping_max = 3.8
	smoke.gravity = Vector3(0, 1.0, 0)
	smoke.scale_amount_min = 0.7
	smoke.scale_amount_max = 1.5
	var smoke_grow := Curve.new()
	smoke_grow.add_point(Vector2(0.0, 0.45))
	smoke_grow.add_point(Vector2(0.45, 1.0))
	smoke_grow.add_point(Vector2(1.0, 1.45))
	smoke.scale_amount_curve = smoke_grow
	var smoke_fade := Gradient.new()
	smoke_fade.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	smoke_fade.colors = PackedColorArray([Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.65), Color(1, 1, 1, 0.0)])
	smoke.color_ramp = smoke_fade
	holder.add_child(smoke)
	smoke.emitting = true

	# Bright flash core that pops and fades.
	var core := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.65
	sm.height = 1.3
	sm.radial_segments = 8
	sm.rings = 4
	var cm := StandardMaterial3D.new()
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cm.albedo_color = Color(1.0, 0.97, 0.84, 0.95)
	sm.material = cm
	core.mesh = sm
	holder.add_child(core)

	# Expanding golden shockwave ring.
	var ring := MeshInstance3D.new()
	ring.mesh = _ring_torus
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.cull_mode = BaseMaterial3D.CULL_DISABLED
	rm.albedo_color = Color(1.0, 0.88, 0.5, 0.88)
	ring.material_override = rm
	# face the camera: a flat ring seen from the side was a yellow bar across the sky
	var to_cam := Vector3.BACK
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam != null and (cam.global_position - pos).length() > 0.1:
		to_cam = (cam.global_position - pos).normalized()
	ring.basis = Basis(Quaternion(Vector3.UP, to_cam))
	ring.scale = Vector3.ONE * 0.4
	holder.add_child(ring)

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.86, 0.56)
	light.light_energy = 12.0
	light.omni_range = 16.0
	holder.add_child(light)
	var tw := create_tween().set_parallel()
	tw.tween_property(light, "light_energy", 0.0, 0.95).set_ease(Tween.EASE_OUT)
	tw.tween_property(core, "scale", Vector3.ONE * 3.6, 0.32).set_ease(Tween.EASE_OUT)
	tw.tween_property(cm, "albedo_color:a", 0.0, 0.32)
	tw.tween_property(ring, "scale", Vector3.ONE * 4.2, 0.38).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(rm, "albedo_color:a", 0.0, 0.38).set_ease(Tween.EASE_OUT)
	get_tree().create_timer(2.0, false).timeout.connect(holder.queue_free)


func _build_overlay() -> void:
	_overlay = CanvasLayer.new()
	_overlay.layer = 5
	add_child(_overlay)
	_flash = ColorRect.new()
	_flash.color = Color(1.0, 0.985, 0.91, 0.0)
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(_flash)
	if _glow_tex == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.38, 0.72, 1.0])
		g.colors = PackedColorArray([
			Color(1.0, 0.99, 0.94, 1.0),
			Color(1.0, 0.91, 0.58, 0.92),
			Color(0.98, 0.76, 0.32, 0.72),
			Color(0.94, 0.62, 0.18, 0.45),
		])
		_glow_tex = GradientTexture2D.new()
		_glow_tex.gradient = g
		_glow_tex.fill = GradientTexture2D.FILL_RADIAL
		_glow_tex.fill_from = Vector2(0.5, 0.5)
		_glow_tex.fill_to = Vector2(1.0, 0.5)
		_glow_tex.width = 128
		_glow_tex.height = 128
	_flash_glow = TextureRect.new()
	_flash_glow.texture = _glow_tex
	_flash_glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_flash_glow.stretch_mode = TextureRect.STRETCH_SCALE
	_flash_glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash_glow.modulate = Color(1.0, 0.94, 0.72, 0.0)
	_flash_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(_flash_glow)
	_flash_fx = Control.new()
	_flash_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash_fx.visible = false
	_flash_fx.draw.connect(_draw_flash_fx)
	_overlay.add_child(_flash_fx)
	# the overlay lives in the town's viewport, which already renders at half size (640x360) and is scaled up:
	# the words get the HUD's type and shadow at half the HUD's sizes, and come out on the same pixel grid
	_banner = UiStyle.label(tr("* DAZED *"), UiStyle.display(), 24, UiStyle.C_BRASS_HI)
	_banner.label_settings = _half_shadow(_banner.label_settings)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_banner.offset_top = 60
	_banner.offset_left = -160
	_banner.offset_right = 160
	_banner.pivot_offset = Vector2(160, 16)
	_banner.visible = false
	_overlay.add_child(_banner)
	var hint := UiStyle.label(tr("tap SPACE to shake it off"), UiStyle.text("bold"), 11, UiStyle.C_TEXT)
	hint.label_settings = _half_shadow(hint.label_settings)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.position = Vector2(0, 30)
	hint.size = Vector2(320, 16)
	_banner.add_child(hint)


static func _half_shadow(ls: LabelSettings) -> LabelSettings:
	var out := ls.duplicate() as LabelSettings
	out.shadow_offset = (ls.shadow_offset / 2.0).round()
	out.shadow_size = maxi(0, ls.shadow_size / 2)
	return out


func _draw_flash_fx() -> void:
	var sz := _flash_fx.size
	if sz.x <= 1.0 or sz.y <= 1.0:
		return
	var center := sz * 0.5
	var diag := sz.length() * 0.5
	# Expanding flashbang halo rings and warm golden rays right after detonation.
	if _flash_strength > 0.01:
		var t := clampf(_flash_age / 0.85, 0.0, 1.0)
		var ring_a := (1.0 - t) * (1.0 - t) * minf(1.0, _flash_strength * 1.15)
		if ring_a > 0.01:
			var r1 := lerpf(diag * 0.14, diag * 0.98, ease(t, 0.45))
			var r2 := lerpf(diag * 0.06, diag * 0.68, ease(t, 0.6))
			_flash_fx.draw_arc(center, r1, 0.0, TAU, 48, Color(1.0, 0.96, 0.74, ring_a * 0.55), 14.0 * (1.0 - t * 0.6), true)
			_flash_fx.draw_arc(center, r2, 0.0, TAU, 40, Color(1.0, 1.0, 0.94, ring_a * 0.7), 6.0 * (1.0 - t * 0.5), true)
		var ray_a := clampf(_flash_strength * 0.48, 0.0, 0.45)
		if ray_a > 0.01:
			for i in 12:
				var a := TAU * float(i) / 12.0 + _time * 0.22
				var dir := Vector2(cos(a), sin(a))
				var perp := Vector2(-dir.y, dir.x)
				var inner := center + dir * (diag * 0.08)
				var outer := center + dir * (diag * (0.58 if i % 2 == 0 else 0.42))
				var w := 18.0 if i % 2 == 0 else 10.0
				var poly := PackedVector2Array([inner - perp * 2.0, inner + perp * 2.0, outer + perp * w, outer - perp * w])
				var cols := PackedColorArray([
					Color(1.0, 0.98, 0.85, ray_a),
					Color(1.0, 0.98, 0.85, ray_a),
					Color(1.0, 0.86, 0.42, 0.0),
					Color(1.0, 0.86, 0.42, 0.0),
				])
				_flash_fx.draw_polygon(poly, cols)
	# Orbiting four-point dizzy golden stars around the outer screen while dazed.
	if dazed_t > 0.0:
		var dk := clampf(dazed_t / 0.6, 0.0, 1.0)
		var rx := sz.x * 0.38
		var ry := sz.y * 0.34
		for i in 8:
			var ang := TAU * float(i) / 8.0 + _time * (1.3 if i % 2 == 0 else -0.95)
			var pos := center + Vector2(cos(ang) * rx, sin(ang) * ry)
			var pulse := 0.72 + 0.28 * sin(_time * 7.5 + float(i) * 1.4)
			var star_r := (16.0 if i % 2 == 0 else 11.0) * pulse
			_draw_star(_flash_fx, pos, star_r, Color(1.0, 0.91, 0.52, dk * 0.78 * pulse))


static func _draw_star(canvas: Control, c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for k in 8:
		var a := TAU * float(k) / 8.0
		var rad := r if k % 2 == 0 else r * 0.32
		pts.append(c + Vector2(cos(a) * rad, sin(a) * rad))
	canvas.draw_colored_polygon(pts, col)
