class_name SnowMelter
extends Node3D
## Outdoor Brass Clockwork Snow-Melter station mounted beside Drosselmeyer's Workshop at IntakeHatch.
## Built from low-poly geometry in the town's palette (zero external images): crimson boiler body,
## flared brass snow hopper chute, steam chimney puffing warm steam, glowing hearth & brass pressure
## gauge, spinning clockwork gears, and an illuminated outdoor exchange-rate sign.

const SIGN_FONT_PATH := "res://ui/fonts/PTSerif-Bold.ttf"
const WOOD_TEX_PATH := "res://assets/textures/wood_planks.png"
const WALK_ONLY_LAYER := 32

# Palette colors from tools/palette.hex
const C_INK := Color("17131c")
const C_IRON_DARK := Color("241c2b")
const C_IRON_MID := Color("4d4f5c")
const C_IRON_LIGHT := Color("72758a")
const C_WOOD_DARK := Color("55331f")
const C_WOOD_MID := Color("8c5a33")
const C_CRIMSON_DARK := Color("6e1620")
const C_CRIMSON := Color("8f1f29")
const C_CRIMSON_HI := Color("b02a31")
const C_BRASS_DARK := Color("96691c")
const C_BRASS := Color("c08a26")
const C_BRASS_MID := Color("dca93a")
const C_BRASS_HI := Color("f0c85a")
const C_CREAM := Color("f6e6cf")
const C_SNOW_LIGHT := Color("a9b3dc")
const C_SNOW_HI := Color("eef1fb")
const C_FIRE_GLOW := Color("ffb84d")
const C_EMBER := Color("ef8a2b")

var _body_pivot: Node3D
var _gears: Array = []          # [{node, axis, speed}]
var _gauge_needle: Node3D
var _plunger: Node3D
var _plunger_y := 1.62
var _snow_mound: Node3D
var _hearth_light: OmniLight3D
var _hearth_base := 1.25
var _idle_steam: CPUParticles3D
var _burst_steam: CPUParticles3D
var _burst_sparks: CPUParticles3D
var _title_label: Label3D
var _rate_label: Label3D
var _pulse_tween: Tween

var _time := 0.0
var _boost := 0.0               # seconds of excited melting animation remaining
var _snow_fill := 0.22          # 0..1 visual snow level inside the brass hopper
var _last_rate := Catalog.ACORNS_PER_UNIT
var _last_cap := Catalog.BASE_BUCKET


func build(hatch_xf: Transform3D) -> void:
	# Position snugly against the workshop East wall right behind the IntakeHatch marker.
	# Local +Z points East outward toward IntakeHatch; -Z backs into the wall; -X faces South toward the square.
	var wall_dir := hatch_xf.basis.z
	wall_dir.y = 0.0
	wall_dir = wall_dir.normalized() if wall_dir.length() > 0.01 else Vector3(-1.0, 0.0, 0.0)
	global_position = hatch_xf.origin + wall_dir * 1.18
	global_basis = Basis.looking_at(wall_dir, Vector3.UP)

	_body_pivot = Node3D.new()
	_body_pivot.name = "Body"
	add_child(_body_pivot)

	_build_chassis()
	_build_gears()
	_build_gauge_needle()
	_build_hopper_snow()
	_build_sign()
	_build_fx()
	_build_collision()


func pay_origin() -> Vector3:
	return to_global(Vector3(-0.35, 1.65, 0.35))


func show_rate(acorn_rate: int, bucket_capacity: int) -> void:
	_last_rate = acorn_rate
	_last_cap = bucket_capacity
	_refresh_sign_text()


func pulse(units: float = 20.0) -> void:
	var strength := clampf(0.7 + units / 120.0, 0.7, 1.5)
	_boost = maxf(_boost, 1.35 * strength)
	_snow_fill = 1.0
	if _burst_steam != null:
		_burst_steam.restart()
	if _burst_sparks != null:
		_burst_sparks.restart()
	if _body_pivot != null and is_inside_tree():
		if _pulse_tween != null:
			_pulse_tween.kill()
		_body_pivot.scale = Vector3.ONE
		_pulse_tween = create_tween()
		_pulse_tween.tween_property(_body_pivot, "scale", Vector3(1.05, 0.94, 1.05), 0.08).set_trans(Tween.TRANS_QUAD)
		_pulse_tween.tween_property(_body_pivot, "scale", Vector3(0.97, 1.04, 0.97), 0.12).set_trans(Tween.TRANS_QUAD)
		_pulse_tween.tween_property(_body_pivot, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		_refresh_sign_text()


func _refresh_sign_text() -> void:
	if _title_label != null:
		_title_label.text = tr("Snow Melter")
	if _rate_label != null:
		_rate_label.text = tr("RATE\n1 snow = %d acorns\nFull bucket = %d") % [_last_rate, _last_cap * _last_rate]


func _process(delta: float) -> void:
	_time += delta
	_boost = maxf(0.0, _boost - delta)
	var activity := clampf(_boost / 1.35, 0.0, 1.0)
	var spin_mult := 1.0 + 5.5 * activity

	for g in _gears:
		var node: Node3D = g["node"]
		var axis: Vector3 = g["axis"]
		var spd: float = g["speed"]
		node.rotate_object_local(axis, spd * spin_mult * delta)

	if _gauge_needle != null:
		var rest_ang := deg_to_rad(38.0) + sin(_time * 4.5) * 0.08
		var hot_ang := deg_to_rad(-82.0) + sin(_time * 24.0) * 0.14
		_gauge_needle.rotation.z = lerpf(rest_ang, hot_ang, activity)

	if _plunger != null:
		var stroke := sin(_time * 16.0) * 0.14 * activity + sin(_time * 2.4) * 0.02
		_plunger.position.y = _plunger_y - 0.12 * activity + stroke

	if _snow_mound != null:
		_snow_fill = move_toward(_snow_fill, 0.22, delta * 0.55)
		_snow_mound.scale = Vector3(0.92 + 0.16 * _snow_fill, 0.35 + 0.75 * _snow_fill, 0.92 + 0.16 * _snow_fill)

	if _hearth_light != null:
		var flicker := 1.0 + sin(_time * 11.3) * 0.07 + cos(_time * 17.1) * 0.04
		_hearth_light.light_energy = _hearth_base * flicker * (1.0 + 0.95 * activity)


# ------------------------------------------------------------------ 1. Static Boiler, Hopper, Chimney

func _build_chassis() -> void:
	var st_wood := SurfaceTool.new()
	st_wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_matte := SurfaceTool.new()
	st_matte.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_brass := SurfaceTool.new()
	st_brass.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_glow := SurfaceTool.new()
	st_glow.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_dial := SurfaceTool.new()
	st_dial.begin(Mesh.PRIMITIVE_TRIANGLES)

	# --- Heavy cast-iron & timber plinth (y = 0 .. 0.30)
	_add_box(st_matte, Vector3(2.34, 0.16, 1.56), Vector3(0.0, 0.08, -0.08), C_IRON_DARK)
	_add_box(st_wood, Vector3(2.20, 0.14, 1.44), Vector3(0.0, 0.23, -0.08), C_WOOD_MID)
	_add_box(st_matte, Vector3(1.10, 0.07, 0.24), Vector3(-0.44, 0.035, 0.72), C_IRON_MID)
	for sx: float in [-1.06, 1.06]:
		for sz: float in [-0.76, 0.58]:
			_add_box(st_brass, Vector3(0.10, 0.18, 0.10), Vector3(sx, 0.15, sz), C_BRASS)

	# --- Crimson Steam Boiler Drum (right/north half: x = +0.36, z = -0.24)
	var bx := 0.36
	var bz := -0.24
	_add_cyl(st_matte, 0.62, 0.64, 1.72, 12, Transform3D(Basis.IDENTITY, Vector3(bx, 1.16, bz)), C_CRIMSON)
	# Domed boiler cap & brass crown finial
	_add_cyl(st_matte, 0.42, 0.63, 0.28, 12, Transform3D(Basis.IDENTITY, Vector3(bx, 2.16, bz)), C_CRIMSON_DARK)
	_add_cyl(st_brass, 0.22, 0.44, 0.16, 12, Transform3D(Basis.IDENTITY, Vector3(bx, 2.38, bz)), C_BRASS_MID)
	_add_cyl(st_brass, 0.08, 0.12, 0.18, 8, Transform3D(Basis.IDENTITY, Vector3(bx, 2.54, bz)), C_BRASS_HI)
	_add_cyl(st_brass, 0.13, 0.04, 0.10, 8, Transform3D(Basis.IDENTITY, Vector3(bx, 2.66, bz)), C_BRASS_HI)
	# Subtle snow dusting ring on the boiler shoulder
	_add_cyl(st_matte, 0.48, 0.58, 0.04, 12, Transform3D(Basis.IDENTITY, Vector3(bx, 2.26, bz)), C_SNOW_LIGHT)

	# Three riveted brass boiler hoops
	for hy: float in [0.52, 1.18, 1.88]:
		_add_cyl(st_brass, 0.655, 0.655, 0.075, 12, Transform3D(Basis.IDENTITY, Vector3(bx, hy, bz)), C_BRASS_MID)
		for k in 10:
			var a := TAU * float(k) / 10.0
			_add_box(st_brass, Vector3(0.036, 0.036, 0.036), Vector3(bx + cos(a) * 0.665, hy, bz + sin(a) * 0.665), C_BRASS_HI)

	# Wall-anchoring brass steam conduit feeding directly into the workshop East wall (z = -0.88)
	var pipe_xf := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(bx, 1.38, -0.68))
	_add_cyl(st_brass, 0.16, 0.16, 0.54, 8, pipe_xf, C_BRASS)
	_add_box(st_brass, Vector3(0.46, 0.46, 0.08), Vector3(bx, 1.38, -0.86), C_BRASS_HI)
	var lower_pipe := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(-0.34, 0.66, -0.58))
	_add_cyl(st_matte, 0.24, 0.24, 0.64, 8, lower_pipe, C_IRON_MID)
	_add_box(st_brass, Vector3(0.62, 0.62, 0.08), Vector3(-0.34, 0.66, -0.86), C_BRASS)

	# --- Glowing Hearth Firebox Window on front of boiler (+Z)
	var fx := bx
	var fy := 0.80
	var fz := bz + 0.60
	_add_box(st_brass, Vector3(0.58, 0.48, 0.10), Vector3(fx, fy, fz - 0.01), C_BRASS_MID)
	_add_box(st_matte, Vector3(0.50, 0.40, 0.12), Vector3(fx, fy, fz + 0.01), C_IRON_DARK)
	_add_box(st_glow, Vector3(0.38, 0.28, 0.05), Vector3(fx, fy, fz + 0.055), C_FIRE_GLOW)
	# Iron firebox grate bars across the warm glow
	for gx: float in [-0.10, 0.0, 0.10]:
		_add_box(st_matte, Vector3(0.032, 0.30, 0.04), Vector3(fx + gx, fy, fz + 0.085), C_INK)
	_add_box(st_matte, Vector3(0.42, 0.032, 0.04), Vector3(fx, fy, fz + 0.085), C_INK)

	# --- Glowing Brass Pressure Gauge on upper front of boiler (+Z)
	var gx := bx
	var gy := 1.56
	var gz := bz + 0.65
	_add_cyl(st_brass, 0.05, 0.05, 0.14, 6, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(gx, gy, gz - 0.06)), C_BRASS_DARK)
	_add_cyl(st_brass, 0.22, 0.22, 0.085, 12, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(gx, gy, gz)), C_BRASS_HI)
	_add_cyl(st_dial, 0.17, 0.17, 0.02, 12, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(gx, gy, gz + 0.042)), C_CREAM)
	for ti in 7:
		var ang := deg_to_rad(-115.0 + float(ti) * 38.3)
		var tx := gx + sin(ang) * 0.135
		var ty := gy + cos(ang) * 0.135
		_add_box_xf(st_matte, Vector3(0.016, 0.038, 0.014), Transform3D(Basis(Vector3.BACK, -ang), Vector3(tx, ty, gz + 0.055)), C_INK)

	# --- Tall Steam Chimney (x = +0.58, z = -0.52, y = 2.08 .. 3.94)
	var cx := 0.58
	var cz := -0.52
	_add_cyl(st_matte, 0.17, 0.21, 1.62, 10, Transform3D(Basis.IDENTITY, Vector3(cx, 2.89, cz)), C_IRON_DARK)
	_add_cyl(st_brass, 0.22, 0.22, 0.08, 10, Transform3D(Basis.IDENTITY, Vector3(cx, 2.52, cz)), C_BRASS_MID)
	_add_cyl(st_brass, 0.20, 0.20, 0.08, 10, Transform3D(Basis.IDENTITY, Vector3(cx, 3.36, cz)), C_BRASS_MID)
	# Flared brass chimney crown + vented rain hood
	_add_cyl(st_brass, 0.27, 0.18, 0.18, 10, Transform3D(Basis.IDENTITY, Vector3(cx, 3.74, cz)), C_BRASS_HI)
	_add_cyl(st_matte, 0.16, 0.16, 0.04, 10, Transform3D(Basis.IDENTITY, Vector3(cx, 3.82, cz)), C_INK)
	for k in 4:
		var a := PI * 0.25 + float(k) * PI * 0.5
		_add_box(st_brass, Vector3(0.025, 0.22, 0.025), Vector3(cx + cos(a) * 0.20, 3.91, cz + sin(a) * 0.20), C_BRASS)
	_add_cyl(st_matte, 0.05, 0.30, 0.12, 10, Transform3D(Basis.IDENTITY, Vector3(cx, 4.05, cz)), C_CRIMSON_DARK)
	_add_cyl(st_brass, 0.04, 0.04, 0.08, 6, Transform3D(Basis.IDENTITY, Vector3(cx, 4.13, cz)), C_BRASS_HI)

	# --- Wide Flared Brass Snow-Hopper Chute (left/south half: x = -0.44, z = +0.16)
	var hx := -0.44
	var hz := 0.16
	# Crimson & steel snow-press pedestal
	_add_box(st_matte, Vector3(0.96, 0.62, 0.94), Vector3(hx, 0.61, hz - 0.04), C_CRIMSON_DARK)
	for sx: float in [-0.46, 0.46]:
		for sz: float in [-0.45, 0.45]:
			_add_box(st_matte, Vector3(0.09, 0.64, 0.09), Vector3(hx + sx, 0.61, hz - 0.04 + sz), C_IRON_MID)
	# Brass steam-feed duct linking hopper press into the crimson boiler
	var duct_xf := Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(-0.04, 0.72, -0.04))
	_add_cyl(st_brass, 0.22, 0.22, 0.56, 8, duct_xf, C_BRASS)
	_add_cyl(st_brass, 0.26, 0.26, 0.06, 8, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0.06, 0.72, -0.04)), C_BRASS_HI)

	# Flared trapezoidal brass hopper chute (y = 0.90 .. 1.38)
	_add_hopper_funnel(st_brass, st_matte, Vector3(hx, 0.90, hz), 0.44, 0.41, 0.60, 0.52, 0.48)
	# Thick rolled brass top lip rim
	var rim_y := 1.39
	_add_box(st_brass, Vector3(1.26, 0.08, 0.09), Vector3(hx, rim_y, hz + 0.51), C_BRASS_HI)
	_add_box(st_brass, Vector3(1.26, 0.08, 0.09), Vector3(hx, rim_y, hz - 0.51), C_BRASS_HI)
	_add_box(st_brass, Vector3(0.09, 0.08, 1.08), Vector3(hx - 0.59, rim_y, hz), C_BRASS_HI)
	_add_box(st_brass, Vector3(0.09, 0.08, 1.08), Vector3(hx + 0.59, rim_y, hz), C_BRASS_HI)
	# Crimson enameled front apron badge on the hopper with brass rivets
	var front_tilt := Basis(Vector3.RIGHT, atan2(0.52 - 0.41, 0.48))
	_add_box_xf(st_matte, Vector3(0.56, 0.24, 0.04), Transform3D(front_tilt, Vector3(hx, 1.14, hz + 0.48)), C_CRIMSON_HI)
	_add_box_xf(st_brass, Vector3(0.62, 0.30, 0.025), Transform3D(front_tilt, Vector3(hx, 1.14, hz + 0.47)), C_BRASS_HI)

	# Overhead brass press yoke arch above the hopper
	for sx: float in [-0.52, 0.52]:
		_add_box(st_brass, Vector3(0.075, 0.66, 0.09), Vector3(hx + sx, 1.72, hz - 0.06), C_BRASS)
	_add_box(st_brass, Vector3(1.16, 0.11, 0.14), Vector3(hx, 2.04, hz - 0.06), C_BRASS_HI)
	_add_cyl(st_matte, 0.11, 0.11, 0.16, 8, Transform3D(Basis.IDENTITY, Vector3(hx, 2.10, hz - 0.06)), C_IRON_DARK)

	var mesh := ArrayMesh.new()
	_commit_surface(mesh, st_wood, _wood_mat())
	_commit_surface(mesh, st_matte, _matte_vertex_mat())
	_commit_surface(mesh, st_brass, _brass_vertex_mat())
	_commit_surface(mesh, st_glow, _glow_mat(C_FIRE_GLOW, 3.4))
	_commit_surface(mesh, st_dial, _glow_mat(C_CREAM, 0.45))

	var mi := MeshInstance3D.new()
	mi.name = "Chassis"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_body_pivot.add_child(mi)

	# Warm hearth light illuminating the melter and hopper at night
	_hearth_light = OmniLight3D.new()
	_hearth_light.name = "MelterLight"
	_hearth_light.position = Vector3(-0.15, 1.65, 1.35)
	_hearth_light.light_color = C_FIRE_GLOW
	_hearth_light.light_energy = _hearth_base
	_hearth_light.omni_range = 7.5
	_hearth_light.omni_attenuation = 1.2
	_body_pivot.add_child(_hearth_light)


# ------------------------------------------------------------------ 2. Animated Gears, Gauge, Press, Snow

func _build_gears() -> void:
	# Big south-facing brass gear (visible as players approach from the square)
	var g1 := _make_gear(0.36, 0.08, 10, C_BRASS_HI, C_BRASS_DARK)
	g1.name = "SouthGearBig"
	g1.position = Vector3(-0.96, 0.88, -0.02)
	g1.rotation_degrees.y = -90.0
	_body_pivot.add_child(g1)
	_gears.append({"node": g1, "axis": Vector3.BACK, "speed": 0.65})

	# Smaller meshing brass gear right above/behind it
	var g2 := _make_gear(0.21, 0.075, 8, C_BRASS_MID, C_BRASS_DARK)
	g2.name = "SouthGearSmall"
	g2.position = Vector3(-0.96, 1.38, -0.34)
	g2.rotation_degrees.y = -90.0
	_body_pivot.add_child(g2)
	_gears.append({"node": g2, "axis": Vector3.BACK, "speed": -1.10})

	# Front east-facing gear beside the boiler & hopper
	var g3 := _make_gear(0.22, 0.07, 8, C_BRASS_HI, C_BRASS_DARK)
	g3.name = "FrontGear"
	g3.position = Vector3(-0.04, 1.56, 0.36)
	_body_pivot.add_child(g3)
	_gears.append({"node": g3, "axis": Vector3.BACK, "speed": 0.90})

	# Animated snow-press plunger + handwheel under the overhead yoke
	_plunger = Node3D.new()
	_plunger.name = "PressPlunger"
	_plunger.position = Vector3(-0.44, _plunger_y, 0.10)
	_body_pivot.add_child(_plunger)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_cyl(st, 0.045, 0.045, 0.72, 8, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.24, 0.0)), C_BRASS_MID)
	_add_cyl(st, 0.28, 0.30, 0.08, 10, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.10, 0.0)), C_BRASS_HI)
	_add_cyl(st, 0.18, 0.18, 0.05, 8, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.60, 0.0)), C_BRASS_HI)
	var pm := ArrayMesh.new()
	_commit_surface(pm, st, _brass_vertex_mat())
	var pmi := MeshInstance3D.new()
	pmi.mesh = pm
	_plunger.add_child(pmi)


func _make_gear(radius: float, depth: float, teeth: int, col: Color, hub_col: Color) -> Node3D:
	var root := Node3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rot_z := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
	_add_cyl(st, radius * 0.84, radius * 0.84, depth, maxi(teeth, 8), rot_z, col)
	_add_cyl(st, radius * 0.32, radius * 0.32, depth * 1.45, 8, rot_z, hub_col)
	var tw := TAU * radius * 0.24 / float(teeth)
	var th := radius * 0.32
	for i in teeth:
		var a := TAU * float(i) / float(teeth)
		var pos := Vector3(cos(a) * radius * 0.90, sin(a) * radius * 0.90, 0.0)
		var bas := Basis(Vector3.BACK, a)
		_add_box_xf(st, Vector3(th, tw, depth * 0.88), Transform3D(bas, pos), col)
	var mesh := ArrayMesh.new()
	_commit_surface(mesh, st, _brass_vertex_mat())
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	root.add_child(mi)
	return root


func _build_gauge_needle() -> void:
	_gauge_needle = Node3D.new()
	_gauge_needle.name = "GaugeNeedle"
	_gauge_needle.position = Vector3(0.36, 1.56, 0.475)
	_body_pivot.add_child(_gauge_needle)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(st, Vector3(0.022, 0.14, 0.015), Vector3(0.0, 0.055, 0.0), C_CRIMSON_HI)
	_add_box(st, Vector3(0.042, 0.042, 0.025), Vector3(0.0, 0.0, 0.005), C_BRASS_HI)
	var mesh := ArrayMesh.new()
	_commit_surface(mesh, st, _matte_vertex_mat())
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	_gauge_needle.add_child(mi)


func _build_hopper_snow() -> void:
	_snow_mound = Node3D.new()
	_snow_mound.name = "HopperSnow"
	_snow_mound.position = Vector3(-0.44, 1.16, 0.16)
	_body_pivot.add_child(_snow_mound)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Faceted rounded snow pile sitting cleanly inside the brass hopper
	var top := Vector3(0.0, 0.30, 0.02)
	var segs := 8
	var ring: Array[Vector3] = []
	for i in segs:
		var a := TAU * float(i) / float(segs)
		ring.append(Vector3(cos(a) * 0.44, 0.0, sin(a) * 0.37))
	for i in segs:
		var j := (i + 1) % segs
		_tri(st, top, ring[i], ring[j], C_SNOW_HI)
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = Art.snow_material()
	_snow_mound.add_child(mi)


# ------------------------------------------------------------------ 3. Outdoor Rate Sign

func _build_sign() -> void:
	# Wall-mounted beside the south flank of the melter so the hopper, boiler, and spinning gears stay 100% unobstructed.
	var sign_root := Node3D.new()
	sign_root.name = "RateSign"
	sign_root.position = Vector3(-2.22, 0.0, -0.66)
	sign_root.rotation_degrees.y = 0.0
	add_child(sign_root)

	var st_wood := SurfaceTool.new()
	st_wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_matte := SurfaceTool.new()
	st_matte.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_brass := SurfaceTool.new()
	st_brass.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_glow := SurfaceTool.new()
	st_glow.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Heavy iron wall brackets anchoring the board proudly in front of the workshop East wall
	var by := 2.08
	for sx: float in [-0.66, 0.66]:
		_add_box(st_matte, Vector3(0.09, 0.14, 0.30), Vector3(sx, by + 0.28, -0.14), C_IRON_DARK)
		_add_box(st_matte, Vector3(0.09, 0.14, 0.30), Vector3(sx, by - 0.28, -0.14), C_IRON_DARK)

	# Crimson plaque with brass border frame, corner rivets, and snow-dusted wooden cornice
	_add_box(st_matte, Vector3(1.66, 1.06, 0.08), Vector3(0.0, by, 0.02), C_CRIMSON_DARK)
	_add_box(st_brass, Vector3(1.80, 1.20, 0.055), Vector3(0.0, by, 0.0), C_BRASS_MID)
	_add_box(st_wood, Vector3(1.88, 0.09, 0.18), Vector3(0.0, by + 0.62, 0.04), C_WOOD_DARK)
	_add_box(st_matte, Vector3(1.84, 0.05, 0.15), Vector3(0.0, by + 0.685, 0.04), C_SNOW_HI)
	for sx: float in [-0.76, 0.76]:
		for sy: float in [-0.45, 0.45]:
			_add_box(st_brass, Vector3(0.05, 0.05, 0.03), Vector3(sx, by + sy, 0.065), C_BRASS_HI)

	# Warm hooded bracket lantern right above the board
	_add_box(st_matte, Vector3(0.05, 0.05, 0.36), Vector3(0.0, by + 0.82, 0.12), C_IRON_DARK)
	_add_box(st_brass, Vector3(0.18, 0.04, 0.18), Vector3(0.0, by + 0.78, 0.27), C_BRASS_HI)
	_add_box(st_glow, Vector3(0.11, 0.12, 0.11), Vector3(0.0, by + 0.70, 0.27), C_FIRE_GLOW)

	var mesh := ArrayMesh.new()
	_commit_surface(mesh, st_wood, _wood_mat())
	_commit_surface(mesh, st_matte, _matte_vertex_mat())
	_commit_surface(mesh, st_brass, _brass_vertex_mat())
	_commit_surface(mesh, st_glow, _glow_mat(C_FIRE_GLOW, 3.0))

	var mi := MeshInstance3D.new()
	mi.name = "BoardMesh"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sign_root.add_child(mi)

	var font := _load_sign_font()
	_title_label = Label3D.new()
	_title_label.name = "TitleLabel"
	_title_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	if font != null:
		_title_label.font = font
	_title_label.font_size = 56
	_title_label.pixel_size = 0.0031
	_title_label.position = Vector3(0.0, by + 0.34, 0.07)
	_title_label.modulate = C_BRASS_HI
	_title_label.outline_size = 0
	_title_label.shaded = false
	_title_label.double_sided = false
	_title_label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sign_root.add_child(_title_label)

	_rate_label = Label3D.new()
	_rate_label.name = "RateLabel"
	_rate_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	if font != null:
		_rate_label.font = font
	_rate_label.font_size = 44
	_rate_label.pixel_size = 0.0026
	_rate_label.width = 620.0
	_rate_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rate_label.position = Vector3(0.0, by - 0.14, 0.07)
	_rate_label.modulate = C_CREAM
	_rate_label.outline_size = 0
	_rate_label.shaded = false
	_rate_label.double_sided = false
	_rate_label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sign_root.add_child(_rate_label)

	_refresh_sign_text()


# ------------------------------------------------------------------ 4. Steam & Spark FX

func _build_fx() -> void:
	var puff_mesh := _puff_mesh(0.28, Color(0.94, 0.93, 0.98, 0.56))
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.45))
	grow.add_point(Vector2(0.55, 1.35))
	grow.add_point(Vector2(1.0, 0.0))

	# Continuous gentle warm steam rising out of the tall chimney
	_idle_steam = CPUParticles3D.new()
	_idle_steam.name = "ChimneySteam"
	_idle_steam.position = Vector3(0.58, 3.88, -0.52)
	_idle_steam.emitting = true
	_idle_steam.amount = 14
	_idle_steam.lifetime = 2.6
	_idle_steam.local_coords = false
	_idle_steam.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_idle_steam.emission_sphere_radius = 0.14
	_idle_steam.direction = Vector3(0.0, 1.0, 0.15)
	_idle_steam.spread = 18.0
	_idle_steam.gravity = Vector3(0.0, 0.55, 0.0)
	_idle_steam.initial_velocity_min = 0.7
	_idle_steam.initial_velocity_max = 1.25
	_idle_steam.damping_min = 0.35
	_idle_steam.damping_max = 0.7
	_idle_steam.scale_amount_min = 0.8
	_idle_steam.scale_amount_max = 1.45
	_idle_steam.scale_amount_curve = grow
	_idle_steam.mesh = puff_mesh
	add_child(_idle_steam)

	# Big one-shot steam cloud billowing from hopper & chimney when snow is loaded
	_burst_steam = CPUParticles3D.new()
	_burst_steam.name = "LoadSteam"
	_burst_steam.position = Vector3(-0.44, 1.45, 0.16)
	_burst_steam.emitting = false
	_burst_steam.one_shot = true
	_burst_steam.amount = 20
	_burst_steam.lifetime = 1.65
	_burst_steam.explosiveness = 0.82
	_burst_steam.local_coords = false
	_burst_steam.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_burst_steam.emission_box_extents = Vector3(0.45, 0.10, 0.35)
	_burst_steam.direction = Vector3(0.0, 1.0, 0.25)
	_burst_steam.spread = 32.0
	_burst_steam.gravity = Vector3(0.0, 1.1, 0.0)
	_burst_steam.initial_velocity_min = 1.2
	_burst_steam.initial_velocity_max = 2.4
	_burst_steam.damping_min = 0.9
	_burst_steam.damping_max = 1.6
	_burst_steam.scale_amount_min = 0.85
	_burst_steam.scale_amount_max = 1.5
	_burst_steam.scale_amount_curve = grow
	_burst_steam.mesh = puff_mesh
	add_child(_burst_steam)

	# Warm golden sparks popping out on payout
	_burst_sparks = CPUParticles3D.new()
	_burst_sparks.name = "LoadSparks"
	_burst_sparks.position = Vector3(0.05, 1.35, 0.35)
	_burst_sparks.emitting = false
	_burst_sparks.one_shot = true
	_burst_sparks.amount = 22
	_burst_sparks.lifetime = 0.9
	_burst_sparks.explosiveness = 0.92
	_burst_sparks.local_coords = false
	_burst_sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_burst_sparks.emission_sphere_radius = 0.25
	_burst_sparks.direction = Vector3(0.0, 1.0, 0.4)
	_burst_sparks.spread = 48.0
	_burst_sparks.gravity = Vector3(0.0, -5.2, 0.0)
	_burst_sparks.initial_velocity_min = 1.8
	_burst_sparks.initial_velocity_max = 3.8
	_burst_sparks.scale_amount_min = 0.6
	_burst_sparks.scale_amount_max = 1.15
	var hot := Gradient.new()
	hot.set_color(0, Color("f8e09a"))
	hot.set_color(1, Color(0.94, 0.45, 0.14, 0.0))
	_burst_sparks.color_ramp = hot
	var spark := BoxMesh.new()
	spark.size = Vector3.ONE * 0.045
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.vertex_color_use_as_albedo = true
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.emission_enabled = true
	sm.emission = C_FIRE_GLOW
	spark.material = sm
	_burst_sparks.mesh = spark
	add_child(_burst_sparks)


func _build_collision() -> void:
	# Walk-only collision keeps players from clipping into the hopper/boiler without affecting machine paths.
	var body := StaticBody3D.new()
	body.name = "Collision"
	body.collision_layer = WALK_ONLY_LAYER
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.34, 2.6, 1.56)
	cs.shape = box
	cs.position = Vector3(0.0, 1.3, -0.08)
	body.add_child(cs)
	add_child(body)


# ------------------------------------------------------------------ helpers & materials

func _load_sign_font() -> Font:
	if ResourceLoader.exists(SIGN_FONT_PATH):
		var r = load(SIGN_FONT_PATH)
		if r is Font:
			return r
	var f := FontFile.new()
	if f.load_dynamic_font(SIGN_FONT_PATH) == OK:
		return f
	return UiStyle.text("bold")


func _puff_mesh(sz: float, col: Color) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(sz, sz)
	var pm := StandardMaterial3D.new()
	pm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.albedo_color = col
	pm.albedo_texture = _puff_texture()
	pm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	q.material = pm
	return q


func _puff_texture() -> ImageTexture:
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			var d := Vector2(x - 7.5, y - 7.5).length() / 7.5
			var a := 0.0 if d > 1.0 else (1.0 if d < 0.55 else 0.6)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)


func _matte_vertex_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.90
	return m


func _brass_vertex_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.metallic = 0.58
	m.roughness = 0.38
	return m


func _glow_mat(col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	m.roughness = 0.45
	return m


func _wood_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.95
	if ResourceLoader.exists(WOOD_TEX_PATH):
		m.albedo_texture = load(WOOD_TEX_PATH)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	return m


func _commit_surface(mesh: ArrayMesh, st: SurfaceTool, mat: Material) -> void:
	var idx := mesh.get_surface_count()
	st.commit(mesh)
	mesh.surface_set_material(idx, mat)


func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color, uv_scale := 1.0) -> void:
	var n := (c - a).cross(b - a).normalized()
	st.set_normal(n)
	st.set_color(col)
	for p in [a, b, c]:
		st.set_uv(Vector2(p.x + p.z, p.y) * uv_scale)
		st.add_vertex(p)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, uv_scale := 1.0) -> void:
	_tri(st, a, b, c, col, uv_scale)
	_tri(st, a, c, d, col, uv_scale)


func _add_box(st: SurfaceTool, size: Vector3, pos: Vector3, col: Color) -> void:
	_add_box_xf(st, size, Transform3D(Basis.IDENTITY, pos), col)


func _add_box_xf(st: SurfaceTool, size: Vector3, xf: Transform3D, col: Color) -> void:
	var h := size * 0.5
	var v := [
		xf * Vector3(-h.x, -h.y, -h.z),
		xf * Vector3(h.x, -h.y, -h.z),
		xf * Vector3(h.x, h.y, -h.z),
		xf * Vector3(-h.x, h.y, -h.z),
		xf * Vector3(-h.x, -h.y, h.z),
		xf * Vector3(h.x, -h.y, h.z),
		xf * Vector3(h.x, h.y, h.z),
		xf * Vector3(-h.x, h.y, h.z),
	]
	_quad(st, v[4], v[7], v[6], v[5], col)   # +Z
	_quad(st, v[1], v[2], v[3], v[0], col)   # -Z
	_quad(st, v[5], v[6], v[2], v[1], col)   # +X
	_quad(st, v[0], v[3], v[7], v[4], col)   # -X
	_quad(st, v[3], v[2], v[6], v[7], col)   # +Y
	_quad(st, v[0], v[4], v[5], v[1], col)   # -Y


func _add_hopper_funnel(st_brass: SurfaceTool, st_matte: SurfaceTool, base: Vector3,
		bw: float, bl: float, tw: float, tl: float, h: float) -> void:
	var y0 := base.y
	var y1 := base.y + h
	var v := [
		Vector3(base.x - bw, y0, base.z - bl), Vector3(base.x + bw, y0, base.z - bl),
		Vector3(base.x + tw, y1, base.z - tl), Vector3(base.x - tw, y1, base.z - tl),
		Vector3(base.x - bw, y0, base.z + bl), Vector3(base.x + bw, y0, base.z + bl),
		Vector3(base.x + tw, y1, base.z + tl), Vector3(base.x - tw, y1, base.z + tl),
	]
	# Outer brass flared funnel walls
	_quad(st_brass, v[4], v[7], v[6], v[5], C_BRASS_MID)   # +Z front
	_quad(st_brass, v[1], v[2], v[3], v[0], C_BRASS)       # -Z back
	_quad(st_brass, v[5], v[6], v[2], v[1], C_BRASS)       # +X
	_quad(st_brass, v[0], v[3], v[7], v[4], C_BRASS_MID)   # -X
	# Inner dark steel hopper walls + floor (reversed winding so inside is visible looking down)
	var ins := 0.05
	var iv := [
		Vector3(base.x - bw + ins, y0 + 0.08, base.z - bl + ins), Vector3(base.x + bw - ins, y0 + 0.08, base.z - bl + ins),
		Vector3(base.x + tw - ins, y1, base.z - tl + ins), Vector3(base.x - tw + ins, y1, base.z - tl + ins),
		Vector3(base.x - bw + ins, y0 + 0.08, base.z + bl - ins), Vector3(base.x + bw - ins, y0 + 0.08, base.z + bl - ins),
		Vector3(base.x + tw - ins, y1, base.z + tl - ins), Vector3(base.x - tw + ins, y1, base.z + tl - ins),
	]
	_quad(st_matte, iv[5], iv[6], iv[7], iv[4], C_IRON_DARK)
	_quad(st_matte, iv[0], iv[3], iv[2], iv[1], C_IRON_DARK)
	_quad(st_matte, iv[1], iv[2], iv[6], iv[5], C_IRON_DARK)
	_quad(st_matte, iv[4], iv[7], iv[3], iv[0], C_IRON_DARK)
	_quad(st_matte, iv[4], iv[5], iv[1], iv[0], C_INK)


func _add_cyl(st: SurfaceTool, r_top: float, r_bot: float, height: float, segs: int, xf: Transform3D, col: Color) -> void:
	var hy := height * 0.5
	var top_c := xf * Vector3(0.0, hy, 0.0)
	var bot_c := xf * Vector3(0.0, -hy, 0.0)
	var top_r: Array[Vector3] = []
	var bot_r: Array[Vector3] = []
	for i in segs:
		var a := TAU * float(i) / float(segs)
		top_r.append(xf * Vector3(cos(a) * r_top, hy, sin(a) * r_top))
		bot_r.append(xf * Vector3(cos(a) * r_bot, -hy, sin(a) * r_bot))
	for i in segs:
		var j := (i + 1) % segs
		_quad(st, bot_r[j], top_r[j], top_r[i], bot_r[i], col)
		_tri(st, top_c, top_r[i], top_r[j], col)
		_tri(st, bot_c, bot_r[j], bot_r[i], col)
