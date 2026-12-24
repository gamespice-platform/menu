class_name GSMenuScreenChrome
extends RefCounted

## The pieces of [GSMenuScreen] only a theme with a header bar or dense rows draws. Split out to keep the screen under the size cap.


## The sidebar's header-bar form ([member GSMenuPalette.header_bar]): the console's one toolbar,
## a small accent title and the actions over a row of page chips. Same node names as [method GSMenuScreen._sidebar].
static func toolbar(screen: GSMenuScreen) -> Control:
	var kit := screen.kit
	var narrow := screen._narrow
	var p := kit.palette
	var bar := PanelContainer.new()
	var s := kit.box(Color(0, 0, 0, 0), 0, Color(0, 0, 0, 0), 0, Vector4(16, 12, 14, 10))
	s.border_color = p.line
	s.border_width_bottom = 1
	bar.add_theme_stylebox_override(&"panel", s)
	var col := VBoxContainer.new()
	col.name = "Sidebar"
	col.add_theme_constant_override(&"separation", 10)
	bar.add_child(col)
	var flame := kit.flame_strip()
	if flame != null:
		col.add_child(flame)

	var top := HBoxContainer.new()
	top.add_theme_constant_override(&"separation", 10)
	col.add_child(top)
	var brand := screen.heading
	if brand == "":
		brand = screen.config.brand_name if screen.config.brand_name != "" else "Menu"
	var heading := kit.label(brand, kit.size_body + 3, p.text, true)
	heading.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(heading)
	var sub := kit.label(screen.subtitle, kit.size_small, p.dim)
	screen._subtitle = sub
	sub.visible = screen.subtitle != "" and not narrow
	sub.clip_text = true
	sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sub)

	var actions_row := HFlowContainer.new()
	actions_row.alignment = FlowContainer.ALIGNMENT_END
	actions_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions_row.size_flags_stretch_ratio = 2.0
	actions_row.add_theme_constant_override(&"h_separation", 4)
	screen._add_action_buttons(actions_row)
	var resume := kit.nav_button(screen.close_text, null)
	screen._resume = resume
	resume.name = "Resume"
	resume.pressed.connect(screen.close)
	resume.visible = not narrow
	# The one solid button on the bar: filled accent, dark ink.
	var ink := Color(0.04, 0.07, 0.1)
	for state in [&"normal", &"hover", &"pressed"]:
		var fill: Color = p.accent if state == &"normal" else p.accent.lightened(0.18)
		resume.add_theme_stylebox_override(state, kit.box(fill, GSMenuKit.GHOST_RADIUS, Color(0, 0, 0, 0), 0, Vector4(18, 4, 18, 4)))
	for state in [&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color"]:
		resume.add_theme_color_override(state, ink)
	resume.add_theme_font_override(&"font", kit.bold())
	actions_row.add_child(resume)
	if narrow:
		col.add_child(actions_row)
	else:
		top.add_child(actions_row)

	var tabs := HFlowContainer.new()
	tabs.name = "Pages"
	tabs.add_theme_constant_override(&"h_separation", 4)
	col.add_child(tabs)
	return bar


## [param content] on a plate that washes under the mouse, as a console line does.
static func hover_wrap(kit: GSMenuKit, content: Control) -> PanelContainer:
	var plate := PanelContainer.new()
	plate.mouse_filter = Control.MOUSE_FILTER_PASS
	var rest := kit.box(Color(0, 0, 0, 0), 0)
	var hot := kit.box(kit.palette.card_hover, 0)
	plate.add_theme_stylebox_override(&"panel", rest)
	plate.mouse_entered.connect(func() -> void: plate.add_theme_stylebox_override(&"panel", hot))
	plate.mouse_exited.connect(func() -> void: plate.add_theme_stylebox_override(&"panel", rest))
	plate.add_child(content)
	return plate
