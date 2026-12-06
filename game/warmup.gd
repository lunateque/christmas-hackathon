class_name Warmup
extends Node
## Draws, once and out of sight, everything the session shows for the first time later on: the mouse thieves
## with their loot, the snow bursts, the blizzard layer, the buckets of the belt. A browser (WebGL) compiles a
## shader the first time something with it is drawn, and that froze the game for 50-400 ms at the first dig,
## the avalanche, the thieves, the map. Here it happens at the start, behind the story or the first frames.
##
## A small SubViewport shares the town's world and looks at a spot far under the ground, where the props
## stand for a few frames; the player's camera never sees it. The town map is drawn once too (ui/snow_map.gd).

var SPOT := Vector3(0.0, -80.0, 0.0)
const FRAMES := 4

var main: Node
var _view: SubViewport
var _props: Array[Node] = []
var _left := FRAMES


func setup(main_node: Node) -> void:
	main = main_node
	# under the ground beneath a street lamp: lit by it (the shaders get their lit variant, the one the street
	# uses) and hidden from the player's camera by the ground
	for l in main.world.find_children("*", "OmniLight3D", true, false):
		var o := l as OmniLight3D
		if not main.world.is_inside(o.global_position):
			SPOT = o.global_position + Vector3(0.0, -minf(o.omni_range * 0.5, 3.0) - 1.5, 0.0)
			SPOT.y = minf(SPOT.y, -1.6)
			break
	_view = SubViewport.new()
	_view.name = "WarmupView"
	_view.size = Vector2i(160, 90)
	_view.world_3d = main.world.get_world_3d()
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_view.gui_disable_input = true
	add_child(_view)
	var cam := Camera3D.new()
	cam.current = true
	_view.add_child(cam)
	cam.global_transform = Transform3D(Basis.IDENTITY, SPOT + Vector3(0, 1.0, 4.0))
	# the thief, carrying the bucket and an acorn (skinned mesh, its run animation, the loot)
	var m := MouseThief.new()
	m.name = "WarmupMouse"
	main.world.add_child(m)
	m.global_position = SPOT
	m.loot_snow = 1.0
	m.loot_acorns = 1
	m.carry(load(Art.BUCKET) if ResourceLoader.exists(Art.BUCKET) else null,
		load(MouseThief.ACORN) if ResourceLoader.exists(MouseThief.ACORN) else null)
	m.set_physics_process(false)
	_props.append(m)
	# every bucket the belt can carry
	for look in ["", "_big", "_huge"]:
		var b := Art.bucket(look)
		main.world.add_child(b)
		b.global_position = SPOT + Vector3(-1.2 + _props.size() * 0.8, 0, -0.5)
		_props.append(b)
	# the dig and avalanche bursts, and the blizzard layer (drawn round the camera; strength 0 hides its flakes)
	main.fx.warm(SPOT + Vector3(0.8, 0.3, 0.0))
	# a firework rocket and its burst (sparks, the flash); the burst's light shrunk so it never reaches the street
	var fw: Node = main.get("fireworks")
	if fw:
		var rocket: Node3D = Fireworks.build_rocket()
		main.world.add_child(rocket)
		rocket.global_position = SPOT + Vector3(1.2, 0.5, 0.0)
		_props.append(rocket)
		var before := fw.get_child_count()
		fw._boom_fx(SPOT + Vector3(-0.8, 0.6, 0.0))
		for n in fw.get_child(before).get_children():
			if n is OmniLight3D:
				(n as OmniLight3D).omni_range = 0.5
	if main.shop != null and main.shop.has_method("prewarm"):
		var p: Progress = main.progress
		main.shop.prewarm(Catalog.shop_items(p.stock), p.acorns, p.owned, p.equipped)
	process_mode = Node.PROCESS_MODE_ALWAYS     # the story pauses the tree


func _process(_delta: float) -> void:
	_left -= 1
	if _left > 0:
		return
	for p in _props:
		if is_instance_valid(p):
			p.queue_free()
	main.fx.warm_done()
	queue_free()
