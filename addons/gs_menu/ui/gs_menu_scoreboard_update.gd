class_name GSMenuScoreboardUpdate
extends RefCounted

## Writes a changed snapshot into the scoreboard on screen instead of rebuilding it (tens of milliseconds on a full server), while its
## columns, teams and members per team hold. A game's `build_row` always takes the full rebuild. See docs/design.md.


var spectators: Label = null

var _shape := 0
var _blocks: Array[Control] = []
var _heads: Array[Control] = []
# The drawn rows, team by team, and how many each team has.
var _order: Array[Dictionary] = []
var _counts := PackedInt32Array()
var _names := PackedStringArray()


## Forgets the board drawn: the next [method apply] answers false.
func reset() -> void:
	_shape = 0
	_forget()


func _forget() -> void:
	_blocks.clear()
	_heads.clear()
	spectators = null


## A block of the full rebuild and the team header in it (null for none), in the order they are drawn.
func built(block: Control, head: Control) -> void:
	_blocks.append(block)
	_heads.append(head)


## Draws [param snap] in place and answers true, or answers false when the board must be rebuilt.
func apply(board: GSMenuScoreboard, snap: Dictionary, all: Array, team_list: Array) -> bool:
	if not board.update_in_place or not board.reuse_rows or board.build_row.is_valid() or not board.is_inside_tree():
		reset()
		return false
	var grouped := not team_list.is_empty() and board.group_by != &""
	_group(board, all, team_list, grouped)
	var shape := _shape_of(board, team_list, grouped)
	if shape != _shape or not _rows_live(board) or _blocks.size() != _counts.size():
		_forget()
		_shape = shape
		return false
	board._draw_head(snap)
	if grouped:
		_team_heads(board, team_list)
	for i in range(_order.size()):
		refill(board, board._live_rows[i], _order[i])
	if spectators != null:
		spectators.text = board._spectators_text(_names)
	return true


func _group(board: GSMenuScoreboard, all: Array, team_list: Array, grouped: bool) -> void:
	_order.clear()
	_counts.clear()
	_names.clear()
	if not grouped:
		_order.assign(all)
		_counts.append(all.size())
		return
	var placed := PackedByteArray()
	placed.resize(all.size())
	for t: Dictionary in team_list:
		var id: Variant = t.get("id", "")
		var before := _order.size()
		for i in range(all.size()):
			var row: Dictionary = all[i]
			if board._same_id(row.get(board.group_by, ""), id):
				_order.append(row)
				placed[i] = 1
		_counts.append(_order.size() - before)
	for i in range(all.size()):
		if placed[i] == 0:
			_names.append(board._as_text((all[i] as Dictionary).get("name", "?")))


func _shape_of(board: GSMenuScoreboard, team_list: Array, grouped: bool) -> int:
	var parts: Array = [
		board._columns_sig(), grouped, board.side_by_side, board.flow_columns, _names.is_empty(), _counts, board.get_viewport_rect().size,
	]
	for c in board.visible_columns():
		parts.append([c.get("title", ""), c.get("width", 1.0), c.get("align", -1)])
	if grouped:
		for t: Dictionary in team_list:
			parts.append(t.get("id", ""))
	return parts.hash()


func _rows_live(board: GSMenuScoreboard) -> bool:
	if board._live_rows.size() != _order.size():
		return false
	for panel in board._live_rows:
		if not is_instance_valid(panel) or panel.is_queued_for_deletion() or panel.get_parent() == null:
			return false
	return true


func _team_heads(board: GSMenuScoreboard, team_list: Array) -> void:
	var from := 0
	for i in range(team_list.size()):
		var head := board._team_head(team_list[i], _order.slice(from, from + _counts[i]))
		from += _counts[i]
		var old := _heads[i]
		if old != null and is_instance_valid(old) and old != head:
			_blocks[i].remove_child(old)
			old.queue_free()
		if head != null and head != old:
			_blocks[i].add_child(head)
			_blocks[i].move_child(head, 0)
		_heads[i] = head


## Writes [param row] into a row the board built earlier for the same columns: what it would have built, touching only what changed.
func refill(board: GSMenuScoreboard, panel: PanelContainer, row: Dictionary) -> void:
	panel.set_meta(&"gs_row", row)
	var you := bool(row.get("you", false))
	if bool(panel.get_meta(&"gs_you", false)) != you:
		panel.set_meta(&"gs_you", you)
		panel.add_theme_stylebox_override(&"panel", board._row_box(you))
	var line := panel.get_child(0) as HBoxContainer
	var cols := board.visible_columns()
	for i in range(cols.size()):
		var c := cols[i]
		var old := line.get_child(i) as Control
		var kind := StringName(str(c.get("kind", GSMenuScoreboard.KIND_TEXT)))
		if kind == GSMenuScoreboard.KIND_AVATAR and _same_avatar(old, board._cell_value(c, row)):
			continue
		if kind == GSMenuScoreboard.KIND_CUSTOM or kind == GSMenuScoreboard.KIND_AVATAR or not (old is Label):
			var cell := board._cell(c, row)
			board._look.size_cell(cell, c)
			line.add_child(cell)
			line.move_child(cell, i)
			line.remove_child(old)
			old.queue_free()
			continue
		var l := old as Label
		var text := board._cell_text(c, row)
		if l.text != text:
			l.text = text
		var colour := board._cell_colour(c, row)
		if l.get_theme_color(&"font_color") != colour:
			l.add_theme_color_override(&"font_color", colour)


func _same_avatar(holder: Control, value: Variant) -> bool:
	if holder.get_child_count() == 0:
		return not (value is Texture2D)
	var pic := holder.get_child(0) as TextureRect
	return pic != null and value is Texture2D and pic.texture == value
