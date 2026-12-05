class_name LobbyClient
extends RefCounted
## Asks the lobby service one question and waits for the one reply (see lobby_server.gd for the messages).
## Poll it every frame; `done` is set with the reply, or with {op: error, msg} if the service cannot be reached.

const TIMEOUT := 10.0

var done := false
var reply := {}
var _ws := WebSocketPeer.new()
var _request := {}
var _sent := false
var _t := 0.0


func _init(request: Dictionary, url := "") -> void:
	_request = request
	var target: String = url if url != "" else str(NetConfig.get_value("lobby_url"))
	if _ws.connect_to_url(target) != OK:
		_finish({"op": "error", "msg": "The game service is unreachable."})


func poll(delta: float) -> void:
	if done:
		return
	_t += delta
	_ws.poll()
	var st := _ws.get_ready_state()
	if st == WebSocketPeer.STATE_OPEN:
		if not _sent:
			_ws.send_text(JSON.stringify(_request))
			_sent = true
		while _ws.get_available_packet_count() > 0:
			var msg = JSON.parse_string(_ws.get_packet().get_string_from_utf8())
			if msg is Dictionary:
				_finish(msg)
				return
	elif st == WebSocketPeer.STATE_CLOSED:
		_finish({"op": "error", "msg": "The game service is unreachable."})
		return
	if _t > TIMEOUT:
		_finish({"op": "error", "msg": "The game service did not answer."})


func _finish(r: Dictionary) -> void:
	done = true
	reply = r
	_ws.close()
