extends Control
## The home page: the game's name, the first page as the big call to action, the next two as rows, and
## the rest with Exit (not on web) in a small grid. How roomy it is follows the height there is.

const STYLE := preload("../gs_start_style.gd")
const SCROLL := preload("../gs_start_scroll.gd")
const COLUMN := 460.0
const HEAD_WIDTH := 820.0
## Pages after the first that still get a row of their own; the others go in the grid.
const ROWS := 2
const RING := 4
## The page heights where the entries get their subtitles, and where the title gets its full size.
const NORMAL_HEIGHT := 440.0
const ROOMY_HEIGHT := 640.0
enum Kind { LEAD, ROW, SMALL }

var menu: Control = null

var _name: Label = null
var _scroll: ScrollContainer = null
var _list: VBoxContainer = null
var _head: VBoxContainer = null
var _grid: GridContainer = null
var _entries: Array[Button] = []


func _ready() -> void:
	var scroll := SCROLL.new()
	_scroll = scroll
	add_child(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Room for the focus ring, which the scroll would cut; the entries still line up with the header.
	scroll.offset_left = -RING
	var inset := MarginContainer.new()
	inset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inset.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inset.add_theme_constant_override(&"margin_left", RING)
	inset.add_theme_constant_override(&"margin_right", RING)
	scroll.add_child(inset)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override(&"separation", 22)
	inset.add_child(v)
	_head = VBoxContainer.new()
	_head.add_theme_constant_override(&"separation", 6)
	_head.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_name = STYLE.heading("", 0)
	_head.add_child(_name)
	var bar := ColorRect.new()
	bar.color = STYLE.palette().accent
	bar.custom_minimum_size = Vector2(56, 3)
	bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_head.add_child(bar)
	v.add_child(_head)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override(&"separation", 8)
	_list.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(_list)
	resized.connect(_fit)
	refresh()


func refresh() -> void:
	if _list == null or menu == null:
		return
	var context: Dictionary = menu.get(&"context")
	_name.text = str(context.get("game_name", "GameSpice"))
	# The entries are made again, so the one a keyboard or gamepad was on gets its focus back.
	var held := &""
	for entry in _entries:
		if entry.has_focus():
			held = entry.name
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	_entries.clear()
	_grid = GridContainer.new()
	_grid.add_theme_constant_override(&"h_separation", 8)
	_grid.add_theme_constant_override(&"v_separation", 4)
	var pages: Array[Dictionary] = menu.call(&"page_list")
	for i in pages.size():
		var id: String = pages[i].id
		var kind := Kind.LEAD if i == 0 else (Kind.ROW if i <= ROWS else Kind.SMALL)
		var entry := _entry(str(pages[i].title), str(pages[i].subtitle), kind)
		entry.pressed.connect(func() -> void: menu.call(&"open_page", id, {}))
		(_grid if kind == Kind.SMALL else _list).add_child(entry)
	if not bool(menu.call(&"is_web")):
		var exit := _entry("Exit", "", Kind.SMALL)
		exit.pressed.connect(func() -> void: menu.call(&"request_exit"))
		_grid.add_child(exit)
	_list.add_child(_grid)
	_fit()
	for entry in _entries:
		if held != &"" and entry.name == held:
			_scroll.call(&"to_top")
			entry.grab_focus()


func on_shown(_args: Dictionary) -> void:
	if _list == null:
		return
	var delay := 0.0
	for entry in _entries:
		entry.modulate.a = 0.0
		var tween := entry.create_tween()
		tween.tween_interval(delay)
		tween.tween_property(entry, ^"modulate:a", 1.0, 0.18)
		delay += 0.03
	_focus_first.call_deferred()


## Deferred, and looked up only then: a refresh in the same frame replaces the entries.
func _focus_first() -> void:
	if is_visible_in_tree() and not _entries.is_empty():
		_entries[0].grab_focus()


func _fit() -> void:
	if _grid == null:
		return
	var normal := size.y >= NORMAL_HEIGHT
	var width := minf(COLUMN, size.x - RING)
	_list.custom_minimum_size.x = width
	_head.custom_minimum_size.x = minf(HEAD_WIDTH, size.x - RING)
	var hero := STYLE.SIZE_TITLE
	if size.x >= 520.0 and normal:
		hero = STYLE.SIZE_HERO + (20 if size.y >= ROOMY_HEIGHT else 4)
	_name.add_theme_font_size_override(&"font_size", hero)
	_grid.columns = 2 if width >= 300.0 else 1
	for entry in _entries:
		var kind: Kind = entry.get_meta(&"kind")
		var tall: Array[float] = [76.0, 60.0, 40.0]
		var low: Array[float] = [50.0, 42.0, 36.0]
		entry.custom_minimum_size.y = tall[kind] if normal else low[kind]
		var under := entry.get_node_or_null(^"Lines/Subtitle") as Control
		if under != null:
			under.visible = normal


## A lead entry is filled in the accent; the others are quiet until the pointer or the focus is on them.
func _entry(title: String, subtitle: String, kind: Kind) -> Button:
	var kit := STYLE.kit()
	var p := STYLE.palette()
	var lead := kind == Kind.LEAD
	var ink := Color(0.04, 0.07, 0.1) if lead else p.text
	var b := Button.new()
	b.name = title.validate_node_name()
	b.accessibility_name = title
	b.set_meta(&"kind", kind)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var clear := Color(0, 0, 0, 0)
	var rest := kit.box(Color(p.surface, 0.72), STYLE.RADIUS, p.line, 1)
	var lit := kit.box(Color(p.surface, 0.8).blend(Color(p.accent, 0.2)), STYLE.RADIUS, Color(p.accent, 0.45), 1)
	if lead:
		rest = kit.box(Color(p.accent, 0.94), STYLE.RADIUS)
		lit = kit.box(p.accent.lightened(0.22), STYLE.RADIUS)
	elif kind == Kind.SMALL:
		rest = kit.box(Color(p.surface, 0.42), STYLE.RADIUS, clear, 1)
	b.add_theme_stylebox_override(&"normal", rest)
	b.add_theme_stylebox_override(&"hover", lit)
	b.add_theme_stylebox_override(&"pressed", kit.box(p.accent.darkened(0.12) if lead else Color(p.accent, 0.3), STYLE.RADIUS))
	var ring := kit.box(clear, STYLE.RADIUS + 3, Color(p.text if lead else p.accent, 0.85), 2)
	ring.set_expand_margin_all(3 if lead else 0)
	b.add_theme_stylebox_override(&"focus", ring)

	var lines := VBoxContainer.new()
	lines.name = "Lines"
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.add_theme_constant_override(&"separation", 0)
	var name_size: int = [STYLE.SIZE_HEADING + 3, STYLE.SIZE_HEADING - 1, STYLE.SIZE_BODY][kind]
	lines.add_child(_line(title, name_size, ink, true))
	if subtitle != "" and kind != Kind.SMALL:
		var under := _line(subtitle, STYLE.SIZE_SMALL, Color(ink, 0.78) if lead else p.muted, false)
		under.name = "Subtitle"
		lines.add_child(under)
	b.add_child(lines)
	lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lines.offset_left = 20.0
	lines.offset_right = -16.0
	_enliven(b, lines, lead)
	_entries.append(b)
	return b


func _line(text: String, font_size: int, colour: Color, heavy: bool) -> Label:
	var l := STYLE.kit().label(text, font_size, colour, heavy)
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## The scoreboard's bar beside the entry, and the text gliding a little, while it is hovered or focused.
func _enliven(b: Button, lines: Control, lead: bool) -> void:
	var bar := ColorRect.new()
	bar.color = Color(0.04, 0.07, 0.1) if lead else STYLE.palette().accent
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.modulate.a = 0.0
	b.add_child(bar)
	bar.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	bar.offset_left = 8.0
	bar.offset_right = 11.0
	bar.offset_top = 11.0
	bar.offset_bottom = -11.0
	var light := func() -> void:
		var on := b.is_hovered() or b.has_focus()
		var tween := b.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_property(bar, ^"modulate:a", 1.0 if on else 0.0, 0.14)
		tween.tween_property(lines, ^"offset_left", 26.0 if on else 20.0, 0.16)
	for event: Signal in [b.mouse_entered, b.mouse_exited, b.focus_entered, b.focus_exited]:
		event.connect(light)
