extends ScrollContainer
## A page's scroll that always opens at the top. A page grabs focus while it is shown, before the
## containers are laid out; following that focus scrolls against sizes that are not real yet, and the
## offset stays until the window is resized. So focus is followed only once the page has been drawn.

## Laid-out frames before the focus is followed.
const SETTLE_FRAMES := 3

var _frames: int = 0


func _init() -> void:
	name = "Scroll"
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED


func _notification(what: int) -> void:
	if what == NOTIFICATION_ENTER_TREE or what == NOTIFICATION_VISIBILITY_CHANGED:
		to_top()


## Back to the top, and held there until what was just put in has a layout.
func to_top() -> void:
	follow_focus = false
	scroll_vertical = 0
	_frames = 0
	set_process(true)


func _process(_delta: float) -> void:
	if not is_visible_in_tree() or size.y <= 1.0:
		return
	scroll_vertical = 0
	_frames += 1
	if _frames >= SETTLE_FRAMES:
		follow_focus = true
		set_process(false)
