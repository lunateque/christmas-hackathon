class_name NutcrackerToy
extends RefCounted
## The wooden nutcracker toy built from blocks (there is no model file for him yet). Online players see each other
## standing; the main menu has him sitting in a snowdrift, leaning back, like in the concept art.
## Faces -Z, origin at the feet (standing) or at the seat (sitting), about 1.9 m tall standing.

const RED := Color("b02a31")
const CREAM := Color("f6e6cf")
const INK := Color("17131c")
const SKIN := Color("d9ae8e")
const BRASS := Color("dca93a")
const WOOD := Color("6b3b2a")

const HIP_Y := 0.74


## seated: legs stretched forward along the ground (one knee up), body leaning back on the drift.
static func build(seated := false) -> Node3D:
	var root := Node3D.new()
	root.name = "Nutcracker"
	var hip_y := 0.12 if seated else HIP_Y
	for side in [-1.0, 1.0]:
		var leg := Node3D.new()
		leg.name = "LegL" if side < 0.0 else "LegR"
		leg.position = Vector3(0.09 * side, hip_y, 0.0)
		if seated:
			# Right leg straight along the ground, left knee drawn up a little.
			leg.rotation_degrees = Vector3(88.0 if side > 0.0 else 45.0, 0.0, -6.0 * side)
		root.add_child(leg)
		_box(leg, Vector3(0.15, 0.56, 0.2), Vector3(0, -0.28, 0), CREAM)       # trouser leg
		_box(leg, Vector3(0.17, 0.2, 0.26), Vector3(0, -0.64, -0.03), INK)      # boot
		_box(leg, Vector3(0.175, 0.04, 0.265), Vector3(0, -0.55, -0.03), BRASS) # boot cuff

	var upper := Node3D.new()
	upper.name = "Upper"
	upper.position = Vector3(0, hip_y, 0)
	if seated:
		upper.rotation_degrees = Vector3(24.0, -8.0, 3.0)
	root.add_child(upper)
	_box(upper, Vector3(0.36, 0.1, 0.24), Vector3(0, 0.02, 0), CREAM)            # seat
	_box(upper, Vector3(0.46, 0.52, 0.30), Vector3(0, 0.27, 0), RED)             # jacket
	_box(upper, Vector3(0.48, 0.07, 0.32), Vector3(0, 0.07, 0), BRASS)           # belt
	_box(upper, Vector3(0.1, 0.44, 0.02), Vector3(0, 0.3, -0.155), CREAM)        # jacket front
	for i in 3:
		_box(upper, Vector3(0.05, 0.05, 0.03), Vector3(0, 0.18 + 0.12 * i, -0.17), BRASS)   # buttons
	for side in [-1.0, 1.0]:
		_box(upper, Vector3(0.16, 0.06, 0.3), Vector3(0.25 * side, 0.54, 0), BRASS)  # epaulette
		var arm := Node3D.new()
		arm.name = "ArmL" if side < 0.0 else "ArmR"
		arm.position = Vector3(0.3 * side, 0.5, 0)
		arm.rotation_degrees = Vector3(-30.0, 0.0, 12.0 * side) if seated else Vector3.ZERO
		upper.add_child(arm)
		_box(arm, Vector3(0.12, 0.42, 0.14), Vector3(0, -0.21, 0), RED)          # sleeve
		_box(arm, Vector3(0.13, 0.05, 0.15), Vector3(0, -0.38, 0), BRASS)        # cuff
		_box(arm, Vector3(0.11, 0.1, 0.12), Vector3(0, -0.46, 0), CREAM)         # glove
	# Head: big wooden face, white moustache over a square jaw with teeth, black eyes.
	var head := Node3D.new()
	head.name = "Head"
	head.position = Vector3(0, 0.54, 0)
	upper.add_child(head)
	_box(head, Vector3(0.30, 0.30, 0.28), Vector3(0, 0.15, 0), SKIN)
	_box(head, Vector3(0.26, 0.07, 0.05), Vector3(0, 0.08, -0.155), CREAM)       # moustache
	_box(head, Vector3(0.2, 0.1, 0.04), Vector3(0, 0.01, -0.15), CREAM)          # jaw
	_box(head, Vector3(0.16, 0.025, 0.02), Vector3(0, 0.02, -0.172), INK)        # mouth
	for side in [-1.0, 1.0]:
		_box(head, Vector3(0.05, 0.04, 0.02), Vector3(0.07 * side, 0.19, -0.145), INK)       # eye
		_box(head, Vector3(0.07, 0.015, 0.02), Vector3(0.07 * side, 0.225, -0.145), WOOD)    # brow
		_box(head, Vector3(0.05, 0.04, 0.01), Vector3(0.1 * side, 0.125, -0.142), Color("d9787a"))  # cheek
	_box(head, Vector3(0.05, 0.08, 0.06), Vector3(0, 0.14, -0.16), SKIN)         # nose
	# Tall shako with a brass band and badge.
	_box(head, Vector3(0.34, 0.05, 0.32), Vector3(0, 0.32, 0), BRASS)
	_box(head, Vector3(0.32, 0.38, 0.30), Vector3(0, 0.53, 0), INK)
	_box(head, Vector3(0.335, 0.04, 0.315), Vector3(0, 0.68, 0), BRASS)
	_box(head, Vector3(0.1, 0.1, 0.02), Vector3(0, 0.50, -0.16), BRASS)
	_box(head, Vector3(0.24, 0.03, 0.08), Vector3(0, 0.32, -0.18), INK)          # visor
	# Wind-up key in his back.
	var wind_key := Node3D.new()
	wind_key.name = "WindKey"
	wind_key.position = Vector3(0, 0.32, 0.22)
	upper.add_child(wind_key)
	_box(wind_key, Vector3(0.05, 0.05, 0.16), Vector3(0, 0.0, 0.0), BRASS)
	_box(wind_key, Vector3(0.05, 0.12, 0.04), Vector3(0, 0.0, 0.09), BRASS)
	for side in [-1.0, 1.0]:
		_box(wind_key, Vector3(0.05, 0.1, 0.1), Vector3(0, 0.1 * side, 0.11), BRASS)
	return root


static func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> void:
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
