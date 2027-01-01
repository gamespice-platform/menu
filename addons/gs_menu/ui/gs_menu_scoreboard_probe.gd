class_name GSMenuScoreboardProbe
extends RefCounted

## Drives a game's own [GSMenuScoreboard] the way a player does, so a game's suite can prove the shared board works in that game: two rows are put on it (a player with `user_id`, `peer` and `is_bot` false, and a bot), the right button keeps the board up with a cursor, a left click on the player asks for their profile, a click on the bot does nothing, and the right button on the player opens the row menu.
## [codeblock]
## var r: Dictionary = await GSMenuScoreboardProbe.run(board, get_tree(), "res://screenshots/board.png")
## [/codeblock]
## The board is put back as it was (source, snapshot, closed). Every key of the result is a bool unless noted: `ok` (all of them), `rows_keyed` (the drawn rows kept `user_id`, `is_bot` and `peer`), `interactive` (right button), `profile_click` (the player's click emitted [signal GSMenuScoreboardPlayers.profile_requested]), `profile_shown` (the `gs_profile_view` service, when one is in the tree, reports a card or its opener ran; true when there is none), `bot_click_ignored`, `menu_opens` (right click on the player), `menu_entries` (Array of ids), `pointer_restored`, `shot` (String, the file written, "" when none). `why` says which step failed.

const PLAYER := "Probe Player"
const BOT := "Probe Bot"


static func run(board: GSMenuScoreboard, tree: SceneTree, shot_path: String = "") -> Dictionary:
	var out := {"ok": false, "why": "", "shot": ""}
	if board == null:
		out["why"] = "no board"
		return out
	var was_open := board.is_open()
	var old_source := board.source
	var old_snapshot := board.snapshot
	var old_mouse := Input.mouse_mode
	var old_prepare := board.prepare
	board.prepare = Callable()  # a game that rebuilds the rows from its own world would replace these
	var asked: Array = []
	var on_profile := func(r: Dictionary) -> void: asked.append(str(r.get("user_id", "")))
	board.players.profile_requested.connect(on_profile)
	board.source = Callable()
	var snap := {"server": {"name": "probe"}, "you": 1, "players": [
		{"id": 1, "name": "You", "score": 3, "ping": 20, "seconds": 90, "user_id": "probe-you", "peer": 2, "is_bot": false},
		{"id": 7, "name": PLAYER, "score": 9, "ping": 31, "seconds": 80, "user_id": "probe-u7", "peer": 7, "is_bot": false, "bot": false},
		{"id": 8, "name": BOT, "score": 1, "ping": 0, "seconds": 80, "peer": 8, "is_bot": true, "bot": true},
	]}
	if board.group_by != &"":
		# A game that groups by team would otherwise list these rows as spectators in a line of text.
		snap["teams"] = [{"id": 1, "name": "Probe"}]
		for p in snap["players"]:
			p[board.group_by] = 1
	if was_open:
		board.close()
	board.open()
	board.show_snapshot(snap)
	for i in 3:
		await tree.process_frame
	var human := _node(board, PLAYER)
	var bot := _node(board, BOT)
	var kept := false
	if human != null:
		var hr: Dictionary = human.get_meta(&"gs_row")
		kept = str(hr.get("user_id", "")) == "probe-u7" and hr.has("is_bot") and int(hr.get("peer", -1)) == 7
	out["rows_keyed"] = kept
	if human == null or bot == null:
		out["why"] = "rows not drawn (human %s, bot %s, %d drawn, %d rows, body %d, visible %s, built %s, build_row %s)" % [human != null, bot != null, board.players.drawn_rows().size(), board.rows().size(), board._body.get_child_count(), board.visible, board._built, board.build_row.is_valid()]
		return _finish(board, out, was_open, old_source, old_snapshot, on_profile, old_prepare)
	_click(board, Vector2(2, 2), MOUSE_BUTTON_RIGHT)
	out["interactive"] = board.is_sticky() and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE
	board.release()
	for i in 2:
		await tree.process_frame
	await _reveal(board, tree, bot)
	_click(board, _centre(bot), MOUSE_BUTTON_LEFT)
	out["bot_click_ignored"] = asked.is_empty()
	await _reveal(board, tree, human)
	_click(board, _centre(human), MOUSE_BUTTON_LEFT)
	await tree.process_frame
	out["profile_click"] = asked == ["probe-u7"]
	out["geometry"] = "human %s scroll %s visible %s board %s" % [human.get_global_rect(), board._frame.scroll_rect(), human.is_visible_in_tree(), board.get_global_rect()]
	var service: Object = GSRegistry.get_service(&"gs_profile_view")
	out["profile_shown"] = true
	if service != null and service.has_method(&"card_open"):
		out["profile_shown"] = bool(service.call(&"card_open"))
		if shot_path != "":
			await _shot(board, tree, shot_path.get_basename() + "_card." + shot_path.get_extension(), out, "shot_card")
		service.call(&"close_card")
	await _reveal(board, tree, human)
	_click(board, _centre(human), MOUSE_BUTTON_RIGHT)
	await tree.process_frame
	out["menu_opens"] = board.players.menu_open()
	var ids: Array = []
	for a in board.players.actions_for(board.players.row_at(_centre(human))):
		ids.append(str(a["id"]))
	out["menu_entries"] = ids
	if shot_path != "":
		await _shot(board, tree, shot_path, out, "shot")
	board.close()
	out["pointer_restored"] = Input.mouse_mode == old_mouse
	var ok := true
	for k in ["rows_keyed", "interactive", "bot_click_ignored", "profile_click", "profile_shown", "menu_opens", "pointer_restored"]:
		if not bool(out.get(k, false)):
			ok = false
			out["why"] = str(out["why"]) + " " + k
	out["ok"] = ok
	return _finish(board, out, was_open, old_source, old_snapshot, on_profile, old_prepare)


static func _finish(board: GSMenuScoreboard, out: Dictionary, was_open: bool, source: Callable, snapshot: Dictionary, on_profile: Callable, old_prepare_call: Callable) -> Dictionary:
	board.players.profile_requested.disconnect(on_profile)
	board.close()
	board.source = source
	board.prepare = old_prepare_call
	board.snapshot = snapshot
	if was_open:
		board.open()
	return out


static func _shot(board: Control, tree: SceneTree, path: String, out: Dictionary, key: String) -> void:
	await tree.process_frame
	await tree.process_frame
	var img := board.get_viewport().get_texture().get_image()
	if img != null and not img.is_empty() and not (DisplayServer.get_name() == "headless"):
		var p := ProjectSettings.globalize_path(path) if path.begins_with("res://") or path.begins_with("user://") else path
		DirAccess.make_dir_recursive_absolute(p.get_base_dir())
		if img.save_png(p) == OK:
			out[key] = p


## A small test window overflows the list: scrolls the way the wheel does until [param node] is in view.
static func _reveal(board: GSMenuScoreboard, tree: SceneTree, node: Control) -> void:
	for i in 6:
		var view: Rect2 = board._frame.scroll_rect()
		var at := _centre(node)
		if view.has_point(at):
			return
		board._frame.scroll_by(at.y - view.get_center().y)
		await tree.process_frame


static func _click(board: GSMenuScoreboard, pos: Vector2, button: int) -> void:
	var e := InputEventMouseButton.new()
	e.position = board.get_canvas_transform() * pos
	e.global_position = e.position
	e.button_index = button
	e.pressed = true
	board.get_viewport().push_input(e, true)


static func _centre(node: Control) -> Vector2:
	return node.get_global_rect().get_center()


static func _node(board: GSMenuScoreboard, name: String) -> Control:
	for n in board.players.drawn_rows():
		var r: Variant = n.get_meta(&"gs_row")
		if r is Dictionary and str(r.get("name", "")) == name:
			return n
	return null
