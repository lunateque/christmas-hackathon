extends "res://game/tests/play_test.gd"
## A short film of the townsfolk: a few seconds with each one, E pressed once to hear a line.
##   godot --resolution 1280x720 --fixed-fps 30 --write-movie out.avi -s res://game/tests/npc_film.gd


func _run() -> void:
	while not main.ready_done:
		await process_frame
	await bot.frames(10)
	var npcs: Npcs = main.npcs
	var order := ["soldier", "mouse_king", "fairy", "clara"]
	var args := OS.get_cmdline_user_args()
	if args.find("--only") >= 0 and args.find("--only") + 1 < args.size():
		order = [args[args.find("--only") + 1]]
	for id in order:
		var p: Dictionary = {}
		for q in npcs.people:
			if q["id"] == id:
				p = q
		var r: Node3D = p["root"]
		var fwd := -r.global_basis.z
		var side := r.global_basis.x
		var stand := r.global_position + fwd * 2.8 + side * 1.0
		if id == "soldier" or id == "mouse_king":       # the arguing pair, both in view from the side
			var mid: Vector3 = (npcs.people[1]["root"].global_position + npcs.people[2]["root"].global_position) * 0.5
			stand = mid + side * 3.4
		if id == "clara":
			stand = r.global_position - fwd * 0.8 - side * 2.8
		npcs._card.hide_card()
		stand.y = main.snow.depth_at(stand.x, stand.z) + 0.1
		bot.player().place(Transform3D(Basis.looking_at(r.global_position - stand, Vector3.UP), stand))
		# look a little below the middle of them: they sit in the upper half, clear of the note
		var aim: Vector3 = r.global_position + Vector3.UP * (0.55 if id == "fairy" else 0.2)
		var d: Vector3 = aim - (stand + Vector3.UP * 1.6)
		bot.player().yaw = atan2(-d.x, -d.z)
		bot.player().pitch = atan2(d.y, Vector2(d.x, d.z).length())
		if id == "mouse_king":
			await bot.seconds(4.0)       # the argument plays out first
		await bot.seconds(2.0)
		npcs.talk(p)
		await bot.seconds(4.0)
	await Audio.shutdown()
	quit(0)
