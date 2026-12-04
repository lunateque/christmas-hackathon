# Count MeshInstance3D nodes and surfaces in the art scenes (draw-call estimate):
#   godot --headless --path . --script res://tools/count_meshes.gd
extends SceneTree

func _init() -> void:
	for f in ["town", "workshop", "hands_shovel", "hands_bucket", "bucket", "snowplow", "bulldozer", "sled"]:
		var n: Node = load("res://scenes/art/%s.tscn" % f).instantiate()
		var meshes := n.find_children("*", "MeshInstance3D", true, false)
		var surf := 0
		for m in meshes:
			if m.mesh:
				surf += m.mesh.get_surface_count()
		print("COUNT %s mesh_nodes=%d surfaces=%d" % [f, meshes.size(), surf])
		n.free()
	quit()
