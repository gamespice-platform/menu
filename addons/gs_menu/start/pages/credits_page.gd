extends Control
## Credits for what the game itself ships, by tab. Workshop items are credited on their own pages.

const STYLE := preload("../gs_start_style.gd")
const CREDITS := preload("../gs_start_credits.gd")
const TAB_NAMES: PackedStringArray = ["Weapons", "Avatars", "Sounds", "Maps", "Other"]

var menu: Control = null

var _entries: Array[Dictionary] = []
var _list: VBoxContainer = null


func _ready() -> void:
	var body := STYLE.page_body(self)
	_entries = CREDITS.load_all(menu.get(&"context") if menu != null else {})
	# Only the tabs that have something in them.
	var names := PackedStringArray()
	var shown := PackedInt32Array()
	for i in CREDITS.CATEGORIES.size():
		var count := _of(CREDITS.CATEGORIES[i]).size()
		if count > 0:
			names.append("%s  %d" % [TAB_NAMES[i], count])
			shown.append(i)
	if shown.is_empty():
		body.add_child(STYLE.empty_state("No credits yet", "This game does not list what it is made of."))
		return
	body.add_child(STYLE.tabs(names, func(tab: int) -> void: _pick(shown[tab])))
	var panel := STYLE.card()
	_list = STYLE.card_body(panel)
	body.add_child(panel)
	_pick(shown[0])


func _of(category: String) -> Array[Dictionary]:
	return _entries.filter(func(e: Dictionary) -> bool: return e.category == category)


func _pick(index: int) -> void:
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	for row in _of(CREDITS.CATEGORIES[index]):
		if _list.get_child_count() > 0:
			_list.add_child(STYLE.hairline())
		_list.add_child(_row(row))


func _row(row: Dictionary) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override(&"separation", 2)
	var title := STYLE.text(str(row.name))
	title.add_theme_font_override(&"font", STYLE.kit().bold())
	v.add_child(title)
	var by := PackedStringArray()
	for part: String in [str(row.author), str(row.licence)]:
		if part != "":
			by.append(part)
	if not by.is_empty():
		v.add_child(STYLE.text(" · ".join(by), true))
	if str(row.note) != "":
		v.add_child(STYLE.text(str(row.note), true))
	var url := str(row.url)
	if url.begins_with("https://") or url.begins_with("http://"):
		var link := LinkButton.new()
		link.text = url
		link.clip_text = true
		link.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		link.custom_minimum_size = Vector2(1, 0)
		link.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		link.add_theme_font_size_override(&"font_size", STYLE.SIZE_SMALL)
		link.pressed.connect(func() -> void: OS.shell_open(url))
		v.add_child(link)
	return v
