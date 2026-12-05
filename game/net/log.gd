class_name Log
extends RefCounted
## One structured line per event for the lobby and room servers: time, source, event, details as JSON.
## Read on the server with `journalctl -u <service>` or the process output.


static func event(source: String, what: String, data := {}) -> void:
	var rec := {"t": Time.get_datetime_string_from_system(true), "src": source, "event": what}
	rec.merge(data)
	print(JSON.stringify(rec))
