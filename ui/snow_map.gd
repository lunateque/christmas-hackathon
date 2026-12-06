class_name SnowMap
extends CanvasLayer
## The town map on M: the town seen from straight above, with the snow still lying on it painted over in the snow
## colours (deep = bright, a thin layer = dim, cleared ground = nothing). Shows where the player stands and looks,
## the workshop door, the machines and the sled, and how much of the town is cleared.
## Time does not stop while it is open. The game drives it: setup(main), then open() / close().
##
## The town picture is one orthographic render into a small SubViewport, taken on every open (cheap for the web: a
## 224 px square, once). The snow is painted on the CPU into a 112 px image on open and every REFRESH seconds.
## Lives below the HUD (layer 9 < 10), so the clock and the counters on top stay readable.

const MAP_UNITS := 432.0          # map square on screen, canvas units (2 per UI pixel)
const RENDER_PX := 216            # the town render: 1 texel = 1 UI pixel
const GRID := 108                 # snow cells across the map: 2 UI pixels each
const REFRESH := 0.5
const SIDE_W := 252.0
## Snow the map camera must not see (the ground snow mesh and the falling flakes): this render layer only.
const MAP_HIDDEN := 1 << 18
## Depth steps, metres: below CLEAR the ground counts as clean.
const CLEAR := 0.04
const THIN := 0.18
const DEEP := 0.42
const GOAL := Catalog.CLEAR_GOAL   # the share to clear before midnight: the bar and the percent count toward it

# snow colours from tools/palette.hex
const C_SNOW_DEEP := Color("eef1fb")
const C_SNOW_MID := Color("a9b3dc")
const C_SNOW_THIN := Color("5a6398")
const C_SNOW_EDGE := Color("1e2749")

var main: Node
var snow: SnowField

var _open := false
var _timer := 0.0
var _view: SubViewport
var _cam: Camera3D
var _root: Control
var _town: TextureRect
var _snow_rect: TextureRect
var _marks: Control
var _percent: Label
var _bar: Control
var _fraction := 0.0
var _snow_img: Image
var _snow_tex: ImageTexture
var _bytes := PackedByteArray()
var _levels := PackedByteArray()
var _drawn_spots := PackedVector3Array()
var _col_idx := PackedInt32Array()
var _span := 1.0
var _icons := {}
var _blink := 0.0


func _init() -> void:
	layer = 9
	visible = false
	# built before entering the tree, like the HUD: the pixel root sizes itself when it enters
	_snow_img = Image.create_empty(GRID, GRID, false, Image.FORMAT_RGBA8)
	_snow_tex = ImageTexture.create_from_image(_snow_img)
	_build_ui()


## Builds the map for this game: the camera over the snow area, the panel, the legend.
func setup(game: Node) -> void:
	main = game
	snow = main.snow
	_span = snow.cell * float(snow.n - 1)
	_col_idx.resize(GRID)
	for u in GRID:
		_col_idx[u] = clampi(roundi((float(u) + 0.5) / float(GRID) * float(snow.n - 1)), 0, snow.n - 1)
	_levels.resize(GRID * GRID)
	_bytes.resize(GRID * GRID * 4)
	_hide_snow_from_map()
	_build_view()
	_town.texture = _view.get_texture()
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE   # drawn once at the start: its first draw compiles shaders (a freeze if done when M is pressed)
	_drawn_spots = _machine_spots()


func _machine_spots() -> PackedVector3Array:
	var out := PackedVector3Array()
	for id in main.machines:
		out.append((main.machines[id] as Node3D).global_position.snappedf(0.5))
	if main.sled != null:
		out.append((main.sled as Node3D).global_position.snappedf(0.5))
	return out


func is_open() -> bool:
	return _open


func open() -> void:
	if _open:
		return
	_open = true
	main.hud.set_map_open(true)
	visible = true
	var spots := _machine_spots()
	if spots != _drawn_spots:     # a fresh picture of the town only if a machine moved: the render stalls a browser
		_drawn_spots = spots
		_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	_refresh()
	_timer = REFRESH
	if is_inside_tree():
		_root.modulate.a = 0.0
		create_tween().tween_property(_root, "modulate:a", 1.0, 0.15)
	Audio.play("tab")


func close() -> void:
	if not _open:
		return
	_open = false
	main.hud.set_map_open(false)
	visible = false
	Audio.play("tab")


func toggle() -> void:
	if _open:
		close()
	else:
		open()


## How much snow the map shows at a world point: 0 = nothing, 1 = deep snow over the 3x3 cells around it.
## (The tests read this from the painted image itself.)
func snow_shown_at(p: Vector3) -> float:
	var c := _cell_of(p)
	var s := 0.0
	for dv in range(-1, 2):
		for du in range(-1, 2):
			var u := clampi(c.x + du, 0, GRID - 1)
			var v := clampi(c.y + dv, 0, GRID - 1)
			var col := _snow_img.get_pixel(u, v)
			s += col.a * col.get_luminance()
	return s / 9.0


func cleared_fraction() -> float:
	# the finale may bring its own count; until then the snow field's
	if main != null and main.has_method("cleared_fraction"):
		return float(main.call("cleared_fraction"))
	return snow.cleared_fraction()


func _process(delta: float) -> void:
	if not _open:
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = REFRESH
		_refresh()
	_blink += delta
	_marks.queue_redraw()


func _refresh() -> void:
	_paint_snow()
	var goal: float = main.finale.clear_goal() if main != null and main.get("finale") != null else GOAL
	_fraction = clampf(cleared_fraction() / goal, 0.0, 1.0)     # progress toward the goal, like the HUD: 100% = saved
	_percent.text = "%d%%" % int(floorf(_fraction * 100.0))
	UiStyle.set_label_color(_percent, UiStyle.C_BRASS_HI if _fraction >= 1.0 else UiStyle.C_TEXT)
	_bar.queue_redraw()


# ------------------------------------------------------------------ snow picture
func _paint_snow() -> void:
	var n := snow.n
	var h := snow.heights
	if h.size() != n * n:
		return
	# depth -> level 0..3 per map cell
	for v in GRID:
		var row := _col_idx[v] * n
		var base := v * GRID
		for u in GRID:
			var d := h[row + _col_idx[u]]
			_levels[base + u] = 0 if d < CLEAR else (1 if d < THIN else (2 if d < DEEP else 3))
	# level -> colour; clean cells next to snow get a dark rim so every patch reads on the town
	var cols := [C_SNOW_EDGE, C_SNOW_THIN, C_SNOW_MID, C_SNOW_DEEP]
	var alphas := [0.8, 0.8, 0.92, 1.0]
	var pal := PackedByteArray()
	for i in 4:
		var c: Color = cols[i]
		pal.append_array([c.r8, c.g8, c.b8, int(alphas[i] * 255.0)])
	for v in GRID:
		for u in GRID:
			var k := v * GRID + u
			var lv := _levels[k]
			var ci := -1
			if lv > 0:
				ci = lv
			elif (u > 0 and _levels[k - 1] > 0) or (u < GRID - 1 and _levels[k + 1] > 0) \
					or (v > 0 and _levels[k - GRID] > 0) or (v < GRID - 1 and _levels[k + GRID] > 0):
				ci = 0
			var o := k * 4
			if ci < 0:
				_bytes[o + 3] = 0
				continue
			var q := ci * 4
			_bytes[o] = pal[q]
			_bytes[o + 1] = pal[q + 1]
			_bytes[o + 2] = pal[q + 2]
			_bytes[o + 3] = pal[q + 3]
	_snow_img.set_data(GRID, GRID, false, Image.FORMAT_RGBA8, _bytes)
	_snow_tex.update(_snow_img)


func _cell_of(p: Vector3) -> Vector2i:
	var f := _to_map01(p)
	return Vector2i(clampi(int(f.x * GRID), 0, GRID - 1), clampi(int(f.y * GRID), 0, GRID - 1))


## World XZ -> 0..1 over the map square (x to the right, z down: north is up).
func _to_map01(p: Vector3) -> Vector2:
	return Vector2((p.x - snow.origin.x) / _span, (p.z - snow.origin.y) / _span)


# ------------------------------------------------------------------ town picture
func _hide_snow_from_map() -> void:
	var mesh := snow.get_node_or_null("SnowMesh") as GeometryInstance3D
	if mesh != null:
		mesh.layers = MAP_HIDDEN
	if main.get("fx") != null:
		for g in (main.fx as Node).find_children("*", "GeometryInstance3D", true, false):
			(g as GeometryInstance3D).layers = MAP_HIDDEN


func _build_view() -> void:
	_view = SubViewport.new()
	_view.name = "MapView"
	_view.size = Vector2i(RENDER_PX, RENDER_PX)
	_view.msaa_3d = Viewport.MSAA_DISABLED
	_view.world_3d = main.world.get_world_3d()
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_view.gui_disable_input = true
	add_child(_view)
	_cam = Camera3D.new()
	_cam.name = "MapCamera"
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.size = _span
	_cam.near = 1.0
	_cam.far = 160.0
	_cam.cull_mask = 0xFFFFF & ~(Viewmodel.LAYER | MAP_HIDDEN)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("17131c")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("7f89bd")
	env.ambient_light_energy = 0.9
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.1
	_cam.environment = env
	_view.add_child(_cam)
	var c := Vector3(snow.origin.x + _span * 0.5, 80.0, snow.origin.y + _span * 0.5)
	# looking straight down; the top of the picture is -Z
	_cam.transform = Transform3D(Basis.from_euler(Vector3(-PI * 0.5, 0.0, 0.0)), c)
	_cam.current = true


# ------------------------------------------------------------------ panel
func _build_ui() -> void:
	_root = UiStyle.pixel_root(self, Control.MOUSE_FILTER_IGNORE)
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.03, 0.06, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	row.grow_horizontal = Control.GROW_DIRECTION_BOTH
	row.grow_vertical = Control.GROW_DIRECTION_BOTH
	row.offset_top = 20       # a little low: the objective and the clock keep the top edge
	row.offset_bottom = 20
	_root.add_child(row)

	# the map itself in a wooden frame
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UiStyle.box("panel", 26, Vector4(22, 22, 22, 22)))
	frame.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER    # stays square: the pins are placed on a square
	row.add_child(frame)
	var area := Control.new()
	area.custom_minimum_size = Vector2(MAP_UNITS, MAP_UNITS)
	area.clip_contents = true
	area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(area)
	_town = TextureRect.new()
	_town.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_town.stretch_mode = TextureRect.STRETCH_SCALE
	_town.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_town.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_town.modulate = Color(0.46, 0.42, 0.58)    # the town sits back, the snow is the news
	_town.mouse_filter = Control.MOUSE_FILTER_IGNORE
	area.add_child(_town)
	_snow_rect = TextureRect.new()
	_snow_rect.texture = _snow_tex
	_snow_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_snow_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_snow_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_snow_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_snow_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	area.add_child(_snow_rect)
	_marks = Control.new()
	_marks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marks.draw.connect(_draw_marks)
	area.add_child(_marks)

	# side column: title, the big percentage, the legend, the key
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = SIDE_W
	side.add_theme_constant_override("separation", 16)
	side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(side)

	var plaque := PanelContainer.new()
	plaque.add_theme_stylebox_override("panel", UiStyle.box("plaque", 24, Vector4(22, 14, 22, 16)))
	plaque.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	side.add_child(plaque)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", -4)
	pv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plaque.add_child(pv)
	var small := UiStyle.label(tr("THE TOWN"), UiStyle.text("bold"), 18, UiStyle.C_BRASS_HI)
	small.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pv.add_child(small)
	var big := UiStyle.label(tr("Snow Map"), UiStyle.display(), 34)
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pv.add_child(big)

	var info := PanelContainer.new()
	info.add_theme_stylebox_override("panel", UiStyle.box("panel", 26, Vector4(26, 20, 26, 32)))
	info.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(info)
	var iv := VBoxContainer.new()
	iv.add_theme_constant_override("separation", 6)
	iv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(iv)
	iv.add_child(UiStyle.label(tr("CLEARED"), UiStyle.text("bold"), 18, UiStyle.C_DIM))
	_percent = UiStyle.label("0%", UiStyle.display(), 64)
	iv.add_child(_percent)
	_bar = Control.new()
	_bar.custom_minimum_size = Vector2(0, 30)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.draw.connect(_draw_bar)
	iv.add_child(_bar)
	var goal := UiStyle.label(tr("Reach 100% by midnight"), UiStyle.text("medium"), 18, UiStyle.C_DIM)
	iv.add_child(goal)
	var gap := Control.new()
	gap.custom_minimum_size.y = 4
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	iv.add_child(gap)
	for e in [[C_SNOW_DEEP, tr("Deep snow")], [C_SNOW_MID, tr("Snow")], [C_SNOW_THIN, tr("Thin layer")], [Color(0, 0, 0, 0), tr("Cleared")], [UiStyle.C_BRASS, tr("Unload hatch")]]:
		iv.add_child(_legend_row(e[0], e[1]))
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	iv.add_child(spacer)
	var hint := HBoxContainer.new()
	hint.add_theme_constant_override("separation", 10)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	iv.add_child(hint)
	hint.add_child(UiStyle.key_group(["M"], 30))
	hint.add_child(UiStyle.label(tr("Close"), UiStyle.text("bold"), 22))

	for id in ["sled"] + Catalog.MACHINES.keys():
		var t := UiStyle.item_icon(Catalog.icon_path(id), id)
		_icons[id] = UiStyle.pixel_icon(t, 28) if t else null


func _legend_row(c: Color, txt: String) -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sw := Control.new()
	sw.custom_minimum_size = Vector2(20, 20)
	sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sw.draw.connect(func():
		sw.draw_rect(Rect2(0, 0, 20, 20), UiStyle.C_INK)
		if c.a > 0.0:
			sw.draw_rect(Rect2(2, 2, 16, 16), c)
		else:
			sw.draw_rect(Rect2(2, 2, 16, 16), Color("33283a")))
	hb.add_child(sw)
	hb.add_child(UiStyle.label(txt, UiStyle.text("medium"), 20, UiStyle.C_TEXT))
	return hb


# ------------------------------------------------------------------ drawing
func _to_screen(p: Vector3) -> Vector2:
	return (_to_map01(p) * MAP_UNITS / 2.0).round() * 2.0


func _draw_bar() -> void:
	var w := floorf(_bar.size.x / 2.0) * 2.0
	var y := 8.0
	var ink := UiStyle.C_INK
	_bar.draw_rect(Rect2(0, y, w, 14), ink)
	_bar.draw_rect(Rect2(2, y + 2, w - 4, 10), Color("33283a"))
	var fw := floorf((w - 4) * _fraction / 2.0) * 2.0
	if fw >= 2.0:
		_bar.draw_rect(Rect2(2, y + 2, fw, 4), UiStyle.C_BRASS_HI)
		_bar.draw_rect(Rect2(2, y + 6, fw, 6), UiStyle.C_BRASS)


func _draw_marks() -> void:
	if main == null:
		return
	var door := main.world.node("WorkshopDoor") as Node3D
	if door != null:
		_draw_house(_to_screen(door.global_position))
	if main.sled != null and _icons.get("sled") != null:
		_draw_icon(_to_screen(main.sled.global_position), _icons["sled"])
	for id in main.machines:
		var m: Node3D = main.machines[id]
		if _icons.get(id) != null:
			_draw_icon(_to_screen(m.global_position), _icons[id])
	var hatch := main.world.node("IntakeHatch") as Node3D    # on top: a parked machine stands right by it
	if hatch != null and not main.machines.is_empty():
		# the hatch sits in the workshop wall, often just past the map's edge: keep it inside the frame
		var hp := _to_screen(hatch.global_position)
		_draw_hatch(hp.clamp(Vector2(16, 16), _marks.size - Vector2(16, 16)))
	_draw_player()


func _draw_house(p: Vector2) -> void:
	# a little workshop: plum outline, red roof, wooden walls, a lit window
	var ink := UiStyle.C_INK
	_marks.draw_rect(Rect2(p + Vector2(-14, -4), Vector2(28, 20)), ink)
	_marks.draw_colored_polygon(PackedVector2Array([p + Vector2(-18, -2), p + Vector2(0, -20), p + Vector2(18, -2)]), ink)
	_marks.draw_rect(Rect2(p + Vector2(-12, -4), Vector2(24, 18)), Color("8c5a33"))
	_marks.draw_colored_polygon(PackedVector2Array([p + Vector2(-14, -4), p + Vector2(0, -16), p + Vector2(14, -4)]), Color("b02a31"))
	_marks.draw_rect(Rect2(p + Vector2(-4, 4), Vector2(8, 10)), Color("f0c85a"))


## A machine or the sled: a round brass pin (like the world marker) with the item's icon, pointing at the spot.
func _draw_icon(p: Vector2, t: Texture2D) -> void:
	var c := p + Vector2(0, -26)
	_marks.draw_colored_polygon(PackedVector2Array([c + Vector2(-9, 14), c + Vector2(9, 14), p]), UiStyle.C_INK)
	_marks.draw_colored_polygon(PackedVector2Array([c + Vector2(-5, 14), c + Vector2(5, 14), p + Vector2(0, -4)]), UiStyle.C_BRASS)
	_marks.draw_circle(c, 22.0, UiStyle.C_INK)
	_marks.draw_circle(c, 20.0, UiStyle.C_BRASS_HI)
	_marks.draw_circle(c, 17.0, UiStyle.C_BRASS_LO)
	_marks.draw_circle(c, 15.0, Color("33283a"))
	_marks.draw_texture_rect(t, Rect2(c - Vector2(14, 14), Vector2(28, 28)), false)


## The intake hatch where machines unload: a brass plate with a chute arrow.
func _draw_hatch(p: Vector2) -> void:
	var r := Rect2(p - Vector2(12, 12), Vector2(24, 24))
	_marks.draw_rect(r.grow(2), UiStyle.C_INK)
	_marks.draw_rect(r, UiStyle.C_BRASS)
	_marks.draw_rect(Rect2(r.position, Vector2(24, 2)), UiStyle.C_BRASS_HI)
	_marks.draw_rect(Rect2(p + Vector2(-2, -8), Vector2(4, 8)), UiStyle.C_INK)
	_marks.draw_colored_polygon(PackedVector2Array([p + Vector2(-7, 0), p + Vector2(7, 0), p + Vector2(0, 8)]), UiStyle.C_INK)


func _draw_player() -> void:
	var pl: Player = main.player
	var p := _to_screen(pl.global_position)
	# a soft brass ring that breathes, so the eye finds the player at once
	var pulse := 0.5 + 0.5 * sin(_blink * 4.0)
	_marks.draw_arc(p, 18.0 + pulse * 4.0, 0.0, TAU, 24, Color(UiStyle.C_BRASS_HI, 0.35 + 0.3 * pulse), 2.0)
	var rot := -pl.yaw     # the arrow is drawn pointing up (= -Z, the player's yaw 0)
	var tip := PackedVector2Array([Vector2(0, -16), Vector2(11, 11), Vector2(0, 5), Vector2(-11, 11)])
	var outline := PackedVector2Array([Vector2(0, -21), Vector2(15, 15), Vector2(0, 9), Vector2(-15, 15)])
	_marks.draw_colored_polygon(_xf(outline, p, rot), UiStyle.C_INK)
	_marks.draw_colored_polygon(_xf(tip, p, rot), UiStyle.C_BRASS_HI)
	_marks.draw_colored_polygon(_xf(PackedVector2Array([Vector2(0, -16), Vector2(0, 5), Vector2(-11, 11)]), p, rot), UiStyle.C_BRASS)


func _xf(pts: PackedVector2Array, at: Vector2, rot: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for v in pts:
		out.append(at + v.rotated(rot))
	return out
