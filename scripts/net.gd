extends Node

const DEFAULT_WS_URL := "wss://hackathon.lunateque.com/ws"

signal connected_welcome(data: Dictionary)
signal remote_pose(data: Dictionary)
signal remote_snowball(data: Dictionary)
signal remote_emote(id: String, sender_name: String, text: String)
signal remote_left(id: String)
signal remote_cell(gx: int, gz: int, phase: String, depth: float)
signal remote_thawed(target_id: String, by_name: String)
signal boss_synced(data: Dictionary)

var ws: WebSocketPeer = null
var is_coop: bool = false
var ws_connected: bool = false
var my_id: String = "solo"
var host_id: String = "solo"
var my_name: String = "Щелкунчик-98"
var room_code: String = "SIGMA"
var my_color: int = 0xd12b3e
var remote_players: Dictionary = {} # id -> Dictionary
var _pose_timer: float = 0.0
var _joined_sent: bool = false


func get_player_count() -> int:
	if not is_coop:
		return 1
	return 1 + remote_players.size()


func is_host() -> bool:
	return (not is_coop) or (my_id == host_id)


func start_solo(nick: String) -> void:
	disconnect_ws()
	is_coop = false
	my_id = "solo"
	host_id = "solo"
	my_name = nick.strip_edges() if nick.strip_edges() != "" else "Щелкунчик-98"


func connect_coop(room: String, nick: String, url: String = DEFAULT_WS_URL) -> void:
	disconnect_ws()
	is_coop = true
	room_code = room.strip_edges().to_upper()
	if room_code == "":
		room_code = "SIGMA"
	my_name = nick.strip_edges() if nick.strip_edges() != "" else "Щелкунчик-98"
	var palette := [0xd12b3e, 0x2a66cc, 0x269955, 0xd99b26, 0x9944cc]
	my_color = palette[abs(my_name.hash()) % palette.size()]

	ws = WebSocketPeer.new()
	var err := ws.connect_to_url(url)
	if err != OK:
		GameState.emit_toast("Offline fallback (Solo)", Color(1.0, 0.55, 0.45))
		is_coop = false
		ws = null


func disconnect_ws() -> void:
	if ws != null:
		ws.close()
	ws = null
	ws_connected = false
	_joined_sent = false
	remote_players.clear()


func _process(delta: float) -> void:
	if ws == null:
		return
	ws.poll()
	var st := ws.get_ready_state()
	if st == WebSocketPeer.STATE_OPEN:
		if not _joined_sent:
			_joined_sent = true
			ws_connected = true
			_send_json({
				"type": "join",
				"room": room_code,
				"name": my_name,
				"color": my_color,
			})
		while ws.get_available_packet_count() > 0:
			var raw := ws.get_packet().get_string_from_utf8()
			var parsed: Variant = JSON.parse_string(raw)
			if parsed is Dictionary:
				_handle_message(parsed)
	elif st == WebSocketPeer.STATE_CLOSED:
		if ws_connected:
			GameState.emit_toast("Co-op disconnected", Color(1.0, 0.5, 0.5))
		ws_connected = false
		_joined_sent = false
		ws = null
	_pose_timer = max(0.0, _pose_timer - delta)


func _handle_message(msg: Dictionary) -> void:
	var t := str(msg.get("type", ""))
	match t:
		"welcome":
			my_id = str(msg.get("id", "p1"))
			host_id = str(msg.get("hostId", my_id))
			remote_players.clear()
			var plist: Variant = msg.get("players", [])
			if plist is Array:
				for p in plist:
					if p is Dictionary and str(p.get("id", "")) != my_id:
						remote_players[str(p["id"])] = p
			connected_welcome.emit(msg)
			GameState.emit_toast("Co-op %s (%d)" % [room_code, get_player_count()], Color(0.49, 0.91, 1.0))
			GameState.state_changed.emit()
		"player_join":
			host_id = str(msg.get("hostId", host_id))
			var pl: Variant = msg.get("player", null)
			if pl is Dictionary:
				var pid := str(pl.get("id", ""))
				if pid != "" and pid != my_id:
					remote_players[pid] = pl
					remote_pose.emit(pl)
					GameState.emit_toast("+ %s" % str(pl.get("name", "Player")), Color(0.49, 0.91, 1.0))
					GameState.state_changed.emit()
		"player_leave":
			host_id = str(msg.get("hostId", host_id))
			var pid := str(msg.get("id", ""))
			if remote_players.has(pid):
				remote_players.erase(pid)
				remote_left.emit(pid)
				GameState.state_changed.emit()
		"pose":
			var pid := str(msg.get("id", ""))
			if pid != "" and pid != my_id:
				remote_players[pid] = msg
				remote_pose.emit(msg)
		"snowball":
			remote_snowball.emit(msg)
		"cell_phase":
			remote_cell.emit(
				int(msg.get("gx", 0)),
				int(msg.get("gz", 0)),
				str(msg.get("phase", "snow")),
				float(msg.get("snowDepth", 0.0))
			)
		"emote":
			remote_emote.emit(
				str(msg.get("id", "")),
				str(msg.get("name", "")),
				str(msg.get("text", ""))
			)
		"thaw_player":
			remote_thawed.emit(str(msg.get("targetId", "")), str(msg.get("byName", "Дос")))
		"boss_sync":
			boss_synced.emit(msg)


func _send_json(obj: Dictionary) -> void:
	if ws != null and ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		ws.send_text(JSON.stringify(obj))


func send_pose(pos: Vector3, yaw: float, pitch: float, lantern_on: bool, sliding: bool) -> void:
	if not ws_connected or _pose_timer > 0.0:
		return
	_pose_timer = 0.066 # 15 Hz
	_send_json({
		"type": "pose",
		"x": snappedf(pos.x, 0.02),
		"y": snappedf(pos.y, 0.02),
		"z": snappedf(pos.z, 0.02),
		"yaw": snappedf(yaw, 0.02),
		"pitch": snappedf(pitch, 0.02),
		"lanternOn": lantern_on,
		"frozen": GameState.is_frozen,
		"outfit": GameState.current_outfit,
		"rollCharge": 0.0,
		"holdingGear": null,
		"sliding": sliding,
	})


func send_snowball(pos: Vector3, vel: Vector3, radius: float, icy: bool, small: bool = false) -> void:
	if not ws_connected:
		return
	_send_json({
		"type": "snowball",
		"x": pos.x,
		"y": pos.y,
		"z": pos.z,
		"vx": vel.x,
		"vy": vel.y,
		"vz": vel.z,
		"radius": radius,
		"icy": icy,
		"small": small,
	})


func send_thaw(target_id: String) -> void:
	if ws_connected:
		_send_json({"type": "thaw_player", "targetId": target_id, "byName": my_name})


func send_cell_update(gx: int, gz: int, phase: String, snow_depth: float) -> void:
	if not ws_connected:
		return
	_send_json({
		"type": "cell_phase",
		"gx": gx,
		"gz": gz,
		"phase": phase,
		"snowDepth": snow_depth,
	})


func send_emote(text: String) -> void:
	if ws_connected:
		_send_json({"type": "emote", "text": text})
	remote_emote.emit(my_id, my_name, text)


func send_boss_hit(dmg: float, icy: bool) -> void:
	if ws_connected:
		_send_json({"type": "boss_hit", "dmg": dmg, "byName": my_name, "icy": icy})
