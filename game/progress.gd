class_name Progress
extends RefCounted
## The player's wallet, inventory and the snow he carries.

signal acorns_changed(amount: int)

var acorns := 0
var owned := {Catalog.START_TOOL: true}
var equipped := Catalog.START_TOOL
var bucket := 0.0
var sled := 0.0
## Pranks in the pocket: id -> count (fireworks, earmuffs). Not saved.
var stock := {}


## Which bucket model the player has: "" (the starting one), "_big" or "_huge". Scenes are
## res://scenes/art/bucket<look>.tscn and hands_bucket<look>.tscn.
func bucket_look() -> String:
	if owned.has("bucket_2"):
		return "_huge"
	if owned.has("bucket_1"):
		return "_big"
	return ""


func bucket_capacity() -> int:
	var cap := Catalog.BASE_BUCKET
	for id in Catalog.BUCKET_CAPACITY:
		if owned.has(id):
			cap = maxi(cap, Catalog.BUCKET_CAPACITY[id])
	return cap


func has(id: String) -> bool:
	return owned.has(id)


func tool() -> Dictionary:
	return Catalog.TOOLS[equipped]


func bucket_full() -> bool:
	return bucket >= float(bucket_capacity()) - 0.001


func can_afford(id: String) -> bool:
	return acorns >= Catalog.price(id)


## Returns "" on success, or a short reason.
func buy(id: String) -> String:
	if Catalog.item(id).is_empty():
		return tr("Unknown item")
	if Catalog.is_consumable(id):
		if count(id) >= int(Catalog.item(id).get("max", 1)):
			return tr("Your pockets are full")
		if not can_afford(id):
			return tr("Not enough acorns")
		acorns -= Catalog.price(id)
		stock[id] = count(id) + 1
		acorns_changed.emit(acorns)
		return ""
	if owned.has(id):
		return tr("Already owned")
	if not can_afford(id):
		return tr("Not enough acorns")
	acorns -= Catalog.price(id)
	owned[id] = true
	if id == "bucket_2":
		owned["bucket_1"] = true      # the huge bucket outgrows the bigger one: it is not for sale any more
	if Catalog.is_hand_tool(id):
		equipped = id
	acorns_changed.emit(acorns)
	return ""


func equip(id: String) -> bool:
	if not owned.has(id) or not Catalog.is_hand_tool(id):
		return false
	equipped = id
	return true


func count(id: String) -> int:
	return int(stock.get(id, 0))


## Takes one prank out of the pocket; false if there is none.
func use(id: String) -> bool:
	if count(id) <= 0:
		return false
	stock[id] = count(id) - 1
	return true


func add_acorns(amount: int) -> void:
	acorns += amount
	acorns_changed.emit(acorns)


func add_to_bucket(units: float) -> float:
	var take := minf(units, float(bucket_capacity()) - bucket)
	bucket += maxf(take, 0.0)
	return maxf(take, 0.0)


## The wallet and what was bought are kept between launches, solo and online alike (user://progress.cfg;
## in a browser that is the page's storage). The snow being carried is not.
const SAVE_PATH := "user://progress.cfg"


func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("progress", "acorns", acorns)
	cfg.set_value("progress", "owned", owned.keys())
	cfg.set_value("progress", "equipped", equipped)
	var err := cfg.save(SAVE_PATH)
	if err != OK:
		push_warning("Progress: could not save (error %d)" % err)


## Returns true if a save was found.
func load_saved() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return false
	acorns = maxi(0, int(cfg.get_value("progress", "acorns", 0)))
	owned = {Catalog.START_TOOL: true}
	for id in cfg.get_value("progress", "owned", []):
		if not Catalog.item(str(id)).is_empty():
			owned[str(id)] = true
	var eq := str(cfg.get_value("progress", "equipped", Catalog.START_TOOL))
	equipped = eq if owned.has(eq) and Catalog.is_hand_tool(eq) else Catalog.START_TOOL
	return true


func add_to_sled(units: float) -> float:
	var take := minf(units, float(Catalog.SLED_CAPACITY) - sled)
	sled += maxf(take, 0.0)
	return maxf(take, 0.0)
