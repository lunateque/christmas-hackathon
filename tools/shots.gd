# One windowed run that captures all check frames:
#   godot.sh 300 --path ~/christmas-hackathon --position 5000,5000 --resolution 1280x720 --script res://tools/shots.gd -- out=/abs/dir
extends SceneTree

var out := "/tmp"
var cam: Camera3D

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
	run()

func inst(path: String, parent: Node, pos := Vector3.ZERO, yaw := 0.0) -> Node3D:
	var n: Node3D = load(path).instantiate()
	parent.add_child(n)
	n.position = pos
	n.rotation_degrees.y = yaw
	return n

func shot(name: String, from: Vector3, to: Vector3, frames := 4) -> void:
	cam.global_position = from
	cam.look_at(to, Vector3.UP)
	for i in frames:
		await process_frame
	RenderingServer.force_draw(false, 0.0)
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(out + "/shot_" + name + ".png")
	print("SHOT ", name)

func run() -> void:
	var w := Node3D.new()
	root.add_child(w)
	var town := inst("res://scenes/art/town.tscn", w)
	var ws_origin: Vector3 = town.get_node("WorkshopInteriorOrigin").position
	var ws := inst("res://scenes/art/workshop.tscn", w, ws_origin)
	var park: Vector3 = town.get_node("MachineParking").position
	var plow := inst("res://scenes/art/snowplow.tscn", w, park)
	(plow.get_node("Hopper") as Node3D).scale.y = 0.7
	inst("res://scenes/art/bulldozer.tscn", w, park + Vector3(5, 0, 0))
	var sled := inst("res://scenes/art/sled.tscn", w, park + Vector3(-4, 0, 0))
	(sled.get_node("Hopper") as Node3D).scale.y = 0.8
	var b := inst("res://scenes/art/bucket.tscn", w, ws_origin + ws.get_node("ConveyorStart").position + Vector3(0, -0.03, -0.6))
	(b.get_node("SnowFill") as Node3D).scale.y = 1.0
	var belt: MeshInstance3D = ws.get_node("ConveyorBelt")
	belt.material_override.set_shader_parameter("scroll_speed", 0.3)
	cam = Camera3D.new()
	w.add_child(cam)
	cam.current = true
	cam.near = 0.03
	await process_frame
	var spawn: Vector3 = town.get_node("PlayerSpawn").position + Vector3(0, 1.6, 0)
	var hands := inst("res://scenes/art/hands_shovel.tscn", cam)
	await shot("spawn_shovel", spawn, spawn + Vector3(0, -0.15, -1))
	hands.queue_free()
	hands = inst("res://scenes/art/hands_scraper.tscn", cam)
	await shot("spawn_scraper", spawn, spawn + Vector3(-0.6, -0.2, -1))
	hands.queue_free()
	await shot("aerial", Vector3(0, 38, 44), Vector3(0, 0, -6))
	await shot("door", Vector3(3, 1.7, -10), ws_origin + Vector3(0, 2.5, 6))
	await shot("hatch", Vector3(16, 2.5, -20), ws_origin + Vector3(7.6, 1.0, -2))
	hands = inst("res://scenes/art/hands_bucket.tscn", cam)
	(hands.get_node("SnowFill") as Node3D).scale.y = 0.8
	var wsp: Vector3 = ws_origin + ws.get_node("WorkshopSpawn").position + Vector3(0, 1.6, 0)
	await shot("interior", wsp, wsp + Vector3(0.25, -0.15, -1))
	hands.queue_free()
	await shot("interior_left", wsp + Vector3(1.5, 0, 0), ws_origin + Vector3(-5, 1.5, -2))
	var sc: Marker3D = ws.get_node("ShopCamera")
	cam.global_transform = sc.global_transform
	for i in 4:
		await process_frame
	RenderingServer.force_draw(false, 0.0)
	root.get_viewport().get_texture().get_image().save_png(out + "/shot_shopcam.png")
	await shot("conveyor", ws_origin + Vector3(-0.2, 2.0, 2.2), ws_origin + Vector3(1.5, 1.0, -3.5))
	await shot("machines", park + Vector3(1, 3.2, 8.5), park + Vector3(1, 0.8, 0))
	await shot("machines_back", park + Vector3(1, 4.5, -8), park + Vector3(1, 0.8, 0))
	await shot("houses", Vector3(-10, 2, 8), Vector3(-24, 3, 2))
	var seat: Vector3 = park + plow.get_node("Seat").position
	await shot("plow_seat", seat, seat + Vector3(0, -0.35, -1))
	await shot("east", Vector3(8, 1.7, 8), Vector3(24, 3, 4))
	print("SHOTS DONE")
	quit()
