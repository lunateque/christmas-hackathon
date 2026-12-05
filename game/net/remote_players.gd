class_name RemotePlayers
extends Node3D
## The other players in an online game: a blocky wooden nutcracker with the name above it, the tool or bucket
## in its hands, and its sled and machines. Driven by the state each player sends (Main.state_for_net()):
##   p: position, y: body yaw, i: item in hand ("shovel", "scraper", "bucket", ""), b: bucket look,
##   d: id of the machine it drives ("" walking), m: {machine id: [position, yaw]}, s: sled position or null,
##   z: dazed by a firework (stars spin over the head and the body sways).
## Positions are smoothed towards the latest state.

const SMOOTH := 12.0
const C_WOOD := Color("6f4528")

var names := {}       # id -> name
var _time := 0.0
var _avatars := {}    # id -> {root, body, hand, item, label, target, yaw, sled, machines, data}


func apply(id: int, data: Dictionary) -> void:
	var a: Dictionary = _avatars.get(id, {})
	if a.is_empty():
		a = _make(id)
		_avatars[id] = a
		a["root"].global_position = data.get("p", Vector3.ZERO)
	a["target"] = data.get("p", a["target"])
	a["yaw"] = float(data.get("y", a["yaw"]))
	var driving := str(data.get("d", ""))
	(a["body"] as Node3D).visible = driving == ""
	var item := str(data.get("i", "")) + "|" + str(data.get("b", ""))
	if item != a["item"]:
		a["item"] = item
		_hold(a, str(data.get("i", "")), str(data.get("b", "")))
	a["dazed"] = bool(data.get("z", false))
	_sync_sled(a, data.get("s"))
	_sync_machines(a, data.get("m", {}))


func remove(id: int) -> void:
	var a: Dictionary = _avatars.get(id, {})
	if a.is_empty():
		return
	(a["root"] as Node).queue_free()
	if a["sled"] != null:
		(a["sled"] as Node).queue_free()
	for m in a["machines"].values():
		(m["node"] as Node).queue_free()
	_avatars.erase(id)


func count() -> int:
	return _avatars.size()


func ids() -> Array:
	return _avatars.keys()


func position_of(id: int) -> Vector3:
	return (_avatars[id]["root"] as Node3D).global_position if _avatars.has(id) else Vector3.INF


func _process(delta: float) -> void:
	var k := 1.0 - exp(-SMOOTH * delta)
	_time += delta
	for a in _avatars.values():
		var root := a["root"] as Node3D
		root.global_position = root.global_position.lerp(a["target"], k)
		root.rotation.y = lerp_angle(root.rotation.y, a["yaw"], k)
		var stars := a["stars"] as Node3D
		var body := a["body"] as Node3D
		stars.visible = a["dazed"] and body.visible
		if stars.visible:
			stars.rotation.y += delta * 5.0
			body.rotation.z = sin(_time * 7.0) * 0.18
			body.rotation.x = sin(_time * 4.3) * 0.08
		else:
			body.rotation.z = lerpf(body.rotation.z, 0.0, k)
			body.rotation.x = lerpf(body.rotation.x, 0.0, k)
		if a["sled"] != null:
			var s := a["sled"] as Node3D
			s.global_position = s.global_position.lerp(a["sled_target"], k)
			var d: Vector3 = a["target"] - s.global_position
			if Vector2(d.x, d.z).length() > 0.2:
				s.rotation.y = lerp_angle(s.rotation.y, atan2(d.x, d.z), k)
		for m in a["machines"].values():
			var n := m["node"] as Node3D
			n.global_position = n.global_position.lerp(m["pos"], k)
			n.rotation.y = lerp_angle(n.rotation.y, m["yaw"], k)


# ------------------------------------------------------------------ building
func _make(id: int) -> Dictionary:
	var root := Node3D.new()
	root.name = "Remote%d" % id
	add_child(root)
	var body := Node3D.new()
	root.add_child(body)
	body.add_child(NutcrackerToy.build())
	var hand := Node3D.new()
	hand.position = Vector3(0.32, 0.82, -0.18)
	body.add_child(hand)
	var label := Label3D.new()
	var pname: String = names.get(id, "Nutcracker")
	label.text = tr(pname) if pname == "Nutcracker" else pname
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = false
	label.fixed_size = false
	label.pixel_size = 0.006
	label.font = UiStyle.display()
	label.font_size = 40
	label.outline_size = 8
	label.modulate = Color("f3e7d3")
	label.outline_modulate = Color(0.06, 0.04, 0.08)
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	label.position = Vector3(0, 2.2, 0)
	root.add_child(label)
	# Dazed by a firework: brass stars circling over the shako.
	var stars := Node3D.new()
	stars.position = Vector3(0, 1.72, 0)
	stars.visible = false
	root.add_child(stars)
	var star_mesh := _star_mesh()
	for i in 4:
		var s := MeshInstance3D.new()
		s.mesh = star_mesh
		var ang := TAU * float(i) / 4.0
		s.position = Vector3(cos(ang) * 0.42, 0.06 * float(i % 2), sin(ang) * 0.42)
		stars.add_child(s)
	return {"root": root, "body": body, "hand": hand, "item": "", "label": label, "target": Vector3.ZERO,
		"yaw": 0.0, "sled": null, "sled_target": Vector3.ZERO, "machines": {}, "stars": stars, "dazed": false}


func _hold(a: Dictionary, item: String, look: String) -> void:
	var hand := a["hand"] as Node3D
	for c in hand.get_children():
		c.queue_free()
	var n: Node3D = null
	match item:
		"shovel", "scraper":
			var path := "res://assets/models/%s.glb" % item
			if ResourceLoader.exists(path):
				n = (load(path) as PackedScene).instantiate() as Node3D
				n.rotation_degrees = Vector3(-35, 0, 0)
				n.position = Vector3(0, 0.1, -0.1)
		"bucket":
			n = Art.bucket(look)
			n.scale = Vector3.ONE * 0.8
	if n != null:
		hand.add_child(n)


func _sync_sled(a: Dictionary, pos) -> void:
	if pos == null:
		if a["sled"] != null:
			(a["sled"] as Node).queue_free()
			a["sled"] = null
		return
	if a["sled"] == null:
		var s := Art.sled()
		add_child(s)
		s.global_position = pos
		a["sled"] = s
	a["sled_target"] = pos


func _sync_machines(a: Dictionary, ms: Dictionary) -> void:
	var have: Dictionary = a["machines"]
	for id in have.keys():
		if not ms.has(id):
			(have[id]["node"] as Node).queue_free()
			have.erase(id)
	for id in ms:
		if not Catalog.is_machine(str(id)):
			continue
		var v: Array = ms[id]
		if not have.has(id):
			var n := Art.machine(str(id))
			add_child(n)
			n.global_position = v[0]
			n.rotation.y = float(v[1])
			have[id] = {"node": n}
		have[id]["pos"] = v[0]
		have[id]["yaw"] = float(v[1])


## A flat four-pointed brass star that always faces the camera (the dazed stars).
static func _star_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var pts: Array[Vector3] = []
	for k in 8:
		var a := TAU * float(k) / 8.0 + PI * 0.5
		var r := 0.13 if k % 2 == 0 else 0.045
		pts.append(Vector3(cos(a) * r, sin(a) * r, 0.0))
	for k in 8:
		verts.append(Vector3.ZERO)
		verts.append(pts[(k + 1) % 8])
		verts.append(pts[k])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color("f2c14e")
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED   # always face the camera
	mesh.surface_set_material(0, m)
	return mesh
