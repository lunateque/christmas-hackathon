extends Node
## Root of the server processes: the lobby service (`-- --lobby`) or one party's room (`-- --room ...`).


func _ready() -> void:
	Engine.max_fps = 60
	var n: Node = LobbyServer.new() if Net.role == "lobby" else RoomHost.new()
	n.name = "Lobby" if Net.role == "lobby" else "Room"
	add_child(n)
