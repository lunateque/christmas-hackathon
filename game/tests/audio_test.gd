extends "res://game/tests/play_test.gd"
## Audio: sound files and credits, buses, engine and music state across shop, pause and replay. Headless:
##   godot --headless --fixed-fps 60 -s res://game/tests/audio_test.gd


func _run() -> void:
	while not main.ready_done:
		await process_frame
	bot.process_mode = Node.PROCESS_MODE_ALWAYS
	await bot.frames(10)
	for step in [_files, _buses, _driver_probe, _machine_exit, _shop_ducking, _pause_box, _bells_paused,
			_sled_spike, _midnight_driving_and_strike_leak]:
		print("\n== ", step.get_method())
		await step.call()
	Engine.time_scale = 1.0
	print("\nchecks: %d, failures: %d" % [bot.checks, bot.failures.size()])
	for f in bot.failures:
		print("FAILED: ", f)
	paused = false
	await bot.seconds(14.0)
	await Audio.shutdown()
	quit(1 if bot.failures.size() > 0 else 0)


func au() -> Audio:
	return main.audio


func vol(p: Node) -> float:
	return p.volume_db


func desc(p: Node) -> String:
	return "%s vol %.1f playing %s paused %s" % [p.name, p.volume_db, p.playing, p.stream_paused]


# --- 1. Files and credits --------------------------------------------------------------------
func _files() -> void:
	var used := {}
	for id in Audio.SOUNDS:
		for f in Audio.SOUNDS[id]["files"]:
			used[f] = true
	for id in Audio.LOOPS:
		used[Audio.LOOPS[id]["file"]] = true
	used[Audio.MUSIC_BOX["file"]] = true
	var menu_sfx: Dictionary = load("res://ui/main_menu.gd").get_script_constant_map().get("SFX", {})
	for k in menu_sfx:
		used[menu_sfx[k]] = true
	used["music_bed"] = true
	used["amb_wind"] = true
	used["fw_whistle"] = true   # loaded directly by game/fireworks.gd
	var missing := []
	for f in used:
		if not ResourceLoader.exists(Audio.DIR + f + ".ogg") and not ResourceLoader.exists(Audio.DIR + f + ".wav"):
			missing.append(f)
	bot.check(missing.is_empty(), "every referenced sound file exists (missing %s)" % [missing])
	var on_disk := []
	for f in DirAccess.get_files_at(Audio.DIR):
		if f.ends_with(".ogg") or f.ends_with(".wav"):
			on_disk.append(f.get_basename())
	var unused := []
	for f in on_disk:
		if not used.has(f):
			unused.append(f)
	bot.check(unused.is_empty(), "every file on disk is used (unused %s)" % [unused])
	# CREDITS: expand "name_0..4" ranges and "a, b" lists in the first table column
	var credited := {}
	var txt := FileAccess.get_file_as_string(Audio.DIR + "CREDITS.md")
	for line in txt.split("\n"):
		if not line.begins_with("| ") or line.begins_with("| File") or line.begins_with("| ---"):
			continue
		var cell := line.split("|")[1].strip_edges()
		for part in cell.split(","):
			part = part.strip_edges()
			var rx := RegEx.create_from_string("^([a-z_]+?)(\\d+)\\.\\.(\\d+)$")
			var m := rx.search(part)
			if m != null:
				for i in range(int(m.get_string(2)), int(m.get_string(3)) + 1):
					credited[m.get_string(1) + str(i)] = true
			else:
				credited[part] = true
	var uncredited := []
	for f in on_disk:
		if not credited.has(f):
			uncredited.append(f)
	bot.check(uncredited.is_empty(), "every file has a CC0 entry in CREDITS.md (missing %s)" % [uncredited])
	bot.check(txt.count("CC0") >= 1, "CREDITS states CC0")


# --- 2. Buses ------------------------------------------------------------------------------
func _buses() -> void:
	var names := []
	for i in AudioServer.bus_count:
		names.append(str(AudioServer.get_bus_name(i)))
	print("  buses ", names)
	var bad := []
	for id in Audio.SOUNDS:
		var b := str(Audio.SOUNDS[id].get("bus", "SFX"))
		if not b in names:
			bad.append(id + ":" + b)
	for id in Audio.LOOPS:
		if not str(Audio.LOOPS[id]["bus"]) in names:
			bad.append(id + ":" + str(Audio.LOOPS[id]["bus"]))
	bot.check(bad.is_empty(), "every bus used by Audio exists (%s)" % [bad])
	for i in AudioServer.bus_count:
		print("  bus %s vol %.1f mute %s" % [AudioServer.get_bus_name(i), AudioServer.get_bus_volume_db(i), AudioServer.is_bus_mute(i)])


# --- 3. Does the dummy driver advance playback? -------------------------------------------------
var _driver_runs := false

func _driver_probe() -> void:
	Audio.play("unload")       # 2.5 s
	await bot.frames(2)
	var p: AudioStreamPlayer = null
	for v in au()._voices:
		if v.playing and v.stream != null and v.stream.resource_path.ends_with("unload.ogg"):
			p = v
	if p == null:
		print("  no voice plays unload")
		return
	await bot.seconds(1.0)
	var pos := p.get_playback_position()
	_driver_runs = pos > 0.3
	print("  dummy driver: playback position after 1 s = %.2f, playing %s" % [pos, p.playing])
	await bot.seconds(2.0)
	print("  after 3 s: playing %s" % p.playing)


# --- 4. Machine engine after getting out -------------------------------------------------------
func _machine_exit() -> void:
	progress().acorns = Catalog.price("snowplow")
	main._on_purchase_requested("snowplow")
	var m: Machine = main.machines["snowplow"]
	main._enter_machine(m)
	await bot.seconds(1.5)
	var p: Node = au()._machine_loops.get("snowplow")
	bot.check(p != null and p.playing and vol(p) > -20.0, "engine idles while driven (%s)" % [desc(p) if p else "none"])
	main._exit_machine()
	await bot.seconds(3.0)
	bot.check(not p.playing and vol(p) <= Audio.SILENT_DB, "engine stops after getting out (%s)" % desc(p))


# --- 5. Music bed ducking after the shop ---------------------------------------------------------
func _shop_ducking() -> void:
	var a := au()
	var box_pos: Vector3 = a._music.global_position
	print("  box parent %s at %s" % [a._music.get_parent().name, box_pos])
	# stand 2 m from the box, inside
	var pl := bot.player()
	pl.global_position = box_pos + Vector3(2.0, 0, 0)
	await bot.seconds(4.0)
	var bed: Node = a._loops["music"]
	print("  near box: bed %s / box %s, nearness %.2f, inside %s" % [desc(bed), desc(a._music), a._box_nearness(),
		main.world.is_inside(main.cam.global_position - Vector3.UP * 0.5)])
	main.open_shop()
	await bot.seconds(3.0)
	print("  in shop: bed %s / box %s" % [desc(bed), desc(a._music)])
	main.shop.close()
	await bot.frames(2)
	bot.check(main.mode == main.Mode.WALK, "shop closed")
	pl.global_position = main.world.marker("PlayerSpawn").origin + Vector3.UP * 0.5
	await bot.seconds(5.0)
	print("  outdoors 5 s later: bed %s / box %s" % [desc(bed), desc(a._music)])
	bot.check(absf(vol(bed) - Audio.LOOPS["music"]["db"]) < 1.0 and bed.playing,
		"the music bed is back at full level outdoors after the shop (%.1f dB)" % vol(bed))
	bot.check(vol(a._music) <= Audio.SILENT_DB + 0.1, "the music box is silent outdoors (%.1f dB)" % vol(a._music))


# --- 6. Music box and bed while the tree is paused --------------------------------------------------
func _pause_box() -> void:
	var a := au()
	var pl := bot.player()
	pl.global_position = a._music.global_position + Vector3(2.0, 0, 0)
	await bot.seconds(4.0)
	var bed: Node = a._loops["music"]
	var c0: int = Audio.counts.get("music_box", 0)
	print("  before pause: bed %s / box %s" % [desc(bed), desc(a._music)])
	paused = true
	await bot.seconds(4.0)
	var c1: int = Audio.counts.get("music_box", 0)
	print("  paused 4 s: bed %s / box %s, music_box restarts %d" % [desc(bed), desc(a._music), c1 - c0])
	bot.check(c1 - c0 <= 1, "the music box is not restarted every frame while paused (%d starts)" % (c1 - c0))
	bot.check(vol(bed) < Audio.LOOPS["music"]["db"] - 6.0, "the bed stays ducked next to the paused box (%.1f dB)" % vol(bed))
	paused = false
	await bot.seconds(1.0)
	print("  unpaused: bed %s / box %s pos %.1f" % [desc(bed), desc(a._music), a._music.get_playback_position()])


# --- 7. Town bells over a paused game ---------------------------------------------------------------
func _bells_paused() -> void:
	var a := au()
	bot.player().global_position = main.world.marker("PlayerSpawn").origin + Vector3.UP * 0.5
	await bot.seconds(1.0)
	paused = true
	var c0: int = Audio.counts.get("town_bells", 0)
	a._bells_in = 0.1
	await bot.seconds(0.5)
	var c1: int = Audio.counts.get("town_bells", 0)
	bot.check(c1 == c0, "no ambient town bells while the game is paused (%d)" % (c1 - c0))
	var live := []
	for p in a._all:
		if is_instance_valid(p) and p.playing and not p.stream_paused and p.volume_db > Audio.SILENT_DB:
			live.append("%s(%s, %.0f dB)" % [p.name, p.stream.resource_path.get_file() if p.stream else "?", p.volume_db])
	print("  audible while paused: ", live)
	paused = false
	await bot.frames(2)


# --- 8. Sled loop spike ---------------------------------------------------------------------------
func _sled_spike() -> void:
	progress().acorns = Catalog.price("sled")
	main._on_purchase_requested("sled")
	await bot.frames(3)
	var a := au()
	if not a._loops.has("sled"):
		print("  no sled loop")
		return
	var lp: Node = a._loops["sled"]
	var mx := Audio.SILENT_DB
	for i in 60:
		await bot.frames(1)
		mx = maxf(mx, vol(lp))
	bot.check(mx <= Audio.SILENT_DB + 1.0, "the parked sled is silent right after buying it (max %.1f dB)" % mx)


# --- 9. Midnight while driving, then Play again within the twelve strokes ------------------------------
func _midnight_driving_and_strike_leak() -> void:
	var m: Machine = main.machines["snowplow"]
	bot.player().global_position = m.global_position + Vector3(2.5, 0.5, 0)
	await bot.frames(2)
	main._enter_machine(m)
	await bot.seconds(1.0)
	var loop: Node = au()._machine_loops["snowplow"]
	var f: Finale = main.finale
	f.enabled = true
	f.time = Catalog.MIDNIGHT_SECONDS - 0.1
	var end: float = bot.game_time() + 5.0
	while not f.done and bot.game_time() < end:
		await bot.frames(1)
	bot.check(f.done and not f.won, "midnight reached")
	await bot.seconds(main.RESULT_DELAY + 0.3)
	bot.check(main.result != null and paused, "result screen up and paused")
	print("  engine on the result screen: ", desc(loop))
	bot.check(vol(loop) <= Audio.SILENT_DB, "the engine is silent on the result screen")
	var live := []
	for p in au()._all:
		if is_instance_valid(p) and p.playing and not p.stream_paused and p.volume_db > Audio.SILENT_DB:
			live.append("%s(%s, %.0f dB)" % [p.name, p.stream.resource_path.get_file() if p.stream else "?", p.volume_db])
	print("  audible on the result screen: ", live)
	var strikes_before: int = Audio.counts.get("clock_strike", 0)
	print("  strikes so far: %d" % strikes_before)
	# Play again right away
	var old: Node = main
	await create_timer(0.8, true, false, true).timeout   # the result screen ignores keys for its first 0.7 s
	await bot.tap(KEY_ENTER)
	var fresh: Node = null
	var main_script := load("res://game/main.gd")
	end = bot.game_time() + 10.0
	while fresh == null and bot.game_time() < end:
		await bot.frames(1)
		for c in root.get_children():
			if c != old and c.get_script() == main_script and not c.is_queued_for_deletion():
				fresh = c
	if not bot.check(fresh != null, "Play again starts a new game"):
		return
	main = fresh
	bot.main = fresh
	while not main.ready_done:
		await process_frame
	var at_start: int = Audio.counts.get("clock_strike", 0)
	await bot.seconds(12.0)
	var later: int = Audio.counts.get("clock_strike", 0)
	print("  strikes: before Play again %d, at new start %d, 12 s into the new session %d" % [strikes_before, at_start, later])
	bot.check(later == at_start, "no midnight strokes ring in the new session (%d rang)" % (later - at_start))
	bot.check(not main.finale.done, "the new session is running")
