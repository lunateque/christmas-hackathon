class_name RoomHost
extends Node
## One party's server (`-- --room --port=N --code=XXXX --token=... --public=0|1`). Before the start it is the
## party lobby: players come in, the first one is the host, the host starts the game. After the start players can
## still come in: the room sends a newcomer the start of the game and the snow as it lies now, and tells the others.
## When the host leaves, the player who has been in the party longest takes over.
## In the game it owns the shared snow: every dig and pile goes through it and on to the others,
## and it sends the snow out in slices so every player's field stays the same. The belt and the hatch are
## relayed: each player's client animates every bucket and pays only its own.

const SNAPSHOT_INTERVAL := 0.5   # seconds between slices
const SNAPSHOT_ROWS := 16        # rows per slice: a 256-row field is fully resent every 8 s
const REPORT_INTERVAL := 2.0
const STATS_INTERVAL := 1.0

var code := ""
var port := 0
var token := ""
var public := false
var started := false
var finished := false       # the town is cleared: the party is over and nobody new comes in
var players := {}          # id -> {name, slot, joined}: joined counts up, the lowest is in the party longest
var host_id := -1
var world: World
var snow: SnowField
var clock := 0.0           # seconds since the world was built: the shared party clock (the day cycle runs on it)
var start_volume := 0.0    # m3 of snow in the SnowArea when the world was built
var _joins := 0
var score := {}            # id -> {snow, hits, taken, stolen}: the titles on the result screen

var _peer := WebSocketMultiplayerPeer.new()
var _lobby := WebSocketPeer.new()
var _lobby_up := false
var _report_t := 0.0
var _snap_t := 0.0
var _snap_row := 0
var _idle_t := 0.0
var _ever_joined := false
var _stats_t := 0.0


func _ready() -> void:
	code = _arg("code", "TEST")
	port = int(_arg("port", "9100"))
	token = _arg("token", "")
	public = _arg("public", "0") == "1"
	var err := _peer.create_server(port, str(NetConfig.get_value("bind_address")))
	if err != OK:
		Log.event("room", "listen_failed", {"code": code, "port": port, "error": err})
		get_tree().quit(1)
		return
	multiplayer.multiplayer_peer = _peer
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	Net.host = self
	_lobby.connect_to_url("ws://127.0.0.1:%d" % int(NetConfig.get_value("lobby_port")))
	Log.event("room", "started", {"code": code, "port": port, "public": public})


## Progress toward the goal, 0..1, counted like the HUD (1 = the town is cleared). The lobby lists it next to the party.
func cleared() -> float:
	if snow == null or start_volume <= 0.0:
		return 0.0
	return clampf((1.0 - snow.total_volume() / start_volume) / Catalog.CLEAR_GOAL, 0.0, 1.0)


func _arg(key: String, def: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.split("=", true, 1)[1]
	return def


func _process(delta: float) -> void:
	_lobby.poll()
	if _lobby.get_ready_state() == WebSocketPeer.STATE_OPEN:
		if not _lobby_up:
			_lobby_up = true
			_lobby.send_text(JSON.stringify({"op": "room_up", "code": code, "token": token}))
		while _lobby.get_available_packet_count() > 0:
			_lobby.get_packet()
		_report_t -= delta
		if _report_t <= 0.0:
			_report()
	if players.is_empty():
		_idle_t += delta
		if _idle_t > float(NetConfig.get_value("room_idle_timeout")) or (_ever_joined and _idle_t > 3.0):
			_close("empty")
	else:
		_idle_t = 0.0
	if started and snow != null:
		_snap_t -= delta
		if _snap_t <= 0.0:
			_snap_t = SNAPSHOT_INTERVAL
			var count := mini(SNAPSHOT_ROWS, snow.n - _snap_row)
			Net.snow_part.rpc(_snap_row, count, snow.encode_rows(_snap_row, count))
			_snap_row = (_snap_row + count) % snow.n
		clock += delta
		_stats_t -= delta
		if _stats_t <= 0.0:
			_stats_t = STATS_INTERVAL
			Net.stats.rpc(clock, score)


func _report() -> void:
	_report_t = REPORT_INTERVAL
	if started and not finished and cleared() >= 1.0:
		finished = true
		Log.event("room", "finished", {"code": code, "clock": clock})
	if _lobby.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	_lobby.send_text(JSON.stringify({"op": "room_state", "code": code, "token": token, "players": players.size(),
		"host": players.get(host_id, {}).get("name", ""), "public": public, "started": started, "finished": finished, "cleared": cleared()}))


func _close(why: String) -> void:
	Log.event("room", "closing", {"code": code, "reason": why})
	set_process(false)
	_lobby.close()
	_peer.close()
	get_tree().quit()


# ------------------------------------------------------------------ party
func _on_peer_connected(id: int) -> void:
	if finished:
		Log.event("room", "refused", {"code": code, "peer": id, "reason": "finished"})
		_peer.disconnect_peer(id)
	elif players.size() >= int(NetConfig.get_value("max_players")):
		Log.event("room", "refused", {"code": code, "peer": id, "reason": "full"})
		_peer.disconnect_peer(id)


func _on_peer_disconnected(id: int) -> void:
	if not players.has(id):
		return
	Log.event("room", "left", {"code": code, "peer": id, "name": players[id]["name"]})
	players.erase(id)
	if host_id == id:
		host_id = -1
		for other in players:
			if host_id < 0 or int(players[other]["joined"]) < int(players[host_id]["joined"]):
				host_id = other
	if started and snow != null:
		snow.refill_scale = NetConfig.refill_scale(players.size())
	_broadcast_party()
	_report()


func on_hello(id: int, pname: String) -> void:
	if players.has(id):
		return
	if finished or players.size() >= int(NetConfig.get_value("max_players")):
		# two who connected at once both got past _on_peer_connected: the second one is told no, not left waiting
		Log.event("room", "refused", {"code": code, "peer": id, "reason": "finished" if finished else "full"})
		_peer.disconnect_peer(id)
		return
	pname = pname.strip_edges().left(16)
	if pname == "":
		pname = "Nutcracker"
	var used := {}
	for p in players.values():
		used[p["slot"]] = true
	var slot := 0
	while used.has(slot):
		slot += 1
	_joins += 1
	players[id] = {"name": pname, "slot": slot, "joined": _joins}
	if host_id < 0:
		host_id = id
	_ever_joined = true
	Log.event("room", "joined", {"code": code, "peer": id, "name": pname, "slot": slot, "players": players.size(),
		"late": started})
	_broadcast_party()
	_report()
	if started and snow != null:
		# a newcomer in a running party: the game starts for it at once; the snow follows on ready_for_world
		score[id] = {"snow": 0.0, "hits": 0, "taken": 0, "stolen": 0.0}
		snow.refill_scale = NetConfig.refill_scale(players.size())
		Net.game_start.rpc_id(id, _start_info())
		Net.stats.rpc_id(id, clock, score)


func on_public(id: int, on: bool) -> void:
	if id == host_id and not started:
		public = on
		_broadcast_party()
		_report()


func on_start(id: int) -> void:
	if id != host_id or started:
		return
	started = true
	Log.event("room", "game_started", {"code": code, "players": players.size()})
	_report()
	_broadcast_party()
	await _build_world()
	for pid in players:
		score[pid] = {"snow": 0.0, "hits": 0, "taken": 0, "stolen": 0.0}
	Net.game_start.rpc(_start_info())


func _start_info() -> Dictionary:
	return {"players": players, "refill_scale": snow.refill_scale, "clock": clock}


func _broadcast_party() -> void:
	var list := []
	for id in players:
		list.append({"id": id, "name": players[id]["name"], "slot": players[id]["slot"]})
	Net.party_state.rpc({"code": code, "players": list, "host": host_id, "public": public, "started": started,
		"max": int(NetConfig.get_value("max_players")), "refill_scale": snow.refill_scale if snow != null else 1.0})


# ------------------------------------------------------------------ game
func _build_world() -> void:
	world = World.new()
	world.name = "World"
	add_child(world)
	world.build()
	await get_tree().physics_frame
	await get_tree().physics_frame
	snow = world.make_snow()
	snow.refill_scale = NetConfig.refill_scale(players.size())
	start_volume = snow.total_volume()


func on_ready_for_world(id: int) -> void:
	if started and snow != null and players.has(id):
		Net.snow_full.rpc_id(id, snow.encode_rows(0, snow.n))


func on_snow_batch(id: int, ops: Array) -> void:
	if snow == null or not players.has(id):
		return
	var good := []
	for o in ops.slice(0, 400):
		if not (o is Array and o.size() == 4 and str(o[0]) in ["dig", "pile", "fill"] and o[1] is Vector3):
			continue
		var kind := str(o[0])
		var max_vol := 12.0 if kind == "fill" else 2.0
		var op := [kind, o[1], clampf(float(o[2]), 0.05, 3.0), clampf(float(o[3]), 0.0, max_vol)]
		snow.apply_remote(op[0], op[1], op[2], op[3])
		good.append(op)
	if good.is_empty():
		return
	for other in players:
		if other != id:
			Net.snow_remote.rpc_id(other, good)


func on_bucket(id: int, units: float, look: String) -> void:
	if started and players.has(id) and units > 0.0:
		Net.belt.rpc(id, minf(units, 2000.0), look)
		_add(id, "snow", minf(units, 2000.0))


func on_feed(id: int, units: float) -> void:
	if started and players.has(id) and units > 0.0:
		var cap := float(Catalog.machine_stats("bulldozer")["hopper"])
		var amt := minf(units, cap)
		Net.hatch.rpc(id, amt)
		_add(id, "snow", amt)


func on_dazed(victim: int, thrower: int, blocked: bool) -> void:
	if started and not blocked and victim != thrower and players.has(victim) and players.has(thrower):
		_add(thrower, "hits", 1)
		_add(victim, "taken", 1)


func on_snowball(id: int, origin: Vector3, vel: Vector3, charge := 0.0) -> void:
	if not started or not players.has(id) or not origin.is_finite() or not vel.is_finite() or is_nan(charge) or is_inf(charge):
		return
	var c := clampf(charge, 0.0, 1.0)
	for other in players:
		if other != id:
			Net.sb_fly.rpc_id(other, id, origin, vel, c)


func on_snowball_hit(victim: int, thrower: int, spilled: float) -> void:
	if not started or victim == thrower or not players.has(victim) or not players.has(thrower):
		return
	_add(thrower, "hits", 1)
	_add(victim, "taken", 1)
	Net.sb_hits.rpc(victim, thrower, clampf(spilled, 0.0, 2000.0))


func on_stolen(id: int, amount: float) -> void:
	if started and players.has(id) and amount > 0.0:
		_add(id, "stolen", minf(amount, 100000.0))


func _add(id: int, key: String, v: float) -> void:
	if not score.has(id):
		score[id] = {"snow": 0.0, "hits": 0, "taken": 0, "stolen": 0.0}
	score[id][key] += v
	_stats_t = minf(_stats_t, 0.2)
