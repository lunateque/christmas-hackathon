extends SceneTree
## Shop icons of the pranks, rendered from their 3D models (game/fireworks.gd) with a transparent background:
##   godot --path . -s res://game/tests/prank_icons.gd -- out=/abs/dir
## Writes <dir>/firecracker.png and <dir>/earmuffs.png (512 px); then, like every icon:
##   python3 tools/postprocess.py --in <dir>/firecracker.png --out assets/ui/icons/firecracker.png --size 128
## Needs a window (headless does not draw).

var out := "user://"


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
	_run.call_deferred()


func _run() -> void:
	var fw: GDScript = load("res://game/fireworks.gd")
	var rocket: Node3D = fw.build_rocket()
	var holder := Node3D.new()
	holder.add_child(rocket)
	rocket.position = Vector3(0, 0.17, 0)       # the middle of tube and stick at the centre
	holder.rotation_degrees = Vector3(0, 0, -38)
	await _shoot(holder, "firecracker", 1.05)
	var muffs: Node3D = fw.build_earmuffs()
	var mh := Node3D.new()
	mh.add_child(muffs)
	muffs.position = Vector3(0, -0.1, 0)
	mh.rotation_degrees = Vector3(0, 12, 0)
	await _shoot(mh, "earmuffs", 0.78)
	quit()


func _shoot(model: Node3D, file_name: String, frame: float) -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(512, 512)
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.own_world_3d = true
	root.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.55, 0.5, 0.6)
	vp.add_child(env)
	var key := DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.88, 0.72)
	key.light_energy = 1.4
	key.rotation_degrees = Vector3(-40, -35, 0)
	vp.add_child(key)
	vp.add_child(model)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = frame
	cam.position = Vector3(0.9, 0.55, 1.2)
	vp.add_child(cam)
	cam.look_at(Vector3.ZERO)
	cam.current = true
	for i in 6:
		await process_frame
	vp.get_texture().get_image().save_png(out.path_join(file_name + ".png"))
	print("saved ", file_name)
	vp.queue_free()
