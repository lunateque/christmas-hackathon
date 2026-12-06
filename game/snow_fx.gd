class_name SnowFx
extends Node3D
## Falling snow around the camera and snow chunks thrown by shovels and blades.

const FLAKE_AREA := Vector3(36.0, 14.0, 36.0)
const STORM_AREA := Vector3(22.0, 10.0, 22.0)
const BURST_POOL := 14

var _flakes: MultiMeshInstance3D      # the snowfall, moved on the GPU (shaders/snowfall.gdshader)
var _storm: MultiMeshInstance3D       # the blizzard: thick snow driven sideways (game/events.gd)
var _flake_mat: ShaderMaterial
var _storm_mat: ShaderMaterial
var _storm_k := 0.0
var _bursts: Array[CPUParticles3D] = []       # firm lumps that arc and drop
var _powder: Array[CPUParticles3D] = []       # the fine powder that hangs and drifts
var _next := 0


func _ready() -> void:
	_flake_mat = _snow_material(FLAKE_AREA, Vector3(0.35, -1.25, 0.12), 1.0, 4.0)
	_flakes = _snow_layer("Snowfall", 1400, 0.08, FLAKE_AREA, _flake_mat)
	_storm_mat = _snow_material(STORM_AREA, Vector3(9.0, -2.0, 1.2), 0.2, 2.0)
	_storm_mat.set_shader_parameter("strength", 0.0)
	_storm = _snow_layer("Blizzard", 2600, 0.09, STORM_AREA, _storm_mat)
	_storm.visible = false

	for i in BURST_POOL:
		var clumps := _burst_particles(_puff_material(0.12, 0.22, 1.0), 0.13)
		clumps.lifetime = 0.9
		clumps.explosiveness = 0.9
		clumps.gravity = Vector3(0, -11.0, 0)
		clumps.initial_velocity_min = 2.0
		clumps.initial_velocity_max = 4.2
		clumps.scale_amount_min = 0.45
		clumps.scale_amount_max = 1.5
		clumps.damping_min = 0.5
		clumps.damping_max = 1.5
		clumps.color_ramp = _fade(0.75)
		var powder := _burst_particles(_puff_material(0.7, 0.3, 0.55), 0.32)
		powder.lifetime = 1.3
		powder.explosiveness = 0.75
		powder.gravity = Vector3(0, -1.6, 0)
		powder.initial_velocity_min = 0.8
		powder.initial_velocity_max = 2.2
		powder.scale_amount_min = 0.6
		powder.scale_amount_max = 1.4
		powder.damping_min = 2.0
		powder.damping_max = 3.5
		var grow := Curve.new()
		grow.add_point(Vector2(0.0, 0.45))
		grow.add_point(Vector2(1.0, 1.0))
		powder.scale_amount_curve = grow
		powder.color_ramp = _fade(0.25)
		_bursts.append(clumps)
		_powder.append(powder)


func _burst_particles(mat: ShaderMaterial, size: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.amount = 18
	p.local_coords = false
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	quad.material = mat
	p.mesh = quad
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.15
	p.spread = 35.0
	add_child(p)
	return p


func _puff_material(softness: float, ragged: float, opacity: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/snow_puff.gdshader")
	m.set_shader_parameter("softness", softness)
	m.set_shader_parameter("ragged", ragged)
	m.set_shader_parameter("opacity", opacity)
	return m


## Opaque, then fading out from `from` of the life to the end.
func _fade(from: float) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(from, Color(1, 1, 1, 1))
	return g


## Keeps the snowfall around the camera. Flakes never fall inside `no_snow` (the workshop).
func follow(cam_pos: Vector3, no_snow: AABB) -> void:
	for m in [_flake_mat, _storm_mat]:
		m.set_shader_parameter("cam_pos", cam_pos)
		m.set_shader_parameter("box_min", no_snow.position)
		m.set_shader_parameter("box_max", no_snow.end)


func _snow_material(area: Vector3, wind: Vector3, flutter: float, rise: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/snowfall.gdshader")
	m.set_shader_parameter("box", area)
	m.set_shader_parameter("wind", wind)
	m.set_shader_parameter("flutter", flutter)
	m.set_shader_parameter("rise", rise)
	return m


## `count` quads at fixed random points of a box; the shader does all the moving.
func _snow_layer(layer_name: String, count: int, size: float, area: Vector3, mat: ShaderMaterial) -> MultiMeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	quad.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = quad
	mm.instance_count = count
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(layer_name)
	for i in count:
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(rng.randf() * area.x, rng.randf() * area.y, rng.randf() * area.z)))
	var mi := MultiMeshInstance3D.new()
	mi.name = layer_name
	mi.multimesh = mm
	mi.top_level = true
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-1e5, -1e3, -1e5), Vector3(2e5, 2e3, 2e5))   # never culled: the shader puts it round the camera
	add_child(mi)
	return mi


## Throws chunks of snow from `pos` towards `dir` (mostly up).
func burst(pos: Vector3, dir: Vector3, amount := 18) -> void:
	var p := _bursts[_next]
	var d := _powder[_next]
	_next = (_next + 1) % _bursts.size()
	var n := maxi(4, int(amount * 0.6))
	if p.amount != n:
		p.amount = n
	var m := maxi(3, int(amount * 0.5))
	if d.amount != m:
		d.amount = m
	for q in [p, d]:
		q.global_position = pos
		q.direction = dir.normalized()
		q.spread = 35.0
		q.restart()


## A low ring of powder kicked up round a dig; `power` 0..1 grows it with the tool.
func dust(pos: Vector3, power: float) -> void:
	var d := _powder[_next]
	_next = (_next + 1) % _bursts.size()
	d.amount = maxi(4, int(6 + 12 * power))
	d.global_position = pos + Vector3.UP * 0.05
	d.direction = Vector3.UP
	d.spread = 80.0
	d.restart()


## The blizzard's strength, 0..1: a second, much thicker snowfall blown sideways past the camera.
func set_storm(k: float) -> void:
	_storm_k = k
	_storm.visible = k > 0.02
	_storm_mat.set_shader_parameter("strength", k)


## Warm-up (game/warmup.gd): fires one burst of each kind at `pos` and draws the blizzard layer for a few
## frames, so their shaders are compiled before the game needs them.
func warm(pos: Vector3) -> void:
	burst(pos, Vector3.UP, 12)
	_storm.visible = true


func warm_done() -> void:
	_storm.visible = _storm_k > 0.02


func storm_on() -> bool:
	return _storm.visible
