class_name Juice
extends CanvasLayer
## Feedback on top of the game: camera kicks and engine rumble, hit-stop with a flash, flying acorns and +N popups.
## Only looks and sounds: nothing here changes the snow, the bucket or the acorns.

const FLY_TIME := 0.55
const MAX_FLYERS := 10
const HIT_STOP := 0.09

var main: Node
var _root: Control
var _flash: ColorRect
var _kick := 0.0
var _rumble := 0.0
var _rumble_t := 0.0
var _scoop_quiet := 1.0


func setup(game: Node) -> void:
	main = game
	layer = 11
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = UiStyle.pixel_root(self, Control.MOUSE_FILTER_IGNORE)
	_flash = ColorRect.new()
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.color = Color(1.0, 0.96, 0.86, 0.0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_flash)


static func shake_on() -> bool:
	return bool(GameSettings.get_value("camera_shake"))


func kick(amount: float) -> void:
	_kick = maxf(_kick, amount)


## Adds the kicks and the engine rumble to the camera; `t` comes back as is with Camera shake off.
func camera(t: Transform3D, delta: float) -> Transform3D:
	_kick = move_toward(_kick, 0.0, delta * 5.0)
	_scoop_quiet += delta
	var m: Machine = main.driving if main.mode == main.Mode.DRIVE else null
	var target := 0.0
	if m != null:
		var k := clampf(Vector2(m.velocity.x, m.velocity.z).length() / float(m.stats["speed"]), 0.0, 1.0)
		target = 0.2 + 0.8 * k
	_rumble = move_toward(_rumble, target, delta * 3.0)
	if not shake_on() or (_kick <= 0.0 and _rumble <= 0.0):
		return t
	_rumble_t += delta
	var right := t.basis.x.normalized()
	t.basis = t.basis.rotated(right, -_kick * _kick * 0.035)
	t.origin -= t.basis.y.normalized() * _kick * _kick * 0.03
	if _rumble > 0.0:
		var r := _rumble * 0.012
		t.origin += t.basis.y.normalized() * sin(_rumble_t * 41.0) * r + right * sin(_rumble_t * 29.0 + 1.3) * r * 0.6
		t.basis = t.basis.rotated(t.basis.z.normalized(), sin(_rumble_t * 23.0) * r * 0.25)
	return t


## A swing bit the snow: crunch, powder and a nod, all bigger for a bigger tool.
func dig(pos: Vector3, tool: Dictionary, units: float) -> void:
	var power := clampf(float(tool["scoop"]) / 12.0, 0.3, 1.0)
	kick(0.4 + 0.6 * power)
	if power > 0.6:
		Audio.play("land_snow")
	main.fx.dust(pos, power)
	if units >= 0.5:
		var c := _root.size * 0.5 + Vector2(randf_range(18.0, 40.0), randf_range(-34.0, -18.0))
		popup("+%d" % roundi(units), c, UiStyle.C_TEXT, 20)


## The blade of the machine we drive went into snow; after a pause it hits like a drift.
func scooped(m: Machine) -> void:
	if not m.driven:
		return
	kick(0.85 if _scoop_quiet > 0.4 else 0.3)
	_scoop_quiet = 0.0


## Acorns fly from `world_pos` (or the bottom of the screen) to the counter; call before the acorns are added.
func pay(amount: int, world_pos: Vector3) -> void:
	var from := _screen_point(world_pos)
	popup("+%d" % amount, from + Vector2(0, -24), UiStyle.C_BRASS_HI, 30)
	var hud := main.hud as Hud
	if hud == null:
		return
	hud.count_delay = FLY_TIME
	var to := hud.acorn_target()
	var n := clampi(amount / 10, 3, MAX_FLYERS)
	for i in n:
		_fly(from + Vector2(randf_range(-30, 30), randf_range(-20, 20)), to, i * 0.05, hud)


func mouse_hit(world_pos: Vector3, amount: int) -> void:
	kick(1.0)
	hit_stop(HIT_STOP)
	flash(0.35)
	pay(amount, world_pos + Vector3.UP * 0.5)


func hit_stop(sec: float) -> void:
	if Engine.time_scale != 1.0 or get_tree().paused:
		return
	Engine.time_scale = 0.05
	get_tree().create_timer(sec, true, false, true).timeout.connect(func():
		if Engine.time_scale == 0.05:
			Engine.time_scale = 1.0)


func _exit_tree() -> void:
	if Engine.time_scale < 0.99:
		Engine.time_scale = 1.0


func flash(alpha: float) -> void:
	_flash.color.a = alpha
	var t := create_tween().set_ignore_time_scale(true)
	t.tween_property(_flash, "color:a", 0.0, 0.2)


func popup(text: String, at: Vector2, color: Color, size: int) -> void:
	var l := UiStyle.label(text, UiStyle.display(), size, color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(l)
	l.reset_size()
	l.position = at - l.size * 0.5
	l.pivot_offset = l.size * 0.5
	l.scale = Vector2.ONE * 0.6
	var t := create_tween().set_ignore_time_scale(true).set_parallel()
	t.tween_property(l, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(l, "position:y", l.position.y - 46.0, 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.tween_property(l, "modulate:a", 0.0, 0.35).set_delay(0.55)
	t.chain().tween_callback(l.queue_free)


func _fly(from: Vector2, to: Vector2, delay: float, hud: Hud) -> void:
	var icon := UiStyle.tex_rect(UiStyle.acorn_icon(), Vector2(22, 26))
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.position = from - icon.custom_minimum_size * 0.5
	icon.modulate.a = 0.0
	_root.add_child(icon)
	var bend := from.lerp(to, 0.5) + Vector2(randf_range(-120, 60), randf_range(-60, 40))
	var half := icon.custom_minimum_size * 0.5
	var move := func(k: float):
		var a := from.lerp(bend, k)
		var b := bend.lerp(to, k)
		icon.position = a.lerp(b, k) - half
	var t := create_tween().set_ignore_time_scale(true)
	t.tween_interval(delay)
	t.tween_property(icon, "modulate:a", 1.0, 0.06)
	t.tween_method(move, 0.0, 1.0, FLY_TIME * randf_range(0.85, 1.15)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(func():
		hud.bump_plate()
		icon.queue_free())


func _screen_point(world_pos: Vector3) -> Vector2:
	var cam: Camera3D = main.cam
	var size := _root.size
	if cam == null or main.world_view.size.x <= 0 or main.world_view.size.y <= 0 or cam.is_position_behind(world_pos):
		return Vector2(size.x * 0.5, size.y * 0.72)
	var p := cam.unproject_position(world_pos) * size / Vector2(main.world_view.size)
	if not Rect2(Vector2.ZERO, size).has_point(p):
		return Vector2(size.x * 0.5, size.y * 0.72)
	return p
