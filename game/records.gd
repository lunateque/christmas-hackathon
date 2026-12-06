class_name Records
extends RefCounted
## The records of finished solo sessions: kept on this device (user://records.json) and, when the game service
## answers, on the lobby server too (game/net/lobby_server.gd, ops "scores" and "score"), so every player sees one
## board. The carved board by the workshop door (game/record_board.gd) and the result screen read them.
##
## An entry: {id, name, won, hours (16..24, the clock at the end), cleared (0..1 of the goal), melted, earned,
## mice, machines, date, party (a co-op run: how many played, under the race winner's name)}. Order: saved sessions first, the earliest clock first; then the ruined ones, the most
## cleared first.

const PATH := "user://records.json"
const KEEP := 50
const NAME_MAX := 12

## The latest list from the server, [] until it answered. Shared by every board and screen of this run.
static var remote: Array = []
static var remote_ok := false
## Bumped whenever the board list changes; boards compare it each frame.
static var changed_count := 0


static func better(a: Dictionary, b: Dictionary) -> bool:
	if bool(a.get("won", false)) != bool(b.get("won", false)):
		return bool(a.get("won", false))
	if bool(a.get("won", false)):
		var ha := float(a.get("hours", 24.0))
		var hb := float(b.get("hours", 24.0))
		if not is_equal_approx(ha, hb):
			return ha < hb
		return float(a.get("melted", 0.0)) > float(b.get("melted", 0.0))
	if not is_equal_approx(float(a.get("cleared", 0.0)), float(b.get("cleared", 0.0))):
		return float(a.get("cleared", 0.0)) > float(b.get("cleared", 0.0))
	return float(a.get("melted", 0.0)) > float(b.get("melted", 0.0))


## "10.42 pm" for a saved Christmas, "84%" of the goal for a ruined one.
static func value_text(e: Dictionary) -> String:
	if bool(e.get("won", false)):
		return Finale.clock_text(float(e.get("hours", 24.0)))
	return "%d%%" % int(floorf(float(e.get("cleared", 0.0)) * 100.0))


## A test script runs the scene (godot -s ...): its sessions are no records.
static func testing() -> bool:
	return Engine.get_main_loop().get_script() != null


static func clean_name(s: String) -> String:
	var out := ""
	for ch in s.strip_edges():
		if ch.unicode_at(0) >= 32 and ch not in ["\"", "\\", "<", ">"]:
			out += ch
	out = out.substr(0, NAME_MAX).strip_edges()
	return out if out != "" else "Nutcracker"


static func local() -> Array:
	if not FileAccess.file_exists(PATH):
		return []
	var data = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not data is Dictionary or not data.get("list") is Array:
		return []
	return data["list"]


## Ids of this device's entries: the board burns them in raspberry.
static func mine() -> Array:
	return local().map(func(e): return str(e.get("id", "")))


## The board's list: the server's when it answered, this device's otherwise.
static func board() -> Array:
	return remote if remote_ok else local()


## Stores a finished session here and sends it to the server. Returns the entry (with its id).
static func add(e: Dictionary) -> Dictionary:
	e = e.duplicate()
	e["id"] = "%08x%08x" % [randi(), randi()]
	e["name"] = clean_name(str(e.get("name", "")))
	e["date"] = Time.get_date_string_from_system()
	if testing():
		return e
	_save_local(_insert(local(), e))
	if remote_ok:
		remote = _insert(remote, e)    # shown at once; the server's answer replaces it
	Poll.send({"op": "score", "entry": e})
	return e


## A new name for an entry already stored (the result screen lets the player type it after the verdict).
static func rename(id: String, new_name: String) -> void:
	var n := clean_name(new_name)
	if testing():
		return
	var list := local()
	for e in list:
		if str(e.get("id", "")) == id:
			e["name"] = n
	_save_local(list)
	for e in remote:
		if str(e.get("id", "")) == id:
			e["name"] = n
	Poll.send({"op": "rename", "id": id, "name": n})


## 1-based place of `id` on the board list, or 0.
static func place(id: String) -> int:
	var list := board()
	for i in list.size():
		if str(list[i].get("id", "")) == id:
			return i + 1
	return 0


## Asks the server for its list (the board calls it when the town is built).
static func fetch() -> void:
	if testing():
		return
	Poll.send({"op": "scores"})


static func _insert(list: Array, e: Dictionary) -> Array:
	var out := list.duplicate()
	out.append(e)
	out.sort_custom(better)
	return out.slice(0, KEEP)


static func _save_local(list: Array) -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f == null:
		push_warning("Records: could not save %s" % PATH)
		return
	f.store_string(JSON.stringify({"list": list}))


static func _on_reply(r: Dictionary) -> void:
	if str(r.get("op", "")) == "scores" and r.get("list") is Array:
		remote = r["list"]
		remote_ok = true
		changed_count += 1


## Talks to the lobby service from a node under the tree root, so a reply still lands after "Play again"
## reloads the scene. One request at a time, the rest wait in a queue.
class Poll extends Node:
	static var _node: Poll
	var _queue: Array = []
	var _client: LobbyClient

	static func send(req: Dictionary) -> void:
		if _node == null or not is_instance_valid(_node):
			var tree := Engine.get_main_loop() as SceneTree
			if tree == null or tree.root == null:
				return
			_node = Poll.new()
			_node.name = "RecordsPoll"
			_node.process_mode = Node.PROCESS_MODE_ALWAYS
			tree.root.add_child.call_deferred(_node)
		_node._queue.append(req)

	func _process(delta: float) -> void:
		if _client == null:
			if _queue.is_empty():
				return
			_client = LobbyClient.new(_queue.pop_front())
		_client.poll(delta)
		if _client.done:
			Records._on_reply(_client.reply)
			_client = null
