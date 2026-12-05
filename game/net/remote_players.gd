class_name RemotePlayers
extends Node3D
## The other players in an online game: a blocky wooden nutcracker with the name above it, the tool or bucket
## in its hands, and its sled and machines. Driven by the state each player sends (Main.state_for_net()):
##   p: position, y: body yaw, i: item in hand ("shovel", "scraper", "bucket", ""), b: bucket look,
##   d: id of the machine it drives ("" walking), m: {machine id: [position, yaw]}, s: sled position or null.
## Positions are smoothed towards the latest state.

const SMOOTH := 12.0
const C_RED := Color("b02a31")
const C_CREAM := Color("f6e6cf")
const C_INK := Color("17131c")
const C_SKIN := Color("d9ae8e")
const C_BRASS := Color("dca93a")
const C_WOOD := Color("6f4528")

var names := {}       # id -> name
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


func position_of(id: int) -> Vector3:
	return (_avatars[id]["root"] as Node3D).global_position if _avatars.has(id) else Vector3.INF


func _process(delta: float) -> void:
	var k := 1.0 - exp(-SMOOTH * delta)
	for a in _avatars.values():
		var root := a["root"] as Node3D
		root.global_position = root.global_position.lerp(a["target"], k)
		root.rotation.y = lerp_angle(root.rotation.y, a["yaw"], k)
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
	# Wooden nutcracker toy out of blocks: boots, white trousers, red jacket with brass belt, face, tall hat.
	_box(body, Vector3(0.36, 0.16, 0.26), Vector3(0, 0.08, 0.03), C_INK)
	_box(body, Vector3(0.34, 0.62, 0.22), Vector3(0, 0.47, 0), C_CREAM)
	_box(body, Vector3(0.46, 0.52, 0.30), Vector3(0, 1.0, 0), C_RED)
	_box(body, Vector3(0.48, 0.07, 0.32), Vector3(0, 0.8, 0), C_BRASS)
	_box(body, Vector3(0.12, 0.46, 0.14), Vector3(-0.30, 1.0, 0), C_RED)
	_box(body, Vector3(0.12, 0.46, 0.14), Vector3(0.30, 1.0, 0), C_RED)
	_box(body, Vector3(0.30, 0.28, 0.28), Vector3(0, 1.41, 0), C_SKIN)
	_box(body, Vector3(0.22, 0.06, 0.04), Vector3(0, 1.36, -0.15), C_CREAM)     # moustache
	_box(body, Vector3(0.32, 0.36, 0.30), Vector3(0, 1.73, 0), C_INK)           # shako
	_box(body, Vector3(0.34, 0.05, 0.32), Vector3(0, 1.57, 0), C_BRASS)
	var hand := Node3D.new()
	hand.position = Vector3(0.32, 0.82, -0.18)
	body.add_child(hand)
	var label := Label3D.new()
	label.text = names.get(id, "Nutcracker")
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
	return {"root": root, "body": body, "hand": hand, "item": "", "label": label, "target": Vector3.ZERO,
		"yaw": 0.0, "sled": null, "sled_target": Vector3.ZERO, "machines": {}}


func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	parent.add_child(mi)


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
