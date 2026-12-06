class_name Karaganda
extends Node3D
## Karaganda & Kazakhstan town landmarks built from simple low-poly geometry and existing assets:
##   1) A cozy "Қарағанды" sign plaque mounted on the east square house (House3_house_b).
##   2) Distant low-poly silhouettes of Karaganda terrikony (coal spoil tips) on the NNE horizon.
##   3) A wooden-and-iron coal minecart on short rails with a glowing brass miner's lamp beside the house.

const SIGN_FONT_PATH := "res://ui/fonts/PTSerif-Bold.ttf"
const WOOD_TEX_PATH := "res://assets/textures/wood_planks.png"
const WALK_ONLY_LAYER := 32

# Palette colors from tools/palette.hex
const C_COAL_DARK := Color("17131c")
const C_COAL_MID := Color("241c2b")
const C_COAL_LIGHT := Color("33283a")
const C_COAL_RIM := Color("46384a")
const C_STEEL_DARK := Color("4d4f5c")
const C_STEEL_LIGHT := Color("72758a")
const C_WOOD_DARK := Color("55331f")
const C_WOOD_MID := Color("8c5a33")
const C_WOOD_WARM := Color("a87444")
const C_WOOD_LIGHT := Color("c4935e")
const C_STEEL_BRIGHT := Color("9a9db0")
const C_CRIMSON_DARK := Color("6e1620")
const C_CRIMSON := Color("8f1f29")
const C_BRASS_DARK := Color("96691c")
const C_BRASS := Color("dca93a")
const C_BRASS_HI := Color("f0c85a")
const C_CREAM := Color("f6e6cf")
const C_SNOW_SHADE := Color("7f89bd")
const C_SNOW_LIGHT := Color("a9b3dc")
const C_LAMP_GLOW := Color("ffb84d")

# House3_house_b sits at (24, 0, -8) facing -X; its flat front wall is at x = 22.72.
const SIGN_POS := Vector3(22.64, 3.18, -8.0)
const SIGN_YAW_DEG := -90.0

# Tucked cleanly beside House3_house_b's front-south corner, angled three-quarters toward the square.
const CART_POS := Vector3(20.2, 0.0, -4.4)
const CART_YAW_DEG := -34.0

# Distant NNE horizon behind the workshop & clock tower, where EnvMountainsMid dips to 3-5 deg.
const TERRIKONY := [
	{"pos": Vector3(90.0, -6.0, -214.0), "base_r": 54.0, "top_r": 4.2, "h": 84.0, "sides": 11, "tilt": Vector2(4.0, -2.5), "seed": 101},
	{"pos": Vector3(114.0, -6.0, -188.0), "base_r": 44.0, "top_r": 3.2, "h": 66.0, "sides": 10, "tilt": Vector2(-3.0, 2.0), "seed": 202},
	{"pos": Vector3(64.0, -6.0, -228.0), "base_r": 42.0, "top_r": 12.5, "h": 62.0, "sides": 10, "tilt": Vector2(2.0, 1.5), "seed": 303},
	{"pos": Vector3(138.0, -6.0, -178.0), "base_r": 36.0, "top_r": 7.5, "h": 48.0, "sides": 9, "tilt": Vector2(-2.0, -1.5), "seed": 404},
]


func build() -> void:
	_build_terrikony()
	_build_sign()
	_build_minecart()


# ------------------------------------------------------------------ 1. Horizon Terrikony

func _build_terrikony() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for spec in TERRIKONY:
		_emit_terrikon(st, spec)
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mesh.surface_set_material(0, mat)

	var mi := MeshInstance3D.new()
	mi.name = "Terrikony"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_to_group("scenery", true)
	add_child(mi)


func _emit_terrikon(st: SurfaceTool, spec: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(spec["seed"])
	var pos: Vector3 = spec["pos"]
	var base_r: float = spec["base_r"]
	var top_r: float = spec["top_r"]
	var h: float = spec["h"]
	var sides: int = spec["sides"]
	var tilt: Vector2 = spec["tilt"]
	# Profile (height fraction, radius blend from base_r to top_r): steep straight spoil-heap flanks.
	var profile := [
		[0.0, 0.0],
		[0.32, 0.30],
		[0.68, 0.67],
		[1.0, 1.0],
	]
	var rings: Array = []
	var phase := rng.randf() * TAU
	for ri in profile.size():
		var hf: float = profile[ri][0]
		var rf: float = profile[ri][1]
		var r_nom := lerpf(base_r, top_r, rf)
		var ring: Array[Vector3] = []
		for si in sides:
			var a := phase + TAU * float(si) / float(sides)
			var r_jit := 1.0 + (rng.randf_range(-0.06, 0.06) if ri > 0 else rng.randf_range(-0.03, 0.03))
			var y_jit := rng.randf_range(-0.025, 0.025) * h if ri > 0 and ri < profile.size() - 1 else 0.0
			if ri == profile.size() - 1:
				y_jit = rng.randf_range(-0.015, 0.015) * h
			var rx := cos(a) * r_nom * r_jit + tilt.x * hf
			var rz := sin(a) * r_nom * r_jit + tilt.y * hf
			ring.append(pos + Vector3(rx, h * hf + y_jit, rz))
		rings.append(ring)

	var moon_dir := Vector3(0.424, 0.53, -0.734).normalized()
	for ri in rings.size() - 1:
		var r0: Array[Vector3] = rings[ri]
		var r1: Array[Vector3] = rings[ri + 1]
		for si in sides:
			var s2 := (si + 1) % sides
			var a: Vector3 = r0[si]
			var b: Vector3 = r0[s2]
			var c: Vector3 = r1[s2]
			var d: Vector3 = r1[si]
			var col_a := _terrikon_color(b, c, d, ri, rings.size() - 1, moon_dir, rng)
			var col_b := _terrikon_color(b, d, a, ri, rings.size() - 1, moon_dir, rng)
			_tri(st, b, c, d, col_a)
			_tri(st, b, d, a, col_b)

	# Flat or slightly irregular truncated cap on top of the spoil tip
	var top_ring: Array[Vector3] = rings[rings.size() - 1]
	var center := Vector3.ZERO
	for p in top_ring:
		center += p
	center /= float(sides)
	center.y += rng.randf_range(0.3, 1.4)
	for si in sides:
		var s2 := (si + 1) % sides
		var cap_col := C_SNOW_SHADE.lerp(C_COAL_RIM, rng.randf_range(0.35, 0.7))
		_tri(st, center, top_ring[si], top_ring[s2], cap_col)


func _terrikon_color(a: Vector3, b: Vector3, c: Vector3, ring_idx: int, max_ring: int, moon_dir: Vector3, rng: RandomNumberGenerator) -> Color:
	var n := (c - a).cross(b - a).normalized()
	if n.y < 0.0:
		n = -n
	var hf := float(ring_idx) / float(maxi(1, max_ring))
	# Dark coal-plum body, subtly darker toward the summit and slightly bluer near the snowy foot.
	var palette := [C_COAL_DARK, C_COAL_MID, C_COAL_LIGHT, C_COAL_RIM]
	var base: Color = palette[clampi(int(rng.randf() * 3.0) + (0 if hf > 0.5 else 1), 0, palette.size() - 1)]
	if ring_idx == 0:
		base = base.lerp(C_STEEL_DARK, 0.25)
	# Occasional windblown snow streak on gentler upper moon-facing facets.
	var moon_facing := n.dot(moon_dir)
	if (ring_idx == 0 and rng.randf() < 0.22) or (moon_facing > 0.35 and n.y > 0.58 and rng.randf() < 0.35):
		return base.lerp(C_SNOW_SHADE, rng.randf_range(0.45, 0.72))
	return base


# ------------------------------------------------------------------ 2. Cozy "Қарағанды" Sign

func _build_sign() -> void:
	var root := Node3D.new()
	root.name = "KaragandaSign"
	root.position = SIGN_POS
	root.rotation_degrees.y = SIGN_YAW_DEG
	add_child(root)

	var st_matte := SurfaceTool.new()
	st_matte.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_brass := SurfaceTool.new()
	st_brass.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_glow := SurfaceTool.new()
	st_glow.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Crimson plaque body + stepped dark-wood cornice + iron wall brackets
	_add_box(st_matte, Vector3(2.56, 0.64, 0.09), Vector3(0.0, 0.0, 0.0), C_CRIMSON_DARK)
	_add_box(st_matte, Vector3(2.86, 0.09, 0.14), Vector3(0.0, 0.41, 0.01), C_WOOD_DARK)
	_add_box(st_matte, Vector3(2.80, 0.07, 0.12), Vector3(0.0, -0.40, 0.0), C_WOOD_DARK)
	# Subtle snow dusting cap on the top cornice so it belongs outdoors
	_add_box(st_matte, Vector3(2.82, 0.05, 0.13), Vector3(0.0, 0.47, 0.01), C_SNOW_LIGHT)
	for sx: float in [-0.95, 0.95]:
		_add_box(st_matte, Vector3(0.09, 0.14, 0.22), Vector3(sx, 0.16, -0.10), C_COAL_MID)
		_add_box(st_matte, Vector3(0.09, 0.14, 0.22), Vector3(sx, -0.16, -0.10), C_COAL_MID)

	# Brass border frame, corner rivets, and top diamond crest
	_add_box(st_brass, Vector3(2.74, 0.78, 0.06), Vector3(0.0, 0.0, -0.025), C_BRASS)
	for sx: float in [-1.18, 1.18]:
		for sy: float in [-0.24, 0.24]:
			_add_box(st_brass, Vector3(0.055, 0.055, 0.03), Vector3(sx, sy, 0.05), C_BRASS_HI)
	_add_box_xf(st_brass, Vector3(0.14, 0.14, 0.05), Transform3D(Basis(Vector3.BACK, PI * 0.25), Vector3(0.0, 0.49, 0.06)), C_BRASS_HI)

	# Tiny warm hooded bracket lantern above the sign (emissive glow only, zero OmniLight3D)
	_add_box(st_matte, Vector3(0.05, 0.05, 0.42), Vector3(0.0, 0.74, 0.12), C_COAL_MID)
	_add_box(st_matte, Vector3(0.18, 0.04, 0.18), Vector3(0.0, 0.69, 0.30), C_COAL_DARK)
	_add_box(st_matte, Vector3(0.14, 0.04, 0.14), Vector3(0.0, 0.49, 0.30), C_COAL_DARK)
	for cx: float in [-0.06, 0.06]:
		for cz: float in [-0.06, 0.06]:
			_add_box(st_brass, Vector3(0.02, 0.18, 0.02), Vector3(cx, 0.59, 0.30 + cz), C_BRASS)
	_add_box(st_glow, Vector3(0.10, 0.16, 0.10), Vector3(0.0, 0.59, 0.30), C_LAMP_GLOW)

	var mesh := ArrayMesh.new()
	_commit_surface(mesh, st_matte, _matte_vertex_mat())
	_commit_surface(mesh, st_brass, _brass_vertex_mat())
	_commit_surface(mesh, st_glow, _glow_mat(3.0))

	var mi := MeshInstance3D.new()
	mi.name = "Board"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)

	var lbl := Label3D.new()
	lbl.name = "SignText"
	lbl.text = "Қарағанды"
	lbl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	var font := _load_sign_font()
	if font != null:
		lbl.font = font
	lbl.font_size = 64
	lbl.pixel_size = 0.0058
	lbl.position = Vector3(0.0, 0.0, 0.055)
	lbl.modulate = C_CREAM
	lbl.outline_size = 4
	lbl.outline_modulate = Color("3b2418")
	lbl.shaded = false
	lbl.double_sided = false
	lbl.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	lbl.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	root.add_child(lbl)


func _load_sign_font() -> Font:
	if ResourceLoader.exists(SIGN_FONT_PATH):
		var r = load(SIGN_FONT_PATH)
		if r is Font:
			return r
	var f := FontFile.new()
	if f.load_dynamic_font(SIGN_FONT_PATH) == OK:
		return f
	return UiStyle.text("bold")


# ------------------------------------------------------------------ 3. Coal Minecart & Miner's Lamp

func _build_minecart() -> void:
	var root := Node3D.new()
	root.name = "CoalMinecart"
	root.position = CART_POS
	root.rotation_degrees.y = CART_YAW_DEG
	add_child(root)

	var st_wood := SurfaceTool.new()
	st_wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_metal := SurfaceTool.new()
	st_metal.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_brass := SurfaceTool.new()
	st_brass.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_glow := SurfaceTool.new()
	st_glow.begin(Mesh.PRIMITIVE_TRIANGLES)

	# --- Timber mine-track crib base (y = 0..0.34) so rails and flanged wheels stay proud above snowdrifts
	var deck := 0.34
	_add_box(st_wood, Vector3(1.48, 0.14, 2.48), Vector3(0.0, 0.07, 0.0), C_WOOD_DARK)
	_add_box(st_wood, Vector3(1.38, 0.14, 2.38), Vector3(0.0, 0.21, 0.0), C_WOOD_MID)
	_add_box(st_metal, Vector3(1.34, 0.06, 2.34), Vector3(0.0, 0.31, 0.0), C_COAL_LIGHT)
	for i in 5:
		var z := -0.96 + float(i) * 0.48
		_add_box(st_wood, Vector3(1.22, 0.09, 0.17), Vector3(0.0, deck + 0.045, z), C_WOOD_WARM)
	for sx: float in [-0.36, 0.36]:
		_add_box(st_metal, Vector3(0.065, 0.075, 2.26), Vector3(sx, deck + 0.125, 0.0), C_STEEL_BRIGHT)
		_add_box(st_metal, Vector3(0.10, 0.025, 2.26), Vector3(sx, deck + 0.095, 0.0), C_STEEL_DARK)
	# Stop chock at the rear of the rail stub
	_add_box(st_wood, Vector3(0.96, 0.18, 0.13), Vector3(0.0, deck + 0.19, -1.04), C_WOOD_WARM)
	for sx: float in [-0.36, 0.36]:
		_add_box(st_metal, Vector3(0.09, 0.19, 0.17), Vector3(sx, deck + 0.19, -1.04), C_STEEL_DARK)

	# --- Minecart undercarriage: 4 flanged steel wheels, axles, and chassis beams
	for sz: float in [-0.40, 0.40]:
		_add_cyl(st_metal, 0.04, 0.04, 0.90, 6, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0.0, deck + 0.30, sz)), C_STEEL_DARK)
		for sx: float in [-0.36, 0.36]:
			var sgn := 1.0 if sx > 0.0 else -1.0
			# Wheel tread
			_add_cyl(st_metal, 0.155, 0.155, 0.075, 8, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(sx, deck + 0.30, sz)), C_STEEL_LIGHT)
			# Inner rail flange
			_add_cyl(st_metal, 0.19, 0.19, 0.025, 8, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(sx - sgn * 0.04, deck + 0.30, sz)), C_STEEL_DARK)
			# Brass axle hubcap
			_add_cyl(st_brass, 0.06, 0.06, 0.04, 6, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(sx + sgn * 0.048, deck + 0.30, sz)), C_BRASS_HI)

	# Chassis beams
	for sx: float in [-0.30, 0.30]:
		_add_box(st_metal, Vector3(0.08, 0.08, 1.34), Vector3(sx, deck + 0.40, 0.0), C_STEEL_DARK)
	for sz: float in [-0.62, 0.62]:
		_add_box(st_metal, Vector3(0.80, 0.09, 0.08), Vector3(0.0, deck + 0.40, sz), C_STEEL_LIGHT)

	# --- Flared trapezoidal timber tub (wider at top than bottom)
	var bw := 0.35   # bottom half-width
	var bl := 0.55   # bottom half-length
	var tw := 0.49   # top half-width
	var tl := 0.69   # top half-length
	var y0 := deck + 0.44
	var y1 := deck + 1.00
	_add_frustum_box(st_wood, bw, bl, tw, tl, y0, y1, C_WOOD_LIGHT)
	# Dark bed inside the tub so gaps between coal lumps look deep
	_add_box(st_metal, Vector3(tw * 1.88, 0.06, tl * 1.88), Vector3(0.0, y1 - 0.12, 0.0), C_COAL_DARK)

	# Iron rim frame along the top lip of the tub
	_add_box(st_metal, Vector3(tw * 2.08, 0.065, 0.075), Vector3(0.0, y1, tl), C_STEEL_DARK)
	_add_box(st_metal, Vector3(tw * 2.08, 0.065, 0.075), Vector3(0.0, y1, -tl), C_STEEL_DARK)
	_add_box(st_metal, Vector3(0.075, 0.065, tl * 2.08), Vector3(tw, y1, 0.0), C_STEEL_DARK)
	_add_box(st_metal, Vector3(0.075, 0.065, tl * 2.08), Vector3(-tw, y1, 0.0), C_STEEL_DARK)

	# Iron side reinforcement ribs and brass rivets (matching the sloped side walls)
	var side_angle := atan2(tw - bw, y1 - y0)
	for sx: float in [-1.0, 1.0]:
		var mx := lerpf(bw, tw, 0.5) * sx
		var my := lerpf(y0, y1, 0.5)
		var rib_h := Vector2(tw - bw, y1 - y0).length() + 0.02
		var bas := Basis(Vector3.BACK, -sx * side_angle)
		for sz: float in [-0.46, 0.0, 0.46]:
			_add_box_xf(st_metal, Vector3(0.05, rib_h, 0.07), Transform3D(bas, Vector3(mx + sx * 0.015, my, sz)), C_STEEL_DARK)
			_add_box_xf(st_brass, Vector3(0.035, 0.04, 0.04), Transform3D(bas, Vector3(mx + sx * 0.042, my + 0.14, sz)), C_BRASS_HI)
			_add_box_xf(st_brass, Vector3(0.035, 0.04, 0.04), Transform3D(bas, Vector3(mx + sx * 0.042, my - 0.14, sz)), C_BRASS_HI)

	# Cozy crimson front plate + brass trim on the front face (+Z)
	var end_angle := atan2(tl - bl, y1 - y0)
	var front_bas := Basis(Vector3.RIGHT, end_angle)
	var fz := lerpf(bl, tl, 0.52) + 0.02
	var fy := lerpf(y0, y1, 0.52)
	_add_box_xf(st_metal, Vector3(0.48, 0.24, 0.04), Transform3D(front_bas, Vector3(0.0, fy, fz)), C_CRIMSON)
	_add_box_xf(st_brass, Vector3(0.55, 0.30, 0.022), Transform3D(front_bas, Vector3(0.0, fy, fz - 0.01)), C_BRASS_HI)
	# Push handle bar on the front end
	_add_box(st_metal, Vector3(0.58, 0.045, 0.045), Vector3(0.0, deck + 0.91, tl + 0.16), C_STEEL_BRIGHT)
	for sx: float in [-0.27, 0.27]:
		_add_box(st_metal, Vector3(0.045, 0.045, 0.18), Vector3(sx, deck + 0.91, tl + 0.07), C_STEEL_DARK)

	# --- Heaped faceted Karaganda coal chunks overflowing the tub
	var rng := RandomNumberGenerator.new()
	rng.seed = 1934  # year Karaganda became a city
	var chunks := [
		[Vector3(0.0, deck + 1.14, 0.0), 0.31],
		[Vector3(-0.22, deck + 1.05, 0.24), 0.24],
		[Vector3(0.24, deck + 1.07, 0.18), 0.25],
		[Vector3(-0.24, deck + 1.06, -0.22), 0.25],
		[Vector3(0.20, deck + 1.04, -0.26), 0.23],
		[Vector3(0.0, deck + 1.03, 0.44), 0.22],
		[Vector3(0.02, deck + 1.02, -0.45), 0.21],
		[Vector3(-0.30, deck + 1.00, 0.02), 0.20],
		[Vector3(0.31, deck + 1.01, -0.04), 0.19],
		[Vector3(-0.10, deck + 1.21, -0.10), 0.19],
		[Vector3(0.14, deck + 1.19, 0.08), 0.18],
		[Vector3(-0.18, deck + 0.99, 0.45), 0.17],
		[Vector3(0.22, deck + 0.98, 0.42), 0.16],
		[Vector3(-0.18, deck + 0.98, -0.44), 0.17],
		[Vector3(0.20, deck + 0.98, -0.42), 0.16],
	]
	for ch in chunks:
		_add_coal_chunk(st_metal, ch[0], float(ch[1]), rng)

	# --- Miner's lamp (Davy safety lamp) hanging from a timber post beside the front-right rail corner
	var px := 0.80
	var pz := 0.56
	var post_h := deck + 1.56
	_add_box(st_wood, Vector3(0.14, post_h, 0.14), Vector3(px, post_h * 0.5, pz), C_WOOD_MID)
	_add_box(st_wood, Vector3(0.24, 0.16, 0.24), Vector3(px, 0.08, pz), C_WOOD_DARK)
	# Snow cap on top of the post
	_add_box(st_metal, Vector3(0.16, 0.045, 0.16), Vector3(px, post_h + 0.02, pz), C_SNOW_LIGHT)
	# Forged iron hook arm sticking out over the front-right corner
	_add_box(st_metal, Vector3(0.055, 0.055, 0.42), Vector3(px, post_h - 0.08, pz + 0.18), C_STEEL_DARK)
	_add_box_xf(st_metal, Vector3(0.045, 0.28, 0.045), Transform3D(Basis(Vector3.RIGHT, PI * 0.25), Vector3(px, post_h - 0.21, pz + 0.10)), C_STEEL_DARK)

	var lx := px
	var lz := pz + 0.35
	var ly := post_h - 0.38
	# Brass hanging bail & chain link
	_add_box(st_brass, Vector3(0.035, 0.10, 0.035), Vector3(lx, ly + 0.23, lz), C_BRASS_DARK)
	# Miner's lamp top bonnet & chimney
	_add_cyl(st_brass, 0.04, 0.09, 0.085, 8, Transform3D(Basis.IDENTITY, Vector3(lx, ly + 0.15, lz)), C_BRASS_DARK)
	_add_cyl(st_brass, 0.12, 0.12, 0.032, 8, Transform3D(Basis.IDENTITY, Vector3(lx, ly + 0.095, lz)), C_BRASS_HI)
	# Glowing amber safety-lamp glass cylinder
	_add_cyl(st_glow, 0.08, 0.08, 0.17, 8, Transform3D(Basis.IDENTITY, Vector3(lx, ly, lz)), C_LAMP_GLOW)
	# 4 vertical brass protective bars around the glass
	for k in 4:
		var a := PI * 0.25 + float(k) * PI * 0.5
		_add_box(st_brass, Vector3(0.02, 0.19, 0.02), Vector3(lx + cos(a) * 0.096, ly, lz + sin(a) * 0.096), C_BRASS_HI)
	# Heavy brass base tank
	_add_cyl(st_brass, 0.12, 0.13, 0.095, 8, Transform3D(Basis.IDENTITY, Vector3(lx, ly - 0.13, lz)), C_BRASS)

	var mesh := ArrayMesh.new()
	_commit_surface(mesh, st_wood, _wood_mat())
	_commit_surface(mesh, st_metal, _matte_vertex_mat())
	_commit_surface(mesh, st_brass, _brass_vertex_mat())
	_commit_surface(mesh, st_glow, _glow_mat(3.4))

	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)

	# Walk-only collision keeps the player from clipping through and clears ground snow under the rails & cart.
	var body := StaticBody3D.new()
	body.name = "Collision"
	body.collision_layer = WALK_ONLY_LAYER
	body.collision_mask = 0
	var cart_cs := CollisionShape3D.new()
	var cart_box := BoxShape3D.new()
	cart_box.size = Vector3(1.15, 1.55, 1.65)
	cart_cs.shape = cart_box
	cart_cs.position = Vector3(0.0, 0.775, 0.0)
	body.add_child(cart_cs)
	var rail_cs := CollisionShape3D.new()
	var rail_box := BoxShape3D.new()
	rail_box.size = Vector3(1.65, 0.42, 2.52)
	rail_cs.shape = rail_box
	rail_cs.position = Vector3(0.12, 0.21, -0.02)
	body.add_child(rail_cs)
	root.add_child(body)


# ------------------------------------------------------------------ materials & mesh helpers

func _matte_vertex_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.92
	return m


func _brass_vertex_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.metallic = 0.55
	m.roughness = 0.42
	return m


func _glow_mat(energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = C_LAMP_GLOW
	m.emission_enabled = true
	m.emission = C_LAMP_GLOW
	m.emission_energy_multiplier = energy
	m.roughness = 0.4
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
		var uv := Vector2(p.x + p.z, p.y) * uv_scale
		st.set_uv(uv)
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
	# Outward-facing clockwise winding for Godot front faces
	_quad(st, v[4], v[7], v[6], v[5], col)   # +Z
	_quad(st, v[1], v[2], v[3], v[0], col)   # -Z
	_quad(st, v[5], v[6], v[2], v[1], col)   # +X
	_quad(st, v[0], v[3], v[7], v[4], col)   # -X
	_quad(st, v[3], v[2], v[6], v[7], col)   # +Y
	_quad(st, v[0], v[4], v[5], v[1], col)   # -Y


func _add_frustum_box(st: SurfaceTool, bw: float, bl: float, tw: float, tl: float, y0: float, y1: float, col: Color) -> void:
	var v := [
		Vector3(-bw, y0, -bl), Vector3(bw, y0, -bl), Vector3(tw, y1, -tl), Vector3(-tw, y1, -tl),
		Vector3(-bw, y0, bl), Vector3(bw, y0, bl), Vector3(tw, y1, tl), Vector3(-tw, y1, tl),
	]
	_quad(st, v[4], v[7], v[6], v[5], col, 0.9)   # +Z
	_quad(st, v[1], v[2], v[3], v[0], col, 0.9)   # -Z
	_quad(st, v[5], v[6], v[2], v[1], col, 0.9)   # +X
	_quad(st, v[0], v[3], v[7], v[4], col, 0.9)   # -X
	_quad(st, v[0], v[4], v[5], v[1], col.darkened(0.25), 0.9)   # bottom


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


func _add_coal_chunk(st: SurfaceTool, center: Vector3, radius: float, rng: RandomNumberGenerator) -> void:
	var rot := Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU))
	var scale := Vector3(rng.randf_range(0.85, 1.3), rng.randf_range(0.65, 1.05), rng.randf_range(0.85, 1.25)) * radius
	var segs := 6
	var mid: Array[Vector3] = []
	for i in segs:
		var a := TAU * float(i) / float(segs)
		var r := rng.randf_range(0.8, 1.15)
		mid.append(center + rot * (Vector3(cos(a) * r, rng.randf_range(-0.18, 0.18), sin(a) * r) * scale))
	var apex_t := center + rot * (Vector3(rng.randf_range(-0.15, 0.15), 0.95, rng.randf_range(-0.15, 0.15)) * scale)
	var apex_b := center + rot * (Vector3(rng.randf_range(-0.15, 0.15), -0.85, rng.randf_range(-0.15, 0.15)) * scale)
	var tones := [C_COAL_DARK, C_COAL_MID, C_COAL_LIGHT, C_COAL_RIM, C_STEEL_DARK]
	for i in segs:
		var j := (i + 1) % segs
		var c1: Color = tones[rng.randi() % tones.size()]
		var c2: Color = tones[rng.randi() % 4]
		_tri(st, apex_t, mid[i], mid[j], c1)
		_tri(st, apex_b, mid[j], mid[i], c2)
