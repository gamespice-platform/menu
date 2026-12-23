extends Control
## The home page: the game's name and one entry for every registered page, then Exit (not on web).

const STYLE := preload("../gs_start_style.gd")
const COLUMN := 460.0

var menu: Control = null

var _name: Label = null
var _list: VBoxContainer = null
var _head: VBoxContainer = null


func _ready() -> void:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	add_child(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override(&"separation", 18)
	scroll.add_child(v)
	_head = VBoxContainer.new()
	_name = STYLE.heading("", 0)
	_head.add_child(_name)
	v.add_child(_head)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override(&"separation", 8)
	v.add_child(_list)
	resized.connect(_fit)
	refresh()
	_fit()


func refresh() -> void:
	if _list == null or menu == null:
		return
	var context: Dictionary = menu.get(&"context")
	_name.text = str(context.get("game_name", "GameSpice"))
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	var pages: Array[Dictionary] = menu.call(&"page_list")
	for row in pages:
		var id: String = row.id
		var entry := _entry(str(row.title), str(row.subtitle))
		entry.pressed.connect(func() -> void: menu.call(&"open_page", id, {}))
		_list.add_child(entry)
	if not bool(menu.call(&"is_web")):
		var exit := _entry("Exit", "")
		exit.pressed.connect(func() -> void: menu.call(&"request_exit"))
		_list.add_child(exit)


func on_shown(_args: Dictionary) -> void:
	if _list == null:
		return
	var delay := 0.0
	for c: Control in _list.get_children():
		c.modulate.a = 0.0
		var tween := c.create_tween()
		tween.tween_interval(delay)
		tween.tween_property(c, ^"modulate:a", 1.0, 0.18)
		delay += 0.035
	_focus_first.call_deferred()


## Deferred, and looked up only then: a refresh in the same frame replaces the entries.
func _focus_first() -> void:
	if is_visible_in_tree() and _list.get_child_count() > 0:
		(_list.get_child(0) as Control).grab_focus()


func _fit() -> void:
	var width := minf(COLUMN, size.x)
	_list.custom_minimum_size.x = width
	_list.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_head.custom_minimum_size.x = width
	_head.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_name.add_theme_font_size_override(&"font_size", STYLE.SIZE_HERO if size.y >= 560.0 and size.x >= 520.0 else STYLE.SIZE_TITLE)


## A wide row: the title, a muted line under it, an accent edge that lights on hover.
func _entry(title: String, subtitle: String) -> Button:
	var kit := STYLE.kit()
	var p := STYLE.palette()
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 62 if subtitle != "" else 48)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var rest := kit.box(Color(p.surface, 0.72), 10, p.line, 1)
	var lit := kit.box(Color(p.accent, 0.16), 10, Color(p.accent, 0.55), 1)
	lit.border_width_left = 4
	b.add_theme_stylebox_override(&"normal", rest)
	for state: StringName in [&"hover", &"pressed", &"focus"]:
		b.add_theme_stylebox_override(state, lit)
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.add_theme_constant_override(&"separation", 0)
	for pair: Array in [[title, STYLE.SIZE_HEADING, p.text, true], [subtitle, STYLE.SIZE_SMALL, p.muted, false]]:
		if str(pair[0]) == "":
			continue
		var l := kit.label(pair[0], pair[1], pair[2], pair[3])
		l.clip_text = true
		lines.add_child(l)
	b.add_child(lines)
	lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lines.offset_left = 20.0
	lines.offset_right = -12.0
	return b
