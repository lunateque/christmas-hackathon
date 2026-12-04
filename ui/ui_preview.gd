extends Node
## Standalone check of the HUD and the shop with fake data.
## Interactive: run the scene, keys 1-7 switch states (close the shop with ESC first).
## Capture: godot --path . res://ui/ui_preview.tscn -- --capture <dir>   (saves every state at 1280x720 and 2940x1846)

@onready var hud: Hud = $Hud
@onready var shop: Shop = $Shop
@onready var backdrop_layer: CanvasLayer = $Backdrop

var _bg: Control

const CATALOG := [
	{"id": "shovel", "tab": "tools", "name": "Shovel", "description": "A trusty shovel for clearing snow.",
		"price": 0, "icon": "res://assets/ui/icons/shovel.png",
		"stats": [{"icon": "volume", "label": "Snow per scoop", "value": "1"}, {"icon": "speed", "label": "Speed", "value": "Medium"}]},
	{"id": "scraper", "tab": "tools", "name": "Scraper", "description": "Pushes a wide band of snow ahead of you.",
		"price": 150, "icon": "res://assets/ui/icons/scraper.png",
		"stats": [{"icon": "volume", "label": "Snow per scoop", "value": "3"}, {"icon": "speed", "label": "Speed", "value": "Medium"}]},
	{"id": "snowplow", "tab": "tools", "name": "Wind-up Snowplow", "description": "A clockwork machine. Wind it up, drive it, and it scoops snow into its hopper.",
		"price": 1200, "icon": "res://assets/ui/icons/snowplow.png",
		"stats": [{"icon": "volume", "label": "Snow per scoop", "value": "12"}, {"icon": "speed", "label": "Speed", "value": "Fast"},
			{"icon": "capacity", "label": "Hopper", "value": "60"}, {"icon": "wind", "label": "Wind-up use", "value": "Low"}]},
	{"id": "bulldozer", "tab": "tools", "name": "Steam Bulldozer", "description": "Clears huge areas in one pass.",
		"price": 9000, "icon": "res://assets/ui/icons/bulldozer.png",
		"stats": [{"icon": "volume", "label": "Snow per scoop", "value": "40"}, {"icon": "speed", "label": "Speed", "value": "Slow"},
			{"icon": "capacity", "label": "Hopper", "value": "240"}]},
	{"id": "sled", "tab": "transport", "name": "Sled", "description": "Follows you around and holds extra snow.",
		"price": 400, "icon": "res://assets/ui/icons/sled.png",
		"stats": [{"icon": "capacity", "label": "Extra snow", "value": "+20"}]},
	{"id": "bucket_1", "tab": "upgrades", "name": "Bigger Bucket I", "description": "Holds more snow per trip.",
		"price": 250, "icon": "res://assets/ui/icons/bucket_1.png",
		"stats": [{"icon": "capacity", "label": "Bucket", "value": "10 → 16"}]},
	{"id": "bucket_2", "tab": "upgrades", "name": "Bigger Bucket II", "description": "Holds even more snow per trip.",
		"price": 900, "icon": "res://assets/ui/icons/bucket_2.png",
		"stats": [{"icon": "capacity", "label": "Bucket", "value": "16 → 25"}]},
]

var STATES := ["digging", "bucket_full", "receiver", "shop_affordable", "shop_poor", "shop_owned", "edge"]


func _ready() -> void:
	_bg = Control.new()
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.draw.connect(_draw_bg)
	backdrop_layer.add_child(_bg)
	var args := OS.get_cmdline_user_args()
	var i := args.find("--capture")
	if i >= 0:
		var dir := args[i + 1] if i + 1 < args.size() else "user://ui_capture"
		_capture(dir)
	else:
		_apply("digging")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var n: int = event.keycode - KEY_1
		if n >= 0 and n < STATES.size():
			_apply(STATES[n])


var _mode := "town"

func _draw_bg() -> void:
	var sz := _bg.size
	if _mode == "town":
		# night sky, distant warm windows, bright snow drift lower-left (legibility test)
		for y in range(0, int(sz.y), 4):
			var t := y / sz.y
			var c := Color("141a33").lerp(Color("2c3763"), t * 1.6) if t < 0.55 else Color("7f89bd").lerp(Color("cfd6f0"), (t - 0.55) * 2.0)
			_bg.draw_rect(Rect2(0, y, sz.x, 4), c)
		for k in 14:
			_bg.draw_rect(Rect2(160 + k * 78, sz.y * 0.46 - (k % 3) * 14, 16, 20), Color("f0c85a"))
		_bg.draw_rect(Rect2(0, sz.y * 0.78, sz.x * 0.45, sz.y * 0.22), Color("eef1fb"))
		_bg.draw_rect(Rect2(sz.x * 0.6, 0, sz.x * 0.4, sz.y * 0.2), Color("a9b3dc"))
	else:
		# stand-in for the real 3D workshop seen through ShopCamera: warm dark wood, a lamp glow on the left
		for y in range(0, int(sz.y), 4):
			_bg.draw_rect(Rect2(0, y, sz.x, 4), Color("55331f").lerp(Color("241c2b"), y / sz.y))
		for r in range(12, 0, -1):
			_bg.draw_circle(Vector2(sz.x * 0.16, sz.y * 0.45), r * 22.0, Color(0.94, 0.6, 0.25, 0.035))
		_bg.draw_rect(Rect2(sz.x * 0.08, sz.y * 0.3, sz.x * 0.17, sz.y * 0.55), Color("17131c"))   # shopkeeper silhouette
		_bg.draw_rect(Rect2(0, sz.y * 0.78, sz.x, sz.y * 0.22), Color("3b2418"))                  # counter


func _set_mode(m: String) -> void:
	_mode = m
	_bg.queue_redraw()


func _apply(state: String) -> void:
	var vp := get_viewport().get_visible_rect().size
	if shop.is_open():
		shop.close()
	for c in hud._toasts.get_children():
		c.queue_free()
	hud.set_hud_visible(true)
	match state:
		"digging":
			_set_mode("town")
			hud.set_objective("Collect snow", 7, 10)
			hud.set_currency(240)
			hud.set_prompts([{"keys": ["LMB"], "text": "Dig"}, {"keys": ["RMB"], "text": "Drop snow"}])
			hud.set_crosshair(true, false)
			hud.set_world_marker(false)
			hud.show_notification("Scraper equipped", "res://assets/ui/icons/scraper.png")
		"bucket_full":
			_set_mode("town")
			hud.set_objective("Bucket full", 10, 10)
			hud.set_currency(240)
			hud.set_prompts([{"keys": ["RMB"], "text": "Drop snow"}])
			hud.set_crosshair(true, false)
			hud.set_world_marker(true, Vector2(vp.x * 0.68, vp.y * 0.5), "res://assets/ui/icons/bucket_1.png")
			hud.show_notification("Bucket full. Take the snow to Drosselmeyer's workshop.")
		"receiver":
			_set_mode("workshop")
			hud.set_objective("Deliver snow", 10, 10)
			hud.set_currency(240)
			hud.set_prompts([{"keys": ["E"], "text": "Place bucket"}])
			hud.set_crosshair(true, true)
			hud.set_world_marker(true, Vector2(vp.x * 0.5, vp.y * 0.56), "")
			hud.set_currency(280)
			hud.show_notification("+40 acorns", "res://assets/ui/icons/acorn.png")
		"shop_affordable":
			_set_mode("workshop")
			hud.set_hud_visible(false)
			shop.open(CATALOG, 1400, {"shovel": true}, "shovel")
			shop._set_sel(1)
		"shop_poor":
			_set_mode("workshop")
			hud.set_hud_visible(false)
			shop.open(CATALOG, 240, {"shovel": true}, "shovel")
			shop._set_sel(3)
		"shop_owned":
			_set_mode("workshop")
			hud.set_hud_visible(false)
			shop.open(CATALOG, 1400, {"shovel": true}, "shovel")
			shop._set_sel(1)
			shop.refresh(1250, {"shovel": true, "scraper": true, "bucket_1": true}, "shovel")
		"edge":
			_set_mode("town")
			hud.set_objective("An extremely long objective title that will certainly not fit in the corner", 123456789, 987654321)
			hud.set_currency(2147483647)
			hud.set_prompts([{"keys": ["W", "A", "S", "D"], "text": "Move"}, {"keys": ["SPACE"], "text": "Jump"},
				{"keys": ["UP", "DOWN"], "text": "Scroll"}, {"keys": ["ESC"], "text": "A very long prompt label that goes on and on and on"}])
			hud.set_crosshair(true, true)
			hud.set_world_marker(true, Vector2(-500, 99999), "res://missing/icon.png")
			hud.show_notification("A long notification: the steam bulldozer has been parked next to the intake hatch on the outside wall of the workshop, ready for another run across the square.", "res://missing.png")


func _capture(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	for res in [Vector2i(1280, 720), Vector2i(2940, 1846)]:
		DisplayServer.window_set_size(res)
		for k in 6:
			await get_tree().process_frame
		for st in STATES:
			_apply(st)
			await get_tree().create_timer(0.9).timeout
			if st == "shop_owned":
				await _grab(dir, "%s_%d" % [st, res.x])
				shop._switch_tab(1)
				await get_tree().create_timer(0.3).timeout
				await _grab(dir, "%s_transport_%d" % [st, res.x])
				shop._switch_tab(1)
				await get_tree().create_timer(0.3).timeout
				await _grab(dir, "%s_upgrades_%d" % [st, res.x])
				continue
			await _grab(dir, "%s_%d" % [st, res.x])
	get_tree().quit()


func _grab(dir: String, name_: String) -> void:
	RenderingServer.force_draw(false, 0.0)
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png(dir.path_join(name_ + ".png"))
	print("captured ", name_, " ", img.get_size())
