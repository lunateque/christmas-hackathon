class_name Catalog
extends RefCounted
## Every number of the economy lives here. The code reads these values directly,
## and the shop stats are generated from them, so what the shop shows is what the game does.

## Snow is counted in units. One cubic metre of dug snow is this many units.
const UNITS_PER_M3 := 50.0
## Acorns paid by the Snow Receiver for one unit of snow.
const ACORNS_PER_UNIT := 5
## How fast dug snow falls back, metres of depth per minute.
const REFILL_M_PER_MIN := 0.03

const START_TOOL := "shovel"
const BASE_BUCKET := 20

## Hand tools. scoop: units per swing; swing: seconds per swing; radius: crater radius in metres.
const TOOLS := {
	"shovel": {"scoop": 2.0, "swing": 0.6, "radius": 0.42, "scene": "res://scenes/art/hands_shovel.tscn"},
	"scraper": {"scoop": 4.0, "swing": 0.5, "radius": 0.7, "scene": "res://scenes/art/hands_scraper.tscn"},
}

## Driven machines. speed: m/s; blade: blade width in metres; rate: units scooped per second at full speed;
## hopper: capacity in units.
const MACHINES := {
	"snowplow": {"speed": 5.5, "blade": 1.8, "rate": 36.0, "hopper": 400, "scene": "res://scenes/art/snowplow.tscn"},
	"bulldozer": {"speed": 4.5, "blade": 3.0, "rate": 60.0, "hopper": 900, "scene": "res://scenes/art/bulldozer.tscn",
		# The art's Seat sits level with the cab rim and right behind the chimney: lift the eye over the rim
		# and shift it left so the chimney stands to the right of the view.
		"eye_offset": Vector3(-0.45, 0.55, 0.3)},
}

const SLED_CAPACITY := 60
const BUCKET_CAPACITY := {"bucket_1": 40, "bucket_2": 80}

const ITEMS := [
	{"id": "shovel", "tab": "tools", "name": "Shovel", "price": 0,
		"description": "A classic shovel for clearing snow."},
	{"id": "scraper", "tab": "tools", "name": "Scraper", "price": 450,
		"description": "A wide blade that pushes a big load of snow at once."},
	{"id": "snowplow", "tab": "tools", "name": "Wind-up Snowplow", "price": 4500,
		"description": "A clockwork machine that scoops snow as it drives."},
	{"id": "bulldozer", "tab": "tools", "name": "Steam Bulldozer", "price": 14000,
		"description": "Clears huge areas in a single pass."},
	{"id": "sled", "tab": "transport", "name": "Sled", "price": 1200,
		"description": "Follows you around and holds extra snow."},
	{"id": "bucket_1", "tab": "upgrades", "name": "Bigger Bucket", "price": 600,
		"description": "A larger bucket: more snow per trip."},
	{"id": "bucket_2", "tab": "upgrades", "name": "Huge Bucket", "price": 2400,
		"description": "Twice as big again. Fewer trips to the workshop."},
]


static func item(id: String) -> Dictionary:
	for it in ITEMS:
		if it["id"] == id:
			return it
	return {}


static func price(id: String) -> int:
	return int(item(id).get("price", 0))


static func is_hand_tool(id: String) -> bool:
	return TOOLS.has(id)


static func is_machine(id: String) -> bool:
	return MACHINES.has(id)


static func icon_path(id: String) -> String:
	return "res://assets/ui/icons/%s.png" % id


static func _fmt(v: float) -> String:
	return str(int(v)) if is_equal_approx(v, roundf(v)) else "%.1f" % v


static func stats(id: String) -> Array:
	if TOOLS.has(id):
		var t: Dictionary = TOOLS[id]
		return [
			{"icon": "volume", "label": "Snow per swing", "value": _fmt(t["scoop"])},
			{"icon": "speed", "label": "Swing time", "value": "%s s" % _fmt(t["swing"])},
			{"icon": "capacity", "label": "Snow per second", "value": _fmt(t["scoop"] / t["swing"])},
		]
	if MACHINES.has(id):
		var m: Dictionary = MACHINES[id]
		return [
			{"icon": "volume", "label": "Snow per second", "value": _fmt(m["rate"])},
			{"icon": "speed", "label": "Speed", "value": "%s m/s" % _fmt(m["speed"])},
			{"icon": "capacity", "label": "Hopper", "value": _fmt(m["hopper"])},
			{"icon": "wind", "label": "Blade width", "value": "%s m" % _fmt(m["blade"])},
		]
	if id == "sled":
		return [{"icon": "capacity", "label": "Extra capacity", "value": "+%d" % SLED_CAPACITY}]
	if BUCKET_CAPACITY.has(id):
		return [{"icon": "capacity", "label": "Bucket capacity", "value": str(BUCKET_CAPACITY[id])}]
	return []


## The array the UI shop expects (see the shared contract).
static func shop_items() -> Array:
	var out := []
	for it in ITEMS:
		var d: Dictionary = it.duplicate()
		d["icon"] = icon_path(it["id"])
		d["stats"] = stats(it["id"])
		out.append(d)
	return out


# --- Finale: the race to midnight (game/finale.gd). A separate block, apart from the balance numbers above.
## Real seconds from the start of a session to midnight (the tower clock runs 4 pm -> 12 am, one hour a minute).
const MIDNIGHT_SECONDS := 480.0
## Share of the snow in the SnowArea (against the volume at the start of the session) to clear for a win.
const CLEAR_GOAL := 0.9
## The tower clock shows this hour when the session starts.
const CLOCK_START_HOUR := 16.0
