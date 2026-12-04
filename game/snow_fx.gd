class_name SnowFx
extends Node3D
## Falling snow around the camera and snow chunks thrown by shovels and blades.

const FLAKE_AREA := Vector3(36.0, 14.0, 36.0)
const BURST_POOL := 6

var _flakes: CPUParticles3D
var _flake_mat: ShaderMaterial
var _bursts: Array[CPUParticles3D] = []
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
	quad.size = Vector2(0.06, 0.06)
	_flake_mat = ShaderMaterial.new()
	_flake_mat.shader = load("res://shaders/snowflake.gdshader")
	quad.material = _flake_mat
	_flakes.mesh = quad
	_flakes.visibility_aabb = AABB(-FLAKE_AREA, FLAKE_AREA * 2.0)
	add_child(_flakes)

	var chunk := BoxMesh.new()
	chunk.size = Vector3.ONE * 0.09
	chunk.material = Art.snow_material()
	for i in BURST_POOL:
		var p := CPUParticles3D.new()
		p.emitting = false
		p.one_shot = true
		p.amount = 18
		p.lifetime = 0.9
		p.explosiveness = 0.9
		p.local_coords = false
		p.mesh = chunk
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = 0.15
		p.spread = 35.0
		p.gravity = Vector3(0, -11.0, 0)
		p.initial_velocity_min = 2.0
		p.initial_velocity_max = 4.2
		p.angular_velocity_min = -360.0
		p.angular_velocity_max = 360.0
		p.scale_amount_min = 0.5
		p.scale_amount_max = 1.6
		p.damping_min = 0.5
		p.damping_max = 1.5
		add_child(p)
		_bursts.append(p)


## Keeps the snowfall around the camera. Flakes never fall inside `no_snow` (the workshop).
func follow(cam_pos: Vector3, no_snow: AABB) -> void:
	_flakes.global_position = cam_pos + Vector3(0.0, 4.0, 0.0)
	_flake_mat.set_shader_parameter("box_min", no_snow.position)
	_flake_mat.set_shader_parameter("box_max", no_snow.end)


## Throws chunks of snow from `pos` towards `dir` (mostly up).
func burst(pos: Vector3, dir: Vector3, amount := 18) -> void:
	var p := _bursts[_next]
	_next = (_next + 1) % _bursts.size()
	if p.amount != amount:
		p.amount = amount
	p.global_position = pos
	p.direction = dir.normalized()
	p.restart()
