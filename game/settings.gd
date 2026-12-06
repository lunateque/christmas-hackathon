class_name GameSettings
extends RefCounted
## Player settings kept between launches (user://settings.cfg; in a browser that is the page's storage).

const PATH := "user://settings.cfg"
const SOUND_BUSES := ["SFX", "Ambience", "UI"]
const DEFAULTS := {"music": 0.8, "sound": 0.9, "fullscreen": false, "name": "", "language": "", "camera_shake": true, "quality": "high"}
const LANGUAGES := ["en", "ru", "kk"]
const LANGUAGE_NAMES := {"en": "English", "ru": "Русский", "kk": "Қазақша"}
const QUALITIES := ["high", "low"]
const QUALITY_NAMES := {"high": "High", "low": "Low"}

static var values := {}
static var _translations_loaded := false


static func load_and_apply() -> void:
	values = DEFAULTS.duplicate()
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		for k in DEFAULTS:
			values[k] = cfg.get_value("settings", k, DEFAULTS[k])
	apply()


static func get_value(key: String):
	if values.is_empty():
		load_and_apply()
	return values.get(key, DEFAULTS.get(key))


static func set_value(key: String, v) -> void:
	if values.is_empty():
		load_and_apply()
	values[key] = v
	apply()
	var cfg := ConfigFile.new()
	for k in values:
		cfg.set_value("settings", k, values[k])
	var err := cfg.save(PATH)
	if err != OK:
		push_warning("GameSettings: could not save %s (error %d)" % [PATH, err])


static func apply() -> void:
	_load_translations()
	TranslationServer.set_locale(language())
	_set_bus("Music", float(values["music"]))
	for b in SOUND_BUSES:
		_set_bus(b, float(values["sound"]))
	if not OS.has_feature("web") and DisplayServer.get_name() != "headless":
		var want := DisplayServer.WINDOW_MODE_FULLSCREEN if values["fullscreen"] else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != want and (values["fullscreen"] or DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN):
			DisplayServer.window_set_mode(want)


## Linear 0..1 on top of the bus's own level from default_bus_layout.tres.
static var _bus_base := {}


static func _set_bus(bus_name: String, linear: float) -> void:
	var i := AudioServer.get_bus_index(bus_name)
	if i < 0:
		return
	if not _bus_base.has(bus_name):
		_bus_base[bus_name] = AudioServer.get_bus_volume_db(i)
	AudioServer.set_bus_mute(i, linear <= 0.001)
	AudioServer.set_bus_volume_db(i, _bus_base[bus_name] + linear_to_db(maxf(linear, 0.001)))


static func quality() -> String:
	var q := str(get_value("quality"))
	return q if q in QUALITIES else "high"


static func quality_name() -> String:
	return QUALITY_NAMES[quality()]


## Tests compare English text, so headless runs stay in English.
static func language() -> String:
	if DisplayServer.get_name() == "headless":
		return "en"
	var lang := str(values.get("language", ""))
	if lang in LANGUAGES:
		return lang
	var os_lang := OS.get_locale_language()
	return os_lang if os_lang in LANGUAGES else "en"


## Not in project settings: the .translation files appear only after the CSV import,
## and a fresh clone would log load errors on its first import.
static func _load_translations() -> void:
	if _translations_loaded:
		return
	_translations_loaded = true
	for lang in LANGUAGES:
		var path := "res://assets/i18n/strings.%s.translation" % lang
		if ResourceLoader.exists(path):
			TranslationServer.add_translation(load(path))
