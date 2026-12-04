extends MultiMeshInstance3D
## Scenery instances (forest, villages, garland bulbs...): the MultiMesh is filled when the node enters the
## tree from the saved transforms, because MultiMesh buffers are not stored by headless scene builds.

@export var mesh: Mesh
@export var xforms := PackedFloat32Array()   # 12 floats per instance: basis x, y, z columns, then origin
@export var colors := PackedColorArray()


func _ready() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.mesh = mesh
	var n := xforms.size() / 12
	mm.instance_count = n
	var x := xforms
	for i in n:
		var o := i * 12
		mm.set_instance_transform(i, Transform3D(Vector3(x[o], x[o + 1], x[o + 2]), Vector3(x[o + 3], x[o + 4], x[o + 5]),
			Vector3(x[o + 6], x[o + 7], x[o + 8]), Vector3(x[o + 9], x[o + 10], x[o + 11])))
		if mm.use_colors:
			mm.set_instance_color(i, colors[i])
	multimesh = mm
