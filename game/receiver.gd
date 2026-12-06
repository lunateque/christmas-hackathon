class_name Receiver
extends Node3D
## The Snow Receiver in the workshop: a bucket rides the belt into the furnace and turns into acorns.

## owner: who placed the snow (online: the player's peer id; solo: 0). Each client pays only its own.
signal paid(acorns: int, units: float, owner: int)

const RIDE_TIME := 2.6
## The belt texture scrolls in tiles per second; one tile is this many metres of belt.
const BELT_TILE_M := 2.2
const FLARE_TIME := 0.8
## The furnace swallows the bucket: it slides on into the mouth, tips forward and drops into the fire.
const SWALLOW_TIME := 0.5
const SWALLOW_DEPTH := 0.6      # metres past the end of the belt, inside the furnace

var start: Node3D
var end: Node3D
var belt: MeshInstance3D
var furnace: OmniLight3D
var rate_label: Label3D
var melter: SnowMelter
var last_pay_pos := Vector3.ZERO
var acorn_rate := Catalog.ACORNS_PER_UNIT
var _furnace_base := 1.0
var _flare := 0.0
var _riding := 0
var _belt_speed := 0.0
var _belt_offset := 0.0
var _model: Node3D
var _model_scale := Vector3.ONE
var _steam: CPUParticles3D
var _embers: CPUParticles3D
var _pulse: Tween


func setup(world: World) -> void:
	start = world.node("ConveyorStart") as Node3D
	end = world.node("ConveyorEnd") as Node3D
	belt = world.node("ConveyorBelt") as MeshInstance3D
	furnace = world.node("FurnaceLight") as OmniLight3D
	rate_label = world.node("RateLabel") as Label3D
	melter = world.snow_melter
	if furnace != null:
		_furnace_base = furnace.light_energy
	var rec := world.node("SnowReceiver")
	if rec != null:
		_model = rec.get_node_or_null("Model") as Node3D
	if _model != null:
		_model_scale = _model.scale
	_build_fx()
	_set_belt_offset(0.0)


func place_point() -> Vector3:
	return start.global_position if start != null else global_position


func show_rate(bucket_capacity: int) -> void:
	if rate_label != null:
		rate_label.text = tr("RATE\n1 snow = %d acorns\nFull bucket = %d") % [acorn_rate, bucket_capacity * acorn_rate]
	if melter != null:
		melter.show_rate(acorn_rate, bucket_capacity)


## Puts a bucket with `units` of snow on the belt. Acorns are paid when it reaches the furnace.
func place_bucket(units: float, look := "", owner := 0) -> void:
	var b := Art.bucket(look)
	b.name = "RidingBucket"
	add_child(b)
	var fill := Art.find(b, "SnowFill") as Node3D
	if fill != null:
		fill.scale.y = 1.0
	b.global_position = start.global_position
	b.global_basis = start.global_basis
	_riding += 1
	var into := (end.global_position - start.global_position).normalized()
	var inside := end.global_position + into * SWALLOW_DEPTH + Vector3.DOWN * 0.35   # sinks into the fire bed: the handle of the huge bucket never pokes out of the roof
	var tw := create_tween()
	tw.tween_property(b, "global_position", end.global_position, RIDE_TIME).set_trans(Tween.TRANS_LINEAR)
	# swallowed: pulled on into the fire, faster as the furnace takes it
	tw.tween_property(b, "global_position", inside, SWALLOW_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_callback(_gulp.bind(units, owner)).set_delay(SWALLOW_TIME * 0.7)
	tw.tween_callback(_arrive.bind(b))


## Outdoor Snow-Melter (buckets on foot, sled, and machines) pays acorns straight from IntakeHatch.
func feed(units: float, owner := 0) -> void:
	_flare = FLARE_TIME
	if melter != null:
		melter.pulse(units)
		last_pay_pos = melter.pay_origin()
	else:
		last_pay_pos = end.global_position if end != null else global_position
	_pay(units, owner, last_pay_pos)


func _arrive(b: Node3D) -> void:
	b.queue_free()
	_riding -= 1


## The moment the furnace takes the snow: a flare, a gulp of the whole machine, steam and sparks, the pay.
func _gulp(units: float, owner := 0) -> void:
	_flare = FLARE_TIME
	var mouth := end.global_position + (end.global_position - start.global_position).normalized() * 0.25
	if _steam != null:
		_steam.global_position = mouth + Vector3.UP * 0.75 - (end.global_position - start.global_position).normalized() * 0.3
		_steam.restart()
		_embers.global_position = mouth + Vector3.UP * 0.1
		_embers.restart()
	if _model != null:
		if _pulse != null:
			_pulse.kill()
		_model.scale = _model_scale
		_pulse = create_tween()
		_pulse.tween_property(_model, "scale", _model_scale * Vector3(1.04, 0.95, 1.04), 0.08).set_trans(Tween.TRANS_QUAD)
		_pulse.tween_property(_model, "scale", _model_scale * Vector3(0.98, 1.04, 0.98), 0.12).set_trans(Tween.TRANS_QUAD)
		_pulse.tween_property(_model, "scale", _model_scale, 0.35).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	last_pay_pos = end.global_position if end != null else global_position
	_pay(units, owner, last_pay_pos)


## Steam (melted snow) puffing out of the mouth and a spray of sparks. Built once, restarted per bucket.
func _build_fx() -> void:
	_steam = CPUParticles3D.new()
	_steam.name = "Steam"
	_steam.emitting = false
	_steam.one_shot = true
	_steam.amount = 12
	_steam.lifetime = 1.6
	_steam.explosiveness = 0.75
	_steam.local_coords = false
	_steam.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_steam.emission_box_extents = Vector3(0.35, 0.05, 0.1)
	_steam.direction = Vector3(0, 1, 0.6)
	_steam.spread = 25.0
	_steam.gravity = Vector3(0, 0.9, 0)
	_steam.initial_velocity_min = 0.8
	_steam.initial_velocity_max = 1.8
	_steam.damping_min = 1.0
	_steam.damping_max = 2.0
	_steam.scale_amount_min = 0.7
	_steam.scale_amount_max = 1.3
	# grows as it rises, then thins away (no colour ramp: a ramp left one puff black at the start)
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.5))
	grow.add_point(Vector2(0.6, 1.4))
	grow.add_point(Vector2(1.0, 0.0))
	_steam.scale_amount_curve = grow
	var puff := QuadMesh.new()
	puff.size = Vector2(0.2, 0.2)
	var pm := StandardMaterial3D.new()
	pm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.albedo_color = Color(0.91, 0.89, 0.94, 0.5)
	pm.albedo_texture = _puff_texture()
	pm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	puff.material = pm
	_steam.mesh = puff
	add_child(_steam)

	_embers = CPUParticles3D.new()
	_embers.name = "Embers"
	_embers.emitting = false
	_embers.one_shot = true
	_embers.amount = 22
	_embers.lifetime = 0.9
	_embers.explosiveness = 0.9
	_embers.local_coords = false
	_embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_embers.emission_sphere_radius = 0.2
	_embers.direction = Vector3(0, 1, 0.6)
	_embers.spread = 40.0
	_embers.gravity = Vector3(0, -5.0, 0)
	_embers.initial_velocity_min = 1.5
	_embers.initial_velocity_max = 3.2
	_embers.scale_amount_min = 0.5
	_embers.scale_amount_max = 1.0
	var hot := Gradient.new()
	hot.set_color(0, Color("ffe08a"))
	hot.set_color(1, Color(0.94, 0.35, 0.1, 0.0))
	_embers.color_ramp = hot
	var spark := BoxMesh.new()
	spark.size = Vector3.ONE * 0.035
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.vertex_color_use_as_albedo = true
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.emission_enabled = true
	sm.emission = Color("ffb84d")
	spark.material = sm
	_embers.mesh = spark
	add_child(_embers)


## A chunky round puff, 16 px, hard pixel edges (no smooth gradients, like the rest of the art).
func _puff_texture() -> ImageTexture:
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			var d := Vector2(x - 7.5, y - 7.5).length() / 7.5
			var a := 0.0 if d > 1.0 else (1.0 if d < 0.55 else 0.6)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


func _pay(units: float, owner := 0, at := Vector3.ZERO) -> void:
	var sound_pos := at if at != Vector3.ZERO else (end.global_position if end != null else global_position)
	Audio.play_at("furnace", sound_pos)
	var acorns := int(round(units * acorn_rate))
	paid.emit(acorns, units, owner)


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
