class_name RecordBoard
extends Node3D
## The records board on the workshop facade, by the door: a carved wooden board with ten planks, the names burnt
## into them; the first three places are brass plates. This device's own entries are burnt in raspberry.
## Built from boxes in code (like the rest of the small props). Reads Records.board() and redraws when it changes.
## The front faces +Z of the node; the node stands at the board's centre, its back against the wall.
## In a co-op party the board shows the party race instead, live: who carried the most snow to the melter
## (game/party_race.gd), my own row in raspberry; once the session ends it goes back to the records.

const ROWS := 10
const W := 1.36
const H := 1.86
const ROW_H := 0.124
const ROW_GAP := 0.012
const TOP_Y := 0.52            # the first plank's centre, from the board's centre

const C_FRAME := Color("4a2a1a")
const C_FRAME_HI := Color("6b3f24")
const C_PLANK := Color("c8955c")
const C_PLANK_B := Color("b98550")
const C_BRASS := Color("d8a849")
const C_BRASS_LO := Color("9a7230")
const C_BURNT := Color("2a140b")
const C_MINE := Color("8f1f29")
const C_ENGRAVE := Color("4a2c0c")

var _rows: Array = []          # [{rank, name, value}] Label3D triples
var _seen := -1
var _title: Label3D
var _race := false             # showing the party race (co-op, until the session ends)
var _race_seen := -1
var finale: Finale             # set by main.gd: the race board turns back into the records at the end
var _font: Font
var _wood: Texture2D


func _ready() -> void:
	_font = UiStyle.display()
	_wood = _grain()
	_build()
	_fill()
	# a small lantern above: the board hangs between the window and the corner, out of the street lamps' light
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.78, 0.5)
	lamp.light_energy = 1.4
	lamp.omni_range = 2.6
	lamp.omni_attenuation = 1.2
	lamp.position = Vector3(0.0, H * 0.5 + 0.55, 0.55)
	add_child(lamp)
	var cage := _box(Vector3(0.14, 0.2, 0.14), lamp.position, C_FRAME, false)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(1.0, 0.85, 0.55)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.75, 0.4)
	glow.emission_energy_multiplier = 2.0
	var core := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(0.1, 0.13, 0.1)
	cm.material = glow
	core.mesh = cm
	cage.add_child(core)
	_box(Vector3(0.04, 0.04, 0.5), Vector3(0.0, H * 0.5 + 0.7, 0.27), C_FRAME, false)     # the arm from the wall


func _process(_delta: float) -> void:
	var net := PartyRace.net()
	var race: bool = net.online and net.in_game and net.players.size() > 1 and not _session_over()
	if race != _race:
		_race = race
		_seen = -1
		_race_seen = -1
		_title.text = tr("PARTY RACE") if race else tr("RECORDS")
	if race:
		if _race_seen != net.stats_count:
			_race_seen = net.stats_count
			_fill_race()
	elif _seen != Records.changed_count:
		_fill()


func _session_over() -> bool:
	return finale != null and is_instance_valid(finale) and finale.done


## A spot in front of the board looking at it, for the E look (main.gd).
func view() -> Transform3D:
	var eye := global_transform * Vector3(0.0, 0.1, 2.05)
	var at := global_transform * Vector3(0.0, 0.08, 0.0)
	return Transform3D(Basis.looking_at(at - eye, Vector3.UP), eye)


func _build() -> void:
	# the backboard and its frame, chamfered corners stood in by small blocks
	_box(Vector3(W, H, 0.06), Vector3(0, 0, 0.03), C_FRAME, true)
	for s in [-1.0, 1.0]:
		_box(Vector3(0.09, H + 0.04, 0.1), Vector3(s * (W * 0.5 - 0.02), 0, 0.06), C_FRAME_HI, true)
	_box(Vector3(W + 0.06, 0.1, 0.11), Vector3(0, -H * 0.5 + 0.02, 0.06), C_FRAME_HI, true)
	# the carved crest: a raised header plank with stepped ends and a brass star on top
	_box(Vector3(W + 0.1, 0.3, 0.1), Vector3(0, H * 0.5 - 0.1, 0.07), C_FRAME_HI, true)
	_box(Vector3(W * 0.62, 0.12, 0.09), Vector3(0, H * 0.5 + 0.1, 0.06), C_FRAME_HI, true)
	_box(Vector3(W * 0.3, 0.1, 0.08), Vector3(0, H * 0.5 + 0.2, 0.05), C_FRAME_HI, true)
	var star := _box(Vector3(0.1, 0.1, 0.05), Vector3(0, H * 0.5 + 0.3, 0.07), C_BRASS, false)
	star.rotation.z = PI / 4.0
	_box(Vector3(W * 0.86, 0.19, 0.03), Vector3(0, H * 0.5 - 0.1, 0.13), C_PLANK_B, true)
	var title := _label(tr("RECORDS"), 64, C_BURNT)
	title.position = Vector3(0, H * 0.5 - 0.1, 0.15)
	add_child(title)
	# two little posts under the board, as if it hangs on pegs
	for s in [-1.0, 1.0]:
		_box(Vector3(0.06, 0.06, 0.14), Vector3(s * 0.45, -H * 0.5 - 0.02, 0.07), C_BRASS_LO, false)
	# the planks
	for i in ROWS:
		var y := TOP_Y - i * (ROW_H + ROW_GAP)
		var brass := i < 3
		var c := C_BRASS if brass else (C_PLANK if i % 2 == 0 else C_PLANK_B)
		var plank := _box(Vector3(W - 0.2 - (0.0 if brass else 0.02), ROW_H, 0.03), Vector3(0, y, 0.075 + (0.01 if brass else 0.0)), c, not brass)
		if brass:
			# rivets in the plate's corners
			for sx in [-1.0, 1.0]:
				_box(Vector3(0.02, 0.02, 0.01), Vector3(sx * (W * 0.5 - 0.14), y, 0.1), C_BRASS_LO, false)
		var z := 0.112
		var rank := _label("%d" % (i + 1), 34, C_ENGRAVE if brass else C_BURNT)
		rank.position = Vector3(-W * 0.5 + 0.17, y, z)
		rank.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		add_child(rank)
		var nm := _label("", 34, C_ENGRAVE if brass else C_BURNT)
		nm.position = Vector3(-W * 0.5 + 0.29, y, z)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		nm.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED   # player names
		add_child(nm)
		var val := _label("", 34, C_ENGRAVE if brass else C_BURNT)
		val.position = Vector3(W * 0.5 - 0.16, y, z)
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		add_child(val)
		_rows.append({"rank": rank, "name": nm, "value": val, "brass": brass, "plank": plank})


func _fill() -> void:
	_seen = Records.changed_count
	var list := Records.board()
	var mine := Records.mine()
	for i in ROWS:
		var r: Dictionary = _rows[i]
		var has := i < list.size()
		var e: Dictionary = list[i] if has else {}
		var pname := str(e.get("name", ""))
		if pname == "Nutcracker":
			pname = tr(pname)
		if has and int(e.get("party", 0)) > 1:
			pname += "  x%d" % int(e["party"])
		(r["rank"] as Label3D).text = "%d" % (i + 1)
		(r["name"] as Label3D).text = pname if has else ("" if i > 0 or not list.is_empty() else tr("Be the first"))
		(r["value"] as Label3D).text = Records.value_text(e) if has else ""
		var own := has and str(e.get("id", "")) in mine
		var base := C_ENGRAVE if r["brass"] else C_BURNT
		for k in ["rank", "name", "value"]:
			(r[k] as Label3D).modulate = C_MINE if own else base


## The party race: the players by the snow they carried, the most first. When I am below the tenth row, the last
## row is mine, with my real place.
func _fill_race() -> void:
	var net := PartyRace.net()
	var list := PartyRace.standings(net.session_stats, PartyRace.names())
	var me: int = net.my_id()
	var my_place := PartyRace.place_of(list, me)
	for i in ROWS:
		var r: Dictionary = _rows[i]
		var idx := i
		if i == ROWS - 1 and my_place > ROWS:
			idx = my_place - 1
		var has := idx < list.size()
		var e: Dictionary = list[idx] if has else {}
		(r["rank"] as Label3D).text = "%d" % (idx + 1) if has else ""
		(r["name"] as Label3D).text = str(e.get("name", "")) if has else ""
		(r["value"] as Label3D).text = UiStyle.fmt_int(int(roundf(float(e.get("snow", 0.0))))) if has else ""
		var own := has and int(e.get("id", 0)) == me
		var base := C_ENGRAVE if r["brass"] else C_BURNT
		for k in ["rank", "name", "value"]:
			(r[k] as Label3D).modulate = C_MINE if own else base


## Horizontal wood grain, light grey so the material colour tints it: streaks, a knot or two, darker seams.
static func _grain() -> ImageTexture:
	var w := 96
	var h := 24
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var phase: Array = []
	for y in h:
		phase.append(rng.randf() * TAU)
	for y in h:
		for x in w:
			var v := 0.82 + 0.08 * sin(x * 0.11 + phase[y]) + rng.randf_range(-0.04, 0.04)
			if (y + int(sin(x * 0.07) * 1.5)) % 6 == 0:
				v -= 0.18
			img.set_pixel(x, y, Color(v, v, v))
	for k in 2:
		var cx := rng.randi_range(10, w - 10)
		var cy := rng.randi_range(5, h - 5)
		for dy in range(-2, 3):
			for dx in range(-3, 4):
				if dx * dx / 9.0 + dy * dy / 4.0 <= 1.0:
					img.set_pixel(cx + dx, cy + dy, Color(0.5, 0.5, 0.5) if dx * dx + dy * dy > 2 else Color(0.38, 0.38, 0.38))
	return ImageTexture.create_from_image(img)


func _label(text: String, size: int, c: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = _font
	l.font_size = size
	l.pixel_size = 0.0022
	l.modulate = c
	l.outline_size = 0
	l.shaded = true
	l.double_sided = false
	l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	return l


func _box(size: Vector3, pos: Vector3, c: Color, wood: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	if wood and _wood != null:
		m.albedo_texture = _wood
		m.albedo_color = c.lightened(0.25)
		m.uv1_scale = Vector3(maxf(size.x, 0.3), maxf(size.y, 0.3) * 4.0, 1.0)
		m.uv1_offset = Vector3(randf(), randf(), 0.0)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	else:
		m.metallic = 0.6 if c == C_BRASS or c == C_BRASS_LO else 0.0
		m.roughness = 0.45 if m.metallic > 0.0 else 0.9
	bm.material = m
	mi.mesh = bm
	mi.position = pos
	add_child(mi)
	return mi
