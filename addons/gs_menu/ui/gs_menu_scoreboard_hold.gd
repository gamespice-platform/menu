extends Node
## Child of a board the menu's held key put up: alt-tab with the key down sends no release event, so this lets go of it.


## The key went down. A board already up was opened by the game (a match summary): not ours to take down on focus loss.
static func press(board: GSMenuScoreboard) -> void:
	var was_up := board.is_open()
	board.open()
	if was_up:
		return
	var hold := new()
	board.add_child(hold)
	board.closed.connect(hold.queue_free, CONNECT_ONE_SHOT)


func _notification(what: int) -> void:
	# Freed only at the frame's end: a closed board's watcher must not release the next one.
	if is_queued_for_deletion():
		return
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		(get_parent() as GSMenuScoreboard).release()
