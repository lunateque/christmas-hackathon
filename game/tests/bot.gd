extends Node
## Plays the game through real input events, like a person at the keyboard and mouse.

var main: Node
var failures: Array[String] = []
var checks := 0
var shots_dir := ""
var _time := 0.0


func _process(delta: float) -> void:
	_time += delta


func game_time() -> float:
	return _time


func check(ok: bool, what: String) -> bool:
	checks += 1
	if ok:
		print("  ok   ", what)
	else:
		print("  FAIL ", what)
		failures.append(what)
	return ok


func frames(n := 1) -> void:
	for i in n:
		await get_tree().process_frame


func seconds(t: float) -> void:
	var end := _time + t
	while _time < end:
		await get_tree().process_frame


func key(code: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = pressed
	Input.parse_input_event(e)


## Press and release within the same frame, like a quick tap.
func tap(code: Key) -> void:
	key(code, true)
	key(code, false)
	await frames(2)


## Keys for the open shop: it ignores keys in the first 120 ms (real time) after opening, and
## headless frames run faster than real time, so wait that long without advancing the game.
func shop_key(code: Key) -> void:
	OS.delay_msec(130)
	await tap(code)


func press_for(code: Key, t: float) -> void:
	key(code, true)
	await seconds(t)
	key(code, false)
	await frames(1)


func mouse(button: MouseButton, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = pressed
	e.position = Vector2(640, 360)
	Input.parse_input_event(e)


func click(button: MouseButton) -> void:
	mouse(button, true)
	mouse(button, false)
	await frames(2)


func move_mouse(rel: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.relative = rel
	e.screen_relative = rel
	e.position = Vector2(640, 360)
	Input.parse_input_event(e)


func player() -> Player:
	return main.player


## Turns the view with mouse motion until it looks at `p` (a few frames, like a hand on a mouse).
func look_at_point(p: Vector3) -> void:
	for i in 30:
		var eye: Transform3D = main.cam.global_transform
		var d := p - eye.origin
		var yaw := atan2(-d.x, -d.z)
		var pitch := atan2(d.y, Vector2(d.x, d.z).length())
		var cur_yaw: float
		var cur_pitch: float
		if main.mode == main.Mode.DRIVE:
			var m: Machine = main.driving
			cur_yaw = m.global_rotation.y + m.look_yaw
			cur_pitch = m.look_pitch
		else:
			cur_yaw = player().yaw
			cur_pitch = player().pitch
		var dy := wrapf(yaw - cur_yaw, -PI, PI)
		var dp := pitch - cur_pitch
		if absf(dy) < 0.01 and absf(dp) < 0.01:
			return
		var rel := Vector2(-dy, -dp) / Player.MOUSE_SENSITIVITY
		move_mouse(rel.limit_length(120.0))
		await frames(1)


func look_flat(p: Vector3) -> void:
	var eye: Vector3 = main.cam.global_position
	await look_at_point(Vector3(p.x, eye.y, p.z))


func xz_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Walks to `p` holding W and steering with the mouse. Jumps if stuck. Returns true when within `tol`.
func walk_to(p: Vector3, tol := 0.6, timeout := 25.0) -> bool:
	var end := _time + timeout
	var last_pos := player().global_position
	var stuck_t := 0.0
	key(KEY_W, true)
	while _time < end:
		var pos := player().global_position
		if xz_dist(pos, p) < tol:
			key(KEY_W, false)
			await frames(2)
			return true
		var d := p - pos
		var yaw := atan2(-d.x, -d.z)
		var dy := wrapf(yaw - player().yaw, -PI, PI)
		move_mouse(Vector2(-dy / Player.MOUSE_SENSITIVITY, 0).limit_length(60.0))
		await frames(1)
		if pos.distance_to(last_pos) < 0.02:
			stuck_t += get_process_delta_time()
		else:
			stuck_t = 0.0
		last_pos = pos
		if stuck_t > 0.8:
			stuck_t = 0.0
			await tap(KEY_SPACE)
	key(KEY_W, false)
	await frames(2)
	return false


func walk_path(points: Array, tol := 0.7) -> bool:
	for p in points:
		if not await walk_to(p, tol):
			print("  (stuck walking to %s, at %s)" % [p, player().global_position])
			return false
	return true


func prompt_texts() -> Array:
	var out := []
	for a in main.actions:
		out.append(a["text"])
	return out


func shot(file_name: String) -> void:
	if shots_dir == "":
		return
	await frames(3)
	RenderingServer.force_draw(false, 0.0)
	var img := get_viewport().get_texture().get_image()
	img.save_png(shots_dir.path_join(file_name + ".png"))
	print("  shot ", file_name)
