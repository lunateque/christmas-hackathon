extends RefCounted
## Stand-in for scenes/art/town.tscn and scenes/art/workshop.tscn with the same markers and node names.

const G := preload("res://game/greybox/greybox.gd")

const COBBLE := Color(0.26, 0.22, 0.28)
const GINGER := Color(0.55, 0.3, 0.16)
const ROOF := Color(0.42, 0.12, 0.16)
const WOOD := Color(0.42, 0.26, 0.15)
const CREAM := Color(0.92, 0.86, 0.72)
const WS := Vector3(0, 0, -17)   # workshop interior origin


static func build_town() -> Node3D:
	var root := Node3D.new()
	root.name = "TownGreybox"
	G.box(root, Vector3(90, 1, 90), Vector3(0, -0.5, 0), COBBLE)

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.05, 0.05, 0.13)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.42, 0.42, 0.7)
	e.ambient_light_energy = 0.55
	env.environment = e
	root.add_child(env)
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.62, 0.68, 1.0)
	moon.light_energy = 0.45
	moon.shadow_enabled = true
	moon.rotation_degrees = Vector3(-50, 30, 0)
	root.add_child(moon)

	_workshop_shell(root)
	for h in [Vector3(-15, 0, -5), Vector3(15, 0, 3), Vector3(-15, 0, 13), Vector3(11, 0, 19), Vector3(-6, 0, 24)]:
		_house(root, h)
	# Christmas tree and lamp posts.
	G.cylinder(root, 0.3, 1.2, Vector3(2, 0.6, 9), WOOD)
	var cone := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0
	cm.bottom_radius = 2.0
	cm.height = 5.0
	cm.radial_segments = 7
	cone.mesh = cm
	cone.material_override = G.mat(Color(0.1, 0.32, 0.2))
	cone.position = Vector3(2, 3.6, 9)
	root.add_child(cone)
	G.glow(root, Vector3(0.5, 0.5, 0.5), Vector3(2, 6.3, 9), Color(1, 0.8, 0.3), 3.0)
	G.lamp(root, Vector3(2, 4, 9), 1.5, 8)
	for p in [Vector3(-5, 0, -6), Vector3(5, 0, -6), Vector3(-8, 0, 6), Vector3(9, 0, 9), Vector3(-3, 0, 17)]:
		G.cylinder(root, 0.12, 3.2, p + Vector3(0, 1.6, 0), Color(0.85, 0.2, 0.22))
		G.glow(root, Vector3(0.4, 0.5, 0.4), p + Vector3(0, 3.4, 0), Color(1, 0.75, 0.4), 2.5)
		G.lamp(root, p + Vector3(0, 3.2, 0), 1.8, 8)
	# Presents.
	for p in [Vector3(4, 0, 11), Vector3(-1, 0, 10.5)]:
		G.box(root, Vector3(0.8, 0.7, 0.8), p + Vector3(0, 0.35, 0), Color(0.7, 0.1, 0.15))
	# Clock tower far away.
	G.box(root, Vector3(4, 18, 4), Vector3(0, 9, -48), GINGER)
	G.glow(root, Vector3(1.6, 1.6, 0.2), Vector3(0, 15, -45.9), CREAM, 2.0)

	var snow_area := Area3D.new()
	snow_area.name = "SnowArea"
	snow_area.position = Vector3(0, 0, 4)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(40, 4, 36)
	cs.shape = bs
	snow_area.add_child(cs)
	root.add_child(snow_area)

	G.marker(root, "PlayerSpawn", Vector3(0, 0, -7), 180)
	G.marker(root, "WorkshopDoor", Vector3(0, 0, -10.5), 180)
	G.marker(root, "WorkshopInteriorOrigin", WS)
	G.marker(root, "IntakeHatch", Vector3(7.6, 0, -16), 90)
	G.marker(root, "MachineParking", Vector3(12, 0, -9), 180)
	return root


static func _workshop_shell(root: Node3D) -> void:
	var c := WS
	var h := 5.0
	G.box(root, Vector3(12, h, 0.4), c + Vector3(0, h / 2, -5), GINGER)          # back
	G.box(root, Vector3(0.4, h, 10), c + Vector3(-6, h / 2, 0), GINGER)          # left
	G.box(root, Vector3(0.4, h, 10), c + Vector3(6, h / 2, 0), GINGER)           # right
	G.box(root, Vector3(4.9, h, 0.4), c + Vector3(-3.55, h / 2, 5), GINGER)      # front left of door
	G.box(root, Vector3(4.9, h, 0.4), c + Vector3(3.55, h / 2, 5), GINGER)       # front right of door
	G.box(root, Vector3(2.2, h - 2.8, 0.4), c + Vector3(0, 2.8 + (h - 2.8) / 2, 5), GINGER)  # above door
	G.box(root, Vector3(12.4, 0.4, 10.4), c + Vector3(0, h + 0.2, 0), ROOF)      # roof slab
	var ridge := G.box(root, Vector3(12.6, 0.4, 7.4), c + Vector3(0, h + 1.4, -2.4), ROOF)
	ridge.rotation_degrees.x = 25
	var ridge2 := G.box(root, Vector3(12.6, 0.4, 7.4), c + Vector3(0, h + 1.4, 2.4), ROOF)
	ridge2.rotation_degrees.x = -25
	# Intake hatch on the outer right wall.
	G.box(root, Vector3(0.3, 1.2, 1.6), c + Vector3(6.3, 0.9, 1), Color(0.55, 0.45, 0.25), false)


static func _house(root: Node3D, p: Vector3) -> void:
	G.box(root, Vector3(5, 3.6, 4.5), p + Vector3(0, 1.8, 0), GINGER)
	var r1 := G.box(root, Vector3(5.4, 0.35, 3.0), p + Vector3(0, 4.25, -1.05), ROOF, false)
	r1.rotation_degrees.x = 35
	var r2 := G.box(root, Vector3(5.4, 0.35, 3.0), p + Vector3(0, 4.25, 1.05), ROOF, false)
	r2.rotation_degrees.x = -35
	for side in [-1, 1]:
		G.glow(root, Vector3(0.9, 0.9, 0.1), p + Vector3(side * 1.3, 1.9, 2.27), Color(1, 0.7, 0.35), 2.0)


static func build_workshop() -> Node3D:
	var root := Node3D.new()
	root.name = "WorkshopGreybox"
	G.box(root, Vector3(11.6, 0.06, 9.6), Vector3(0, 0.03, 0), WOOD, false)
	G.lamp(root, Vector3(0, 3.6, 0), 1.6, 11)
	G.lamp(root, Vector3(-3.5, 2.4, -2.5), 0.9, 5)

	# Snow Receiver: belt frame, belt and furnace.
	G.box(root, Vector3(4.6, 0.85, 1.3), Vector3(1.2, 0.425, -1.8), Color(0.3, 0.22, 0.18))
	var belt := MeshInstance3D.new()
	belt.name = "ConveyorBelt"
	var bm := BoxMesh.new()
	bm.size = Vector3(4.6, 0.06, 1.0)
	belt.mesh = bm
	belt.position = Vector3(1.2, 0.88, -1.8)
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/greybox_belt.gdshader")
	belt.material_override = sm
	root.add_child(belt)
	G.marker(root, "ConveyorStart", Vector3(-0.6, 0.91, -1.8))
	G.marker(root, "ConveyorEnd", Vector3(3.6, 0.91, -1.8))
	G.box(root, Vector3(1.6, 2.6, 2.0), Vector3(4.4, 1.3, -1.8), Color(0.45, 0.33, 0.2))
	G.glow(root, Vector3(0.1, 0.9, 1.1), Vector3(3.58, 1.15, -1.8), Color(1, 0.55, 0.2), 3.0)
	var furnace := G.lamp(root, Vector3(3.2, 1.3, -1.8), 0.8, 4)
	furnace.name = "FurnaceLight"
	furnace.light_color = Color(1, 0.55, 0.25)

	# Drosselmeyer's counter.
	G.box(root, Vector3(2.6, 1.0, 0.7), Vector3(-3.6, 0.5, -1.8), WOOD)
	var dross := Node3D.new()
	dross.name = "Drosselmeyer"
	dross.position = Vector3(-3.6, 0, -2.7)
	root.add_child(dross)
	G.cylinder(dross, 0.4, 1.5, Vector3(0, 0.75, 0), Color(0.22, 0.18, 0.3))
	G.box(dross, Vector3(0.5, 0.5, 0.5), Vector3(0, 1.75, 0), Color(0.95, 0.8, 0.7), false)
	G.cylinder(dross, 0.28, 0.5, Vector3(0, 2.25, 0), Color(0.1, 0.08, 0.12), false)
	G.marker(root, "ShopCounter", Vector3(-3.6, 0, -0.6))
	var cam := G.marker(root, "ShopCamera", Vector3(-1.6, 1.6, 0.6))
	cam.basis = Basis.looking_at(Vector3(-3.0, 1.4, -2.7) - cam.position)

	var board := G.box(root, Vector3(1.8, 1.1, 0.08), Vector3(-0.6, 2.0, -4.7), Color(0.12, 0.16, 0.14), false)
	board.name = "Chalkboard"
	var label := Label3D.new()
	label.name = "RateLabel"
	label.position = Vector3(0, 0, 0.06)
	label.pixel_size = 0.006
	label.font_size = 40
	label.text = "RATE"
	board.add_child(label)

	for p in [Vector3(-4.6, 0, 3.4), Vector3(4.6, 0, 3.2), Vector3(4.8, 0, 1.6)]:
		G.box(root, Vector3(1, 1, 1), p + Vector3(0, 0.5, 0), WOOD)

	G.marker(root, "WorkshopSpawn", Vector3(0, 0, 3))
	G.marker(root, "ExitDoor", Vector3(0, 0, 5.2))
	return root
