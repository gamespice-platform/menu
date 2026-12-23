extends Node

## Hold the scoreboard and right-click: the board stays up with a free cursor after the key is let go. A left-click on a player asks for their profile and a right-click opens their menu ([GSMenuScoreboardPlayers]); a right-click elsewhere, the key again or Escape puts the board away. In [code]gs_pointer_modal[/code] while engaged, so nobody takes the pointer back or opens the menu for its loss.
##
## [GSMenuScoreboard] loads this when a board is made and never preloads it: this script names that class, and a script held as a constant by the class it names is never freed, nor is what the two hold (6 MB in Fatal Contact).

const WHEEL_STEP := 60.0

var _was: Input.MouseMode = Input.MOUSE_MODE_VISIBLE


func is_pointer_mode() -> bool:
	return is_in_group(&"gs_pointer_modal")


func release() -> void:
	remove_from_group(&"gs_pointer_modal")
	var board := get_parent() as GSMenuScoreboard
	board.players.close_menu()
	var _closed := board.players.close_card()
	Input.mouse_mode = _was


## Ahead of the menu's and the game's own: they are further up the tree.
func _unhandled_input(event: InputEvent) -> void:
	var board := get_parent() as GSMenuScoreboard
	if board == null or not board.visible:
		return
	var sticky := is_pointer_mode()
	var click := event as InputEventMouseButton
	if click != null:
		if sticky:
			if click.pressed:
				_press(board, click)
		elif click.pressed and click.button_index == MOUSE_BUTTON_RIGHT:
			_was = Input.mouse_mode
			add_to_group(&"gs_pointer_modal")
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			return
		get_viewport().set_input_as_handled()
		return
	var key := event as InputEventKey
	if sticky and key != null and key.pressed and not key.echo and key.physical_keycode == KEY_ESCAPE:
		if board.players.menu_open():
			board.players.close_menu()
		elif not board.players.close_card():
			board.close()
		get_viewport().set_input_as_handled()


func _press(board: GSMenuScoreboard, click: InputEventMouseButton) -> void:
	if board.players.menu_open():
		board.players.close_menu()
		return
	var at := board.get_canvas_transform().affine_inverse() * click.position
	match click.button_index:
		MOUSE_BUTTON_LEFT:
			var _asked := board.players.activate_row(board.players.row_at(at))
		MOUSE_BUTTON_RIGHT:
			if not board.players.open_menu(board.players.row_at(at), at):
				board.close()
		MOUSE_BUTTON_WHEEL_UP:
			board._frame.scroll_by(-WHEEL_STEP)
		MOUSE_BUTTON_WHEEL_DOWN:
			board._frame.scroll_by(WHEEL_STEP)
