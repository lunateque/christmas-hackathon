# Headless check: every art scene loads, instantiates and has the contract nodes.
#   godot.sh 120 --headless --path ~/christmas-hackathon --script res://tools/check_scenes.gd
extends SceneTree

const REQ := {
	"town.tscn": {"PlayerSpawn": "Marker3D", "WorkshopDoor": "Marker3D", "WorkshopInteriorOrigin": "Marker3D",
		"IntakeHatch": "Marker3D", "MachineParking": "Marker3D", "SnowArea": "Area3D", "WorldEnvironment": "WorldEnvironment"},
	"workshop.tscn": {"WorkshopSpawn": "Marker3D", "ExitDoor": "Marker3D", "ConveyorStart": "Marker3D", "ConveyorEnd": "Marker3D",
		"ShopCounter": "Marker3D", "ShopCamera": "Marker3D", "ConveyorBelt": "MeshInstance3D", "FurnaceLight": "OmniLight3D",
		"Drosselmeyer": "Node3D", "Chalkboard": "Node3D", "Chalkboard/RateLabel": "Label3D"},
	"hands_shovel.tscn": {}, "hands_scraper.tscn": {}, "hands_empty.tscn": {},
	"hands_bucket.tscn": {"SnowFill": "MeshInstance3D"},
	"bucket.tscn": {"SnowFill": "MeshInstance3D"},
	"snowplow.tscn": {"Seat": "Marker3D", "Hopper": "MeshInstance3D", "TrackL": "Node3D", "TrackR": "Node3D", "Blade": "Node3D"},
	"bulldozer.tscn": {"Seat": "Marker3D", "Hopper": "MeshInstance3D", "TrackL": "Node3D", "TrackR": "Node3D", "Blade": "Node3D"},
	"sled.tscn": {"Hopper": "MeshInstance3D", "TowPoint": "Marker3D"},
}

func _init() -> void:
	var bad := 0
	for f in REQ:
		var ps: PackedScene = load("res://scenes/art/" + f)
		if ps == null:
			print("FAIL load ", f); bad += 1; continue
		var n := ps.instantiate()
		if n == null:
			print("FAIL instantiate ", f); bad += 1; continue
		for p in REQ[f]:
			var c := n.get_node_or_null(p)
			if c == null or not c.is_class(REQ[f][p]):
				print("FAIL ", f, " missing ", p, " (", REQ[f][p], ")"); bad += 1
		if f == "workshop.tscn":
			var belt: MeshInstance3D = n.get_node("ConveyorBelt")
			var m = belt.material_override
			if not (m is ShaderMaterial and m.get_shader_parameter("scroll_speed") != null):
				print("FAIL belt scroll_speed"); bad += 1
		print("OK ", f, " children=", n.get_child_count())
		n.free()
	for ic in ["shovel", "scraper", "snowplow", "bulldozer", "sled", "bucket_1", "bucket_2", "acorn"]:
		print("icon ", ic, ": ", "present" if ResourceLoader.exists("res://assets/ui/icons/%s.png" % ic) else "MISSING")
	print("CHECK DONE, failures: ", bad)
	quit(1 if bad else 0)
