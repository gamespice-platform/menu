extends Control
## The in-game Workshop: the community packs this game can load (gs_start_workshop_rule.gd), and nothing
## else. The whole list is read once and narrowed here, so the counts always agree with what is shown.
## Subscribing asks a signed-out player to sign in. on_shown args: item (a pack id to open).

const STYLE := preload("../gs_start_style.gd")
const API := preload("../gs_start_api.gd")
const RULE := preload("../gs_start_workshop_rule.gd")
const DETAIL := preload("../gs_start_workshop_item.gd")
const ART := preload("../gs_start_pack_art.gd")
const SETTINGS := preload("../gs_start_item_settings.gd")
## The most the site sends in one answer.
const FETCH := 100
const PER_PAGE := 24
const CARD_WIDTH := 320.0
const CARD_ART := 132.0
## A press that moves further than this is a drag of the list, not a click on a card.
const CLICK_SLOP := 8.0
const SORTS: Array = [
	{"value": "popular", "label": "Most subscribed"},
	{"value": "new", "label": "Newest"},
	{"value": "updated", "label": "Recently updated"},
	{"value": "name", "label": "Name"},
]

var menu: Control = null

var _browse: VBoxContainer = null
var _detail: VBoxContainer = null
var _summary: Label = null
var _sign_in: Control = null
var _filters: Control = null
var _search: LineEdit = null
var _show: OptionButton = null
var _sort: OptionButton = null
var _status: Label = null
var _retry: Button = null
var _empty: Control = null
var _grid: HFlowContainer = null
## The items the game ships with, each with its switch and settings.
var _included: VBoxContainer = null
var _pager: Control = null
var _previous: Button = null
var _next: Button = null
var _page_label: Label = null

var _items: Array[Dictionary] = []
## The site's whole game list: the rule needs it to know which packs belong to another game.
var _games: Array[Dictionary] = []
var _page: int = 1
var _serial: int = 0
var _item_serial: int = 0
var _loaded: bool = false
var _auth: Object = null
var _subscribed: Dictionary[int, bool] = {}
## The pack whose page is open, 0 for the list.
var _open_id: int = 0
## The line under the open pack's page header.
var _detail_status: Label = null
var _pictures: Dictionary = {}


func _ready() -> void:
	var body := STYLE.page_body(self, 1360.0)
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
	_offer_sign_in()
	var item := API.number_of(args, "item")
	if item > 0:
		_open_item(item)
	if not _loaded:
		_load()


## Back, on any device, leaves an open pack for the list before it leaves the Workshop.
func on_back() -> bool:
	if _detail == null or not _detail.visible:
		return false
	_close_item()
	return true


func _build_browse() -> void:
	_summary = STYLE.text("Packs made by the community for %s." % _game_name(), true)
	_summary.add_theme_font_size_override(&"font_size", STYLE.SIZE_BODY)
	_browse.add_child(_summary)

	var banner := STYLE.card()
	banner.add_theme_stylebox_override(&"panel", STYLE.kit().box(
		Color(STYLE.palette().accent, 0.08), STYLE.PANEL_RADIUS, Color(STYLE.palette().accent, 0.28), 1, Vector4(20, 10, 12, 10)))
	var line := HBoxContainer.new()
	line.add_theme_constant_override(&"separation", 14)
	STYLE.card_body(banner).add_child(line)
	var words := STYLE.text("Sign in to subscribe. Subscribed packs load the next time you play.")
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(words)
	var sign_in := STYLE.button("Sign in", true)
	sign_in.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sign_in.pressed.connect(_ask_sign_in)
	line.add_child(sign_in)
	banner.visible = false
	_sign_in = banner
	_browse.add_child(banner)

	var filters := HFlowContainer.new()
	filters.add_theme_constant_override(&"h_separation", 10)
	filters.add_theme_constant_override(&"v_separation", 8)
	_filters = filters
	_browse.add_child(filters)
	_search = STYLE.line_edit("Search packs")
	_search.custom_minimum_size.x = 260.0
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.clear_button_enabled = true
	_search.text_changed.connect(func(_text: String) -> void: _refilter())
	filters.add_child(_search)
	_show = _filter(filters, [{"value": "", "label": "All kinds"}], 170.0)
	_sort = _filter(filters, SORTS, 190.0)
	filters.visible = false

	_status = STYLE.status_line()
	_status.add_theme_font_size_override(&"font_size", STYLE.SIZE_BODY)
	_browse.add_child(_status)
	_retry = STYLE.button("Try again")
	_retry.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_retry.visible = false
	_retry.pressed.connect(_load)
	_browse.add_child(_retry)
	_empty = _empty_card()
	_browse.add_child(_empty)
	_grid = HFlowContainer.new()
	_grid.add_theme_constant_override(&"h_separation", 14)
	_grid.add_theme_constant_override(&"v_separation", 14)
	_browse.add_child(_grid)
	_included = VBoxContainer.new()
	_included.add_theme_constant_override(&"separation", 14)
	_browse.add_child(_included)

	var pager := HFlowContainer.new()
	pager.add_theme_constant_override(&"h_separation", 14)
	pager.alignment = FlowContainer.ALIGNMENT_CENTER
	pager.visible = false
	_pager = pager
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


## What a game with no packs shows. Most games start out here.
func _empty_card() -> Control:
	var card := STYLE.card()
	card.visible = false
	var row := HFlowContainer.new()
	row.add_theme_constant_override(&"h_separation", 24)
	row.add_theme_constant_override(&"v_separation", 16)
	STYLE.card_body(card).add_child(row)
	row.add_child(ART.plate(Vector2(260, CARD_ART), "map", 0))
	var words := VBoxContainer.new()
	words.custom_minimum_size.x = 300.0
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override(&"separation", 8)
	row.add_child(words)
	words.add_child(STYLE.heading("No packs for %s yet" % _game_name(), 2))
	words.add_child(STYLE.text("Packs that work in %s are listed here as soon as somebody publishes one." % _game_name()))
	return card


## Signing in is only worth asking for when there is a pack to subscribe to.
func _offer_sign_in() -> void:
	_sign_in.visible = not _items.is_empty() and not API.signed_in(menu)


func _filter(row: Control, choices: Array, width: float) -> OptionButton:
	var option := STYLE.option(choices)
	option.custom_minimum_size.x = width
	option.item_selected.connect(func(_index: int) -> void: _refilter())
	row.add_child(option)
	return option


func _game_name() -> String:
	var named := API.context_string(menu, "game_name")
	return named if named != "" else "this game"


func _follow(auth: Object) -> void:
	if auth == _auth:
		return
	if is_instance_valid(_auth):
		for pair: Array in [[&"signed_in", _on_signed_in], [&"signed_out", _session_changed]]:
			if _auth.has_signal(pair[0]) and _auth.is_connected(pair[0], pair[1]):
				_auth.disconnect(pair[0], pair[1])
	_auth = auth
	_loaded = false
	if auth == null:
		return
	if auth.has_signal(&"signed_in"):
		auth.connect(&"signed_in", _on_signed_in)
	if auth.has_signal(&"signed_out"):
		auth.connect(&"signed_out", _session_changed)


func _on_signed_in(_identity: Variant) -> void:
	_session_changed()


## An open pack stays open: signing in from its page is how a player subscribes to it.
func _session_changed() -> void:
	_subscribed.clear()
	_offer_sign_in()
	if _open_id > 0:
		_open_item(_open_id)
	_load()


func _ask_sign_in() -> void:
	if menu != null:
		menu.call(&"request_sign_in")


func _refilter() -> void:
	_page = 1
	_draw_grid()


func _turn(step: int) -> void:
	_page = maxi(_page + step, 1)
	_draw_grid()
	_to_top()


## Reads every pack the site lists for this game, then keeps what the game can load.
func _load() -> void:
	_serial += 1
	var serial := _serial
	_loaded = true
	_retry.visible = false
	_empty.visible = false
	var game := API.context_string(menu, "game_id")
	if game == "":
		_items.clear()
		_draw_grid()
		_draw_included({})
		STYLE.set_status(_status, "Open the Workshop from a game to see the packs made for it.")
		return
	STYLE.set_status(_status, "Loading the Workshop...", "busy")
	var found: Array[Dictionary] = []
	var games: Array[Dictionary] = []
	var page := 1
	var builtin := {}
	while true:
		var res: Dictionary = await API.fetch(self, menu, "workshop/catalog", {"game": game, "page": page, "per": FETCH, "sort": "popular"})
		if serial != _serial:
			return
		if not res["ok"]:
			_loaded = false
			_items.clear()
			_draw_grid()
			# The game's own items are switched on and off without the site.
			_draw_included({})
			STYLE.set_status(_status, str(res["message"]), "error")
			_retry.visible = true
			return
		var data: Dictionary = res["data"]
		var rows := API.rows_of(data, "items")
		_read_subscribed(data)
		if page == 1:
			builtin = data
		games = _games_of(data)
		found.append_array(rows)
		if rows.is_empty() or found.size() >= API.number_of(data, "total", found.size()):
			break
		page += 1
	_games = games
	_items = RULE.supported(found, game, RULE.accepts_of(menu), games)
	STYLE.set_status(_status, "")
	_fill_kinds()
	_draw_grid()
	_draw_included(builtin)
	_empty.visible = _items.is_empty()


func _draw_included(data: Dictionary) -> void:
	for c in _included.get_children():
		_included.remove_child(c)
		c.queue_free()
	if SETTINGS.game_key(menu) == "":
		return
	var items := SETTINGS.builtins(data)
	_draw_joined()
	if items.is_empty():
		return
	_included.add_child(STYLE.heading("Included with %s" % _game_name(), 2))
	for item in items:
		_included.add_child(SETTINGS.card(self, menu, str(item["title"]), str(item["content_id"]), item.get("settings"), bool(item["default"])))


## "From servers", in its own box below the game's items. Works from the device alone; signed in,
## the account adds names and what other devices recorded.
func _draw_joined() -> void:
	var box := VBoxContainer.new()
	_included.add_child(box)
	var key := SETTINGS.game_key(menu)
	var data := {}
	if API.signed_in(menu):
		var res: Dictionary = await API.fetch(self, menu, "workshop/mine", {"game": API.context_string(menu, "game_id")})
		if res["ok"]:
			data = res["data"]
	# A redraw since has freed this box.
	if not is_instance_valid(box):
		return
	SETTINGS.claim(menu)
	var items := SETTINGS.joined(data, key)
	if items.is_empty():
		return
	box.add_child(STYLE.heading("From servers", 2))
	for item in items:
		box.add_child(SETTINGS.card(self, menu, str(item["title"]), str(item["content_id"]), item["settings"]))
	_included.move_child(box, -1)


func _read_subscribed(data: Dictionary) -> void:
	var ids: Variant = data.get("subscribed")
	if ids is Array:
		for id: Variant in ids:
			_subscribed[int(id)] = true


static func _games_of(data: Dictionary) -> Array[Dictionary]:
	var facets: Variant = data.get("facets")
	return API.rows_of(facets, "games") if facets is Dictionary else ([] as Array[Dictionary])


## Only kinds this game has packs of, and the player's own packs once signed in.
func _fill_kinds() -> void:
	var was := str(STYLE.option_value(_show, ""))
	var kinds: Array[String] = []
	for item in _items:
		for kind in RULE.kinds_of(item):
			if not kind in kinds:
				kinds.append(kind)
	kinds.sort()
	var choices: Array = [{"value": "", "label": "All packs"}]
	if API.signed_in(menu):
		choices.append({"value": "*mine", "label": "Subscribed"})
	if kinds.size() > 1:
		for kind in kinds:
			choices.append({"value": kind, "label": DETAIL.kind_name(kind)})
	_show.clear()
	for choice: Dictionary in choices:
		_show.add_item(str(choice["label"]))
		_show.set_item_metadata(_show.item_count - 1, choice["value"])
		if str(choice["value"]) == was:
			_show.select(_show.item_count - 1)
	_show.visible = choices.size() > 1


func _shown() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var pick := str(STYLE.option_value(_show, ""))
	var words := _search.text.to_lower().split(" ", false)
	for item in _items:
		if pick == "*mine" and not _subscribed.has(API.number_of(item, "id")):
			continue
		if pick != "" and pick != "*mine" and not pick in RULE.kinds_of(item):
			continue
		var text := " ".join([API.string_of(item, "name"), API.string_of(item, "summary"), DETAIL.owner_name(item), " ".join(RULE.kinds_of(item))]).to_lower()
		var all := true
		for word in words:
			all = all and word in text
		if all:
			out.append(item)
	match str(STYLE.option_value(_sort, "popular")):
		"name":
			out.sort_custom(_by_name)
		"new":
			out.sort_custom(_newest.bind("createdAt"))
		"updated":
			out.sort_custom(_newest.bind("updatedAt"))
		_:
			out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				var gap := API.number_of(a, "subscribers") - API.number_of(b, "subscribers")
				return gap > 0 if gap != 0 else _by_name(a, b))
	return out


static func _by_name(a: Dictionary, b: Dictionary) -> bool:
	return API.string_of(a, "name").naturalnocasecmp_to(API.string_of(b, "name")) < 0


## The site's dates are ISO text, which sorts as it reads.
static func _newest(a: Dictionary, b: Dictionary, key: String) -> bool:
	return API.string_of(a, key) > API.string_of(b, key)


func _draw_grid() -> void:
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	var items := _shown()
	var pages := maxi(ceili(float(items.size()) / PER_PAGE), 1)
	_page = clampi(_page, 1, pages)
	for item in items.slice((_page - 1) * PER_PAGE, _page * PER_PAGE):
		_grid.add_child(_card(item))
	if not items.is_empty():
		# Empty cards keep a short last row at the width of the rows above it: four fit across at most.
		for i in 3:
			var filler := Control.new()
			filler.custom_minimum_size.x = CARD_WIDTH
			filler.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			filler.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_grid.add_child(filler)
	_offer_sign_in()
	_filters.visible = not _items.is_empty()
	_pager.visible = pages > 1
	_previous.disabled = _page <= 1
	_next.disabled = _page >= pages
	_page_label.text = "Page %d of %d" % [_page, pages]
	if _items.is_empty():
		_summary.text = "Packs made by the community for %s." % _game_name()
		STYLE.set_status(_status, "")
	else:
		_summary.text = "%d %s made by the community for %s." % [_items.size(), "pack" if _items.size() == 1 else "packs", _game_name()]
		STYLE.set_status(_status, "Nothing here matches. Clear the search or pick All packs." if items.is_empty() else "")


func _card(item: Dictionary) -> Control:
	var id := API.number_of(item, "id")
	var card := STYLE.card()
	card.set_meta(&"pack", id)
	card.custom_minimum_size.x = CARD_WIDTH
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var plain := STYLE.kit().box(Color(STYLE.palette().surface, 0.82), STYLE.PANEL_RADIUS, STYLE.palette().line, 1, Vector4(12, 12, 12, 12))
	var lit := STYLE.kit().box(Color(STYLE.palette().surface, 0.95), STYLE.PANEL_RADIUS, Color(STYLE.palette().accent, 0.55), 1, Vector4(12, 12, 12, 12))
	card.add_theme_stylebox_override(&"panel", plain)
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.mouse_entered.connect(func() -> void: card.add_theme_stylebox_override(&"panel", lit))
	card.mouse_exited.connect(func() -> void: card.add_theme_stylebox_override(&"panel", plain))
	card.gui_input.connect(_card_input.bind(id, card))
	var box := STYLE.card_body(card)

	var kinds := RULE.kinds_of(item)
	var art := ART.plate(Vector2(0, CARD_ART), kinds[0] if not kinds.is_empty() else "", id)
	box.add_child(art)
	var badge := DETAIL.badge(DETAIL.kind_name(kinds[0]) if not kinds.is_empty() else "Pack")
	badge.position = Vector2(8, 8)
	art.add_child(badge)
	API.picture(self, menu, API.string_of(item, "image"), art.get(&"picture"), _pictures)

	var text := MarginContainer.new()
	for side: StringName in [&"margin_left", &"margin_right"]:
		text.add_theme_constant_override(side, 6)
	text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(text)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override(&"separation", 6)
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.add_child(lines)
	var title := STYLE.heading(API.string_of(item, "name"), 2)
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lines.add_child(title)
	lines.add_child(STYLE.text(DETAIL.byline(item, false), true))
	var about := API.string_of(item, "summary")
	var summary := STYLE.text(about if about != "" else "No description yet.")
	summary.max_lines_visible = 2
	summary.custom_minimum_size = Vector2(1, 44)
	summary.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	summary.add_theme_color_override(&"font_color", STYLE.palette().muted if about == "" else STYLE.palette().text.lerp(STYLE.palette().muted, 0.4))
	lines.add_child(summary)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override(&"separation", 10)
	box.add_child(actions)
	var details := STYLE.button("Details")
	card.set_meta(&"details", details)
	details.pressed.connect(_open_item.bind(id))
	var subscribe := _subscribe_button(id)
	for button: Button in [details, subscribe]:
		button.custom_minimum_size.x = 0.0
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		actions.add_child(button)
	return card


## A click anywhere on a card opens it; dragging the list by a card does not.
func _card_input(event: InputEvent, id: int, card: Control) -> void:
	var click := event as InputEventMouseButton
	if click == null or click.button_index != MOUSE_BUTTON_LEFT:
		return
	if click.pressed:
		card.set_meta(&"pressed_at", click.global_position)
	elif card.has_meta(&"pressed_at"):
		var from: Vector2 = card.get_meta(&"pressed_at")
		card.remove_meta(&"pressed_at")
		if from.distance_to(click.global_position) <= CLICK_SLOP:
			_open_item(id)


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
		if is_instance_valid(button):
			button.disabled = false
			button.text = "Try again"
			button.tooltip_text = str(res["message"])
		var line := _detail_status if _detail.visible and is_instance_valid(_detail_status) else _status
		STYLE.set_status(line, str(res["message"]), "error")
		return
	if on:
		_subscribed[id] = true
	else:
		_subscribed.erase(id)
	if is_instance_valid(button) and not button.is_queued_for_deletion():
		# Swapped for a new one: the primary look belongs to Subscribe alone.
		var fresh := _subscribe_button(id)
		fresh.custom_minimum_size = button.custom_minimum_size
		fresh.size_flags_horizontal = button.size_flags_horizontal
		var focused := button.has_focus()
		button.add_sibling(fresh)
		button.queue_free()
		button.visible = false
		if focused:
			fresh.grab_focus()


func _open_item(id: int) -> void:
	_item_serial += 1
	var serial := _item_serial
	_open_id = id
	_clear_detail()
	_browse.visible = false
	_detail.visible = true
	_to_top()
	var status := STYLE.status_line()
	_detail_status = status
	_detail.add_child(status)
	STYLE.set_status(status, "Loading...", "busy")
	var res: Dictionary = await API.fetch(self, menu, "workshop/catalog", {"id": id})
	if serial != _item_serial:
		return
	var data: Dictionary = res["data"]
	var items := API.rows_of(data, "items")
	if not res["ok"] or items.is_empty():
		if res["ok"]:
			STYLE.set_status(status, "")
			_refuse("Pack not found", "It is not in the Workshop for %s. It may have been removed." % _game_name())
		else:
			STYLE.set_status(status, str(res["message"]), "error")
		return
	var item := items[0]
	var games := _games_of(data)
	if not RULE.supports(item, API.context_string(menu, "game_id"), RULE.accepts_of(menu), games if not games.is_empty() else _games):
		STYLE.set_status(status, "")
		_refuse(API.string_of(item, "name"), "This pack does not work in %s, so it cannot be used here. Go back for the ones that do." % _game_name())
		return
	_read_subscribed(data)
	_present(item, API.rows_of(data, "credits"))


func _present(item: Dictionary, credits: Array[Dictionary]) -> void:
	STYLE.set_status(_detail_status, "")
	var subscribe := _subscribe_button(API.number_of(item, "id"))
	DETAIL.fill(_detail, self, menu, item, credits, subscribe, _pictures)
	var content_id := API.string_of(item, "contentId")
	var key := SETTINGS.game_key(menu)
	if content_id != "" and key != "":
		var card := SETTINGS.card(self, menu, "In %s" % _game_name(), content_id, SETTINGS.settings_of(item, key))
		_detail.add_child(card)
		# Under the pack's header, after the status line.
		_detail.move_child(card, mini(2, _detail.get_child_count() - 1))
	# Not from a header button or an overlay the player went to while the pack loaded.
	var held := get_viewport().gui_get_focus_owner() if is_visible_in_tree() else self
	if held == null or (held != self and is_ancestor_of(held)):
		subscribe.grab_focus()


## A pack this game cannot use, said in a card rather than a page with one red line on it.
func _refuse(title: String, why: String) -> void:
	var card := STYLE.card()
	var body := STYLE.card_body(card)
	body.add_child(STYLE.heading(title, 2))
	body.add_child(STYLE.text(why))
	_detail.add_child(card)


func _to_top() -> void:
	var scroll := get_node_or_null(^"Scroll") as ScrollContainer
	if scroll != null:
		scroll.call(&"to_top")


func _clear_detail() -> void:
	for c in _detail.get_children():
		_detail.remove_child(c)
		c.queue_free()


func _close_item() -> void:
	if not _detail.visible:
		return
	_item_serial += 1
	var was := _open_id
	_open_id = 0
	_detail.visible = false
	_browse.visible = true
	_clear_detail()
	_to_top()
	# Subscribing on the pack's page leaves its card out of date.
	if _loaded and not _items.is_empty():
		_draw_grid()
	_return_to(was)


## Puts the focus back on the card a pack was opened from, which scrolls it into view once laid out.
func _return_to(id: int) -> void:
	for frame in 5:
		if not is_inside_tree():
			return
		await get_tree().process_frame
	if not is_inside_tree() or _detail.visible or menu == null or menu.call(&"current_page") != "workshop":
		return
	for card in _grid.get_children():
		if card.get_meta(&"pack", 0) == id:
			(card.get_meta(&"details") as Button).grab_focus()
