class_name LobbyServer
extends Node
## The lobby service (`-- --lobby`): one long-running process. Clients ask it to create a party, find a party by
## code, list open parties or quick-join one; it starts one room process per party and tells clients where it is.
## Room processes connect back to it and report their state. Protocol: JSON text messages over a WebSocket,
## one request -> one reply. Every message has "op".
##
## client -> lobby: {op: create, public: bool} | {op: resolve, code} | {op: list} | {op: quick}
## lobby -> client: {op: room, code, url} | {op: rooms, rooms: [{code, host, players, max, started, cleared}]} | {op: error, msg}
## room -> lobby:   {op: room_up, code, token} | {op: room_state, code, token, players, host, public, started, finished, cleared}
## A party that has started can still be joined: the room sends the newcomer the world as it is.
## records:         {op: scores} | {op: score, entry} | {op: rename, id, name}  ->  {op: scores, list}
##                  (the top Records.KEEP cleared towns, kept in user://scores_v2.json; see game/records.gd)

const CODE_CHARS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"   # no O/0, I/1
const CODE_LEN := 4
const BOOT_TIMEOUT := 30.0   # a room that never reports in is dropped

var _tcp := TCPServer.new()
var _conns: Array = []       # [{ws: WebSocketPeer, room_code: String}]
## code -> {port, token, pid, up, players, host, public, started, cleared, born, waiters: [ws]}
var rooms := {}
const SCORES_PATH := "user://scores_v2.json"
var _scores: Array = []


func _ready() -> void:
	var port := int(NetConfig.get_value("lobby_port"))
	var bind := "127.0.0.1" if NetConfig.has_flag("local-only") else str(NetConfig.get_value("bind_address"))
	var err := _tcp.listen(port, bind)
	if err != OK:
		Log.event("lobby", "listen_failed", {"port": port, "error": err})
		get_tree().quit(1)
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(SCORES_PATH)) if FileAccess.file_exists(SCORES_PATH) else null
	if data is Array:
		_scores = data
	Log.event("lobby", "started", {"port": port, "max_rooms": NetConfig.get_value("max_rooms"),
		"room_url": NetConfig.get_value("room_url")})


func _process(_delta: float) -> void:
	while _tcp.is_connection_available():
		var ws := WebSocketPeer.new()
		ws.inbound_buffer_size = 1 << 16
		if ws.accept_stream(_tcp.take_connection()) == OK:
			_conns.append({"ws": ws, "room_code": ""})
	for c in _conns.duplicate():
		var ws: WebSocketPeer = c["ws"]
		ws.poll()
		var st := ws.get_ready_state()
		if st == WebSocketPeer.STATE_OPEN:
			while ws.get_available_packet_count() > 0:
				_on_message(c, ws.get_packet().get_string_from_utf8())
		elif st == WebSocketPeer.STATE_CLOSED:
			_conns.erase(c)
			if c["room_code"] != "":
				_room_gone(c["room_code"], "connection closed")
	var now := Time.get_ticks_msec() / 1000.0
	for code in rooms.keys():
		var r: Dictionary = rooms[code]
		if not r["up"] and now - r["born"] > BOOT_TIMEOUT:
			_fail_waiters(r, "The game server did not start. Try again.")
			if r["pid"] > 0:
				OS.kill(r["pid"])
			_room_gone(code, "boot timeout")


func _on_message(c: Dictionary, text: String) -> void:
	var msg = JSON.parse_string(text)
	if not msg is Dictionary or not msg.has("op"):
		_send(c["ws"], {"op": "error", "msg": "Bad request"})
		return
	match str(msg["op"]):
		"create":
			_create(c["ws"], bool(msg.get("public", false)))
		"resolve":
			var code := str(msg.get("code", "")).strip_edges().to_upper()
			var r: Dictionary = rooms.get(code, {})
			if r.is_empty():
				_send(c["ws"], {"op": "error", "msg": "No party with code %s." % code})
			elif r.get("finished", false):
				_send(c["ws"], {"op": "error", "msg": "That party is over: the town is cleared."})
			elif r["players"] >= int(NetConfig.get_value("max_players")):
				_send(c["ws"], {"op": "error", "msg": "That party is full."})
			else:
				_reply_room(c["ws"], code)
		"list":
			_send(c["ws"], {"op": "rooms", "rooms": _open_rooms()})
		"quick":
			var open := _open_rooms()
			if open.is_empty():
				_create(c["ws"], true)
			else:
				open.sort_custom(func(a, b): return a["players"] > b["players"])
				_reply_room(c["ws"], open[0]["code"])
		"scores":
			_send(c["ws"], {"op": "scores", "list": _scores})
		"score":
			var e = _valid_entry(msg.get("entry"))
			if e != null and not _scores.any(func(x): return x["id"] == e["id"]):
				_scores.append(e)
				_scores.sort_custom(Records.better)
				_scores = _scores.slice(0, Records.KEEP)
				_save_scores()
			_send(c["ws"], {"op": "scores", "list": _scores})
		"rename":
			for x in _scores:
				if x["id"] == str(msg.get("id", "")):
					x["name"] = Records.clean_name(str(msg.get("name", "")))
					_save_scores()
			_send(c["ws"], {"op": "scores", "list": _scores})
		"room_up", "room_state":
			_room_report(c, msg)
		_:
			_send(c["ws"], {"op": "error", "msg": "Unknown request"})


## A record from a client, with only the fields the board needs, in their ranges; null if it is not one.
func _valid_entry(e) -> Variant:
	if not e is Dictionary:
		return null
	var id := str(e.get("id", ""))
	var seconds := float(e.get("seconds", -1.0))
	if id.length() < 4 or id.length() > 32 or seconds <= 0.0 or seconds > 30.0 * 24.0 * 3600.0:
		return null
	var out := {"id": id, "name": Records.clean_name(str(e.get("name", ""))), "seconds": seconds,
		"days": clampi(int(e.get("days", 1)), 1, 10000), "date": str(e.get("date", "")).substr(0, 10)}
	for k in ["melted", "earned", "mice", "machines"]:
		out[k] = maxf(0.0, float(e.get(k, 0.0)))
	out["party"] = clampi(int(e.get("party", 1)), 1, 16)     # how many played (a party goes under the race winner's name)
	return out


func _save_scores() -> void:
	var f := FileAccess.open(SCORES_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_scores))


func _open_rooms() -> Array:
	var out := []
	var cap := int(NetConfig.get_value("max_players"))
	for code in rooms:
		var r: Dictionary = rooms[code]
		if r["up"] and r["public"] and not r.get("finished", false) and r["players"] < cap:
			out.append({"code": code, "host": r["host"], "players": r["players"], "max": cap,
				"started": r["started"], "cleared": float(r.get("cleared", 0.0))})
	return out


func _create(ws: WebSocketPeer, public: bool) -> void:
	var port := _free_port()
	if port < 0:
		_send(ws, {"op": "error", "msg": "All game servers are busy. Try again in a minute."})
		Log.event("lobby", "create_refused", {"reason": "no free port"})
		return
	var code := _new_code()
	var token := "%08x%08x" % [randi(), randi()]
	var args := PackedStringArray(["--headless"])
	if not OS.has_feature("template"):
		args.append_array(["--path", ProjectSettings.globalize_path("res://")])
	args.append_array(["--", "--room", "--port=%d" % port, "--code=%s" % code, "--token=%s" % token,
		"--public=%s" % ("1" if public else "0"),
		"--lobby-port=%d" % int(NetConfig.get_value("lobby_port"))])
	var pid := OS.create_process(OS.get_executable_path(), args)
	if pid <= 0:
		_send(ws, {"op": "error", "msg": "Could not start a game server."})
		Log.event("lobby", "spawn_failed", {"code": code, "port": port})
		return
	rooms[code] = {"port": port, "token": token, "pid": pid, "up": false, "players": 0, "host": "",
		"public": public, "started": false, "cleared": 0.0, "born": Time.get_ticks_msec() / 1000.0, "waiters": [ws]}
	Log.event("lobby", "room_spawned", {"code": code, "port": port, "pid": pid, "public": public})


func _room_report(c: Dictionary, msg: Dictionary) -> void:
	var code := str(msg.get("code", ""))
	var r: Dictionary = rooms.get(code, {})
	if r.is_empty() or str(msg.get("token", "")) != r["token"]:
		_send(c["ws"], {"op": "error", "msg": "Unknown room"})
		return
	c["room_code"] = code
	if msg["op"] == "room_up":
		r["up"] = true
		Log.event("lobby", "room_up", {"code": code, "port": r["port"]})
		for w in r["waiters"]:
			_reply_room(w, code)
		r["waiters"] = []
		return
	r["players"] = int(msg.get("players", 0))
	r["host"] = str(msg.get("host", ""))
	r["public"] = bool(msg.get("public", false))
	r["started"] = bool(msg.get("started", false))
	r["finished"] = bool(msg.get("finished", false))
	r["cleared"] = clampf(float(msg.get("cleared", 0.0)), 0.0, 1.0)


func _reply_room(ws: WebSocketPeer, code: String) -> void:
	_send(ws, {"op": "room", "code": code, "url": NetConfig.room_url(rooms[code]["port"])})


func _fail_waiters(r: Dictionary, why: String) -> void:
	for w in r["waiters"]:
		_send(w, {"op": "error", "msg": why})
	r["waiters"] = []


func _room_gone(code: String, why: String) -> void:
	if rooms.has(code):
		Log.event("lobby", "room_closed", {"code": code, "port": rooms[code]["port"], "reason": why})
		rooms.erase(code)


func _free_port() -> int:
	var lo := int(NetConfig.get_value("room_port_min"))
	var used := {}
	for code in rooms:
		used[rooms[code]["port"]] = true
	for p in range(lo, lo + int(NetConfig.get_value("max_rooms"))):
		if not used.has(p):
			return p
	return -1


func _new_code() -> String:
	while true:
		var s := ""
		for i in CODE_LEN:
			s += CODE_CHARS[randi() % CODE_CHARS.length()]
		if not rooms.has(s):
			return s
	return ""


func _send(ws: WebSocketPeer, msg: Dictionary) -> void:
	if ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		ws.send_text(JSON.stringify(msg))
