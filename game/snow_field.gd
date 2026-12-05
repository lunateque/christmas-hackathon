class_name SnowField
extends Node3D
## Deformable ground snow: a square heightfield of snow depth over the SnowArea.
## Rendered by one subdivided plane displaced in the vertex shader, collided with a HeightMapShape3D.

const MAX_DEPTH := 1.1
const BASE_DEPTH := 0.55
const DRIFT := 0.28
const PHYSICS_LAYER := 2
const COLLISION_REFRESH := 0.12

var n := 128            # samples per side (square grid)
var cell := 0.3         # metres between samples
var origin := Vector2.ZERO   # world XZ of sample (0, 0)
var area := Rect2()     # world XZ rect where snow may lie
var heights := PackedFloat32Array()   # current depth, metres
var rest := PackedFloat32Array()      # depth the snow refills to
var start_volume := 0.0               # m3 of snow when the session began (see cleared_fraction)

var _img: Image
var _tex: ImageTexture
var _mat: ShaderMaterial
var _shape := HeightMapShape3D.new()
var _shape_node: CollisionShape3D
var _tex_dirty := false
var _shape_dirty := false
var _shape_timer := 0.0
var _refill_row := 0
var _refill_dirty := false         # the slow refill changed heights since its last upload
var _refill_tex_t := 0.0
var _refill_shape_t := 0.0
const REFILL_TEX_EVERY := 0.25      # the refill is a few mm a minute: its picture and collider need no 60 Hz
const REFILL_SHAPE_EVERY := 1.5
var _rng_seed := 7
## Online: refill runs faster with more players (NetConfig.refill_scale).
var refill_scale := 1.0
## The blizzard (game/events.gd): extra metres per minute of refill on dug ground while it blows.
var storm_refill := 0.0
## Every dig and pile made here (by this player or its machine) is reported, so the room can share it.
signal edited(kind: String, p: Vector3, radius: float, volume: float)
var _remote := false
## Rows touched by a local edit, with the time: a snapshot from the room must not undo them while the edit
## is still on its way to the room.
var _local_rows := {}
const LOCAL_GRACE_MS := 2500
## Snapshot quantisation: depths 0..SNAP_RANGE metres in one byte.
const SNAP_RANGE := 1.5


## center/size: the SnowArea box. clear_spots: points to keep free of snow (spawn, doors).
## exclude: AABBs where snow never lies (the workshop interior).
var _keep_low: Array = []              # doors and spawn: dropped snow stays low there (see _pile_cap)

func setup(center: Vector3, size: Vector2, clear_spots: Array, exclude: Array, space: PhysicsDirectSpaceState3D) -> void:
	area = Rect2(Vector2(center.x, center.z) - size * 0.5, size)
	var span := maxf(size.x, size.y)
	n = 128 if span <= 48.0 else 256
	cell = span / float(n - 1)
	origin = Vector2(center.x, center.z) - Vector2.ONE * span * 0.5
	position = Vector3(center.x, 0.0, center.z)
	heights.resize(n * n)
	rest.resize(n * n)
	_keep_low = clear_spots.duplicate()
	_make_profile(clear_spots, exclude, space)
	heights = rest.duplicate()
	start_volume = total_volume()
	_build_visual()
	_build_collision()
	_tex_dirty = true
	_shape_dirty = true
	_flush(true)


func _make_profile(clear_spots: Array, exclude: Array, space: PhysicsDirectSpaceState3D) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = _rng_seed
	noise.frequency = 0.07
	noise.fractal_octaves = 3
	var q := PhysicsRayQueryParameters3D.new()
	q.collision_mask = 0xFFFFFFFF & ~PHYSICS_LAYER
	for j in n:
		for i in n:
			var w := sample_world(i, j)
			var p := Vector2(w.x, w.z)
			var d := 0.0
			if area.has_point(p):
				var edge := minf(minf(p.x - area.position.x, area.end.x - p.x), minf(p.y - area.position.y, area.end.y - p.y))
				d = BASE_DEPTH + noise.get_noise_2d(p.x, p.y) * DRIFT * 2.0
				d *= smoothstep(0.0, 2.5, edge)
				for s in clear_spots:
					var sd := p.distance_to(Vector2(s.x, s.z))
					d *= smoothstep(1.4, 4.5, sd)
				for box in exclude:
					var b: AABB = box
					if p.x > b.position.x and p.x < b.end.x and p.y > b.position.z and p.y < b.end.z:
						d = 0.0
				if d > 0.01 and space != null:
					q.from = Vector3(w.x, 40.0, w.z)
					q.to = Vector3(w.x, 0.04, w.z)
					var hit := space.intersect_ray(q)
					if not hit.is_empty() and hit.position.y > 0.06:
						d = 0.0
			rest[j * n + i] = clampf(d, 0.0, MAX_DEPTH) if d > 0.03 else 0.0


func _build_visual() -> void:
	_img = Image.create_empty(n, n, false, Image.FORMAT_RF)
	_tex = ImageTexture.create_from_image(_img)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * cell * float(n - 1)
	plane.subdivide_width = n - 2
	plane.subdivide_depth = n - 2
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/snow_ground.gdshader")
	_mat.set_shader_parameter("height_tex", _tex)
	_mat.set_shader_parameter("half_size", cell * float(n - 1) * 0.5)
	_mat.set_shader_parameter("cell", cell)
	_mat.set_shader_parameter("grid", n)
	var albedo := "res://assets/textures/snow_albedo.png"
	if ResourceLoader.exists(albedo):
		_mat.set_shader_parameter("snow_tex", load(albedo))
		_mat.set_shader_parameter("has_tex", true)
	var mi := MeshInstance3D.new()
	mi.name = "SnowMesh"
	mi.mesh = plane
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var half := cell * float(n - 1) * 0.5
	mi.custom_aabb = AABB(Vector3(-half, -0.2, -half), Vector3(half * 2.0, MAX_DEPTH + 1.0, half * 2.0))
	add_child(mi)


func _build_collision() -> void:
	var body := StaticBody3D.new()
	body.name = "SnowBody"
	body.collision_layer = PHYSICS_LAYER
	body.collision_mask = 0
	_shape.map_width = n
	_shape.map_depth = n
	_shape_node = CollisionShape3D.new()
	_shape_node.shape = _shape
	_shape_node.scale = Vector3.ONE * cell
	body.add_child(_shape_node)
	add_child(body)


func material() -> ShaderMaterial:
	return _mat


func sample_world(i: int, j: int) -> Vector3:
	return Vector3(origin.x + float(i) * cell, 0.0, origin.y + float(j) * cell)


func depth_at(x: float, z: float) -> float:
	var fx := clampf((x - origin.x) / cell, 0.0, float(n - 1))
	var fz := clampf((z - origin.y) / cell, 0.0, float(n - 1))
	var i0 := mini(int(fx), n - 2)
	var j0 := mini(int(fz), n - 2)
	var tx := fx - float(i0)
	var tz := fz - float(j0)
	var a := lerpf(heights[j0 * n + i0], heights[j0 * n + i0 + 1], tx)
	var b := lerpf(heights[(j0 + 1) * n + i0], heights[(j0 + 1) * n + i0 + 1], tx)
	return lerpf(a, b, tz)


## Distance along the ray to the snow surface (or to the bare ground under the snow area), -1 if none within max_dist.
func ray_hit(from: Vector3, dir: Vector3, max_dist: float) -> float:
	var step := cell * 0.25
	var t := 0.0
	var prev := -1.0
	while t <= max_dist:
		var p := from + dir * t
		if in_area(p.x, p.z) and p.y <= depth_at(p.x, p.z):
			if prev < 0.0:
				return t
			# Refine between the last point above and this one below.
			var lo := prev
			var hi := t
			for _i in 5:
				var mid := (lo + hi) * 0.5
				var m := from + dir * mid
				if m.y <= depth_at(m.x, m.z):
					hi = mid
				else:
					lo = mid
			return hi
		prev = t
		t += step
	return -1.0


func in_area(x: float, z: float) -> bool:
	return area.has_point(Vector2(x, z))


func total_volume() -> float:
	var s := 0.0
	for h in heights:
		s += h
	return s * cell * cell


## Share of the snow cleared since the session began: 0 = all still there, 1 = the town is clean.
## The start is the volume right after setup (online the room may send other rows later; that counts as change).
func cleared_fraction() -> float:
	if start_volume <= 0.0:
		return 0.0
	return clampf(1.0 - total_volume() / start_volume, 0.0, 1.0)


## Removes up to `volume` m3 of snow in a soft crater. Returns the removed volume.
func dig(p: Vector3, radius: float, volume: float) -> float:
	var cells := _cells_in(p, radius)
	if cells.is_empty() or volume <= 0.0:
		return 0.0
	var wsum := 0.0
	for c in cells:
		if heights[c.x] > 0.0:
			wsum += c.y
	if wsum <= 0.0:
		return 0.0
	var removed := 0.0
	var area_cell := cell * cell
	# Two passes so a shallow spot gives what the rest of the crater lacks.
	for _pass in 2:
		var want := (volume - removed) / area_cell
		if want <= 0.0001:
			break
		var w2 := 0.0
		for c in cells:
			if heights[c.x] > 0.0:
				w2 += c.y
		if w2 <= 0.0:
			break
		for c in cells:
			var h := heights[c.x]
			if h <= 0.0:
				continue
			var take := minf(h, want * c.y / w2)
			var left := h - take
			if left < 0.02:
				take = h
				left = 0.0
			heights[c.x] = left
			removed += take * area_cell
	if removed > 0.0:
		_tex_dirty = true
		_shape_dirty = true
		_note_edit("dig", p, radius, volume)
	return removed


## Piles `volume` m3 of snow in a soft mound. Returns the volume placed.
func pile(p: Vector3, radius: float, volume: float) -> float:
	var cells := _cells_in(p, radius)
	var wsum := 0.0
	for c in cells:
		if rest[c.x] > 0.0 or heights[c.x] > 0.0 or _open_cell(c.x):
			wsum += c.y
	if wsum <= 0.0:
		return 0.0
	var per := volume / (cell * cell) / wsum
	var placed := 0.0
	for c in cells:
		if not (rest[c.x] > 0.0 or heights[c.x] > 0.0 or _open_cell(c.x)):
			continue
		var h := heights[c.x]
		var add := minf(per * c.y, _pile_cap(c.x) - h)
		if add > 0.0:
			heights[c.x] = h + add
			placed += add * cell * cell
	_tex_dirty = true
	_shape_dirty = true
	if placed > 0.0:
		_note_edit("pile", p, radius, volume)
	return placed


## Fills cleared ground back towards its resting depth, never above it (the avalanche): it undoes digging
## but never makes a pile where no snow lay. Spread by how much each cell is missing. Returns m3 placed.
func fill(p: Vector3, radius: float, volume: float) -> float:
	var cells := _cells_in(p, radius)
	var wsum := 0.0
	for c in cells:
		wsum += maxf(0.0, rest[c.x] - heights[c.x]) * c.y
	if wsum <= 0.0:
		return 0.0
	var per := volume / (cell * cell) / wsum
	var placed := 0.0
	for c in cells:
		var gap := rest[c.x] - heights[c.x]
		if gap <= 0.0:
			continue
		var add := minf(per * gap * c.y, gap)
		heights[c.x] += add
		placed += add * cell * cell
	_tex_dirty = true
	_shape_dirty = true
	if placed > 0.0:
		_note_edit("fill", p, radius, volume)
	return placed


func _note_edit(kind: String, p: Vector3, radius: float, volume: float) -> void:
	if _remote:
		return
	var now := Time.get_ticks_msec()
	var j0 := clampi(int((p.z - radius - origin.y) / cell) - 1, 0, n - 1)
	var j1 := clampi(int((p.z + radius - origin.y) / cell) + 2, 0, n - 1)
	for j in range(j0, j1 + 1):
		_local_rows[j] = now
	edited.emit(kind, p, radius, volume)


## An edit made by another player, as the room reported it.
func apply_remote(kind: String, p: Vector3, radius: float, volume: float) -> void:
	_remote = true
	if kind == "dig":
		dig(p, radius, volume)
	elif kind == "pile":
		pile(p, radius, volume)
	elif kind == "fill":
		fill(p, radius, volume)
	_remote = false


## Rows [first, first + count) as bytes, one per sample.
func encode_rows(first: int, count: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(count * n)
	var k0 := first * n
	for k in count * n:
		out[k] = clampi(roundi(heights[k0 + k] / SNAP_RANGE * 255.0), 0, 255)
	return out


## Takes the room's rows. count = -1: the whole field. Rows this player edited a moment ago are kept.
func decode_rows(first: int, count: int, data: PackedByteArray) -> void:
	if count < 0:
		count = data.size() / n
	var now := Time.get_ticks_msec()
	for r in count:
		var j := first + r
		if j >= n:
			break
		if now - int(_local_rows.get(j, -LOCAL_GRACE_MS)) < LOCAL_GRACE_MS:
			continue
		var base := j * n
		for i in n:
			var h := float(data[r * n + i]) / 255.0 * SNAP_RANGE
			if absf(heights[base + i] - h) > SNAP_RANGE / 255.0:
				heights[base + i] = h
	_tex_dirty = true
	_shape_dirty = true


func _open_cell(idx: int) -> bool:
	var w := sample_world(idx % n, idx / n)
	return in_area(w.x, w.z)


## Cells within `radius` of p as Vector2(cell index, falloff weight 0..1).
## How high dropped snow may pile on a cell: low by the doors and the spawn (a jump gets over it, a door is never
## walled off), MAX_DEPTH + 0.4 elsewhere.
func _pile_cap(k: int) -> float:
	var w := Vector2(origin.x + (k % n) * cell, origin.y + (k / n) * cell)
	for sp in _keep_low:
		if w.distance_to(Vector2(sp.x, sp.z)) < 3.0:
			return 0.5
	return MAX_DEPTH + 0.4


func _cells_in(p: Vector3, radius: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var ci := (p.x - origin.x) / cell
	var cj := (p.z - origin.y) / cell
	var r := ceili(radius / cell)
	for j in range(floori(cj) - r, ceili(cj) + r + 1):
		if j < 0 or j >= n:
			continue
		for i in range(floori(ci) - r, ceili(ci) + r + 1):
			if i < 0 or i >= n:
				continue
			var d := Vector2(origin.x + i * cell - p.x, origin.y + j * cell - p.z).length() / radius
			if d < 1.0:
				out.append(Vector2(j * n + i, 1.0 - d * d))
	return out


func _physics_process(delta: float) -> void:
	_refill(delta)
	_shape_timer += delta
	if _refill_dirty:
		_refill_tex_t += delta
		_refill_shape_t += delta
		if _refill_tex_t >= REFILL_TEX_EVERY:
			_refill_tex_t = 0.0
			_tex_dirty = true
		if _refill_shape_t >= REFILL_SHAPE_EVERY:
			_refill_shape_t = 0.0
			_refill_dirty = false
			_shape_dirty = true
	_flush(false)


## Falling snow slowly fills dug ground back to its resting depth. One sweep of all rows per second.
func _refill(delta: float) -> void:
	if heights.is_empty():
		return
	var rows := maxi(1, ceili(float(n) * delta))
	var step := (Catalog.REFILL_M_PER_MIN * refill_scale + storm_refill) / 60.0 * (float(n) / float(rows)) * delta
	for _r in rows:
		var base := _refill_row * n
		for i in n:
			var k := base + i
			var h := heights[k]
			if h < rest[k]:
				heights[k] = minf(rest[k], h + step)
				_refill_dirty = true
		_refill_row = (_refill_row + 1) % n


func _flush(force: bool) -> void:
	if _tex_dirty:
		_tex_dirty = false
		_img.set_data(n, n, false, Image.FORMAT_RF, heights.to_byte_array())
		_tex.update(_img)
	if _shape_dirty and (force or _shape_timer >= COLLISION_REFRESH):
		_shape_dirty = false
		_shape_timer = 0.0
		var data := PackedFloat32Array()
		data.resize(n * n)
		var inv := 1.0 / cell
		for k in n * n:
			data[k] = heights[k] * inv
		_shape.map_data = data
