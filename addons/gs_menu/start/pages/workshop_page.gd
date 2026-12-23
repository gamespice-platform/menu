extends Control
## The in-game Workshop: browse, search and filter community packs, subscribe to them, and read
## one item's page with its credits. Signed out it browses; subscribing asks the menu to sign in.
## on_shown args: item (a pack id to open).

const STYLE := preload("../gs_start_style.gd")
const API := preload("../gs_start_api.gd")
const DETAIL := preload("../gs_start_workshop_item.gd")
const PER_PAGE := 24
const CARD_WIDTH := 320.0
const SEARCH_DELAY := 0.35
const SORTS: Array = [
	{"value": "popular", "label": "Most subscribed"},
	{"value": "new", "label": "Newest"},
	{"value": "updated", "label": "Recently updated"},
	{"value": "name", "label": "Name"},
]

var menu: Control = null

var _browse: VBoxContainer = null
var _detail: VBoxContainer = null
var _sign_in: Control = null
var _search: LineEdit = null
var _game: OptionButton = null
var _kind: OptionButton = null
var _sort: OptionButton = null
var _status: Label = null
var _grid: HFlowContainer = null
var _previous: Button = null
var _next: Button = null
var _page_label: Label = null
var _timer: Timer = null

var _page: int = 1
var _serial: int = 0
var _item_serial: int = 0
var _loaded: bool = false
var _auth: Object = null
var _subscribed: Dictionary[int, bool] = {}
var _pictures: Dictionary = {}


func _ready() -> void:
	var body := STYLE.page_body(self, 1080.0)
	_browse = VBoxContainer.new()
	_browse.add_theme_constant_override(&"separation", 14)
	body.add_child(_browse)
	_detail = VBoxContainer.new()
	_detail.add_theme_constant_override(&"separation", 14)
	_detail.visible = false
	body.add_child(_detail)
	_build_browse()


func on_shown(args: Dictionary) -> void:
	if _grid == null:
		return
	_follow(API.auth_of(menu))
	_sign_in.visible = not API.signed_in(menu)
	var item := API.number_of(args, "item")
	if item > 0:
		_open_item(item)
	if not _loaded:
		_load()


func _unhandled_key_input(event: InputEvent) -> void:
	if is_visible_in_tree() and _detail.visible and event.is_action_pressed(&"ui_cancel"):
		_close_item()
		accept_event()


func _build_browse() -> void:
	var banner := HFlowContainer.new()
	banner.add_theme_constant_override(&"h_separation", 14)
	banner.add_child(STYLE.kit().label("Sign in to subscribe to packs.", STYLE.SIZE_BODY, STYLE.palette().muted))
	var sign_in := STYLE.button("Sign in", true)
	sign_in.pressed.connect(_ask_sign_in)
	banner.add_child(sign_in)
	_sign_in = banner
	_browse.add_child(banner)

	var filters := HFlowContainer.new()
	filters.add_theme_constant_override(&"h_separation", 10)
	filters.add_theme_constant_override(&"v_separation", 8)
	_browse.add_child(filters)
	_search = STYLE.line_edit("Search the Workshop")
	_search.custom_minimum_size.x = 260.0
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.clear_button_enabled = true
	_search.text_changed.connect(func(_text: String) -> void: _timer.start())
	_search.text_submitted.connect(func(_text: String) -> void: _refilter())
	filters.add_child(_search)
	var games: Array = [{"value": "", "label": "All games"}]
	var here := API.context_string(menu, "game_id")
	if here != "":
		games.push_front({"value": here, "label": "This game"})
	_game = _filter(filters, games, 190.0)
	_kind = _filter(filters, [{"value": "", "label": "All kinds"}], 170.0)
	_sort = _filter(filters, SORTS, 190.0)

	_status = STYLE.status_line()
	_browse.add_child(_status)
	_grid = HFlowContainer.new()
	_grid.add_theme_constant_override(&"h_separation", 14)
	_grid.add_theme_constant_override(&"v_separation", 14)
	_browse.add_child(_grid)

	var pager := HFlowContainer.new()
	pager.add_theme_constant_override(&"h_separation", 14)
	_browse.add_child(pager)
	_previous = STYLE.button("Previous")
	_previous.pressed.connect(_turn.bind(-1))
	pager.add_child(_previous)
	_page_label = STYLE.kit().label("", STYLE.SIZE_BODY, STYLE.palette().muted)
	_page_label.custom_minimum_size.y = STYLE.CONTROL_HEIGHT
	_page_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pager.add_child(_page_label)
	_next = STYLE.button("Next")
	_next.pressed.connect(_turn.bind(1))
	pager.add_child(_next)

	_timer = Timer.new()
	_timer.one_shot = true
	_timer.wait_time = SEARCH_DELAY
	_timer.timeout.connect(_refilter)
	add_child(_timer)


func _filter(row: Control, choices: Array, width: float) -> OptionButton:
	var option := STYLE.option(choices)
	option.custom_minimum_size.x = width
	option.item_selected.connect(func(_index: int) -> void: _refilter())
	row.add_child(option)
	return option


func _follow(auth: Object) -> void:
	if auth == _auth:
		return
	_auth = auth
	_loaded = false
	if auth == null:
		return
	if auth.has_signal(&"signed_in"):
		auth.connect(&"signed_in", func(_identity: Variant) -> void: _session_changed())
	if auth.has_signal(&"signed_out"):
		auth.connect(&"signed_out", _session_changed)


func _session_changed() -> void:
	_subscribed.clear()
	_sign_in.visible = not API.signed_in(menu)
	_close_item()
	_load()


func _ask_sign_in() -> void:
	if menu != null:
		menu.call(&"request_sign_in")


func _refilter() -> void:
	_timer.stop()
	_page = 1
	_load()


func _turn(step: int) -> void:
	_page = maxi(_page + step, 1)
	_load()


func _query() -> Dictionary:
	var query := {"page": _page, "per": PER_PAGE, "sort": str(STYLE.option_value(_sort, "popular"))}
	var words := _search.text.strip_edges()
	if words != "":
		query["q"] = words
	for row: Array in [["game", _game], ["kind", _kind]]:
		var option: OptionButton = row[1]
		var value := str(STYLE.option_value(option, ""))
		if value != "":
			query[row[0]] = value
	return query


func _load() -> void:
	_serial += 1
	var serial := _serial
	_loaded = true
	STYLE.set_status(_status, "Loading the Workshop...", "busy")
	var res: Dictionary = await API.fetch(self, menu, "workshop/catalog", _query())
	if serial != _serial:
		return
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	if not res["ok"]:
		_loaded = false
		STYLE.set_status(_status, str(res["message"]), "error")
		_previous.visible = false
		_next.visible = false
		_page_label.text = ""
		return
	var data: Dictionary = res["data"]
	_read_subscribed(data)
	_read_facets(data)
	var items := API.rows_of(data, "items")
	STYLE.set_status(_status, "No packs match. Try another search, or All games." if items.is_empty() else "")
	for item in items:
		_grid.add_child(_card(item))
	var total := API.number_of(data, "total", items.size())
	var per := maxi(API.number_of(data, "per", PER_PAGE), 1)
	var pages := maxi(ceili(float(total) / float(per)), 1)
	_previous.visible = pages > 1
	_next.visible = pages > 1
	_previous.disabled = _page <= 1
	_next.disabled = _page >= pages
	_page_label.text = "%d packs, page %d of %d" % [total, _page, pages] if total > 0 else ""


func _read_subscribed(data: Dictionary) -> void:
	var ids: Variant = data.get("subscribed")
	if ids is Array:
		for id: Variant in ids:
			_subscribed[int(id)] = true


## The game and kind lists come from the whole catalog, so picking one never empties the others.
func _read_facets(data: Dictionary) -> void:
	var facets: Variant = data.get("facets")
	if not facets is Dictionary:
		return
	var here := API.context_string(menu, "game_id").to_lower()
	var games: Array = []
	for game in API.rows_of(facets, "games"):
		var url := API.string_of(game, "url")
		if here == "" or url.to_lower() != here:
			games.append({"value": str(API.number_of(game, "id")), "label": API.string_of(game, "name")})
	_add_choices(_game, games)
	var kinds: Array = []
	var named: Variant = (facets as Dictionary).get("kinds")
	if named is Array:
		for kind: Variant in named:
			kinds.append({"value": str(kind), "label": str(kind).capitalize()})
	_add_choices(_kind, kinds)


func _add_choices(option: OptionButton, choices: Array) -> void:
	var have: Dictionary[String, bool] = {}
	for i in option.item_count:
		have[str(option.get_item_metadata(i))] = true
	for choice: Dictionary in choices:
		if not have.has(str(choice["value"])):
			option.add_item(str(choice["label"]))
			option.set_item_metadata(option.item_count - 1, choice["value"])


func _card(item: Dictionary) -> Control:
	var id := API.number_of(item, "id")
	var card := STYLE.card()
	card.custom_minimum_size.x = CARD_WIDTH
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := STYLE.card_body(card)
	var art := API.frame(Vector2(0, 150))
	box.add_child(art)
	API.picture(self, menu, API.string_of(item, "image"), art, _pictures)
	var title := STYLE.heading(API.string_of(item, "name"), 2)
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	box.add_child(title)
	var summary := STYLE.text(API.string_of(item, "summary"), true)
	summary.max_lines_visible = 2
	summary.custom_minimum_size = Vector2(1, 38)
	summary.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	box.add_child(summary)
	var owner_row: Variant = item.get("owner")
	var owner_name := API.string_of(owner_row, "name") if owner_row is Dictionary else ""
	var facts := PackedStringArray()
	if owner_name != "":
		facts.append("by " + owner_name)
	facts.append("%d subscribers" % API.number_of(item, "subscribers"))
	box.add_child(STYLE.text("  |  ".join(facts), true))
	var actions := HFlowContainer.new()
	actions.add_theme_constant_override(&"h_separation", 10)
	box.add_child(actions)
	var details := STYLE.button("Details")
	details.pressed.connect(_open_item.bind(id))
	actions.add_child(details)
	actions.add_child(_subscribe_button(id))
	return card


func _subscribe_button(id: int) -> Button:
	var on := _subscribed.has(id)
	var button := STYLE.button("Unsubscribe" if on else "Subscribe", not on)
	button.pressed.connect(_toggle.bind(id, button))
	return button


func _toggle(id: int, button: Button) -> void:
	if not API.signed_in(menu):
		_ask_sign_in()
		return
	var on := not _subscribed.has(id)
	button.disabled = true
	var res: Dictionary = await API.post(menu, "workshop/subscriptions", {"kind": "asset", "itemId": id, "subscribed": on})
	if not res["ok"]:
		STYLE.set_status(_status, str(res["message"]), "error")
		if is_instance_valid(button):
			button.disabled = false
			button.text = "Try again"
			button.tooltip_text = str(res["message"])
		return
	if on:
		_subscribed[id] = true
	else:
		_subscribed.erase(id)
	# The same pack can be on screen twice (its card and its own page).
	if _detail.visible:
		_loaded = false
	if is_instance_valid(button):
		button.disabled = false
		button.text = "Unsubscribe" if on else "Subscribe"
		button.tooltip_text = ""


func _open_item(id: int) -> void:
	_item_serial += 1
	var serial := _item_serial
	_clear_detail()
	_browse.visible = false
	_detail.visible = true
	var back := STYLE.button("All packs")
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back.pressed.connect(_close_item)
	_detail.add_child(back)
	var status := STYLE.status_line()
	_detail.add_child(status)
	STYLE.set_status(status, "Loading...", "busy")
	var res: Dictionary = await API.fetch(self, menu, "workshop/catalog", {"id": id})
	if serial != _item_serial:
		return
	var data: Dictionary = res["data"]
	var items := API.rows_of(data, "items")
	if not res["ok"] or items.is_empty():
		STYLE.set_status(status, str(res["message"]) if not res["ok"] else "That pack is not in the Workshop.", "error")
		return
	STYLE.set_status(status, "")
	_read_subscribed(data)
	var item := items[0]
	DETAIL.fill(_detail, self, menu, item, API.rows_of(data, "credits"), _subscribe_button(id), _pictures)


func _clear_detail() -> void:
	for c in _detail.get_children():
		_detail.remove_child(c)
		c.queue_free()


func _close_item() -> void:
	if not _detail.visible:
		return
	_item_serial += 1
	_detail.visible = false
	_browse.visible = true
	_clear_detail()
	# Subscribing on the item page leaves its card out of date.
	if not _loaded:
		_load()
