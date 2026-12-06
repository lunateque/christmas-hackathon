extends Node
## The frame time probe behind perf_test.gd and the web build (main.gd adds it on `-- --bench`): plays the
## moments that stutter (digging, the blizzard, the avalanche, the thieves, the furnace, the shop, the map) in
## real time and prints, for each, the average, 95th percentile and worst frame, the CPU time in _process and
## _physics_process, the render time and draw calls, and every hitch over 33 ms with what was going on.

const Bot := preload("res://game/tests/bot.gd")

var main: Node
var bot: Bot
var _args := OS.get_cmdline_user_args()

var _seg := "start"
var _rows := {}
var _order: Array[String] = []
var _hitches: Array[String] = []
var _last_us := 0
var _vp: RID


func _run() -> void:
	while not main.ready_done:
		await get_tree().process_frame
	await bot.seconds(1.0)
	main._capture_mouse(true)
	_vp = main.world_view.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_vp, true)
	RenderingServer.viewport_set_measure_render_time(get_tree().root.get_viewport_rid(), true)
	var args := _args
	if args.has("--vsync-off"):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if args.has("--low"):
		GameSettings.values["quality"] = "low"
		main.apply_quality()
	if args.has("--shadow2"):
		main._moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	if args.has("--shadow1"):
		main._moon.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	for a in args:
		if a.begins_with("--shadow-dist="):
			main._moon.directional_shadow_max_distance = float(a.split("=")[1])
	if args.has("--no-shadow"):
		main._moon.shadow_enabled = false
	if args.has("--no-omni"):
		for l in main.world.find_children("*", "OmniLight3D", true, false):
			(l as OmniLight3D).visible = false
	print("omni lights: ", main.world.find_children("*", "OmniLight3D", true, false).size(), " shadow mode ", main._moon.directional_shadow_mode)
	_last_us = Time.get_ticks_usec()
	if _args.has("--cold"):
		await _cold()
		_finish()
		return
	if _args.has("--micro"):
		_micro()
		_finish()
		return
	get_tree().process_frame.connect(_sample)
	await _segment("idle", 4.0)
	await _dig_seg()
	main.events.start("blizzard")
	await _segment("blizzard", 8.0)
	main.events._blizzard_t = Events.BLIZZARD_LEN - 0.5
	await _segment("after_blizzard", 2.0)
	main.events.start("avalanche")
	await _segment("avalanche", 6.5)
	main.progress.acorns = 500
	var t0 := Time.get_ticks_usec()
	main.events.start("thieves")
	print("thieves start call %.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	if _args.has("--mice-noanim"):
		for m in main.events.thieves:
			m._anim.pause()
			m._anim = null
	if _args.has("--mice-hidden"):
		for m in main.events.thieves:
			m._model.visible = false
	await _segment("thieves", 10.0)
	for m in main.events.thieves.duplicate():
		main.events.knock_out(m)
	await _segment("thief_knockout", 2.0)
	main.progress.bucket = 4.0
	main.receiver.place_bucket(4.0, main.progress.bucket_look())
	await _segment("furnace", 5.0)
	main.open_shop()
	await _segment("shop", 2.5)
	main.shop.close()
	await _segment("after_shop", 1.5)
	main.snow_map.open()
	await _segment("map", 2.0)
	main.snow_map.close()
	await _segment("end", 1.5)
	get_tree().process_frame.disconnect(_sample)
	_report()
	_finish()


## Times the GDScript hot spots one by one (desktop numbers; a browser runs GDScript a few times slower).
func _micro() -> void:
	var sn: SnowField = main.snow
	sn.dig(snow_spot(bot.player().global_position, 0.3), 3.0, 5.0)
	var cases := {
		"snow refill (one physics frame)": func(): sn._refill(1.0 / 60.0),
		"snow texture upload": func(): sn._tex_dirty = true; sn._flush(false),
		"snow collision rebuild": func(): sn._shape_dirty = true; sn._flush(true),
		"snow total_volume": func(): sn.total_volume(),
		"snow dig": func(): sn.dig(bot.player().global_position + Vector3(1, 0, 1), 0.6, 0.02),
		"avalanche fill one frame": func(): main.events._aval_rect = main.events._pick_avalanche_rect(); main.events._aval_left = 50.0; main.events._lay_wave(0.2, 0.25),
		"fx burst": func(): main.fx.burst(bot.player().global_position, Vector3.UP, 30),
		"mouse spawn": func(): var m := MouseThief.new(); main.world.add_child(m); m.queue_free(),
		"avalanche pick": func(): main.events._pick_avalanche_rect(),
		"map paint": func(): main.snow_map._paint_snow(),
		"main _aim": func(): main._aim(),
		"main _update_hud": func(): main._update_hud(false),
	}
	var mice: Array = []
	for i in 3:
		var m := MouseThief.new()
		main.world.add_child(m)
		m.global_position = bot.player().global_position + Vector3(i * 2.0, 0.3, -5)
		m.target = bot.player().global_position
		mice.append(m)
	cases["3 mice step (move_and_slide)"] = func(): for m in mice: m.step(1.0 / 60.0)
	cases["3 mice animation advance"] = func(): for m in mice: m._anim.advance(1.0 / 60.0)
	for k in cases:
		var t0 := Time.get_ticks_usec()
		for i in 20:
			(cases[k] as Callable).call()
		print("  %-34s %7.3f ms" % [k, (Time.get_ticks_usec() - t0) / 20000.0])


func _segment(name: String, t: float) -> void:
	_seg = name
	if not _rows.has(name):
		_rows[name] = {"dt": [], "proc": [], "phys": [], "rcpu": [], "rgpu": [], "draws": []}
		_order.append(name)
	await bot.seconds(t)


func _dig_seg() -> void:
	_seg = "dig"
	_rows["dig"] = {"dt": [], "proc": [], "phys": [], "rcpu": [], "rgpu": [], "draws": []}
	_order.append("dig")
	var spot := snow_spot(bot.player().global_position, 0.4, 2.0)
	await bot.look_at_point(spot)
	for i in 6:
		Input.action_press("dig")
		await bot.seconds(0.5)
		Input.action_release("dig")
		main.progress.bucket = 0.0
		await bot.seconds(0.2)


func _sample() -> void:
	var now := Time.get_ticks_usec()
	var dt := (now - _last_us) / 1000.0
	_last_us = now
	var r: Dictionary = _rows.get(_seg, {})
	if r.is_empty():
		return
	var proc := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var phys := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var rcpu := RenderingServer.viewport_get_measured_render_time_cpu(_vp) + RenderingServer.viewport_get_measured_render_time_cpu(get_tree().root.get_viewport_rid())
	var rgpu := RenderingServer.viewport_get_measured_render_time_gpu(_vp) + RenderingServer.viewport_get_measured_render_time_gpu(get_tree().root.get_viewport_rid())
	var draws := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	r["dt"].append(dt)
	r["proc"].append(proc)
	r["phys"].append(phys)
	r["rcpu"].append(rcpu)
	r["rgpu"].append(rgpu)
	r["draws"].append(draws)
	if dt > 33.0 and _hitches.size() < 40:
		_hitches.append("  %6.1f ms  %-15s proc %.1f phys %.1f render cpu %.1f gpu %.1f" % [dt, _seg, proc, phys, rcpu, rgpu])


func _avg(a: Array) -> float:
	if a.is_empty():
		return 0.0
	var s := 0.0
	for v in a:
		s += v
	return s / a.size()


func _pct(a: Array, p: float) -> float:
	if a.is_empty():
		return 0.0
	var b := a.duplicate()
	b.sort()
	return b[clampi(int(b.size() * p), 0, b.size() - 1)]


func _report() -> void:
	print("\nsegment           frames  avg ms   p95    max   | proc  phys  rcpu  rgpu  draws")
	for name in _order:
		var r: Dictionary = _rows[name]
		print("%-16s %6d  %6.1f %6.1f %6.1f  | %5.1f %5.1f %5.1f %5.1f %5.0f" % [name, r["dt"].size(), _avg(r["dt"]), _pct(r["dt"], 0.95),
			_pct(r["dt"], 1.0), _avg(r["proc"]), _avg(r["phys"]), _avg(r["rcpu"]), _avg(r["rgpu"]), _avg(r["draws"])])
	print("\nhitches over 33 ms:")
	for h in _hitches:
		print(h)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	bot = Bot.new()
	bot.main = main
	add_child(bot)
	_run.call_deferred()


func _finish() -> void:
	print("PERF_DONE")
	if not OS.has_feature("web"):
		await Audio.shutdown()
		get_tree().quit(0)


func snow_spot(from: Vector3, min_depth := 0.35, _min_dist := 0.0) -> Vector3:
	var s: SnowField = main.snow
	var best := Vector3.INF
	var best_d := INF
	for j in range(0, s.n, 2):
		for i in range(0, s.n, 2):
			if s.heights[j * s.n + i] < min_depth:
				continue
			var w := s.sample_world(i, j)
			if main.world.is_inside(w):
				continue
			var d: float = bot.xz_dist(w, from)
			if d < best_d:
				best_d = d
				best = w
	return Vector3(best.x, s.depth_at(best.x, best.z), best.z)


## First-time costs, step by step: the call itself and the two frames after it (a browser compiles a shader on
## the first draw that needs it).
func _cold() -> void:
	var ev: Events = main.events
	var p: Progress = main.progress
	var steps := [
		["thieves start", func(): p.acorns = 500; ev.start("thieves")],
		["wait", func(): pass],
		["knock out", func(): ev.knock_out(ev.thieves[0])],
		["knock out 2", func(): ev.knock_out(ev.thieves[0])],
		["belt runs", func(): main.receiver._riding += 1],
		["belt stops", func(): main.receiver._riding -= 1],
		["place bucket", func(): p.bucket = 4.0; main.receiver.place_bucket(4.0, p.bucket_look())],
		["shop", func(): main.open_shop()],
		["shop closed", func(): main.shop.close()],
		["map", func(): main.snow_map.open()],
		["map closed", func(): main.snow_map.close()],
	]
	for st in steps:
		var t0 := Time.get_ticks_usec()
		(st[1] as Callable).call()
		var t1 := Time.get_ticks_usec()
		await get_tree().process_frame
		var t2 := Time.get_ticks_usec()
		await get_tree().process_frame
		var t3 := Time.get_ticks_usec()
		print("  %-16s call %6.1f ms  next %6.1f %6.1f" % [st[0], (t1 - t0) / 1000.0, (t2 - t1) / 1000.0, (t3 - t2) / 1000.0])
		await bot.seconds(1.5 if st[0] == "wait" else 0.4)
