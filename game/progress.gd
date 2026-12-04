class_name Progress
extends RefCounted
## The player's wallet, inventory and the snow he carries.

signal acorns_changed(amount: int)

var acorns := 0
var owned := {Catalog.START_TOOL: true}
var equipped := Catalog.START_TOOL
var bucket := 0.0
var sled := 0.0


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
		return "Unknown item"
	if owned.has(id):
		return "Already owned"
	if not can_afford(id):
		return "Not enough acorns"
	acorns -= Catalog.price(id)
	owned[id] = true
	if Catalog.is_hand_tool(id):
		equipped = id
	acorns_changed.emit(acorns)
	return ""


func equip(id: String) -> bool:
	if not owned.has(id) or not Catalog.is_hand_tool(id):
		return false
	equipped = id
	return true


func add_acorns(amount: int) -> void:
	acorns += amount
	acorns_changed.emit(acorns)


func add_to_bucket(units: float) -> float:
	var take := minf(units, float(bucket_capacity()) - bucket)
	bucket += maxf(take, 0.0)
	return maxf(take, 0.0)


func add_to_sled(units: float) -> float:
	var take := minf(units, float(Catalog.SLED_CAPACITY) - sled)
	sled += maxf(take, 0.0)
	return maxf(take, 0.0)
