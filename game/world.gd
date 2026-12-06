class_name World
extends Node3D
## The town and the walk-in workshop, with quick access to the art markers and receiver parts.

var town: Node3D
var workshop: Node3D
var karaganda: Karaganda
var snow_melter: SnowMelter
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
	karaganda = Karaganda.new()
	karaganda.name = "Karaganda"
	add_child(karaganda)
	karaganda.build()
	snow_melter = SnowMelter.new()
	snow_melter.name = "SnowMelter"
	add_child(snow_melter)
	snow_melter.build(marker("IntakeHatch"))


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


## Spots the snow keeps clear: spawn, doors, hatch and the machine parking row. Server and clients use the same
## list, so their snow starts identical.
func snow_keep_clear() -> Array:
	var out := []
	for m in ["PlayerSpawn", "WorkshopDoor", "IntakeHatch", "MachineParking"]:
		out.append(marker(m).origin)
	for i in Catalog.MACHINES.size():
		out.append(parking_spot(i).origin)
	return out


## Solo parking: machines side by side along the parking marker's X axis.
func parking_spot(index: int) -> Transform3D:
	var t := marker("MachineParking")
	t.origin += t.basis.x * 4.0 * float(index)
	return t


## Online parking: every player gets two spots of its own (slot * 2 + machine index) from a grid that starts at
## the parking marker and runs into the square, skipping spots blocked by buildings or props. The grid depends only
## on the town, so every player computes the same list.
var _online_spots: Array = []


func online_parking(slot: int, index: int) -> Transform3D:
	if _online_spots.is_empty():
		_online_spots = _find_free_spots(32)
	var k := slot * 2 + index
	return _online_spots[k] if k < _online_spots.size() else parking_spot(index)


func _find_free_spots(want: int) -> Array:
	var out := []
	var base := marker("MachineParking")
	var area := snow_area()
	var rect := Rect2(Vector2(area["center"].x, area["center"].z) - area["size"] * 0.5, area["size"]).grow(-2.0)
	var avoid := [marker("PlayerSpawn").origin, marker("WorkshopDoor").origin, marker("IntakeHatch").origin]
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.6, 1.6, 3.6)
	q.shape = box
	q.collision_mask = 1
	for r in 12:
		for c in 7:
			var t := base
			t.origin += base.basis.x * (4.2 * float(c) - 8.4) + base.basis.z * 5.0 * float(r)
			if not rect.has_point(Vector2(t.origin.x, t.origin.z)):
				continue
			var near := false
			for a in avoid:
				if Vector2(a.x - t.origin.x, a.z - t.origin.z).length() < 4.0:
					near = true
			if near:
				continue
			q.transform = Transform3D(t.basis, t.origin + Vector3.UP * 1.0)
			if not space.intersect_shape(q, 1).is_empty():
				continue
			out.append(t)
			if out.size() >= want:
				return out
	return out


## Builds the diggable snow over the town (needs the town collision in the physics space).
func make_snow() -> SnowField:
	var snow := SnowField.new()
	snow.name = "Snow"
	add_child(snow)
	var area := snow_area()
	snow.setup(area["center"], area["size"], snow_keep_clear(), [interior_box], get_world_3d().direct_space_state)
	return snow


func is_inside(p: Vector3) -> bool:
	return interior_box.has_point(p + Vector3.UP * 0.5)
