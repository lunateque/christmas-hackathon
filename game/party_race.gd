class_name PartyRace
extends RefCounted
## The race inside a co-op party: the town, the snow and the melter are shared, but every player has a score of
## their own, the snow they carried to the melter (the room counts it, so a client cannot fake it: room_host.gd
## "snow", sent to everyone as Net.session_stats about once a second). The HUD plate, the records board by the
## workshop door and the podium on the result screen all read the standings from here.


## [{id, name, snow}], the most snow first; ties keep the earlier player first. score: id -> {snow, ...},
## who: id -> name (the party). A player who left keeps their place if the room still counts them.
static func standings(score: Dictionary, who: Dictionary) -> Array:
	var out := []
	var seen := {}
	for id in who:
		out.append({"id": int(id), "name": str(who[id]), "snow": _snow(score, int(id))})
		seen[int(id)] = true
	for id in score:
		if not seen.has(int(id)):
			out.append({"id": int(id), "name": _t("Someone"), "snow": _snow(score, int(id))})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if not is_equal_approx(a["snow"], b["snow"]):
			return a["snow"] > b["snow"]
		return a["id"] < b["id"])
	return out


## 1-based place of `id` in a standings list, 0 when absent.
static func place_of(list: Array, id: int) -> int:
	for i in list.size():
		if int(list[i]["id"]) == id:
			return i + 1
	return 0


## The line under the place: how far ahead of the next one, or behind the one above. "" alone in the party.
static func gap_text(list: Array, id: int) -> String:
	var p := place_of(list, id)
	if p == 0 or list.size() < 2:
		return ""
	var me: float = list[p - 1]["snow"]
	if p == 1:
		var gap := int(roundf(me - float(list[1]["snow"])))
		if gap <= 0:
			return _t("Level with %s") % str(list[1]["name"])
		return _t("%d ahead of %s") % [gap, str(list[1]["name"])]
	var above: Dictionary = list[p - 2]
	var behind := int(roundf(float(above["snow"]) - me))
	if behind <= 0:
		return _t("Level with %s") % str(above["name"])
	return _t("%d behind %s") % [behind, str(above["name"])]


## The party's names as the room fixed them at the start: id -> name.
static func names() -> Dictionary:
	var out := {}
	var players: Dictionary = net().players
	for id in players:
		out[int(id)] = str(players[id].get("name", ""))
	return out


## The Net autoload, looked up at run time: scripts a test loads before the autoloads exist cannot name it.
static func net() -> Node:
	return (Engine.get_main_loop() as SceneTree).root.get_node("Net")


static func _snow(score: Dictionary, id: int) -> float:
	var s: Variant = score.get(id, score.get(str(id), {}))
	return float(s.get("snow", 0.0)) if s is Dictionary else 0.0


static func _t(s: String) -> String:
	return str(TranslationServer.translate(s))
