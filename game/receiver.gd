class_name Receiver
extends Node3D
## The Snow Receiver in the workshop: a bucket rides the belt into the furnace and turns into acorns.

signal paid(acorns: int, units: float)

const RIDE_TIME := 2.6
## The belt texture scrolls in tiles per second; one tile is this many metres of belt (art contract).
const BELT_TILE_M := 2.2
const FLARE_TIME := 0.8

var start: Node3D
var end: Node3D
var belt: MeshInstance3D
var furnace: OmniLight3D
var rate_label: Label3D
var _furnace_base := 1.0
var _flare := 0.0
var _riding := 0
var _belt_speed := 0.0
var _belt_offset := 0.0


func setup(world: World) -> void:
	start = world.node("ConveyorStart") as Node3D
	end = world.node("ConveyorEnd") as Node3D
	belt = world.node("ConveyorBelt") as MeshInstance3D
	furnace = world.node("FurnaceLight") as OmniLight3D
	rate_label = world.node("RateLabel") as Label3D
	if furnace != null:
		_furnace_base = furnace.light_energy
	_set_belt_offset(0.0)


func place_point() -> Vector3:
	return start.global_position if start != null else global_position


func show_rate(bucket_capacity: int) -> void:
	if rate_label != null:
		rate_label.text = "RATE\n1 snow = %d acorns\nFull bucket = %d" % [Catalog.ACORNS_PER_UNIT, bucket_capacity * Catalog.ACORNS_PER_UNIT]


## Puts a bucket with `units` of snow on the belt. Acorns are paid when it reaches the furnace.
func place_bucket(units: float, look := "") -> void:
	var b := Art.bucket(look)
	b.name = "RidingBucket"
	add_child(b)
	var fill := Art.find(b, "SnowFill") as Node3D
	if fill != null:
		fill.scale.y = 1.0
	b.global_position = start.global_position
	b.global_basis = start.global_basis
	_riding += 1
	var tw := create_tween()
	tw.tween_property(b, "global_position", end.global_position, RIDE_TIME).set_trans(Tween.TRANS_LINEAR)
	tw.tween_property(b, "scale", Vector3.ONE * 0.05, 0.25)
	tw.tween_callback(_arrive.bind(b, units))


## Machines and the sled unload through the intake hatch straight into the furnace.
func feed(units: float) -> void:
	_flare = FLARE_TIME
	_pay(units)


func _arrive(b: Node3D, units: float) -> void:
	b.queue_free()
	_riding -= 1
	_flare = FLARE_TIME
	_pay(units)


func _pay(units: float) -> void:
	Audio.play_at("furnace", end.global_position if end != null else global_position)
	var acorns := int(round(units * Catalog.ACORNS_PER_UNIT))
	paid.emit(acorns, units)


func is_busy() -> bool:
	return _riding > 0


func _process(delta: float) -> void:
	var ride_speed := start.global_position.distance_to(end.global_position) / RIDE_TIME if start != null and end != null else 1.0
	var target := ride_speed / BELT_TILE_M if _riding > 0 else 0.0
	_belt_speed = move_toward(_belt_speed, target, delta * 2.0)
	if _belt_speed > 0.0:
		# Drive the belt offset ourselves (scroll_speed stays 0) so speeding up and slowing down never jumps.
		_belt_offset = fmod(_belt_offset + _belt_speed * delta, 1000.0)
		_set_belt_offset(_belt_offset)
	if furnace != null:
		_flare = maxf(0.0, _flare - delta)
		var flicker := 1.0 + sin(Time.get_ticks_msec() * 0.011) * 0.06
		furnace.light_energy = _furnace_base * flicker * (1.0 + 3.0 * (_flare / FLARE_TIME))


func _set_belt_offset(v: float) -> void:
	if belt == null:
		return
	var m := belt.get_active_material(0)
	if m is ShaderMaterial:
		(m as ShaderMaterial).set_shader_parameter("scroll_speed", 0.0)
		(m as ShaderMaterial).set_shader_parameter("offset", v)
