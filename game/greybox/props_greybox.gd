extends RefCounted
## Stand-ins for the art viewmodels, bucket, sled and machines (same node names as the contract).

const G := preload("res://game/greybox/greybox.gd")

const RED := Color(0.7, 0.08, 0.12)
const GOLD := Color(0.85, 0.65, 0.25)
const WOOD := Color(0.78, 0.6, 0.4)
const DARK_WOOD := Color(0.42, 0.26, 0.15)
const STEEL := Color(0.62, 0.64, 0.7)
const SNOW := Color(0.88, 0.9, 1.0)


static func segment(parent: Node3D, a: Vector3, b: Vector3, thick: float, color: Color) -> MeshInstance3D:
	var mi := G.box(parent, Vector3(thick, thick, a.distance_to(b)), (a + b) * 0.5, color, false)
	var up := Vector3.UP if absf((b - a).normalized().y) < 0.95 else Vector3.RIGHT
	mi.basis = Basis.looking_at(b - a, up)
	return mi


static func _arm(root: Node3D, shoulder: Vector3, hand: Vector3) -> void:
	var dir := (hand - shoulder).normalized()
	segment(root, shoulder, hand - dir * 0.1, 0.13, RED)
	segment(root, hand - dir * 0.13, hand - dir * 0.07, 0.15, GOLD)
	G.box(root, Vector3(0.1, 0.1, 0.1), hand, WOOD, false)


static func hands(tool_id: String) -> Node3D:
	var root := Node3D.new()
	root.name = "Hands_" + tool_id
	var grip_r := Vector3(0.28, -0.3, -0.55)
	var grip_l := Vector3(0.05, -0.4, -0.78)
	_arm(root, Vector3(0.45, -0.6, -0.05), grip_r)
	_arm(root, Vector3(-0.35, -0.7, -0.1), grip_l)
	var blade_pos := Vector3(-0.08, -0.52, -1.15)
	segment(root, grip_r + Vector3(0.05, 0.03, 0.06), blade_pos, 0.04, DARK_WOOD)
	if tool_id == "scraper":
		var blade := G.box(root, Vector3(0.7, 0.32, 0.04), blade_pos + Vector3(0, -0.02, -0.05), STEEL, false)
		blade.rotation_degrees.x = -30
	else:
		var blade := G.box(root, Vector3(0.3, 0.03, 0.34), blade_pos + Vector3(0, -0.02, -0.12), STEEL, false)
		blade.rotation_degrees.x = 12
	return root


static func hands_bucket() -> Node3D:
	var root := Node3D.new()
	root.name = "Hands_bucket"
	var c := Vector3(0, -0.5, -0.72)
	_arm(root, Vector3(0.45, -0.75, -0.1), c + Vector3(0.24, 0.08, 0))
	_arm(root, Vector3(-0.45, -0.75, -0.1), c + Vector3(-0.24, 0.08, 0))
	root.add_child(bucket())
	root.get_child(root.get_child_count() - 1).position = c + Vector3(0, -0.15, 0)
	return root


static func bucket() -> Node3D:
	var root := Node3D.new()
	root.name = "Bucket"
	G.cylinder(root, 0.22, 0.32, Vector3(0, 0.16, 0), DARK_WOOD, false)
	G.cylinder(root, 0.225, 0.03, Vector3(0, 0.28, 0), GOLD, false)
	var fill := Node3D.new()
	fill.name = "SnowFill"
	fill.position = Vector3(0, 0.02, 0)
	G.cylinder(fill, 0.2, 0.3, Vector3(0, 0.15, 0), SNOW, false)
	G.cylinder(fill, 0.15, 0.08, Vector3(0, 0.33, 0), SNOW, false)
	root.add_child(fill)
	return root


static func sled() -> Node3D:
	var root := Node3D.new()
	root.name = "SledGreybox"
	G.box(root, Vector3(0.9, 0.1, 1.6), Vector3(0, 0.35, 0), DARK_WOOD, false)
	for x in [-0.38, 0.38]:
		G.box(root, Vector3(0.06, 0.06, 1.9), Vector3(x, 0.05, 0.05), GOLD, false)
		G.box(root, Vector3(0.06, 0.3, 0.06), Vector3(x, 0.2, 0.5), DARK_WOOD, false)
		G.box(root, Vector3(0.06, 0.3, 0.06), Vector3(x, 0.2, -0.5), DARK_WOOD, false)
	var hopper := Node3D.new()
	hopper.name = "Hopper"
	hopper.position = Vector3(0, 0.4, 0)
	G.box(hopper, Vector3(0.8, 0.5, 1.4), Vector3(0, 0.25, 0), SNOW, false)
	root.add_child(hopper)
	G.marker(root, "TowPoint", Vector3(0, 0.3, -0.95))
	return root


static func machine(id: String) -> Node3D:
	var big := id == "bulldozer"
	var w := 2.2 if big else 1.5
	var l := 3.0 if big else 2.2
	var body_col := Color(0.85, 0.65, 0.15) if big else Color(0.75, 0.12, 0.12)
	var root := Node3D.new()
	root.name = id.capitalize() + "Greybox"
	G.box(root, Vector3(w, 0.9, l), Vector3(0, 0.85, 0), body_col, false)
	G.box(root, Vector3(w * 0.7, 1.0, l * 0.35), Vector3(0, 1.8, l * 0.15), body_col.darkened(0.3), false)
	var blade := G.box(root, Vector3(Catalog.MACHINES[id]["blade"], 0.7, 0.12), Vector3(0, 0.4, -l * 0.5 - 0.45), STEEL, false)
	blade.name = "Blade"
	for z in [-l * 0.33, l * 0.33]:
		for x in [-w * 0.5, w * 0.5]:
			var pivot := Node3D.new()
			pivot.name = "Wheel" + str(root.get_child_count())
			pivot.position = Vector3(x, 0.45, z)
			root.add_child(pivot)
			var wheel := G.cylinder(pivot, 0.42 if not big else 0.5, 0.3, Vector3.ZERO, Color(0.15, 0.13, 0.13), false)
			wheel.rotation_degrees.z = 90
			G.box(pivot, Vector3(0.32, 0.12, 0.5), Vector3.ZERO, Color(0.3, 0.28, 0.26), false)
	if big:
		G.cylinder(root, 0.15, 1.2, Vector3(w * 0.3, 2.2, -l * 0.25), Color(0.2, 0.2, 0.2), false)
	var hopper := Node3D.new()
	hopper.name = "Hopper"
	hopper.position = Vector3(0, 1.3, l * 0.38)
	G.box(hopper, Vector3(w * 0.8, 0.6, l * 0.22), Vector3(0, 0.3, 0), SNOW, false)
	root.add_child(hopper)
	G.marker(root, "Seat", Vector3(0, 2.3 if big else 2.0, l * 0.1))
	return root
