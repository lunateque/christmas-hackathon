class_name Greybox
extends RefCounted
## Tiny helpers for stand-in geometry used until the art scenes are delivered.

static var _mats := {}


static func mat(color: Color, emission := 0.0) -> StandardMaterial3D:
	var key := "%s/%s" % [color.to_html(), emission]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.9
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	_mats[key] = m
	return m


static func box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, solid := true, node_name := "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat(color)
	mi.position = pos
	if node_name != "":
		mi.name = node_name
	parent.add_child(mi)
	if solid:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		cs.shape = shape
		body.add_child(cs)
		mi.add_child(body)
	return mi


static func glow(parent: Node3D, size: Vector3, pos: Vector3, color: Color, energy: float) -> MeshInstance3D:
	var mi := box(parent, size, pos, color, false)
	mi.material_override = mat(color, energy)
	return mi


static func cylinder(parent: Node3D, radius: float, height: float, pos: Vector3, color: Color, solid := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 8
	mi.mesh = cm
	mi.material_override = mat(color)
	mi.position = pos
	parent.add_child(mi)
	if solid:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = radius
		shape.height = height
		cs.shape = shape
		body.add_child(cs)
		mi.add_child(body)
	return mi


static func marker(parent: Node3D, node_name: String, pos: Vector3, yaw_deg := 0.0) -> Marker3D:
	var m := Marker3D.new()
	m.name = node_name
	m.position = pos
	m.rotation_degrees.y = yaw_deg
	parent.add_child(m)
	return m


static func lamp(parent: Node3D, pos: Vector3, energy := 2.0, range_m := 7.0) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = Color(1.0, 0.72, 0.42)
	l.light_energy = energy
	l.omni_range = range_m
	parent.add_child(l)
	return l
