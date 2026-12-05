class_name NetConfig
extends RefCounted
## Every network setting in one place. Defaults are for production; each can be overridden without touching the
## code: a command-line argument after `--` (`--lobby-port=9000`) or an environment variable (`KONF_LOBBY_PORT=9000`).
## The browser build cannot read either, so it always uses the defaults (or `?lobby=` in the page address).

const DEFAULTS := {
	# Where clients find the lobby service.
	"lobby_url": "wss://hackathon.lunateque.com/lobby",
	# The lobby service: port it listens on (behind the web server's /lobby proxy).
	"lobby_port": 9000,
	# Room processes: first port, and how many rooms may run at once (one port each).
	"room_port_min": 9100,
	"max_rooms": 8,
	# Address clients use to reach room N: {port} is replaced. Behind the web server's /room/<port> proxy.
	"room_url": "wss://hackathon.lunateque.com/room/{port}",
	# Address the lobby and room servers listen on. 127.0.0.1 behind a web-server proxy; * for every interface.
	"bind_address": "*",
	# Players per room.
	"max_players": 16,
	# A room nobody joined within this many seconds closes itself.
	"room_idle_timeout": 90.0,
	# Snow refill speeds up with more players: rate * (1 + refill_per_player * (players - 1)).
	"refill_per_player": 0.35,
	# How often each player sends where it is, per second.
	"state_rate": 15.0,
}

static var _cache := {}


static func get_value(key: String):
	if _cache.has(key):
		return _cache[key]
	var v = DEFAULTS.get(key)
	var env := OS.get_environment("KONF_" + key.to_upper())
	if env != "":
		v = _parse(env, v)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key.replace("_", "-")):
			v = _parse(a.split("=", true, 1)[1], v)
	if key == "lobby_url" and OS.has_feature("web"):
		var q = JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('lobby') || ''", true)
		if q is String and q != "":
			v = q
	_cache[key] = v
	return v


static func has_flag(flag: String) -> bool:
	return ("--" + flag) in OS.get_cmdline_user_args()


static func _parse(s: String, like):
	if like is int:
		return int(s)
	if like is float:
		return float(s)
	return s


static func room_url(port: int) -> String:
	return str(get_value("room_url")).replace("{port}", str(port))


## Refill multiplier for a room of `players`.
static func refill_scale(players: int) -> float:
	return 1.0 + float(get_value("refill_per_player")) * float(maxi(players, 1) - 1)
