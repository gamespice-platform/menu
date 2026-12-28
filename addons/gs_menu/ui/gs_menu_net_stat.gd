class_name GSMenuNetStat
extends Control

## `net_stat`: what the connection is doing, drawn over the game in a corner. Levels 0 (off) to 3; [GSMenu] drives it from `net_stat`, `net_stat_height` and `net_stat_position`. Example: docs/examples.md.
## Numbers come from [method sample_source], a [GSMeteredPeer] (this node's own multiplayer peer, or [member source]); a browser's WebSocket reports every arrival on channel 0, so those bars are one colour. Rates are drawn as rates, per [member bucket_sec], so the scale means the same at every frame rate.
## Frame times are wall-clock ([GSMenuFrameClock]); prediction is read duck-typed from `gs_net_manager`. One draw call, no children, redrawn when a bar closes, so the overlay is not a cost of its own.

enum Level { OFF = 0, NUMBERS = 1, GRAPH = 2, FULL = 3 }

## The first is the default: the corner the frame counter uses, which net_stat replaces
## while it is up — and the one game HUDs here leave free (their round state is along the
## top centre and the bottom, their chat bottom left).
const POSITIONS: Array[StringName] = [&"top_right", &"bottom_right", &"top_left", &"bottom_left"]

## `net_stat_style`: solid fills every bar edge to edge and the ping under its line, like the profiler's graph; line is the older gapped bars and a bare ping line.
const STYLES: Array[StringName] = [&"solid", &"line"]

const MIN_HEIGHT := 32
const MAX_HEIGHT := 320

## What is shown. See the class note.
var level: int = Level.OFF:
	set(v):
		var was := level
		level = clampi(v, Level.OFF, Level.FULL)
		visible = level != Level.OFF
		if was == Level.OFF and level != Level.OFF:
			reset()
		_sync_clock()
		_relayout()

## `net_stat_graph`: whether levels 2 and 3 draw their graphs. Off keeps the level's numbers.
var graph_shown: bool = true:
	set(v):
		graph_shown = v
		_relayout()

## `net_stat_opacity`: how solid the whole panel is, 1 to 100 percent.
var opacity: int = 100:
	set(v):
		opacity = clampi(v, 1, 100)
		modulate.a = float(opacity) / 100.0

## The height of the arrivals graph, in pixels.
var graph_height: int = 96:
	set(v):
		graph_height = clampi(v, MIN_HEIGHT, MAX_HEIGHT)
		_relayout()

## How the graphs are filled. One of [constant STYLES]; anything else is solid.
var style: StringName = &"solid":
	set(v):
		style = v if STYLES.has(v) else STYLES[0]
		queue_redraw()

## Which corner. One of [constant POSITIONS]; anything else is the first.
var corner: StringName = &"top_right":
	set(v):
		corner = v if POSITIONS.has(v) else POSITIONS[0]
		_relayout()

## The panel's width in pixels. The graph holds as many bars as fit.
var panel_width: float = 392.0:
	set(v):
		panel_width = maxf(240.0, v)
		_relayout()

## Distance from the corner's two edges. Top corners leave room for the frame counter's
## row and a HUD's status line.
var margin := Vector2(14.0, 14.0)

## Seconds each bar covers.
var bucket_sec: float = 0.05

## `func() -> Object`: the meter to read. Unset is this node's own multiplayer peer when it
## is a [GSMeteredPeer].
var source: Callable = Callable()

## What each channel is called and drawn in. The family's four (GameSpice Core's
## [enum GSTransport.Channel]): channel 2 also carries the games' voice.
var channel_names := PackedStringArray(["control", "state", "events · voice", "content"])

var kit: GSMenuKit = null

## Blue, green, amber, violet: apart from each other, and from the HUD's own ahead/behind
## green and red, on every stock theme's plate.
static var STOCK_CHANNEL_COLOURS: Array[Color] = [
	Color("#6ea8fe"), Color("#5fd38d"), Color("#f2b45a"), Color("#c58af9"),
]

## The column left of the graphs that holds their names and scales.
const GUTTER := 50.0

## What a theme's font is measured by against the engine's own, to make room for a wider one.
const WIDTH_SAMPLE := "0123456789 ms/s"

const BAR_W := 3.0
const BAR_GAP := 1.0
const PAD := 10.0
const STRIP_H := 30.0
const GAP := 6.0

## HUD chips no overlay may cover, and the overlays that move for them.
static var _chips: Array[Control] = []
static var _overlays: Array[GSMenuNetStat] = []

## The width a bar is drawn at: the whole step when solid, so neighbours touch.
func bar_w() -> float:
	return BAR_W + BAR_GAP if style == &"solid" else BAR_W


## Per bucket: {"in": PackedInt64Array per channel, "out": PackedInt64Array per channel,
## "pin": packets, "pout": packets, "frame_ms": the slowest frame in it, "rtt": ms or -1}.
var _buckets: Array[Dictionary] = []
var _capacity := 96
## Whether gs-sim, where it is installed, sums and draws the graphs. Off, or without it, the script does.
var native := true
# gs-sim's copy of _buckets (GSSimStatGraph), null without the library.
var _graph: RefCounted = ClassDB.instantiate(&"GSSimStatGraph") if ClassDB.class_exists(&"GSSimStatGraph") else null
var _meter: Object = null
var _base_in := PackedInt64Array()
var _base_out := PackedInt64Array()
var _base_pin := 0
var _base_pout := 0
var _in_scale := 2048.0
var _out_scale := 1024.0
var _rtt_scale := 100.0

## Wall-clock frame timing; runs only while the panel is shown.
var frames := GSMenuFrameClock.new()

var _painter: RefCounted = load("res://addons/gs_menu/ui/gs_menu_net_stat_painter.gd").new(self)  # GSMenuNetStatPainter, loaded (not named) so the two parsers do not hold each other

## `func() -> Object`: the client's GameSpice Net manager, or null. Unset looks one up in
## [GSRegistry]; see the class note.
var net_source: Callable = Callable()

## When the open bucket closes, in microseconds.
var _bucket_due := 0
## The slowest frame of the open bucket, as [wall, physics, script, render] microseconds.
var _bucket_worst := PackedInt32Array([0, 0, 0, 0])
## [usec, perf_counters()] per bucket, to difference over the last second.
var _net_marks: Array = []
## Drawn with when no [member kit] was given: made once, so the painter's colour cache holds.
var _stock_palette: GSMenuPalette = null
## The catalogue [method follow] reads `ui_theme` against; null when the host passed a kit.
var _shrink := 0
var _widen := 1.0
var _themes: GSMenuThemes = null

# The figures under the graph, recomputed once per bucket rather than once per frame,
# so the text holds still long enough to be read.
var _fig := {}


func _init() -> void:
	name = "NetStat"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	frames.on_frame = _on_frame


func _ready() -> void:
	_relayout()
	_sync_clock()


func _exit_tree() -> void:
	_overlays.erase(self)
	frames.stop()


func _enter_tree() -> void:
	_overlays.append(self)
	_sync_clock()


## The frame clock runs while there is something to show it on.
func _sync_clock() -> void:
	if level != Level.OFF and is_inside_tree():
		frames.start(get_tree())
	else:
		frames.stop()


func _on_frame(wall_us: int, physics_us: int, script_us: int, render_us: int, _steps: int) -> void:
	if wall_us > _bucket_worst[0]:
		_bucket_worst = PackedInt32Array([wall_us, physics_us, script_us, render_us])


## Adds [param chip], a HUD control, under [param host] and keeps every overlay off it: one
## in its corner starts past it. Held whether or not it shows, so the panel never jumps.
static func add_chip(host: Node, chip: Control) -> void:
	host.add_child(chip)
	_chips = _chips.filter(func(c: Variant) -> bool: return is_instance_valid(c))
	_chips.append(chip)
	chip.item_rect_changed.connect(GSMenuNetStat._relayout_all)
	_relayout_all()


static func _relayout_all() -> void:
	for overlay in _overlays:
		overlay._relayout()


## [param rect], in viewport coordinates, moved past whichever chips it would cover.
func _clear_of_chips(rect: Rect2, upward: bool) -> Rect2:
	for c: Variant in _chips:
		if not is_instance_valid(c) or (c as Control).is_queued_for_deletion() \
				or not (c as Control).is_inside_tree() or (c as Control).get_viewport() != get_viewport():
			continue
		var taken := (c as Control).get_global_rect().grow(GAP)
		if rect.intersects(taken):
			rect.position.y = taken.position.y - rect.size.y if upward else taken.end.y
	return rect


## The overlay on a layer of its own (120: over the HUD and menu, under the console) under [param host], following the `net_stat*` [param settings], for a game with no [GSMenu].
## Drawn in [param p_kit]; without one, in the theme `ui_theme` names (the default where undeclared), changing with it.
## Declare the settings with [method GSMenuStock.declare_net_stat] first.
static func follow(host: Node, settings: GSSettingsManager, layer: int = 120, p_kit: GSMenuKit = null) -> GSMenuNetStat:
	var canvas := CanvasLayer.new()
	canvas.name = "NetStatLayer"
	canvas.layer = layer
	host.add_child(canvas)
	var overlay := GSMenuNetStat.new()
	overlay.kit = p_kit
	canvas.add_child(overlay)
	var _level := overlay.read_settings(settings)
	overlay._followed = settings
	if p_kit == null:
		overlay._themes = GSMenuConfig.new().make_themes()
		overlay._follow_theme()
	if settings != null:
		# A method, not a lambda capturing the overlay: a host may free the overlay before
		# its settings, and an engine-owned connection to a method goes with the object,
		# where a lambda's capture is left pointing at nothing and errors on the next change.
		settings.changed.connect(overlay._on_followed_changed)
	return overlay


var _followed: GSSettingsManager = null


func _on_followed_changed(key: StringName, _value: Variant, _why: StringName) -> void:
	if String(key).begins_with("net_stat"):
		var _l := read_settings(_followed)
	elif key == &"ui_theme" and _themes != null:
		_follow_theme()


func _follow_theme() -> void:
	var id := _themes.default_id()
	if _followed != null and _followed.schema != null and _followed.schema.has(&"ui_theme"):
		id = _followed.get_string(&"ui_theme", String(id))
	restyle(GSMenuKit.new(_themes.named(id)))  # perf-lint: allow alloc only on a theme change


## Takes level, look and corner from [param settings], each only where its schema
## declares it. Returns the level. The one place the settings are read, for
## [GSMenu] and [method follow] alike.
# hot-script: menu runs on a settings change
func read_settings(settings: GSSettingsManager) -> int:
	if settings == null or settings.schema == null or not settings.schema.has(&"net_stat"):
		level = Level.OFF
		return level
	if settings.schema.has(&"net_stat_height"):
		graph_height = settings.get_int(&"net_stat_height", graph_height)
	if settings.schema.has(&"net_stat_position"):
		corner = StringName(settings.get_string(&"net_stat_position", String(corner)))
	if settings.schema.has(&"net_stat_style"):
		style = StringName(settings.get_string(&"net_stat_style", String(style)))
	if settings.schema.has(&"net_stat_graph"):
		graph_shown = settings.get_bool(&"net_stat_graph", graph_shown)
	if settings.schema.has(&"net_stat_opacity"):
		opacity = settings.get_int(&"net_stat_opacity", opacity)
	level = settings.get_int(&"net_stat", 0)
	return level


## Forgets the history. The next bars start from now.
func reset() -> void:
	_buckets.clear()
	if _graph != null:
		_graph.call(&"clear")
	_meter = null
	_fig = {}
	_bucket_due = 0
	_bucket_worst = PackedInt32Array([0, 0, 0, 0])
	_net_marks.clear()
	frames.reset()


## The meter this panel reads now, or null.
func sample_source() -> Object:
	if source.is_valid():
		return source.call()
	if not is_inside_tree() or multiplayer == null:
		return null
	return GSMeteredPeer.of(multiplayer.multiplayer_peer)


## Redraws in [param p_kit]'s palette.
func restyle(p_kit: GSMenuKit) -> void:
	kit = p_kit
	_painter.forget()
	_relayout()


## The client's GameSpice Net manager, or null: [member net_source], else the one published in
## [GSRegistry] under [code]gs_net_manager[/code] (any scope) that is not a server's.
func net_manager() -> Object:
	if net_source.is_valid():
		return net_source.call()
	for n in GSRegistry.names():
		if not n.begins_with("gs_net_manager"):
			continue
		var m := GSRegistry.get_service(StringName(n))
		if m != null and m.has_method(&"perf_counters") and not bool(m.get(&"is_server")):
			return m
	return null


func _process(_delta: float) -> void:
	if level == Level.OFF:
		return
	# On the wall clock, like the frames: the process delta is smoothed.
	var now := Time.get_ticks_usec()
	var period := int(bucket_sec * 1e6)
	if _bucket_due == 0:
		_bucket_due = now + period
	if now >= _bucket_due:
		# A long hitch closes one bucket, not a burst of empty ones: the frame strip shows
		# the hitch, and a run of zero-byte bars would read as the connection stalling.
		_bucket_due = _bucket_due + period if now < _bucket_due + period * 4 else now + period
		_push(sample_source())
		queue_redraw()


## Closes a bucket: what moved through [param m] since the last one.
func _push(m: Object) -> void:
	# The bucket's slowest frame, and where its time went. A frame still running when the
	# bucket closes is in the next one.
	var worst := _bucket_worst
	_bucket_worst = PackedInt32Array([0, 0, 0, 0])
	var b := {"in": PackedInt64Array(), "out": PackedInt64Array(), "pin": 0, "pout": 0,
		"frame_ms": float(worst[0]) / 1000.0, "parts": worst, "rtt": -1.0}

	if m != _meter:
		# A new connection (or the first): its totals are not arrivals since the last bar.
		_meter = m
		_rebase(m)
	elif m != null:
		var now_in: PackedInt64Array = m.get(&"bytes_in_by_channel")
		var now_out: PackedInt64Array = m.get(&"bytes_out_by_channel")
		b["in"] = _diff(now_in, _base_in)
		b["out"] = _diff(now_out, _base_out)
		b["pin"] = int(m.get(&"packets_in")) - _base_pin
		b["pout"] = int(m.get(&"packets_out")) - _base_pout
		b["rtt"] = float(m.call(&"rtt"))
		# Over WebSocket the ping is one heartbeat every couple of seconds, held between
		# them. Marking the buckets where it moved lets the line show where it was measured
		# instead of drawing a held number as if it were a reading every bucket.
		var prev := float(_buckets[_buckets.size() - 1].get("rtt", -1.0)) if not _buckets.is_empty() else -1.0
		b["fresh"] = float(b["rtt"]) >= 0.0 and not is_equal_approx(float(b["rtt"]), prev)
		_rebase(m)

	_buckets.append(b)
	while _buckets.size() > _capacity:
		_buckets.pop_front()
	if _graph != null:
		_graph.call(&"push", b["in"], b["out"], Vector2i(int(b["pin"]), int(b["pout"])), worst, b["rtt"], bool(b.get("fresh", false)), _capacity)  # perf-lint: allow dynamic_call gs-sim is optional and reached by name, once a bucket
	_refigure(m)


## gs-sim's graphs, or null when the script draws: no library, switched off, or a history it did not see.
func graph() -> RefCounted:
	if not native or _graph == null or int(_graph.call(&"size")) != _buckets.size():  # perf-lint: allow dynamic_call gs-sim is optional and reached by name, a few times a bucket
		return null
	return _graph


func _rebase(m: Object) -> void:
	if m == null:
		return
	_base_in = (m.get(&"bytes_in_by_channel") as PackedInt64Array).duplicate()
	_base_out = (m.get(&"bytes_out_by_channel") as PackedInt64Array).duplicate()
	_base_pin = int(m.get(&"packets_in"))
	_base_pout = int(m.get(&"packets_out"))


static func _diff(now: PackedInt64Array, base: PackedInt64Array) -> PackedInt64Array:
	var out := PackedInt64Array()
	var _r := out.resize(now.size())
	for i in now.size():
		out[i] = maxi(0, now[i] - (base[i] if i < base.size() else 0))
	return out


static func _sum(a: Variant) -> int:
	var t := 0
	for v in a:
		t += int(v)
	return t


## The figures, over the last second of buckets, and the graph's scales.
func _refigure(m: Object) -> void:
	var window := mini(_buckets.size(), maxi(1, roundi(1.0 / bucket_sec)))
	var secs := float(window) * bucket_sec
	var kernel := graph()
	var sums: PackedFloat64Array = kernel.call(&"figures", window, bucket_sec) if kernel != null else _figures(window)  # perf-lint: allow dynamic_call gs-sim is optional and reached by name, once a bucket

	var clock := frames.summary(1.0)
	var f := {
		"connected": m != null,
		"fps": float(clock["fps"]),
		"frame_ms": float(clock["mean_ms"]),
		"clock": clock,
		"draw_calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"objects": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
		"primitives": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		"pixels_3d": _pixels_3d(),
		"in_rate": sums[0] / secs, "out_rate": sums[1] / secs,
		"in_pps": sums[2] / secs, "out_pps": sums[3] / secs,
	}
	_refigure_net(f)
	if m != null:
		f["transport"] = str(m.call(&"transport_name"))
		f["rtt"] = float(m.call(&"rtt"))
		f["link"] = m.call(&"transport_stats")
		# ENet's own variance where there is one: it times every acknowledged packet, where
		# the heartbeat is one sample every two seconds and carries the frame it waited for.
		f["jitter"] = float((f["link"] as Dictionary).get("rtt_var_ms", m.get(&"rtt_jitter_ms")))
		f["remote"] = m.get(&"remote")
		f["largest"] = int(m.get(&"largest_in"))
	var was_connected := bool(_fig.get("connected", false))
	_fig = f
	if was_connected != (m != null):
		_relayout()

	# The scale is the 90th percentile with headroom, not the peak: one content download is one tall bar and would flatten every other.
	# Taller bars are clipped and capped brighter ("more than this"). Up at once, down slowly, so the scale does not breathe.
	_in_scale = _settle(_in_scale, _nice(maxf(sums[4] * 1.6, 1024.0)))
	_out_scale = _settle(_out_scale, _nice(maxf(sums[5] * 1.6, 512.0)))
	_rtt_scale = _settle(_rtt_scale, _nice(maxf(sums[6] * 1.2, 50.0)))


## Bytes in and out and packets in and out over the last [param window] buckets; over all of them the 90th
## percentile of the bytes a second in and out, and the highest ping. GSSimStatGraph.figures answers the same.
func _figures(window: int) -> PackedFloat64Array:
	var sums := PackedFloat64Array()
	var _r := sums.resize(7)
	var ins := PackedFloat32Array()
	var outs := PackedFloat32Array()
	var from := _buckets.size() - window
	for i in _buckets.size():
		var arrived := _sum(_buckets[i]["in"])
		var departed := _sum(_buckets[i]["out"])
		if i >= from:
			sums[0] += float(arrived)
			sums[1] += float(departed)
			sums[2] += float(_buckets[i]["pin"])
			sums[3] += float(_buckets[i]["pout"])
		ins.append(float(arrived) / bucket_sec)
		outs.append(float(departed) / bucket_sec)
		sums[6] = maxf(sums[6], float(_buckets[i]["rtt"]))
	sums[4] = _percentile(ins, 0.9)
	sums[5] = _percentile(outs, 0.9)
	return sums


## The prediction's cost over the last second, from the manager's running totals.
func _refigure_net(f: Dictionary) -> void:
	var nm := net_manager() if level >= Level.FULL else null
	if nm == null:
		_net_marks.clear()
		return
	var now := Time.get_ticks_usec()
	var counters: Dictionary = nm.call(&"perf_counters")
	_net_marks.append([now, counters])
	while _net_marks.size() > 2 and int(_net_marks[1][0]) <= now - 1000000:
		_net_marks.pop_front()
	var then: Array = _net_marks[0]
	var secs := float(now - int(then[0])) / 1e6
	if secs <= 0.0:
		return
	var was: Dictionary = then[1]
	var per := func(key: StringName) -> float:
		return float(int(counters.get(key, 0)) - int(was.get(key, 0))) / secs
	f["net"] = {
		"snapshots": per.call(&"snapshots"),
		"snapshot_ms": per.call(&"snapshot_usec") / 1000.0,
		"reconciles": per.call(&"reconciles"),
		"reconcile_ms": per.call(&"reconcile_usec") / 1000.0,
		"replayed": per.call(&"replayed_ticks"),
		"predict_ms": per.call(&"predict_usec") / 1000.0,
		"lead": int(counters.get(&"lead_ticks", 0)),
	}


static func _percentile(values: PackedFloat32Array, q: float) -> float:
	if values.is_empty():
		return 0.0
	var sorted := values.duplicate()
	sorted.sort()
	return sorted[clampi(int(float(sorted.size() - 1) * q), 0, sorted.size() - 1)]


static func _settle(current: float, target: float) -> float:
	return target if target >= current else lerpf(current, target, 0.04)


## The next 1, 2 or 5 times a power of ten.
static func _nice(v: float) -> float:
	var p := pow(10.0, floorf(log(maxf(v, 1.0)) / log(10.0)))
	for k: float in [1.0, 2.0, 5.0, 10.0]:
		if v <= k * p:
			return k * p
	return 10.0 * p


func _line_h() -> float:
	return float(_font_size()) + 6.0


func _font_size() -> int:
	return (kit.size_small if kit != null else 13) - _shrink


## The gutter, widened with the panel for a wide font.
func gutter() -> float:
	return GUTTER * _widen


## A monospace theme's text runs about a fifth wider than the engine's font: a point smaller and a wider panel, so every cell still holds its figure and unit.
func _fit_font() -> void:
	_shrink = 0
	_widen = 1.0
	var fs := _font_size()
	var plain := ThemeDB.fallback_font.get_string_size(WIDTH_SAMPLE, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var ratio := _font().get_string_size(WIDTH_SAMPLE, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x / maxf(1.0, plain)
	if ratio > 1.05:
		_shrink = 1
		_widen = clampf(ratio * float(fs - 1) / float(fs), 1.0, 1.3)


## The title bar's height: a theme with a header bar ([method GSMenuKit.header_bar]) titles the panel like its windows.
func _head_h() -> float:
	return _line_h() + GAP if kit != null and kit.header_bar() else 0.0


func _text_lines() -> int:
	# Offline there is one line to say (the frame, and "offline"); the rest would be a
	# block of empty rows under it.
	# FULL keeps its two frame rows offline: where a frame goes matters solo too.
	if level != Level.OFF and not bool(_fig.get("connected", false)):
		return 3 if level == Level.FULL else 1
	match level:
		Level.NUMBERS, Level.GRAPH:
			return 2
		Level.FULL:
			# The last row is the graphs' channel legend.
			return 8 if graph_shown else 7
	return 0


## The panel's height for the current level.
func panel_height() -> float:
	if level == Level.OFF:
		return 0.0
	var h := PAD * 2.0 + _head_h() + float(_text_lines()) * _line_h()
	if graph_shown and level >= Level.GRAPH:
		h += float(graph_height) + GAP + 2.0
	if graph_shown and level >= Level.FULL:
		h += (STRIP_H + GAP) * 2.0
	return h


func _relayout() -> void:
	_fit_font()
	var w := panel_width * _widen
	var h := panel_height()
	var right := corner == &"bottom_right" or corner == &"top_right"
	var bottom := corner == &"bottom_right" or corner == &"bottom_left"
	anchor_left = 1.0 if right else 0.0
	anchor_right = anchor_left
	anchor_top = 1.0 if bottom else 0.0
	anchor_bottom = anchor_top
	offset_left = -w - margin.x if right else margin.x
	offset_right = offset_left + w
	# A top corner sits under the row the frame counter and most status lines use.
	offset_top = -h - margin.y if bottom else margin.y + 30.0
	if is_inside_tree():
		var view := get_viewport_rect().size
		var origin := Vector2(view.x if right else 0.0, view.y if bottom else 0.0)
		var at := Rect2(origin + Vector2(offset_left, offset_top), Vector2(w, h))
		offset_top = _clear_of_chips(at, bottom).position.y - origin.y
	offset_bottom = offset_top + h
	_capacity = maxi(8, int((w - PAD * 2.0 - gutter()) / (BAR_W + BAR_GAP)))
	queue_redraw()


func _palette() -> GSMenuPalette:
	if kit != null:
		return kit.palette
	if _stock_palette == null:
		_stock_palette = GSMenuPalette.new()
	return _stock_palette


func _font() -> Font:
	return kit.base_font() if kit != null and kit.base_font() != null else ThemeDB.fallback_font


## A channel's colour: the theme's `net_<n>` extra when it names one, else the stock four,
## which were picked to stay apart on a dark HUD plate, darkened on a light one.
func channel_colour(ch: int) -> Color:
	var fallback: Color = STOCK_CHANNEL_COLOURS[ch % STOCK_CHANNEL_COLOURS.size()]
	if ch >= STOCK_CHANNEL_COLOURS.size():
		fallback = fallback.lightened(0.35)
	var p := _palette()
	if p.hud_plate.get_luminance() > 0.5:
		fallback = fallback.darkened(0.45)
	return p.color(StringName("net_%d" % ch), fallback)


func _draw() -> void:
	if level != Level.OFF:
		_painter.paint()

## Pixels the 3D world is drawn at: the window in device pixels (a high-density browser canvas is drawn at the device's)
## times the 3D scale. A frame whose time is in the wait column with few draws is usually this.
func _pixels_3d() -> int:
	var vp := get_viewport()
	if vp == null:
		return 0
	var size := Vector2(vp.get_window().size) if vp.get_window() != null else vp.get_visible_rect().size
	var k := vp.scaling_3d_scale
	return int(size.x * k * size.y * k)


## 812 B, 18.3 KB, 2.41 MB. Binary multiples, as every byte count in this family is.
static func _bytes(n: float) -> String:
	if n < 1024.0:
		return "%d B" % roundi(n)
	if n < 1024.0 * 1024.0:
		return ("%.1f KB" if n < 10240.0 else "%.0f KB") % (n / 1024.0)
	return "%.2f MB" % (n / 1048576.0)


func describe() -> Dictionary:
	return {
		"level": level, "graph_shown": graph_shown, "opacity": opacity, "graph_height": graph_height, "corner": String(corner),
		"buckets": _buckets.size(), "capacity": _capacity,
		"connected": bool(_fig.get("connected", false)),
		"transport": str(_fig.get("transport", "")),
		"in_rate": float(_fig.get("in_rate", 0.0)), "out_rate": float(_fig.get("out_rate", 0.0)),
		"rtt": float(_fig.get("rtt", -1.0)),
		"fps": float(_fig.get("fps", 0.0)), "frame_ms": float(_fig.get("frame_ms", 0.0)),
		"frames": frames.describe(), "net": _fig.get("net", {}),
		"draw_calls": int(_fig.get("draw_calls", 0)),
		"pixels_3d": int(_fig.get("pixels_3d", 0)),
	}
