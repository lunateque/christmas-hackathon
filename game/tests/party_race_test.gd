extends "res://game/tests/play_test.gd"
## The party race in co-op: standings, the HUD plate, the race board, the podium, the record of a party, headless:
##   godot --headless --fixed-fps 60 -s res://game/tests/party_race_test.gd      (with a window: -- --shots <dir>)


func _run() -> void:
	while not main.ready_done:
		await process_frame
	await bot.frames(10)
	for step in [_standings, _gap, _hud_plate, _board, _podium, _record_entry]:
		print("\n== ", step.get_method())
		await step.call()
	print("\nchecks: %d, failures: %d" % [bot.checks, bot.failures.size()])
	for f in bot.failures:
		print("FAILED: ", f)
	await Audio.shutdown()
	quit(1 if bot.failures.size() > 0 else 0)


const SCORE := {
	1: {"snow": 300.0, "hits": 0, "taken": 0, "stolen": 0.0},
	2: {"snow": 900.0, "hits": 0, "taken": 0, "stolen": 0.0},
	3: {"snow": 300.0, "hits": 0, "taken": 0, "stolen": 0.0},
	4: {"snow": 40.0, "hits": 0, "taken": 0, "stolen": 0.0}}
const NAMES := {1: "Anna", 2: "Bek", 3: "Dana", 4: "Erzhan"}


func _standings() -> void:
	var list := PartyRace.standings(SCORE, NAMES)
	bot.check(list.map(func(e): return e["name"]) == ["Bek", "Anna", "Dana", "Erzhan"],
		"the most snow first, ties by id (%s)" % [list])
	bot.check(PartyRace.place_of(list, 3) == 3 and PartyRace.place_of(list, 9) == 0, "places")
	var left := PartyRace.standings({5: {"snow": 50.0}}, {1: "Anna"})
	bot.check(left.size() == 2 and left[0]["id"] == 5, "a player who left keeps their snow (%s)" % [left])
	var str_keys := PartyRace.standings({"1": {"snow": 10.0}}, {1: "Anna"})
	bot.check(str_keys.size() == 1 and str_keys[0]["snow"] == 10.0, "string ids from the wire count too")


func _gap() -> void:
	TranslationServer.set_locale("en")
	var list := PartyRace.standings(SCORE, NAMES)
	bot.check(PartyRace.gap_text(list, 2) == "600 ahead of Anna", "the leader's lead (%s)" % PartyRace.gap_text(list, 2))
	bot.check(PartyRace.gap_text(list, 4) == "260 behind Dana", "the gap to the one above")
	bot.check(PartyRace.gap_text(list, 3) == "Level with Anna", "a tie")
	bot.check(PartyRace.gap_text(PartyRace.standings({}, {1: "Anna"}), 1) == "", "alone, no gap")
	TranslationServer.set_locale("ru")
	bot.check(PartyRace.gap_text(list, 4) == "Отстаёшь на 260, впереди Dana", "russian (%s)" % PartyRace.gap_text(list, 4))
	TranslationServer.set_locale("en")


func _hud_plate() -> void:
	var hud: Node = main.hud
	hud.set_race(true, 2, 4, "260 behind Dana")
	await bot.frames(2)
	bot.check(hud.race_visible(), "the race plate shows")
	var box: Control = hud.find_child("Race", true, false)
	bot.check(box != null and box.find_children("*", "Label", true, false).any(func(l): return l.text == "Place 2 of 4"),
		"the plate says the place")
	await bot.shot("race_plate")
	hud.set_map_open(true)
	bot.check(not hud.race_visible(), "the map hides the plate")
	hud.set_map_open(false)
	bot.check(hud.race_visible(), "and brings it back")
	hud.set_race(false)
	bot.check(not hud.race_visible(), "solo has no plate")


func _board() -> void:
	var Net: Node = root.get_node("Net")
	var b: RecordBoard = main.board
	var keep_players: Dictionary = Net.players
	var keep_stats: Dictionary = Net.session_stats
	Net.players = {}
	for id in NAMES:
		Net.players[id] = {"name": NAMES[id], "slot": id - 1}
	Net.session_stats = SCORE
	b._fill_race()
	var r0: Dictionary = b._rows[0]
	bot.check((r0["name"] as Label3D).text == "Bek" and (r0["value"] as Label3D).text == "900", "the race board leads with Bek")
	bot.check((b._rows[4]["name"] as Label3D).text == "", "empty rows past the party")
	# twelve players, me last: the tenth row is mine with my real place
	var big := {}
	var names := {}
	for i in 12:
		big[i + 10] = {"snow": 1000.0 - i * 10.0}
		names[i + 10] = "P%d" % i
	big[Net.my_id()] = {"snow": 0.0}
	names[Net.my_id()] = "Me"
	Net.players = {}
	for id in names:
		Net.players[id] = {"name": names[id], "slot": 0}
	Net.session_stats = big
	b._fill_race()
	var last: Dictionary = b._rows[RecordBoard.ROWS - 1]
	bot.check((last["name"] as Label3D).text == "Me" and (last["rank"] as Label3D).text == "13",
		"my row at the bottom with my place (%s %s)" % [(last["rank"] as Label3D).text, (last["name"] as Label3D).text])
	bot.check((last["name"] as Label3D).modulate == RecordBoard.C_MINE, "my row in raspberry")
	Net.players = keep_players
	Net.session_stats = keep_stats
	b._fill()
	bot.check((b._rows[0]["rank"] as Label3D).text == "1", "back to the records")


func _podium() -> void:
	var list := PartyRace.standings(SCORE, NAMES)
	var r := ResultScreen.new()
	r.setup(true, {"seconds": 3700.0, "days": 3, "party": 4, "melted": 1540.0, "earned": 3000, "cleared": 1.0, "mice": 2, "machines": 1,
		"online": true, "standings": list, "me": 4, "titles": Titles.coop(SCORE, NAMES)})
	main.add_child(r)
	await bot.seconds(7.0)
	var podium: Control = r.find_child("Podium", true, false)
	bot.check(podium != null, "the podium shows")
	if podium != null:
		var texts := podium.find_children("*", "Label", true, false).map(func(l): return l.text)
		bot.check("Bek" in texts and "Anna" in texts and "Dana" in texts and not "Erzhan" in texts, "the top three stand on it (%s)" % [texts])
		bot.check("Place 4 of 4" in texts, "my place under it when I am not on it")
	await bot.shot("result_podium")
	r.queue_free()
	await bot.frames(2)


func _record_entry() -> void:
	var e := {"id": "abcd1234", "name": "Bek", "seconds": 3700.0, "days": 3, "party": 4}
	var src: GDScript = load("res://game/net/lobby_server.gd")
	var srv: Object = src.new()
	var out: Variant = srv._valid_entry(e)
	bot.check(out is Dictionary and int(out.get("party", 0)) == 4, "the server keeps the party size (%s)" % [out])
	var solo: Variant = srv._valid_entry({"id": "abcd1234", "name": "Bek", "seconds": 3700.0})
	bot.check(solo is Dictionary and int(solo.get("party", 0)) == 1, "a solo run is a party of one (%s)" % [solo])
	var old: Variant = srv._valid_entry({"id": "abcd1234", "name": "Bek", "won": true, "hours": 23.5, "cleared": 0.93})
	bot.check(old == null, "an entry of the old midnight race is refused")
	bot.check(Records.better({"seconds": 3000.0}, {"seconds": 3600.0}), "the faster clearing ranks higher")
	bot.check(Records.better({"seconds": 3000.0, "party": 4}, {"seconds": 3000.0, "party": 1}), "on a tie the bigger party ranks higher")
	if srv is Node:
		(srv as Node).free()
