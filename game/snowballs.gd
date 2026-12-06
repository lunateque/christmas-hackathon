class_name Snowballs
extends Node3D
## F throws a snowball. Online a hit knocks the other nutcracker back a little, stuns it for a second and spills
## part of its bucket onto the field (a pile, so the snow goes back to the shared field). Every client flies every
## ball, the victim decides about itself and tells the room, the room keeps the score. Solo the balls knock out
## the Mouse King's thieves.

const GRAVITY := 9.0
const HIT_PLAYER := 0.65
const HIT_MOUSE := 0.7
const BODY_MID := 0.9
const LIFE := 3.0
const SPLAT_TIME := 1.12
const STAGGER_TIME := 0.65

var main: Node
var stun_t := 0.0
var thrown := 0
var hits := 0                     # balls of ours that hit someone (solo: a thief)
var times_hit := 0
var _cool := 0.0
var _balls: Array = []            # {node, vel, t, owner}
var _mesh: SphereMesh
var _mat: StandardMaterial3D
var _chunk_mesh: BoxMesh
var _overlay: CanvasLayer
var _icy_flash: ColorRect
var _frost_rim: TextureRect
var _splat_canvas: Control
var _splat_t := 0.0
var _splat_blobs: Array = []
var _splat_center := Vector2(0.5, 0.48)
var _stagger_t := 0.0
var _stagger_side := 1.0
var _stagger_pitch := 1.0


func setup(main_node: Node) -> void:
	main = main_node
	_mesh = SphereMesh.new()
	_mesh.radius = 0.11
	_mesh.height = 0.22
	_mesh.radial_segments = 6
	_mesh.rings = 3
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color("e8ecff")
	_mat.roughness = 1.0
	_mesh.material = _mat
	_chunk_mesh = BoxMesh.new()
	_chunk_mesh.size = Vector3.ONE * 0.11
	var cm := StandardMaterial3D.new()
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.vertex_color_use_as_albedo = true
	_chunk_mesh.material = cm
	_build_overlay()


func stunned() -> bool:
	return stun_t > 0.0


func throw() -> bool:
	if stunned() or _cool > 0.0:
		return false
	_cool = float(Catalog.SNOWBALL["cooldown"])
	var cam: Camera3D = main.cam
	var fwd := -cam.global_basis.z
	var origin := cam.global_position + fwd * 0.5 - cam.global_basis.y * 0.1 + cam.global_basis.x * 0.15
	var vel := fwd * float(Catalog.SNOWBALL["speed"]) + Vector3.UP * 1.5
	vel += Vector3(main.player.velocity.x, 0.0, main.player.velocity.z) * 0.5
	thrown += 1
	if main.viewmodel != null and main.viewmodel.has_method("throw_lunge"):
		main.viewmodel.throw_lunge()
	launch(_me(), origin, vel)
	Net.send_snowball(origin, vel)
	Audio.play("land_snow")
	return true


func launch(owner: int, origin: Vector3, vel: Vector3) -> void:
	if not origin.is_finite() or not vel.is_finite():
		return
	vel = vel.limit_length(float(Catalog.SNOWBALL["speed"]) * 2.0)
	if main.remotes != null and owner != _me() and main.remotes.has_method("trigger_throw"):
		main.remotes.trigger_throw(owner, vel)
	var n := MeshInstance3D.new()
	n.mesh = _mesh
	add_child(n)
	n.global_position = origin
	_balls.append({"node": n, "vel": vel, "t": 0.0, "owner": owner})


func update(delta: float) -> void:
	_cool = maxf(0.0, _cool - delta)
	_stagger_t = maxf(0.0, _stagger_t - delta)
	for b in _balls.duplicate():
		_fly(b, delta)
	if stun_t > 0.0:
		stun_t -= delta
		if stun_t <= 0.0:
			stun_t = 0.0
			if not main.fireworks.dazed():
				main.player.stunned = false
	if _splat_t > 0.0:
		_splat_t = maxf(0.0, _splat_t - delta)
		var age := SPLAT_TIME - _splat_t
		var norm := clampf(age / SPLAT_TIME, 0.0, 1.0)
		var flash_a := (1.0 - clampf(age / 0.24, 0.0, 1.0))
		_icy_flash.color.a = flash_a * flash_a * 0.42
		var rim_fade := 1.0 - smoothstep(0.18, 1.0, norm)
		_frost_rim.modulate.a = rim_fade * rim_fade * 0.92
		_splat_canvas.visible = _splat_t > 0.0
		if _splat_canvas.visible:
			_splat_canvas.queue_redraw()
		else:
			_icy_flash.color.a = 0.0
			_frost_rim.modulate.a = 0.0
	elif _splat_canvas != null and _splat_canvas.visible:
		_splat_canvas.visible = false
		_icy_flash.color.a = 0.0
		_frost_rim.modulate.a = 0.0


func _fly(b: Dictionary, delta: float) -> void:
	var n := b["node"] as Node3D
	var from := n.global_position
	var vel: Vector3 = b["vel"]
	vel.y -= GRAVITY * delta
	b["vel"] = vel
	b["t"] += delta
	var to := from + vel * delta
	var t: float = b["t"]
	var owner: int = b["owner"]
	var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 8)
	if main.player != null:
		q.exclude = [main.player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		_splat(b, hit.position)
		return
	var snow: SnowField = main.snow
	var ground := 0.0
	if snow != null and snow.in_area(to.x, to.z):
		ground = snow.depth_at(to.x, to.z)
	if to.y <= ground:
		_splat(b, Vector3(to.x, ground + 0.05, to.z))
		return
	var ev: Events = main.events
	if ev != null and owner == _me():
		for m in ev.thieves.duplicate():
			if is_instance_valid(m) and _seg_dist(from, to, m.global_position + Vector3.UP * MouseThief.HEIGHT * 0.5) < HIT_MOUSE:
				hits += 1
				_splat(b, to, true, vel.normalized())
				ev.knock_out(m)
				return
	if owner != _me() and main.mode == main.Mode.WALK:
		if _seg_dist(from, to, main.player.global_position + Vector3.UP * BODY_MID) < HIT_PLAYER:
			_splat(b, to, true, vel.normalized())
			_hit_me(owner, vel)
			return
	var rp: RemotePlayers = main.remotes
	if rp != null:
		for id in rp.ids():
			if id != owner and _seg_dist(from, to, rp.position_of(id) + Vector3.UP * BODY_MID) < HIT_PLAYER:
				_splat(b, to, true, vel.normalized())
				if rp.has_method("trigger_stagger"):
					rp.trigger_stagger(id, 0.78, vel.normalized())
				return
	n.global_position = to
	if t >= LIFE:
		_splat(b, to)


static func _seg_dist(a: Vector3, b: Vector3, p: Vector3) -> float:
	var ab := b - a
	var len_sq := ab.length_squared()
	if len_sq < 1e-6:
		return a.distance_to(p)
	var u := clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
	return (a + ab * u).distance_to(p)


func _splat(b: Dictionary, pos: Vector3, on_body := false, impact_dir := Vector3.UP) -> void:
	_balls.erase(b)
	(b["node"] as Node).queue_free()
	if main.fx != null:
		var burst_dir := (Vector3.UP * 0.85 - impact_dir * 0.55) if on_body else Vector3.UP
		main.fx.burst(pos, burst_dir, 24 if on_body else 14)
	if on_body:
		_chunk_burst(pos, -impact_dir)
	Audio.play_at("land_snow", pos)


func _hit_me(owner: int, vel: Vector3) -> void:
	if stunned() or main.fireworks.dazed():
		return
	times_hit += 1
	var push := Vector3(vel.x, 0.0, vel.z)
	push = push.normalized() if push.length() > 0.05 else -main.player.flat_forward()
	main.player.velocity = push * float(Catalog.SNOWBALL["knock"]) + Vector3.UP * 2.5
	main.player.stunned = true
	stun_t = maxf(stun_t, float(Catalog.SNOWBALL["stun"]))
	main.shake = maxf(main.shake, 0.55)
	if main.juice != null:
		main.juice.kick(0.95)
	if main.viewmodel != null and main.viewmodel.has_method("hit_jolt"):
		main.viewmodel.hit_jolt(0.85)
	_stagger_t = STAGGER_TIME
	if main.cam != null:
		var r_dot := push.dot(main.cam.global_basis.x)
		var f_dot := push.dot(-main.cam.global_basis.z)
		_stagger_side = -1.0 if r_dot < 0.0 else 1.0
		_stagger_pitch = 1.0 if f_dot < 0.0 else -0.75
	_trigger_splat()
	var spilled := _spill(push)
	Audio.play("drop")
	if spilled > 0.0:
		main.hud.show_notification(tr("%s got you with a snowball! Your bucket spilled.") % main.fireworks.name_of(owner))
	else:
		main.hud.show_notification(tr("%s got you with a snowball!") % main.fireworks.name_of(owner))
	Net.send_snowball_hit(owner, spilled)


## Crisp recoil/stagger camera kick on snowball impact; respects camera_shake setting.
func camera(t: Transform3D) -> Transform3D:
	if _stagger_t <= 0.0 or not Juice.shake_on():
		return t
	var u := clampf(_stagger_t / STAGGER_TIME, 0.0, 1.0)
	var env := u * u
	var osc := sin((1.0 - u) * TAU * 1.4)
	var roll := env * (0.18 * _stagger_side + osc * 0.07 * _stagger_side)
	var pitch := env * (0.14 * _stagger_pitch + osc * 0.04)
	t.origin += (t.basis.z * 0.06 * _stagger_pitch + t.basis.x * 0.05 * _stagger_side) * env
	t.basis = t.basis.rotated(t.basis.z.normalized(), roll).rotated(t.basis.x.normalized(), pitch)
	return t


## Part of the bucket lands in front of the player as a pile. Returns the snow units spilled.
func _spill(dir: Vector3) -> float:
	var p: Progress = main.progress
	var units := p.bucket * float(Catalog.SNOWBALL["spill"])
	if units < 0.5:
		return 0.0
	var at: Vector3 = main.player.global_position + dir * 0.9
	var snow: SnowField = main.snow
	if snow == null or not snow.in_area(at.x, at.z):
		return 0.0
	var placed := snow.pile(at, 0.8, units / Catalog.UNITS_PER_M3) * Catalog.UNITS_PER_M3
	p.bucket = maxf(0.0, p.bucket - placed)
	if main.fx != null:
		main.fx.burst(at + Vector3.UP * 0.4, Vector3.DOWN + Vector3.UP * 0.3, 14)
	return placed


## The room told everyone about a hit; the thrower gets a word about it.
func on_hit_report(victim: int, thrower: int, _spilled: float) -> void:
	if main.remotes != null and victim != _me() and main.remotes.has_method("trigger_stagger"):
		main.remotes.trigger_stagger(victim, 0.78)
	if thrower != _me() or victim == _me():
		return
	hits += 1
	main.hud.show_notification(tr("Splat! Right into %s.") % main.fireworks.name_of(victim))


func _me() -> int:
	return Net.my_id() if Net.online else 0


# ------------------------------------------------------------------ hit VFX
func _chunk_burst(pos: Vector3, back_dir: Vector3) -> void:
	var p := CPUParticles3D.new()
	add_child(p)
	p.global_position = pos
	p.one_shot = true
	p.explosiveness = 0.94
	p.amount = 36
	p.lifetime = 0.85
	p.mesh = _chunk_mesh
	var dir := (back_dir * 0.5 + Vector3.UP * 0.9)
	p.direction = dir.normalized() if dir.length() > 0.05 else Vector3.UP
	p.spread = 115.0
	p.initial_velocity_min = 3.2
	p.initial_velocity_max = 8.0
	p.damping_min = 1.8
	p.damping_max = 3.2
	p.gravity = Vector3(0.0, -13.5, 0.0)
	p.scale_amount_min = 0.55
	p.scale_amount_max = 1.45
	var init_cols := Gradient.new()
	init_cols.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	init_cols.offsets = PackedFloat32Array([0.0, 0.45, 0.78])
	init_cols.colors = PackedColorArray([Color(0.98, 0.99, 1.0), Color(0.84, 0.93, 1.0), Color(0.66, 0.84, 0.98)])
	p.color_initial_ramp = init_cols
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.65, 1.0])
	fade.colors = PackedColorArray([Color.WHITE, Color.WHITE, Color(0.85, 0.94, 1.0, 0.0)])
	p.color_ramp = fade
	p.emitting = true
	get_tree().create_timer(1.0, false).timeout.connect(p.queue_free)


func _build_overlay() -> void:
	_overlay = CanvasLayer.new()
	_overlay.layer = 6
	add_child(_overlay)
	_icy_flash = ColorRect.new()
	_icy_flash.color = Color(0.74, 0.91, 1.0, 0.0)
	_icy_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_icy_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(_icy_flash)
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.44, 0.74, 1.0])
	g.colors = PackedColorArray([
		Color(0.62, 0.86, 1.0, 0.0),
		Color(0.62, 0.86, 1.0, 0.05),
		Color(0.60, 0.85, 1.0, 0.52),
		Color(0.82, 0.94, 1.0, 0.88),
	])
	var rim_tex := GradientTexture2D.new()
	rim_tex.gradient = g
	rim_tex.fill = GradientTexture2D.FILL_RADIAL
	rim_tex.fill_from = Vector2(0.5, 0.5)
	rim_tex.fill_to = Vector2(1.0, 0.5)
	rim_tex.width = 128
	rim_tex.height = 128
	_frost_rim = TextureRect.new()
	_frost_rim.texture = rim_tex
	_frost_rim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_frost_rim.stretch_mode = TextureRect.STRETCH_SCALE
	_frost_rim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frost_rim.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_frost_rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(_frost_rim)
	_splat_canvas = Control.new()
	_splat_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_splat_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_splat_canvas.visible = false
	_splat_canvas.draw.connect(_draw_splat)
	_overlay.add_child(_splat_canvas)


func _trigger_splat() -> void:
	_splat_t = SPLAT_TIME
	_splat_blobs.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(times_hit * 997 + int(Time.get_ticks_msec()))
	_splat_center = Vector2(rng.randf_range(0.38, 0.62), rng.randf_range(0.38, 0.54))
	# Main lumpy snow impact patch + clinging satellite globs.
	_splat_blobs.append({"uv": _splat_center, "r": rng.randf_range(0.11, 0.14), "seed": rng.randf() * TAU, "drip": 0.075, "kind": 0})
	for i in 5:
		var ang := TAU * float(i) / 5.0 + rng.randf_range(-0.35, 0.35)
		var dist := rng.randf_range(0.08, 0.16)
		var p := _splat_center + Vector2(cos(ang) * dist, sin(ang) * dist * 1.15)
		_splat_blobs.append({"uv": p, "r": rng.randf_range(0.042, 0.072), "seed": rng.randf() * TAU, "drip": rng.randf_range(0.055, 0.095), "kind": 0})
	# Peripheral splats around the edges of the screen.
	var rim_spots := [Vector2(0.16, 0.24), Vector2(0.84, 0.22), Vector2(0.14, 0.72), Vector2(0.85, 0.70), Vector2(0.50, 0.16)]
	for spot in rim_spots:
		var p: Vector2 = spot + Vector2(rng.randf_range(-0.07, 0.07), rng.randf_range(-0.06, 0.06))
		_splat_blobs.append({"uv": p, "r": rng.randf_range(0.05, 0.085), "seed": rng.randf() * TAU, "drip": rng.randf_range(0.04, 0.085), "kind": 0})
	# Scattered icy droplets and crystal streaks radiating outward.
	for i in 18:
		var ang := TAU * float(i) / 18.0 + rng.randf_range(-0.2, 0.2)
		var dist := rng.randf_range(0.14, 0.42)
		var p := _splat_center + Vector2(cos(ang) * dist, sin(ang) * dist * 1.05)
		_splat_blobs.append({"uv": p, "r": rng.randf_range(0.012, 0.028), "seed": rng.randf() * TAU, "drip": rng.randf_range(0.03, 0.07), "ang": ang, "kind": 1 if i % 3 != 0 else 2})
	_icy_flash.color.a = 0.42
	_frost_rim.modulate.a = 0.92
	_splat_canvas.visible = true
	_splat_canvas.queue_redraw()


func _draw_splat() -> void:
	var sz := _splat_canvas.size
	if sz.x <= 1.0 or sz.y <= 1.0 or _splat_t <= 0.0:
		return
	var age := SPLAT_TIME - _splat_t
	var norm := clampf(age / SPLAT_TIME, 0.0, 1.0)
	var pop := smoothstep(0.0, 0.06, age)
	var scale_k := lerpf(0.55, 1.04, pop) * lerpf(1.0, 0.74, norm * norm)
	var fade := 1.0 - smoothstep(0.24, 1.0, norm)
	var alpha := fade * fade
	if alpha <= 0.005:
		return
	var melt := ease(norm, 1.8)
	var unit := minf(sz.x, sz.y)
	# Crisp radial icy impact streaks right at the splat center (fades quickly).
	var streak_a := (1.0 - smoothstep(0.0, 0.55, norm)) * 0.55
	if streak_a > 0.01:
		var c := Vector2(_splat_center.x * sz.x, _splat_center.y * sz.y + 0.04 * melt * sz.y)
		for i in 10:
			var ang := TAU * float(i) / 10.0 + 0.2
			var d := Vector2(cos(ang), sin(ang))
			var perp := Vector2(-d.y, d.x)
			var p0 := c + d * unit * 0.08 * scale_k
			var p1 := c + d * unit * (0.28 + 0.07 * float(i % 2)) * scale_k
			var poly := PackedVector2Array([p0 - perp * 5.0, p0 + perp * 5.0, p1])
			_splat_canvas.draw_colored_polygon(poly, Color(0.72, 0.92, 1.0, streak_a))
	# Snow splat blobs, droplets and frost crystals that melt downward and fade cleanly.
	for b in _splat_blobs:
		var uv: Vector2 = b["uv"]
		var pos := Vector2(uv.x * sz.x, (uv.y + float(b["drip"]) * melt) * sz.y)
		var r := float(b["r"]) * unit * scale_k
		var kind: int = b["kind"]
		if kind == 0:
			# Soft tapered melt streak above the sliding snow glob.
			if melt > 0.08:
				var trail_h := float(b["drip"]) * melt * sz.y * 0.85
				var trail_w := r * 0.42
				var drip_poly := PackedVector2Array([
					Vector2(pos.x - trail_w, pos.y),
					Vector2(pos.x + trail_w, pos.y),
					Vector2(pos.x + trail_w * 0.22, pos.y - trail_h),
					Vector2(pos.x - trail_w * 0.22, pos.y - trail_h),
				])
				_splat_canvas.draw_colored_polygon(drip_poly, Color(0.64, 0.87, 1.0, alpha * 0.28))
			var seed_ang := float(b["seed"])
			var rim_pts := _blob_poly(pos, r * 1.13, seed_ang, 18)
			var body_pts := _blob_poly(pos, r, seed_ang, 18)
			var hi_pts := _blob_poly(pos + Vector2(-r * 0.14, -r * 0.16), r * 0.56, seed_ang + 1.2, 12)
			_splat_canvas.draw_colored_polygon(rim_pts, Color(0.42, 0.76, 1.0, alpha * 0.64))
			_splat_canvas.draw_colored_polygon(body_pts, Color(0.84, 0.95, 1.0, alpha * 0.88))
			_splat_canvas.draw_colored_polygon(hi_pts, Color(0.95, 0.99, 1.0, alpha * 0.76))
		elif kind == 1:
			var pts := _blob_poly(pos, r, float(b["seed"]), 10)
			_splat_canvas.draw_colored_polygon(pts, Color(0.76, 0.93, 1.0, alpha * 0.82))
		else:
			var ang: float = b["ang"]
			var d := Vector2(cos(ang), sin(ang))
			var perp := Vector2(-d.y, d.x)
			var shard := PackedVector2Array([
				pos - d * r * 1.4,
				pos + perp * r * 0.45,
				pos + d * r * 1.6,
				pos - perp * r * 0.45,
			])
			_splat_canvas.draw_colored_polygon(shard, Color(0.64, 0.88, 1.0, alpha * 0.76))


static func _blob_poly(center: Vector2, radius: float, seed_ang: float, sides: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.resize(sides)
	for k in sides:
		var a := TAU * float(k) / float(sides)
		var bump := 1.0 + 0.11 * sin(a * 2.0 + seed_ang) + 0.10 * sin(a * 3.0 - seed_ang * 1.3) + 0.07 * cos(a * 5.0 + seed_ang * 0.7)
		pts[k] = center + Vector2(cos(a), sin(a)) * radius * bump
	return pts
