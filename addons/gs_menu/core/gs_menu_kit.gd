class_name GSMenuKit
extends RefCounted

## How a menu looks: one palette, one [Theme], and the pieces every screen is assembled from. Example: docs/examples.md.
## Everything is a StyleBoxFlat and a colour (no texture, no font file) so a pack stays small. An instance rebuilt on a theme change, not static colours,
## because static palettes would be shared by a server and a client in one process. See [method GSMenuScreen.restyle].

var palette: GSMenuPalette = null

## The face everything is set in. Null is the engine's own.
var font: Font = null

## How heavy [method bold] is when it synthesises from [member font]. A font file would be
## the first binary in a pack that is not a map, for a weight the engine can make.
var embolden: float = 0.7

## A real bold face, when the game has one. Overrides the synthesised one.
var bold_font: Font = null

var radius: int = 14
var radius_small: int = 9

var size_title: int = 26
var size_heading: int = 19
var size_body: int = 15
var size_small: int = 13

var _bold: Font = null
var _mono: Font = null

## The UI face of the console look: gs-core's Inter. Loaded by path, so an older gs-core without it still runs.
const UI_FONT_PATH := "res://addons/gs_core/fonts/InterVariable.ttf"
static var _ui_faces: Dictionary[int, Font] = {}

## Monospace faces, tried in order, for a theme that asks for them ([member GSMenuPalette.mono]).
const MONO_FACES: PackedStringArray = ["JetBrains Mono", "Fira Code", "Cascadia Mono", "Consolas", "DejaVu Sans Mono", "Menlo", "monospace"]

## The corner of a ghost button and a field, and of a solid button, in the console look.
const GHOST_RADIUS := 8
const PILL_RADIUS := 14


## Smallest height of a button or row, set by the menu on a touch screen; 0 leaves the desktop sizes.
var touch_target: int = 0


func _init(p_palette: GSMenuPalette = null) -> void:
	palette = p_palette if p_palette != null else GSMenuPalette.new()


## A kit like this one in another palette: same sizes and fonts.
func with_palette(p: GSMenuPalette) -> GSMenuKit:
	var k := GSMenuKit.new(p)
	k.font = font
	k.embolden = embolden
	k.bold_font = bold_font
	k.radius = radius
	k.touch_target = touch_target
	k.radius_small = radius_small
	k.size_title = size_title
	k.size_heading = size_heading
	k.size_body = size_body
	k.size_small = size_small
	return k


## Whether the palette is the console's flat look. See [member GSMenuPalette.ghost].
func ghost() -> bool:
	return palette.is_ghost()


## Whether pages sit in a top toolbar. See [member GSMenuPalette.header_bar].
func header_bar() -> bool:
	return palette.header_bar >= 0.5


## Whether rows are compact hairline rows. See [member GSMenuPalette.dense].
func dense() -> bool:
	return palette.dense >= 0.5


## The window's corner radius: the theme's, else [member radius].
func corner() -> int:
	return int(palette.corner) if palette.corner >= 0.0 else radius


## The body text size in this theme: one smaller when dense.
func body_size() -> int:
	return size_body - 1 if dense() else size_body


## A card's left and right inset.
func card_pad_x() -> int:
	return 8 if dense() else 18


## The table face: monospace where the palette asks for it, else the base face.
func table_font() -> Font:
	return _mono_font() if palette.mono >= 0.5 else base_font()


## The monospace system face. One object, made on first use.
func _mono_font() -> Font:
	if _mono == null:
		var f := SystemFont.new()
		f.font_names = MONO_FACES
		f.fallbacks = [font if font != null else ThemeDB.fallback_font]  # perf-lint: allow alloc made once, cached in _mono
		_mono = f
	return _mono


## Inter at [param weight] with even-width digits, or null where gs-core has no font.
static func ui_face(weight: int) -> Font:
	if _ui_faces.has(weight):
		return _ui_faces[weight]
	var file: Font = null
	if ResourceLoader.exists(UI_FONT_PATH):
		file = load(UI_FONT_PATH) as Font
	elif FileAccess.file_exists(UI_FONT_PATH):
		var raw := FontFile.new()
		if raw.load_dynamic_font(UI_FONT_PATH) == OK:
			file = raw
	var face: FontVariation = null
	if file != null:
		face = FontVariation.new()
		face.base_font = file
		var server := TextServerManager.get_primary_interface()
		face.variation_opentype = {server.name_to_tag("wght"): weight}  # perf-lint: allow alloc made once per weight, cached in _ui_faces
		face.opentype_features = {server.name_to_tag("tnum"): 1}  # perf-lint: allow alloc made once per weight, cached in _ui_faces
	_ui_faces[weight] = face
	return face


func base_font() -> Font:
	if font != null:
		return font
	if palette.mono >= 0.5:
		return _mono_font()
	var face: Font = ui_face(400) if ghost() else null
	return face if face != null else ThemeDB.fallback_font


func bold() -> Font:
	if bold_font != null:
		return bold_font
	# A real semibold where the face has one; emboldening smears it.
	if font == null and ghost() and palette.mono < 0.5 and ui_face(600) != null:
		return ui_face(600)
	if _bold == null:
		var v := FontVariation.new()
		v.base_font = base_font()
		v.variation_embolden = embolden
		_bold = v
	return _bold


# hot-script: menu runs when a screen is built or refreshed. Per-tick work here: WRITE IT IN RUST.
func box(
	fill: Color, p_radius: int = -1, border: Color = Color(0, 0, 0, 0), border_width: int = 0,
	pad: Vector4 = Vector4(0, 0, 0, 0)
) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.set_corner_radius_all(radius if p_radius < 0 else p_radius)
	s.corner_detail = 6
	s.anti_aliasing = true
	if border_width > 0:
		s.border_color = border
		s.set_border_width_all(border_width)
	s.content_margin_left = pad.x
	s.content_margin_top = pad.y
	s.content_margin_right = pad.z
	s.content_margin_bottom = pad.w
	return s


## The big card a menu sits on: rounded, bordered faintly, and lifted off the game by a soft
## shadow rather than by a heavy outline.
func surface_box() -> StyleBoxFlat:
	var s: StyleBoxFlat = null
	if ghost():
		s = box(palette.surface, corner(), palette.line, 1)
		s.border_width_bottom = 2
		s.shadow_color = Color(0, 0, 0, 0.45)
		s.shadow_size = 18
		return s
	s = box(palette.surface, corner() + 4, palette.line, 1)
	s.shadow_color = Color(0, 0, 0, 0.45)
	s.shadow_size = 28
	s.shadow_offset = Vector2(0, 10)
	return s


## The ring a focused control wears, for keyboard and gamepad players. [param alpha] is its
## strength in a flat theme; a theme with [member GSMenuPalette.glow] draws it at full strength,
## set outside the control so it does not cover a filled button's edge.
func focus_ring(alpha: float = 0.7) -> StyleBoxFlat:
	var g := palette.glow
	var out := roundi(3.0 * g)
	var s := box(Color(0, 0, 0, 0), radius_small + out, Color(palette.accent, lerpf(alpha, 1.0, g)), 2)
	s.set_expand_margin_all(out)
	return s


## A thin bar in the theme's flame gradient ([method GSMenuPalette.flame]), or null when the
## theme has none. [param height] in pixels.
func flame_strip(height: int = 3) -> Control:
	var stops := palette.flame()
	if stops.is_empty():
		return null
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	g.colors = stops
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 256
	tex.height = 1
	var strip := TextureRect.new()
	strip.name = "Flame"
	strip.texture = tex
	strip.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	strip.stretch_mode = TextureRect.STRETCH_SCALE
	strip.custom_minimum_size = Vector2(0, height)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return strip


## A fresh [Theme] every call, for gs-ui's reason: a Theme is mutable and shared.
func theme() -> Theme:
	var p := palette
	var t := Theme.new()
	t.default_font = base_font()
	t.default_font_size = body_size()

	t.set_color(&"font_color", &"Label", p.text)

	# Buttons: quiet by default, a wash of the accent on hover, the accent itself pressed.
	var pad := Vector4(16, 9, 16, 9)
	var wash := p.accent_wash()
	t.set_stylebox(&"normal", &"Button", box(p.card, radius_small, p.line, 1, pad))
	t.set_stylebox(&"hover", &"Button", box(p.card_hover, radius_small, Color(p.text, 0.12), 1, pad))
	t.set_stylebox(&"pressed", &"Button", box(wash, radius_small, p.accent, 1, pad))
	t.set_stylebox(&"hover_pressed", &"Button", box(wash, radius_small, p.accent, 1, pad))
	t.set_stylebox(&"disabled", &"Button", box(Color(p.text, 0.015), radius_small, p.line, 1, pad))
	t.set_stylebox(&"focus", &"Button", focus_ring())
	t.set_color(&"font_color", &"Button", p.text)
	t.set_color(&"font_hover_color", &"Button", p.text)
	t.set_color(&"font_pressed_color", &"Button", p.accent)
	t.set_color(&"font_hover_pressed_color", &"Button", p.accent)
	t.set_color(&"font_focus_color", &"Button", p.text)
	t.set_color(&"font_disabled_color", &"Button", p.dim)
	if ghost():
		_ghost_buttons(t)

	# A select box looks like a button with a caret: a well on a dark surface and a raised
	# field on a light one, because a dark wash over a light card reads as disabled.
	for state in [&"normal", &"hover", &"pressed", &"disabled", &"focus"]:
		t.set_stylebox(state, &"OptionButton", t.get_stylebox(state, &"Button"))
	var light := p.is_light()
	var field := Color(1, 1, 1, 0.85) if light else Color(0, 0, 0, 0.25)
	var field_hover := Color(1, 1, 1, 1.0) if light else Color(0, 0, 0, 0.32)
	var field_pad := Vector4(14, 8, 14, 8)
	t.set_stylebox(&"normal", &"OptionButton", box(field, radius_small, p.line, 1, field_pad))
	t.set_stylebox(&"hover", &"OptionButton", box(field_hover, radius_small, Color(p.text, 0.16), 1, field_pad))
	t.set_color(&"font_color", &"OptionButton", p.text)
	t.set_color(&"font_hover_color", &"OptionButton", p.text)
	t.set_color(&"font_pressed_color", &"OptionButton", p.accent)
	t.set_color(&"font_disabled_color", &"OptionButton", p.dim)
	t.set_constant(&"arrow_margin", &"OptionButton", 10)

	# A text field, for a game's own rows (a name, a server address).
	t.set_stylebox(&"normal", &"LineEdit", box(field, radius_small, p.line, 1, field_pad))
	t.set_stylebox(&"focus", &"LineEdit", focus_ring())
	t.set_stylebox(&"read_only", &"LineEdit", box(Color(p.text, 0.015), radius_small, p.line, 1, field_pad))
	if ghost():
		_ghost_fields(t, field_pad)
	t.set_color(&"font_color", &"LineEdit", p.text)
	t.set_color(&"font_placeholder_color", &"LineEdit", p.dim)
	t.set_color(&"caret_color", &"LineEdit", p.accent)
	t.set_color(&"selection_color", &"LineEdit", Color(p.accent, 0.3))

	# The list a select box opens.
	t.set_stylebox(&"panel", &"PopupMenu", box(Color(p.surface, 0.99), radius_small, Color(p.text, 0.1), 1, Vector4(6, 6, 6, 6)))
	t.set_stylebox(&"hover", &"PopupMenu", box(wash, 6))
	t.set_color(&"font_color", &"PopupMenu", p.text)
	t.set_color(&"font_hover_color", &"PopupMenu", p.accent)
	t.set_constant(&"v_separation", &"PopupMenu", 10)
	t.set_constant(&"item_start_padding", &"PopupMenu", 10)
	t.set_constant(&"item_end_padding", &"PopupMenu", 14)

	# Sliders: a thin rail, the filled part in the accent, a round grabber.
	var rail := box(Color(p.text, 0.09), 3)
	rail.content_margin_top = 3
	rail.content_margin_bottom = 3
	var filled := box(p.accent_deep, 3)
	filled.content_margin_top = 3
	filled.content_margin_bottom = 3
	t.set_stylebox(&"slider", &"HSlider", rail)
	t.set_stylebox(&"grabber_area", &"HSlider", filled)
	t.set_stylebox(&"grabber_area_highlight", &"HSlider", box(p.accent, 3))
	t.set_icon(&"grabber", &"HSlider", dot(16, p.text))
	t.set_icon(&"grabber_highlight", &"HSlider", dot(18, p.accent))
	t.set_icon(&"grabber_disabled", &"HSlider", dot(16, p.dim))

	# Scroll bars that stay out of the way.
	t.set_stylebox(&"scroll", &"VScrollBar", box(Color(0, 0, 0, 0), 4, Color(0, 0, 0, 0), 0, Vector4(3, 0, 3, 0)))
	t.set_stylebox(&"grabber", &"VScrollBar", box(Color(p.text, 0.12), 4))
	t.set_stylebox(&"grabber_highlight", &"VScrollBar", box(Color(p.text, 0.22), 4))
	t.set_stylebox(&"grabber_pressed", &"VScrollBar", box(p.accent_deep, 4))

	t.set_stylebox(&"panel", &"PanelContainer", box(Color(0, 0, 0, 0), 0))
	t.set_stylebox(&"separator", &"HSeparator", box(p.line, 0))
	t.set_constant(&"separation", &"HSeparator", 1)

	_tooltip(t)
	return t


## A settings row's own button is filled and edged, so it reads as a button where the theme's are bare.
func dress_row_button(b: Button, danger: bool) -> void:
	var p := palette
	var pad := Vector4(16, 6, 16, 6)
	var r := GHOST_RADIUS if ghost() else radius_small
	b.add_theme_stylebox_override(&"normal", box(Color(p.text, 0.14), r, Color(p.text, 0.26), 1, pad))
	b.add_theme_stylebox_override(&"hover", box(Color(p.text, 0.23), r, Color(p.text, 0.4), 1, pad))
	b.add_theme_color_override(&"font_color", p.danger if danger else p.text)


func _tooltip(t: Theme) -> void:
	var p := palette
	t.set_color(&"font_color", &"TooltipLabel", p.text)
	t.set_stylebox(&"panel", &"TooltipPanel", box(Color(p.surface, 0.98), 8, Color(p.text, 0.1), 1, Vector4(10, 6, 10, 6)))


## The console's buttons: no fill or edge until hovered, a wash of the accent pressed, muted text that lights on hover.
func _ghost_buttons(t: Theme) -> void:
	var p := palette
	var pad := Vector4(10, 4, 10, 4)
	var none := Color(0, 0, 0, 0)
	t.set_stylebox(&"normal", &"Button", box(none, GHOST_RADIUS, none, 1, pad))
	t.set_stylebox(&"hover", &"Button", box(p.card_hover, GHOST_RADIUS, none, 1, pad))
	t.set_stylebox(&"pressed", &"Button", box(Color(p.accent, 0.2), GHOST_RADIUS, Color(p.accent, 0.45), 1, pad))
	t.set_stylebox(&"hover_pressed", &"Button", box(Color(p.accent, 0.28), GHOST_RADIUS, Color(p.accent, 0.55), 1, pad))
	t.set_stylebox(&"disabled", &"Button", box(none, GHOST_RADIUS, none, 1, pad))
	t.set_stylebox(&"focus", &"Button", box(none, GHOST_RADIUS, Color(p.accent, 0.5), 1))
	t.set_color(&"font_color", &"Button", p.muted)
	t.set_color(&"font_hover_color", &"Button", p.text)
	t.set_color(&"font_focus_color", &"Button", p.text)
	t.set_color(&"font_hover_pressed_color", &"Button", p.accent.lightened(0.2))
	for state in [&"normal", &"hover", &"pressed", &"disabled", &"focus", &"hover_pressed"]:
		t.set_stylebox(state, &"OptionButton", t.get_stylebox(state, &"Button"))


## The console's input boxes: a dark well, a hairline edge, the accent on focus.
func _ghost_fields(t: Theme, pad: Vector4) -> void:
	var p := palette
	var well := Color(0, 0, 0, 0.28)
	for type in [&"OptionButton", &"LineEdit"]:
		t.set_stylebox(&"normal", type, box(well, GHOST_RADIUS, Color(1, 1, 1, 0.08), 1, pad))
	t.set_stylebox(&"hover", &"OptionButton", box(Color(0, 0, 0, 0.38), GHOST_RADIUS, Color(1, 1, 1, 0.14), 1, pad))
	t.set_stylebox(&"focus", &"LineEdit", box(well, GHOST_RADIUS, Color(p.accent, 0.7), 1, pad))


## A filled, anti-aliased circle, for a slider's grabber.
static func dot(diameter: int, colour: Color) -> ImageTexture:
	var img := Image.create(diameter, diameter, false, Image.FORMAT_RGBA8)
	var r := diameter * 0.5
	for y in range(diameter):
		for x in range(diameter):
			var d := Vector2(x + 0.5 - r, y + 0.5 - r).length()
			var a := clampf(r - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(colour.r, colour.g, colour.b, colour.a * a))
	return ImageTexture.create_from_image(img)


## A label. [param size] 0 is the body size; [param colour] transparent black is the text
## colour — sentinels rather than defaults, because a default argument cannot read the kit.
func label(text: String, size: int = 0, colour: Color = Color(0, 0, 0, 0), heavy: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override(&"font_size", size if size > 0 else body_size())
	l.add_theme_color_override(&"font_color", colour if colour.a > 0.0 else palette.text)
	if heavy:
		l.add_theme_font_override(&"font", bold())
	return l


## A paragraph that wraps inside whatever width it is given. Small and muted unless told.
func paragraph(text: String, size: int = 0, colour: Color = Color(0, 0, 0, 0)) -> Label:
	var l := label(text, size if size > 0 else size_small, colour if colour.a > 0.0 else palette.muted)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Without a minimum width a wrapping label in a container asks for nothing and is
	# squeezed to one character a line.
	l.custom_minimum_size = Vector2(1, 0)
	return l


## A key drawn as a key. [param text] is a binding's own spelling ("Ctrl", "F5", "Mouse 4").
func keycap(text: String, size: int = 0) -> PanelContainer:
	var cap := PanelContainer.new()
	var s := box(palette.keycap, 6, palette.keycap_edge, 1, Vector4(9, 3, 9, 4))
	s.border_width_bottom = 3
	cap.add_theme_stylebox_override(&"panel", s)
	var l := label(text, size if size > 0 else size_small, palette.text, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.add_child(l)
	return cap


## A rounded group of rows, with a little air between them.
func card() -> PanelContainer:
	var c := PanelContainer.new()
	if dense():
		c.add_theme_stylebox_override(&"panel", box(Color(0, 0, 0, 0), 0, Color(0, 0, 0, 0), 0, Vector4(card_pad_x(), 0, card_pad_x(), 0)))
		return c
	c.add_theme_stylebox_override(&"panel", box(palette.card, corner(), palette.line, 1, Vector4(card_pad_x(), 8, card_pad_x(), 8)))
	return c


## The section title over a card: small capitals in the accent.
func section(text: String) -> Label:
	return label(text.to_upper(), size_small - 1, palette.accent, true)


## The filled button: Resume, Save, Join.
func primary_button(text: String) -> Button:
	var p := palette
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, maxi(30 if dense() else 42, touch_target))
	var pad := Vector4(14, 4, 14, 4) if dense() else Vector4(16, 10, 16, 10)
	var none := Color(0, 0, 0, 0)
	var r := PILL_RADIUS if ghost() else radius_small
	var base := Color(p.accent, 0.92) if ghost() else p.accent_deep
	var normal := box(base, r, none, 0, pad)
	var hover := box(base.lightened(0.15 if ghost() else 0.12), r, none, 0, pad)
	# The glow is a shadow in the accent, so a flat theme (glow 0) draws exactly what it did.
	for pair in [[normal, 0.32], [hover, 0.5]]:
		var s: StyleBoxFlat = pair[0]
		s.shadow_color = Color(p.accent_deep, float(pair[1]) * p.glow)
		s.shadow_size = roundi(14.0 * p.glow)
		s.shadow_offset = Vector2(0, roundi(3.0 * p.glow))
	b.add_theme_stylebox_override(&"normal", normal)
	b.add_theme_stylebox_override(&"hover", hover)
	b.add_theme_stylebox_override(&"pressed", box(p.accent.darkened(0.15) if ghost() else p.accent, r, none, 0, pad))
	b.add_theme_stylebox_override(&"focus", focus_ring(0.8))
	var ink := Color(0.04, 0.07, 0.1) if ghost() else GSMenuPalette.ink_on(p.accent_deep)
	b.add_theme_color_override(&"font_color", ink)
	b.add_theme_color_override(&"font_hover_color", ink)
	b.add_theme_color_override(&"font_pressed_color", GSMenuPalette.ink_on(p.accent))
	b.add_theme_color_override(&"font_focus_color", ink)
	b.add_theme_font_override(&"font", bold())
	return b


## The outlined button beside a filled one: Random next to Done.
func secondary_button(text: String) -> Button:
	var p := palette
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, maxi(30 if dense() else 42, touch_target))
	var pad := Vector4(14, 4, 14, 4) if dense() else Vector4(16, 10, 16, 10)
	var rs := GHOST_RADIUS if ghost() else radius_small
	b.add_theme_stylebox_override(&"normal", box(Color(0, 0, 0, 0) if ghost() else p.card, rs, p.line, 1, pad))
	b.add_theme_stylebox_override(&"hover", box(p.card_hover, rs, p.accent, 1, pad))
	b.add_theme_stylebox_override(&"pressed", box(p.accent_wash(), rs, p.accent, 1, pad))
	b.add_theme_stylebox_override(&"focus", focus_ring(0.8))
	for c in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color"]:
		b.add_theme_color_override(c, p.text)
	b.add_theme_font_override(&"font", bold())
	return b


## A sidebar entry. With a [param group] it is a page tab that stays lit; without, an
## action (Help, Leave).
func nav_button(text: String, group: ButtonGroup = null) -> Button:
	var p := palette
	if header_bar():
		return _chip_button(text, group)
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, maxi(38, touch_target))
	b.focus_mode = Control.FOCUS_ALL
	if group != null:
		b.toggle_mode = true
		b.button_group = group

	var pad := Vector4(14, 8, 12, 8)
	var none := Color(0, 0, 0, 0)
	var selected := box(p.accent_wash(), radius_small, none, 0, pad)
	selected.border_color = p.accent
	selected.border_width_left = 3
	b.add_theme_stylebox_override(&"normal", box(none, radius_small, none, 0, pad))
	b.add_theme_stylebox_override(&"hover", box(p.card_hover, radius_small, none, 0, pad))
	b.add_theme_stylebox_override(&"pressed", selected)
	b.add_theme_stylebox_override(&"hover_pressed", selected)
	b.add_theme_color_override(&"font_color", p.muted)
	b.add_theme_color_override(&"font_hover_color", p.text)
	b.add_theme_color_override(&"font_focus_color", p.text)
	return b


## A toolbar chip, the console's level tabs: clear at rest, a wash and edge of the accent when chosen.
func _chip_button(text: String, group: ButtonGroup) -> Button:
	var p := palette
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, maxi(30, touch_target))
	b.focus_mode = Control.FOCUS_ALL
	if group != null:
		b.toggle_mode = true
		b.button_group = group
	var pad := Vector4(12, 4, 12, 4)
	var none := Color(0, 0, 0, 0)
	var selected := box(Color(p.accent, 0.18), GHOST_RADIUS, none, 1, pad)
	b.add_theme_stylebox_override(&"normal", box(none, GHOST_RADIUS, none, 1, pad))
	b.add_theme_stylebox_override(&"hover", box(p.card_hover, GHOST_RADIUS, none, 1, pad))
	b.add_theme_stylebox_override(&"pressed", selected)
	b.add_theme_stylebox_override(&"hover_pressed", selected)
	b.add_theme_stylebox_override(&"focus", box(none, GHOST_RADIUS, Color(p.accent, 0.6), 1))
	b.add_theme_color_override(&"font_color", p.muted)
	b.add_theme_color_override(&"font_hover_color", p.text)
	b.add_theme_color_override(&"font_focus_color", p.text)
	b.add_theme_color_override(&"font_pressed_color", p.accent.lightened(0.2))
	b.add_theme_color_override(&"font_hover_pressed_color", p.accent.lightened(0.2))
	b.add_theme_font_size_override(&"font_size", size_small)
	return b


## An empty block [param height] tall.
static func gap(height: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, height)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## The game behind an open menu, softened and dimmed. [param strength] scales the dim.
## A blur where the renderer has screen mipmaps and a plain dim where it does not (the shader
## falls back on its own, so there is one code path).
func backdrop(strength: float = 1.0) -> ColorRect:
	var tint := Color(palette.backdrop, clampf(palette.backdrop.a * strength, 0.0, 1.0))
	var back := ColorRect.new()
	back.name = "Backdrop"
	back.color = tint
	fill_parent(back)
	back.mouse_filter = Control.MOUSE_FILTER_STOP

	var mat := ShaderMaterial.new()
	mat.shader = _backdrop_shader()
	mat.set_shader_parameter(&"tint", tint)
	back.material = mat
	return back


static var _shader: Shader = null


## Drops the shared backdrop shader so a process can exit without leaking it.
static func clear_cache() -> void:
	_shader = null


static func _backdrop_shader() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = """
shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(0.02, 0.03, 0.05, 0.62);
void fragment() {
	vec3 c = textureLod(screen, SCREEN_UV, 3.0).rgb;
	COLOR = vec4(mix(c, tint.rgb, tint.a), 1.0);
}
"""
	return _shader


## A [Control] sized by its parent's rectangle, every offset set explicitly — the trap
## gs-ui's notes have paid for seven times: an anchor set on a Control with no rectangle
## yet keeps a zero size.
static func fill_parent(c: Control) -> void:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## Takes every child off [param node] now, and frees them later: `queue_free` alone leaves them in
## the tree until frame end, so a page rebuilt in the same frame is drawn and measured with both sets.
static func clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()
