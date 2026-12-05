class_name SnowFx
extends Node3D
## Falling snow around the camera and snow chunks thrown by shovels and blades.

const FLAKE_AREA := Vector3(36.0, 14.0, 36.0)
const BURST_POOL := 14

var _flakes: CPUParticles3D
var _storm: CPUParticles3D           # the blizzard: thick snow driven sideways (game/events.gd)
var _flake_mat: ShaderMaterial
var _bursts: Array[CPUParticles3D] = []       # firm lumps that arc and drop
var _powder: Array[CPUParticles3D] = []       # the fine powder that hangs and drifts
var _next := 0


func _ready() -> void:
	_flakes = CPUParticles3D.new()
	_flakes.name = "Snowfall"
	_flakes.amount = 1400
	_flakes.lifetime = 9.0
	_flakes.preprocess = 9.0
	_flakes.local_coords = false
	_flakes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_flakes.emission_box_extents = FLAKE_AREA * 0.5
	_flakes.direction = Vector3(0.25, -1.0, 0.1)
	_flakes.spread = 12.0
	_flakes.gravity = Vector3(0.0, -0.4, 0.0)
	_flakes.initial_velocity_min = 0.9
	_flakes.initial_velocity_max = 1.6
	_flakes.scale_amount_min = 0.6
	_flakes.scale_amount_max = 1.3
	var quad := QuadMesh.new()
	quad.size = Vector2(0.08, 0.08)
	_flake_mat = ShaderMaterial.new()
	_flake_mat.shader = load("res://shaders/snowflake.gdshader")
	quad.material = _flake_mat
	_flakes.mesh = quad
	_flakes.visibility_aabb = AABB(-FLAKE_AREA, FLAKE_AREA * 2.0)
	add_child(_flakes)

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
	_flakes.global_position = cam_pos + Vector3(0.0, 4.0, 0.0)
	if _storm != null:
		_storm.global_position = cam_pos + Vector3(-6.0, 2.0, 0.0)
	_flake_mat.set_shader_parameter("box_min", no_snow.position)
	_flake_mat.set_shader_parameter("box_max", no_snow.end)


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
		q.restart()


## The blizzard's strength, 0..1: a second, much thicker snowfall blown sideways past the camera.
func set_storm(k: float) -> void:
	if _storm == null:
		if k <= 0.0:
			return
		_storm = CPUParticles3D.new()
		_storm.name = "Blizzard"
		_storm.amount = 2600
		_storm.lifetime = 2.4
		_storm.local_coords = false
		_storm.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		_storm.emission_box_extents = Vector3(10.0, 5.0, 16.0)
		_storm.direction = Vector3(1.0, -0.25, 0.15)
		_storm.spread = 10.0
		_storm.gravity = Vector3(0.0, -0.6, 0.0)
		_storm.initial_velocity_min = 7.0
		_storm.initial_velocity_max = 11.0
		_storm.scale_amount_min = 0.8
		_storm.scale_amount_max = 1.8
		var quad := QuadMesh.new()
		quad.size = Vector2(0.09, 0.09)
		quad.material = _flake_mat
		_storm.mesh = quad
		_storm.visibility_aabb = AABB(Vector3(-30, -20, -30), Vector3(60, 40, 60))
		add_child(_storm)
	_storm.emitting = k > 0.05
	_storm.speed_scale = lerpf(0.6, 1.0, k)
