extends VBoxContainer
## The start menu's map grid: a picture per map, a search, filters by kind and by game mode, and one clear selection.
## Rows are what the in-game map menu shows (`id`, `name`, `detail`, `banner`/`thumbnail`) plus `image` (another name
## for the picture), `group` (the filter chip it is under), `modes` (the modes it can host; none means every mode) and
## `downloaded` (absent means it is in the build). Only the cards in view exist, so 1000 maps cost what 30 do.

signal picked(id: String)
## [method picture_of] gave the colour card for [param id] and its picture is here now.
signal pictured(id: String)

const STYLE := preload("gs_start_style.gd")
const PICKER := preload("../ui/gs_menu_picker.gd")
const MAPS := preload("../runtime/gs_menu_maps.gd")
const INFO := preload("../runtime/gs_menu_map_info.gd")

const GAP := 12.0
const CARD_WIDTH := 176.0
const CARD_WIDTH_NARROW := 148.0
const CAPTION := 50.0
const MIN_HEIGHT := 190.0
## Pictures asked for at once; each may be a download.
const FETCHES := 3
## More kinds than this become a drop-down instead of chips.
const MAX_CHIPS := 7

## Given a row without a picture, returns (or awaits) its Texture2D or null.
var picture_fn: Callable = Callable()
## What the first, empty id is called here.
var none_name := "Default map"
var none_detail := "The game picks"
## False when one row is always chosen, so there is no default card. Set before [method set_rows].
var offer_default := true
## What a row is called in the search box and the count. Set before [method set_rows].
var noun := "map":
	set(value):
		noun = value
		if _search != null:
			_search.placeholder_text = "Search %ss" % value

var _rows: Array[Dictionary] = []
var _shown: Array[int] = []
var _selected := ""
var _mode := ""
## The modes the grid can browse: a map any of them hosts is listed, whichever is chosen. Empty lists the chosen mode's.
var browse_modes := PackedStringArray()
## The mode has no default map: one of its maps is always chosen.
var _needs_map := false
var _group := ""
var _search: LineEdit = null
var _filters: HFlowContainer = null
var _count: Label = null
var _sorter: OptionButton = null
var _scroll: ScrollContainer = null
var _canvas: Control = null
var _empty: Label = null
var _note: Label = null
var _note_text := ""
var _cards: Dictionary[int, Card] = {}
var _spare: Array[Card] = []
var _columns := 1
var _cell := Vector2.ONE
var _pictures := {}
var _asking := {}
var _wanted: Array[String] = []
var _fetching := 0
var _loading := false
var _loading_row: HBoxContainer = null


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override(&"separation", 10)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override(&"separation", 12)
	add_child(bar)
	_search = STYLE.line_edit("Search %ss" % noun)
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.clear_button_enabled = true
	_search.text_changed.connect(func(_text: String) -> void: _refilter(true))
	_search.text_submitted.connect(func(_text: String) -> void:
		if not _shown.is_empty():
			_pick(str(_rows[_shown[0]]["id"])))
	bar.add_child(_search)
	var orders: Array = []
	for value in INFO.SORTS:
		orders.append({"value": value, "label": INFO.SORT_LABELS[value]})
	_sorter = STYLE.option(orders, INFO.sort)
	_sorter.name = "Sort"
	_sorter.custom_minimum_size.x = 170.0
	_sorter.tooltip_text = "Sort %ss" % noun
	_sorter.visible = false
	_sorter.item_selected.connect(func(at: int) -> void:
		INFO.sort = INFO.SORTS[at]
		_refilter(true))
	bar.add_child(_sorter)
	_count = STYLE.text("", true)
	_count.autowrap_mode = TextServer.AUTOWRAP_OFF
	_count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(_count)
	_filters = HFlowContainer.new()
	_filters.add_theme_constant_override(&"h_separation", 8)
	_filters.add_theme_constant_override(&"v_separation", 8)
	add_child(_filters)
	_loading_row = HBoxContainer.new()
	_loading_row.name = "Loading"
	_loading_row.add_theme_constant_override(&"separation", 10)
	_loading_row.add_child(Spinner.new())
	_loading_row.add_child(STYLE.text("Loading %ss…" % noun, true))
	(_loading_row.get_child(1) as Label).autowrap_mode = TextServer.AUTOWRAP_OFF
	_loading_row.visible = _loading
	add_child(_loading_row)
	_scroll = STYLE.SCROLL.new()
	_scroll.name = "Maps"
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.custom_minimum_size.y = MIN_HEIGHT
	add_child(_scroll)
	_canvas = Control.new()
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_canvas)
	_note = STYLE.text("", true)
	_note.name = "Note"
	add_child(_note)
	set_note(_note_text)
	_empty = STYLE.text("No map matches. Clear the search or pick another filter.", true)
	_empty.visible = false
	add_child(_empty)
	_scroll.get_v_scroll_bar().value_changed.connect(func(_at: float) -> void: _layout())
	_canvas.resized.connect(_layout)
	_scroll.resized.connect(_layout)
	_refilter(false)


## Replaces the list; the selection and the filters stay when they still exist. A row whose `map_kind` is the id of
## one of [param modes] hosts that mode alone; [param kinds] makes those modes filter chips as well.
func set_rows(rows: Array, modes: Array = [], kinds: bool = false) -> void:
	var names := {}
	for mode: Dictionary in modes:
		names[str(mode.get("id", ""))] = str(mode.get("name", mode.get("id", "")))
	_rows.clear()
	_pictures.erase("")
	for entry: Variant in rows:
		if entry is Dictionary:
			var row: Dictionary = (entry as Dictionary).duplicate()
			row["id"] = str(row.get("id", ""))
			var kind := str(row.get("map_kind", ""))
			if not row.has("modes") and names.has(kind):
				row["modes"] = [kind]
			# Modes listed as cards are not maps, and have no phase.
			if noun == "map":
				row["phase"] = INFO.phase_of(str(row["id"]), row.get("phase", ""))
			if kinds and str(row.get("group", "")) == "" and _one_mode(row) != "":
				row["group"] = str(names.get(_one_mode(row), ""))
			_rows.append(row)
		elif str(entry) != "":
			_rows.append({"id": str(entry), "name": str(entry)})
	if offer_default and _rows.all(func(row: Dictionary) -> bool: return str(row["id"]) != ""):
		_rows.push_front({"id": ""})
	for row in _rows:
		if row["id"] == "":
			row["name"] = none_name
			row["detail"] = none_detail
	if not has(_selected):
		_selected = ""
	if is_node_ready():
		_build_filters()
		_refilter(false)


## Hides maps that cannot host [param mode] ("" shows all). A selection it hides goes back to the default, or with
## [param needs_map] to the mode's first map, one already here before one to download.
func set_mode(mode: String, needs_map: bool = false) -> void:
	_mode = mode
	_needs_map = needs_map
	_pictures.erase("")
	if _selected != "" and not _hosts(row_of(_selected)):
		_pick("")
	if _needs_map and _selected == "":
		var first := _first_map()
		if first != "":
			_pick(first)
	if is_node_ready():
		_refilter(false)


## A turning arc above the cards while the list is still being read.
func set_loading(on: bool) -> void:
	_loading = on
	if _loading_row != null:
		_loading_row.visible = on


## A line under the maps, such as why some are missing; "" hides it.
func set_note(text: String) -> void:
	_note_text = text
	if _note != null:
		_note.text = text
		_note.visible = text != ""


func select(id: String) -> void:
	if has(id):
		_pick(id)
		_reveal.call_deferred()


func selected() -> String:
	return _selected


func has(id: String) -> bool:
	return _rows.any(func(row: Dictionary) -> bool: return row["id"] == id)


func row_of(id: String) -> Dictionary:
	for row in _rows:
		if row["id"] == id:
			return row
	return {}


## Maps listed now, without the default entry.
func shown_count() -> int:
	return _shown.filter(func(i: int) -> bool: return _rows[i]["id"] != "").size()


## The picture for [param row] if it is known now, else the colour every client gives that map.
func picture_of(row: Dictionary) -> Texture2D:
	var id := str(row.get("id", ""))
	if id == "" and not row.has("image") and not row.has("banner") and not row.has("thumbnail"):
		return _none_picture()
	if not _pictures.has(id):
		var item := row.duplicate()
		if row.has("image"):
			item["banner"] = row["image"]
		# The game's own picture first: it is the one the M menu draws.
		var found := INFO.picture(id)
		if found == null:
			found = PICKER.picture_texture(item)
		if found == null:
			_ask(id)
			return MAPS.generated_banner(id)
		_pictures[id] = found
	return _pictures[id]


## The default entry's picture: the maps the game may pick from, up to four of their real pictures in one.
func _none_picture() -> Texture2D:
	if _pictures.has(""):
		return _pictures[""]
	var found: Array[Texture2D] = []
	var looked := 0
	for row in _rows:
		var id := str(row["id"])
		if id == "" or not _hosts(row):
			continue
		var picture := picture_of(row)
		if _pictures.has(id):
			found.append(picture)
		looked += 1
		if looked == 4:
			break
	if found.is_empty():
		return MAPS.generated_banner("")
	var made := _mosaic(found)
	# Kept once nothing more can arrive for it; until then the next picture makes it again.
	if found.size() == looked:
		_pictures[""] = made
	return made


static func _mosaic(pictures: Array[Texture2D]) -> Texture2D:
	var count := 4 if pictures.size() >= 4 else (2 if pictures.size() >= 2 else 1)
	if count == 1:
		return pictures[0]
	var tile := Vector2i(160, 90) if count == 4 else Vector2i(160, 180)
	var whole := Image.create_empty(320, 180, false, Image.FORMAT_RGBA8)
	for i in count:
		var from := pictures[i].get_image()
		if from == null or (from.is_compressed() and from.decompress() != OK):
			return pictures[0]
		from.convert(Image.FORMAT_RGBA8)
		# Cropped to the tile's shape first, so nothing is squashed.
		var shape := Vector2(tile)
		var cut := Vector2i(shape * minf(from.get_width() / shape.x, from.get_height() / shape.y))
		var part := from.get_region(Rect2i((from.get_size() - cut) / 2, cut))
		part.resize(tile.x, tile.y, Image.INTERPOLATE_BILINEAR)
		whole.blit_rect(part, Rect2i(Vector2i.ZERO, tile), Vector2i((i % 2) * tile.x, int(i / 2.0) * tile.y))
	return ImageTexture.create_from_image(whole)


static func _one_mode(row: Dictionary) -> String:
	var modes: Variant = row.get("modes", [])
	return str((modes as Array)[0]) if modes is Array and (modes as Array).size() == 1 else ""


func _first_map() -> String:
	var found := ""
	for row in _rows:
		if row["id"] != "" and _hosts(row):
			if bool(row.get("downloaded", true)):
				return str(row["id"])
			if found == "":
				found = str(row["id"])
	return found


func _listed(row: Dictionary) -> bool:
	var modes: Variant = row.get("modes", [])
	if browse_modes.is_empty() or not (modes is Array) or (modes as Array).is_empty():
		return _hosts(row)
	return Array(browse_modes).any(func(mode: String) -> bool: return (modes as Array).has(mode))


func _hosts(row: Dictionary) -> bool:
	var modes: Variant = row.get("modes", [])
	return _mode == "" or not (modes is Array) or (modes as Array).is_empty() or (modes as Array).has(_mode)


func _build_filters() -> void:
	for child in _filters.get_children():
		child.queue_free()
	var groups := PackedStringArray()
	var local := false
	var online := false
	for row in _rows:
		var group := str(row.get("group", ""))
		if group != "" and not groups.has(group):
			groups.append(group)
		if row["id"] != "":
			local = local or bool(row.get("downloaded", true))
			online = online or not bool(row.get("downloaded", true))
	if groups.size() < 2:
		groups.clear()
	var names := PackedStringArray(["All"])
	var values := PackedStringArray([""])
	for group in groups:
		names.append(group)
		values.append(group)
	if local and online:
		names.append("Ready to play")
		values.append("*local")
	if not values.has(_group):
		_group = ""
	_filters.visible = names.size() > 1
	if names.size() > MAX_CHIPS + 1:
		var choices: Array = []
		for i in names.size():
			choices.append({"value": values[i], "label": "All kinds" if i == 0 else names[i]})
		var drop := STYLE.option(choices, _group)
		drop.custom_minimum_size.x = 220.0
		drop.item_selected.connect(func(at: int) -> void: _set_group(values[at]))
		_filters.add_child(drop)
	elif names.size() > 1:
		var chips := STYLE.tabs(names, func(at: int) -> void: _set_group(values[at]), values.find(_group))
		chips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_filters.add_child(chips)


func _set_group(group: String) -> void:
	_group = group
	_refilter(true)


func _refilter(to_top: bool) -> void:
	var words := _search.text.to_lower().replace("_", " ").replace("-", " ").split(" ", false)
	_shown.clear()
	for i in _rows.size():
		var row := _rows[i]
		if row["id"] == "":
			if words.is_empty() and _group == "" and not _needs_map:
				_shown.append(i)
			continue
		if not _listed(row):
			continue
		if _group == "*local":
			if not bool(row.get("downloaded", true)):
				continue
		elif _group != "" and str(row.get("group", "")) != _group:
			continue
		var text := ("%s %s %s %s %s" % [row["id"], row.get("name", ""), row.get("detail", ""), row.get("group", ""), row.get("phase", "")]).to_lower().replace("_", " ").replace("-", " ")
		if words.is_empty() or Array(words).all(func(word: String) -> bool: return text.contains(word)):
			_shown.append(i)
	# The default card stays first whatever the order.
	var lead: Array = _shown.filter(func(i: int) -> bool: return _rows[i]["id"] == "")
	var rest: Array = _shown.filter(func(i: int) -> bool: return _rows[i]["id"] != "")
	_shown.assign(lead + INFO.order(rest, INFO.sort if noun == "map" else INFO.SORT_DEFAULT, func(i: int) -> Array:
		return [_rows[i].get("phase", ""), _rows[i].get("name", _rows[i]["id"])]))
	_sorter.visible = noun == "map" and _rows.size() > 2
	_sorter.select(INFO.SORTS.find(INFO.sort))
	var maps := shown_count()
	_count.text = "%d %s%s" % [maps, noun, "" if maps == 1 else "s"]
	_empty.visible = _shown.is_empty()
	var focused := ""
	for at: int in _cards.keys():
		if _cards[at].has_focus():
			focused = _cards[at].id
		_retire(at)
	if to_top:
		_scroll.scroll_vertical = 0
	_layout()
	for c: Card in _cards.values():
		if focused != "" and c.id == focused:
			c.grab_focus()


func _layout() -> void:
	if _canvas == null or _canvas.size.x < 1.0:
		return
	var width := _canvas.size.x - 8.0
	var want := CARD_WIDTH_NARROW if width < 560.0 else CARD_WIDTH
	_columns = maxi(1, int((width + GAP) / (want + GAP)))
	var card := Vector2(floorf((width - GAP * (_columns - 1)) / _columns), 0.0)
	card.y = floorf(card.x * 9.0 / 16.0) + CAPTION
	_cell = card + Vector2(GAP, GAP)
	var lines := ceili(float(_shown.size()) / _columns)
	var tall := maxf(0.0, lines * _cell.y - GAP + 6.0)
	if not is_equal_approx(_canvas.custom_minimum_size.y, tall):
		_canvas.custom_minimum_size.y = tall
	# One line past each edge, so the arrow keys always have a card to move to.
	var first := maxi(0, int(_scroll.scroll_vertical / _cell.y) - 1) * _columns
	var last := mini(_shown.size(), (int((_scroll.scroll_vertical + _scroll.size.y) / _cell.y) + 2) * _columns)
	for at: int in _cards.keys():
		if at < first or at >= last:
			_retire(at)
	for at in range(first, last):
		if not _cards.has(at):
			_cards[at] = _take()
			_fill(_cards[at], _rows[_shown[at]])
		var c := _cards[at]
		c.position = Vector2(at % _columns, floori(float(at) / _columns)) * _cell + Vector2(2.0, 3.0)
		c.size = card


func _take() -> Card:
	var c: Card = _spare.pop_back() if not _spare.is_empty() else null
	if c == null:
		c = Card.new()
		c.build()
		c.pressed.connect(func() -> void: _pick(c.id))
		_canvas.add_child(c)
	c.visible = true
	return c


func _retire(at: int) -> void:
	var c := _cards[at]
	_cards.erase(at)
	if c.has_focus():
		c.release_focus()
	c.visible = false
	_spare.append(c)


func _fill(c: Card, row: Dictionary) -> void:
	var id := str(row["id"])
	c.id = id
	c.title.text = str(row.get("name", id))
	c.detail.text = str(row.get("detail", ""))
	c.tooltip_text = c.title.text
	c.badge.visible = not bool(row.get("downloaded", true))
	c.set_chosen(id == _selected)
	c.set_phase(str(row.get("phase", "")))
	c.picture.texture = picture_of(row)


func _ask(id: String) -> void:
	if id == "" or not picture_fn.is_valid() or _asking.has(id):
		return
	_asking[id] = true
	_wanted.append(id)
	_fetch_next.call_deferred()


func _fetch_next() -> void:
	while _fetching < FETCHES and not _wanted.is_empty():
		# Newest first: that is what is on screen after a long scroll.
		var id: String = _wanted.pop_back()
		_fetching += 1
		_fetch(id)


func _fetch(id: String) -> void:
	var got: Variant = await picture_fn.call(row_of(id))
	_fetching -= 1
	if not is_inside_tree():
		return
	if got is Texture2D:
		_pictures[id] = got
		for c: Card in _cards.values():
			if c.id == id:
				c.picture.texture = got
		pictured.emit(id)
		if not _pictures.has(""):
			for c: Card in _cards.values():
				if c.id == "":
					c.picture.texture = picture_of(row_of(""))
			pictured.emit("")
	# Next frame: pictures that are there at once would otherwise all be decoded in one.
	await get_tree().process_frame
	if not is_inside_tree():
		return
	_fetch_next.call_deferred()


func _pick(id: String) -> void:
	_selected = id
	for c: Card in _cards.values():
		c.set_chosen(c.id == id)
	picked.emit(id)


func _reveal() -> void:
	# The scroll holds its top until the page has a layout.
	while is_inside_tree() and is_visible_in_tree() and not _scroll.follow_focus:
		await get_tree().process_frame
	for at in _shown.size():
		if _rows[_shown[at]]["id"] == _selected:
			_scroll.scroll_vertical = int(maxf(0.0, floorf(float(at) / _columns) * _cell.y - _cell.y * 0.5))
			_layout()
			return


## One map: its picture, its name, and a frame that says which one is chosen.
class Card:
	extends Button

	var id := ""
	var picture: TextureRect = null
	var title: Label = null
	var detail: Label = null
	var badge: Label = null
	var tick: Label = null
	var phase: Label = null

	func build() -> void:
		var p := STYLE.palette()
		var kit := STYLE.kit()
		clip_contents = true
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		toggle_mode = true
		add_theme_stylebox_override(&"normal", kit.box(Color(p.surface, 0.9), STYLE.RADIUS, p.line, 1))
		add_theme_stylebox_override(&"hover", kit.box(Color(p.card_hover, 0.95), STYLE.RADIUS, Color(p.accent, 0.6), 2))
		for state: StringName in [&"pressed", &"hover_pressed"]:
			add_theme_stylebox_override(state, kit.box(Color(p.surface, 0.9).blend(Color(p.accent, 0.24)), STYLE.RADIUS, p.accent, 3))
		add_theme_stylebox_override(&"focus", kit.focus_ring(0.8))
		var column := VBoxContainer.new()
		column.add_theme_constant_override(&"separation", 0)
		add_child(column)
		column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 4)
		picture = TextureRect.new()
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
		column.add_child(picture)
		title = _line(STYLE.SIZE_BODY, p.text)
		detail = _line(STYLE.SIZE_SMALL, p.muted)
		var words := MarginContainer.new()
		for side: StringName in [&"margin_left", &"margin_right"]:
			words.add_theme_constant_override(side, 6)
		var lines := VBoxContainer.new()
		lines.custom_minimum_size.y = CAPTION - 6.0
		lines.alignment = BoxContainer.ALIGNMENT_CENTER
		lines.add_theme_constant_override(&"separation", -2)
		lines.add_child(title)
		lines.add_child(detail)
		words.add_child(lines)
		column.add_child(words)
		badge = _tag("Download", Color(0, 0, 0, 0.72), p.text)
		badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 10)
		badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		tick = _tag("Selected", p.accent, Color(0.03, 0.05, 0.06))
		tick.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 10)
		phase = _tag("", Color(0, 0, 0, 0.78), p.text)
		phase.name = "Phase"
		phase.visible = false
		_ignore_mouse(self)

	## The phase chip, at the picture's lower left.
	func set_phase(value: String) -> void:
		phase.visible = value != ""
		if value == "":
			return
		phase.text = INFO.label(value)
		phase.add_theme_color_override(&"font_color", INFO.colour(value))
		phase.reset_size()
		phase.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 10)
		phase.offset_top -= CAPTION - 4.0
		phase.offset_bottom -= CAPTION - 4.0
		phase.grow_vertical = Control.GROW_DIRECTION_BEGIN

	func set_chosen(on: bool) -> void:
		set_pressed_no_signal(on)
		tick.visible = on

	func _pressed() -> void:
		set_pressed_no_signal(true)

	func _line(font_size: int, colour: Color) -> Label:
		var l := STYLE.kit().label("", font_size, colour)
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		return l

	func _tag(words: String, fill: Color, ink: Color) -> Label:
		var l := STYLE.kit().label(words, STYLE.SIZE_SMALL, ink)
		l.add_theme_stylebox_override(&"normal", STYLE.kit().box(fill, 5, Color(0, 0, 0, 0), 0, Vector4(7, 2, 7, 2)))
		add_child(l)
		return l

	func _ignore_mouse(of: Control) -> void:
		for child in of.find_children("*", "Control", true, false):
			(child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE


class Spinner extends Control:
	const SIZE := 28.0
	const TURNS_PER_SEC := 1.0

	var _angle := 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(SIZE, SIZE)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		_angle = fmod(_angle + delta * TAU * TURNS_PER_SEC, TAU)
		queue_redraw()

	func _draw() -> void:
		draw_arc(size / 2.0, SIZE * 0.4, _angle, _angle + TAU * 0.7, 32, get_theme_color(&"font_color", &"Label"), 3.0, true)
