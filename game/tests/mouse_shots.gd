extends "res://game/tests/play_test.gd"
## Shots of a mouse thief running, to check the model faces where it runs: from the front, the side, behind.
##   godot --resolution 1280x720 --fixed-fps 60 -s res://game/tests/mouse_shots.gd -- --shots <dir>


func _run() -> void:
	while not main.ready_done:
		await process_frame
	await bot.frames(10)
	var p: Vector3 = bot.player().global_position
	var fwd: Vector3 = bot.player().flat_forward()
	var m := MouseThief.new()
	main.world.add_child(m)
	var start := p + fwd * 3.2
	start.y = main.snow.depth_at(start.x, start.z) + 0.2
	m.global_position = start
	m.home = start
	m.loot_snow = 4.0
	m.loot_acorns = 100
	m.carry(load(Art.BUCKET), load("res://assets/models/acorn.glb"))
	# runs towards the camera: we should see its face
	m.state = MouseThief.State.FLEE
	m.target = p
	for i in 3:
		for k in 15:
			m.step(1.0 / 60.0)
			await bot.frames(1)
		m.global_position = start
		await bot.frames(1)
		m._hold_in_hands()
		await bot.look_at_point(m.global_position + Vector3.UP * 0.5)
		await bot.shot("mouse_front_%d" % i)
	# runs to the right across the view: we should see its left side
	var right := fwd.cross(Vector3.UP).normalized()
	m.target = start + right * 30.0
	for i in 3:
		for k in 15:
			m.step(1.0 / 60.0)
			await bot.frames(1)
		m.global_position = start
		await bot.frames(1)
		m._hold_in_hands()
		await bot.shot("mouse_side_%d" % i)
	print("hands: ", m._hand_r, " ", m._hand_l, " anims: ", m._anim.get_animation_list() if m._anim else "none", " playing ", m._anim.current_animation if m._anim else "")
	await Audio.shutdown()
	quit(0)
