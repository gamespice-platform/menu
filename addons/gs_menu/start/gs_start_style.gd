extends RefCounted
## The start menu's look, shared by every page: the console palette, Inter, one size scale.
## Static helpers only; preload this file (it has no class_name, it ships in packs).

const KIT := preload("../core/gs_menu_kit.gd")
const THEMES := preload("../core/gs_menu_themes.gd")
const SWITCH := preload("../ui/gs_menu_switch.gd")
const SCROLL := preload("gs_start_scroll.gd")

## The size scale. Use these and nothing else.
const SIZE_HERO := 44
const SIZE_TITLE := 28
const SIZE_HEADING := 19
const SIZE_BODY := 15
const SIZE_SMALL := 13
## Widest a page's column grows; pages may pass their own to [method page_body].
const COLUMN_WIDTH := 880.0
const CONTROL_HEIGHT := 42.0
## One corner for buttons, fields and rows; panels are a little rounder.
const RADIUS := 8
const PANEL_RADIUS := 10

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
		_kit = KIT.new(THEMES.stock().named(&"console"))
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
		_style_controls(_theme)
	return _theme


## What the menu kit leaves in the engine's own grey: number fields, check boxes, links, thin scroll bars.
static func _style_controls(t: Theme) -> void:
	var p := palette()
	var none := Color(0, 0, 0, 0)
	for which: String in ["up", "down"]:
		t.set_color(which + "_icon_modulate", &"SpinBox", p.muted)
		t.set_color(which + "_hover_icon_modulate", &"SpinBox", p.accent)
		t.set_color(which + "_pressed_icon_modulate", &"SpinBox", p.text)
		t.set_color(which + "_disabled_icon_modulate", &"SpinBox", p.dim)
		t.set_stylebox(which + "_background_hovered", &"SpinBox", kit().box(p.accent_wash(), 4))
		t.set_stylebox(which + "_background_pressed", &"SpinBox", kit().box(Color(p.accent, 0.25), 4))
	t.set_constant(&"buttons_width", &"SpinBox", 24)
	t.set_constant(&"field_and_buttons_separation", &"SpinBox", 4)
	t.set_color(&"font_color", &"CheckBox", p.text)
	t.set_color(&"font_color", &"LinkButton", p.accent)
	t.set_color(&"font_hover_color", &"LinkButton", p.accent.lightened(0.25))
	t.set_color(&"font_focus_color", &"LinkButton", p.accent.lightened(0.25))
	t.set_stylebox(&"focus", &"LinkButton", kit().box(none, 4, Color(p.accent, 0.7), 1))
	t.set_color(&"font_placeholder_color", &"LineEdit", p.dim.lerp(p.muted, 0.5))
	t.set_color(&"font_disabled_color", &"Button", p.dim)
	for state: StringName in [&"grabber", &"grabber_highlight", &"grabber_pressed"]:
		var lit := 0.16 if state == &"grabber" else 0.34
		t.set_stylebox(state, &"VScrollBar", kit().box(Color(p.text, lit), 3, none, 0, Vector4(3, 0, 3, 0)))
	t.set_stylebox(&"scroll", &"VScrollBar", kit().box(none, 3, none, 0, Vector4(3, 0, 3, 0)))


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
	var p := palette()
	for state: StringName in [&"normal", &"hover", &"pressed", &"focus"]:
		(b.get_theme_stylebox(state) as StyleBoxFlat).set_corner_radius_all(RADIUS)
	if not primary:
		# Over the game's picture a clear button cannot be read.
		(b.get_theme_stylebox(&"normal") as StyleBoxFlat).bg_color = Color(p.surface, 0.78)
	b.add_theme_stylebox_override(&"disabled", kit().box(Color(p.surface, 0.5), RADIUS, p.line, 1, Vector4(14, 4, 14, 4)))
	b.add_theme_color_override(&"font_disabled_color", p.dim)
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


## A control that keeps its own size in a form row. A drop-down is a toggle-mode button too, but it is a field.
static func _is_switch(control: Control) -> bool:
	return control is BaseButton and (control as BaseButton).toggle_mode and not (control is OptionButton)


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
	if control.custom_minimum_size.x < 240.0 and not _is_switch(control):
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
	var look := kit().box(Color(palette().surface, 0.88), PANEL_RADIUS, palette().line, 1, Vector4(20, 16, 20, 16))
	look.shadow_color = Color(0, 0, 0, 0.3)
	look.shadow_size = 10
	c.add_theme_stylebox_override(&"panel", look)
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
	var scroll := SCROLL.new()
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


## A small on/off button that shows its state by its fill: filters, tabs (`toggled`, `button_pressed`).
static func chip(label: String, on: bool = false) -> Button:
	var p := palette()
	var b := Button.new()
	b.text = label
	b.toggle_mode = true
	b.custom_minimum_size = Vector2(0, 36)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var pad := Vector4(14, 4, 14, 4)
	b.add_theme_stylebox_override(&"normal", kit().box(Color(p.surface, 0.78), RADIUS, p.line, 1, pad))
	b.add_theme_stylebox_override(&"hover", kit().box(Color(p.card_hover, 0.95), RADIUS, Color(p.accent, 0.5), 1, pad))
	b.add_theme_stylebox_override(&"pressed", kit().box(Color(p.surface, 0.9).blend(Color(p.accent, 0.22)), RADIUS, Color(p.accent, 0.7), 1, pad))
	b.add_theme_stylebox_override(&"hover_pressed", kit().box(Color(p.surface, 0.9).blend(Color(p.accent, 0.32)), RADIUS, p.accent, 1, pad))
	b.add_theme_stylebox_override(&"focus", kit().focus_ring(0.8))
	b.add_theme_color_override(&"font_color", p.muted)
	for state: StringName in [&"font_pressed_color", &"font_hover_color", &"font_hover_pressed_color", &"font_focus_color"]:
		b.add_theme_color_override(state, p.text)
	b.set_pressed_no_signal(on)
	return b


## A thin line between groups.
static func hairline() -> ColorRect:
	var line := ColorRect.new()
	line.color = palette().line
	line.custom_minimum_size = Vector2(0, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


## A card that says there is nothing here and, in one line, why or what to do.
static func empty_state(title: String, body: String) -> PanelContainer:
	var c := card()
	var v := card_body(c)
	v.add_theme_constant_override(&"separation", 4)
	v.add_child(GSMenuKit.gap(16))
	for l: Label in [heading(title, 2), text(body, true)]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	v.add_child(GSMenuKit.gap(16))
	return c


## A row of chips, one lit; [param on_pick] is called with the index.
static func tabs(names: PackedStringArray, on_pick: Callable, selected: int = 0) -> HFlowContainer:
	var row := HFlowContainer.new()
	row.add_theme_constant_override(&"h_separation", 6)
	row.add_theme_constant_override(&"v_separation", 6)
	var group := ButtonGroup.new()
	for i in names.size():
		var b := chip(names[i], i == selected)
		b.button_group = group
		b.custom_minimum_size.x = 96.0
		b.pressed.connect(on_pick.bind(i))
		row.add_child(b)
	return row
