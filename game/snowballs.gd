class_name Snowballs
extends Node3D
## F throws a snowball. Online a hit knocks the other nutcracker back a little, stuns it for a second and spills
## part of its bucket onto the field (a pile, so the snow goes back to the shared field). Every client flies every
## ball, the victim decides about itself and tells the room, the room keeps the score. Solo the balls knock out
## the Mouse King's thieves.

const GRAVITY := 9.0
const HIT_PLAYER := 0.6
const HIT_MOUSE := 0.7
const BODY_MID := 0.9
const LIFE := 3.0

var main: Node
var stun_t := 0.0
var thrown := 0
var hits := 0                     # balls of ours that hit someone (solo: a thief)
var times_hit := 0
var _cool := 0.0
var _balls: Array = []            # {node, vel, t, owner}
var _mesh: SphereMesh
var _mat: StandardMaterial3D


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
	launch(_me(), origin, vel)
	Net.send_snowball(origin, vel)
	Audio.play("land_snow")
	return true


func launch(owner: int, origin: Vector3, vel: Vector3) -> void:
	if not origin.is_finite() or not vel.is_finite():
		return
	vel = vel.limit_length(float(Catalog.SNOWBALL["speed"]) * 2.0)
	var n := MeshInstance3D.new()
	n.mesh = _mesh
	add_child(n)
	n.global_position = origin
	_balls.append({"node": n, "vel": vel, "t": 0.0, "owner": owner})


func update(delta: float) -> void:
	_cool = maxf(0.0, _cool - delta)
	for b in _balls.duplicate():
		_fly(b, delta)
	if stun_t > 0.0:
		stun_t -= delta
		if stun_t <= 0.0:
			stun_t = 0.0
			if not main.fireworks.dazed():
				main.player.stunned = false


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
			if is_instance_valid(m) and (m.global_position + Vector3.UP * MouseThief.HEIGHT * 0.5).distance_to(to) < HIT_MOUSE:
				hits += 1
				_splat(b, to)
				ev.knock_out(m)
				return
		if ev.boss_active():
			var bc: Vector3 = ev.mouse_king.global_position + Vector3.UP * (MouseKing.HEIGHT * 0.52)
			var clamped_y := clampf(to.y, ev.mouse_king.global_position.y + 0.3, ev.mouse_king.global_position.y + MouseKing.HEIGHT + 0.2)
			var dxz := Vector2(to.x - bc.x, to.z - bc.z).length()
			if dxz < MouseKing.HIT_RADIUS and absf(to.y - clamped_y) < 0.45:
				_splat(b, to)
				if ev.hit_boss("snowball", to):
					hits += 1
				return
	if owner != _me() and main.mode == main.Mode.WALK:
		if (main.player.global_position + Vector3.UP * BODY_MID).distance_to(to) < HIT_PLAYER:
			_splat(b, to)
			_hit_me(owner, vel)
			return
	var rp: RemotePlayers = main.remotes
	if rp != null:
		for id in rp.ids():
			if id != owner and (rp.position_of(id) + Vector3.UP * BODY_MID).distance_to(to) < HIT_PLAYER:
				_splat(b, to)
				return
	n.global_position = to
	if t >= LIFE:
		_splat(b, to)


func _splat(b: Dictionary, pos: Vector3) -> void:
	_balls.erase(b)
	(b["node"] as Node).queue_free()
	if main.fx != null:
		main.fx.burst(pos, Vector3.UP, 10)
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
	main.shake = maxf(main.shake, 0.35)
	var spilled := _spill(push)
	Audio.play("drop")
	if spilled > 0.0:
		main.hud.show_notification(tr("%s got you with a snowball! Your bucket spilled.") % main.fireworks.name_of(owner))
	else:
		main.hud.show_notification(tr("%s got you with a snowball!") % main.fireworks.name_of(owner))
	Net.send_snowball_hit(owner, spilled)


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
	if thrower != _me() or victim == _me():
		return
	hits += 1
	main.hud.show_notification(tr("Splat! Right into %s.") % main.fireworks.name_of(victim))


func _me() -> int:
	return Net.my_id() if Net.online else 0
