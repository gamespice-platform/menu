extends RefCounted
## One Workshop pack's page: art, facts, description and credits; and the small pieces a pack's card
## shares with it.

const STYLE := preload("gs_start_style.gd")
const API := preload("gs_start_api.gd")
const RULE := preload("gs_start_workshop_rule.gd")
const ART := preload("gs_start_pack_art.gd")
const MARKDOWN := preload("gs_start_markdown.gd")
const AVATAR := 48.0
const MONTHS: PackedStringArray = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]


static func fill(into: VBoxContainer, host: Node, menu: Object, item: Dictionary, credits: Array[Dictionary], subscribe: Button, pictures: Dictionary) -> void:
	var kinds := RULE.kinds_of(item)
	var card := STYLE.card()
	into.add_child(card)
	var head := HFlowContainer.new()
	head.add_theme_constant_override(&"h_separation", 24)
	head.add_theme_constant_override(&"v_separation", 16)
	STYLE.card_body(card).add_child(head)
	var art := ART.plate(Vector2(360, 210), kinds[0] if not kinds.is_empty() else "", API.number_of(item, "id"))
	head.add_child(art)
	API.picture(host, menu, API.string_of(item, "image"), art.get(&"picture"), pictures)

	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 300.0
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_theme_constant_override(&"separation", 10)
	head.add_child(side)
	var badges := HFlowContainer.new()
	badges.add_theme_constant_override(&"h_separation", 6)
	side.add_child(badges)
	for kind in kinds:
		badges.add_child(badge(kind_name(kind)))
	if item.get("official") == true:
		badges.add_child(badge("Official"))
	side.add_child(STYLE.heading(API.string_of(item, "name"), 1))
	side.add_child(STYLE.text(byline(item), true))
	var summary := API.string_of(item, "summary")
	if summary != "":
		side.add_child(STYLE.text(summary))
	var actions := HFlowContainer.new()
	actions.add_theme_constant_override(&"h_separation", 10)
	actions.add_theme_constant_override(&"v_separation", 8)
	side.add_child(actions)
	actions.add_child(subscribe)
	var web_url := API.string_of(item, "webUrl")
	if web_url != "":
		var web := STYLE.button("Open on website")
		web.pressed.connect(func() -> void: API.open_link(menu, web_url))
		actions.add_child(web)
	if item.get("runsCode") == true:
		var warning := STYLE.text("This pack runs code in your game. Subscribe only if you trust its author.", true)
		warning.add_theme_color_override(&"font_color", STYLE.palette().warn)
		side.add_child(warning)

	into.add_child(_facts(item))
	into.add_child(_credits(host, menu, item, credits, pictures))
	var body := API.string_of(item, "body").strip_edges()
	if body != "":
		var about := STYLE.card("About this pack")
		STYLE.card_body(about).add_child(MARKDOWN.view(body, func(url: String) -> void: API.open_link(menu, url)))
		into.add_child(about)


static func kind_name(kind: String) -> String:
	match kind:
		"npc":
			return "NPCs"
		"entity":
			return "Entities"
	return kind.capitalize() + "s"


static func badge(text: String) -> PanelContainer:
	var p := STYLE.palette()
	var plate := PanelContainer.new()
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_theme_stylebox_override(&"panel", STYLE.kit().box(p.surface.lerp(p.accent, 0.14), 6, Color(p.accent, 0.4), 1, Vector4(9, 3, 9, 3)))
	plate.add_child(STYLE.kit().label(text, STYLE.SIZE_SMALL, p.text, true))
	return plate


static func owner_name(item: Dictionary) -> String:
	var owner_row: Variant = item.get("owner")
	return API.string_of(owner_row, "name") if owner_row is Dictionary else ""


## `dated` adds the update day; a card leaves it out, as the line would wrap after a separator.
static func byline(item: Dictionary, dated := true) -> String:
	var parts := PackedStringArray()
	var by := owner_name(item)
	if by != "":
		parts.append("By " + by)
	var count := API.number_of(item, "subscribers")
	if count > 0:
		parts.append("%d %s" % [count, "subscriber" if count == 1 else "subscribers"])
	var updated := day(API.string_of(item, "updatedAt")) if dated else ""
	if updated != "":
		parts.append("Updated " + updated)
	return "  ·  ".join(parts)


## "2026-12-22T..." as "22 Dec 2026"; anything else as it came.
static func day(iso: String) -> String:
	var parts := iso.left(10).split("-")
	if parts.size() != 3 or int(parts[1]) < 1 or int(parts[1]) > 12:
		return iso.left(10)
	return "%d %s %s" % [int(parts[2]), MONTHS[int(parts[1]) - 1], parts[0]]


## Version, size and dates, as labelled columns.
static func _facts(item: Dictionary) -> Control:
	var card := STYLE.card()
	var row := HFlowContainer.new()
	row.add_theme_constant_override(&"h_separation", 36)
	row.add_theme_constant_override(&"v_separation", 12)
	STYLE.card_body(card).add_child(row)
	var bytes := API.number_of(item, "bytes")
	for fact: Array in [
		["Version", API.string_of(item, "version")],
		["Download", String.humanize_size(bytes) if bytes > 0 else ""],
		["Released", day(API.string_of(item, "createdAt"))],
		["Updated", day(API.string_of(item, "updatedAt"))],
		["Subscribers", str(API.number_of(item, "subscribers"))],
	]:
		if str(fact[1]) == "":
			continue
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override(&"separation", 2)
		cell.add_child(STYLE.kit().label(str(fact[0]), STYLE.SIZE_SMALL, STYLE.palette().muted))
		cell.add_child(STYLE.kit().label(str(fact[1]), STYLE.SIZE_BODY, STYLE.palette().text, true))
		row.add_child(cell)
	return card


static func _credits(host: Node, menu: Object, item: Dictionary, credits: Array[Dictionary], pictures: Dictionary) -> Control:
	var card := STYLE.card("Credits")
	var list := STYLE.card_body(card)
	list.add_theme_constant_override(&"separation", 14)
	var by := owner_name(item)
	if credits.is_empty() and by != "":
		var owner_row: Dictionary = item["owner"]
		list.add_child(_credit(host, menu, {"name": by, "role": "Published this pack", "url": API.string_of(owner_row, "url")}, pictures))
	elif credits.is_empty():
		list.add_child(STYLE.text("Nobody is credited yet.", true))
	for credit in credits:
		list.add_child(_credit(host, menu, credit, pictures))
	return card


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
		role.append(day(date))
	if not role.is_empty():
		var line := STYLE.text("  \u00b7  ".join(role), true)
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
		# The theme's button padding would set the address in from the name above it.
		for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
			link.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		link.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		link.pressed.connect(func() -> void: API.open_link(menu, url))
		text.add_child(link)
	return row
