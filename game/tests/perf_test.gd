extends SceneTree
## Frame time probe in a window and in real time (no --fixed-fps), see perf_probe.gd:
##   godot --resolution 1280x720 -s res://game/tests/perf_test.gd [-- --vsync-off --micro --no-shadow ...]
## The web build runs the same probe: index.html with "args": ["res://scenes/main.tscn", "--", "--bench"].


func _initialize() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var probe: Node = load("res://game/tests/perf_probe.gd").new()
	probe.main = main
	root.add_child(probe)
