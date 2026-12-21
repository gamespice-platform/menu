class_name GSMenuScoreboardFlow
extends RefCounted

## A scoreboard's long lists flowed into side-by-side columns, and the "12 players, 52 bots" count line. Helpers of [GSMenuScoreboard].


var _kit: GSMenuKit = null


func _init(kit: GSMenuKit) -> void:
	_kit = kit


## Splits every list taller than the panel allows into at most [param limit] columns (`0` as many as fit), each with its own titles from [param titles], filled top to bottom. [param across] is how many lists share the width, [param head_height] what the header takes, [param max_fraction] the most of the view height the panel takes, [param column_width] the narrowest a column may be.
func flow(lists: Array[VBoxContainer], across: int, limit: int, view: Vector2, head_height: float, titles: Callable, max_fraction: float, column_width: float) -> void:
	if limit == 1:
		return
	var room := view.y * max_fraction - 40.0 - 12.0 - head_height - 90.0
	var width := (clampf(view.x - 80.0, 360.0, 1080.0) - 52.0) / float(maxi(across, 1))
	var fit_wide := maxi(1, int(width / column_width))
	var wide := fit_wide if limit <= 0 else mini(limit, fit_wide)
	if wide < 2:
		return
	for list in lists:
		var rows := list.get_children()
		if rows.size() < 2:
			continue
		var each := list.get_combined_minimum_size().y / float(rows.size())
		var per_column := maxi(1, int(room / maxf(each, 1.0)))
		if rows.size() <= per_column:
			continue
		var columns := mini(wide, ceili(float(rows.size()) / float(per_column)))
		var card := list.get_parent()
		var block := card.get_parent()
		var flow := HBoxContainer.new()
		flow.name = "Flow"
		flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		flow.add_theme_constant_override(&"separation", 14)
		var size_each := ceili(float(rows.size()) / float(columns))
		for c in range(columns):
			var part := VBoxContainer.new()
			part.mouse_filter = Control.MOUSE_FILTER_IGNORE
			part.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			part.add_theme_constant_override(&"separation", 4)
			part.add_child(titles.call())
			var part_card := _kit.card()
			part_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var part_list := VBoxContainer.new()
			part_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
			part_list.add_theme_constant_override(&"separation", 0)
			part_card.add_child(part_list)
			part.add_child(part_card)
			flow.add_child(part)
			for i in range(c * size_each, mini((c + 1) * size_each, rows.size())):
				list.remove_child(rows[i])
				part_list.add_child(rows[i])
		var at := card.get_index()
		# The one set of titles over the single list goes: each column has its own.
		var old_titles := block.get_child(at - 1)
		block.remove_child(old_titles)
		old_titles.queue_free()
		block.remove_child(card)
		card.queue_free()
		block.add_child(flow)
		block.move_child(flow, at - 1)


## The header line over a team's list: colour bar, name, member count and score.
func team_header(team: Dictionary, members: Array) -> Control:
	var p := _kit.palette
	var colour: Variant = GSMenuPalette.parse_color(team.get("color", null))
	var tint: Color = colour if colour is Color else p.accent
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override(&"separation", 10)
	var bar := ColorRect.new()
	bar.color = tint
	bar.custom_minimum_size = Vector2(3, 16) if _kit.header_bar() else Vector2(4, 28)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(bar)
	var name := _kit.label(str(team.get("name", "Team")), _kit.body_size() if _kit.header_bar() else _kit.size_heading, tint, true)
	name.uppercase = _kit.header_bar()
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(name)
	line.add_child(_kit.label("1 player" if members.size() == 1 else "%d players" % members.size(), _kit.size_small, p.muted))
	if team.has("score"):
		line.add_child(_kit.label(str(team["score"]), _kit.size_heading if _kit.header_bar() else _kit.size_title - 4, p.text, true))
	return line


## "12 players, 52 bots" from the rows when they say which are bots (a `"bot": true` field), else the server's own count.
## The rows win: a server's count is of humans, and a board of 64 rows headed "1 player" reads as a fault.
static func count_text(snap: Dictionary, server: Dictionary) -> String:
	var listed: Variant = snap.get("players")
	var bots := 0
	var total := 0
	if listed is Array:
		for r: Variant in listed:
			if r is Dictionary:
				total += 1
				if bool((r as Dictionary).get("bot", false)):
					bots += 1
	var humans := total - bots if total > 0 else int(server.get("players", 0))
	if total == 0 and not server.has("players"):
		return ""
	var text := "%d / %d" % [humans, int(server.get("max", 0))] if int(server.get("max", 0)) > 0 else str(humans)
	text += " player" if text == "1" else " players"
	if bots > 0:
		text += ", %d bot%s" % [bots, "" if bots == 1 else "s"]
	return text
