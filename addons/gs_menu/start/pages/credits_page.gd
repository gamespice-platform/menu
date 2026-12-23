extends Control
## Credits for what the game itself ships, by tab. Workshop items are credited on their own pages.

const STYLE := preload("../gs_start_style.gd")
const CREDITS := preload("../gs_start_credits.gd")
const TAB_NAMES: PackedStringArray = ["Weapons", "Avatars", "Sounds", "Maps", "Other"]

var menu: Control = null

var _entries: Array[Dictionary] = []
var _list: VBoxContainer = null
var _tab: int = 0


func _ready() -> void:
	var body := STYLE.page_body(self)
	_entries = CREDITS.load_all(menu.get(&"context") if menu != null else {})
	# Open on the first tab that has something.
	for i in CREDITS.CATEGORIES.size():
		if not _of(CREDITS.CATEGORIES[i]).is_empty():
			_tab = i
			break
	body.add_child(STYLE.tabs(TAB_NAMES, _pick, _tab))
	_list = VBoxContainer.new()
	_list.add_theme_constant_override(&"separation", 8)
	body.add_child(_list)
	_pick(_tab)


func _of(category: String) -> Array[Dictionary]:
	return _entries.filter(func(e: Dictionary) -> bool: return e.category == category)


func _pick(index: int) -> void:
	_tab = index
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	var rows := _of(CREDITS.CATEGORIES[index])
	if rows.is_empty():
		_list.add_child(STYLE.text("Nothing listed here for this game.", true))
		return
	for row in rows:
		var card := STYLE.card()
		var v := STYLE.card_body(card)
		v.add_theme_constant_override(&"separation", 2)
		v.add_child(STYLE.text(str(row.name)))
		var by := PackedStringArray()
		for part: String in [str(row.author), str(row.licence)]:
			if part != "":
				by.append(part)
		if not by.is_empty():
			v.add_child(STYLE.text("  |  ".join(by), true))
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
			link.add_theme_color_override(&"font_color", STYLE.palette().accent)
			link.pressed.connect(func() -> void: OS.shell_open(url))
			v.add_child(link)
		_list.add_child(card)
