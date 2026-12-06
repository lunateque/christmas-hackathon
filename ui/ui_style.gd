class_name UiStyle
extends RefCounted
## Shared look for the HUD and the shop: palette, fonts, pixel-art frames, key caps, safe icon loading.
## The whole UI is drawn into a half-resolution SubViewport (pixel_root) and upscaled with nearest filtering, so text,
## frames and icons share one chunky pixel grid with the 3D world (which renders at ~640x360).
## Layout stays in the usual 1280x720 canvas units: 2 units = 1 UI pixel. Keep sizes and positions even.

const TEX_DIR := "res://ui/textures/"
const FONT_DIR := "res://ui/fonts/"
const PIXEL := 2   # canvas units per UI pixel

const C_TEXT := Color("f3e7d3")      # warm cream, main text
const C_DIM := Color("c9b597")       # secondary text
const C_FAINT := Color(0.95, 0.88, 0.78, 0.35)
const C_BRASS := Color("dca93a")
const C_BRASS_HI := Color("f0c85a")
const C_BRASS_LO := Color("96691c")
const C_RED := Color("e0645a")       # "not enough" price, readable on dark plum
const C_INK := Color("17131c")
const C_KEY_TEXT := Color("3b2418")
const C_SHADOW := Color(0.05, 0.03, 0.06, 0.9)

static var _tex_cache := {}
static var _font_cache := {}
static var _settings_cache := {}


# ------------------------------------------------------------------ pixel render target
## Builds CanvasLayer > SubViewportContainer (shrink 2, nearest) > SubViewport > Root and returns Root.
## Root is laid out in normal canvas units; the SubViewport renders it at half resolution.
static func pixel_root(layer: CanvasLayer, mouse: Control.MouseFilter) -> Control:
	var box := SubViewportContainer.new()
	box.name = "PixelView"
	box.stretch = true
	box.stretch_shrink = PIXEL
	box.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	box.mouse_filter = mouse
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(box)
	var vp := SubViewport.new()
	vp.name = "Viewport"
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.size_2d_override_stretch = true
	vp.snap_2d_transforms_to_pixel = true
	vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	box.add_child(vp)
	var sync := func():
		var sz := Vector2i(box.size.round())
		if sz.x > 0 and sz.y > 0:
			vp.size_2d_override = sz
	box.resized.connect(sync)
	sync.call()     # a layer already in the tree has its size now: resized came before the connect
	var root := Control.new()
	root.name = "Root"
	root.mouse_filter = mouse
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vp.add_child(root)
	return root


# ------------------------------------------------------------------ fonts
## Display serif (Young Serif): titles, item names, numbers. `weight` is kept for API compatibility.
static func display(_weight: int = 400) -> Font:
	return _font("YoungSerif-Regular.ttf")


## Text serif: "medium" = PT Serif Caption (built for small sizes), "bold"/"extrabold"/"sc" = PT Serif Bold.
static func text(kind: String = "medium") -> Font:
	if kind != "medium":
		return _font("PTSerif-Bold.ttf")
	if _font_cache.has("body"):
		return _font_cache["body"]
	# body text: PT Serif Caption is drawn wide for print; at 9-10 UI pixels whole-pixel rounding opens gaps
	# ("shove l"). Half-pixel glyph positions even out the rhythm. (Tracking -1 was tried: "cl" merged into "d".)
	var base := _font("PTSerifCaption-Regular.ttf")
	if base is FontFile:
		(base as FontFile).subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_ONE_HALF
	var v := FontVariation.new()
	v.base_font = base
	v.spacing_glyph = 0
	_font_cache["body"] = v
	return v


static func _font(file: String) -> Font:
	if _font_cache.has(file):
		return _font_cache[file]
	var path := FONT_DIR + file
	var f: FontFile = null
	if ResourceLoader.exists(path):
		var r = load(path)
		if r is FontFile:
			f = r
	if f == null:
		f = FontFile.new()   # not imported yet: read the TTF directly
		if f.load_dynamic_font(path) != OK:
			return ThemeDB.fallback_font
	# hard pixel look: light hinting (keeps even letter spacing), whole-pixel glyph positions, grey antialiasing
	f.hinting = TextServer.HINTING_LIGHT
	f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	f.generate_mipmaps = false
	if file == "YoungSerif-Regular.ttf":
		f.fallbacks = [_font("PTSerif-Bold.ttf")]   # Young Serif has no Cyrillic
	_font_cache[file] = f
	return f


## LabelSettings: 1-pixel dark outline plus a hard 1-pixel drop shadow, like the concept titles.
static func settings(font: Font, size: int, color: Color = C_TEXT, shadow: bool = true) -> LabelSettings:
	var key := "%s|%d|%s|%s" % [font.get_instance_id(), size, color.to_html(), shadow]
	if _settings_cache.has(key):
		return _settings_cache[key]
	var s := LabelSettings.new()
	s.font = font
	s.font_size = size
	s.font_color = color
	if shadow:
		s.outline_size = PIXEL
		s.outline_color = C_SHADOW
		s.shadow_color = C_SHADOW
		s.shadow_size = 1
		s.shadow_offset = Vector2(0, PIXEL)
	else:
		s.shadow_color = Color(0, 0, 0, 0)
	_settings_cache[key] = s
	return s


static func label(txt: String, font: Font, size: int, color: Color = C_TEXT, shadow: bool = true) -> Label:
	var l := Label.new()
	l.text = txt
	l.label_settings = settings(font, size, color, shadow)
	l.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


static func set_label_color(l: Label, color: Color) -> void:
	var s: LabelSettings = l.label_settings
	if s and s.font_color != color:
		l.label_settings = settings(s.font, s.font_size, color, s.shadow_color.a > 0.0)


# ------------------------------------------------------------------ textures
static func tex(tex_name: String) -> Texture2D:
	return load_texture(TEX_DIR + tex_name + ".png")


## Loads a texture without ever failing: imported resource, else the raw PNG from disk, else null.
static func load_texture(path: String) -> Texture2D:
	if path == "":
		return null
	if _tex_cache.has(path):
		return _tex_cache[path]
	var t: Texture2D = null
	if ResourceLoader.exists(path):
		var r = ResourceLoader.load(path)
		if r is Texture2D:
			t = r
	if t == null and FileAccess.file_exists(path):
		var img := Image.load_from_file(path)
		if img and not img.is_empty():
			t = ImageTexture.create_from_image(img)
	_tex_cache[path] = t
	return t


## Item icon: the render of the 3D model, else a neutral code-drawn placeholder (never crashes).
static func item_icon(path: String, item_id: String = "", fallback: String = "placeholder") -> Texture2D:
	var t := load_texture(path)
	if t:
		return t
	var id := item_id if item_id != "" else path.get_file().get_basename()
	if id == "acorn":
		return tex("acorn")
	return tex(fallback)


static func acorn_icon() -> Texture2D:
	var t := load_texture("res://assets/ui/icons/acorn.png")
	return pixel_icon(t, 28) if t else tex("acorn")


## Fits any icon onto the UI pixel grid for a box of `units` canvas units: big renders (128 px) are
## downsampled smoothly to units/2 pixels, then doubled with nearest, so 1 texel = 1 unit = half a UI pixel.
## Small pixel-art textures (our own, already 2x) are returned unchanged and scale by whole steps.
static func pixel_icon(t: Texture2D, units: int) -> Texture2D:
	if t == null:
		return null
	var target := maxi(4, units / PIXEL)
	if t.get_width() <= units and t.get_height() <= units:
		return t
	var key := "%d@%d" % [t.get_instance_id(), target]
	if _tex_cache.has(key):
		return _tex_cache[key]
	var img := t.get_image()
	if img == null:
		return t
	img = img.duplicate()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var f := float(target) / maxf(img.get_width(), img.get_height())
	var w := maxi(1, roundi(img.get_width() * f))
	var h := maxi(1, roundi(img.get_height() * f))
	img.resize(w, h, Image.INTERPOLATE_LANCZOS)
	# hard alpha edge like the rest of the pixel art
	for y in h:
		for x in w:
			var c := img.get_pixel(x, y)
			c.a = 1.0 if c.a >= 0.5 else 0.0
			img.set_pixel(x, y, c)
	img.resize(w * PIXEL, h * PIXEL, Image.INTERPOLATE_NEAREST)
	var out := ImageTexture.create_from_image(img)
	_tex_cache[key] = out
	return out


## Nine-patch style box from a pixel-art frame. Margins in texels; content margins in canvas units.
static func box(tex_name: String, margin: int, content: Vector4 = Vector4(-1, -1, -1, -1), tile := true) -> StyleBoxTexture:
	var s := StyleBoxTexture.new()
	s.texture = tex(tex_name)
	s.texture_margin_left = margin
	s.texture_margin_right = margin
	s.texture_margin_top = margin
	s.texture_margin_bottom = margin
	if tile:
		s.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
		s.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	if content.x >= 0:
		s.content_margin_left = content.x
		s.content_margin_top = content.y
		s.content_margin_right = content.z
		s.content_margin_bottom = content.w
	return s


static func tex_rect(t: Texture2D, size: Vector2) -> TextureRect:
	var r := TextureRect.new()
	r.texture = t
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = size
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


# ------------------------------------------------------------------ key caps
const _KEY_ALIASES := {"ESCAPE": "ESC", "RETURN": "ENTER", "SPACEBAR": "SPACE", "LEFT MOUSE": "LMB",
	"RIGHT MOUSE": "RMB", "MOUSE1": "LMB", "MOUSE2": "RMB", "MOUSE3": "MMB", "ARROW_UP": "UP",
	"ARROW_DOWN": "DOWN", "ARROW_LEFT": "LEFT", "ARROW_RIGHT": "RIGHT", "CONTROL": "CTRL"}


## One key glyph: "E", "ESC", "SPACE", "LMB", "RMB", "MMB", "UP"/"DOWN"/"LEFT"/"RIGHT"...
## Drawn at a fixed pixel size (30 units tall) so the pixels stay whole; `height` is kept for API compatibility.
static func key_cap(key_name: String, _height: float = 30.0) -> Control:
	var k := key_name.strip_edges().to_upper()
	k = _KEY_ALIASES.get(k, k)
	if k in ["LMB", "RMB", "MMB", "MOUSE"]:
		var file: String = {"LMB": "mouse_l", "RMB": "mouse_r", "MMB": "mouse_m", "MOUSE": "mouse"}[k]
		return tex_rect(tex(file), Vector2(26, 34))
	var cap := NinePatchRect.new()
	cap.texture = tex("keycap")
	cap.patch_margin_left = 10
	cap.patch_margin_right = 10
	cap.patch_margin_top = 10
	cap.patch_margin_bottom = 14
	cap.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if k in ["UP", "DOWN", "LEFT", "RIGHT"]:
		cap.custom_minimum_size = Vector2(28, 30)
		var a := tex_rect(tex("key_arrow"), Vector2(14, 12))
		a.size = Vector2(14, 12)
		a.position = Vector2(8, 6)
		a.pivot_offset = Vector2(7, 6)
		a.rotation_degrees = {"UP": 0.0, "DOWN": 180.0, "LEFT": -90.0, "RIGHT": 90.0}[k]
		cap.add_child(a)
		return cap
	if k == "":
		k = "?"
	var font := text("bold")
	var fsize := 18 if k.length() == 1 else 14
	var tw := font.get_string_size(k, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
	var w := maxf(28.0, ceilf((tw + 16.0) / PIXEL) * PIXEL)
	cap.custom_minimum_size = Vector2(w, 30)
	var l := label(k, font, fsize, C_KEY_TEXT, false)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.offset_bottom = -8
	l.offset_top = 0
	cap.add_child(l)
	return cap


## Several keys for one action: caps joined by a thin slash.
static func key_group(keys: Array, height: float = 30.0) -> HBoxContainer:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 4)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	var first := true
	for k in keys:
		if not first:
			hb.add_child(label("/", text("medium"), 18, C_DIM))
		first = false
		var cap := key_cap(str(k), height)
		cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hb.add_child(cap)
	return hb


# ------------------------------------------------------------------ misc
## 1234567 -> "1,234,567"
static func fmt_int(n: int) -> String:
	var neg := n < 0
	var s := str(absi(n)) if n != -9223372036854775807 - 1 else "9223372036854775808"
	var sep := "\u00a0" if _space_separated() else ","
	var out := ""
	var c := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		c += 1
		if c % 3 == 0 and i > 0:
			out = sep + out
	return ("-" if neg else "") + out


static func fmt_decimal(v: float) -> String:
	var s := "%.1f" % v
	return s.replace(".", ",") if _space_separated() else s


## Russian and Kazakh write "1 234" and "0,5".
static func _space_separated() -> bool:
	return TranslationServer.get_locale().left(2) in ["ru", "kk"]


static func fmt_num(v: float) -> String:
	if is_equal_approx(v, roundf(v)) and absf(v) < 1e15:
		return fmt_int(int(roundf(v)))
	return fmt_decimal(v)


static func ignore_mouse(n: Node) -> void:
	if n is Control:
		(n as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in n.get_children():
		ignore_mouse(c)


## Soft darkening behind HUD corners (radial), so text stays readable on bright snow.
static func corner_shade(alpha: float) -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(0.04, 0.03, 0.06, alpha))
	g.set_color(1, Color(0.04, 0.03, 0.06, 0.0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 128
	t.height = 64
	return t
