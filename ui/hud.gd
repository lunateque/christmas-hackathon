class_name Hud
extends CanvasLayer
## In-game HUD. Restrained (RDR2 / TLOU): plain text with soft shadows, one brass ornament (the acorn plate).
## All methods are cheap to call every frame: they only rebuild when the value really changes.

const MARGIN := Vector2(40, 32)
const BAR_W := 300.0

var _built := false
var _root: Control
var _obj_box: VBoxContainer
var _obj_title: Label
var _obj_bar: Control
var _obj_value: Label
var _obj_row: HBoxContainer
var _plate: PanelContainer
var _plate_count: Label
var _plate_delta: Label
var _prompts: HBoxContainer
var _toasts: VBoxContainer
var _held: Array = []         # notifications raised while the HUD was hidden, shown when it comes back
var _cross: Control
var _marker: Control
var _marker_icon: TextureRect
var _shade_tl: TextureRect
var _shade_bl: TextureRect
var _tutorial: TutorialCard
var _clock_box: HBoxContainer
var _clock_dial: Control
var _clock_time: Label
var _clock_day: Label        # "Day 3", small under the time
var _clock_pct: Label
var _shade_tc: TextureRect
var _boss_box: PanelContainer
var _boss_title: Label
var _boss_crowns_draw: Control
var _boss_count: Label
var _boss_bar: Control
var _raid_box: PanelContainer
var _raid_label: Label
var _cine_root: Control       # its own pixel view: the HUD's fades out under a cinematic, the banner must not
var _cine_top: ColorRect
var _cine_bot: ColorRect
var _cine_banner: PanelContainer
var _cine_title: Label
var _cine_sub: Label
var _cine_on := false
var _cine_tween: Tween
var _race_box: PanelContainer
var _race_place: Label
var _race_gap: Label
var _race_key := ""
var _race_place_n := 0
var _hp_box: PanelContainer
var _hp_draw: Control
var _hp_cur := 5
var _hp_max := 5
var _hp_hurt := false
var _dmg_flash: ColorRect
var _dmg_tween: Tween

var _bar_value := 0.0      # shown fraction (eases toward target)
var _bar_target := 0.0
var _bar_full := false
var _obj_key := ""
var _currency := 0
var _currency_shown := 0.0
var _currency_init := false
var _count_tween: Tween
var _delta_tween: Tween
var count_delay := 0.0     # seconds the count waits for flying acorns (game/juice.gd)
var _prompts_key := ""
var _cross_visible := true
var _cross_hl := 0.0
var _cross_hl_target := 0.0
var _marker_on := false
var _marker_icon_path := "<unset>"
var _marker_time := 0.0
var _hud_visible := true
var _clock_on := false
var _clock_hours := 16.0
var _clock_key := ""
var _map_open := false
var _boss_on := false
var _boss_crowns := 0
var _boss_max := 5
var _boss_key := ""
var _raid_on := false
var _raid_key := ""
var _raid_t := 0.0


func _init() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()


func _ready() -> void:
	_build()


# ================================================================== API
func set_objective(title: String, value: float, max_value: float) -> void:
	_build()
	var has_bar := max_value > 0.0
	var frac := clampf(value / max_value, 0.0, 1.0) if has_bar else 0.0
	if title != _obj_key:
		_obj_key = title
		_obj_title.text = title
		_fit_title(title)
		_obj_box.visible = title != "" or has_bar
		_pop_in(_obj_title)
		_bar_value = frac        # new objective: no slide from the old value
	_obj_row.visible = has_bar
	_obj_value.text = "%s / %s" % [UiStyle.fmt_num(value), UiStyle.fmt_num(max_value)] if has_bar else ""
	_bar_target = frac
	var full := has_bar and frac >= 0.999
	if full != _bar_full:
		_bar_full = full
		UiStyle.set_label_color(_obj_value, UiStyle.C_BRASS_HI if full else UiStyle.C_TEXT)
		if full:
			_pulse(_obj_row)
	if not is_inside_tree():
		_bar_value = _bar_target
	_obj_bar.queue_redraw()


func set_currency(amount: int) -> void:
	_build()
	if not _currency_init or not is_inside_tree():
		_currency_init = true
		_currency = amount
		_currency_shown = amount
		_plate_count.text = UiStyle.fmt_int(amount)
		return
	if amount == _currency:
		return
	var delta := amount - _currency
	_currency = amount
	if _count_tween:
		_count_tween.kill()
	_count_tween = create_tween()
	if count_delay > 0.0:
		_count_tween.tween_interval(count_delay)
		count_delay = 0.0
	else:
		_pulse(_plate, 1.08)
	_count_tween.tween_method(_set_shown_currency, _currency_shown, float(amount), 0.6) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_plate_delta.text = ("+" if delta > 0 else "−") + UiStyle.fmt_int(absi(delta))
	UiStyle.set_label_color(_plate_delta, UiStyle.C_BRASS_HI if delta > 0 else UiStyle.C_RED)
	_plate_delta.position.y = 0
	_plate_delta.modulate.a = 1.0
	if _delta_tween != null:
		_delta_tween.kill()
	_delta_tween = create_tween().set_parallel()
	_delta_tween.tween_property(_plate_delta, "position:y", 10.0, 1.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_delta_tween.tween_property(_plate_delta, "modulate:a", 0.0, 0.5).set_delay(0.9)


func set_prompts(prompts: Array) -> void:
	_build()
	var key := var_to_str(prompts)
	if key == _prompts_key:
		return
	_prompts_key = key
	for c in _prompts.get_children():
		_prompts.remove_child(c)
		c.queue_free()
	var first := true
	for p in prompts:
		if typeof(p) != TYPE_DICTIONARY:
			continue
		var keys: Array = p.get("keys", [])
		var txt := str(p.get("text", ""))
		if keys.is_empty() and txt == "":
			continue
		if not first:
			var sep := ColorRect.new()
			sep.color = UiStyle.C_FAINT
			sep.custom_minimum_size = Vector2(2, 20)
			sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_prompts.add_child(sep)
		first = false
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 10)
		item.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if not keys.is_empty():
			item.add_child(UiStyle.key_group(keys, 30))
		if txt != "":
			var l := UiStyle.label(txt, UiStyle.text("bold"), 22)
			l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			l.custom_minimum_size.x = minf(UiStyle.text("bold").get_string_size(txt, 0, -1, 22).x + 6, 380)
			l.clip_text = true
			item.add_child(l)
		_prompts.add_child(item)
	_shade_bl.visible = _prompts.get_child_count() > 0
	if is_inside_tree() and _prompts.get_child_count() > 0:
		_prompts.modulate.a = 0.0
		create_tween().tween_property(_prompts, "modulate:a", 1.0, 0.18)


func show_notification(txt: String, icon_path: String = "") -> void:
	_build()
	if txt.strip_edges() == "":
		return
	if not _hud_visible:     # the shop hides the HUD: say it when the player is back ("Bought ... parked outside")
		_held.append([txt, icon_path])
		return
	var toast := MarginContainer.new()
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		toast.add_theme_constant_override("margin_" + side, {"left": 14, "right": 48, "top": 9, "bottom": 9}[side])
	toast.draw.connect(_draw_toast_bg.bind(toast))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast.add_child(hb)
	if icon_path != "":
		var tex := UiStyle.load_texture(icon_path)
		if tex == null and icon_path.get_file().get_basename() == "acorn":
			tex = UiStyle.tex("acorn")
		if tex:
			var ic := UiStyle.tex_rect(UiStyle.pixel_icon(tex, 32), Vector2(32, 32))
			ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			hb.add_child(ic)
	var l := UiStyle.label(txt, UiStyle.text("medium"), 20)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.max_lines_visible = 3
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var w := UiStyle.text("medium").get_string_size(txt, 0, -1, 20).x + 6
	l.custom_minimum_size.x = clampf(w, 40, 420)
	hb.add_child(l)
	_toasts.add_child(toast)
	_toasts.move_child(toast, 0)          # newest on top, older ones slide down
	while _toasts.get_child_count() > 3:
		var old := _toasts.get_child(_toasts.get_child_count() - 1)
		_toasts.remove_child(old)
		old.queue_free()
	if not is_inside_tree():
		return
	toast.modulate.a = 0.0
	var t := toast.create_tween()
	t.tween_property(toast, "modulate:a", 1.0, 0.22)
	t.tween_interval(3.2 + txt.length() * 0.02)
	t.tween_property(toast, "modulate:a", 0.0, 0.6)
	t.tween_callback(toast.queue_free)


func set_crosshair(visible_: bool, highlight: bool = false) -> void:
	_build()
	_cross_visible = visible_
	_cross_hl_target = 1.0 if highlight else 0.0
	_cross.visible = visible_
	if not is_inside_tree():
		_cross_hl = _cross_hl_target


func set_world_marker(visible_: bool, screen_pos: Vector2 = Vector2.ZERO, icon_path: String = "") -> void:
	_build()
	if visible_ != _marker_on:
		_marker_on = visible_
		if is_inside_tree():
			var t := create_tween()
			t.tween_property(_marker, "modulate:a", 1.0 if visible_ else 0.0, 0.2)
		else:
			_marker.modulate.a = 1.0 if visible_ else 0.0
	if not visible_:
		return
	if icon_path != _marker_icon_path:
		_marker_icon_path = icon_path
		_marker_icon.texture = UiStyle.pixel_icon(UiStyle.item_icon(icon_path, "", "stat_capacity"), 32) if icon_path != "" else UiStyle.tex("stat_capacity")
	var vp := _viewport_size()
	if vp.x < 120.0 or vp.y < 220.0:
		return
	var m := 56.0
	var p := Vector2(clampf(screen_pos.x, m, vp.x - m), clampf(screen_pos.y, m + 60, vp.y - 100))
	# the marker (ring above the point) must not sit on the HUD corners: push it below / above the zone
	for zone in _marker_zones():
		var z := zone.grow(10)
		var mr := Rect2(p + Vector2(-28, -76), Vector2(56, 80))
		if not z.intersects(mr):
			continue
		if z.get_center().y < vp.y * 0.5:
			p.y = z.end.y + 76           # top zones: drop below
		else:
			p.y = z.position.y - 4       # bottom zones: lift above
	p.y = clampf(p.y, 76, vp.y - 4)
	_marker.position = (p / 2.0).round() * 2.0


## The tower clock, top centre: a little clock dial, the day of the party and the time of day, and how much of the
## goal is cleared ("82%", 100% = the Christmas morning). hours: 0.0 .. 24.0; goal: 0..1 (it can fall: the snow
## grows back); day: the day of the party, from 0.
func set_clock(visible_: bool, hours: float = 8.0, goal: float = 0.0, day: int = 0) -> void:
	_build()
	if visible_ != _clock_on:
		_clock_on = visible_
		_clock_box.visible = visible_
		_shade_tc.visible = visible_
		_place_top_alerts()
	if not visible_:
		return
	var pct := clampi(int(floorf(goal * 100.0)), 0, 100)
	var txt := Finale.clock_text(hours)
	var day_txt := tr("Day %d") % (day + 1)
	var key := "%s|%s|%d" % [txt, day_txt, pct]
	if absf(hours - _clock_hours) > 0.004:
		_clock_hours = hours
		_clock_dial.queue_redraw()
	if key == _clock_key:
		return
	_clock_key = key
	_clock_time.text = txt
	_clock_day.text = day_txt
	_clock_pct.text = "%d%%" % pct
	UiStyle.set_label_color(_clock_pct, UiStyle.C_BRASS_HI if pct >= 100 else UiStyle.C_TEXT)


## The party race, top right under the acorns (co-op only): "Place 2 of 4" and the gap to the next one.
## The plate bumps when the place changes, brass when it is first.
func set_race(visible_: bool, place: int = 0, total: int = 0, gap: String = "") -> void:
	_build()
	_race_box.visible = visible_ and not _map_open
	if not visible_:
		_race_key = ""
		_race_place_n = 0
		return
	var key := "%d|%d|%s" % [place, total, gap]
	if key == _race_key:
		return
	_race_key = key
	_race_place.text = tr("Place %d of %d") % [place, total]
	UiStyle.set_label_color(_race_place, UiStyle.C_BRASS_HI if place == 1 else UiStyle.C_TEXT)
	_race_gap.text = gap
	_race_gap.visible = gap != ""
	if _race_place_n != 0 and place != _race_place_n:
		_pulse(_race_box, 1.12 if place < _race_place_n else 1.05)
	_race_place_n = place


func race_visible() -> bool:
	return _race_box != null and _race_box.visible


func set_hp(cur: int, max_hp: int = 5, hurt: bool = false) -> void:
	_build()
	var prev := _hp_cur
	_hp_max = maxi(1, max_hp)
	_hp_cur = clampi(cur, 0, _hp_max)
	_hp_hurt = hurt
	if _hp_box != null:
		_hp_box.visible = not _map_open
	if _hp_draw != null:
		_hp_draw.queue_redraw()
	if _hp_cur < prev and _hp_box != null:
		_pulse(_hp_box, 1.14)


func flash_damage(heavy: bool = false) -> void:
	_build()
	if _dmg_flash == null:
		return
	if _dmg_tween != null:
		_dmg_tween.kill()
	_dmg_flash.color = Color(0.78, 0.07, 0.12, 0.44 if heavy else 0.28)
	_dmg_flash.visible = true
	if is_inside_tree():
		_dmg_tween = create_tween()
		_dmg_tween.tween_property(_dmg_flash, "color:a", 0.0, 0.36 if heavy else 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_dmg_tween.tween_callback(func(): _dmg_flash.visible = false)
	else:
		_dmg_flash.visible = false


## While the map is open the note and the notifications step aside (they would cover the map's corner).
## Compact boss bar & golden crowns counter, shown top-centre ONLY while the Mouse King is active.
func set_boss(visible_: bool, title: String = "", crowns: int = 0, max_crowns: int = 5) -> void:
	_build()
	var prev_crowns := _boss_crowns
	var prev_on := _boss_on
	_boss_on = visible_
	_boss_max = maxi(1, max_crowns)
	_boss_crowns = clampi(crowns, 0, _boss_max)
	_sync_top_alerts()
	if not visible_:
		_boss_key = ""
		return
	var key := "%s|%d|%d" % [title, _boss_crowns, _boss_max]
	if key == _boss_key:
		return
	_boss_key = key
	_boss_title.text = title
	_boss_count.text = "%d / %d" % [_boss_crowns, _boss_max]
	_boss_crowns_draw.queue_redraw()
	_boss_bar.queue_redraw()
	if prev_on and _boss_crowns < prev_crowns:
		_pulse(_boss_box, 1.09)
	elif not prev_on:
		_pop_in(_boss_box)


## Crisp top-centre warning shown ONLY while mice are raiding the Great Christmas Tree (hidden under boss bar).
func set_raid_alert(visible_: bool, text: String = "") -> void:
	_build()
	_raid_on = visible_ and text.strip_edges() != ""
	_sync_top_alerts()
	if not _raid_on:
		_raid_key = ""
		return
	if text != _raid_key:
		_raid_key = text
		_raid_label.text = text
		_pop_in(_raid_box)


func boss_visible() -> bool:
	return _boss_box != null and _boss_box.visible


func raid_alert_visible() -> bool:
	return _raid_box != null and _raid_box.visible


## Dramatic widescreen letterbox + lower-third title card for Tree Raid & Mouse King arrival.
func set_cinema_banner(visible_: bool, title: String = "", subtitle: String = "", gold_accent: bool = false) -> void:
	_build()
	if visible_ == _cine_on and (not visible_ or (_cine_title.text == title and _cine_sub.text == subtitle)):
		return
	_cine_on = visible_
	if _cine_tween != null:
		_cine_tween.kill()
		_cine_tween = null
	if visible_:
		_cine_title.text = title
		_cine_sub.text = subtitle
		_cine_sub.visible = subtitle.strip_edges() != ""
		UiStyle.set_label_color(_cine_title, UiStyle.C_BRASS_HI if gold_accent else UiStyle.C_RED)
		_cine_top.visible = true
		_cine_bot.visible = true
		_cine_banner.visible = true
		if is_inside_tree():
			_cine_top.modulate.a = 0.0
			_cine_bot.modulate.a = 0.0
			_cine_banner.modulate.a = 0.0
			_cine_tween = create_tween().set_parallel()
			_cine_tween.tween_property(_cine_top, "modulate:a", 1.0, 0.24)
			_cine_tween.tween_property(_cine_bot, "modulate:a", 1.0, 0.24)
			_cine_tween.tween_property(_cine_banner, "modulate:a", 1.0, 0.26)
			if _hud_visible:
				_cine_tween.tween_property(_root, "modulate:a", 0.0, 0.20)
		else:
			_cine_top.modulate.a = 1.0
			_cine_bot.modulate.a = 1.0
			_cine_banner.modulate.a = 1.0
			if _hud_visible:
				_root.modulate.a = 0.0
	else:
		if is_inside_tree() and _cine_banner.visible:
			_cine_tween = create_tween().set_parallel()
			_cine_tween.tween_property(_cine_top, "modulate:a", 0.0, 0.22)
			_cine_tween.tween_property(_cine_bot, "modulate:a", 0.0, 0.22)
			_cine_tween.tween_property(_cine_banner, "modulate:a", 0.0, 0.22)
			if _hud_visible:
				_cine_tween.tween_property(_root, "modulate:a", 1.0, 0.22)
			_cine_tween.chain().tween_callback(func():
				_cine_top.visible = false
				_cine_bot.visible = false
				_cine_banner.visible = false)
		else:
			_cine_top.visible = false
			_cine_bot.visible = false
			_cine_banner.visible = false
			if _hud_visible:
				_root.modulate.a = 1.0


func cinema_visible() -> bool:
	return _cine_on


func _sync_top_alerts() -> void:
	if _boss_box != null:
		_boss_box.visible = _boss_on and not _map_open
	if _raid_box != null:
		_raid_box.visible = _raid_on and not _boss_on and not _map_open
	_place_top_alerts()


func _place_top_alerts() -> void:
	var y := MARGIN.y + 44.0 if _clock_on else MARGIN.y - 4.0
	if _boss_box != null:
		_boss_box.offset_top = y
	if _raid_box != null:
		_raid_box.offset_top = y + 2.0


func set_map_open(open: bool) -> void:
	_build()
	_map_open = open
	_tutorial.hidden_by_map = open
	_tutorial.modulate.a = 0.0 if open else 1.0
	_toasts.visible = not open
	if _race_box != null and _race_key != "":
		_race_box.visible = not open
	if _hp_box != null:
		_hp_box.visible = not open
	_sync_top_alerts()


func acorn_target() -> Vector2:
	_build()
	var r := _plate.get_global_rect()
	return Vector2(r.position.x + 34.0, r.get_center().y)


func bump_plate() -> void:
	_pulse(_plate, 1.05)


## The "first steps" note (top-left, over the objective). The game drives it; see game/tutorial.gd.
func tutorial_card() -> TutorialCard:
	_build()
	return _tutorial


func set_hud_visible(visible_: bool) -> void:
	_build()
	if visible_ == _hud_visible:
		return
	_hud_visible = visible_
	if visible_:
		var held := _held
		_held = []
		for h in held.slice(maxi(0, held.size() - 3)):
			show_notification(h[0], h[1])
	if is_inside_tree():
		var t := create_tween()
		t.tween_property(_root, "modulate:a", 1.0 if visible_ else 0.0, 0.25)
	else:
		_root.modulate.a = 1.0 if visible_ else 0.0


# ================================================================== internals
func _process(delta: float) -> void:
	if not _built:
		return
	if absf(_bar_value - _bar_target) > 0.0005:
		_bar_value = lerpf(_bar_value, _bar_target, 1.0 - exp(-delta * 10.0))
		_obj_bar.queue_redraw()
	if absf(_cross_hl - _cross_hl_target) > 0.001:
		_cross_hl = move_toward(_cross_hl, _cross_hl_target, delta * 6.0)
		_cross.queue_redraw()
	# notifications sit under the tutorial note while it is up
	var toast_y := MARGIN.y + 92.0
	if _tutorial.visible:
		toast_y = maxf(toast_y, _tutorial.card_rect().end.y + 14.0)
	_toasts.position.y = toast_y
	if _marker_on:
		_marker_time += delta
		_marker.get_child(0).position.y = roundf(sin(_marker_time * 2.6) * 2.0) * 2.0 - 72.0
	if _raid_box != null and _raid_box.visible:
		_raid_t += delta
		var k := 0.85 + 0.15 * sin(_raid_t * 6.0)
		_raid_box.modulate = Color(1.0, k, k, _raid_box.modulate.a)


## Long objective titles step down a size (32 -> 26 -> 22) before the ellipsis cuts them.
func _fit_title(title: String) -> void:
	var avail := _obj_box.custom_minimum_size.x
	var f := UiStyle.display()
	var size := 22
	for s in [32, 26, 22]:
		if f.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x <= avail:
			size = s
			break
	_obj_title.label_settings = UiStyle.settings(f, size, UiStyle.C_TEXT)


## Screen zones the marker must not cover: objective + notifications, acorn plate, key prompts.
func _marker_zones() -> Array[Rect2]:
	var zones: Array[Rect2] = []
	if _obj_box.visible:
		var r := _obj_box.get_rect()
		if _toasts.get_child_count() > 0:
			r = r.merge(_toasts.get_rect())
		zones.append(r)
	elif _toasts.get_child_count() > 0:
		zones.append(_toasts.get_rect())
	if _tutorial.visible:
		zones.append(_tutorial.card_rect())
	zones.append(_plate.get_rect())
	if _race_box != null and _race_box.visible:
		zones.append(_race_box.get_rect())
	if _clock_box.visible:
		zones.append(_clock_box.get_rect())
	if _boss_box != null and _boss_box.visible:
		zones.append(_boss_box.get_rect())
	if _raid_box != null and _raid_box.visible:
		zones.append(_raid_box.get_rect())
	if _prompts.get_child_count() > 0:
		zones.append(_prompts.get_rect())
	return zones


func _viewport_size() -> Vector2:
	if is_inside_tree():
		return get_viewport().get_visible_rect().size
	return Vector2(1280, 720)


func _set_shown_currency(v: float) -> void:
	_currency_shown = v
	_plate_count.text = UiStyle.fmt_int(int(roundf(v)))


func _pop_in(c: Control) -> void:
	if not is_inside_tree():
		return
	c.modulate.a = 0.0
	var t := create_tween()
	t.tween_property(c, "modulate:a", 1.0, 0.25)


func _pulse(c: Control, amount: float = 1.06) -> void:
	if not is_inside_tree():
		return
	c.pivot_offset = c.size * 0.5
	var t := create_tween()
	t.tween_property(c, "scale", Vector2.ONE * amount, 0.08).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.tween_property(c, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _build() -> void:
	if _built:
		return
	_built = true
	_root = UiStyle.pixel_root(self, Control.MOUSE_FILTER_IGNORE)

	# soft shades behind the text corners
	_shade_tl = _shade(Vector2(-260, -150), Vector2(820, 300), Control.PRESET_TOP_LEFT, 0.42)
	_shade_bl = _shade(Vector2(-260, -150), Vector2(820, 300), Control.PRESET_BOTTOM_LEFT, 0.34)
	_shade_bl.visible = false

	# ---- objective, top-left
	_obj_box = VBoxContainer.new()
	_obj_box.name = "Objective"
	_obj_box.position = MARGIN
	_obj_box.add_theme_constant_override("separation", 2)
	_obj_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_obj_box)
	_obj_title = UiStyle.label("", UiStyle.display(), 32)
	_obj_title.custom_minimum_size.x = 0
	_obj_title.autowrap_mode = TextServer.AUTOWRAP_OFF
	_obj_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_obj_title.clip_text = true
	_obj_title.custom_minimum_size = Vector2(0, 40)
	_obj_title.size_flags_horizontal = Control.SIZE_FILL
	_obj_box.add_child(_obj_title)
	_obj_box.custom_minimum_size.x = BAR_W + 110
	_obj_row = HBoxContainer.new()
	_obj_row.add_theme_constant_override("separation", 14)
	_obj_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_obj_box.add_child(_obj_row)
	_obj_bar = Control.new()
	_obj_bar.custom_minimum_size = Vector2(BAR_W, 20)
	_obj_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_obj_bar.draw.connect(_draw_bar)
	_obj_row.add_child(_obj_bar)
	_obj_value = UiStyle.label("", UiStyle.text("bold"), 22)
	_obj_row.add_child(_obj_value)
	_obj_box.visible = false

	# ---- acorn plate, top-right
	_plate = PanelContainer.new()
	_plate.name = "Acorns"
	_plate.add_theme_stylebox_override("panel", _plate_box())
	_plate.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate.anchor_left = 1.0
	_plate.anchor_right = 1.0
	_plate.offset_right = -MARGIN.x
	_plate.offset_left = -MARGIN.x - 170
	_plate.offset_top = MARGIN.y - 6
	_plate.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_root.add_child(_plate)
	var ph := HBoxContainer.new()
	ph.add_theme_constant_override("separation", 12)
	ph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate.add_child(ph)
	var acorn := UiStyle.tex_rect(UiStyle.acorn_icon(), Vector2(26, 30))
	acorn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ph.add_child(acorn)
	_plate_count = UiStyle.label("0", UiStyle.display(), 28)
	_plate_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_plate_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_plate_count.custom_minimum_size.x = 80
	ph.add_child(_plate_count)
	var delta_holder := Control.new()
	delta_holder.anchor_left = 1.0
	delta_holder.anchor_right = 1.0
	delta_holder.offset_left = -MARGIN.x - 200
	delta_holder.offset_right = -MARGIN.x - 18
	delta_holder.offset_top = MARGIN.y + 44
	delta_holder.offset_bottom = MARGIN.y + 70
	delta_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(delta_holder)
	_plate_delta = UiStyle.label("", UiStyle.display(), 22, UiStyle.C_BRASS_HI)
	_plate_delta.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_plate_delta.size = Vector2(182, 26)
	_plate_delta.modulate.a = 0.0
	delta_holder.add_child(_plate_delta)

	# ---- the party race, top right under the acorns (co-op only)
	_race_box = PanelContainer.new()
	_race_box.name = "Race"
	_race_box.add_theme_stylebox_override("panel", _plate_box())
	_race_box.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_race_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_race_box.anchor_left = 1.0
	_race_box.anchor_right = 1.0
	_race_box.offset_right = -MARGIN.x
	_race_box.offset_left = -MARGIN.x - 170
	_race_box.offset_top = MARGIN.y + 76
	_race_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_race_box.visible = false
	_root.add_child(_race_box)
	var rvb := VBoxContainer.new()
	rvb.add_theme_constant_override("separation", 0)
	rvb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_race_box.add_child(rvb)
	_race_place = UiStyle.label("", UiStyle.display(), 24)
	_race_place.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rvb.add_child(_race_place)
	_race_gap = UiStyle.label("", UiStyle.text("bold"), 16, UiStyle.C_DIM)
	_race_gap.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_race_gap.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED     # carries a player's name
	rvb.add_child(_race_gap)

	# ---- key prompts, bottom-left
	_prompts = HBoxContainer.new()
	_prompts.name = "Prompts"
	_prompts.add_theme_constant_override("separation", 18)
	_prompts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompts.anchor_top = 1.0
	_prompts.anchor_bottom = 1.0
	_prompts.offset_left = MARGIN.x
	_prompts.offset_bottom = -MARGIN.y - 4
	_prompts.offset_top = -MARGIN.y - 4 - 32
	_prompts.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_root.add_child(_prompts)

	# ---- player health hearts, bottom-right (clear of acorns, race box, and prompts)
	_hp_box = PanelContainer.new()
	_hp_box.name = "Health"
	var hsb := StyleBoxFlat.new()
	hsb.bg_color = Color(0.08, 0.05, 0.11, 0.80)
	hsb.border_color = Color(UiStyle.C_BRASS, 0.72)
	hsb.set_border_width_all(2)
	hsb.content_margin_left = 12
	hsb.content_margin_right = 12
	hsb.content_margin_top = 8
	hsb.content_margin_bottom = 8
	_hp_box.add_theme_stylebox_override("panel", hsb)
	_hp_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_box.anchor_left = 1.0
	_hp_box.anchor_right = 1.0
	_hp_box.anchor_top = 1.0
	_hp_box.anchor_bottom = 1.0
	_hp_box.offset_right = -MARGIN.x
	_hp_box.offset_left = -MARGIN.x - 134
	_hp_box.offset_bottom = -MARGIN.y - 4
	_hp_box.offset_top = -MARGIN.y - 40
	_hp_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_hp_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_root.add_child(_hp_box)
	_hp_draw = Control.new()
	_hp_draw.custom_minimum_size = Vector2(106, 18)
	_hp_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_draw.draw.connect(_draw_hearts)
	_hp_box.add_child(_hp_draw)

	# ---- damage red flash overlay
	_dmg_flash = ColorRect.new()
	_dmg_flash.name = "DamageFlash"
	_dmg_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dmg_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dmg_flash.color = Color(0.78, 0.07, 0.12, 0.0)
	_dmg_flash.visible = false
	add_child(_dmg_flash)

	# ---- notifications, left under the objective
	_toasts = VBoxContainer.new()
	_toasts.name = "Notifications"
	_toasts.position = Vector2(MARGIN.x - 14, MARGIN.y + 92)
	_toasts.add_theme_constant_override("separation", 6)
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_toasts)

	# ---- tutorial note, top-left over the objective
	_tutorial = TutorialCard.new()
	_tutorial.name = "Tutorial"
	_tutorial.position = MARGIN - Vector2(6, 4)
	_root.add_child(_tutorial)

	# ---- the tower clock, top centre
	_shade_tc = TextureRect.new()
	_shade_tc.texture = UiStyle.corner_shade(0.4)
	_shade_tc.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shade_tc.stretch_mode = TextureRect.STRETCH_SCALE
	_shade_tc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade_tc.anchor_left = 0.5
	_shade_tc.anchor_right = 0.5
	_shade_tc.offset_left = -300
	_shade_tc.offset_right = 300
	_shade_tc.offset_top = -110
	_shade_tc.offset_bottom = 130
	_shade_tc.visible = false
	_root.add_child(_shade_tc)
	_shade_tc.get_parent().move_child(_shade_tc, 0)
	_clock_box = HBoxContainer.new()
	_clock_box.name = "Clock"
	_clock_box.add_theme_constant_override("separation", 12)
	_clock_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clock_box.anchor_left = 0.5
	_clock_box.anchor_right = 0.5
	_clock_box.offset_top = MARGIN.y - 8
	_clock_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_clock_box.visible = false
	_root.add_child(_clock_box)
	_clock_dial = Control.new()
	_clock_dial.custom_minimum_size = Vector2(46, 46)
	_clock_dial.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clock_dial.draw.connect(_draw_clock)
	_clock_box.add_child(_clock_dial)
	var tcol := VBoxContainer.new()
	tcol.add_theme_constant_override("separation", 0)
	tcol.alignment = BoxContainer.ALIGNMENT_CENTER
	tcol.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clock_box.add_child(tcol)
	_clock_time = UiStyle.label("8.00 am", UiStyle.display(), 28)
	_clock_time.custom_minimum_size.x = 132
	tcol.add_child(_clock_time)
	_clock_day = UiStyle.label("Day 1", UiStyle.text("bold"), 14, UiStyle.C_DIM)
	_clock_day.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	tcol.add_child(_clock_day)
	var sep := ColorRect.new()
	sep.color = UiStyle.C_FAINT
	sep.custom_minimum_size = Vector2(2, 26)
	sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clock_box.add_child(sep)
	_clock_pct = UiStyle.label("0%", UiStyle.display(), 28)
	_clock_pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_clock_pct.custom_minimum_size.x = 64
	_clock_box.add_child(_clock_pct)
	_clock_box.add_child(UiStyle.label(tr("cleared"), UiStyle.text("bold"), 20, UiStyle.C_DIM))
	# centre the row on the screen whatever its width
	_clock_box.resized.connect(func():
		_clock_box.offset_left = -roundf(_clock_box.size.x / 4.0) * 2.0
		_clock_box.offset_right = _clock_box.offset_left + _clock_box.size.x)

	# ---- Mouse King, top centre under the clock (ONLY while he is in the square). No box: like the clock and the
	# objective it floats on the corner shade, his title in brass over five pixel crowns and a bar in the
	# objective's style, filled in red.
	_boss_box = PanelContainer.new()
	_boss_box.name = "BossBar"
	_boss_box.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_boss_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_box.anchor_left = 0.5
	_boss_box.anchor_right = 0.5
	_boss_box.offset_left = -180
	_boss_box.offset_right = 180
	_boss_box.offset_top = MARGIN.y + 44
	_boss_box.custom_minimum_size = Vector2(360, 0)
	_boss_box.visible = false
	_root.add_child(_boss_box)
	var bvb := VBoxContainer.new()
	bvb.add_theme_constant_override("separation", 2)
	bvb.alignment = BoxContainer.ALIGNMENT_CENTER
	bvb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_box.add_child(bvb)
	var bhb := HBoxContainer.new()
	bhb.add_theme_constant_override("separation", 14)
	bhb.alignment = BoxContainer.ALIGNMENT_CENTER
	bhb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bvb.add_child(bhb)
	_boss_title = UiStyle.label(tr("Mouse King"), UiStyle.display(), 26, UiStyle.C_BRASS_HI)
	bhb.add_child(_boss_title)
	_boss_crowns_draw = Control.new()
	_boss_crowns_draw.custom_minimum_size = Vector2(5 * 28 - 6, 20)
	_boss_crowns_draw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_boss_crowns_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_crowns_draw.draw.connect(_draw_boss_crowns)
	bhb.add_child(_boss_crowns_draw)
	_boss_count = UiStyle.label("", UiStyle.text("bold"), 16, UiStyle.C_TEXT)     # read by tests; the crowns say it
	_boss_count.visible = false
	bhb.add_child(_boss_count)
	_boss_bar = Control.new()
	_boss_bar.custom_minimum_size = Vector2(340, 12)
	_boss_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_boss_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_bar.draw.connect(_draw_boss_bar)
	bvb.add_child(_boss_bar)

	# ---- Christmas Tree raid alert, top centre under the clock (ONLY during a raid): the words in the HUD's own
	# display type, red like the clock in its last hour, between two brass rules with diamonds; no box
	_raid_box = PanelContainer.new()
	_raid_box.name = "TreeRaidAlert"
	_raid_box.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_raid_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_raid_box.anchor_left = 0.5
	_raid_box.anchor_right = 0.5
	_raid_box.offset_top = MARGIN.y + 46
	_raid_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_raid_box.visible = false
	_root.add_child(_raid_box)
	var rhb := HBoxContainer.new()
	rhb.add_theme_constant_override("separation", 12)
	rhb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_raid_box.add_child(rhb)
	rhb.add_child(_rule(false))
	_raid_label = UiStyle.label("", UiStyle.display(), 26, UiStyle.C_RED)
	rhb.add_child(_raid_label)
	rhb.add_child(_rule(true))
	# centre the line on the screen whatever its width
	_raid_box.resized.connect(func():
		_raid_box.offset_left = -roundf(_raid_box.size.x / 4.0) * 2.0
		_raid_box.offset_right = _raid_box.offset_left + _raid_box.size.x)

	# ---- crosshair
	_cross = Control.new()
	_cross.name = "Crosshair"
	_cross.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cross.draw.connect(_draw_cross)
	_root.add_child(_cross)

	# ---- world marker (positioned by its centre point; the ring floats above it)
	_marker = Control.new()
	_marker.name = "WorldMarker"
	_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marker.modulate.a = 0.0
	_root.add_child(_marker)
	var mk := Control.new()
	mk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mk.position = Vector2(-26, -72)
	_marker.add_child(mk)
	var ring := UiStyle.tex_rect(UiStyle.tex("marker_ring"), Vector2(52, 52))
	mk.add_child(ring)
	_marker_icon = UiStyle.tex_rect(null, Vector2(32, 32))
	_marker_icon.position = Vector2(10, 10)
	_marker_icon.size = Vector2(32, 32)
	mk.add_child(_marker_icon)
	var arrow := UiStyle.tex_rect(UiStyle.tex("marker_arrow"), Vector2(18, 12))
	arrow.position = Vector2(18, 56)
	arrow.size = Vector2(18, 12)
	mk.add_child(arrow)

	# ---- cinematic event spotlight (widescreen bars + lower-third storybook drama banner), drawn on the same
	# chunky pixel grid as the rest of the UI and framed with the game's brass panel
	_cine_root = UiStyle.pixel_root(self, Control.MOUSE_FILTER_IGNORE)
	_cine_top = ColorRect.new()
	_cine_top.name = "CinemaTop"
	_cine_top.color = Color(0.05, 0.04, 0.09, 0.92)
	_cine_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cine_top.anchor_left = 0.0
	_cine_top.anchor_right = 1.0
	_cine_top.offset_top = 0
	_cine_top.offset_bottom = 42
	_cine_top.visible = false
	_cine_root.add_child(_cine_top)
	var top_trim := ColorRect.new()
	top_trim.color = Color(UiStyle.C_BRASS, 0.65)
	top_trim.anchor_left = 0.0
	top_trim.anchor_right = 1.0
	top_trim.anchor_top = 1.0
	top_trim.anchor_bottom = 1.0
	top_trim.offset_top = -2
	top_trim.offset_bottom = 0
	top_trim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cine_top.add_child(top_trim)

	_cine_bot = ColorRect.new()
	_cine_bot.name = "CinemaBot"
	_cine_bot.color = Color(0.05, 0.04, 0.09, 0.92)
	_cine_bot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cine_bot.anchor_left = 0.0
	_cine_bot.anchor_right = 1.0
	_cine_bot.anchor_top = 1.0
	_cine_bot.anchor_bottom = 1.0
	_cine_bot.offset_top = -42
	_cine_bot.offset_bottom = 0
	_cine_bot.visible = false
	_cine_root.add_child(_cine_bot)
	var bot_trim := ColorRect.new()
	bot_trim.color = Color(UiStyle.C_BRASS, 0.65)
	bot_trim.anchor_left = 0.0
	bot_trim.anchor_right = 1.0
	bot_trim.offset_top = 0
	bot_trim.offset_bottom = 2
	bot_trim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cine_bot.add_child(bot_trim)

	_cine_banner = PanelContainer.new()
	_cine_banner.name = "CinemaBanner"
	_cine_banner.add_theme_stylebox_override("panel", UiStyle.box("panel", 26, Vector4(40, 16, 40, 20)))
	_cine_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cine_banner.anchor_left = 0.5
	_cine_banner.anchor_right = 0.5
	_cine_banner.anchor_top = 1.0
	_cine_banner.anchor_bottom = 1.0
	_cine_banner.offset_bottom = -64
	_cine_banner.offset_top = -158
	_cine_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_cine_banner.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_cine_banner.visible = false
	_cine_root.add_child(_cine_banner)
	var cvb := VBoxContainer.new()
	cvb.add_theme_constant_override("separation", 4)
	cvb.alignment = BoxContainer.ALIGNMENT_CENTER
	cvb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cine_banner.add_child(cvb)
	var ctitle := HBoxContainer.new()
	ctitle.add_theme_constant_override("separation", 16)
	ctitle.alignment = BoxContainer.ALIGNMENT_CENTER
	ctitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cvb.add_child(ctitle)
	ctitle.add_child(_rule(false))
	_cine_title = UiStyle.label("", UiStyle.display(), 40, UiStyle.C_BRASS_HI)
	_cine_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ctitle.add_child(_cine_title)
	ctitle.add_child(_rule(true))
	_cine_sub = UiStyle.label("", UiStyle.text("bold"), 20, UiStyle.C_TEXT)
	_cine_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cvb.add_child(_cine_sub)
	_cine_banner.resized.connect(func():
		_cine_banner.offset_left = -roundf(_cine_banner.size.x / 4.0) * 2.0
		_cine_banner.offset_right = _cine_banner.offset_left + _cine_banner.size.x)


func _shade(off: Vector2, sz: Vector2, preset: int, alpha: float) -> TextureRect:
	var r := TextureRect.new()
	r.texture = UiStyle.corner_shade(alpha)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_preset(preset)
	if preset == Control.PRESET_BOTTOM_LEFT:
		r.offset_top = -sz.y - off.y
		r.offset_bottom = -off.y
	else:
		r.offset_top = off.y
		r.offset_bottom = off.y + sz.y
	r.offset_left = off.x
	r.offset_right = off.x + sz.x
	_root.add_child(r)
	return r


static func _plate_box() -> StyleBoxTexture:
	var s := StyleBoxTexture.new()
	s.texture = UiStyle.tex("plate")
	s.texture_margin_left = 22
	s.texture_margin_right = 22
	s.texture_margin_top = 16
	s.texture_margin_bottom = 16
	s.content_margin_left = 22
	s.content_margin_right = 24
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	return s


func _draw_bar() -> void:
	# pixel bar on the 2-unit grid: ink outline, recessed track, two-tone fill, brass diamond caps
	var w := floorf(_obj_bar.size.x / 2.0) * 2.0
	var y := floorf(_obj_bar.size.y / 4.0) * 2.0 - 2.0
	var ink := Color(0.05, 0.03, 0.06, 0.85)
	_obj_bar.draw_rect(Rect2(4, y - 2, w - 8, 8), ink)
	_obj_bar.draw_rect(Rect2(6, y, w - 12, 4), Color(0.95, 0.88, 0.78, 0.18))
	var fw := floorf((w - 12) * _bar_value / 2.0) * 2.0
	if fw >= 2.0:
		var top := UiStyle.C_BRASS_HI if _bar_full else Color("f6e6cf")
		var low := UiStyle.C_BRASS if _bar_full else Color("d9ae8e")
		_obj_bar.draw_rect(Rect2(6, y, fw, 2), top)
		_obj_bar.draw_rect(Rect2(6, y + 2, fw, 2), low)
	for x in [0.0, w - 10.0]:
		_obj_bar.draw_rect(Rect2(x + 2, y - 4, 6, 12), ink)
		_obj_bar.draw_rect(Rect2(x, y - 2, 10, 8), ink)
		_obj_bar.draw_rect(Rect2(x + 4, y - 2, 2, 8), UiStyle.C_BRASS)
		_obj_bar.draw_rect(Rect2(x + 2, y, 6, 4), UiStyle.C_BRASS)
		_obj_bar.draw_rect(Rect2(x + 4, y, 2, 2), UiStyle.C_BRASS_HI)


func _draw_hearts() -> void:
	var n := maxi(1, _hp_max)
	var step := 22.0
	var x0 := floorf((_hp_draw.size.x - (n * step - 4.0)) * 0.5 / 2.0) * 2.0
	var ink := UiStyle.C_INK
	for i in n:
		var x := x0 + float(i) * step
		var on := i < _hp_cur
		var fill := Color("e84552") if on else Color(0.24, 0.18, 0.28, 0.55)
		var hi := Color("ff9aa2") if on else Color(0.32, 0.25, 0.36, 0.45)
		if on and _hp_hurt:
			fill = Color("ff707a")
		# Crisp 16x14 pixel heart on the 2-unit grid
		_hp_draw.draw_rect(Rect2(x + 2, 0, 4, 2), ink)
		_hp_draw.draw_rect(Rect2(x + 10, 0, 4, 2), ink)
		_hp_draw.draw_rect(Rect2(x, 2, 16, 6), ink)
		_hp_draw.draw_rect(Rect2(x + 2, 8, 12, 2), ink)
		_hp_draw.draw_rect(Rect2(x + 4, 10, 8, 2), ink)
		_hp_draw.draw_rect(Rect2(x + 6, 12, 4, 2), ink)
		_hp_draw.draw_rect(Rect2(x + 2, 2, 4, 4), fill)
		_hp_draw.draw_rect(Rect2(x + 10, 2, 4, 4), fill)
		_hp_draw.draw_rect(Rect2(x + 2, 4, 12, 4), fill)
		_hp_draw.draw_rect(Rect2(x + 4, 8, 8, 2), fill)
		_hp_draw.draw_rect(Rect2(x + 6, 10, 4, 2), fill)
		_hp_draw.draw_rect(Rect2(x + 4, 2, 2, 2), hi)


func _draw_boss_crowns() -> void:
	var n := maxi(1, _boss_max)
	var step := 28.0
	var x0 := floorf((_boss_crowns_draw.size.x - (n * step - 6.0)) * 0.5 / 2.0) * 2.0
	var d := _boss_crowns_draw
	var ink := Color(0.05, 0.03, 0.06, 0.9)
	for i in n:
		var x := x0 + float(i) * step
		var on := i < _boss_crowns
		# a 22x18 pixel crown: three peaks with a pearl on each, a band with a ruby; a knocked-off crown is only
		# its dark outline
		for r in [Rect2(x, 10, 22, 8), Rect2(x, 2, 6, 10), Rect2(x + 8, 0, 6, 12), Rect2(x + 16, 2, 6, 10)]:
			d.draw_rect(r, ink if on else Color(0.05, 0.03, 0.06, 0.45))
		if not on:
			continue
		for r in [Rect2(x + 2, 4, 2, 8), Rect2(x + 10, 2, 2, 10), Rect2(x + 18, 4, 2, 8)]:
			d.draw_rect(r, UiStyle.C_BRASS_HI)
		d.draw_rect(Rect2(x + 2, 12, 18, 4), UiStyle.C_BRASS)
		d.draw_rect(Rect2(x + 2, 12, 18, 2), UiStyle.C_BRASS_HI)
		d.draw_rect(Rect2(x + 4, 6, 4, 4), UiStyle.C_BRASS)
		d.draw_rect(Rect2(x + 14, 6, 4, 4), UiStyle.C_BRASS)
		for px in [x + 2, x + 10, x + 18]:
			d.draw_rect(Rect2(px, 2 if px == x + 10 else 4, 2, 2), Color("fff6dc"))
		d.draw_rect(Rect2(x + 10, 12, 2, 4), UiStyle.C_RED)


## The objective bar's shape (ink outline, recessed track, two-tone fill, brass diamond caps), filled in red by
## the crowns he still wears, notched between them.
func _draw_boss_bar() -> void:
	var w := floorf(_boss_bar.size.x / 2.0) * 2.0
	var y := 4.0
	var ink := Color(0.05, 0.03, 0.06, 0.85)
	_boss_bar.draw_rect(Rect2(4, y - 2, w - 8, 8), ink)
	_boss_bar.draw_rect(Rect2(6, y, w - 12, 4), Color(0.95, 0.88, 0.78, 0.18))
	var inner_w := w - 12.0
	var fw := floorf(inner_w * float(_boss_crowns) / float(maxi(1, _boss_max)) / 2.0) * 2.0
	if fw >= 2.0:
		_boss_bar.draw_rect(Rect2(6, y, fw, 2), Color("f07a6e"))
		_boss_bar.draw_rect(Rect2(6, y + 2, fw, 2), UiStyle.C_RED)
	for i in range(1, _boss_max):
		var sx := 6.0 + floorf(inner_w * float(i) / float(_boss_max) / 2.0) * 2.0
		_boss_bar.draw_rect(Rect2(sx, y, 2, 4), ink)
	for x in [0.0, w - 10.0]:
		_boss_bar.draw_rect(Rect2(x + 2, y - 4, 6, 12), ink)
		_boss_bar.draw_rect(Rect2(x, y - 2, 10, 8), ink)
		_boss_bar.draw_rect(Rect2(x + 4, y - 2, 2, 8), UiStyle.C_BRASS)
		_boss_bar.draw_rect(Rect2(x + 2, y, 6, 4), UiStyle.C_BRASS)
		_boss_bar.draw_rect(Rect2(x + 4, y, 2, 2), UiStyle.C_BRASS_HI)


## A short brass rule with a diamond at its inner end, either side of the raid alert (like the menu flourishes).
func _rule(left_diamond: bool) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(56, 12)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func():
		var ink := Color(0.05, 0.03, 0.06, 0.8)
		var dx := 0.0 if left_diamond else 44.0
		var lx := 12.0 if left_diamond else 0.0
		c.draw_rect(Rect2(lx, 4, 44, 4), ink)
		c.draw_rect(Rect2(lx, 4, 44, 2), UiStyle.C_BRASS)
		c.draw_rect(Rect2(dx + 4, 0, 4, 12), ink)
		c.draw_rect(Rect2(dx + 2, 2, 8, 8), ink)
		c.draw_rect(Rect2(dx + 4, 2, 4, 8), UiStyle.C_BRASS)
		c.draw_rect(Rect2(dx + 2, 4, 8, 4), UiStyle.C_BRASS)
		c.draw_rect(Rect2(dx + 4, 4, 2, 2), UiStyle.C_BRASS_HI))
	return c


## The dial texture, then the two hands in whole UI pixels (2 units), like the tower clock.
func _draw_clock() -> void:
	_clock_dial.draw_texture_rect(UiStyle.tex("clock"), Rect2(Vector2.ZERO, Vector2(46, 46)), false)
	var c := Vector2(22, 22)
	var h := _clock_hours
	for hand in [[fmod(h, 12.0) / 12.0, 9.0], [fmod(h, 1.0), 14.0]]:
		var a: float = hand[0] * TAU
		var d := Vector2(sin(a), -cos(a))
		var steps := int(hand[1] / 2.0)
		for i in steps + 1:
			var p := ((c + d * i * 2.0) / 2.0).floor() * 2.0
			_clock_dial.draw_rect(Rect2(p, Vector2(2, 2)), UiStyle.C_INK)
	_clock_dial.draw_rect(Rect2(c, Vector2(2, 2)), UiStyle.C_BRASS)


func _draw_cross() -> void:
	var hl := _cross_hl
	var c := UiStyle.C_TEXT.lerp(UiStyle.C_BRASS_HI, hl)
	_cross.draw_rect(Rect2(-4, -4, 8, 8), Color(0.03, 0.02, 0.04, 0.55))
	_cross.draw_rect(Rect2(-2, -2, 4, 4), Color(c, 0.95))
	if hl > 0.01:
		# four short brass ticks closing in around the dot
		var r := roundf(lerpf(18.0, 12.0, hl) / 2.0) * 2.0
		var a := Color(UiStyle.C_BRASS_HI, hl * 0.95)
		var sh := Color(0.03, 0.02, 0.04, hl * 0.5)
		for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			var p: Vector2 = (d * r).round()
			var rect := Rect2(p - Vector2(1, 1), Vector2(2, 2)).expand(p + d * 6)
			_cross.draw_rect(rect.grow(2), sh)
			_cross.draw_rect(rect, a)


func _draw_toast_bg(toast: Control) -> void:
	var sz := toast.size
	var g := _toast_grad()
	toast.draw_texture_rect(g, Rect2(Vector2.ZERO, sz), false)
	toast.draw_texture_rect(_toast_line(), Rect2(0, 0, sz.x, 2), false)
	toast.draw_texture_rect(_toast_line(), Rect2(0, sz.y - 2, sz.x, 2), false)


static var _grad_bg: GradientTexture2D
static var _grad_line: GradientTexture2D

static func _toast_grad() -> GradientTexture2D:
	if _grad_bg == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
		g.colors = PackedColorArray([Color(0.07, 0.05, 0.08, 0.78), Color(0.07, 0.05, 0.08, 0.6), Color(0.07, 0.05, 0.08, 0.0)])
		_grad_bg = GradientTexture2D.new()
		_grad_bg.gradient = g
		_grad_bg.width = 256
		_grad_bg.height = 4
	return _grad_bg


static func _toast_line() -> GradientTexture2D:
	if _grad_line == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.6, 1.0])
		g.colors = PackedColorArray([Color(UiStyle.C_BRASS, 0.85), Color(UiStyle.C_BRASS, 0.35), Color(UiStyle.C_BRASS, 0.0)])
		_grad_line = GradientTexture2D.new()
		_grad_line.gradient = g
		_grad_line.width = 256
		_grad_line.height = 1
	return _grad_line
