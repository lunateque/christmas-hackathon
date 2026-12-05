class_name NpcFigures
extends RefCounted
## The townsfolk from The Nutcracker, built from painted blocks like NutcrackerToy (no model files).
## Every figure faces -Z with its origin at the feet. Each moving part is a pivot Node3D whose blocks are merged
## into one mesh (one draw call per part). build(kind) returns {"root": Node3D, "parts": {name: Node3D}}.
## The Mouse King is the thief model (assets/models/mouse_thief.glb) made bigger, with a crown and a cape.

const INK := Color("17131c")
const SKIN := Color("e3b896")
const CREAM := Color("f6e6cf")
const RED := Color("b02a31")
const BRASS := Color("dca93a")
const WOOD := Color("6b3b2a")
const CHEEK := Color("d9787a")
const HAIR := Color("5a3424")
const GINGER := Color("b8642e")
const NAVY := Color("2d3566")
const SKY := Color("3fa7d6")
const PINK := Color("e48aa8")
const PINK_LO := Color("b85a82")
const LILAC := Color("c9b6e8")
const PLUM := Color("3a2440")
const GREY := Color("c8c4cc")
const STRAW := Color("d9b25c")
const ICING := Color("fbf3ea")
const GREEN := Color("3e7d4a")

static var _mat: StandardMaterial3D


static func build(kind: String) -> Dictionary:
	match kind:
		"clara":
			return _clara()
		"fritz":
			return _fritz()
		"soldier":
			return _soldier()
		"mouse_king":
			return _mouse_king()
		"fairy":
			return _fairy()
		"gingerbread":
			return _gingerbread()
		"drosselmeyer":
			return _drosselmeyer()
	return {"root": Node3D.new(), "parts": {}}


# ------------------------------------------------------------------ figures
static func _clara() -> Dictionary:
	var f := _fig("Clara")
	_mesh(_pivot(f, "body", Vector3.ZERO), [
		[Vector3(0.12, 0.08, 0.18), Vector3(-0.08, 0.04, -0.03), INK],       # shoes
		[Vector3(0.12, 0.08, 0.18), Vector3(0.08, 0.04, -0.03), INK],
		[Vector3(0.56, 0.12, 0.46), Vector3(0, 0.14, 0), CREAM],             # nightgown, wide at the hem
		[Vector3(0.58, 0.04, 0.48), Vector3(0, 0.1, 0), PINK],               # frill
		[Vector3(0.48, 0.2, 0.40), Vector3(0, 0.3, 0), CREAM],
		[Vector3(0.40, 0.2, 0.32), Vector3(0, 0.48, 0), CREAM],
		[Vector3(0.36, 0.06, 0.28), Vector3(0, 0.58, 0), PINK],              # sash
		[Vector3(0.14, 0.1, 0.06), Vector3(0, 0.56, 0.16), PINK],            # sash bow behind
		[Vector3(0.34, 0.2, 0.24), Vector3(0, 0.7, 0), CREAM],               # bodice
		[Vector3(0.36, 0.05, 0.25), Vector3(0, 0.8, 0), PINK],               # collar
	])
	_head(f, Vector3(0, 0.82, 0), 0.26, HAIR, [
		[Vector3(0.30, 0.34, 0.1), Vector3(0, 0.12, 0.1), HAIR],             # long hair down the back
		[Vector3(0.30, 0.08, 0.27), Vector3(0, 0.27, 0.01), HAIR],           # top
		[Vector3(0.05, 0.2, 0.2), Vector3(-0.14, 0.15, 0.02), HAIR],         # sides
		[Vector3(0.05, 0.2, 0.2), Vector3(0.14, 0.15, 0.02), HAIR],
		[Vector3(0.18, 0.08, 0.06), Vector3(0, 0.32, 0.03), RED],            # bow
		[Vector3(0.06, 0.06, 0.07), Vector3(0, 0.32, 0.03), Color("8e1f26")],
	])
	for side in [-1.0, 1.0]:
		var arm := _pivot(f, "arm_l" if side < 0.0 else "arm_r", Vector3(0.2 * side, 0.76, 0))
		_mesh(arm, [
			[Vector3(0.1, 0.3, 0.11), Vector3(0, -0.15, 0), CREAM],
			[Vector3(0.11, 0.05, 0.12), Vector3(0, -0.29, 0), PINK],
			[Vector3(0.08, 0.08, 0.08), Vector3(0, -0.35, 0), SKIN],
		])
	return f


static func _fritz() -> Dictionary:
	var f := _fig("Fritz")
	for side in [-1.0, 1.0]:
		var leg := _pivot(f, "leg_l" if side < 0.0 else "leg_r", Vector3(0.075 * side, 0.45, 0))
		_mesh(leg, [
			[Vector3(0.13, 0.16, 0.15), Vector3(0, -0.07, 0), NAVY],         # shorts
			[Vector3(0.09, 0.14, 0.1), Vector3(0, -0.22, 0), SKIN],          # knee
			[Vector3(0.1, 0.1, 0.11), Vector3(0, -0.32, 0), CREAM],          # sock
			[Vector3(0.11, 0.07, 0.17), Vector3(0, -0.415, -0.02), INK],     # shoe
		])
	var body := _pivot(f, "body", Vector3(0, 0.45, 0))
	_mesh(body, [
		[Vector3(0.32, 0.34, 0.2), Vector3(0, 0.17, 0), NAVY],               # sailor top
		[Vector3(0.33, 0.04, 0.21), Vector3(0, 0.03, 0), CREAM],             # hem stripe
		[Vector3(0.34, 0.05, 0.22), Vector3(0, 0.33, 0), CREAM],             # collar
		[Vector3(0.26, 0.14, 0.02), Vector3(0, 0.27, 0.11), CREAM],          # collar flap on the back
		[Vector3(0.2, 0.02, 0.025), Vector3(0, 0.23, 0.115), NAVY],
		[Vector3(0.07, 0.09, 0.02), Vector3(0, 0.27, -0.105), RED],          # neckerchief
	])
	_head(body, Vector3(0, 0.37, 0), 0.26, Color("c07a3a"), [
		[Vector3(0.27, 0.07, 0.25), Vector3(0, 0.25, 0.01), Color("c07a3a")],    # ginger hair
		[Vector3(0.27, 0.16, 0.06), Vector3(0, 0.15, 0.1), Color("c07a3a")],
		[Vector3(0.31, 0.06, 0.29), Vector3(0, 0.3, 0), CREAM],              # sailor cap
		[Vector3(0.28, 0.035, 0.26), Vector3(0, 0.275, 0), NAVY],
		[Vector3(0.04, 0.12, 0.02), Vector3(0.08, 0.2, 0.14), NAVY],         # cap ribbons
		[Vector3(0.04, 0.1, 0.02), Vector3(0.13, 0.21, 0.14), NAVY],
	], true)
	for side in [-1.0, 1.0]:
		var arm := _pivot(body, "arm_l" if side < 0.0 else "arm_r", Vector3(0.2 * side, 0.31, 0))
		_mesh(arm, [
			[Vector3(0.1, 0.28, 0.11), Vector3(0, -0.14, 0), NAVY],
			[Vector3(0.11, 0.04, 0.12), Vector3(0, -0.27, 0), CREAM],
			[Vector3(0.08, 0.08, 0.08), Vector3(0, -0.33, 0), SKIN],
		])
	var ball := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.075
	sm.height = 0.15
	sm.radial_segments = 8
	sm.rings = 4
	ball.mesh = sm
	ball.material_override = _flat(Color("e9eef8"))
	ball.position = Vector3(0, -0.4, -0.02)
	ball.name = "Snowball"
	f["parts"]["arm_r"].add_child(ball)
	f["parts"]["ball"] = ball
	return f


## The toy soldier sent here from Karaganda: a sky-blue T-shirt with a golden sun on it, bare arms, a tall shako.
static func _soldier() -> Dictionary:
	var f := _fig("Soldier")
	for side in [-1.0, 1.0]:
		var leg := _pivot(f, "leg_l" if side < 0.0 else "leg_r", Vector3(0.085 * side, 0.66, 0))
		_mesh(leg, [
			[Vector3(0.14, 0.5, 0.18), Vector3(0, -0.25, 0), CREAM],         # trousers
			[Vector3(0.03, 0.46, 0.185), Vector3(0.071 * side, -0.25, 0), RED],   # stripe
			[Vector3(0.16, 0.17, 0.23), Vector3(0, -0.575, -0.025), INK],    # boots
		])
	var body := _pivot(f, "body", Vector3(0, 0.66, 0))
	_mesh(body, [
		[Vector3(0.40, 0.07, 0.26), Vector3(0, 0.03, 0), INK],               # belt
		[Vector3(0.08, 0.06, 0.02), Vector3(0, 0.03, -0.135), BRASS],        # buckle
		[Vector3(0.38, 0.42, 0.24), Vector3(0, 0.27, 0), SKY],               # T-shirt
		[Vector3(0.14, 0.03, 0.245), Vector3(0, 0.47, 0), Color("2f86b0")],  # neckline
		[Vector3(0.11, 0.11, 0.02), Vector3(0, 0.31, -0.125), BRASS],        # the sun
		[Vector3(0.17, 0.025, 0.015), Vector3(0, 0.31, -0.13), BRASS],       # rays
		[Vector3(0.025, 0.17, 0.015), Vector3(0, 0.31, -0.13), BRASS],
	])
	_head(body, Vector3(0, 0.49, 0), 0.27, INK, [
		[Vector3(0.22, 0.04, 0.03), Vector3(0, 0.08, -0.14), INK],           # moustache
		[Vector3(0.3, 0.05, 0.28), Vector3(0, 0.29, 0), BRASS],              # shako band
		[Vector3(0.28, 0.32, 0.26), Vector3(0, 0.47, 0), INK],               # shako
		[Vector3(0.29, 0.035, 0.27), Vector3(0, 0.6, 0), BRASS],
		[Vector3(0.09, 0.09, 0.02), Vector3(0, 0.45, -0.14), BRASS],         # badge
		[Vector3(0.22, 0.03, 0.08), Vector3(0, 0.29, -0.16), INK],           # visor
		[Vector3(0.06, 0.16, 0.06), Vector3(0, 0.71, 0), RED],               # plume
	])
	for side in [-1.0, 1.0]:
		var arm := _pivot(body, "arm_l" if side < 0.0 else "arm_r", Vector3(0.24 * side, 0.45, 0))
		_mesh(arm, [
			[Vector3(0.13, 0.13, 0.15), Vector3(0, -0.05, 0), SKY],          # short sleeve
			[Vector3(0.09, 0.28, 0.1), Vector3(0, -0.24, 0), SKIN],          # bare arm, goose bumps not modelled
			[Vector3(0.1, 0.09, 0.11), Vector3(0, -0.41, 0), CREAM],         # glove
		])
	return f


static func _fairy() -> Dictionary:
	var f := _fig("Fairy")
	for side in [-1.0, 1.0]:
		var leg := _pivot(f, "leg_l" if side < 0.0 else "leg_r", Vector3(0.06 * side, 0.64, 0))
		_mesh(leg, [
			[Vector3(0.075, 0.6, 0.085), Vector3(0, -0.3, 0), Color("f2c4cf")],  # tights
			[Vector3(0.08, 0.06, 0.13), Vector3(0, -0.61, -0.02), PINK_LO],   # pointe shoes
		])
	var body := _pivot(f, "body", Vector3(0, 0.64, 0))
	_mesh(body, [
		[Vector3(0.58, 0.06, 0.58), Vector3(0, -0.01, 0), Color("f4bfd2")],  # tutu, two layers
		[Vector3(0.58, 0.06, 0.58), Vector3(0, -0.01, 0), Color("f4bfd2"), Vector3(0, 45, 0)],
		[Vector3(0.44, 0.07, 0.44), Vector3(0, 0.05, 0), PINK],
		[Vector3(0.27, 0.36, 0.19), Vector3(0, 0.25, 0), PINK_LO],           # bodice
		[Vector3(0.26, 0.04, 0.18), Vector3(0, 0.42, 0), LILAC],
		[Vector3(0.06, 0.06, 0.02), Vector3(0, 0.33, -0.09), Color("f0e8ff")],   # jewel
		[Vector3(0.025, 0.42, 0.3), Vector3(-0.08, 0.32, 0.17), Color(0.85, 0.8, 1.0), Vector3(0, -40, 15)],   # wings
		[Vector3(0.025, 0.42, 0.3), Vector3(0.08, 0.32, 0.17), Color(0.85, 0.8, 1.0), Vector3(0, 40, -15)],
	])
	_head(body, Vector3(0, 0.43, 0), 0.26, HAIR, [
		[Vector3(0.27, 0.07, 0.26), Vector3(0, 0.28, 0.01), HAIR],
		[Vector3(0.27, 0.16, 0.06), Vector3(0, 0.18, 0.11), HAIR],
		[Vector3(0.14, 0.12, 0.13), Vector3(0, 0.3, 0.14), HAIR],            # bun
		[Vector3(0.22, 0.04, 0.05), Vector3(0, 0.32, -0.07), GREY],          # tiara
		[Vector3(0.05, 0.06, 0.03), Vector3(0, 0.36, -0.08), Color("f0e8ff")],
	])
	for side in [-1.0, 1.0]:
		var arm := _pivot(body, "arm_l" if side < 0.0 else "arm_r", Vector3(0.15 * side, 0.4, 0))
		_mesh(arm, [
			[Vector3(0.07, 0.34, 0.075), Vector3(0, -0.17, 0), SKIN],
			[Vector3(0.08, 0.04, 0.085), Vector3(0, -0.04, 0), PINK_LO],
		])
	var plum := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.06
	sm.height = 0.12
	sm.radial_segments = 8
	sm.rings = 4
	plum.mesh = sm
	plum.material_override = _flat(Color("7a3b8f"))
	plum.position = Vector3(0, -0.38, -0.03)
	f["parts"]["arm_r"].add_child(plum)
	f["parts"]["plum"] = plum
	return f


static func _gingerbread() -> Dictionary:
	var f := _fig("Gingerbread")
	for side in [-1.0, 1.0]:
		var leg := _pivot(f, "leg_l" if side < 0.0 else "leg_r", Vector3(0.11 * side, 0.3, 0))
		_mesh(leg, [
			[Vector3(0.15, 0.3, 0.13), Vector3(0, -0.15, 0), GINGER],
			[Vector3(0.155, 0.03, 0.135), Vector3(0, -0.24, 0), ICING],
		])
	var body := _pivot(f, "body", Vector3(0, 0.3, 0))
	_mesh(body, [
		[Vector3(0.42, 0.42, 0.13), Vector3(0, 0.2, 0), GINGER],
		[Vector3(0.06, 0.06, 0.02), Vector3(0, 0.3, -0.07), RED],            # candy buttons
		[Vector3(0.06, 0.06, 0.02), Vector3(0, 0.18, -0.07), GREEN],
		[Vector3(0.06, 0.06, 0.02), Vector3(0, 0.06, -0.07), RED],
		[Vector3(0.3, 0.025, 0.02), Vector3(0, 0.39, -0.07), ICING],         # icing collar
	])
	var head := _pivot(body, "head", Vector3(0, 0.41, 0))
	_mesh(head, [
		[Vector3(0.34, 0.32, 0.13), Vector3(0, 0.16, 0), GINGER],
		[Vector3(0.05, 0.05, 0.02), Vector3(-0.07, 0.2, -0.07), ICING],      # eyes
		[Vector3(0.05, 0.05, 0.02), Vector3(0.07, 0.2, -0.07), ICING],
		[Vector3(0.025, 0.025, 0.02), Vector3(-0.07, 0.2, -0.08), INK],
		[Vector3(0.025, 0.025, 0.02), Vector3(0.07, 0.2, -0.08), INK],
		[Vector3(0.14, 0.025, 0.02), Vector3(0, 0.1, -0.07), ICING],         # tired smile
		[Vector3(0.025, 0.025, 0.02), Vector3(-0.07, 0.115, -0.07), ICING],
		[Vector3(0.025, 0.025, 0.02), Vector3(0.07, 0.115, -0.07), ICING],
		[Vector3(0.06, 0.04, 0.14), Vector3(0.15, 0.3, 0), Color("8a4520")],     # the bitten corner, darker
	])
	for side in [-1.0, 1.0]:
		var arm := _pivot(body, "arm_l" if side < 0.0 else "arm_r", Vector3(0.22 * side, 0.34, 0))
		_mesh(arm, [
			[Vector3(0.13, 0.28, 0.12), Vector3(0, -0.14, 0), GINGER],
			[Vector3(0.135, 0.03, 0.125), Vector3(0, -0.22, 0), ICING],
		])
	var broom := _pivot(body, "broom", Vector3(0, 0.2, -0.22))
	_mesh(broom, [
		[Vector3(0.035, 0.75, 0.035), Vector3(0, -0.225, 0), WOOD],
		[Vector3(0.24, 0.2, 0.07), Vector3(0, -0.5, 0), STRAW],
		[Vector3(0.2, 0.04, 0.075), Vector3(0, -0.4, 0), RED],
	])
	return f


static func _drosselmeyer() -> Dictionary:
	var f := _fig("Drosselmeyer")
	var dark := Color("2a1f2e")
	for side in [-1.0, 1.0]:
		var leg := _pivot(f, "leg_l" if side < 0.0 else "leg_r", Vector3(0.09 * side, 0.8, 0))
		_mesh(leg, [
			[Vector3(0.13, 0.72, 0.15), Vector3(0, -0.36, 0), Color("4a4350")],
			[Vector3(0.14, 0.09, 0.22), Vector3(0, -0.755, -0.03), INK],
		])
	var body := _pivot(f, "body", Vector3(0, 0.8, 0))
	_mesh(body, [
		[Vector3(0.44, 0.62, 0.28), Vector3(0, 0.28, 0), dark],              # long coat
		[Vector3(0.5, 0.3, 0.32), Vector3(0, -0.1, 0), dark],                # coat tails
		[Vector3(0.16, 0.4, 0.02), Vector3(0, 0.3, -0.145), BRASS],          # waistcoat
		[Vector3(0.04, 0.04, 0.02), Vector3(0, 0.38, -0.16), INK],
		[Vector3(0.04, 0.04, 0.02), Vector3(0, 0.26, -0.16), INK],
		[Vector3(0.6, 1.0, 0.05), Vector3(0, 0.15, 0.17), Color("1c1520")],  # cape
		[Vector3(0.62, 0.08, 0.34), Vector3(0, 0.59, 0), Color("1c1520")],   # cape collar
	])
	_head(body, Vector3(0, 0.62, 0), 0.25, GREY, [
		[Vector3(0.06, 0.12, 0.16), Vector3(-0.14, 0.16, 0.05), Color("a9a4ae")],    # white wig curls over the ears
		[Vector3(0.06, 0.12, 0.16), Vector3(0.14, 0.16, 0.05), Color("a9a4ae")],
		[Vector3(0.26, 0.16, 0.06), Vector3(0, 0.14, 0.12), Color("a9a4ae")],
		[Vector3(0.07, 0.06, 0.02), Vector3(0.06, 0.15, -0.13), INK],        # eye patch
		[Vector3(0.27, 0.015, 0.02), Vector3(0, 0.18, -0.13), INK],
		[Vector3(0.2, 0.035, 0.03), Vector3(0, 0.06, -0.135), GREY],         # moustache
		[Vector3(0.38, 0.03, 0.36), Vector3(0, 0.26, 0), INK],               # top hat brim
		[Vector3(0.24, 0.3, 0.24), Vector3(0, 0.42, 0), INK],
		[Vector3(0.245, 0.04, 0.245), Vector3(0, 0.3, 0), RED],
	])
	for side in [-1.0, 1.0]:
		var arm := _pivot(body, "arm_l" if side < 0.0 else "arm_r", Vector3(0.27 * side, 0.55, 0))
		_mesh(arm, [
			[Vector3(0.12, 0.5, 0.14), Vector3(0, -0.25, 0), dark],
			[Vector3(0.13, 0.05, 0.15), Vector3(0, -0.48, 0), CREAM],        # lace cuff
			[Vector3(0.09, 0.1, 0.1), Vector3(0, -0.55, 0), CREAM],          # white glove
		])
	var watch := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.06
	cm.bottom_radius = 0.06
	cm.height = 0.025
	cm.radial_segments = 10
	watch.mesh = cm
	watch.material_override = _flat(BRASS)
	watch.position = Vector3(0, -0.6, -0.05)
	watch.rotation_degrees = Vector3(90, 0, 0)
	f["parts"]["arm_l"].add_child(watch)
	return f


## The thief model, about one and a half metres, with a golden crown on its head and a crimson cape.
static func _mouse_king() -> Dictionary:
	var f := _fig("MouseKing")
	var root: Node3D = f["root"]
	var path := "res://assets/models/mouse_thief.glb"
	if not ResourceLoader.exists(path):
		_mesh(_pivot(f, "body", Vector3.ZERO), [[Vector3(0.5, 1.4, 0.4), Vector3(0, 0.7, 0), GREY]])
		return f
	var model: Node3D = (load(path) as PackedScene).instantiate()
	var aabb := _aabb(model)
	var s := 1.5 / maxf(aabb.size.y, 0.01)
	var holder := Node3D.new()
	holder.name = "body"
	root.add_child(holder)
	holder.add_child(model)
	model.scale = Vector3.ONE * s
	model.position.y = -aabb.position.y * s
	model.rotation.y = PI * 0.5        # Tripo's mouse faces +X (see MouseThief)
	model.position.z += 0.15 * s
	f["parts"]["body"] = holder
	f["parts"]["model"] = model
	f["scale"] = s
	var skel: Skeleton3D = null
	for c in model.find_children("*", "Skeleton3D", true, false):
		skel = c
		break
	if skel != null:
		var att := BoneAttachment3D.new()
		att.bone_name = "mixamorig_Head"
		skel.add_child(att)
		f["parts"]["head_att"] = att
	var anim := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if anim != null:
		f["parts"]["anim"] = anim
	return f


## Crown and cape for the Mouse King, placed in world space under his root once the skeleton has posed
## (the bone axes of the Tripo rig are not known up front). Called by Npcs after the first frame.
static func dress_mouse_king(f: Dictionary) -> void:
	var att: BoneAttachment3D = f["parts"].get("head_att")
	var root: Node3D = f["root"]
	if att == null:
		return
	var crown := Node3D.new()
	crown.name = "Crown"
	att.add_child(crown)
	var gold := BRASS
	var boxes := [[Vector3(0.26, 0.07, 0.26), Vector3(0, 0.0, 0), gold]]
	for i in 8:
		var a := TAU * float(i) / 8.0
		boxes.append([Vector3(0.05, 0.1, 0.05), Vector3(cos(a) * 0.12, 0.08, sin(a) * 0.12), gold])
	boxes.append([Vector3(0.05, 0.05, 0.02), Vector3(0, 0.0, -0.135), RED])
	_mesh(crown, boxes)
	# undo the bone's scale and rotation so the crown sits level on the head, about 0.3 m above the bone
	var head_y := root.global_position.y + 1.5
	crown.global_transform = Transform3D(root.global_basis, Vector3(att.global_position.x, head_y - 0.02, att.global_position.z))
	var cape := _pivot(f, "cape", Vector3(0, 1.08, 0.14))
	_mesh(cape, [
		[Vector3(0.5, 0.06, 0.16), Vector3(0, 0, -0.04), Color("f2ece0")],   # ermine collar
		[Vector3(0.05, 0.05, 0.02), Vector3(-0.12, 0.0, -0.12), INK],
		[Vector3(0.05, 0.05, 0.02), Vector3(0.12, 0.0, -0.12), INK],
		[Vector3(0.56, 0.95, 0.04), Vector3(0, -0.48, 0.03), Color("8e1f2e")],
		[Vector3(0.6, 0.06, 0.05), Vector3(0, -0.95, 0.03), Color("f2ece0")],
	])
	cape.rotation_degrees.x = 8.0


# ------------------------------------------------------------------ helpers
static func _fig(fig_name: String) -> Dictionary:
	var root := Node3D.new()
	root.name = fig_name
	var f := {"root": root, "parts": {}}
	root.set_meta("fig", f)
	return f


static func _pivot(parent, part_name: String, pos: Vector3) -> Node3D:
	var p := Node3D.new()
	p.name = part_name
	p.position = pos
	var host: Node3D = parent["root"] if parent is Dictionary else parent
	host.add_child(p)
	if parent is Dictionary:
		parent["parts"][part_name] = p
	else:
		# the figure dictionary is not at hand: find it through the root's meta
		var r := host
		while r.get_parent() is Node3D and not r.has_meta("fig"):
			r = r.get_parent()
		if r.has_meta("fig"):
			(r.get_meta("fig") as Dictionary)["parts"][part_name] = p
	return p


## A head with eyes, cheeks and a mouth; `extra` blocks (hair, hats) are added in the head's own frame.
static func _head(parent, pos: Vector3, size: float, _hair: Color, extra: Array, grin := false) -> Node3D:
	var head := _pivot(parent, "head", pos)
	var h := size
	var front := -h * 0.47 - 0.005
	var boxes := [
		[Vector3(h * 0.4, h * 0.3, h * 0.4), Vector3(0, h * 0.12, 0), SKIN],             # neck
		[Vector3(h, h, h * 0.94), Vector3(0, h * 0.5 + h * 0.2, 0), SKIN],
		[Vector3(0.04, 0.045, 0.02), Vector3(-h * 0.24, h * 0.75, front), INK],
		[Vector3(0.04, 0.045, 0.02), Vector3(h * 0.24, h * 0.75, front), INK],
		[Vector3(0.045, 0.03, 0.01), Vector3(-h * 0.33, h * 0.58, front + 0.003), CHEEK],
		[Vector3(0.045, 0.03, 0.01), Vector3(h * 0.33, h * 0.58, front + 0.003), CHEEK],
		[Vector3(0.04, 0.05, 0.04), Vector3(0, h * 0.64, front - 0.01), SKIN],           # nose
	]
	if grin:
		boxes.append([Vector3(h * 0.42, 0.025, 0.02), Vector3(0, h * 0.44, front), INK])
	else:
		boxes.append([Vector3(h * 0.22, 0.02, 0.02), Vector3(0, h * 0.44, front), Color("8e3a3a")])
	for e in extra:
		boxes.append(e)
	_mesh(head, boxes)
	return head


static func _mesh(pivot: Node3D, boxes: Array) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in boxes:
		_add_box(st, b[0], b[1], b[2], b[3] if b.size() > 3 else Vector3.ZERO)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _material()
	pivot.add_child(mi)


static func _add_box(st: SurfaceTool, size: Vector3, pos: Vector3, color: Color, rot_deg: Vector3) -> void:
	var basis := Basis.from_euler(rot_deg * (PI / 180.0))
	var h := size * 0.5
	for axis in 3:
		for sgn in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = sgn
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = 1.0
			var v := Vector3.ZERO
			v[(axis + 2) % 3] = 1.0
			var c := n * h[axis]
			var hu := u * h[(axis + 1) % 3]
			var hv := v * h[(axis + 2) % 3]
			var q := [c - hu - hv, c + hu - hv, c + hu + hv, c - hu + hv]
			# Shade the faces a little by direction: the toy look of NutcrackerToy without a texture
			var shade := 1.0 if axis == 1 and sgn > 0.0 else (0.93 if axis != 1 else 0.8)
			st.set_color(Color(color.r * shade, color.g * shade, color.b * shade))
			st.set_normal(basis * n)
			for k in [0, 1, 2, 0, 2, 3]:
				st.add_vertex(pos + basis * (q[k] as Vector3))


static func _material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.roughness = 0.9
		_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _mat


static func _flat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.8
	return m


static func _aabb(n: Node) -> AABB:
	var out := AABB()
	var first := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		var b := _rel_xform(m, n) * m.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out


static func _rel_xform(node: Node3D, top: Node) -> Transform3D:
	var t := node.transform
	var p := node.get_parent()
	while p != null and p != top:
		if p is Node3D:
			t = (p as Node3D).transform * t
		p = p.get_parent()
	return t
