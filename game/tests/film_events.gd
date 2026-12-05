extends "res://game/tests/play_test.gd"
## A short film of the Mouse King's events for showing the team, played by the bot with a smooth camera:
## digging (the snow puffs), the blizzard, the avalanche and the thieves (one steals, the shovel gets it back).
##   godot --resolution 1280x720 --fixed-fps 30 --write-movie <file.avi> -s res://game/tests/film_events.gd


func _run() -> void:
	while not main.ready_done:
		await process_frame
	main._capture_mouse(true)
	await bot.frames(10)
	await _dig()
	await _blizzard()
	await _avalanche()
	await _thieves()
	await bot.seconds(1.0)
	await Audio.shutdown()
	quit(0)


## The point of `r` farthest from every prop and wall (no collider within `clear` metres), on the ground.
func open_spot(r: Rect2, clear := 5.0) -> Vector3:
	var space: PhysicsDirectSpaceState3D = main.world.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	q.shape = sphere
	q.collision_mask = 1 | 32
	var best := Vector3(r.get_center().x, 0.0, r.get_center().y)
	var best_r := 0.0
	var x := r.position.x + 2.0
	while x < r.end.x - 2.0:
		var z := r.position.y + 2.0
		while z < r.end.y - 2.0:
			var free := 0.0
			for rad in [1.5, 2.5, 3.5, 4.5, 5.5, 7.0]:
				sphere.radius = rad
				q.transform = Transform3D(Basis.IDENTITY, Vector3(x, 1.2, z))
				if not space.intersect_shape(q, 1).is_empty():
					break
				free = rad
			if free > best_r:
				best_r = free
				best = Vector3(x, 0.0, z)
			if best_r >= clear:
				return best
			z += 1.5
		x += 1.5
	return best


## Turns the view towards a point at a calm speed (no snapping cuts).
func glide(p: Vector3, speed := 14.0) -> void:
	for i in 240:
		var eye: Transform3D = main.cam.global_transform
		var d := p - eye.origin
		var yaw := atan2(-d.x, -d.z)
		var pitch := atan2(d.y, Vector2(d.x, d.z).length())
		var dy := wrapf(yaw - bot.player().yaw, -PI, PI)
		var dp := pitch - bot.player().pitch
		if absf(dy) < 0.01 and absf(dp) < 0.01:
			return
		bot.move_mouse((Vector2(-dy, -dp) / Player.MOUSE_SENSITIVITY).limit_length(speed))
		await bot.frames(1)


func dig_for(t: float) -> void:
	Input.action_press("dig")
	await bot.seconds(t)
	Input.action_release("dig")


func _dig() -> void:
	var spot := snow_spot(bot.player().global_position, 0.4, 2.0)
	await bot.walk_to(spot, 1.8, 10.0)
	await glide(spot + (spot - bot.player().global_position).normalized() * 2.5 + Vector3(0, 0.3, 0), 30.0)
	await bot.seconds(0.5)
	await dig_for(3.5)
	# empty the bucket so there is room again
	main.progress.bucket = 0.0
	await bot.seconds(0.4)


func _blizzard() -> void:
	main.events.start("blizzard")
	await glide(bot.player().global_position + Vector3(8, 1.2, -6))
	await bot.seconds(Events.BLIZZARD_RAMP)
	bot.key(KEY_W, true)
	await bot.seconds(2.5)
	bot.key(KEY_W, false)
	var spot := snow_spot(bot.player().global_position, 0.4, 1.5)
	await glide(spot, 24.0)
	await dig_for(2.0)
	main.progress.bucket = 0.0
	await glide(bot.player().global_position + Vector3(-6, 1.0, -8))
	await bot.seconds(1.5)
	# let it lift a little sooner than in the game
	main.events._blizzard_t = Events.BLIZZARD_LEN - Events.BLIZZARD_RAMP
	await bot.seconds(Events.BLIZZARD_RAMP + 0.5)


func _avalanche() -> void:
	var s: SnowField = main.snow
	var a: Rect2 = s.area
	var far := 0.5 if main.world.marker("IntakeHatch").origin.z < a.get_center().y else 0.0
	var q := Rect2(a.position + a.size * Vector2(0.5, far), a.size * 0.5)
	# this quarter has been dug out: the Mouse King will bury it again
	for j in s.n:
		for i in s.n:
			var w := s.sample_world(i, j)
			if q.has_point(Vector2(w.x, w.z)):
				s.heights[j * s.n + i] = 0.0
	s._tex_dirty = true
	s._shape_dirty = true
	var inner_z := q.position.y if far > 0.0 else q.end.y
	var outer_z := q.end.y if far > 0.0 else q.position.y
	var stand := open_spot(Rect2(q.get_center().x - 5.0, minf(inner_z, outer_z), 10.0, q.size.y).intersection(q))
	stand.z = clampf(stand.z, minf(inner_z, outer_z) + 4.0, maxf(inner_z, outer_z) - 4.0)
	stand.x = q.get_center().x + 3.5      # beside the candy cane in the middle of the street, not into it
	bot.player().global_position = stand + Vector3.UP * 0.3
	await bot.frames(3)
	await glide(Vector3(q.get_center().x, 1.2, outer_z), 60.0)
	await bot.seconds(1.0)
	main.events.start("avalanche")
	await bot.seconds(Events.AVALANCHE_WARN + Events.AVALANCHE_LEN + 1.5)
	await glide(Vector3(q.get_center().x + 4.0, 0.2, lerpf(inner_z, outer_z, 0.5)))
	await bot.seconds(1.5)


func _thieves() -> void:
	var p: Progress = main.progress
	p.acorns = 1200
	p.bucket = 4.0
	# out on the open field (the avalanche quarter), where nothing stands in the way of the chase
	var a: Rect2 = main.snow.area
	var far := 0.5 if main.world.marker("IntakeHatch").origin.z < a.get_center().y else 0.0
	var q := Rect2(a.position + a.size * Vector2(0.0, far), a.size * 0.5)
	var stand := snow_spot(main.world.marker("PlayerSpawn").origin, 0.2)
	bot.player().global_position = stand + Vector3.UP * 0.6
	await bot.frames(3)
	main.events.start("thieves")
	var first: MouseThief = main.events.thieves[1]
	# only the middle one comes all the way; the others lose heart after a few seconds
	for m in main.events.thieves:
		if m != first:
			m.age = Events.THIEF_GIVE_UP - 3.0
	await glide(first.global_position + Vector3.UP * 0.5, 40.0)
	var end := bot.game_time() + 25.0
	while bot.game_time() < end and first.state != MouseThief.State.FLEE:
		await glide(first.global_position + Vector3.UP * 0.4, 18.0)
		await bot.frames(1)
	var thief := first
	await glide(thief.global_position + Vector3.UP * 0.5, 30.0)
	await bot.seconds(0.6)
	end = bot.game_time() + 15.0
	while bot.game_time() < end and is_instance_valid(thief) and main.events.thieves.has(thief):
		var tp := thief.global_position
		if bot.xz_dist(bot.player().global_position, tp) > 2.0:
			bot.key(KEY_W, true)
			await bot.look_flat(tp)
			await bot.frames(1)
		else:
			bot.key(KEY_W, false)
			await glide(tp + Vector3.UP * 0.9, 80.0)
			Input.action_press("dig")
			await bot.frames(3)
			Input.action_release("dig")
			await bot.seconds(0.6)
	bot.key(KEY_W, false)
	await bot.seconds(2.5)
