class_name World
extends Node3D
## The town and the walk-in workshop, with quick access to the contract markers and receiver parts.

var town: Node3D
var workshop: Node3D
var interior_box := AABB()


func build() -> void:
	town = Art.town()
	town.name = "Town"
	add_child(town)
	workshop = Art.workshop()
	workshop.name = "Workshop"
	add_child(workshop)
	workshop.global_transform = marker("WorkshopInteriorOrigin")
	interior_box = Art.global_aabb(workshop).grow(-0.05)


func marker(node_name: String) -> Transform3D:
	var n := node(node_name) as Node3D
	if n == null:
		push_warning("World: marker %s is missing" % node_name)
		return Transform3D.IDENTITY
	return n.global_transform


func node(node_name: String) -> Node:
	var n := Art.find(town, node_name)
	if n == null:
		n = Art.find(workshop, node_name)
	return n


func snow_area() -> Dictionary:
	var a := Art.find(town, "SnowArea") as Area3D
	if a == null:
		return {"center": Vector3.ZERO, "size": Vector2(30, 30)}
	for c in a.get_children():
		if c is CollisionShape3D and c.shape is BoxShape3D:
			var cs := c as CollisionShape3D
			var size: Vector3 = (cs.shape as BoxShape3D).size * cs.global_basis.get_scale()
			return {"center": cs.global_position, "size": Vector2(size.x, size.z)}
	return {"center": a.global_position, "size": Vector2(30, 30)}


func is_inside(p: Vector3) -> bool:
	return interior_box.has_point(p + Vector3.UP * 0.5)
