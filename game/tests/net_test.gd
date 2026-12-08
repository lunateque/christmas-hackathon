extends SceneTree
## Two-player online check, one process per player, against a real lobby service and room process.
## Run by tools/net_test.sh (it starts the lobby and both players). By hand:
##   godot --headless -- --lobby --local-only                                   (lobby; env below)
##   godot --headless -s res://game/tests/net_test.gd -- role=a file=/abs/code.txt
##   godot --headless -s res://game/tests/net_test.gd -- role=b file=/abs/code.txt
##   godot --headless -s res://game/tests/net_test.gd -- role=c file=/abs/code.txt
## with KONF_LOBBY_URL=ws://127.0.0.1:<lobby port> and KONF_ROOM_URL=ws://127.0.0.1:{port} in the environment.
##
## A creates a party, B joins by its code, A starts. A digs a hole and puts a full bucket on the belt.
## B must see the hole and both players' avatars; only A gets paid. A throws a firework at B: B is dazed and A hears
## about it. Then A hits B with a snowball: part of B's bucket spills and the room counts A's hits.
## C comes in by the code after the game has started: it gets the game at once, the party's time of day, A's hole and
## both avatars, and A sees C.

var role := "a"
var file := ""
var fails := 0
var net: Node
var main: Node
var seen := {}      # ids of the players whose state ever reached me (avatars come and go as players leave)
var shot := ""      # shot=/abs/file.png (windowed run): B walks up to A and saves a frame


func check(ok: bool, what: String) -> void:
	print("[%s] %s %s" % [role, "ok  " if ok else "FAIL", what])
	if not ok:
		fails += 1


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("role="):
			role = a.substr(5)
		elif a.begins_with("file="):
			file = a.substr(5)
		elif a.begins_with("shot="):
			shot = a.substr(5)
	_run()


func now() -> float:
	return Time.get_ticks_msec() / 1000.0


## Waits until cond() is true or `secs` pass; returns cond().
func wait_for(cond: Callable, secs: float) -> bool:
	var end := now() + secs
	while not cond.call() and now() < end:
		await process_frame
	return cond.call()


func sleep(secs: float) -> void:
	var end := now() + secs
	while now() < end:
		await process_frame


func _run() -> void:
	net = root.get_node("Net")
	GameSettings.load_and_apply()
	GameSettings.values["name"] = "Player" + role.to_upper()
	var reply := {}
	var got := func(r): reply.merge(r)
	net.lobby_reply.connect(got)
	if role == "a":
		net.request({"op": "create", "public": true})
	else:
		var ok_file := await wait_for(func(): return FileAccess.file_exists(file), 40.0)
		check(ok_file, "party code file appeared")
		if role == "c":     # the latecomer: only once the game runs
			check(await wait_for(func(): return FileAccess.file_exists(file + ".started"), 120.0), "the party has started")
			await sleep(6.0)
		var code := FileAccess.get_file_as_string(file).strip_edges()
		net.request({"op": "resolve", "code": code})
	check(await wait_for(func(): return not reply.is_empty(), 40.0), "lobby service answered")
	check(reply.get("op") == "room", "lobby gave a room (%s)" % str(reply))
	if reply.get("op") != "room":
		_finish()
		return
	net.join(str(reply["url"]))
	check(await wait_for(func(): return net.party.has("code"), 20.0), "joined the party")
	if role == "a":
		check(net.is_host(), "creator is the host")
		var f := FileAccess.open(file, FileAccess.WRITE)
		f.store_string(str(net.party["code"]))
		f.close()
		check(await wait_for(func(): return net.party.get("players", []).size() == 2, 60.0), "second player joined")
		net.start_game()
	check(await wait_for(func(): return net.in_game, 60.0), "game started")
	change_scene_to_file("res://scenes/main.tscn")
	check(await wait_for(func(): return current_scene != null and current_scene.get("ready_done") == true, 60.0), "game scene ready")
	main = current_scene
	net.player_state.connect(func(id: int, _d: Dictionary): seen[id] = true)
	if role == "a":
		FileAccess.open(file + ".started", FileAccess.WRITE).store_string("1")
	if role == "c":
		await _late_join()
		_finish()
		return
	await sleep(3.0)   # full snow arrives, avatars appear
	check(main.remotes != null and main.remotes.count() == 1, "sees the other player's avatar")
	var p := _snowy_point()
	check(p != Vector3.INF, "found deep snow to dig")
	# Baseline: the untouched snow depth (the other player may already have dug here on a slow machine).
	var d0: float = _rest_depth(p)
	if role == "a":
		main.snow.dig(p, 0.6, 0.15)
		check(main.snow.depth_at(p.x, p.z) < d0 - 0.05, "own dig shows at once")
		main.progress.bucket = 20.0
		main._place_bucket()
		var rate := Catalog.ACORNS_PER_UNIT
		check(await wait_for(func(): return main.progress.acorns == 20 * rate, 15.0),
			"own bucket paid: %d acorns" % main.progress.acorns)
		main.progress.add_acorns(6000)
		main._on_purchase_requested("sled")
		main._on_purchase_requested("snowplow")
		check(main.sled != null and main.machines.has("snowplow"), "bought a sled and a snowplow")
		var reports := []
		net.dazed_report.connect(func(victim: int, thrower: int, blocked: bool): reports.append([victim, thrower, blocked]))
		var b_id: int = main.remotes.ids()[0]
		var at: Vector3 = main.remotes.position_of(b_id) + Vector3.UP * 1.4
		main.fireworks.launch(net.my_id(), at, Vector3.DOWN * 3.0)
		net.send_firework(at, Vector3.DOWN * 3.0)
		check(await wait_for(func(): return reports.any(func(r): return r[0] == b_id and r[1] == net.my_id()), 10.0),
			"the other player reports being hit by my firework (%s)" % str(reports))
		await sleep(3.5)   # B's daze wears off
		var balls := []
		net.snowball_hit.connect(func(victim: int, thrower: int, spilled: float): balls.append([victim, thrower, spilled]))
		var aim: Vector3 = main.remotes.position_of(b_id) + Vector3.UP * 0.9
		var from := aim + Vector3(0.0, 0.3, 2.5)
		var vel := (aim - from).normalized() * 16.0
		main.snowballs.launch(net.my_id(), from, vel, 0.0)
		net.send_snowball(from, vel, 0.0)
		check(await wait_for(func(): return balls.any(func(r): return r[0] == b_id and r[1] == net.my_id()), 10.0),
			"the room reports my snowball hit (%s)" % str(balls))
		await sleep(2.0)   # B recovers, then A sends a full-charge giant snowball
		var aim2: Vector3 = main.remotes.position_of(b_id) + Vector3.UP * 0.9
		var big_from := aim2 + Vector3(0.0, 0.35, 2.5)
		var big_vel := (aim2 - big_from).normalized() * 14.0
		main.snowballs.launch(net.my_id(), big_from, big_vel, 1.0)
		net.send_snowball(big_from, big_vel, 1.0)
		check(await wait_for(func(): return balls.size() >= 2, 10.0),
			"the room reports my giant snowball hit (%s)" % str(balls))
		check(await wait_for(func(): return float(net.session_stats.get(net.my_id(), {}).get("hits", 0)) >= 3.0, 5.0),
			"the room counts my hits (%s)" % str(net.session_stats))
		check(net.room_time() > 5.0, "the room clock runs (%.1f)" % net.room_time())
		check(await wait_for(func(): return seen.size() == 2, 60.0),
			"sees the player who came in after the start (%d players seen)" % seen.size())
		await sleep(12.0)   # let B and C finish their checks before the room goes
	else:
		check(await wait_for(func(): return main.snow.depth_at(p.x, p.z) < d0 - 0.05, 15.0),
			"the other player's hole appears (%.2f -> %.2f)" % [d0, main.snow.depth_at(p.x, p.z)])
		if shot != "":
			await _shoot_other()
		await sleep(6.0)
		check(main.progress.acorns == 0, "not paid for the other player's bucket (%d)" % main.progress.acorns)
		check(await wait_for(func(): return main.fireworks.times_dazed > 0, 15.0), "dazed by the other player's firework")
		var got_big := [false]
		net.snowball.connect(func(_o: int, _p: Vector3, _v: Vector3, ch: float):
			if ch >= 0.95:
				got_big[0] = true)
		main.progress.bucket = 10.0
		check(await wait_for(func(): return main.snowballs.times_hit > 0, 20.0), "hit by the other player's snowball")
		check(main.progress.bucket < 10.0, "the snowball spilled part of the bucket (%.1f left)" % main.progress.bucket)
		check(await wait_for(func(): return got_big[0] and main.snowballs.times_hit >= 2, 20.0), "received synced giant snowball over network")
		check(main.snowballs.knocked_down() or main.snowballs.knockdowns > 0, "giant snowball knocked me down over network")
		var other: Dictionary = main.remotes._avatars.values()[0]
		check(await wait_for(func(): return other["sled"] != null and other["machines"].has("snowplow"), 15.0),
			"sees the other player's sled and snowplow")
		await wait_for(func(): return seen.size() == 2, 60.0)    # stay until the latecomer is in, so it sees me
		await sleep(8.0)
	_finish()


## C: in a party that is already playing.
func _late_join() -> void:
	check(net.room_time() > 5.0, "the party's clock came with the game (%.1f s)" % net.room_time())
	await sleep(3.0)   # the full snow arrives
	check(absf(main.finale.time - net.room_time()) < 2.0,
		"the tower clock runs on the party's time (%.1f, room %.1f)" % [main.finale.time, net.room_time()])
	var p := _snowy_point()
	check(p != Vector3.INF and main.snow.depth_at(p.x, p.z) < _rest_depth(p) - 0.05,
		"sees the hole dug before it came (%.2f of %.2f)" % [main.snow.depth_at(p.x, p.z), _rest_depth(p)])
	check(await wait_for(func(): return seen.size() == 2, 30.0),
		"sees both players already in the party (%d)" % seen.size())
	check(not main.finale.done, "the party goes on")


func _shoot_other() -> void:
	var a_id: int = main.remotes._avatars.keys()[0]
	var at: Vector3 = main.remotes.position_of(a_id)
	var from := at + Vector3(2.2, 0.0, 2.6)
	main.player.global_position = from
	var d := at - from
	main.player.yaw = atan2(-d.x, -d.z)
	main.player.pitch = -0.12
	await sleep(1.5)
	RenderingServer.force_draw(false, 0.0)
	await process_frame
	root.get_viewport().get_texture().get_image().save_png(shot)
	print("[b] shot saved")


func _rest_depth(p: Vector3) -> float:
	var sf = main.snow
	var i := clampi(roundi((p.x - sf.origin.x) / sf.cell), 0, sf.n - 1)
	var j := clampi(roundi((p.z - sf.origin.y) / sf.cell), 0, sf.n - 1)
	return sf.rest[j * sf.n + i]


## The same spot on both players: the first deep cell on a ring around the spawn.
func _snowy_point() -> Vector3:
	var c: Vector3 = main.world.marker("PlayerSpawn").origin
	for r in [4.0, 6.0, 8.0, 10.0]:
		for k in 16:
			var a := TAU * float(k) / 16.0
			var q := c + Vector3(cos(a) * r, 0.0, sin(a) * r)
			if main.snow.in_area(q.x, q.z) and _rest_depth(q) > 0.35:
				return q
	return Vector3.INF


func _finish() -> void:
	print("[%s] RESULT %s (%d failures)" % [role, "PASS" if fails == 0 else "FAIL", fails])
	net.leave()
	await Audio.shutdown()
	quit(1 if fails > 0 else 0)
