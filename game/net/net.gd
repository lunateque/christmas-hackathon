extends Node
## Autoload "Net": the online session. One script for every role, because Godot RPCs need the same node path and
## methods on both ends:
##   client (default)  menu and game; talks to the lobby service and to one room.
##   room   (--room)   a party's server process; the logic lives in RoomHost, the RPCs land here.
##   lobby  (--lobby)  the lobby service (LobbyServer); no RPCs.
## Solo play never touches the network: `online` stays false and every send_* call is a no-op.

signal lobby_reply(reply: Dictionary)            # answer to request()
signal party_changed(state: Dictionary)          # {code, players: [{id, name, slot}], host, public, started}
signal game_starting
signal session_ended(why: String)               # connection lost or refused
signal player_state(id: int, data: Dictionary)
signal player_left(id: int)
signal snow_op(kind: String, p: Vector3, radius: float, volume: float)
signal snow_rows(first: int, count: int, data: PackedByteArray)
signal belt_bucket(owner: int, units: float, look: String)
signal belt_feed(owner: int, units: float)
signal firework(owner: int, origin: Vector3, vel: Vector3)
signal dazed_report(victim: int, thrower: int, blocked: bool)
signal snowball(owner: int, origin: Vector3, vel: Vector3, charge: float)
signal snowball_hit(victim: int, thrower: int, spilled: float)

const SERVER_SCENE := "res://scenes/server.tscn"

var role := "client"
var online := false          # connected to (or joining) a room
var in_game := false
var party := {}              # last party state from the room
var players := {}            # id -> {name, slot}: from the game start, then grows as players come into the running party
var refill_scale := 1.0
var start_clock := 0.0        # the room clock when this player got the game: above 0 for one who came in late
var last_error := ""
var session_stats := {}       # id -> {snow, hits, taken, stolen}, kept by the room
var stats_count := 0          # bumped on every session_stats from the room (the party race redraws on it)
var _clock := 0.0             # the room's session time at _clock_at
var _clock_at := -1.0
var host: Node                # RoomHost in the room role
var _lobby_req: LobbyClient
var _peer: WebSocketMultiplayerPeer
## Snow edits are sent in batches (a bulldozer blade digs several spots every physics frame).
const SNOW_FLUSH := 0.05
var _out_ops: Array = []
var _flush_t := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if NetConfig.has_flag("room"):
		role = "room"
	elif NetConfig.has_flag("lobby"):
		role = "lobby"
	if role != "client":
		get_tree().change_scene_to_file.call_deferred(SERVER_SCENE)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(func(): _end("Could not connect to the party."))
	multiplayer.server_disconnected.connect(func(): _end("The connection to the party was lost."))
	multiplayer.peer_disconnected.connect(func(id: int):
		if role == "client":
			player_left.emit(id))


func is_server_process() -> bool:
	return role != "client"


func my_id() -> int:
	return multiplayer.get_unique_id()


func player_name() -> String:
	var n := str(GameSettings.get_value("name")).strip_edges()
	return n if n != "" else "Nutcracker"


func _process(delta: float) -> void:
	if not _out_ops.is_empty():
		_flush_t -= delta
		if _flush_t <= 0.0:
			_flush_t = SNOW_FLUSH
			if online and in_game:
				snow_batch.rpc_id(1, _out_ops)
			_out_ops = []
	if _lobby_req != null:
		_lobby_req.poll(delta)
		if _lobby_req.done:
			var r := _lobby_req.reply
			_lobby_req = null
			if r.get("op") == "error":
				Log.event("client", "lobby_error", {"msg": r.get("msg", "")})
			lobby_reply.emit(r)


# ------------------------------------------------------------------ client: lobby service and joining
## One question to the lobby service; the answer comes through `lobby_reply`.
func request(msg: Dictionary) -> void:
	_lobby_req = LobbyClient.new(msg)


func busy() -> bool:
	return _lobby_req != null or (online and not party.has("code"))


func join(url: String) -> void:
	leave()
	_peer = WebSocketMultiplayerPeer.new()
	var err := _peer.create_client(url)
	if err != OK:
		_end("Could not connect to the party.")
		return
	multiplayer.multiplayer_peer = _peer
	online = true
	last_error = ""
	Log.event("client", "joining", {"url": url})


func leave() -> void:
	if _peer != null:
		_peer.close()
	_peer = null
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	online = false
	in_game = false
	_out_ops = []
	party = {}
	players = {}
	refill_scale = 1.0
	start_clock = 0.0
	session_stats = {}
	_clock_at = -1.0


func is_host() -> bool:
	return online and party.get("host", -1) == my_id()


func start_game() -> void:
	if is_host():
		start.rpc_id(1)


func set_public(on: bool) -> void:
	if is_host():
		public.rpc_id(1, on)


func _on_connected() -> void:
	hello.rpc_id(1, player_name())


func _end(why: String) -> void:
	var was := online
	leave()
	last_error = why
	Log.event("client", "session_ended", {"why": why})
	if was:
		session_ended.emit(why)


# ------------------------------------------------------------------ client: in-game sends (no-ops offline)
func send_ready() -> void:
	if online:
		ready_for_world.rpc_id(1)


func send_snow(kind: String, p: Vector3, radius: float, volume: float) -> void:
	if online and in_game:
		_out_ops.append([kind, p, radius, volume])


func send_bucket(units: float, look: String) -> void:
	if online:
		bucket.rpc_id(1, units, look)


func send_feed(units: float) -> void:
	if online:
		feed.rpc_id(1, units)


func send_state(data: Dictionary) -> void:
	if online and in_game:
		st.rpc(data)


## A firework thrown: every other player flies it too (game/fireworks.gd).
func send_firework(origin: Vector3, vel: Vector3) -> void:
	if online and in_game:
		fw.rpc(origin, vel)


## This player was hit by `thrower`'s firework (blocked: the earmuffs took it).
func send_dazed(thrower: int, blocked: bool) -> void:
	if online and in_game:
		dz.rpc(thrower, blocked)


func send_snowball(origin: Vector3, vel: Vector3, charge := 0.0) -> void:
	if online and in_game:
		sb.rpc_id(1, origin, vel, clampf(charge, 0.0, 1.0))


func send_snowball_hit(thrower: int, spilled: float) -> void:
	if online and in_game:
		sb_hit.rpc_id(1, thrower, spilled)


func send_stolen(amount: float) -> void:
	if online and in_game:
		stolen.rpc_id(1, amount)


## Seconds of play by the room's clock, or -1 before the first word from it.
func room_time() -> float:
	if _clock_at < 0.0:
		return -1.0
	return _clock + Time.get_ticks_msec() / 1000.0 - _clock_at


# ------------------------------------------------------------------ RPCs: client -> room
@rpc("any_peer", "reliable")
func hello(name: String) -> void:
	if host != null:
		host.on_hello(multiplayer.get_remote_sender_id(), name)


@rpc("any_peer", "reliable")
func start() -> void:
	if host != null:
		host.on_start(multiplayer.get_remote_sender_id())


@rpc("any_peer", "reliable")
func public(on: bool) -> void:
	if host != null:
		host.on_public(multiplayer.get_remote_sender_id(), on)


@rpc("any_peer", "reliable")
func ready_for_world() -> void:
	if host != null:
		host.on_ready_for_world(multiplayer.get_remote_sender_id())


## ops: [[kind, position, radius, volume], ...]
@rpc("any_peer", "reliable")
func snow_batch(ops: Array) -> void:
	if host != null:
		host.on_snow_batch(multiplayer.get_remote_sender_id(), ops)


@rpc("any_peer", "reliable")
func bucket(units: float, look: String) -> void:
	if host != null:
		host.on_bucket(multiplayer.get_remote_sender_id(), units, look)


@rpc("any_peer", "reliable")
func feed(units: float) -> void:
	if host != null:
		host.on_feed(multiplayer.get_remote_sender_id(), units)


## Where a player is and what it holds; sent to everyone (the room relays it).
@rpc("any_peer", "unreliable_ordered")
func st(data: Dictionary) -> void:
	if role == "client":
		player_state.emit(multiplayer.get_remote_sender_id(), data)


@rpc("any_peer", "reliable")
func fw(origin: Vector3, vel: Vector3) -> void:
	if role == "client":
		firework.emit(multiplayer.get_remote_sender_id(), origin, vel)


@rpc("any_peer", "reliable")
func dz(thrower: int, blocked: bool) -> void:
	if role == "client":
		dazed_report.emit(multiplayer.get_remote_sender_id(), thrower, blocked)
	elif host != null:
		host.on_dazed(multiplayer.get_remote_sender_id(), thrower, blocked)


@rpc("any_peer", "reliable")
func sb(origin: Vector3, vel: Vector3, charge := 0.0) -> void:
	if host != null:
		host.on_snowball(multiplayer.get_remote_sender_id(), origin, vel, charge)


@rpc("any_peer", "reliable")
func sb_hit(thrower: int, spilled: float) -> void:
	if host != null:
		host.on_snowball_hit(multiplayer.get_remote_sender_id(), thrower, spilled)


@rpc("any_peer", "reliable")
func stolen(amount: float) -> void:
	if host != null:
		host.on_stolen(multiplayer.get_remote_sender_id(), amount)


# ------------------------------------------------------------------ RPCs: room -> clients
@rpc("authority", "reliable")
func party_state(state: Dictionary) -> void:
	party = state
	if in_game:     # players came into the running party or left it: the list follows the room
		var now := {}
		for p in state.get("players", []):
			now[p["id"]] = {"name": p["name"], "slot": int(p.get("slot", 0))}
		players = now
		refill_scale = float(state.get("refill_scale", refill_scale))
	party_changed.emit(state)


@rpc("authority", "reliable")
func game_start(info: Dictionary) -> void:
	players = info.get("players", {})
	refill_scale = float(info.get("refill_scale", 1.0))
	_clock = float(info.get("clock", 0.0))      # a newcomer in a running party starts at the party's time of day
	start_clock = _clock
	_clock_at = Time.get_ticks_msec() / 1000.0
	in_game = true
	Log.event("client", "game_start", {"players": players.size(), "clock": _clock})
	game_starting.emit()


@rpc("authority", "reliable")
func snow_full(data: PackedByteArray) -> void:
	snow_rows.emit(0, -1, data)


@rpc("authority", "reliable")
func snow_part(first: int, count: int, data: PackedByteArray) -> void:
	snow_rows.emit(first, count, data)


@rpc("authority", "reliable")
func snow_remote(ops: Array) -> void:
	for o in ops:
		snow_op.emit(o[0], o[1], o[2], o[3])


@rpc("authority", "reliable")
func belt(owner: int, units: float, look: String) -> void:
	belt_bucket.emit(owner, units, look)


@rpc("authority", "reliable")
func hatch(owner: int, units: float) -> void:
	belt_feed.emit(owner, units)


@rpc("authority", "reliable")
func sb_fly(owner: int, origin: Vector3, vel: Vector3, charge := 0.0) -> void:
	snowball.emit(owner, origin, vel, clampf(charge, 0.0, 1.0))


@rpc("authority", "reliable")
func sb_hits(victim: int, thrower: int, spilled: float) -> void:
	snowball_hit.emit(victim, thrower, spilled)


@rpc("authority", "reliable")
func stats(clock: float, data: Dictionary) -> void:
	session_stats = data
	stats_count += 1
	_clock = clock
	_clock_at = Time.get_ticks_msec() / 1000.0
