class_name Sled
extends Node3D
## The sled trails behind the player along his path (so it follows through doors) and holds extra snow.

const FOLLOW_DISTANCE := 1.9
const TRAIL_STEP := 0.25

var visual: Node3D
var _hopper: Node3D
var _trail: Array[Vector3] = []
var _space: PhysicsDirectSpaceState3D
var _query := PhysicsRayQueryParameters3D.new()


func _ready() -> void:
	visual = Art.sled()
	add_child(visual)
	_hopper = Art.find(visual, "Hopper") as Node3D
	_query.collision_mask = 1 | SnowField.PHYSICS_LAYER
	set_fill(0.0)


func start_at(p: Vector3) -> void:
	global_position = p
	_trail = [p]


func set_fill(ratio: float) -> void:
	if _hopper != null:
		_hopper.scale.y = maxf(0.001, ratio)
		_hopper.visible = ratio > 0.01


func follow(player_pos: Vector3, delta: float) -> void:
	if _trail.is_empty() or _trail[-1].distance_to(player_pos) > TRAIL_STEP:
		_trail.append(player_pos)
	# Walk back along the trail until FOLLOW_DISTANCE of path length from the player.
	var target := _trail[0]
	var dist := 0.0
	var prev := player_pos
	for i in range(_trail.size() - 1, -1, -1):
		var seg := prev.distance_to(_trail[i])
		if dist + seg >= FOLLOW_DISTANCE:
			target = prev.lerp(_trail[i], (FOLLOW_DISTANCE - dist) / maxf(seg, 0.001))
			if i > 0:
				_trail = _trail.slice(i - 1)
			break
		dist += seg
		prev = _trail[i]
	var flat := Vector3(target.x, global_position.y, target.z)
	var move := flat - global_position
	if move.length() > 0.01:
		var dir := Vector3(player_pos.x - global_position.x, 0, player_pos.z - global_position.z)
		if dir.length() > 0.2:
			var yaw := atan2(-dir.x, -dir.z)
			rotation.y = lerp_angle(rotation.y, yaw, minf(1.0, delta * 6.0))
	global_position = global_position.lerp(flat, minf(1.0, delta * 8.0))
	global_position.y = lerpf(global_position.y, _ground_y(global_position), minf(1.0, delta * 10.0))


func _ground_y(p: Vector3) -> float:
	if _space == null:
		_space = get_world_3d().direct_space_state
	_query.from = p + Vector3.UP * 2.0
	_query.to = p + Vector3.DOWN * 2.0
	var hit := _space.intersect_ray(_query)
	return hit.position.y if not hit.is_empty() else p.y
