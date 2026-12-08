class_name Catalog
extends RefCounted
## Every number of the economy lives here. The code reads these values directly,
## and the shop stats are generated from them, so what the shop shows is what the game does.

## Snow is counted in units. One cubic metre of dug snow is this many units.
const UNITS_PER_M3 := 50.0
## Acorns paid by the Snow Receiver for one unit of snow.
const ACORNS_PER_UNIT := 10
## How fast dug snow falls back, metres of depth per minute.
const REFILL_M_PER_MIN := 0.005

const START_TOOL := "shovel"
const BASE_BUCKET := 55

## Hand tools. scoop: units per swing; swing: seconds per swing; radius: crater radius in metres.
const TOOLS := {
	"shovel": {"scoop": 5.0, "swing": 0.6, "radius": 0.6, "scene": "res://scenes/art/hands_shovel.tscn"},
	"scraper": {"scoop": 12.0, "swing": 0.5, "radius": 1.0, "scene": "res://scenes/art/hands_scraper.tscn"},
}

## Driven machines. speed: m/s; blade: blade width in metres; rate: units scooped per second at full speed;
## hopper: capacity in units.
const MACHINES := {
	"snowplow": {"speed": 5.5, "blade": 2.8, "rate": 600.0, "hopper": 5000, "scene": "res://scenes/art/snowplow.tscn"},
	"bulldozer": {"speed": 7.0, "blade": 5.0, "rate": 1200.0, "hopper": 20000, "scene": "res://scenes/art/bulldozer.tscn",
		# The art's Seat sits level with the cab rim and right behind the chimney: lift the eye over the rim
		# and shift it left so the chimney stands to the right of the view.
		"eye_offset": Vector3(-0.45, 0.55, 0.3)},
}

const SLED_CAPACITY := 150
const BUCKET_CAPACITY := {"bucket_1": 100, "bucket_2": 200}

const ITEMS := [
	{"id": "shovel", "tab": "tools", "name": "Shovel", "price": 0,
		"description": "A plain old snow shovel."},
	{"id": "scraper", "tab": "tools", "name": "Scraper", "price": 600,
		"description": "A wide blade that pushes a big load of snow at once."},
	{"id": "snowplow", "tab": "tools", "name": "Wind-up Snowplow", "price": 1000,
		"description": "A clockwork machine that scoops snow as it drives."},
	{"id": "bulldozer", "tab": "tools", "name": "Steam Bulldozer", "price": 50000,
		"description": "Clears huge areas in a single pass."},
	{"id": "sled", "tab": "transport", "name": "Sled", "price": 1800,
		"description": "Follows you around and holds extra snow."},
	{"id": "bucket_1", "tab": "upgrades", "name": "Bigger Bucket", "price": 500,
		"description": "A larger bucket: more snow per trip."},
	{"id": "bucket_2", "tab": "upgrades", "name": "Huge Bucket", "price": 3000,
		"description": "Twice as big again. Fewer trips to the workshop."},
	# Pranks (game/fireworks.gd): bought again and again, kept in the pocket up to "max".
	{"id": "firecracker", "tab": "pranks", "name": "Firework Rocket", "price": 150, "consumable": true, "max": 5,
		"description": "Throw it with G. The bang dazes every nutcracker close by for a moment. Teammates too. You too."},
	{"id": "earmuffs", "tab": "pranks", "name": "Earmuffs", "price": 250, "consumable": true, "max": 3,
		"description": "Soak up one firework bang. They go on by themselves when a rocket bursts next to you."},
]

## Firework pranks. speed: m/s of the throw; fuse: seconds before it bursts in the air; radius: metres of the daze;
## stun: seconds dazed; mash: seconds each Space tap takes off; immune: seconds nobody can daze you again after a
## daze (or after the earmuffs took one); knock: m/s you are thrown back; cooldown: seconds between two throws.
const FIREWORK := {"speed": 15.5, "fuse": 1.3, "radius": 5.0, "stun": 2.5, "mash": 0.15, "immune": 5.0,
	"knock": 6.5, "cooldown": 1.5}
## Snowballs (F): tap for a quick snowball (~30% knockdown), hold up to 1.4 s for a giant heavy snowball
## with bigger knockback, more bucket spill (~55%) and high knockdown chance.
const SNOWBALL := {"speed": 16.0, "big_speed": 13.5, "stun": 1.0, "big_stun": 1.4, "knock": 3.0, "big_knock": 7.5,
	"spill": 0.35, "big_spill": 0.55, "cooldown": 0.6, "charge_time": 1.4, "knockdown_chance": 0.30,
	"big_knockdown_chance": 1.0, "knockdown_time": 1.35}


static func item(id: String) -> Dictionary:
	for it in ITEMS:
		if it["id"] == id:
			return _localized(it)
	return {}


static func _localized(it: Dictionary) -> Dictionary:
	var d: Dictionary = it.duplicate()
	d["name"] = _t(it["name"])
	d["description"] = _t(it["description"])
	return d


static func price(id: String) -> int:
	return int(item(id).get("price", 0))


static func is_hand_tool(id: String) -> bool:
	return TOOLS.has(id)


static func is_machine(id: String) -> bool:
	return MACHINES.has(id)


## Bought again and again (the pranks), never "owned".
static func is_consumable(id: String) -> bool:
	return bool(item(id).get("consumable", false))


static func icon_path(id: String) -> String:
	return "res://assets/ui/icons/%s.png" % id


static func _t(key: String) -> String:
	return str(TranslationServer.translate(key))


static func _fmt(v: float) -> String:
	return str(int(v)) if is_equal_approx(v, roundf(v)) else UiStyle.fmt_decimal(v)


static func stats(id: String) -> Array:
	if TOOLS.has(id):
		var t: Dictionary = tool_stats(id)
		return [
			{"icon": "volume", "label": _t("Snow per swing"), "value": _fmt(t["scoop"])},
			{"icon": "speed", "label": _t("Swing time"), "value": _t("%s s") % _fmt(t["swing"])},
			{"icon": "capacity", "label": _t("Snow per second"), "value": _fmt(t["scoop"] / t["swing"])},
		]
	if MACHINES.has(id):
		var m: Dictionary = machine_stats(id)
		return [
			{"icon": "volume", "label": _t("Snow per second"), "value": _fmt(m["rate"])},
			{"icon": "speed", "label": _t("Speed"), "value": _t("%s m/s") % _fmt(m["speed"])},
			{"icon": "capacity", "label": _t("Hopper"), "value": _fmt(m["hopper"])},
			{"icon": "wind", "label": _t("Blade width"), "value": _t("%s m") % _fmt(m["blade"])},
		]
	if id == "sled":
		return [{"icon": "capacity", "label": _t("Extra capacity"), "value": "+%d" % SLED_CAPACITY}]
	if BUCKET_CAPACITY.has(id):
		return [{"icon": "capacity", "label": _t("Bucket capacity"), "value": str(BUCKET_CAPACITY[id])}]
	if id == "firecracker":
		return [{"icon": "wind", "label": _t("Daze radius"), "value": _t("%s m") % _fmt(FIREWORK["radius"])},
			{"icon": "speed", "label": _t("Daze time"), "value": _t("%s s") % _fmt(FIREWORK["stun"])}]
	if id == "earmuffs":
		return [{"icon": "capacity", "label": _t("Bangs blocked"), "value": "1"}]
	return []


## The array the UI shop expects. stock: how many of each prank the player has.
static func shop_items(stock: Dictionary = {}) -> Array:
	var out := []
	for it in ITEMS:
		var d := _localized(it)
		d["icon"] = icon_path(it["id"])
		d["stats"] = stats(it["id"])
		if d.get("consumable", false):
			d["stats"].append({"icon": "capacity", "label": _t("In your pocket"),
				"value": "%d / %d" % [int(stock.get(it["id"], 0)), int(it.get("max", 1))]})
		out.append(d)
	return out


# --- The day and the end of the party (game/finale.gd). A separate block, apart from the balance numbers above.
## One party, no timer: the tower clock runs a day and night cycle and the party ends when the town is cleared.
## Real seconds of one full day on the tower clock: day 14 min (8 am -> 6 pm), evening 4 min (6 pm -> 9 pm),
## night 6 min (9 pm -> 8 am).
const DAY_SECONDS := 1440.0
## [phase, real seconds, clock hours it covers], in order from the start of a day.
const DAY_PHASES := [["day", 840.0, 10.0], ["evening", 240.0, 3.0], ["night", 360.0, 11.0]]
## The tower clock shows this hour when a party starts (and at the start of every day).
const DAY_START_HOUR := 8.0
## Share of the snow in the SnowArea (against the volume at the start of the party) to clear for the Christmas
## morning. Until the town has districts this is the one area to clear.
const CLEAR_GOAL := 0.9


static func tool_stats(id: String) -> Dictionary:
	return TOOLS[id]


static func machine_stats(id: String) -> Dictionary:
	return MACHINES[id]
