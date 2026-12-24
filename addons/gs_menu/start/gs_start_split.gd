extends Control
## A big card (the maps) beside a column of cards that scrolls by itself, so the grid fills the page and
## the bar under it never leaves the window. On a narrow page the column goes under the card and all of it scrolls.

const STYLE := preload("gs_start_style.gd")
const SCROLL := preload("gs_start_scroll.gd")
## Narrower than this, one column.
const TWO_COLUMNS := 860.0
const SIDE_WIDTH := 420.0
## The scroll bar sits in this, not over the fields.
const BAR_ROOM := 10

var main: PanelContainer = null
var side: VBoxContainer = null
## Hidden when the page has nothing for it (a game with one map).
var use_main := true:
	set(value):
		use_main = value
		_fit()

var _form: BoxContainer = null
var _side_scroll: ScrollContainer = null
var _side_room: MarginContainer = null


func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var body := STYLE.page_body(self, 0.0)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	(body.get_parent() as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL
	_form = BoxContainer.new()
	_form.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_form.add_theme_constant_override(&"separation", 14)
	body.add_child(_form)
	main = STYLE.card()
	main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_form.add_child(main)
	_side_scroll = SCROLL.new()
	_side_scroll.name = "Side"
	_form.add_child(_side_scroll)
	_side_room = MarginContainer.new()
	_side_room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_side_scroll.add_child(_side_room)
	side = VBoxContainer.new()
	side.add_theme_constant_override(&"separation", 14)
	_side_room.add_child(side)
	resized.connect(_fit)
	_fit()


func _fit() -> void:
	if _side_room == null:
		return
	var wide := size.x >= TWO_COLUMNS and use_main
	main.visible = use_main
	main.custom_minimum_size.y = 0.0 if wide else clampf(size.y * 0.85, 300.0, 640.0)
	_form.vertical = not wide
	_side_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if wide else ScrollContainer.SCROLL_MODE_DISABLED
	_side_scroll.custom_minimum_size.x = clampf(size.x * 0.36, 320.0, SIDE_WIDTH) if wide else 0.0
	_side_scroll.size_flags_horizontal = Control.SIZE_FILL if wide else Control.SIZE_EXPAND_FILL
	_side_room.add_theme_constant_override(&"margin_right", BAR_ROOM if wide else 0)
