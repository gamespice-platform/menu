extends RefCounted
## The start menu's look, shared by every page: the console palette, Inter, one size scale.
## Static helpers only; preload this file (it has no class_name, it ships in packs).

const KIT := preload("../core/gs_menu_kit.gd")
const PALETTE := preload("../core/gs_menu_palette.gd")
const THEMES := preload("../core/gs_menu_themes.gd")
const SWITCH := preload("../ui/gs_menu_switch.gd")

## The size scale. Use these and nothing else.
const SIZE_HERO := 44
const SIZE_TITLE := 28
const SIZE_HEADING := 19
const SIZE_BODY := 15
const SIZE_SMALL := 13
## Widest a page's column grows; pages may pass their own to [method page_body].
const COLUMN_WIDTH := 880.0
const CONTROL_HEIGHT := 42.0

static var _kit: GSMenuKit = null
static var _theme: Theme = null


## Centres its children in a column no wider than [member max_width].
class Column extends Container:
	var max_width: float = 880.0

	func _get_minimum_size() -> Vector2:
		var m := Vector2.ZERO
		for c in get_children():
			var child := c as Control
			if child != null and child.visible:
				m = m.max(child.get_combined_minimum_size())
		return m

	func _notification(what: int) -> void:
		if what != NOTIFICATION_SORT_CHILDREN:
			return
		var w := size.x if max_width <= 0.0 else minf(size.x, max_width)
		for c in get_children():
			var child := c as Control
			if child != null and child.visible:
				fit_child_in_rect(child, Rect2(floorf((size.x - w) * 0.5), 0.0, w, size.y))


static func palette() -> GSMenuPalette:
	return kit().palette


static func kit() -> GSMenuKit:
	if _kit == null:
		_kit = KIT.new(PALETTE.from_dictionary(THEMES.STOCK[0]))
		_kit.size_title = SIZE_TITLE
		_kit.size_heading = SIZE_HEADING
		_kit.size_body = SIZE_BODY
		_kit.size_small = SIZE_SMALL
	return _kit


## The theme the start menu root wears; pages under it inherit it.
static func theme() -> Theme:
	if _theme == null:
		_theme = kit().theme()
		_theme.default_font_size = SIZE_BODY
		for type: StringName in [&"Button", &"OptionButton", &"LineEdit", &"PopupMenu", &"CheckBox"]:
			_theme.set_font_size(&"font_size", type, SIZE_BODY)
	return _theme


## [param level] 0 hero, 1 title, 2 heading, 3 small section caps.
static func heading(text: String, level: int = 2) -> Label:
	if level >= 3:
		return kit().label(text.to_upper(), SIZE_SMALL, palette().accent, true)
	var sizes: Array[int] = [SIZE_HERO, SIZE_TITLE, SIZE_HEADING]
	var l := kit().label(text, sizes[clampi(level, 0, 2)], palette().text, true)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(1, 0)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


## A wrapping paragraph.
static func text(body: String, muted: bool = false) -> Label:
	return kit().paragraph(body, SIZE_SMALL if muted else SIZE_BODY, palette().muted if muted else palette().text)


static func button(label: String, primary: bool = false) -> Button:
	var b := kit().primary_button(label) if primary else kit().secondary_button(label)
	b.custom_minimum_size = Vector2(120, CONTROL_HEIGHT)
	b.add_theme_font_size_override(&"font_size", SIZE_BODY)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return b


static func line_edit(placeholder: String = "", value: String = "", secret: bool = false) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.text = value
	e.secret = secret
	e.custom_minimum_size = Vector2(0, CONTROL_HEIGHT)
	return e


## [param choices] are strings, or {value,label} dictionaries; the value is the item metadata.
static func option(choices: Array, selected: Variant = null) -> OptionButton:
	var o := OptionButton.new()
	o.custom_minimum_size = Vector2(0, CONTROL_HEIGHT)
	o.fit_to_longest_item = false
	o.clip_text = true
	for c: Variant in choices:
		var value: Variant = c
		var label := str(c)
		if c is Dictionary:
			var d: Dictionary = c
			value = d.get("value", d.get("id", ""))
			label = str(d.get("label", d.get("name", value)))
		o.add_item(label)
		o.set_item_metadata(o.item_count - 1, value)
		if selected != null and str(value) == str(selected):
			o.select(o.item_count - 1)
	return o


## The value of the chosen item of an [method option], or [param fallback].
static func option_value(o: OptionButton, fallback: Variant = "") -> Variant:
	return fallback if o.selected < 0 else o.get_item_metadata(o.selected)


## An on/off switch (toggle mode button: `toggled`, `button_pressed`).
static func toggle(on: bool = false) -> Button:
	var s: Button = SWITCH.new(kit())
	s.set_pressed_no_signal(on)
	return s


static func spin(value: float, min_value: float, max_value: float, step: float = 1.0) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = min_value
	s.max_value = max_value
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(0, CONTROL_HEIGHT)
	return s


## A labelled form row; on a narrow window the control wraps under its label.
static func field(label: String, control: Control, hint: String = "") -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 2)
	var row := HFlowContainer.new()
	row.add_theme_constant_override(&"h_separation", 16)
	row.add_theme_constant_override(&"v_separation", 4)
	var l := kit().label(label, SIZE_BODY, palette().text)
	l.custom_minimum_size = Vector2(220, CONTROL_HEIGHT)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(l)
	if control.custom_minimum_size.x < 240.0 and not (control is BaseButton and (control as BaseButton).toggle_mode):
		control.custom_minimum_size.x = 240.0
		control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)
	box.add_child(row)
	if hint != "":
		box.add_child(text(hint, true))
	return box


## A rounded panel with an optional section title. Add rows to [method card_body].
static func card(title: String = "") -> PanelContainer:
	var c := PanelContainer.new()
	c.add_theme_stylebox_override(&"panel", kit().box(
		Color(palette().surface, 0.82), 12, palette().line, 1, Vector4(20, 16, 20, 16)))
	var v := VBoxContainer.new()
	v.name = "Body"
	v.add_theme_constant_override(&"separation", 10)
	c.add_child(v)
	if title != "":
		v.add_child(heading(title, 3))
	return c


static func card_body(c: PanelContainer) -> VBoxContainer:
	return c.get_node(^"Body") as VBoxContainer


static func status_line() -> Label:
	var l := text("", true)
	l.visible = false
	return l


## [param kind]: info, good, warn, error, busy. An empty message hides the line.
static func set_status(line: Label, message: String, kind: String = "info") -> void:
	var p := palette()
	var colour := p.muted
	match kind:
		"good":
			colour = Color(0.40, 0.84, 0.55)
		"warn":
			colour = p.warn
		"error":
			colour = p.danger
		"busy":
			colour = p.accent
	line.add_theme_color_override(&"font_color", colour)
	line.text = message
	line.visible = message != ""


## Gives a page a full-size scroll with a centred column, and returns the column to fill.
static func page_body(page: Control, max_width: float = COLUMN_WIDTH) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	page.add_child(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column := Column.new()
	column.max_width = max_width
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(column)
	var v := VBoxContainer.new()
	v.add_theme_constant_override(&"separation", 14)
	column.add_child(v)
	return v


## A row of chips, one lit; [param on_pick] is called with the index.
static func tabs(names: PackedStringArray, on_pick: Callable, selected: int = 0) -> HFlowContainer:
	var row := HFlowContainer.new()
	var group := ButtonGroup.new()
	for i in names.size():
		var b := Button.new()
		b.text = names[i]
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size = Vector2(96, 36)
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.set_pressed_no_signal(i == selected)
		b.pressed.connect(on_pick.bind(i))
		row.add_child(b)
	return row
