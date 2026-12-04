class_name Art
extends RefCounted
## Loads the art agent's scenes by path, falling back to greybox stand-ins until they are delivered.

const TOWN := "res://scenes/art/town.tscn"
const WORKSHOP := "res://scenes/art/workshop.tscn"
const HANDS_BUCKET := "res://scenes/art/hands_bucket.tscn"
const BUCKET := "res://scenes/art/bucket.tscn"
const SLED := "res://scenes/art/sled.tscn"

const SNOW_SOLID := "res://shaders/snow_solid.gdshader"
## Nodes that show loose snow (bucket and hopper fills) get the shared snow material.
const SNOW_FILL_NAMES := ["SnowFill", "Hopper"]

static var _snow_mat: ShaderMaterial

const TownGreybox := preload("res://game/greybox/town_greybox.gd")
const PropsGreybox := preload("res://game/greybox/props_greybox.gd")


static func has(path: String) -> bool:
	return ResourceLoader.exists(path)


static func instance(path: String, fallback: Callable) -> Node3D:
	if has(path):
		var packed := load(path) as PackedScene
		if packed != null:
			var node := packed.instantiate() as Node3D
			if node != null:
				_apply_snow_fill(node)
				return node
	var made: Node3D = fallback.call()
	_apply_snow_fill(made)
	return made


## The shared material for loose snow, matching the ground snow.
static func snow_material() -> ShaderMaterial:
	if _snow_mat == null:
		_snow_mat = ShaderMaterial.new()
		_snow_mat.shader = load(SNOW_SOLID)
	return _snow_mat


static func _apply_snow_fill(root: Node) -> void:
	for nm in SNOW_FILL_NAMES:
		var n := root.find_child(nm, true, false)
		if n == null:
			continue
		var meshes: Array = [n] if n is MeshInstance3D else []
		meshes.append_array(n.find_children("*", "MeshInstance3D", true, false))
		for mi in meshes:
			(mi as MeshInstance3D).material_override = snow_material()


static func town() -> Node3D:
	return instance(TOWN, TownGreybox.build_town)


static func workshop() -> Node3D:
	return instance(WORKSHOP, TownGreybox.build_workshop)


static func hands(tool_id: String, bucket_look := "") -> Node3D:
	if tool_id == "bucket":
		return instance(HANDS_BUCKET.replace(".tscn", bucket_look + ".tscn"), PropsGreybox.hands_bucket)
	return instance(Catalog.TOOLS[tool_id]["scene"], PropsGreybox.hands.bind(tool_id))


static func bucket(look := "") -> Node3D:
	return instance(BUCKET.replace(".tscn", look + ".tscn"), PropsGreybox.bucket)


static func sled() -> Node3D:
	return instance(SLED, PropsGreybox.sled)


static func machine(id: String) -> Node3D:
	return instance(Catalog.MACHINES[id]["scene"], PropsGreybox.machine.bind(id))


## Finds a descendant by exact name (art scenes may nest their markers).
static func find(root: Node, node_name: String) -> Node:
	if root == null:
		return null
	if root.name == node_name:
		return root
	return root.find_child(node_name, true, false)


## Bounding box of all visible meshes under `root`, in global space.
static func global_aabb(root: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		var b: AABB = m.global_transform * m.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


static func set_layers(root: Node, layers: int) -> void:
	for vi in root.find_children("*", "VisualInstance3D", true, false):
		(vi as VisualInstance3D).layers = layers
		if vi is GeometryInstance3D:
			(vi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if root is VisualInstance3D:
		(root as VisualInstance3D).layers = layers
