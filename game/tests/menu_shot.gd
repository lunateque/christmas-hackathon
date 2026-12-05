extends SceneTree
## Opens the main menu in a window and saves a screenshot, then quits:
##   godot --path . --resolution 1280x720 -s res://game/tests/menu_shot.gd -- out=/abs/menu.png [screen=coop]

var out := "user://menu.png"
var screen := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
		elif a.begins_with("screen="):
			screen = a.substr(7)
	_run()


func _run() -> void:
	var menu: Node = load("res://scenes/menu.tscn").instantiate()
	root.add_child(menu)
	for i in 20:
		await process_frame
	if screen == "party":
		var net := root.get_node("Net")
		net.online = true
		net.party = {"code": "K7QX", "host": 1, "public": false, "started": false, "max": 16, "players": [
			{"id": 1, "name": "Nutcracker"}, {"id": 2, "name": "Clara"}, {"id": 3, "name": "Fritz"},
			{"id": 4, "name": "Marie"}, {"id": 5, "name": "Drosselmeyer"}]}
	if screen != "" and menu.has_method("show_screen"):
		menu.show_screen(screen)
	for i in 100:
		await process_frame
	RenderingServer.force_draw(false, 0.0)
	await process_frame
	root.get_viewport().get_texture().get_image().save_png(out)
	print("SHOT ", out)
	quit()
