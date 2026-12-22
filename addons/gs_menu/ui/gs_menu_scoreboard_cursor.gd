extends Node

## Hold the scoreboard and right-click: the board stays up with a free cursor after the key is let go. A right-click, the key again or Escape puts it away. In [code]gs_pointer_modal[/code] while engaged, so nobody takes the pointer back or opens the menu for its loss.

var _was: Input.MouseMode = Input.MOUSE_MODE_VISIBLE


func is_pointer_mode() -> bool:
	return is_in_group(&"gs_pointer_modal")


func release() -> void:
	remove_from_group(&"gs_pointer_modal")
	Input.mouse_mode = _was


## Ahead of the menu's and the game's own: they are further up the tree.
func _unhandled_input(event: InputEvent) -> void:
	var board := get_parent() as Control
	if board == null or not board.visible:
		return
	var sticky := is_pointer_mode()
	var click := event as InputEventMouseButton
	if click != null:
		if click.pressed and click.button_index == MOUSE_BUTTON_RIGHT:
			if sticky:
				board.call(&"close")
			else:
				_was = Input.mouse_mode
				add_to_group(&"gs_pointer_modal")
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif not sticky:
			return
		get_viewport().set_input_as_handled()
		return
	var key := event as InputEventKey
	if sticky and key != null and key.pressed and not key.echo and key.physical_keycode == KEY_ESCAPE:
		board.call(&"close")
		get_viewport().set_input_as_handled()
