extends RefCounted

const Selftest := preload("res://examples/menu_selftest.gd")

## The net_stat overlay, run from menu_selftest.

## What net_stat reads from a GameSpice Net manager, and nothing else.
class FakeNetManager extends RefCounted:
	var is_server := false
	var counters := {&"snapshots": 0, &"snapshot_usec": 0, &"reconciles": 0, &"reconcile_usec": 0,
		&"replayed_ticks": 0, &"client_ticks": 0, &"predict_usec": 0, &"lead_ticks": 0}

	func perf_counters() -> Dictionary:
		return counters.duplicate()

## net_stat is three settings, one overlay and a meter. What is asserted is the wiring and
## the arithmetic; how it LOOKS is tools/screenshot.sh's (shot net_stat_*).
static func run(host: Selftest) -> void:
	host._section("net_stat: three settings, one overlay, a meter")

	var menu := host._menu()
	var st := menu.settings
	var ns := menu.net_stat
	host._check(st.schema.has(&"net_stat") and st.schema.has(&"net_stat_height") and st.schema.has(&"net_stat_position"),
		"the interface group declares net_stat and its height and corner")
	host._check(ns != null and not ns.visible and st.get_int(&"net_stat") == 0, "and it starts off")

	menu.open(&"advanced")
	await host.get_tree().process_frame
	host._check(host._row_control(menu, "net_stat") != null and host._row_control(menu, "net_stat_height") != null,
		"the Advanced page shows the level and the height")
	host._check(menu.find_child("Performance", true, false) == null, "and no Performance card without a profiler placed")
	menu.close()
	var profiler := Selftest.FakeProfiler.new()
	GSRegistry.register(GSMenuStock.PROFILER_SERVICE, profiler)
	menu.open(&"advanced")
	await host.get_tree().process_frame
	var perf := menu.find_child("Performance", true, false)
	host._check(perf != null and perf.find_child("FakeProfilerPanel", true, false) != null,
		"a placed profiler's panel is drawn in a Performance card, built with the menu's kit")
	menu.close()
	GSRegistry.unregister_instance(GSMenuStock.PROFILER_SERVICE, profiler)

	await _settings(host, menu, st, ns)
	_meter(host, ns)
	await _frame_clock(host, ns)
	await _prediction(host, ns)

	var _off := st.set_value(&"net_stat", 0)
	host._check(not ns.visible and menu._fps_label.visible, "net_stat 0 hides it, and the counter comes back")

	host._free_menu(menu)

	await host._test_net_stat_own()
	await _clear_of_hint(host)
	await _themes(host)


static func _settings(host: Selftest, menu: GSMenu, st: GSSettingsManager, ns: GSMenuNetStat) -> void:
	var _fps := st.set_value(&"show_fps", true)
	var _two := st.set_value(&"net_stat", 2)
	host._check(ns.visible and ns.level == GSMenuNetStat.Level.GRAPH, "net_stat 2 draws the graph")
	host._check(not menu._fps_label.visible, "and the frame counter steps aside: net_stat shows the frame rate itself")

	# What a console sends: the line's argument, as text.
	var three := st.set_value(&"net_stat", "3")
	host._check(three.ok and ns.level == GSMenuNetStat.Level.FULL, "\"3\" typed at a console is level 3")

	var _h := st.set_value(&"net_stat_height", 160)
	await host.get_tree().process_frame
	host._check(ns.graph_height == 160 and is_equal_approx(ns.size.y, ns.panel_height()) and ns.size.y > 160.0,
		"the height setting is the graph's, and the panel grows around it (%.0f px)" % ns.size.y)
	host._check(ns.size.x > 200.0, "and it has a width: anchors alone draw nothing")

	var _c := st.set_value(&"net_stat_position", &"top_left")
	host._check(is_zero_approx(ns.anchor_left) and is_zero_approx(ns.anchor_top) and ns.offset_left > 0.0,
		"the corner setting moves it")
	host._check(ns.style == &"solid" and is_equal_approx(ns.bar_w(), GSMenuNetStat.BAR_W + GSMenuNetStat.BAR_GAP),
		"the graph style defaults to solid: bars as wide as their step, so they touch")
	var tall := ns.panel_height()
	var _off := st.set_value(&"net_stat_graph", false)
	host._check(ns.level == GSMenuNetStat.Level.FULL and ns.panel_height() < tall - 160.0 and is_equal_approx(ns.size.y, ns.panel_height()),
		"net_stat_graph off drops the graphs and keeps the level (%.0f px)" % ns.panel_height())
	var _on := st.set_value(&"net_stat_graph", true)
	host._check(is_equal_approx(ns.panel_height(), tall), "and back on restores them")
	var _faint := st.set_value(&"net_stat_opacity", 30)
	host._check(is_equal_approx(ns.modulate.a, 0.3), "net_stat_opacity fades the whole panel")
	var _solid := st.set_value(&"net_stat_opacity", 100)
	var _s := st.set_value(&"net_stat_style", &"line")
	host._check(ns.style == &"line" and is_equal_approx(ns.bar_w(), GSMenuNetStat.BAR_W), "net_stat_style line brings back the gapped bars")
	var bad_style := st.set_value(&"net_stat_style", &"mist")
	host._check(not bad_style.ok or ns.style == &"line", "a style that is not one is refused")
	var _s2 := st.set_value(&"net_stat_style", &"solid")
	host._check(await _solid_pixels(host, ns), "GSStackedColumn stacks bands and flags a cut-off column")
	var bad := st.set_value(&"net_stat_position", &"middle")
	host._check(not bad.ok or ns.corner == &"top_left", "a corner that is not one is refused")


## The panel is drawn from theme tokens: it follows `ui_theme` for a game with no menu, and its series stay apart on every plate.
static func _themes(host: Selftest) -> void:
	var own := GSSettingsSchema.new()
	own.add(GSSettingsDef.choice(&"ui_theme", &"console", GSMenuThemes.stock().ids(), &"hud"))
	var _declared := GSMenuStock.declare_net_stat(own)
	var mine := host._manager(own)
	var root := Node.new()
	host.add_child(root)
	var followed := GSMenuNetStat.follow(root, mine)
	var kept := GSMenuNetStat.follow(root, mine, 120, GSMenuKit.new(GSMenuThemes.stock().named(&"violet")))
	var _three := mine.set_value(&"net_stat", 3)
	await host.get_tree().process_frame
	var titled := followed.panel_height()
	host._check(followed.kit.palette.id == &"console" and followed.kit.header_bar(), "with no kit it is drawn in the theme ui_theme names, title bar and all")
	var _paper := mine.set_value(&"ui_theme", &"paper")
	await host.get_tree().process_frame
	host._check(followed.kit.palette.id == &"paper" and followed.panel_height() < titled and is_equal_approx(followed.size.y, followed.panel_height()),
		"a theme change restyles it live, and the panel is resized to the new layout")
	host._check(kept.kit.palette.id == &"violet", "a kit the game passed is left alone")
	var close: Array[String] = []
	for theme in GSMenuThemes.stock().ids():
		followed.restyle(GSMenuKit.new(GSMenuThemes.stock().named(StringName(theme))))
		var plate := followed.kit.palette.hud_plate
		for a in followed.channel_names.size():
			var c := followed.channel_colour(a)
			if absf(c.get_luminance() - plate.get_luminance()) < 0.25:
				close.append("%s: %d on the plate" % [theme, a])
			for b in a:
				var d := followed.channel_colour(b)
				if Vector3(c.r - d.r, c.g - d.g, c.b - d.b).length() < 0.25:
					close.append("%s: %d and %d" % [theme, a, b])
	host._check(close.is_empty(), "every stock theme keeps the channels apart and off its plate %s" % [close])
	root.queue_free()
	await host.get_tree().process_frame
	mine.queue_free()


## The shared stacked-column helper, drawn for real: stacked heights add up, and a column taller than the room is cut and flagged.
class ColumnProbe extends Control:
	var heights := PackedFloat32Array()
	var result := Vector2(-1.0, -1.0)

	func _draw() -> void:
		var cols: Array[Color] = [Color.RED, Color.GREEN]
		result = GSStackedColumn.draw(self, 0.0, 40.0, 4.0, heights, cols, 40.0, 0.5)


static func _solid_pixels(host: Selftest, _ns: GSMenuNetStat) -> bool:
	var probe := ColumnProbe.new()
	probe.size = Vector2(8, 40)
	probe.heights = PackedFloat32Array([10.0, 15.0])
	host.add_child(probe)
	await host.get_tree().process_frame
	var fits := is_equal_approx(probe.result.x, 25.0) and probe.result.y == 0.0
	probe.heights = PackedFloat32Array([30.0, 30.0])
	probe.queue_redraw()
	await host.get_tree().process_frame
	var cut := is_equal_approx(probe.result.x, 40.0) and probe.result.y == 1.0
	probe.queue_free()
	return fits and cut


static func _meter(host: Selftest, ns: GSMenuNetStat) -> void:
	# A meter fed by hand: 4 KB on the state channel and 512 B of control a bucket, 40 ms ping.
	var meter := GSMeteredPeer.new()
	meter.note_rtt(40.0)
	ns.source = func() -> Object: return meter
	ns.reset()
	for i in 25:
		meter.bytes_in_by_channel[1] += 4096
		meter.bytes_in_by_channel[0] += 512
		meter.bytes_in += 4608
		meter.packets_in += 2
		meter.bytes_out_by_channel[0] += 100
		meter.packets_out += 1
		ns._push(meter)
	var d := ns.describe()
	host._check(bool(d["connected"]) and is_equal_approx(float(d["rtt"]), 40.0), "it reads the meter it is given (%s)" % [d])
	# A held ping is one sample, not one a bar: the line marks where it was measured.
	var fresh := 0
	for b: Dictionary in ns._buckets:
		fresh += 1 if bool(b.get("fresh", false)) else 0
	host._check(fresh == 1, "a ping held across bars is marked as one sample (%d)" % fresh)
	# Twenty-five bars, so the last second (twenty) is all traffic: the first only takes the
	# baseline, because a meter's totals are not arrivals since a bar.
	host._check(is_equal_approx(float(d["in_rate"]), 4608.0 / ns.bucket_sec) and is_equal_approx(float(d["out_rate"]), 100.0 / ns.bucket_sec),
		"in and out are bytes a second over the last second's bars (%.0f, %.0f)" % [d["in_rate"], d["out_rate"]])
	var last: Dictionary = ns._buckets[ns._buckets.size() - 1]
	host._check((last["in"] as PackedInt64Array)[1] == 4096 and (last["in"] as PackedInt64Array)[0] == 512,
		"and each bar keeps its channels apart")
	_native(host, ns)

	ns.source = func() -> Object: return null
	ns._push(null)
	host._check(not bool(ns.describe()["connected"]), "with no meter it says so, not a flat line")


## With gs-sim installed its graphs hold the history and read their figures from it.
static func _native(host: Selftest, ns: GSMenuNetStat) -> void:
	if not ClassDB.class_exists(&"GSSimStatGraph"):
		return
	host._check(ns.graph() != null, "with gs-sim its graphs are drawn")
	for window: int in [1, 7, 20]:
		var figures: Array = Array(ns.graph().call(&"figures", window, ns.bucket_sec))
		host._check(figures.size() == 7 and figures.all(func(v: Variant) -> bool: return float(v) >= 0.0), "and it reads its seven figures over %d bars" % window)
	ns.native = false
	host._check(ns.graph() == null, "switched off, there is no graph")
	ns.native = true
	var held: Dictionary = ns._buckets.pop_back()
	host._check(ns.graph() == null, "and so it does for a history gs-sim did not see")
	ns._buckets.append(held)


static func _frame_clock(host: Selftest, ns: GSMenuNetStat) -> void:
	# The frame clock on the wall clock: frames held to 25 ms by a busy wait read as 25 ms or
	# more, whatever the smoothed process delta says. Headless, so render is 0 and the busy
	# wait lands in the script part.
	host._check(ns.frames.is_running(), "the frame clock runs while the panel is shown")
	var burn := func() -> void:
		var until := Time.get_ticks_usec() + 25000
		while Time.get_ticks_usec() < until:
			pass
	host.get_tree().process_frame.connect(burn)
	for _f in 12:
		await host.get_tree().process_frame
	host.get_tree().process_frame.disconnect(burn)
	var fc := ns.frames.summary(0.2)
	host._check(int(fc["frames"]) >= 3 and float(fc["mean_ms"]) >= 24.0 and float(fc["fps"]) <= 41.0,
		"frame times are wall-clock times (%d frames, %.1f ms, %.1f fps)" % [fc["frames"], fc["mean_ms"], fc["fps"]])
	host._check(float(fc["script_ms"]) >= 20.0 and float(fc["script_ms"]) <= float(fc["mean_ms"]) + 0.5,
		"and the busy wait is in the script part, inside the frame (%.1f of %.1f ms)" % [fc["script_ms"], fc["mean_ms"]])
	var held := Time.get_ticks_usec() + 60000
	while Time.get_ticks_usec() < held:
		pass
	await host.get_tree().process_frame
	await host.get_tree().process_frame
	host._check(int(ns.frames.summary(1.0)["hitches"]) >= 1, "a 60 ms frame is counted as a hitch")


static func _prediction(host: Selftest, ns: GSMenuNetStat) -> void:
	# Prediction counters, from whatever the net source returns, per second.
	var fake := FakeNetManager.new()
	ns.net_source = func() -> Object: return fake
	ns._net_marks.clear()
	ns._push(null)
	fake.counters[&"replayed_ticks"] = 600
	fake.counters[&"snapshots"] = 20
	fake.counters[&"lead_ticks"] = 4
	await host.get_tree().create_timer(0.25).timeout
	ns._push(null)
	var net: Dictionary = ns.describe()["net"]
	host._check(not net.is_empty() and float(net["replayed"]) > 600.0 and int(net["lead"]) == 4,
		"prediction cost is read from the manager's running totals, per second (%s)" % [net])
	ns.net_source = Callable()
	var px := int(ns.describe()["pixels_3d"])
	var win := host.get_window().size
	host._check(px == win.x * win.y, "the 3D pixel count is the window's device pixels at scale 1 (%d)" % px)


## The graph never covers the Help hint, in any theme, at either size or corner.
static func _clear_of_hint(host: Selftest) -> void:
	for corner: StringName in [&"top_right", &"top_left", &"bottom_right", &"bottom_left"]:
		var config := GSMenuConfig.new()
		config.help_hint = corner
		var menu := host._menu(GSMenuStock.DEFAULT_GROUPS, config)
		var st := menu.settings
		var _p := st.set_value(&"net_stat_position", String(corner))
		var _n := st.set_value(&"net_stat", 3)
		var followed := GSMenuNetStat.follow(host, st)
		var covered := PackedStringArray()
		for id in GSMenuThemes.stock().ids():
			var _t := st.set_value(&"ui_theme", String(id))
			await host.get_tree().process_frame
			await host.get_tree().process_frame
			var chip := menu.help_hint.get_global_rect()
			for graph: GSMenuNetStat in [menu.net_stat, followed]:
				if not chip.has_area() or graph.get_global_rect().intersects(chip):
					covered.append("%s %s / %s" % [id, graph.get_global_rect(), chip])
		host._check(covered.is_empty(), "no theme's graph covers the Help hint at %s %s" % [corner, covered])
		followed.get_parent().queue_free()
		host._free_menu(menu)
		await host.get_tree().process_frame

