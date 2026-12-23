extends RefCounted
## One Workshop pack's page: art, facts, description and credits.

const STYLE := preload("gs_start_style.gd")
const API := preload("gs_start_api.gd")
const AVATAR := 48.0


static func fill(into: VBoxContainer, host: Node, menu: Object, item: Dictionary, credits: Array[Dictionary], subscribe: Button, pictures: Dictionary) -> void:
	var head := HFlowContainer.new()
	head.add_theme_constant_override(&"h_separation", 20)
	head.add_theme_constant_override(&"v_separation", 12)
	into.add_child(head)
	var art := API.frame(Vector2(360, 220))
	head.add_child(art)
	API.picture(host, menu, API.string_of(item, "image"), art, pictures)

	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 300.0
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_theme_constant_override(&"separation", 8)
	head.add_child(side)
	side.add_child(STYLE.heading(API.string_of(item, "name"), 1))
	var owner_row: Variant = item.get("owner")
	var owner_name := API.string_of(owner_row, "name") if owner_row is Dictionary else ""
	if owner_name != "":
		side.add_child(STYLE.text("by " + owner_name + ("  |  Official" if item.get("official") == true else "")))
	side.add_child(STYLE.text(_facts(item), true))
	var actions := HFlowContainer.new()
	actions.add_theme_constant_override(&"h_separation", 10)
	side.add_child(actions)
	actions.add_child(subscribe)
	var web_url := API.string_of(item, "webUrl")
	if web_url != "":
		var web := STYLE.button("Open on website")
		web.pressed.connect(func() -> void: API.open_link(menu, web_url))
		actions.add_child(web)
	if item.get("runsCode") == true:
		var warning := STYLE.text("This pack runs code in your game. Subscribe only if you trust its author.")
		warning.add_theme_color_override(&"font_color", STYLE.palette().warn)
		side.add_child(warning)

	var body_text := API.string_of(item, "body")
	if body_text == "":
		body_text = API.string_of(item, "summary")
	if body_text != "":
		var about := STYLE.card("About")
		STYLE.card_body(about).add_child(STYLE.text(body_text))
		into.add_child(about)

	var games := PackedStringArray()
	for game in API.rows_of(item, "games"):
		games.append(API.string_of(game, "name"))
	if API.string_of(item, "compat") == "any":
		games = PackedStringArray(["Any game that takes this kind of pack"])
	if not games.is_empty():
		var works := STYLE.card("Works in")
		STYLE.card_body(works).add_child(STYLE.text(", ".join(games)))
		into.add_child(works)

	var card := STYLE.card("Credits")
	var list := STYLE.card_body(card)
	into.add_child(card)
	if credits.is_empty():
		list.add_child(STYLE.text("No credits listed yet." if owner_name == "" else "Published by %s. No further credits listed yet." % owner_name, true))
	for credit in credits:
		list.add_child(_credit(host, menu, credit, pictures))


static func _facts(item: Dictionary) -> String:
	var facts := PackedStringArray()
	var kinds: Variant = item.get("kinds")
	if kinds is Array:
		for kind: Variant in kinds:
			facts.append(str(kind).capitalize())
	var version := API.string_of(item, "version")
	if version != "":
		facts.append("Version " + version)
	var bytes := API.number_of(item, "bytes")
	if bytes > 0:
		facts.append(String.humanize_size(bytes))
	facts.append("%d subscribers" % API.number_of(item, "subscribers"))
	var updated := API.string_of(item, "updatedAt")
	if updated != "":
		facts.append("Updated " + updated.left(10))
	return "  |  ".join(facts)


static func _credit(host: Node, menu: Object, credit: Dictionary, pictures: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 14)
	var circle := PanelContainer.new()
	circle.custom_minimum_size = Vector2(AVATAR, AVATAR)
	circle.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	circle.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	circle.add_theme_stylebox_override(&"panel", STYLE.kit().box(STYLE.palette().accent_deep, int(AVATAR * 0.5)))
	var who := API.string_of(credit, "name")
	var initial := STYLE.kit().label(who.left(1).to_upper(), STYLE.SIZE_HEADING, Color.WHITE, true)
	initial.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	circle.add_child(initial)
	var avatar := API.frame(Vector2.ZERO)
	circle.add_child(avatar)
	API.picture(host, menu, API.string_of(credit, "avatar"), avatar, pictures)
	row.add_child(circle)

	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override(&"separation", 2)
	row.add_child(text)
	text.add_child(STYLE.heading(who, 2))
	var role := PackedStringArray()
	for key in ["role", "type"]:
		var value := API.string_of(credit, key)
		if value != "":
			role.append(value.capitalize() if key == "type" else value)
	var date := API.string_of(credit, "date")
	if date != "":
		role.append(date.left(10))
	if not role.is_empty():
		var line := STYLE.text("  |  ".join(role), true)
		line.add_theme_color_override(&"font_color", STYLE.palette().accent)
		text.add_child(line)
	var about := API.string_of(credit, "about")
	if about != "":
		text.add_child(STYLE.text(about, true))
	var url := API.absolute(menu, API.string_of(credit, "url"))
	if url != "":
		var link := Button.new()
		link.text = url.trim_prefix("https://").trim_prefix("http://").trim_suffix("/")
		link.flat = true
		link.clip_text = true
		link.alignment = HORIZONTAL_ALIGNMENT_LEFT
		link.custom_minimum_size = Vector2(1, 32)
		link.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		link.pressed.connect(func() -> void: API.open_link(menu, url))
		text.add_child(link)
	return row
