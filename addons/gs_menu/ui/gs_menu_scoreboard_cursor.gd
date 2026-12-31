extends GSSimScoreboardCursor

## Hold the scoreboard and right-click: the board stays up with a free cursor after the key is let go. A left-click on a player asks for their profile and a right-click opens their menu ([GSMenuScoreboardPlayers]); a right-click elsewhere, the key again or Escape puts the board away. In [code]gs_pointer_modal[/code] while engaged, so nobody takes the pointer back or opens the menu for its loss.
##
## [GSMenuScoreboard] loads this when a board is made and never preloads it: this script names that class, and a script held as a constant by the class it names is never freed, nor is what the two hold (6 MB in Fatal Contact).

const WHEEL_STEP := 60.0

var _was: Input.MouseMode = Input.MOUSE_MODE_VISIBLE


func is_pointer_mode() -> bool:
	return is_in_group(&"gs_pointer_modal")


func release() -> void:
	stock_release()
