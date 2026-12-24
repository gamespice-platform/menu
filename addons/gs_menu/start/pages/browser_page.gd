extends Control
## The server browser: every server the site lists for this game, searched, filtered and sorted
## here, asked for latency and game info directly where the platform can, and joined from here.

const STYLE := preload("../gs_start_style.gd")
const API := preload("../gs_start_api.gd")
const ONLINE := preload("../gs_start_online.gd")
const OVERLAY := preload("../gs_start_overlay.gd")
const LIST := preload("res://addons/gs_ui/panels/gs_server_list.gd")
const EMPTY_BUSY := "Looking for servers..."
const EMPTY_FAILED := "The server list could not be reached. Refresh, or add an address."
const EMPTY_NONE := "No servers match. Refresh, change the filters, or add an address."
## Loaded only when the game ships gs-browser; without it the site's own info is all there is.
const BROWSER := "res://addons/gs_browser/runtime/gs_browser.gd"
const TARGET := "res://addons/gs_browser/core/gs_browser_target.gd"
const DEFAULT_PORT := 27015
const PAGE_SIZE := 200
const MIN_LIST_HEIGHT := 340.0
const SORTS: Array[Dictionary] = [
	{"value": "players", "label": "Most players"}, {"value": "ping", "label": "Lowest ping"},
	{"value": "name", "label": "Name"}, {"value": "free", "label": "Most free slots"},
]

var menu: Control = null
## Pages of the site's list to read; 0 is all of them.
var max_pages: int = 0

## "host:port" to what is known about that server.
var _servers: Dictionary[String, Dictionary] = {}
## gs-browser's entry key to the "host:port" it was added for.
var _keys: Dictionary[String, String] = {}
var _live: Node = null
var _column: VBoxContainer = null
var _list: PanelContainer = null
var _empty: Label = null
var _sort: OptionButton = null
var _map: OptionButton = null
var _mode: OptionButton = null
var _hide_empty: Button = null
var _hide_full: Button = null
var _hide_password: Button = null
var _only_favourites: Button = null
var _favourite: Button = null
var _status: Label = null
var _prompt: Control = null
var _password: LineEdit = null
var _pending_join: String = ""
var _redraw_queued: bool = false
var _generation: int = 0


func _ready() -> void:
	_column = STYLE.page_body(self, 1360.0)
	_build_live()
	_build_filters()
	_build_list()
	_build_note()
	_build_prompt()
	resized.connect(_fit)
	_fit()


func on_shown(_args: Dictionary) -> void:
	refresh()


func on_hidden() -> void:
	_prompt.call(&"close")


## Asks the site for the list again, then each server for its latency and state.
func refresh() -> void:
	_generation += 1
	var mine := _generation
	STYLE.set_status(_status, "Getting the server list...", "busy")
	_say_empty(EMPTY_BUSY)
	var context: Dictionary = {} if menu == null else menu.get(&"context")
	var app := str(context.get("game_id", "")).uri_encode()
	var found: Array[Dictionary] = []
	var page := 1
	while true:
		var url := "%s/api/content/server/list?app=%s&info=1&page=%d&limit=%d" % [ONLINE.site_of(context), app, page, PAGE_SIZE]
		var reply: Dictionary = await ONLINE.request_json(self, url)
		if mine != _generation:
			return
		if not reply["ok"]:
			STYLE.set_status(_status, str(reply["error"]), "error")
			_say_empty(EMPTY_FAILED)
			return
		var body: Dictionary = reply["body"]
		var rows: Array = body.get("data", [])
		for row: Variant in rows:
			if row is Dictionary:
				found.append(_record(row))
		var paging: Dictionary = body.get("pagination", {})
		if rows.is_empty() or page >= int(paging.get("totalPages", 1)) or (max_pages > 0 and page >= max_pages):
			break
		page += 1
	var typed: Array[Dictionary] = []
	for server: Dictionary in _servers.values():
		if server.get("manual", false):
			typed.append(server)
	_servers.clear()
	_keys.clear()
	if _live != null:
		_live.call(&"cancel")
		_live.call(&"clear")
	for server: Dictionary in found + typed:
		_add(server)
	_say_empty(EMPTY_NONE)
	_fill_choices()
	_queue_redraw_list()
	if _live != null:
		_live.call(&"refresh_known")


## What an empty list says; the list itself only reads its text when it is built.
func _say_empty(text: String) -> void:
	if _empty != null:
		_empty.text = text


func _record(row: Dictionary) -> Dictionary:
	var info: Dictionary = row.get("info", {}) if row.get("info") is Dictionary else {}
	var protocols: Array = row.get("protocols", []) if row.get("protocols") is Array else []
	return {
		"id": row.get("id"), "host": str(row.get("host", "")), "port": int(row.get("port", DEFAULT_PORT)),
		"query_port": int(row.get("queryPort") if row.get("queryPort") != null else 0), "protocols": protocols,
		"name": str(info.get("name", "")), "map": str(info.get("map") if info.get("map") != null else ""),
		"mode": str(info.get("gameMode") if info.get("gameMode") != null else ""),
		"online": info.get("online") != false, "players": API.number_of(info, "players"),
		"max": API.number_of(info, "maxPlayers"), "password": info.get("password") == true,
		"ping": -1, "live": false,
	}


static func _address(host: String, port: int) -> String:
	return ("[%s]:%d" if host.contains(":") else "%s:%d") % [host, port]


func _add(server: Dictionary) -> String:
	if str(server["host"]) == "":
		return ""
	var address := _address(server["host"], server["port"])
	_servers[address] = server
	if _live != null:
		var target: Object = load(TARGET).call(&"make", server["host"], server["port"])
		if int(server["query_port"]) > 0:
			target.set(&"query_port", int(server["query_port"]))
		target.call(&"set_protocols", server["protocols"])
		_keys[str(target.call(&"key"))] = address
		_live.call(&"add_target", target)
	return address


func _build_live() -> void:
	if not ResourceLoader.exists(BROWSER) or not ResourceLoader.exists(TARGET):
		return
	_live = load(BROWSER).new()
	_live.set(&"register_as", &"")
	add_child(_live)
	_live.connect(&"entry_updated", _on_entry)
	_live.connect(&"refresh_finished", func(_online: int, _total: int) -> void: _queue_redraw_list())


## A direct answer wins over the site's cached info; silence leaves the site's word standing.
func _on_entry(entry: Object) -> void:
	var address: String = _keys.get(str(entry.call(&"key")), "")
	if not _servers.has(address):
		return
	var row: Dictionary = entry.call(&"to_row")
	if str(row.get("status", "")) != "online":
		return
	var server := _servers[address]
	server["online"] = true
	server["live"] = true
	server["ping"] = int(row.get("ping_ms", -1))
	server["players"] = int(row.get("players", 0))
	server["max"] = int(row.get("max_players", 0))
	server["password"] = bool(row.get("password", false))
	if str(row.get("name", "")) != "":
		server["name"] = str(row["name"])
	if str(row.get("map", "")) != "":
		server["map"] = str(row["map"])
	_queue_redraw_list()


func _build_filters() -> void:
	var bar := HFlowContainer.new()
	bar.add_theme_constant_override(&"h_separation", 8)
	bar.add_theme_constant_override(&"v_separation", 8)
	_column.add_child(bar)
	_sort = STYLE.option(SORTS, "players")
	_map = STYLE.option([{"value": "", "label": "Any map"}])
	_mode = STYLE.option([{"value": "", "label": "Any mode"}])
	for choice: OptionButton in [_sort, _map, _mode]:
		choice.custom_minimum_size.x = 170.0
		choice.item_selected.connect(func(_index: int) -> void: _queue_redraw_list())
		bar.add_child(choice)
	_hide_empty = _check(bar, "Hide empty")
	_hide_full = _check(bar, "Hide full")
	_hide_password = _check(bar, "Hide locked")
	_only_favourites = _check(bar, "Favourites only")
	_favourite = STYLE.button("Favourite")
	_favourite.disabled = true
	_favourite.pressed.connect(_toggle_favourite)
	bar.add_child(_favourite)
	_only_favourites.visible = _live != null
	_favourite.visible = _live != null


func _check(bar: Control, text: String) -> Button:
	var box := STYLE.chip(text)
	box.custom_minimum_size.y = STYLE.CONTROL_HEIGHT
	box.toggled.connect(func(_on: bool) -> void: _queue_redraw_list())
	bar.add_child(box)
	return box


func _build_list() -> void:
	_list = LIST.new()
	_list.set(&"title", "")
	_list.set(&"eyebrow_text", "")
	_list.set(&"empty_text", EMPTY_BUSY)
	_list.set(&"gamespice", false)
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var panel := STYLE.card()
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	STYLE.card_body(panel).add_child(_list)
	_column.add_child(panel)
	_list.connect(&"refresh_requested", refresh)
	_list.connect(&"join_requested", _on_join)
	_list.connect(&"address_added", _on_address)
	_list.connect(&"selection_changed", func(_address_key: String) -> void: _show_favourite())
	for node in _list.find_children("*", "Label", true, false):
		if (node as Label).text == EMPTY_BUSY:
			_empty = node
	# The accent fill marks the one button that joins; the rest of the panel stays quiet.
	for node in _list.find_children("*", "Button", true, false):
		var b := node as Button
		if b.text in ["Join", "Add", "Refresh"]:
			_dress(b, b.text == "Join")
		if b.text == "Refresh":
			_join_search(b)
	_status = STYLE.status_line()
	_column.add_child(_status)


## The list has no title here, so its search takes the title's place beside Refresh.
func _join_search(refresh_button: Button) -> void:
	var head := refresh_button.get_parent()
	var fields := _list.find_children("*", "LineEdit", true, false)
	if fields.is_empty() or not head is HBoxContainer or head.get_child_count() != 2:
		return
	var search := fields[0] as LineEdit
	(head.get_child(0) as Control).visible = false
	search.reparent(head, false)
	head.move_child(search, 0)
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	refresh_button.size_flags_vertical = Control.SIZE_FILL


## GameSpice UI's list makes its own buttons; they take the look of this menu's.
static func _dress(b: Button, primary: bool) -> void:
	var like := STYLE.button(b.text, primary)
	for state: StringName in [&"normal", &"hover", &"pressed", &"focus", &"disabled"]:
		b.add_theme_stylebox_override(state, like.get_theme_stylebox(state))
	for colour: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color", &"font_disabled_color"]:
		b.add_theme_color_override(colour, like.get_theme_color(colour))
	b.add_theme_font_override(&"font", like.get_theme_font(&"font"))
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	like.free()


func _build_note() -> void:
	var note := HFlowContainer.new()
	note.alignment = FlowContainer.ALIGNMENT_END
	note.add_theme_constant_override(&"h_separation", 6)
	_column.add_child(note)
	var lead := Label.new()
	lead.text = "You can also join servers directly through"
	lead.add_theme_font_size_override(&"font_size", STYLE.SIZE_SMALL)
	lead.add_theme_color_override(&"font_color", STYLE.palette().muted)
	note.add_child(lead)
	for site: String in ["gamespice.net", "moddingcommunity.com"]:
		var link := LinkButton.new()
		link.text = site
		link.uri = "https://" + site
		link.add_theme_font_size_override(&"font_size", STYLE.SIZE_SMALL)
		note.add_child(link)


func _build_prompt() -> void:
	_prompt = OVERLAY.new()
	(menu if menu != null else self).add_child(_prompt)
	_password = STYLE.line_edit("Server password", "", true)
	_password.text_submitted.connect(func(_text: String) -> void: _prompt.call(&"accept"))
	(_prompt.get(&"body") as Control).add_child(_password)
	_prompt.connect(&"confirmed", func() -> void: _join(_pending_join, _password.text))


## The list takes the height the page has left, and scrolls the page when that is too little.
func _fit() -> void:
	_list.custom_minimum_size.y = maxf(MIN_LIST_HEIGHT, size.y - 172.0)


func _fill_choices() -> void:
	_fill_choice(_map, "Any map", "map")
	_fill_choice(_mode, "Any mode", "mode")


func _fill_choice(choice: OptionButton, any: String, field: String) -> void:
	var chosen := str(STYLE.option_value(choice))
	var values := PackedStringArray()
	for server: Dictionary in _servers.values():
		var value := str(server[field])
		if value != "" and not values.has(value):
			values.append(value)
	values.sort()
	choice.clear()
	choice.add_item(any)
	choice.set_item_metadata(0, "")
	for value: String in values:
		choice.add_item(value)
		choice.set_item_metadata(choice.item_count - 1, value)
		if value == chosen:
			choice.select(choice.item_count - 1)


func _is_favourite(address: String) -> bool:
	if _live == null:
		return false
	var key: Variant = _keys.find_key(address)
	return key != null and bool((_live.get(&"favourites") as Object).call(&"has", key))


func _toggle_favourite() -> void:
	var address := str(_list.call(&"selected_address"))
	var key: Variant = _keys.find_key(address)
	if key == null:
		return
	_live.call(&"unfavourite" if _is_favourite(address) else &"favourite", key)
	_show_favourite()
	_queue_redraw_list()


func _show_favourite() -> void:
	var address := str(_list.call(&"selected_address"))
	_favourite.disabled = address == ""
	_favourite.text = "Unfavourite" if address != "" and _is_favourite(address) else "Favourite"


func _queue_redraw_list() -> void:
	if not _redraw_queued:
		_redraw_queued = true
		_redraw_list.call_deferred()


func _redraw_list() -> void:
	_redraw_queued = false
	var map := str(STYLE.option_value(_map))
	var mode := str(STYLE.option_value(_mode))
	var shown: Array[Dictionary] = []
	var answering := 0
	for address: String in _servers:
		var s := _servers[address]
		if s["online"]:
			answering += 1
		var players: int = s["players"]
		var most: int = s["max"]
		var favourite := _is_favourite(address)
		if (map != "" and s["map"] != map) or (mode != "" and s["mode"] != mode) \
				or (_hide_empty.button_pressed and players == 0) or (_hide_full.button_pressed and most > 0 and players >= most) \
				or (_hide_password.button_pressed and s["password"]) or (_only_favourites.button_pressed and not favourite):
			continue
		var label: String = s["name"] if s["name"] != "" else address
		if s["password"]:
			label += "  (locked)"
		if favourite:
			label = "★ " + label
		shown.append({"address": address, "name": label, "map": s["map"], "players": players,
			"max_players": most, "ping_ms": s["ping"], "status": "online" if s["online"] else "offline",
			"free": most - players})
	_sort_rows(shown, str(STYLE.option_value(_sort, "players")))
	_list.call(&"set_rows", shown)
	STYLE.set_status(_status, "%d servers, %d online, %d shown." % [_servers.size(), answering, shown.size()])


static func _sort_rows(rows: Array[Dictionary], by: String) -> void:
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		match by:
			"ping":
				var pa: int = a["ping_ms"] if a["ping_ms"] >= 0 else 1 << 30
				var pb: int = b["ping_ms"] if b["ping_ms"] >= 0 else 1 << 30
				if pa != pb:
					return pa < pb
			"players":
				if a["players"] != b["players"]:
					return a["players"] > b["players"]
			"free":
				if a["free"] != b["free"]:
					return a["free"] > b["free"]
		return str(a["name"]).naturalnocasecmp_to(str(b["name"])) < 0)


func _on_address(text: String) -> void:
	var host := text.strip_edges()
	var port := DEFAULT_PORT
	var colon := host.rfind(":")
	if colon > 0 and (host.begins_with("[") or host.count(":") == 1):
		if host.substr(colon + 1).is_valid_int():
			port = host.substr(colon + 1).to_int()
			host = host.substr(0, colon)
	host = host.trim_prefix("[").trim_suffix("]")
	if host == "" or port < 1 or port > 65535:
		STYLE.set_status(_status, "That is not a host:port address.", "warn")
		return
	var server := _record({"host": host, "port": port})
	server["manual"] = true
	var address := _add(server)
	_queue_redraw_list()
	(func() -> void: _list.call(&"select", address)).call_deferred()
	if _live != null:
		_live.call(&"refresh_known")


func _on_join(address: String) -> void:
	if not _servers.has(address):
		return
	if not _servers[address]["password"]:
		_join(address, "")
		return
	_pending_join = address
	_password.text = ""
	var called: String = _servers[address]["name"]
	_prompt.call(&"ask", "Password needed", "%s is locked." % (called if called != "" else address), "Join", _password)


func _join(address: String, password: String) -> void:
	if menu == null or not _servers.has(address):
		return
	var server := _servers[address]
	var web := bool(menu.call(&"is_web"))
	menu.call(&"request_join", ONLINE.join_target(web, server["host"], server["port"], server["id"], password))
