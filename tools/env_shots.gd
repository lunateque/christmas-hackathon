# Environment check frames in ONE windowed run (eye height 1.6 m, gameplay camera: fov 72, far 400),
# with the gameplay ground snow and snow-cover overlay when those scripts exist.
#   godot.sh 400 --path ~/christmas-hackathon --position 5000,5000 --resolution 1280x720 --script res://tools/env_shots.gd -- out=/abs/dir
extends SceneTree

var out := "/tmp"
var cam: Camera3D


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
	run()


func shot(name: String, from: Vector3, to: Vector3, fov := 72.0) -> void:
	cam.fov = fov
	cam.global_position = from
	cam.look_at(to, Vector3.UP)
	await grab(name)


func grab(name: String) -> void:
	for i in 5:
		await process_frame
	RenderingServer.force_draw(false, 0.0)
	root.get_viewport().get_texture().get_image().save_png(out + "/env_" + name + ".png")
	var dc := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var pr := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var ob := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
	print("SHOT ", name, " draw_calls=", dc, " primitives=", pr, " objects=", ob, " fps=", Engine.get_frames_per_second())


func run() -> void:
	var w := Node3D.new()
	root.add_child(w)
	var town: Node3D = load("res://scenes/art/town.tscn").instantiate()
	w.add_child(town)
	var ws_origin: Vector3 = town.get_node("WorkshopInteriorOrigin").position
	var ws: Node3D = load("res://scenes/art/workshop.tscn").instantiate()
	w.add_child(ws)
	ws.position = ws_origin
	cam = Camera3D.new()
	w.add_child(cam)
	cam.current = true
	cam.near = 0.05
	cam.far = 400.0
	await physics_frame
	await physics_frame
	# gameplay snow (optional)
	if ResourceLoader.exists("res://game/snow_field.gd"):
		var sf = load("res://game/snow_field.gd").new()
		w.add_child(sf)
		var a: Area3D = town.get_node("SnowArea")
		var cs: CollisionShape3D = a.get_node("Shape")
		var sz: Vector3 = (cs.shape as BoxShape3D).size
		var keep := []
		for m in ["PlayerSpawn", "WorkshopDoor", "IntakeHatch", "MachineParking"]:
			keep.append((town.get_node(m) as Node3D).global_position)
		var box := AABB(ws_origin + Vector3(-7, 0, -6), Vector3(14, 5, 12))
		sf.setup(cs.global_position, Vector2(sz.x, sz.z), keep, [box], w.get_world_3d().direct_space_state)
	if ResourceLoader.exists("res://shaders/snow_cover.gdshader"):
		var cover := ShaderMaterial.new()
		cover.shader = load("res://shaders/snow_cover.gdshader")
		cover.set_shader_parameter("box_min", ws_origin + Vector3(-7, 0, -6))
		cover.set_shader_parameter("box_max", ws_origin + Vector3(7, 5.2, 6))
		for mi in town.find_children("*", "MeshInstance3D", true, false):
			if mi.material_overlay == null and mi.name != "Ground" and mi.name != "Moon":
				mi.material_overlay = cover
	var e := Vector3(0, 1.6, 10)
	if "set=mtn" in OS.get_cmdline_user_args():
		for d in [["n", Vector3(0, 0, -1)], ["e", Vector3(1, 0, 0)], ["s", Vector3(0, 0, 1)], ["w", Vector3(-1, 0, 0)]]:
			await shot("mtnset_" + d[0], e, e + d[1] + Vector3(0, 0.12, 0))
		await shot("mtnset_aerial", Vector3(0, 45, 75), Vector3(0, 0, -10))
		await shot("mtnset_hill", Vector3(-30, 1.6, 30), Vector3(-60, 12, 70))
		print("SHOTS DONE")
		quit()
		return
	await shot("spawn_workshop", e, e + Vector3(0, 0.02, -1))
	await shot("spawn_south", e, e + Vector3(0, 0.05, 1))
	await shot("spawn_west", e, e + Vector3(-1, 0.05, 0))
	await shot("spawn_east", e, e + Vector3(1, 0.05, 0))
	await shot("mtn_north", Vector3(0, 1.6, -15), Vector3(0, 1.75, -16))
	await shot("mtn_southwest", Vector3(-15, 1.6, 26), Vector3(-16, 1.7, 27))
	await shot("tree", Vector3(-2, 1.6, 4), Vector3(-9, 4.0, -6))
	await shot("door", Vector3(2.5, 1.6, -11), ws_origin + Vector3(0, 3.0, 6))
	await shot("market", Vector3(2, 1.6, 17), Vector3(0, 1.8, 27))
	await shot("aerial", Vector3(0, 45, 75), Vector3(0, 0, -10))
	var wsp: Vector3 = ws_origin + (ws.get_node("WorkshopSpawn") as Node3D).position + Vector3(0, 1.6, 0)
	await shot("interior", wsp, wsp + Vector3(0.2, 0.0, -1))
	await shot("interior_left", wsp + Vector3(1.5, 0, 0), ws_origin + Vector3(-5.5, 1.8, -1.5))
	await shot("interior_right", wsp + Vector3(-1.0, 0, 0), ws_origin + Vector3(6, 2.0, 1.0))
	var sc: Marker3D = ws.get_node("ShopCamera")
	cam.global_transform = sc.global_transform
	cam.fov = 72.0
	await grab("shopcam_fov72")
	cam.fov = float(sc.get_meta("fov", 72.0))
	await grab("shopcam_fovmeta")
	print("SHOTS DONE")
	quit()
