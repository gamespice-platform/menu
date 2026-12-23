class_name GSMenuScoreboardPlayers
extends RefCounted

## What a scoreboard row does when clicked while the board is kept up with a cursor: the player's profile, and a menu of actions. Reached as [member GSMenuScoreboard.players]. See docs/design.md.

## GameSpice Profile's view service, added by path when a click finds no `gs_profile_view` in the tree.
const PROFILE_VIEW_SCRIPT := "res://addons/gs_profile/core/gs_profile_view.gd"

## A real player's row was left-clicked, or "View profile" chosen. Bots never emit it.
signal profile_requested(row: Dictionary)
## A menu action was run on [param row].
signal action_chosen(id: StringName, row: Dictionary)

## The viewer's own `user_id`, for actions that need it (report, no ban of yourself). Empty falls back to the `you` row's.
var viewer_user_id: String = ""
## Adds the stock entries of every addon found when the menu opens: see [GSMenuScoreboardActions].
var use_stock_actions: bool = true

var _board: GSMenuScoreboard = null
var _actions: Array[Dictionary] = []
var _menu: PopupMenu = null
var _menu_row: Dictionary = {}
var _menu_ids: Array[StringName] = []


func _init(board: GSMenuScoreboard) -> void:
	_board = board


## True for a row of a real player: a non-empty `user_id` and not a bot.
static func row_actionable(row: Dictionary) -> bool:
	return str(row.get("user_id", "")) != "" and not row_is_bot(row)


## `is_bot`, or the older `bot`.
static func row_is_bot(row: Dictionary) -> bool:
	return bool(row.get("is_bot", row.get("bot", false)))


## [member viewer_user_id], else the `you` row's.
func viewer_id() -> String:
	if viewer_user_id != "":
		return viewer_user_id
	for r: Dictionary in _board.rows():
		if bool(r.get("you", false)):
			return str(r.get("user_id", ""))
	return ""


## Asks for the profile of [param row]'s player; false (and nothing) for a bot or a row with no `user_id`.
func activate_row(row: Dictionary) -> bool:
	if not row_actionable(row):
		return false
	profile_requested.emit(row)
	var view := GSRegistry.get_service(GSMenuScoreboardActions.SERVICE_PROFILE)
	if view == null:
		view = _make_profile_view()
	if view != null and view.has_method(&"open_row"):
		view.call(&"open_row", row)
	elif view != null and view.has_method(&"open_profile"):
		view.call(&"open_profile", str(row["user_id"]))
	return true


# Null when GameSpice Profile is not installed. Under the cursor node, which outlives a theme change.
func _make_profile_view() -> Object:
	if not ResourceLoader.exists(PROFILE_VIEW_SCRIPT):
		return null
	var made: Variant = (load(PROFILE_VIEW_SCRIPT) as GDScript).new()
	if not (made is Node):
		return null
	_board._cursor.add_child(made as Node)
	return GSRegistry.get_service(GSMenuScoreboardActions.SERVICE_PROFILE)


## Puts the built-in profile card away; true when one was up.
func close_card() -> bool:
	var view := GSRegistry.get_service(GSMenuScoreboardActions.SERVICE_PROFILE)
	if view == null or not view.has_method(&"card_open") or not bool(view.call(&"card_open")):
		return false
	view.call(&"close_card")
	return true


## Adds a menu entry: [param available] is `func(row) -> bool`, asked each time the menu opens; [param run] is `func(row)`. The same id replaces an entry, a stock one included.
func add_row_action(id: StringName, title: String, available: Callable, run: Callable) -> void:
	var entry := {"id": id, "title": title, "available": available, "run": run}
	for i in range(_actions.size()):
		if _actions[i]["id"] == id:
			_actions[i] = entry
			return
	_actions.append(entry)


func remove_row_action(id: StringName) -> bool:
	for i in range(_actions.size()):
		if _actions[i]["id"] == id:
			_actions.remove_at(i)
			return true
	return false


## The actions offered for [param row] now: the game's own, then the stock ones of installed addons. None for a bot.
func actions_for(row: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not row_actionable(row):
		return out
	var all: Array[Dictionary] = _actions.duplicate()
	if use_stock_actions:
		var own := {}
		for a in _actions:
			own[a["id"]] = true
		for a in GSMenuScoreboardActions.stock(self):
			if not own.has(a["id"]):
				all.append(a)
	for a in all:
		var available: Callable = a["available"]
		if not available.is_valid() or bool(available.call(row)):
			out.append(a)
	return out


## Runs the action [param id] on [param row] if it is offered; true when it ran.
func run_action(id: StringName, row: Dictionary) -> bool:
	for a in actions_for(row):
		if a["id"] == id:
			var run: Callable = a["run"]
			if run.is_valid():
				run.call(row)
			action_chosen.emit(id, row)
			return true
	return false


## Opens the menu for [param row] at [param at] (the board's canvas); false when it has no entries.
func open_menu(row: Dictionary, at: Vector2) -> bool:
	var list := actions_for(row)
	if list.is_empty():
		return false
	if _menu == null:
		_menu = PopupMenu.new()
		_menu.name = "RowMenu"
		_menu.id_pressed.connect(_on_menu_id)
		_board._cursor.add_child(_menu)
	_menu.theme = _board.kit.theme()
	_menu.clear()
	_menu_ids.clear()
	_menu_row = row
	for i in range(list.size()):
		_menu.add_item(str(list[i]["title"]), i)
		_menu_ids.append(list[i]["id"])
	var local := _board.get_global_transform().affine_inverse() * at
	_menu.popup(Rect2i(Vector2i(_board.get_screen_transform() * local), Vector2i.ZERO))
	return true


func close_menu() -> void:
	if menu_open():
		_menu.hide()


func menu_open() -> bool:
	return _menu != null and _menu.visible


func _on_menu_id(index: int) -> void:
	if index >= 0 and index < _menu_ids.size():
		var _ran := run_action(_menu_ids[index], _menu_row)


## The row drawn under [param at] (the board's canvas) and inside the scrolled view; empty when none.
func row_at(at: Vector2) -> Dictionary:
	if _board._frame == null or not _board._frame.scroll_rect().has_point(at):
		return {}
	for node in drawn_rows():
		if node.is_visible_in_tree() and node.get_global_rect().has_point(at):
			return node.get_meta(&"gs_row")
	return {}


## The controls of the rows on screen; each holds its row in the meta `gs_row`.
func drawn_rows() -> Array[Control]:
	var out: Array[Control] = []
	for n in _board._body.find_children("*", "Control", true, false):
		if n.has_meta(&"gs_row") and not n.is_queued_for_deletion():
			out.append(n as Control)
	return out
