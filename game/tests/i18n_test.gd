extends SceneTree
## Every row of strings.csv resolves in RU and KK with the same %-placeholders.
##   godot --headless -s res://game/tests/i18n_test.gd

var fails := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		print("  FAIL " + what)
		fails += 1


func _initialize() -> void:
	GameSettings.load_and_apply()
	var re := RegEx.create_from_string("%[-0-9.]*[dsf%]")
	var f := FileAccess.open("res://assets/i18n/strings.csv", FileAccess.READ)
	f.get_csv_line()
	var rows := 0
	while not f.eof_reached():
		var row := f.get_csv_line()
		if row.size() < 4:
			continue
		rows += 1
		var want := re.search_all(row[0]).map(func(m): return m.get_string())
		for i in [2, 3]:
			var lang := "ru" if i == 2 else "kk"
			TranslationServer.set_locale(lang)
			var t := TranslationServer.translate(row[0])
			check(t == row[i] and t != "", "%s translation of '%s'" % [lang, row[0].c_escape()])
			check(re.search_all(t).map(func(m): return m.get_string()) == want, "%s placeholders of '%s'" % [lang, row[0].c_escape()])
	check(rows > 100, "csv has rows (%d)" % rows)
	TranslationServer.set_locale("ru")
	check(Finale.clock_text(21.5) == "21.30", "ru clock is 24h (%s)" % Finale.clock_text(21.5))
	TranslationServer.set_locale("en")
	check(Finale.clock_text(21.5) == "9.30 pm", "en clock unchanged (%s)" % Finale.clock_text(21.5))
	print("rows %d, checks done, failures: %d" % [rows, fails])
	quit(1 if fails > 0 else 0)
