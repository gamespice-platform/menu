extends RefCounted

## The scoreboard's interactive mode: the right button, scrolling, profile click and the row context menu. Run from menu_selftest.

const SERVICES := [&"gs_profile_view", &"gs_voice_look_mute", &"gs_moderation", &"gs_friends", &"gs_report"]


class FakeService extends Node:
	var log: Array = []
	var gagged := {}
	var may := true

	func open_profile(uid: String) -> void:
		log.append("profile:" + uid)

	func set_gag(peer: int, on: bool) -> void:
		gagged[peer] = on
		log.append("gag:%d:%s" % [peer, on])

	func is_gagged(peer: int) -> bool:
		return bool(gagged.get(peer, false))

	func ban_uid(uid: String, reason: String = "") -> void:
		log.append("ban:" + uid)

	func viewer_may_moderate() -> bool:
		return may

	func send_request(uid: String) -> void:
		log.append("friend:" + uid)

	func find_friend(_uid: String) -> Variant:
		return null

	func submit(fields: Dictionary) -> void:
		log.append("report:" + str(fields.get("target", "")))


static func _click(board: GSMenuScoreboard, pos: Vector2, button: int) -> void:
	var e := InputEventMouseButton.new()
	e.position = pos
	e.global_position = pos
	e.button_index = button
	e.pressed = true
	board._cursor._unhandled_input(e)


static func _centre(node: Control) -> Vector2:
	return node.get_global_rect().get_center()


static func _row_node(board: GSMenuScoreboard, name: String) -> Control:
	for n in board.players.drawn_rows():
		var r: Variant = n.get_meta(&"gs_row")
		if r is Dictionary and str(r.get("name", "")) == name:
			return n
	return null


static func run(host: Node) -> void:
	host._section("The scoreboard is interactive: right button, scroll, profile click, row menu")
	for s in SERVICES:
		GSRegistry.unregister(s)
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 720)
	vp.disable_3d = true
	host.add_child(vp)
	var board := GSMenuScoreboard.new()
	vp.add_child(board)
	var rows: Array = []
	for i in range(14):
		rows.append({"name": "P%d" % i, "score": 100 - i, "seconds": 60, "ping": 30, "user_id": "u%d" % i, "peer": i + 2,
			"is_bot": i % 5 == 4, "you": i == 0})
	board.flow_columns = 1
	board.source = func() -> Dictionary: return {"server": {"name": "S"}, "players": rows}
	var shown: Array = []
	board.players.profile_requested.connect(func(r: Dictionary) -> void: shown.append(str(r["user_id"])))
	var before_mode := Input.mouse_mode
	board.open()
	for i in 3:
		await host.get_tree().process_frame

	if _press_checks(host, board, shown, before_mode):
		await _scroll_checks(host, board)
		var svc := FakeService.new()
		host.add_child(svc)
		_action_checks(host, board, rows, svc)
		_menu_checks(host, board, rows[1], before_mode)
		await _escape_checks(host, board)
		svc.queue_free()
	vp.queue_free()


## False when the rows cannot be found, which leaves nothing for the later checks to press.
static func _press_checks(host: Node, board: GSMenuScoreboard, shown: Array, before_mode: int) -> bool:
	host._check(not board.is_sticky(), "a held board is not interactive")
	_click(board, Vector2(5, 5), MOUSE_BUTTON_LEFT)
	host._check(shown.is_empty(), "a click on a held board does nothing")
	_click(board, Vector2(5, 5), MOUSE_BUTTON_RIGHT)
	host._check(board.is_sticky() and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "the right button turns the interactive mode on and shows the pointer")
	board.release()
	host._check(board.is_open(), "letting the hold key go keeps an interactive board open")

	var human := _row_node(board, "P1")
	var bot := _row_node(board, "P4")
	host._check(human != null and bot != null, "rows are found by name (human %s, bot %s)" % [human != null, bot != null])
	if human == null or bot == null:
		return false
	var hp := _centre(human)
	_click(board, hp, MOUSE_BUTTON_LEFT)
	host._check(shown == ["u1"], "a left click on a player emits profile_requested (%s)" % str(shown))
	shown.clear()
	var bp := _centre(bot)
	_click(board, bp, MOUSE_BUTTON_LEFT)
	host._check(shown.is_empty(), "a click on a bot does nothing")
	_click(board, bp, MOUSE_BUTTON_RIGHT)
	host._check(not board.players.menu_open() and not board.is_sticky() and board.is_open() == false,
		"a right click on a bot opens no menu and puts the board away")
	host._check(Input.mouse_mode == before_mode, "leaving the mode restores the mouse mode")
	return true


static func _scroll_checks(host: Node, board: GSMenuScoreboard) -> void:
	var scroll := board.find_child("Scroll", true, false) as ScrollContainer
	scroll.scroll_vertical = 0
	board.open()
	await host.get_tree().process_frame
	_click(board, Vector2(5, 5), MOUSE_BUTTON_RIGHT)
	for i in 2:
		await host.get_tree().process_frame
	var max_scroll := scroll.get_v_scroll_bar().max_value - scroll.get_v_scroll_bar().page
	host._check(max_scroll > 10.0, "14 rows overflow the window (%.0f to scroll)" % max_scroll)
	var wheel_at := _centre(scroll)
	for i in 40:
		_click(board, wheel_at, MOUSE_BUTTON_WHEEL_DOWN)
	await host.get_tree().process_frame
	host._check(scroll.scroll_vertical >= int(max_scroll) - 1, "the wheel reaches the last row (%d of %.0f)" % [scroll.scroll_vertical, max_scroll])
	var last := _row_node(board, "P13")
	host._check(last != null and board._frame.scroll_rect().has_point(_centre(last)), "the last row is inside the view after scrolling")


## The actions offered with no addon, with every service registered, and with one the game replaced.
static func _action_checks(host: Node, board: GSMenuScoreboard, rows: Array, svc: FakeService) -> void:
	var human_row: Dictionary = rows[1]
	host._check(board.players.actions_for(human_row).size() == 1 and board.players.actions_for(human_row)[0]["id"] == &"view_profile", "with no addon only View profile (a listener is connected) is offered")
	host._check(board.players.actions_for(rows[4]).is_empty(), "a bot has no actions")
	host._check(board.players.actions_for({"name": "X"}).is_empty(), "a row with no user_id has no actions")
	for s in SERVICES:
		GSRegistry.register(s, svc)
	var ids: Array = []
	for a in board.players.actions_for(human_row):
		ids.append(a["id"])
	host._check(ids.has(&"view_profile") and ids.has(&"gag") and ids.has(&"ban") and ids.has(&"add_friend") and ids.has(&"report"),
		"with the addons present the menu offers profile, gag, friend, report, ban (%s)" % str(ids))
	svc.may = false
	ids.clear()
	for a in board.players.actions_for(human_row):
		ids.append(a["id"])
	host._check(not ids.has(&"ban"), "a ban is hidden from a viewer the moderation service has not cleared")
	svc.may = true
	var ran := board.players.run_action(&"gag", human_row)
	host._check(ran and svc.log.has("gag:3:true"), "running Gag calls the voice service (%s)" % str(svc.log))
	host._check(board.players.actions_for(human_row).any(func(a: Dictionary) -> bool: return a["id"] == &"ungag"), "and it now offers the opposite")
	var mine: Array = []
	board.players.add_row_action(&"gag", "Mine", func(_r: Dictionary) -> bool: return true, func(r: Dictionary) -> void: mine.append(r["name"]))
	var a0 := board.players.actions_for(human_row)
	host._check(a0[0]["id"] == &"gag" and a0[0]["title"] == "Mine", "a game's action with a stock id replaces the stock one")
	board.players.remove_row_action(&"gag")


static func _menu_checks(host: Node, board: GSMenuScoreboard, human_row: Dictionary, before_mode: int) -> void:
	var hp2 := _centre(_row_node(board, "P2"))
	_click(board, hp2, MOUSE_BUTTON_RIGHT)
	host._check(board.players.menu_open(), "a right click on a player opens the menu")
	board.players.close_menu()
	GSRegistry.unregister(&"gs_moderation")
	GSRegistry.unregister(&"gs_voice_look_mute")
	var ids: Array = []
	for a in board.players.actions_for(human_row):
		ids.append(a["id"])
	host._check(not ids.has(&"ban") and not ids.has(&"gag") and ids.has(&"report"), "an addon that is gone takes its entries away (%s)" % str(ids))

	board.close()
	host._check(not board.is_sticky() and Input.mouse_mode == before_mode, "close ends the mode and restores the mouse mode")
	_click(board, hp2, MOUSE_BUTTON_RIGHT)
	host._check(not board.is_sticky(), "a closed board takes no mouse")
	for s in SERVICES:
		GSRegistry.unregister(s)


## Escape closes the menu first, then the board.
static func _escape_checks(host: Node, board: GSMenuScoreboard) -> void:
	board.open()
	_click(board, Vector2(5, 5), MOUSE_BUTTON_RIGHT)
	await host.get_tree().process_frame
	_click(board, _centre(_row_node(board, "P2")), MOUSE_BUTTON_RIGHT)
	var esc := InputEventKey.new()
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	var had_menu := board.players.menu_open()
	board._cursor._unhandled_input(esc)
	host._check(had_menu and not board.players.menu_open() and board.is_open(), "Escape closes the row menu and keeps the board")
	board._cursor._unhandled_input(esc)
	host._check(not board.is_open(), "and again puts the board away")
	board.open()
	board.release()
	host._check(not board.is_open(), "letting the hold key go closes a held board")

	board.source = Callable()
	var probe: Dictionary = await GSMenuScoreboardProbe.run(board, host.get_tree())
	host._check(bool(probe["ok"]), "the probe a game's suite runs passes (%s)" % str(probe))
