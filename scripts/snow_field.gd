class_name SnowField
extends Node3D

# 3-Layer Sculptural Snowfield (Soft Powder -> Packed Sapphire Drift -> Crystalline Frozen Crust)
const GRID_RES := 96
const WORLD_SIZE := 32.0
const HALF_SIZE := WORLD_SIZE * 0.5
const MAX_HEIGHT := 2.3

const TREE_POS := Vector3(0.0, 0.0, 0.0)
const SHOP_POS := Vector3(9.8, 0.0, 8.8)

# 4 unlit buried street lamps around the plaza that the player uncovers & illuminates!
const BURIED_LAMPS: Array[Vector3] = [
	Vector3(-9.5, 0.0, 9.5),
	Vector3(9.5, 0.0, -9.5),
	Vector3(-9.5, 0.0, -9.5),
	Vector3(-12.2, 0.0, 0.0),
]

signal gift_uncovered(item: Dictionary)
signal lamp_uncovered(lamp_idx: int)
signal gear_uncovered(pos: Vector3)
signal trap_triggered_at(pos: Vector3)
signal trap_disarmed_at(pos: Vector3)
signal ambush_triggered_at(pos: Vector3)

var heights := PackedFloat32Array()
var hardness := PackedFloat32Array() # 0.0 = soft powder, 0.5 = packed drift (tier 1), 1.0 = crystal crust (tier 2)
var wetness := PackedFloat32Array()
var ice_mask := PackedFloat32Array()
var ice_timer := PackedFloat32Array()
var _tex_bytes := PackedByteArray()

var _img: Image
var _tex: ImageTexture
var _mesh_inst: MeshInstance3D
var _mat: ShaderMaterial
var _dirty: bool = true
var _upload_accum: float = 0.0
var _blizzard_blend: float = 0.0
var _blizzard_sprinkle_cd: float = 0.0
var _initial_snow_sum: float = 1.0
var _current_snow_sum: float = 1.0

var gifts: Array[Dictionary] = []
var gears: Array[Dictionary] = []
var traps: Array[Dictionary] = [] # {"pos": Vector3, "state": "hidden"|"armed"|"disarmed"|"sprung"}
var ambushes: Array[Dictionary] = [] # {"pos": Vector3, "state": "buried"|"trembling"|"popped", "timer": float}
var lamp_lit_flags: Array[bool] = [false, false, false, false]


func _ready() -> void:
	var n := GRID_RES * GRID_RES
	heights.resize(n)
	hardness.resize(n)
	wetness.resize(n)
	ice_mask.resize(n)
	ice_timer.resize(n)
	_tex_bytes.resize(n * 4)

	_img = Image.create_empty(GRID_RES, GRID_RES, false, Image.FORMAT_RGBA8)
	_tex = ImageTexture.create_from_image(_img)

	_build_mesh()
	reset_mountain(1)


func _build_mesh() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(WORLD_SIZE, WORLD_SIZE)
	plane.subdivide_width = GRID_RES - 1
	plane.subdivide_depth = GRID_RES - 1

	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/snow_mountain.gdshader")
	_mat.set_shader_parameter("height_tex", _tex)
	_mat.set_shader_parameter("max_height", MAX_HEIGHT)
	_mat.set_shader_parameter("world_size", WORLD_SIZE)
	_mat.set_shader_parameter("grid_res", float(GRID_RES))
	_mat.set_shader_parameter("blizzard_gold", 0.0)
	if ResourceLoader.exists("res://assets/textures/tex_snow.png"):
		var stex := load("res://assets/textures/tex_snow.png") as Texture2D
		if stex != null:
			_mat.set_shader_parameter("snow_tex", stex)
			_mat.set_shader_parameter("has_snow_tex", true)

	_mesh_inst = MeshInstance3D.new()
	_mesh_inst.name = "SnowMountainMesh"
	_mesh_inst.mesh = plane
	_mesh_inst.material_override = _mat
	_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh_inst.custom_aabb = AABB(
		Vector3(-HALF_SIZE - 1.0, -1.0, -HALF_SIZE - 1.0),
		Vector3(WORLD_SIZE + 2.0, MAX_HEIGHT + 3.0, WORLD_SIZE + 2.0)
	)
	add_child(_mesh_inst)


func reset_mountain(night_num: int = 1) -> void:
	_initial_snow_sum = 0.0
	var night_depth := minf(1.25, 1.0 + float(night_num - 1) * 0.14)
	lamp_lit_flags = [false, false, false, false]

	for gz in range(GRID_RES):
		for gx in range(GRID_RES):
			var idx := gz * GRID_RES + gx
			var wp := grid_to_world(gx, gz)
			var dist_center := Vector2(wp.x, wp.z).length()
			var dist_spawn := Vector2(wp.x, wp.z - 12.2).length()
			var dist_shop := Vector2(wp.x - SHOP_POS.x, wp.z - SHOP_POS.z).length()

			var ring_wave := 0.36 + 0.24 * sin(wp.x * 0.36 + 0.5) * cos(wp.z * 0.35 - 0.3)
			var fine_waves := 0.11 * sin((wp.x - wp.z) * 0.62) + 0.07 * cos((wp.x + wp.z) * 0.85)
			var radial := clampf(1.0 - maxf(0.0, dist_center - 9.8) / 5.2, 0.0, 1.0)
			var ring_boost := exp(-pow((dist_center - 5.4) / 3.5, 2.0)) * 0.36
			var h := clampf((ring_wave + fine_waves + ring_boost) * radial * night_depth, 0.0, 0.94)

			# Pile cozy drifts right over the 4 unlit street lamps so player physically uncovers them!
			for lp in BURIED_LAMPS:
				var ld := Vector2(wp.x - lp.x, wp.z - lp.z).length()
				if ld < 2.6:
					h = maxf(h, (1.0 - ld / 2.6) * 0.58)

			if dist_spawn < 2.9:
				h *= clampf((dist_spawn - 1.5) / 1.4, 0.0, 1.0)
			if dist_center < 2.2:
				h *= clampf((dist_center - 1.35) / 0.85, 0.0, 1.0)
			if dist_shop < 3.4:
				h *= clampf((dist_shop - 2.2) / 1.2, 0.0, 1.0)
			if absf(wp.x) > 13.6 or absf(wp.z) > 13.6:
				h = 0.0

			# Assign natural 3-layer hardness zones:
			# - Near spawn (z > 6.5): soft powder (0.0) so Teaspoon feels breezy & welcoming!
			# - Mid plaza (dist_center 4.5..9.5): packed sapphire drift (0.52) -> invites Shovel & Scraper!
			# - Inner ring around Tree & north side (z < -2.0 or dist_center < 4.5): frozen crystal crust (0.95) -> rewards Lantern/Blower/Bulldozer!
			var hard := 0.0
			if wp.z < 5.8 and h > 0.25:
				hard = 0.52
			if (dist_center < 4.8 or wp.z < -3.5) and h > 0.32:
				hard = 0.95
			if night_num >= 2 and h > 0.30 and wp.z < 7.0:
				hard = maxf(hard, 0.55)

			heights[idx] = h
			hardness[idx] = hard
			wetness[idx] = 0.0
			ice_mask[idx] = 0.0
			ice_timer[idx] = 0.0
			_initial_snow_sum += h

	_initial_snow_sum = maxf(1.0, _initial_snow_sum)
	_current_snow_sum = _initial_snow_sum

	# 8 Christmas Easter-egg gifts (Frosty, Scrooge, Rudolph, Grinch, Polar Express, Krakatuk, Santa!)
	gifts = [
		{"id": "g1", "pos": Vector3(1.0, 0.0, 9.2),  "nuts": 55,  "color": Color(0.28, 0.62, 0.88), "label": "Шляпа Фрости", "found": false},
		{"id": "g2", "pos": Vector3(-4.4, 0.0, 7.4), "nuts": 85,  "color": Color(0.95, 0.74, 0.22), "label": "Монета Скруджа", "found": false},
		{"id": "g3", "pos": Vector3(5.0, 0.0, 4.2),  "nuts": 115, "color": Color(0.92, 0.16, 0.22), "label": "Красный нос Рудольфа", "found": false},
		{"id": "g4", "pos": Vector3(-6.2, 0.0, 0.8), "nuts": 150, "color": Color(0.28, 0.76, 0.34), "label": "Украденная звезда Гринча", "found": false},
		{"id": "g5", "pos": Vector3(6.2, 0.0, -3.0), "nuts": 195, "color": Color(0.92, 0.78, 0.32), "label": "Колокольчик Полярного Экспресса", "found": false},
		{"id": "g6", "pos": Vector3(-4.6, 0.0, -6.2),"nuts": 250, "color": Color(0.76, 0.42, 0.18), "label": "Орех Кракатук", "found": false},
		{"id": "g7", "pos": Vector3(3.4, 0.0, -7.8), "nuts": 330, "color": Color(0.86, 0.16, 0.24), "label": "Мешок Санта-Клауса", "found": false},
		{"id": "g8", "pos": Vector3(-0.6, 0.0, -4.4),"nuts": 450, "color": Color(0.98, 0.84, 0.34), "label": "Сердце Рождества", "found": false},
	]
	# 5 buried Clockwork Gears (instant full Windup refill + 30 nuts!)
	gears = [
		{"pos": Vector3(-2.6, 0.0, 8.6), "found": false},
		{"pos": Vector3(4.2, 0.0, 7.6),  "found": false},
		{"pos": Vector3(-5.8, 0.0, -3.2),"found": false},
		{"pos": Vector3(5.6, 0.0, 0.6),  "found": false},
		{"pos": Vector3(0.4, 0.0, -8.5), "found": false},
	]
	# 6 Hidden Frost Mousetraps under snowdrifts (glint red when shallow -> disarm with RMB Snowball or Shift Lantern for +55 nuts!)
	traps = [
		{"pos": Vector3(-1.8, 0.0, 7.4), "state": "hidden"},
		{"pos": Vector3(3.2, 0.0, 6.2),  "state": "hidden"},
		{"pos": Vector3(-6.4, 0.0, 4.4), "state": "hidden"},
		{"pos": Vector3(6.4, 0.0, -0.8), "state": "hidden"},
		{"pos": Vector3(-3.8, 0.0, -4.6),"state": "hidden"},
		{"pos": Vector3(3.6, 0.0, -5.8), "state": "hidden"},
	]
	# 3 Buried Mouse Ambush Burrows (tremble 0.6s then pop 2 cheeky mice!)
	ambushes = [
		{"pos": Vector3(-4.5, 0.0, 2.5), "state": "buried", "timer": 0.0},
		{"pos": Vector3(4.6, 0.0, -1.8), "state": "buried", "timer": 0.0},
		{"pos": Vector3(0.0, 0.0, -6.5), "state": "buried", "timer": 0.0},
	]
	GameState.gifts_total = gifts.size()
	GameState.lamps_total = BURIED_LAMPS.size()

	_dirty = true
	_flush_texture()


func _process(delta: float) -> void:
	# Smoothly blend Golden Blizzard shader tint & gently sprinkle fresh sparkling snowdrifts!
	var target_b := 1.0 if GameState.blizzard_active else 0.0
	_blizzard_blend = lerpf(_blizzard_blend, target_b, minf(1.0, delta * 2.2))
	if _mat != null:
		_mat.set_shader_parameter("blizzard_gold", _blizzard_blend)

	if GameState.blizzard_active and GameState.game_phase == "playing":
		_blizzard_sprinkle_cd -= delta
		if _blizzard_sprinkle_cd <= 0.0:
			# Escalating blizzards re-pile real drifts back onto the plaza!
			_blizzard_sprinkle_cd = maxf(0.55, 1.35 - float(GameState.blizzard_intensity) * 0.25)
			pile_snow_drift(randf_range(-10.5, 10.5), randf_range(-10.5, 10.5), 1.9, 0.34 + float(GameState.blizzard_intensity) * 0.08, GameState.blizzard_intensity >= 2)

	# Buried mouse ambush 0.6s tremble telegraph
	for amb in ambushes:
		if amb["state"] == "trembling":
			amb["timer"] = float(amb["timer"]) - delta
			if float(amb["timer"]) <= 0.0:
				amb["state"] = "popped"
				ambush_triggered_at.emit(amb["pos"])

	var changed := false
	var n := GRID_RES * GRID_RES
	for i in range(n):
		if wetness[i] > 0.05:
			ice_timer[i] -= delta
			if ice_timer[i] <= 0.0:
				wetness[i] = 0.0
				ice_mask[i] = 1.0
				ice_timer[i] = 20.0
				changed = true
		elif ice_mask[i] > 0.05:
			ice_timer[i] -= delta
			if ice_timer[i] <= 0.0:
				ice_mask[i] = maxf(0.0, ice_mask[i] - delta * 0.30)
				changed = true

	if changed:
		_dirty = true

	_upload_accum += delta
	if _dirty and _upload_accum >= 0.030:
		_upload_accum = 0.0
		_flush_texture()


func pile_snow_drift(wx: float, wz: float, radius: float = 1.8, amount: float = 0.42, packed: bool = false) -> void:
	if Vector2(wx, wz).length() < 2.2 or Vector2(wx - SHOP_POS.x, wz - SHOP_POS.z).length() < 3.2:
		return
	var gf := world_to_grid_f(wx, wz)
	var r_cells := int(ceil(radius / (WORLD_SIZE / float(GRID_RES)))) + 1
	var cx := int(round(gf.x))
	var cz := int(round(gf.y))
	var norm_add := amount / MAX_HEIGHT
	for dz in range(-r_cells, r_cells + 1):
		var gz := cz + dz
		if gz < 0 or gz >= GRID_RES: continue
		for dx in range(-r_cells, r_cells + 1):
			var gx := cx + dx
			if gx < 0 or gx >= GRID_RES: continue
			var wp := grid_to_world(gx, gz)
			var d := Vector2(wp.x - wx, wp.z - wz).length() / radius
			if d > 1.0: continue
			var idx := gz * GRID_RES + gx
			var prev := heights[idx]
			var next_h := minf(0.92, prev + (1.0 - d * d) * norm_add)
			heights[idx] = next_h
			_current_snow_sum += next_h - prev
			if packed and next_h > 0.25:
				hardness[idx] = maxf(hardness[idx], 0.52)
			_dirty = true
	GameState.cleared_ratio = clampf(1.0 - (_current_snow_sum / _initial_snow_sum), 0.0, 1.0)


func rebury_lamp(lamp_idx: int) -> void:
	if lamp_idx < 0 or lamp_idx >= BURIED_LAMPS.size():
		return
	if not lamp_lit_flags[lamp_idx]:
		return
	lamp_lit_flags[lamp_idx] = false
	var lp: Vector3 = BURIED_LAMPS[lamp_idx]
	pile_snow_drift(lp.x, lp.z, 2.2, 0.95, false)
	GameState.record_lamp_extinguished()


func disarm_traps_near(wx: float, wz: float, radius: float) -> bool:
	var any := false
	for tr in traps:
		if tr["state"] == "disarmed" or tr["state"] == "sprung":
			continue
		var p: Vector3 = tr["pos"]
		if Vector2(p.x - wx, p.z - wz).length() <= radius:
			tr["state"] = "disarmed"
			GameState.record_trap_disarmed()
			trap_disarmed_at.emit(p)
			any = true
	return any


func _flush_texture() -> void:
	_dirty = false
	var n := GRID_RES * GRID_RES
	for i in range(n):
		var o := i * 4
		_tex_bytes[o] = clampi(int(round(heights[i] * 255.0)), 0, 255)
		_tex_bytes[o + 1] = clampi(int(round(wetness[i] * 255.0)), 0, 255)
		_tex_bytes[o + 2] = clampi(int(round(ice_mask[i] * 255.0)), 0, 255)
		_tex_bytes[o + 3] = clampi(int(round(hardness[i] * 255.0)), 0, 255)
	_img.set_data(GRID_RES, GRID_RES, false, Image.FORMAT_RGBA8, _tex_bytes)
	_tex.update(_img)


func world_to_grid_f(wx: float, wz: float) -> Vector2:
	var u := (wx + HALF_SIZE) / WORLD_SIZE
	var v := (wz + HALF_SIZE) / WORLD_SIZE
	return Vector2(
		clampf(u * float(GRID_RES - 1), 0.0, float(GRID_RES - 1)),
		clampf(v * float(GRID_RES - 1), 0.0, float(GRID_RES - 1))
	)


func grid_to_world(gx: int, gz: int) -> Vector3:
	var wx := (float(gx) / float(GRID_RES - 1)) * WORLD_SIZE - HALF_SIZE
	var wz := (float(gz) / float(GRID_RES - 1)) * WORLD_SIZE - HALF_SIZE
	return Vector3(wx, 0.0, wz)


func sample_height(wx: float, wz: float) -> float:
	var gf := world_to_grid_f(wx, wz)
	var x0 := int(floor(gf.x))
	var z0 := int(floor(gf.y))
	var x1 := mini(GRID_RES - 1, x0 + 1)
	var z1 := mini(GRID_RES - 1, z0 + 1)
	var tx := gf.x - float(x0)
	var tz := gf.y - float(z0)
	var h00 := heights[z0 * GRID_RES + x0]
	var h10 := heights[z0 * GRID_RES + x1]
	var h01 := heights[z1 * GRID_RES + x0]
	var h11 := heights[z1 * GRID_RES + x1]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz) * MAX_HEIGHT


func is_on_ice(wx: float, wz: float) -> bool:
	var gf := world_to_grid_f(wx, wz)
	var idx := int(round(gf.y)) * GRID_RES + int(round(gf.x))
	return ice_mask[idx] > 0.4


func raycast_snow(origin: Vector3, dir: Vector3, max_dist: float = 6.0) -> Dictionary:
	var step := 0.12
	var steps := int(max_dist / step)
	for s in range(1, steps + 1):
		var p := origin + dir * (float(s) * step)
		if absf(p.x) > HALF_SIZE or absf(p.z) > HALF_SIZE:
			continue
		var sh := sample_height(p.x, p.z)
		if p.y <= sh + 0.08:
			return {"hit": true, "pos": Vector3(p.x, sh, p.z)}
	if dir.y < -0.04:
		var t := -origin.y / dir.y
		if t > 0.0 and t <= max_dist + 2.5:
			var gp := origin + dir * t
			return {"hit": true, "pos": Vector3(clampf(gp.x, -HALF_SIZE, HALF_SIZE), 0.0, clampf(gp.z, -HALF_SIZE, HALF_SIZE))}
	return {"hit": false, "pos": origin + dir * 2.5}


# Returns Dictionary: {"removed": float, "weighted": float, "blocked_tier": int (0=none, 1=packed, 2=ice)}
func dig_circle_tiered(wx: float, wz: float, radius: float, amount: float, tool_tier: int = 2, is_melt: bool = false) -> Dictionary:
	var gf := world_to_grid_f(wx, wz)
	var r_cells := int(ceil(radius / (WORLD_SIZE / float(GRID_RES)))) + 1
	var cx := int(round(gf.x))
	var cz := int(round(gf.y))
	var removed_total := 0.0
	var weighted_total := 0.0
	var blocked_tier := 0
	var norm_amount := amount / MAX_HEIGHT

	for dz in range(-r_cells, r_cells + 1):
		var gz := cz + dz
		if gz < 0 or gz >= GRID_RES:
			continue
		for dx in range(-r_cells, r_cells + 1):
			var gx := cx + dx
			if gx < 0 or gx >= GRID_RES:
				continue
			var wp := grid_to_world(gx, gz)
			var dist := Vector2(wp.x - wx, wp.z - wz).length()
			if dist > radius:
				continue
			var u := dist / radius
			var falloff := clampf(1.0 - u * u, 0.0, 1.0)
			var idx := gz * GRID_RES + gx
			var prev := heights[idx]
			if prev <= 0.001 and not is_melt:
				continue

			var cell_hard := hardness[idx]
			var eff := 1.0
			var val_mult := 1.0

			# Warm lantern [Shift] softens frozen crust & packed snow directly!
			if is_melt and cell_hard > 0.05:
				hardness[idx] = maxf(0.0, cell_hard - 0.55 * falloff)
				cell_hard = hardness[idx]
				_dirty = true

			if cell_hard >= 0.72: # Layer 2: Crystalline Frozen Crust (x5!)
				val_mult = 5.0
				if tool_tier < 2 and not is_melt:
					eff = 0.08
					blocked_tier = maxi(blocked_tier, 2)
			elif cell_hard >= 0.35: # Layer 1: Packed Blue Drift (x2.5!)
				val_mult = 2.5
				if tool_tier < 1 and not is_melt:
					eff = 0.22
					blocked_tier = maxi(blocked_tier, 1)

			var next_h := maxf(0.0, prev - norm_amount * falloff * eff)
			if next_h < 0.018:
				next_h = 0.0
				hardness[idx] = 0.0
			var diff := prev - next_h
			if diff > 0.0001:
				heights[idx] = next_h
				_current_snow_sum = maxf(0.0, _current_snow_sum - diff)
				var vol := diff * MAX_HEIGHT
				removed_total += vol
				weighted_total += vol * val_mult
				_dirty = true
			if is_melt and next_h < 0.16:
				wetness[idx] = maxf(wetness[idx], falloff)
				ice_timer[idx] = 1.35
				_dirty = true

	if removed_total > 0.005:
		GameState.cleared_ratio = clampf(1.0 - (_current_snow_sum / _initial_snow_sum), 0.0, 1.0)
		_check_discoveries(wx, wz, radius + 1.2, is_melt)
		GameState.check_progress_milestones()

	return {"removed": removed_total, "weighted": weighted_total, "blocked_tier": blocked_tier}


func dig_circle(wx: float, wz: float, radius: float, amount: float, is_melt: bool = false) -> float:
	var res := dig_circle_tiered(wx, wz, radius, amount, 2, is_melt)
	return float(res["removed"])


func apply_remote_cell(gx_coarse: int, gz_coarse: int, phase: String, depth: float) -> void:
	var wx := clampf(float(gx_coarse) * 1.75 - 14.0, -HALF_SIZE, HALF_SIZE)
	var wz := clampf(float(gz_coarse) * 1.75 - 14.0, -HALF_SIZE, HALF_SIZE)
	if phase == "melted" or phase == "ice":
		dig_circle(wx, wz, 1.4, 0.85, true)
	elif depth < 0.25:
		dig_circle(wx, wz, 1.35, 0.65, false)


func _check_discoveries(wx: float, wz: float, check_r: float, is_melt: bool = false) -> void:
	# 1. Buried Holiday Gifts
	for item in gifts:
		if item["found"]:
			continue
		var pos: Vector3 = item["pos"]
		if Vector2(pos.x - wx, pos.z - wz).length() <= check_r:
			if sample_height(pos.x, pos.z) < 0.26:
				item["found"] = true
				GameState.record_gift_found(int(item["nuts"]), str(item["label"]))
				gift_uncovered.emit(item)

	# 2. Buried Clockwork Gears
	for g in gears:
		if g["found"]:
			continue
		var pos: Vector3 = g["pos"]
		if Vector2(pos.x - wx, pos.z - wz).length() <= check_r:
			if sample_height(pos.x, pos.z) < 0.26:
				g["found"] = true
				GameState.recharge_windup(GameState.windup_max)
				GameState.add_nuts(30, "Золотая шестерня! Завод 100% (+30)", true)
				gear_uncovered.emit(pos)

	# 3. 4 Buried Unlit Street Lamps
	for li in range(BURIED_LAMPS.size()):
		if lamp_lit_flags[li]:
			continue
		var lp: Vector3 = BURIED_LAMPS[li]
		if Vector2(lp.x - wx, lp.z - wz).length() <= check_r + 0.8:
			if sample_height(lp.x, lp.z) < 0.32:
				lamp_lit_flags[li] = true
				GameState.record_lamp_lit()
				lamp_uncovered.emit(li)

	# 4. Hidden Frost Mousetraps (glow red when shallow; Shift/Lantern melts & disarms safely, LMB digs right into it -> SNAP!)
	for tr in traps:
		if tr["state"] == "disarmed" or tr["state"] == "sprung":
			continue
		var tp: Vector3 = tr["pos"]
		var d := Vector2(tp.x - wx, tp.z - wz).length()
		if d <= check_r + 1.0:
			var sh := sample_height(tp.x, tp.z)
			if tr["state"] == "hidden" and sh < 0.85:
				tr["state"] = "armed"
			if is_melt and d <= check_r + 0.4 and sh < 0.70:
				tr["state"] = "disarmed"
				GameState.record_trap_disarmed()
				trap_disarmed_at.emit(tp)
			elif d <= check_r * 0.78 and sh < 0.28:
				tr["state"] = "sprung"
				pile_snow_drift(tp.x, tp.z, 1.6, 0.65, false)
				trap_triggered_at.emit(tp)

	# 5. Buried Mouse Ambush Burrows (tremble 0.6s then pop!)
	for amb in ambushes:
		if amb["state"] != "buried":
			continue
		var ap: Vector3 = amb["pos"]
		if Vector2(ap.x - wx, ap.z - wz).length() <= check_r + 0.5:
			if sample_height(ap.x, ap.z) < 0.48:
				amb["state"] = "trembling"
				amb["timer"] = 0.60
