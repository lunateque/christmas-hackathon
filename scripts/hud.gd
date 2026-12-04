class_name HudLayer
extends CanvasLayer

signal start_solo_pressed(nick: String)
signal start_coop_pressed(room: String, nick: String)
signal shop_toggled(opened: bool)
signal purchase_succeeded(is_steam: bool)
signal drink_bought
signal next_night_pressed

const COL_BG_DARK   := Color(0.114, 0.071, 0.055, 0.94)
const COL_BG_ROW    := Color(0.165, 0.106, 0.082, 0.96)
const COL_BG_SEL    := Color(0.245, 0.155, 0.105, 0.98)
const COL_GOLD_LINE := Color(0.76, 0.58, 0.30, 0.92)
const COL_GOLD_HI   := Color(0.98, 0.80, 0.38, 1.0)
const COL_CREAM     := Color(0.96, 0.91, 0.82)
const COL_MUTED     := Color(0.76, 0.67, 0.56)

var _textures: Dictionary = {}

# Title screen
var _title_wrap: CenterContainer
var _nick_edit: LineEdit
var _room_edit: LineEdit
var _title_head: Label
var _title_sub: Label
var _nick_lbl: Label
var _room_lbl: Label
var _btn_solo: Button
var _btn_coop: Button

# Live HUD
var _hud_root: Control
var _nuts_label: Label
var _plaza_label: Label
var _plaza_bar: ProgressBar
var _windup_label: Label
var _windup_bar: ProgressBar
var _warmth_label: Label
var _warmth_bar: ProgressBar
var _buff_label: Label
var _combo_label: Label
var _quest_panel: PanelContainer
var _quest_label: Label
var _king_panel: PanelContainer
var _king_label: Label
var _frozen_panel: PanelContainer
var _frozen_label: Label
var _ps1_btn: Button
var _shop_hud_btn: Button
var _tool_icon_rect: TextureRect
var _tool_name_lbl: Label
var _hint_lbl: Label
var _prompt_lbl: Label
var _capture_lbl: Label
var _crosshair: ColorRect
var _toast_box: VBoxContainer
var _chat_box: VBoxContainer
var _pop_layer: Control

# Cozy Indoor Shelter & Drosselmeyer Shop Overlay
var _shop_wrap: CenterContainer
var _shop_title_lbl: Label
var _shop_quote_lbl: Label
var _shop_nuts_lbl: Label
var _tab_buttons: Dictionary = {}
var _list_box: VBoxContainer
var _detail_icon: TextureRect
var _detail_title: Label
var _detail_desc: Label
var _detail_stats: VBoxContainer
var _detail_action_btn: Button
var _back_btn: Button

var _active_tab: String = "tools" # "tools" | "drinks" | "outfits" | "upgrades"
var _selected_id: Variant = GameState.ToolId.SHOVEL

# Victory / Next Night
var _victory_wrap: CenterContainer
var _victory_title: Label
var _victory_sub: Label
var _btn_next_night: Button
var _btn_continue: Button

var shop_open: bool = false
var near_shop: bool = false


func _ready() -> void:
	layer = 10
	_load_textures()
	_build_ui()
	GameState.state_changed.connect(_refresh)
	GameState.toast_emitted.connect(_push_toast)
	GameState.nut_popped.connect(_spawn_nut_pop)
	GameState.victory_reached.connect(_on_victory_reached)
	GameState.locale_changed.connect(func(_l: String): _refresh_texts(); _refresh())
	GameState.ps1_toggled.connect(func(on: bool):
		if _ps1_btn:
			_ps1_btn.text = "PS1: ON" if on else "PS1: HD"
	)
	Net.remote_emote.connect(_on_emote_chat)
	_refresh_texts()
	_refresh()


func _load_textures() -> void:
	var names := ["drosselmeyer_shop", "icon_nut", "icon_shovel", "icon_scraper", "icon_blower", "icon_bulldozer", "icon_cannon", "icon_cocoa"]
	for n in names:
		var path := "res://assets/textures/%s.png" % n
		if ResourceLoader.exists(path):
			_textures[n] = load(path) as Texture2D


func _tex(key: String) -> Texture2D:
	return _textures.get(key, _textures.get("icon_nut", null))


func _make_box_style(bg: Color, border: Color, bw: int = 2, rad: int = 8, pad_x: int = 12, pad_y: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(rad)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb


func _style_btn(btn: Button, bg: Color, border: Color, fg: Color, fsz: int = 15) -> void:
	var n := _make_box_style(bg, border, 2, 7, 11, 7)
	var h := _make_box_style(bg.lightened(0.14), COL_GOLD_HI, 2, 7, 11, 7)
	var p := _make_box_style(bg.darkened(0.12), border, 2, 7, 11, 7)
	btn.add_theme_stylebox_override("normal", n)
	btn.add_theme_stylebox_override("hover", h)
	btn.add_theme_stylebox_override("pressed", p)
	btn.add_theme_color_override("font_color", fg)
	btn.add_theme_color_override("font_hover_color", fg)
	btn.add_theme_color_override("font_pressed_color", fg)
	btn.add_theme_font_size_override("font_size", fsz)
	btn.focus_mode = Control.FOCUS_NONE


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# ==========================================================================
	# 1. LIVE HUD
	# ==========================================================================
	_hud_root = Control.new()
	_hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.visible = false
	root.add_child(_hud_root)

	_pop_layer = Control.new()
	_pop_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pop_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_pop_layer)

	# Top-Left: Plaza Progress + Windup + Body Warmth + Shelter/Shop Button
	var tl_panel := PanelContainer.new()
	tl_panel.anchor_left = 0.0
	tl_panel.anchor_top = 0.0
	tl_panel.offset_left = 14
	tl_panel.offset_top = 12
	tl_panel.add_theme_stylebox_override("panel", _make_box_style(COL_BG_DARK, COL_GOLD_LINE, 2, 10, 12, 7))
	_hud_root.add_child(tl_panel)

	var tl_row := HBoxContainer.new()
	tl_row.add_theme_constant_override("separation", 10)
	tl_panel.add_child(tl_row)

	var bars_v := VBoxContainer.new()
	bars_v.add_theme_constant_override("separation", 4)
	tl_row.add_child(bars_v)

	_plaza_label = Label.new()
	_plaza_label.add_theme_font_size_override("font_size", 14)
	_plaza_label.add_theme_color_override("font_color", COL_CREAM)
	bars_v.add_child(_plaza_label)

	_plaza_bar = ProgressBar.new()
	_plaza_bar.min_value = 0.0
	_plaza_bar.max_value = 100.0
	_plaza_bar.show_percentage = false
	_plaza_bar.custom_minimum_size = Vector2(240, 6)
	_plaza_bar.add_theme_stylebox_override("background", _make_box_style(Color(0.07, 0.05, 0.04, 0.9), Color(0.42, 0.31, 0.18), 1, 3, 0, 0))
	_plaza_bar.add_theme_stylebox_override("fill", _make_box_style(COL_GOLD_HI, COL_GOLD_HI, 0, 3, 0, 0))
	bars_v.add_child(_plaza_bar)

	# Windup + Warmth dual bars!
	var dual_row := HBoxContainer.new()
	dual_row.add_theme_constant_override("separation", 10)
	bars_v.add_child(dual_row)

	var w_box := HBoxContainer.new()
	w_box.add_theme_constant_override("separation", 5)
	dual_row.add_child(w_box)
	_windup_label = Label.new()
	_windup_label.add_theme_font_size_override("font_size", 11)
	_windup_label.add_theme_color_override("font_color", Color(0.64, 0.90, 1.0))
	w_box.add_child(_windup_label)
	_windup_bar = ProgressBar.new()
	_windup_bar.min_value = 0.0
	_windup_bar.max_value = 100.0
	_windup_bar.show_percentage = false
	_windup_bar.custom_minimum_size = Vector2(58, 7)
	_windup_bar.add_theme_stylebox_override("background", _make_box_style(Color(0.07, 0.05, 0.04, 0.9), Color(0.32, 0.45, 0.56), 1, 3, 0, 0))
	_windup_bar.add_theme_stylebox_override("fill", _make_box_style(Color(0.48, 0.86, 1.0), Color(0.48, 0.86, 1.0), 0, 3, 0, 0))
	w_box.add_child(_windup_bar)

	var t_box := HBoxContainer.new()
	t_box.add_theme_constant_override("separation", 5)
	dual_row.add_child(t_box)
	_warmth_label = Label.new()
	_warmth_label.add_theme_font_size_override("font_size", 11)
	_warmth_label.add_theme_color_override("font_color", Color(1.0, 0.72, 0.36))
	t_box.add_child(_warmth_label)
	_warmth_bar = ProgressBar.new()
	_warmth_bar.min_value = 0.0
	_warmth_bar.max_value = 100.0
	_warmth_bar.show_percentage = false
	_warmth_bar.custom_minimum_size = Vector2(58, 7)
	_warmth_bar.add_theme_stylebox_override("background", _make_box_style(Color(0.07, 0.05, 0.04, 0.9), Color(0.54, 0.32, 0.16), 1, 3, 0, 0))
	_warmth_bar.add_theme_stylebox_override("fill", _make_box_style(Color(1.0, 0.56, 0.22), Color(1.0, 0.56, 0.22), 0, 3, 0, 0))
	t_box.add_child(_warmth_bar)

	_buff_label = Label.new()
	_buff_label.add_theme_font_size_override("font_size", 11)
	_buff_label.add_theme_color_override("font_color", Color(0.60, 0.96, 0.68))
	_buff_label.visible = false
	bars_v.add_child(_buff_label)

	_shop_hud_btn = Button.new()
	_shop_hud_btn.text = "Дом [Tab]"
	_style_btn(_shop_hud_btn, Color(0.36, 0.18, 0.10), COL_GOLD_HI, COL_GOLD_HI, 13)
	_shop_hud_btn.pressed.connect(func(): set_shop_open(not shop_open))
	tl_row.add_child(_shop_hud_btn)

	_ps1_btn = Button.new()
	_ps1_btn.text = "PS1: ON"
	_style_btn(_ps1_btn, COL_BG_ROW, COL_GOLD_LINE, COL_CREAM, 12)
	_ps1_btn.pressed.connect(func(): GameState.set_ps1(not GameState.ps1_enabled))
	tl_row.add_child(_ps1_btn)

	var lang_btn := Button.new()
	lang_btn.text = "RU/KK/EN"
	_style_btn(lang_btn, COL_BG_ROW, COL_GOLD_LINE, COL_CREAM, 12)
	lang_btn.pressed.connect(func(): GameState.cycle_locale())
	tl_row.add_child(lang_btn)

	# Top-Center: Active Goal / Blizzard Pill
	var q_wrap := CenterContainer.new()
	q_wrap.anchor_left = 0.0
	q_wrap.anchor_right = 1.0
	q_wrap.anchor_top = 0.0
	q_wrap.offset_top = 78
	q_wrap.offset_bottom = 114
	q_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(q_wrap)

	_quest_panel = PanelContainer.new()
	_quest_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quest_panel.add_theme_stylebox_override("panel", _make_box_style(Color(0.11, 0.07, 0.05, 0.86), COL_GOLD_LINE, 1, 10, 16, 6))
	q_wrap.add_child(_quest_panel)

	_quest_label = Label.new()
	_quest_label.add_theme_font_size_override("font_size", 14)
	_quest_label.add_theme_color_override("font_color", COL_GOLD_HI)
	_quest_panel.add_child(_quest_label)

	# Mouse King Crown Bar
	var k_wrap := CenterContainer.new()
	k_wrap.anchor_left = 0.0
	k_wrap.anchor_right = 1.0
	k_wrap.anchor_top = 0.0
	k_wrap.offset_top = 116
	k_wrap.offset_bottom = 152
	k_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(k_wrap)

	_king_panel = PanelContainer.new()
	_king_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_king_panel.add_theme_stylebox_override("panel", _make_box_style(Color(0.36, 0.08, 0.11, 0.94), COL_GOLD_HI, 2, 10, 18, 6))
	_king_panel.visible = false
	k_wrap.add_child(_king_panel)

	_king_label = Label.new()
	_king_label.add_theme_font_size_override("font_size", 15)
	_king_label.add_theme_color_override("font_color", COL_GOLD_HI)
	_king_panel.add_child(_king_label)

	# Top-Right: Nut Counter + Combo
	var tr_v := VBoxContainer.new()
	tr_v.anchor_left = 1.0
	tr_v.anchor_right = 1.0
	tr_v.anchor_top = 0.0
	tr_v.offset_left = -182
	tr_v.offset_right = -14
	tr_v.offset_top = 12
	tr_v.add_theme_constant_override("separation", 6)
	tr_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(tr_v)

	var nut_panel := PanelContainer.new()
	nut_panel.add_theme_stylebox_override("panel", _make_box_style(COL_BG_DARK, COL_GOLD_HI, 2, 10, 14, 7))
	tr_v.add_child(nut_panel)

	var nut_row := HBoxContainer.new()
	nut_row.alignment = BoxContainer.ALIGNMENT_CENTER
	nut_row.add_theme_constant_override("separation", 10)
	nut_panel.add_child(nut_row)

	var nut_ic := TextureRect.new()
	nut_ic.texture = _tex("icon_nut")
	nut_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	nut_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	nut_ic.custom_minimum_size = Vector2(28, 28)
	nut_row.add_child(nut_ic)

	_nuts_label = Label.new()
	_nuts_label.text = "0"
	_nuts_label.add_theme_font_size_override("font_size", 22)
	_nuts_label.add_theme_color_override("font_color", COL_GOLD_HI)
	nut_row.add_child(_nuts_label)

	_combo_label = Label.new()
	_combo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_combo_label.add_theme_font_size_override("font_size", 16)
	_combo_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.36))
	_combo_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_combo_label.add_theme_constant_override("shadow_offset_x", 2)
	_combo_label.add_theme_constant_override("shadow_offset_y", 2)
	_combo_label.visible = false
	tr_v.add_child(_combo_label)

	# Toast feed (right)
	_toast_box = VBoxContainer.new()
	_toast_box.anchor_left = 1.0
	_toast_box.anchor_right = 1.0
	_toast_box.anchor_top = 0.0
	_toast_box.offset_left = -380
	_toast_box.offset_right = -14
	_toast_box.offset_top = 106
	_toast_box.offset_bottom = 320
	_toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_toast_box)

	# Kazakh Squad Emote Chat Feed (bottom-left!)
	_chat_box = VBoxContainer.new()
	_chat_box.anchor_left = 0.0
	_chat_box.anchor_top = 1.0
	_chat_box.anchor_bottom = 1.0
	_chat_box.offset_left = 16
	_chat_box.offset_right = 460
	_chat_box.offset_top = -230
	_chat_box.offset_bottom = -82
	_chat_box.alignment = BoxContainer.ALIGNMENT_END
	_chat_box.add_theme_constant_override("separation", 5)
	_chat_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_chat_box)

	# Frozen Ice Overlay Banner (when player freezes solid!)
	var frz_wrap := CenterContainer.new()
	frz_wrap.anchor_left = 0.0
	frz_wrap.anchor_right = 1.0
	frz_wrap.anchor_top = 1.0
	frz_wrap.anchor_bottom = 1.0
	frz_wrap.offset_top = -132
	frz_wrap.offset_bottom = -78
	frz_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(frz_wrap)

	_frozen_panel = PanelContainer.new()
	_frozen_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frozen_panel.add_theme_stylebox_override("panel", _make_box_style(Color(0.08, 0.22, 0.36, 0.94), Color(0.55, 0.90, 1.0), 2, 10, 18, 8))
	_frozen_panel.visible = false
	frz_wrap.add_child(_frozen_panel)

	_frozen_label = Label.new()
	_frozen_label.add_theme_font_size_override("font_size", 16)
	_frozen_label.add_theme_color_override("font_color", Color(0.84, 0.96, 1.0))
	_frozen_panel.add_child(_frozen_label)

	# Crosshair
	_crosshair = ColorRect.new()
	_crosshair.color = Color(1.0, 0.94, 0.78, 0.82)
	_crosshair.anchor_left = 0.5
	_crosshair.anchor_right = 0.5
	_crosshair.anchor_top = 0.5
	_crosshair.anchor_bottom = 0.5
	_crosshair.offset_left = -2
	_crosshair.offset_right = 2
	_crosshair.offset_top = -2
	_crosshair.offset_bottom = 2
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_crosshair)

	_prompt_lbl = Label.new()
	_prompt_lbl.anchor_left = 0.5
	_prompt_lbl.anchor_right = 0.5
	_prompt_lbl.anchor_top = 0.5
	_prompt_lbl.anchor_bottom = 0.5
	_prompt_lbl.offset_left = -240
	_prompt_lbl.offset_right = 240
	_prompt_lbl.offset_top = 48
	_prompt_lbl.offset_bottom = 80
	_prompt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_lbl.add_theme_font_size_override("font_size", 16)
	_prompt_lbl.add_theme_color_override("font_color", COL_GOLD_HI)
	_prompt_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_prompt_lbl.add_theme_constant_override("shadow_offset_x", 2)
	_prompt_lbl.add_theme_constant_override("shadow_offset_y", 2)
	_prompt_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_lbl.visible = false
	_hud_root.add_child(_prompt_lbl)

	_capture_lbl = Label.new()
	_capture_lbl.anchor_left = 0.5
	_capture_lbl.anchor_right = 0.5
	_capture_lbl.anchor_top = 0.5
	_capture_lbl.anchor_bottom = 0.5
	_capture_lbl.offset_left = -260
	_capture_lbl.offset_right = 260
	_capture_lbl.offset_top = 20
	_capture_lbl.offset_bottom = 48
	_capture_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_capture_lbl.text = "Кликни по экрану для обзора мышью · E / Tab — Зайти в тёплый дом"
	_capture_lbl.add_theme_font_size_override("font_size", 14)
	_capture_lbl.add_theme_color_override("font_color", COL_CREAM)
	_capture_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_capture_lbl.add_theme_constant_override("shadow_offset_x", 2)
	_capture_lbl.add_theme_constant_override("shadow_offset_y", 2)
	_capture_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_capture_lbl.visible = false
	_hud_root.add_child(_capture_lbl)

	# Bottom-Center Tool & Controls ribbon
	var bot_wrap := CenterContainer.new()
	bot_wrap.anchor_left = 0.0
	bot_wrap.anchor_right = 1.0
	bot_wrap.anchor_top = 1.0
	bot_wrap.anchor_bottom = 1.0
	bot_wrap.offset_top = -66
	bot_wrap.offset_bottom = -10
	bot_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(bot_wrap)

	var bot_card := PanelContainer.new()
	bot_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bot_card.add_theme_stylebox_override("panel", _make_box_style(Color(0.11, 0.07, 0.05, 0.85), COL_GOLD_LINE, 1, 10, 14, 6))
	bot_wrap.add_child(bot_card)

	var bot_row := HBoxContainer.new()
	bot_row.add_theme_constant_override("separation", 12)
	bot_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bot_card.add_child(bot_row)

	_tool_icon_rect = TextureRect.new()
	_tool_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tool_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_tool_icon_rect.custom_minimum_size = Vector2(34, 34)
	bot_row.add_child(_tool_icon_rect)

	var bot_text_v := VBoxContainer.new()
	bot_text_v.add_theme_constant_override("separation", 2)
	bot_row.add_child(bot_text_v)

	_tool_name_lbl = Label.new()
	_tool_name_lbl.add_theme_font_size_override("font_size", 14)
	_tool_name_lbl.add_theme_color_override("font_color", COL_GOLD_HI)
	bot_text_v.add_child(_tool_name_lbl)

	_hint_lbl = Label.new()
	_hint_lbl.add_theme_font_size_override("font_size", 12)
	_hint_lbl.add_theme_color_override("font_color", COL_MUTED)
	bot_text_v.add_child(_hint_lbl)

	# ==========================================================================
	# 2. WARM SHELTER & DROSSELMEYER SHOP OVERLAY (4 TABS + KAZAKH SPEECH QUOTE!)
	# ==========================================================================
	_shop_wrap = CenterContainer.new()
	_shop_wrap.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shop_wrap.visible = false
	root.add_child(_shop_wrap)

	var shop_frame := PanelContainer.new()
	shop_frame.custom_minimum_size = Vector2(1010, 560)
	shop_frame.add_theme_stylebox_override("panel", _make_box_style(COL_BG_DARK, COL_GOLD_HI, 3, 14, 18, 16))
	_shop_wrap.add_child(shop_frame)

	var shop_cols := HBoxContainer.new()
	shop_cols.add_theme_constant_override("separation", 18)
	shop_frame.add_child(shop_cols)

	var left_col := VBoxContainer.new()
	left_col.custom_minimum_size = Vector2(280, 0)
	left_col.add_theme_constant_override("separation", 8)
	shop_cols.add_child(left_col)

	var sign_card := PanelContainer.new()
	sign_card.add_theme_stylebox_override("panel", _make_box_style(Color(0.24, 0.13, 0.08, 0.98), COL_GOLD_HI, 2, 10, 10, 7))
	left_col.add_child(sign_card)

	_shop_title_lbl = Label.new()
	_shop_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_shop_title_lbl.add_theme_font_size_override("font_size", 19)
	_shop_title_lbl.add_theme_color_override("font_color", COL_GOLD_HI)
	sign_card.add_child(_shop_title_lbl)

	var portrait_frame := PanelContainer.new()
	portrait_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	portrait_frame.add_theme_stylebox_override("panel", _make_box_style(Color(0.08, 0.05, 0.04), COL_GOLD_LINE, 2, 10, 4, 4))
	left_col.add_child(portrait_frame)

	var portrait := TextureRect.new()
	portrait.texture = _tex("drosselmeyer_shop")
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	portrait.size_flags_vertical = Control.SIZE_EXPAND_FILL
	portrait_frame.add_child(portrait)

	# Cozy Fireplace Kazakh quote speech bubble from Drosselmeyer!
	var quote_card := PanelContainer.new()
	quote_card.add_theme_stylebox_override("panel", _make_box_style(Color(0.18, 0.11, 0.07, 0.96), COL_GOLD_LINE, 1, 8, 10, 6))
	left_col.add_child(quote_card)

	_shop_quote_lbl = Label.new()
	_shop_quote_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_shop_quote_lbl.add_theme_font_size_override("font_size", 12)
	_shop_quote_lbl.add_theme_color_override("font_color", COL_CREAM)
	quote_card.add_child(_shop_quote_lbl)

	_back_btn = Button.new()
	_back_btn.custom_minimum_size = Vector2(0, 38)
	_style_btn(_back_btn, COL_BG_ROW, COL_GOLD_LINE, COL_CREAM, 14)
	_back_btn.pressed.connect(func(): set_shop_open(false))
	left_col.add_child(_back_btn)

	var right_area := VBoxContainer.new()
	right_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_area.add_theme_constant_override("separation", 12)
	shop_cols.add_child(right_area)

	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 7)
	right_area.add_child(tab_row)

	for tab_id in ["tools", "drinks", "outfits", "upgrades"]:
		var tb := Button.new()
		tb.custom_minimum_size = Vector2(118, 38)
		tb.pressed.connect(func():
			_active_tab = tab_id
			if tab_id == "tools": _selected_id = GameState.ToolId.SHOVEL
			elif tab_id == "drinks": _selected_id = "cocoa"
			elif tab_id == "outfits": _selected_id = "ushanka"
			else: _selected_id = "speed"
			_rebuild_shop_list()
		)
		tab_row.add_child(tb)
		_tab_buttons[tab_id] = tb

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_row.add_child(spacer)

	var shop_nut_badge := PanelContainer.new()
	shop_nut_badge.add_theme_stylebox_override("panel", _make_box_style(COL_BG_ROW, COL_GOLD_HI, 2, 8, 12, 4))
	tab_row.add_child(shop_nut_badge)
	var sn_row := HBoxContainer.new()
	sn_row.add_theme_constant_override("separation", 8)
	shop_nut_badge.add_child(sn_row)
	var sn_ic := TextureRect.new()
	sn_ic.texture = _tex("icon_nut")
	sn_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sn_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sn_ic.custom_minimum_size = Vector2(24, 24)
	sn_row.add_child(sn_ic)
	_shop_nuts_lbl = Label.new()
	_shop_nuts_lbl.add_theme_font_size_override("font_size", 18)
	_shop_nuts_lbl.add_theme_color_override("font_color", COL_GOLD_HI)
	sn_row.add_child(_shop_nuts_lbl)

	var shop_split := HBoxContainer.new()
	shop_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shop_split.add_theme_constant_override("separation", 14)
	right_area.add_child(shop_split)

	var list_frame := PanelContainer.new()
	list_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_frame.size_flags_stretch_ratio = 1.5
	list_frame.add_theme_stylebox_override("panel", _make_box_style(Color(0.085, 0.052, 0.04, 0.96), COL_GOLD_LINE, 2, 10, 10, 10))
	shop_split.add_child(list_frame)

	var list_scroll := ScrollContainer.new()
	list_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_frame.add_child(list_scroll)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 7)
	list_scroll.add_child(_list_box)

	var detail_frame := PanelContainer.new()
	detail_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_frame.size_flags_stretch_ratio = 1.0
	detail_frame.add_theme_stylebox_override("panel", _make_box_style(Color(0.095, 0.058, 0.045, 0.96), COL_GOLD_LINE, 2, 10, 14, 14))
	shop_split.add_child(detail_frame)

	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 9)
	detail_frame.add_child(dv)

	var icon_center := CenterContainer.new()
	dv.add_child(icon_center)
	_detail_icon = TextureRect.new()
	_detail_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_detail_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_detail_icon.custom_minimum_size = Vector2(110, 110)
	icon_center.add_child(_detail_icon)

	_detail_title = Label.new()
	_detail_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail_title.add_theme_font_size_override("font_size", 19)
	_detail_title.add_theme_color_override("font_color", COL_GOLD_HI)
	dv.add_child(_detail_title)

	_detail_desc = Label.new()
	_detail_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_desc.add_theme_font_size_override("font_size", 13)
	_detail_desc.add_theme_color_override("font_color", COL_MUTED)
	dv.add_child(_detail_desc)

	_detail_stats = VBoxContainer.new()
	_detail_stats.add_theme_constant_override("separation", 5)
	_detail_stats.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dv.add_child(_detail_stats)

	_detail_action_btn = Button.new()
	_detail_action_btn.custom_minimum_size = Vector2(0, 46)
	_style_btn(_detail_action_btn, Color(0.55, 0.24, 0.14), COL_GOLD_HI, COL_CREAM, 16)
	_detail_action_btn.pressed.connect(_on_detail_action_pressed)
	dv.add_child(_detail_action_btn)

	# ==========================================================================
	# 3. TITLE SCREEN
	# ==========================================================================
	_title_wrap = CenterContainer.new()
	_title_wrap.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(_title_wrap)

	var title_card := PanelContainer.new()
	title_card.custom_minimum_size = Vector2(680, 390)
	title_card.add_theme_stylebox_override("panel", _make_box_style(COL_BG_DARK, COL_GOLD_HI, 3, 14, 20, 18))
	_title_wrap.add_child(title_card)

	var t_cols := HBoxContainer.new()
	t_cols.add_theme_constant_override("separation", 20)
	title_card.add_child(t_cols)

	var t_port_frame := PanelContainer.new()
	t_port_frame.custom_minimum_size = Vector2(235, 340)
	t_port_frame.add_theme_stylebox_override("panel", _make_box_style(Color(0.08, 0.05, 0.04), COL_GOLD_LINE, 2, 10, 4, 4))
	t_cols.add_child(t_port_frame)

	var t_port := TextureRect.new()
	t_port.texture = _tex("drosselmeyer_shop")
	t_port.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t_port.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	t_port.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_port.size_flags_vertical = Control.SIZE_EXPAND_FILL
	t_port_frame.add_child(t_port)

	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_theme_constant_override("separation", 11)
	t_cols.add_child(tv)

	_title_head = Label.new()
	_title_head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_head.add_theme_font_size_override("font_size", 21)
	_title_head.add_theme_color_override("font_color", COL_GOLD_HI)
	tv.add_child(_title_head)

	_title_sub = Label.new()
	_title_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_sub.add_theme_font_size_override("font_size", 13)
	_title_sub.add_theme_color_override("font_color", COL_MUTED)
	tv.add_child(_title_sub)

	var r1 := HBoxContainer.new()
	tv.add_child(r1)
	_nick_lbl = Label.new()
	_nick_lbl.custom_minimum_size = Vector2(82, 0)
	_nick_lbl.add_theme_color_override("font_color", COL_CREAM)
	r1.add_child(_nick_lbl)
	_nick_edit = LineEdit.new()
	_nick_edit.text = "Щелкунчик"
	_nick_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r1.add_child(_nick_edit)

	var r2 := HBoxContainer.new()
	tv.add_child(r2)
	_room_lbl = Label.new()
	_room_lbl.custom_minimum_size = Vector2(82, 0)
	_room_lbl.add_theme_color_override("font_color", COL_CREAM)
	r2.add_child(_room_lbl)
	_room_edit = LineEdit.new()
	_room_edit.text = "SIGMA"
	_room_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r2.add_child(_room_edit)

	_btn_solo = Button.new()
	_btn_solo.custom_minimum_size = Vector2(0, 48)
	_style_btn(_btn_solo, Color(0.76, 0.50, 0.16), COL_GOLD_HI, Color(0.08, 0.05, 0.03), 17)
	_btn_solo.pressed.connect(func():
		_title_wrap.visible = false
		_hud_root.visible = true
		start_solo_pressed.emit(_nick_edit.text)
	)
	tv.add_child(_btn_solo)

	_btn_coop = Button.new()
	_btn_coop.custom_minimum_size = Vector2(0, 42)
	_style_btn(_btn_coop, Color(0.18, 0.28, 0.42), COL_GOLD_LINE, COL_CREAM, 15)
	_btn_coop.pressed.connect(func():
		_title_wrap.visible = false
		_hud_root.visible = true
		start_coop_pressed.emit(_room_edit.text, _nick_edit.text)
	)
	tv.add_child(_btn_coop)

	var lang_title := Button.new()
	lang_title.text = "ҚАЗ / РУС / ENG"
	_style_btn(lang_title, COL_BG_ROW, COL_GOLD_LINE, COL_MUTED, 13)
	lang_title.pressed.connect(func(): GameState.cycle_locale())
	tv.add_child(lang_title)

	# ==========================================================================
	# 4. VICTORY / NIGHT 2+ MODAL
	# ==========================================================================
	_victory_wrap = CenterContainer.new()
	_victory_wrap.set_anchors_preset(Control.PRESET_FULL_RECT)
	_victory_wrap.visible = false
	root.add_child(_victory_wrap)

	var v_card := PanelContainer.new()
	v_card.custom_minimum_size = Vector2(500, 260)
	v_card.add_theme_stylebox_override("panel", _make_box_style(COL_BG_DARK, COL_GOLD_HI, 3, 14, 20, 18))
	_victory_wrap.add_child(v_card)

	var vv := VBoxContainer.new()
	vv.add_theme_constant_override("separation", 12)
	v_card.add_child(vv)

	_victory_title = Label.new()
	_victory_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_victory_title.add_theme_font_size_override("font_size", 24)
	_victory_title.add_theme_color_override("font_color", COL_GOLD_HI)
	vv.add_child(_victory_title)

	_victory_sub = Label.new()
	_victory_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_victory_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_victory_sub.add_theme_font_size_override("font_size", 14)
	_victory_sub.add_theme_color_override("font_color", COL_CREAM)
	vv.add_child(_victory_sub)

	_btn_next_night = Button.new()
	_btn_next_night.custom_minimum_size = Vector2(0, 46)
	_style_btn(_btn_next_night, Color(0.76, 0.50, 0.16), COL_GOLD_HI, Color(0.08, 0.05, 0.03), 16)
	_btn_next_night.pressed.connect(func():
		_victory_wrap.visible = false
		_crosshair.visible = true
		next_night_pressed.emit()
	)
	vv.add_child(_btn_next_night)

	_btn_continue = Button.new()
	_btn_continue.custom_minimum_size = Vector2(0, 40)
	_style_btn(_btn_continue, COL_BG_ROW, COL_GOLD_LINE, COL_CREAM, 14)
	_btn_continue.pressed.connect(func():
		_victory_wrap.visible = false
		_crosshair.visible = true
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	)
	vv.add_child(_btn_continue)


# ==============================================================================
# SHELTER & SHOP INTERACTION
# ==============================================================================

func set_shop_open(opened: bool) -> void:
	if GameState.game_phase != "playing":
		return
	shop_open = opened
	GameState.set_shelter(opened)
	_shop_wrap.visible = opened
	_crosshair.visible = not opened
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if opened else Input.MOUSE_MODE_CAPTURED
	shop_toggled.emit(opened)
	if opened:
		var q_idx := randi() % GameState.DROSSELMEYER_QUOTES.size()
		_shop_quote_lbl.text = "«%s»" % GameState.DROSSELMEYER_QUOTES[q_idx]
		if GameState.blizzard_active and GameState.warmth < 60.0:
			_active_tab = "drinks"
			_selected_id = "cocoa"
		_rebuild_shop_list()


func _rebuild_shop_list() -> void:
	for tab_id in _tab_buttons:
		var b: Button = _tab_buttons[tab_id]
		var active: bool = tab_id == _active_tab
		_style_btn(b, Color(0.45, 0.19, 0.13) if active else COL_BG_ROW, COL_GOLD_HI if active else COL_GOLD_LINE, COL_GOLD_HI if active else COL_CREAM, 13)

	for child in _list_box.get_children():
		child.queue_free()

	if _active_tab == "tools":
		for tid in GameState.TOOL_ORDER:
			var cfg := GameState.get_tool_cfg(tid)
			var owned: bool = tid in GameState.owned_tools
			var equipped: bool = (tid == GameState.current_tool) and not GameState.cannon_equipped
			var p_txt := GameState.tr_key("equipped") if equipped else (GameState.tr_key("equip") if owned else str(int(cfg["cost"])))
			_add_shop_row(tid, _tex(str(cfg["icon"])), GameState.tr_key(str(cfg["key"])), GameState.tr_key(str(cfg["desc_key"])), p_txt, not owned)
		# Add Clockwork Snowball Cannon Gun right in Tools tab!
		var c_txt := GameState.tr_key("equipped") if GameState.cannon_equipped else (GameState.tr_key("equip") if GameState.cannon_owned else str(GameState.CANNON_COST))
		_add_shop_row("cannon", _tex("icon_cannon"), GameState.tr_key("cannon_name"), GameState.tr_key("cannon_desc"), c_txt, not GameState.cannon_owned)
	elif _active_tab == "drinks":
		for did in ["cocoa", "tea", "ginger"]:
			var sp: Dictionary = GameState.DRINKS[did]
			_add_shop_row(did, _tex("icon_cocoa"), GameState.tr_key(str(sp["key"])), GameState.tr_key(str(sp["desc_key"])), str(int(sp["cost"])), true)
	elif _active_tab == "outfits":
		for oid in ["scarf", "ushanka", "santa_coat", "frost_king"]:
			var sp: Dictionary = GameState.OUTFITS[oid]
			var owned: bool = oid in GameState.owned_outfits
			var active: bool = oid == GameState.current_outfit
			var p_txt := GameState.tr_key("equipped") if active else (GameState.tr_key("equip") if owned else str(int(sp["cost"])))
			_add_shop_row(oid, _tex("icon_nut"), GameState.tr_key(str(sp["key"])), GameState.tr_key(str(sp["desc_key"])), p_txt, not owned)
		for cid in ["amber", "emerald", "aurora", "ruby"]:
			var sp: Dictionary = GameState.COSMETICS[cid]
			var owned: bool = cid in GameState.owned_cosmetics
			var active: bool = cid == GameState.current_cosmetic
			var p_txt := GameState.tr_key("equipped") if active else (GameState.tr_key("equip") if owned else str(int(sp["cost"])))
			_add_shop_row("cos_" + cid, _tex("icon_nut"), GameState.tr_key(str(sp["key"])), "Цвет фонарей площади", p_txt, not owned)
	else:
		for uid in ["speed", "radius", "value", "spring", "snowman"]:
			var sp: Dictionary = GameState.UPGRADES[uid]
			var lvl: int = int(GameState.upgrade_levels.get(uid, 0))
			var max_l: int = int(sp["max_lvl"])
			var cost := GameState.get_upgrade_cost(uid)
			var p_txt := GameState.tr_key("maxed") if lvl >= max_l else str(cost)
			_add_shop_row(uid, _tex("icon_nut"), "%s (%d/%d)" % [GameState.tr_key(str(sp["key"])), lvl, max_l], GameState.tr_key(str(sp["desc_key"])), p_txt, lvl < max_l)

	_update_detail_panel()


func _add_shop_row(id_val: Variant, icon_tex: Texture2D, title: String, subtitle: String, price_str: String, show_nut: bool) -> void:
	var is_sel: bool = _selected_id == id_val
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _make_box_style(COL_BG_SEL if is_sel else COL_BG_ROW, COL_GOLD_HI if is_sel else Color(0.45, 0.33, 0.20, 0.8), 2 if is_sel else 1, 8, 10, 6))
	_list_box.add_child(card)

	var btn := Button.new()
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0, 56)
	btn.pressed.connect(func():
		if _selected_id == id_val:
			_on_detail_action_pressed()
		else:
			_selected_id = id_val
			_rebuild_shop_list()
	)
	card.add_child(btn)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 10)
	btn.add_child(row)

	var ic := TextureRect.new()
	ic.texture = icon_tex
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.custom_minimum_size = Vector2(46, 46)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(ic)

	var txt_v := VBoxContainer.new()
	txt_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	txt_v.alignment = BoxContainer.ALIGNMENT_CENTER
	txt_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(txt_v)

	var t_lbl := Label.new()
	t_lbl.text = title
	t_lbl.add_theme_font_size_override("font_size", 15)
	t_lbl.add_theme_color_override("font_color", COL_GOLD_HI if is_sel else COL_CREAM)
	t_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	txt_v.add_child(t_lbl)

	if subtitle != "":
		var s_lbl := Label.new()
		s_lbl.text = subtitle
		s_lbl.clip_text = true
		s_lbl.add_theme_font_size_override("font_size", 11)
		s_lbl.add_theme_color_override("font_color", COL_MUTED)
		s_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		txt_v.add_child(s_lbl)

	var price_row := HBoxContainer.new()
	price_row.alignment = BoxContainer.ALIGNMENT_END
	price_row.add_theme_constant_override("separation", 5)
	price_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(price_row)

	if show_nut:
		var nic := TextureRect.new()
		nic.texture = _tex("icon_nut")
		nic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		nic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		nic.custom_minimum_size = Vector2(19, 19)
		nic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		price_row.add_child(nic)

	var p_lbl := Label.new()
	p_lbl.text = price_str
	p_lbl.add_theme_font_size_override("font_size", 14)
	p_lbl.add_theme_color_override("font_color", COL_GOLD_HI if show_nut else Color(0.60, 0.92, 0.68))
	p_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	price_row.add_child(p_lbl)


func _update_detail_panel() -> void:
	for c in _detail_stats.get_children():
		c.queue_free()

	if _active_tab == "tools":
		if str(_selected_id) == "cannon":
			_detail_icon.texture = _tex("icon_cannon")
			_detail_title.text = GameState.tr_key("cannon_name")
			_detail_desc.text = GameState.tr_key("cannon_desc")
			_add_stat_row("Скорострельность", "5 снежков / сек")
			_add_stat_row("Переключение", "Клавиша [Q]")
			_add_stat_row(GameState.tr_key("stat_wnd"), GameState.tr_key("stat_low"))
			if GameState.cannon_equipped:
				_detail_action_btn.text = GameState.tr_key("equipped")
				_detail_action_btn.disabled = true
			elif GameState.cannon_owned:
				_detail_action_btn.text = GameState.tr_key("equip")
				_detail_action_btn.disabled = false
			else:
				_detail_action_btn.text = "%s · %d" % [GameState.tr_key("buy"), GameState.CANNON_COST]
				_detail_action_btn.disabled = false
		else:
			var tid: int = int(_selected_id) if _selected_id is int else GameState.ToolId.SHOVEL
			var cfg := GameState.get_tool_cfg(tid)
			_detail_icon.texture = _tex(str(cfg["icon"]))
			_detail_title.text = GameState.tr_key(str(cfg["key"]))
			_detail_desc.text = GameState.tr_key(str(cfg["desc_key"]))
			_add_stat_row(GameState.tr_key("stat_vol"), str(int(cfg["power_stat"])))
			_add_stat_row(GameState.tr_key("stat_spd"), GameState.tr_key(str(cfg["speed_key"])))
			_add_stat_row(GameState.tr_key("stat_wnd"), GameState.tr_key(str(cfg["windup_key"])))
			_add_stat_row(GameState.tr_key("stat_layer"), GameState.tr_key("layer_%d" % int(cfg["tier"])))
			if tid == GameState.current_tool and not GameState.cannon_equipped:
				_detail_action_btn.text = GameState.tr_key("equipped")
				_detail_action_btn.disabled = true
			elif tid in GameState.owned_tools:
				_detail_action_btn.text = GameState.tr_key("equip")
				_detail_action_btn.disabled = false
			else:
				_detail_action_btn.text = "%s · %d" % [GameState.tr_key("buy"), int(cfg["cost"])]
				_detail_action_btn.disabled = false
	elif _active_tab == "drinks":
		var did: String = str(_selected_id)
		if not GameState.DRINKS.has(did): did = "cocoa"
		var sp: Dictionary = GameState.DRINKS[did]
		_detail_icon.texture = _tex("icon_cocoa")
		_detail_title.text = GameState.tr_key(str(sp["key"]))
		_detail_desc.text = GameState.tr_key(str(sp["desc_key"]))
		_add_stat_row("Согрев", "+100% Тепла")
		_add_stat_row("Длительность", "%d сек" % int(sp["dur"]))
		_detail_action_btn.text = "%s · %d" % [GameState.tr_key("drink_btn"), int(sp["cost"])]
		_detail_action_btn.disabled = false
	elif _active_tab == "outfits":
		var sel_s := str(_selected_id)
		if sel_s.begins_with("cos_"):
			var cid := sel_s.substr(4)
			var sp: Dictionary = GameState.COSMETICS.get(cid, GameState.COSMETICS["amber"])
			_detail_icon.texture = _tex("icon_nut")
			_detail_title.text = GameState.tr_key(str(sp["key"]))
			_detail_desc.text = "Меняет оттенок фонарей всей площади."
			if cid == GameState.current_cosmetic:
				_detail_action_btn.text = GameState.tr_key("equipped")
				_detail_action_btn.disabled = true
			elif cid in GameState.owned_cosmetics:
				_detail_action_btn.text = GameState.tr_key("equip")
				_detail_action_btn.disabled = false
			else:
				_detail_action_btn.text = "%s · %d" % [GameState.tr_key("buy"), int(sp["cost"])]
				_detail_action_btn.disabled = false
		else:
			if not GameState.OUTFITS.has(sel_s): sel_s = "ushanka"
			var sp: Dictionary = GameState.OUTFITS[sel_s]
			_detail_icon.texture = _tex("icon_nut")
			_detail_title.text = GameState.tr_key(str(sp["key"]))
			_detail_desc.text = GameState.tr_key(str(sp["desc_key"]))
			_add_stat_row("Защита от холода", "-%d%%" % int(round((1.0 - float(sp["cold_mult"])) * 100.0)))
			_add_stat_row("Защита от ветра", "-%d%%" % int(round((1.0 - float(sp["wind_mult"])) * 100.0)))
			if sel_s == GameState.current_outfit:
				_detail_action_btn.text = GameState.tr_key("equipped")
				_detail_action_btn.disabled = true
			elif sel_s in GameState.owned_outfits:
				_detail_action_btn.text = GameState.tr_key("equip")
				_detail_action_btn.disabled = false
			else:
				_detail_action_btn.text = "%s · %d" % [GameState.tr_key("buy"), int(sp["cost"])]
				_detail_action_btn.disabled = false
	else:
		var uid: String = str(_selected_id)
		if not GameState.UPGRADES.has(uid): uid = "speed"
		var sp: Dictionary = GameState.UPGRADES[uid]
		var lvl: int = int(GameState.upgrade_levels.get(uid, 0))
		var max_l: int = int(sp["max_lvl"])
		_detail_icon.texture = _tex("icon_nut")
		_detail_title.text = GameState.tr_key(str(sp["key"]))
		_detail_desc.text = GameState.tr_key(str(sp["desc_key"]))
		_add_stat_row("Уровень", "%d / %d" % [lvl, max_l])
		if lvl >= max_l:
			_detail_action_btn.text = GameState.tr_key("maxed")
			_detail_action_btn.disabled = true
		else:
			_detail_action_btn.text = "%s · %d" % [GameState.tr_key("buy"), GameState.get_upgrade_cost(uid)]
			_detail_action_btn.disabled = false


func _add_stat_row(k: String, v: String) -> void:
	var r := HBoxContainer.new()
	_detail_stats.add_child(r)
	var kl := Label.new()
	kl.text = k
	kl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kl.add_theme_font_size_override("font_size", 12)
	kl.add_theme_color_override("font_color", COL_MUTED)
	r.add_child(kl)
	var vl := Label.new()
	vl.text = v
	vl.add_theme_font_size_override("font_size", 13)
	vl.add_theme_color_override("font_color", COL_CREAM)
	r.add_child(vl)


func _on_detail_action_pressed() -> void:
	var ok := false
	var is_steam := false
	if _active_tab == "tools":
		if str(_selected_id) == "cannon":
			ok = GameState.buy_or_toggle_cannon()
		else:
			var tid := int(_selected_id)
			if GameState.cannon_equipped:
				GameState.cannon_equipped = false
				GameState.cannon_toggled.emit(false)
			ok = GameState.buy_or_equip_tool(tid)
			is_steam = tid == GameState.ToolId.BULLDOZER
	elif _active_tab == "drinks":
		ok = GameState.buy_drink(str(_selected_id))
		if ok:
			drink_bought.emit()
			_rebuild_shop_list()
			return
	elif _active_tab == "outfits":
		var sel_s := str(_selected_id)
		if sel_s.begins_with("cos_"):
			ok = GameState.buy_or_equip_cosmetic(sel_s.substr(4))
		else:
			ok = GameState.buy_or_equip_outfit(sel_s)
	else:
		ok = GameState.buy_upgrade(str(_selected_id))
	if ok:
		purchase_succeeded.emit(is_steam)
		_rebuild_shop_list()


# ==============================================================================
# LIVE UPDATE & EMOTE CHAT
# ==============================================================================

func _process(_delta: float) -> void:
	if _hud_root.visible:
		var unlocked := GameState.game_phase == "playing" and not shop_open and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED
		_capture_lbl.visible = unlocked
		_prompt_lbl.visible = near_shop and not shop_open and not _victory_wrap.visible

		var wpct := int(round((GameState.windup / maxf(1.0, GameState.windup_max)) * 100.0))
		_windup_label.text = "%s: %d%%" % [GameState.tr_key("windup"), wpct]
		_windup_bar.max_value = GameState.windup_max
		_windup_bar.value = GameState.windup

		var tpct := int(round(GameState.warmth))
		_warmth_label.text = "%s: %d%%" % [GameState.tr_key("warmth"), tpct]
		_warmth_bar.value = GameState.warmth
		_warmth_label.add_theme_color_override("font_color", Color(0.55, 0.90, 1.0) if tpct < 40 else Color(1.0, 0.72, 0.36))

		var buffs: PackedStringArray = []
		if GameState.cocoa_timer > 0.1: buffs.append("КАКАО %dс" % int(ceil(GameState.cocoa_timer)))
		if GameState.tea_timer > 0.1: buffs.append("ШАЙ %dс" % int(ceil(GameState.tea_timer)))
		if GameState.ginger_timer > 0.1: buffs.append("ПРЯНИК %dс" % int(ceil(GameState.ginger_timer)))
		_buff_label.visible = buffs.size() > 0
		if _buff_label.visible:
			_buff_label.text = " · ".join(buffs)

		_frozen_panel.visible = GameState.is_frozen
		if GameState.is_frozen:
			_frozen_label.text = "ТЫ ЗАМЁРЗ В ЛЁД! Жми [1] звать помощь или держи [R] чтобы отогреться!"

		if GameState.blizzard_active:
			var b_names := ["МЕТЕЛЬ", "ХОЛОДНЫЙ ПОРЫВ", "СНЕЖНЫЙ ШКВАЛ", "ПОЛУНОЧНЫЙ БУРАН"]
			var bn: String = b_names[clampi(GameState.blizzard_intensity, 0, 3)]
			var shelter_tag := " (ТЫ В ТЕПЛЕ!)" if GameState.inside_shelter else " · [E/Tab В ДОМ!]"
			_quest_label.text = "%s x%.1f · %dс%s" % [bn, GameState.get_blizzard_mult(), int(ceil(GameState.blizzard_timer)), shelter_tag]


func _on_emote_chat(_pid: String, sender_name: String, text: String) -> void:
	if not _hud_root.visible:
		return
	if _chat_box.get_child_count() >= 4:
		_chat_box.get_child(0).queue_free()
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_theme_stylebox_override("panel", _make_box_style(Color(0.11, 0.07, 0.05, 0.88), COL_GOLD_HI, 1, 8, 10, 5))
	var lbl := Label.new()
	lbl.text = "%s: «%s»" % [sender_name, text]
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", COL_CREAM)
	card.add_child(lbl)
	_chat_box.add_child(card)
	var tw := create_tween()
	tw.tween_interval(4.2)
	tw.tween_property(card, "modulate:a", 0.0, 0.6)
	tw.tween_callback(card.queue_free)


func _refresh_texts() -> void:
	_title_head.text = GameState.tr_key("title")
	_title_sub.text = GameState.tr_key("subtitle")
	_nick_lbl.text = GameState.tr_key("nick_label")
	_room_lbl.text = GameState.tr_key("room_label")
	_btn_solo.text = GameState.tr_key("play_solo")
	_btn_coop.text = GameState.tr_key("play_coop") + " (SIGMA)"
	_shop_title_lbl.text = GameState.tr_key("shop_title")
	_back_btn.text = GameState.tr_key("back")
	_hint_lbl.text = GameState.tr_key("hint_controls")
	_prompt_lbl.text = "[E] Зайти в тёплую " + GameState.tr_key("shop_title")
	_victory_title.text = GameState.tr_key("victory_title")
	_victory_sub.text = GameState.tr_key("victory_sub")
	_btn_continue.text = GameState.tr_key("continue_play")
	(_tab_buttons["tools"] as Button).text = GameState.tr_key("tab_tools")
	(_tab_buttons["drinks"] as Button).text = GameState.tr_key("tab_drinks")
	(_tab_buttons["outfits"] as Button).text = GameState.tr_key("tab_outfits")
	(_tab_buttons["upgrades"] as Button).text = GameState.tr_key("tab_upgrades")


func _refresh() -> void:
	var pct := int(round(GameState.cleared_ratio * 100.0))
	var coop_tag := " · Co-op %d" % Net.get_player_count() if Net.is_coop else ""
	_nuts_label.text = str(GameState.nuts)
	_shop_nuts_lbl.text = str(GameState.nuts)
	_plaza_label.text = "%s %d · %s: %d%% · %s: %d/%d%s" % [
		GameState.tr_key("night"), GameState.night_number,
		GameState.tr_key("cleared"), pct,
		GameState.tr_key("gifts"), GameState.gifts_found, GameState.gifts_total,
		coop_tag
	]
	_plaza_bar.value = float(pct)

	if not GameState.blizzard_active:
		_quest_label.text = GameState.get_quest_text()
		_quest_panel.add_theme_stylebox_override("panel", _make_box_style(Color(0.11, 0.07, 0.05, 0.86), COL_GOLD_LINE, 1, 10, 16, 6))
	else:
		_quest_panel.add_theme_stylebox_override("panel", _make_box_style(Color(0.32, 0.21, 0.06, 0.94), COL_GOLD_HI, 2, 10, 16, 6))

	var cm := GameState.get_combo_mult()
	_combo_label.visible = GameState.combo_count >= 3
	if _combo_label.visible:
		_combo_label.text = "КОМБО x%.1f" % cm

	_king_panel.visible = GameState.king_active
	if GameState.king_active:
		_king_label.text = "КОРОЛЬ МЫШЕЙ · Короны: %d/%d · Бей Комом [ПКМ] / Снежкомётом [Q]!" % [GameState.king_crowns, GameState.king_max_crowns]

	if GameState.cannon_equipped:
		_tool_icon_rect.texture = _tex("icon_cannon")
		_tool_name_lbl.text = GameState.tr_key("cannon_name")
	else:
		var cfg := GameState.get_tool_cfg()
		_tool_icon_rect.texture = _tex(str(cfg["icon"]))
		_tool_name_lbl.text = "%s (%s)" % [GameState.tr_key(str(cfg["key"])), GameState.tr_key("layer_%d" % int(cfg["tier"]))]

	_btn_next_night.text = GameState.tr_key("next_night") % [GameState.night_number + 1, 1.0 + float(GameState.night_number) * 0.8]

	if shop_open:
		_rebuild_shop_list()


func _spawn_nut_pop(amount: int) -> void:
	if not _hud_root.visible or shop_open:
		return
	var lbl := Label.new()
	lbl.text = "+%d" % amount
	lbl.add_theme_font_size_override("font_size", 17 if amount < 20 else 24)
	lbl.add_theme_color_override("font_color", COL_GOLD_HI)
	lbl.add_theme_color_override("font_shadow_color", Color(0.08, 0.04, 0.02, 0.9))
	lbl.add_theme_constant_override("shadow_offset_x", 2)
	lbl.add_theme_constant_override("shadow_offset_y", 2)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vp := get_viewport().get_visible_rect().size
	lbl.position = vp * 0.5 + Vector2(randf_range(16.0, 58.0), randf_range(-24.0, 14.0))
	_pop_layer.add_child(lbl)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "position:y", lbl.position.y - 46.0, 0.72).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.72).set_delay(0.18)
	tw.chain().tween_callback(lbl.queue_free)


func _push_toast(text: String, color: Color) -> void:
	if _toast_box.get_child_count() >= 4:
		_toast_box.get_child(0).queue_free()
	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", 15)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	lbl.add_theme_constant_override("shadow_offset_x", 2)
	lbl.add_theme_constant_override("shadow_offset_y", 2)
	_toast_box.add_child(lbl)
	var tw := create_tween()
	tw.tween_interval(2.8)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.5)
	tw.tween_callback(lbl.queue_free)


func _on_victory_reached() -> void:
	shop_open = false
	GameState.set_shelter(false)
	_shop_wrap.visible = false
	_crosshair.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_victory_wrap.visible = true
