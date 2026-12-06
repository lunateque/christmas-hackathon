class_name Titles
extends RefCounted
## Funny titles for the result screen: [[title, name, note], ...], already translated.

## score: id -> {snow, hits, taken, stolen} (the room keeps it), names: id -> player name.
static func coop(score: Dictionary, names: Dictionary) -> Array:
	var out := []
	var top_snow: Variant = _most(score, "snow")
	for e in [["hits", "Chief pest", "%d hits on teammates"],
			["stolen", "Mouse feeder", "The mice got %d worth of loot"],
			["snow", "Did it all for everyone", "%d snow to the furnace"],
			["taken", "Walking target", "Got hit %d times"]]:
		var id: Variant = _most(score, e[0])
		if id != null:
			out.append(_entry(e[1], names.get(id, _t("Someone")), e[2], score[id][e[0]]))
	if score.size() > 1:
		var low: Variant = _least(score, "snow")
		if low != null and low != top_snow:
			out.append(_entry("Tourist", names.get(low, _t("Someone")), "Only %d snow, but what a view", score[low]["snow"]))
	return out


## One title for a solo session. s: {won, cleared, melted, mice, stolen, hits, thrown}.
static func solo(s: Dictionary, pname: String) -> Array:
	var melted := float(s.get("melted", 0.0))
	var stolen := float(s.get("stolen", 0.0))
	if stolen > 0.0 and stolen >= melted * 0.25:
		return [_entry("Mouse feeder", pname, "The mice got %d worth of loot", stolen)]
	if int(s.get("hits", 0)) >= 3:
		return [_entry("Snowball sniper", pname, "%d mice taken down with snowballs", s["hits"])]
	if bool(s.get("won", false)):
		return [_entry("Did it all for everyone", pname, "Saved Christmas all alone", 0)]
	if int(s.get("thrown", 0)) >= 20:
		return [_entry("Chief pest", pname, "%d snowballs thrown just for fun", s["thrown"])]
	if float(s.get("cleared", 0.0)) < 0.3:
		return [_entry("Tourist", pname, "Had a nice walk around town", 0)]
	return [_entry("Hard worker", pname, "%d snow to the furnace", melted)]


static func _entry(title: String, pname: String, note: String, v: Variant) -> Array:
	var n := _t(note)
	if "%d" in n:
		n = n % int(roundf(float(v)))
	return [_t(title), str(pname), n]


static func _most(score: Dictionary, key: String) -> Variant:
	var best: Variant = null
	var best_v := 0.0
	for id in score:
		var v := float(score[id].get(key, 0.0))
		if v > best_v:
			best_v = v
			best = id
	return best


static func _least(score: Dictionary, key: String) -> Variant:
	var best: Variant = null
	var best_v := INF
	for id in score:
		var v := float(score[id].get(key, 0.0))
		if v < best_v:
			best_v = v
			best = id
	return best


static func _t(s: String) -> String:
	return TranslationServer.translate(s)
