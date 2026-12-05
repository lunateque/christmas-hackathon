class_name NpcFigures
extends RefCounted
## The townsfolk models: Tripo characters with a Mixamo skeleton (assets/models/<name>.glb). They have no
## animations of their own: game/npcs.gd poses their bones in code. The Mouse King is the thief model made bigger,
## with a crown built from blocks, and keeps the thief's idle animation.
## build(kind) returns {"root": Node3D (faces -Z, origin at the feet), "skel": Skeleton3D or null, "parts": {}}.

const MODELS := {
	"clara": ["res://assets/models/clara.glb", 1.3],
	"fairy": ["res://assets/models/sugar_plum_fairy.glb", 1.55],
	"soldier": ["res://assets/models/toy_soldier.glb", 1.6],
	"mouse_king": ["res://assets/models/mouse_thief.glb", 1.5],
}

const BRASS := Color("dca93a")
const RED := Color("b02a31")

static var _mat: StandardMaterial3D


static func build(kind: String) -> Dictionary:
	var root := Node3D.new()
	root.name = kind.to_pascal_case()
	var f := {"root": root, "skel": null, "parts": {}}
	var info: Array = MODELS.get(kind, [])
	if info.is_empty() or not ResourceLoader.exists(info[0]):
		_mesh(root, [[Vector3(0.45, 1.4, 0.35), Vector3(0, 0.7, 0), Color("c8c4cc")]])   # stand-in
		return f
	var model: Node3D = (load(info[0]) as PackedScene).instantiate()
	var holder := Node3D.new()
	holder.name = "Model"
	root.add_child(holder)
	holder.add_child(model)
	# Tripo characters face +X with the T-pose arms along Z: turn them to face -Z, feet centred on the origin
	model.rotation.y = PI * 0.5
	var aabb := _aabb(model)
	var s: float = float(info[1]) / maxf(aabb.size.y, 0.01)
	model.scale = Vector3.ONE * s
	var c := aabb.get_center()
	model.position = Vector3(-c.x * s, -aabb.position.y * s, -c.z * s)
	f["parts"]["body"] = holder
	for sk in model.find_children("*", "Skeleton3D", true, false):
		f["skel"] = sk
		break
	var anim := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if anim != null:
		f["parts"]["anim"] = anim
	if kind == "fairy" and f["skel"] != null:
		_split_wings(f["skel"], model)
	return f


## The fairy's wings are part of her one skinned mesh, glued to the spine. Two new bones (mixamorig_WingL/R,
## children of Spine2) take over the vertices behind her back, so the wings can flap.
## Skeleton space of a Tripo character: faces +X, left is -Z, up +Y; the mesh is about 1 unit tall.
static func _split_wings(skel: Skeleton3D, model: Node3D) -> void:
	var spine := skel.find_bone("mixamorig_Spine2")
	if spine < 0:
		return
	var g_spine := skel.get_bone_global_rest(spine)
	var mi: MeshInstance3D = null
	for m in model.find_children("*", "MeshInstance3D", true, false):
		if (m as MeshInstance3D).skin != null:
			mi = m
			break
	if mi == null or mi.mesh == null or mi.mesh.get_surface_count() != 1:
		return
	var skin: Skin = mi.skin.duplicate()
	var spine_bind := -1
	for b in skin.get_bind_count():
		if skin.get_bind_name(b) == "mixamorig_Spine2" or skin.get_bind_bone(b) == spine:
			spine_bind = b
	if spine_bind < 0:
		return
	var back := g_spine.origin.x - 0.07         # the wings grow from just behind the shoulder blades
	var binds := {}
	for side in [-1.0, 1.0]:
		var bone_name := "mixamorig_Wing" + ("L" if side < 0.0 else "R")
		var g := Transform3D(Basis.IDENTITY, Vector3(back, g_spine.origin.y + 0.04, g_spine.origin.z + 0.03 * side))
		var local := g_spine.affine_inverse() * g
		var i := skel.get_bone_count()
		skel.add_bone(bone_name)
		skel.set_bone_parent(i, spine)
		skel.set_bone_rest(i, local)
		skel.set_bone_pose(i, local)
		binds[side] = skin.get_bind_count()
		skin.add_named_bind(bone_name, local.affine_inverse() * skin.get_bind_pose(spine_bind))
	var src: ArrayMesh = mi.mesh
	var arrays := src.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / maxi(verts.size(), 1)
	var moved := 0
	for v in verts.size():
		var p := verts[v]
		var head_zone := p.y > g_spine.origin.y + 0.08 and absf(p.z) < 0.12   # the bun and the hair behind the head
		if p.x > back or p.y < g_spine.origin.y - 0.06 or p.y > g_spine.origin.y + 0.3 or head_zone:
			continue
		var side := -1.0 if p.z < g_spine.origin.z else 1.0
		for k in per:
			bones[v * per + k] = binds[side] if k == 0 else 0
			weights[v * per + k] = 1.0 if k == 0 else 0.0
		moved += 1
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, src.surface_get_material(0))
	mi.mesh = mesh
	mi.skin = skin
	print_verbose("NpcFigures: %d wing vertices on their own bones" % moved)


## A crown for the Mouse King. The crown rides the head bone; called once the skeleton has posed.
static func dress_mouse_king(f: Dictionary) -> void:
	var skel: Skeleton3D = f.get("skel")
	var root: Node3D = f["root"]
	if skel == null or skel.find_bone("mixamorig_Head") < 0:
		return
	var att := BoneAttachment3D.new()
	att.bone_name = "mixamorig_Head"
	skel.add_child(att)
	var crown := Node3D.new()
	crown.name = "Crown"
	att.add_child(crown)
	var boxes := [[Vector3(0.26, 0.07, 0.26), Vector3.ZERO, BRASS]]
	for i in 8:
		var a := TAU * float(i) / 8.0
		boxes.append([Vector3(0.05, 0.1, 0.05), Vector3(cos(a) * 0.12, 0.08, sin(a) * 0.12), BRASS])
	boxes.append([Vector3(0.05, 0.05, 0.02), Vector3(0, 0.0, -0.135), RED])
	_mesh(crown, boxes)
	# level on top of the hat: undo the bone's own rotation and the model's scale
	crown.global_transform = Transform3D(root.global_basis, Vector3(att.global_position.x, root.global_position.y + 1.48, att.global_position.z))


# ------------------------------------------------------------------ helpers
static func _mesh(parent: Node3D, boxes: Array) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in boxes:
		_add_box(st, b[0], b[1], b[2])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _material()
	parent.add_child(mi)


static func _add_box(st: SurfaceTool, size: Vector3, pos: Vector3, color: Color) -> void:
	var h := size * 0.5
	for axis in 3:
		for sgn in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = sgn
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = h[(axis + 1) % 3]
			var v := Vector3.ZERO
			v[(axis + 2) % 3] = h[(axis + 2) % 3]
			var c := n * h[axis]
			var q := [c - u - v, c + u - v, c + u + v, c - u + v]
			var shade := 1.0 if axis == 1 and sgn > 0.0 else (0.93 if axis != 1 else 0.8)
			st.set_color(Color(color.r * shade, color.g * shade, color.b * shade))
			st.set_normal(n)
			for k in [0, 1, 2, 0, 2, 3]:
				st.add_vertex(pos + (q[k] as Vector3))


static func _material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.roughness = 0.9
		_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _mat


## The meshes' box in the parent's space of `n` (its rotation included; scale is still 1 when this runs).
static func _aabb(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		var b := _rel_xform(m, n) * m.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return n.transform * out if not first else out


static func _rel_xform(node: Node3D, top: Node) -> Transform3D:
	var t := node.transform
	var p := node.get_parent()
	while p != null and p != top:
		if p is Node3D:
			t = (p as Node3D).transform * t
		p = p.get_parent()
	return t
