extends Control
## Play Solo or Self-Host: choose one first; solo shows no network options. Starting emits the
## start menu's solo_requested; this page runs nothing itself.
## Optional context keys: default_port, default_web_port, max_players, modes (the default first; one is shown as a fixed line),
## map_picture (row -> Texture2D, may await), option_changed ((key, value), for an option with `reloads`). on_shown args: mode ("solo"|"host"), map, game_mode, tab.
## A play option may add `modes` (the game modes it means something in), `only` ("solo" or "host"), and `tab: "advanced"` with the card `group`.
## A game with no maps whose modes carry an `image` picks its mode from picture cards instead of a drop-down.
## A mode is {id, name, detail} and may add `image`, `only`, `set` ({option key: value} sent with it) and `needs_map` (it has no default map).

const STYLE := preload("../gs_start_style.gd")
const MAP_PICKER := preload("../gs_start_map_picker.gd")
const SPLIT := preload("../gs_start_split.gd")
const ADVANCED := preload("../gs_start_advanced.gd")
const MEMORY := preload("../gs_start_memory.gd")
## Under this height the two choices are one line each.
const SHORT_PAGE := 620.0
const DEFAULT_PORT := 6070
const DEFAULT_WEB_PORT := 6065
const DEFAULT_MAX_PLAYERS := 32

var menu: Control = null

var _mode: String = ""
var _choice: HFlowContainer = null
var _form: SPLIT = null
var _network: Control = null
var _status: Label = null
var _start: Button = null
var _solo_card: Button = null
var _host_card: Button = null

var _game_card: PanelContainer = null
var _footer: Control = null
var _game_rows: VBoxContainer = null
var _shape := 0
var _summary_picture: TextureRect = null
var _summary: Label = null
var _summary_detail: Label = null
var _clear: Button = null
var _progress: ProgressBar = null
var _busy := false

var _map: MAP_PICKER = null
var _asked_map := ""
var _game_mode: OptionButton = null
var _mode_rows: VBoxContainer = null
## The modes on offer now, and what they were built from.
var _modes: Array = []
## The picture cards are the modes: the game has no maps and its modes have pictures.
var _mode_cards := false
var _modes_shape := 0
var _max_players: SpinBox = null
var _mode_text: Label = null
var _specs: Dictionary[String, Dictionary] = {}
var _fields: Dictionary[String, Control] = {}
var _options: Dictionary[String, Control] = {}
var _bind: LineEdit = null
var _port: SpinBox = null
var _web: Button = null
var _web_port: SpinBox = null
var _web_port_row: Control = null
var _server_name: LineEdit = null
var _password: LineEdit = null
var _register: Button = null
var _open_note: Label = null
var _tabs: HFlowContainer = null
var _advanced: ADVANCED = null
var _tab := 0
var _has_advanced := false
## While saved values are put back into the controls, their change signals save nothing.
var _restoring := false


func _ready() -> void:
	var page := VBoxContainer.new()
	page.add_theme_constant_override(&"separation", 12)
	add_child(page)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_choice = HFlowContainer.new()
	_choice.add_theme_constant_override(&"h_separation", 14)
	_choice.add_theme_constant_override(&"v_separation", 10)
	page.add_child(_choice)
	var group := ButtonGroup.new()
	_solo_card = _mode_card("Play Solo", "Just you and the bots, on this computer.", "solo", group)
	_host_card = _mode_card("Self-Host", "Run a server your friends can join.", "host", group)
	if _is_web():
		_host_card.disabled = true
		page.add_child(STYLE.text("Self-hosting needs the native app: a browser cannot accept connections. Play Solo works here.", true))
	_tabs = STYLE.tabs(PackedStringArray(["Setup", "Advanced"]), _set_tab)
	_tabs.name = "Tabs"
	page.add_child(_tabs)
	_form = SPLIT.new()
	page.add_child(_form)
	_advanced = ADVANCED.new()
	_advanced.name = "Advanced"
	_advanced.reset_asked.connect(_reset_advanced)
	page.add_child(_advanced)
	_build_form()
	_footer = _build_footer()
	page.add_child(_footer)
	resized.connect(_fit)
	_fit()
	_set_mode(_mode)
	_summarise()


func _fit() -> void:
	var short := size.y < SHORT_PAGE and _mode != ""
	for card: Button in [_solo_card, _host_card]:
		card.custom_minimum_size.y = STYLE.CONTROL_HEIGHT if short else 68.0
		(card.get_child(0).get_child(1) as Control).visible = not short


## The menu's context changed: a map list that arrived after the page was built.
func on_context() -> void:
	var context := _context()
	if hash(context.get("play_options", [])) != _shape:
		_fill_game(context)
	if context.has("max_players") and _max_players.get_meta(&"offered", 0) != int(context["max_players"]):
		_max_players.set_meta(&"offered", int(context["max_players"]))
		_max_players.value = float(context["max_players"])
	_fill_maps()


func on_shown(args: Dictionary) -> void:
	if _form == null:
		return
	var mode := str(args.get("mode", _mode))
	_set_mode(mode)
	var map := str(args.get("map", ""))
	if args.has("game_mode") and _game_mode != null:
		for i in _game_mode.item_count:
			if str(_game_mode.get_item_metadata(i)) == str(args["game_mode"]):
				_game_mode.select(i)
		_mode_picked()
	if map != "":
		# A map asked for before the list arrived is chosen when it does.
		_asked_map = "" if _map.has(map) else map
		_map.select(map)
	if args.has("tab"):
		_set_tab(1 if str(args["tab"]) == "advanced" else 0)
	set_busy(false)
	STYLE.set_status(_status, "")
	if _mode == "":
		_solo_card.grab_focus.call_deferred()


## The dictionary solo_requested carries, from the form as it stands.
func options() -> Dictionary:
	var host := _mode == "host"
	var extra: Dictionary = {}
	var changed: Array = []
	for key: String in _options:
		if _offered(_specs[key]):
			extra[key] = _read(_options[key])
			if _moved(extra[key], _specs[key].get("default")):
				changed.append(key)
	var forced: Dictionary = _mode_entry().get("set", {})
	for key: String in forced:
		extra[key] = forced[key]
		if not changed.has(key):
			changed.append(key)
	return {
		"mode": "host" if host else "solo",
		"map": "" if _mode_cards else _map.selected(),
		"game_mode": _chosen_mode(),
		"bind_ip": _bind.text.strip_edges() if host else "127.0.0.1",
		"port": int(_port.value) if host else 0,
		"web_clients": host and _web.button_pressed,
		"web_port": int(_web_port.value) if host and _web.button_pressed else 0,
		"server_name": _server_name.text.strip_edges() if host else "",
		"password": _password.text if host else "",
		"max_players": int(_max_players.value) if host else 0,
		"register_tmc": host and _register.button_pressed,
		"extra": extra,
		"changed": changed,
	}


## Whether an option is off its default. JSON numbers are floats, so 300 and 300.0 are the same.
static func _moved(value: Variant, default: Variant) -> bool:
	if (value is int or value is float) and (default is int or default is float):
		return not is_equal_approx(float(value), float(default))
	return str(value) != str(default)


func _is_web() -> bool:
	return menu != null and bool(menu.call(&"is_web"))


func _context() -> Dictionary:
	return menu.get(&"context") if menu != null else {}


func _mode_card(title: String, body: String, mode: String, group: ButtonGroup) -> Button:
	var p := STYLE.palette()
	var kit := STYLE.kit()
	var b := Button.new()
	b.toggle_mode = true
	b.button_group = group
	b.custom_minimum_size = Vector2(260, 68)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_stylebox_override(&"normal", kit.box(Color(p.surface, 0.82), STYLE.PANEL_RADIUS, p.line, 1))
	var lit := kit.box(Color(p.surface, 0.9).blend(Color(p.accent, 0.22)), STYLE.PANEL_RADIUS, p.accent, 2)
	for state: StringName in [&"pressed", &"hover_pressed"]:
		b.add_theme_stylebox_override(state, lit)
	b.add_theme_stylebox_override(&"hover", kit.box(Color(p.card_hover, 0.95), STYLE.PANEL_RADIUS, Color(p.accent, 0.5), 1))
	b.add_theme_stylebox_override(&"disabled", kit.box(Color(p.surface, 0.4), STYLE.PANEL_RADIUS, p.line, 1))
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.add_child(STYLE.heading(title, 3))
	lines.add_child(STYLE.text(body, true))
	for c: Control in lines.get_children():
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(lines)
	lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lines.offset_left = 18.0
	lines.offset_right = -14.0
	b.pressed.connect(_set_mode.bind(mode))
	_choice.add_child(b)
	return b


func _build_form() -> void:
	var context := _context()
	_map = MAP_PICKER.new()
	_map.picked.connect(_on_card_picked)
	_map.pictured.connect(_on_map_pictured)
	STYLE.card_body(_form.main).add_child(_map)
	_build_game(context)

	var network := STYLE.card("Server")
	_network = network
	var net := STYLE.card_body(network)
	_server_name = STYLE.line_edit("%s server" % context.get("game_name", "My"), "")
	net.add_child(STYLE.field("Server name", _server_name))
	_password = STYLE.line_edit("Leave empty for no password", "", true)
	net.add_child(STYLE.field("Password", _password))
	_max_players = STYLE.spin(float(context.get("max_players", DEFAULT_MAX_PLAYERS)), 0, 100)
	_max_players.allow_greater = true
	_max_players.set_meta(&"offered", int(context.get("max_players", DEFAULT_MAX_PLAYERS)))
	net.add_child(STYLE.field("Max players", _max_players, "0 for no limit."))
	_bind = STYLE.line_edit("0.0.0.0", "0.0.0.0")
	net.add_child(STYLE.field("Bind IP address", _bind, "0.0.0.0 listens on every network this computer has."))
	_open_note = STYLE.status_line()
	net.add_child(_open_note)
	_password.text_changed.connect(_check_open.unbind(1))
	_bind.text_changed.connect(_check_open.unbind(1))
	_check_open()
	_port = STYLE.spin(float(context.get("default_port", DEFAULT_PORT)), 1, 65535)
	net.add_child(STYLE.field("Game port (UDP)", _port))
	_web = STYLE.toggle(true)
	net.add_child(STYLE.field("Web clients (WebSocket, TCP)", _web, "Lets people join from a browser."))
	_web_port = STYLE.spin(float(context.get("default_web_port", DEFAULT_WEB_PORT)), 1, 65535)
	_web_port_row = STYLE.field("Web port (TCP)", _web_port)
	net.add_child(_web_port_row)
	_web.toggled.connect(func(on: bool) -> void: _web_port_row.visible = on)
	_register = STYLE.toggle(false)
	net.add_child(STYLE.field("Register server in TMC", _register, "Lists it in the server browser under your public IP address."))
	_form.side.add_child(network)
	_restore_server()
	for control: Control in _server_controls().values():
		_watch(control, _remember_server)
	_fill_maps()


func _build_game(context: Dictionary) -> void:
	_game_card = STYLE.card("Match")
	_game_rows = VBoxContainer.new()
	_game_rows.add_theme_constant_override(&"separation", 12)
	_mode_rows = VBoxContainer.new()
	_mode_rows.add_theme_constant_override(&"separation", 4)
	STYLE.card_body(_game_card).add_child(_mode_rows)
	STYLE.card_body(_game_card).add_child(_game_rows)
	_form.side.add_child(_game_card)
	_fill_game(context)


## The modes of the solo or the hosted match. One mode is a line of text: there is nothing to choose.
func _fill_modes() -> void:
	var modes := (_context().get("modes", []) as Array).filter(func(entry: Dictionary) -> bool:
		return str(entry.get("only", _mode)) in ["", _mode])
	if hash(modes) == _modes_shape and _mode_text != null:
		return
	var kept := _chosen_mode()
	_modes_shape = hash(modes)
	_modes = modes
	for child in _mode_rows.get_children():
		_mode_rows.remove_child(child)
		child.queue_free()
	_game_mode = null
	_mode_rows.visible = not modes.is_empty()
	if modes.size() > 1:
		if not modes.any(func(entry: Dictionary) -> bool: return str(entry.get("id", "")) == kept):
			kept = str(_context().get("default_mode", (modes[0] as Dictionary).get("id", "")))
		_game_mode = STYLE.option(modes, kept)
		_game_mode.item_selected.connect(func(_at: int) -> void: _mode_picked())
		_mode_rows.add_child(STYLE.field("Game mode", _game_mode))
	elif modes.size() == 1:
		var fixed := STYLE.text(str((modes[0] as Dictionary).get("name", "")))
		fixed.name = "FixedMode"
		fixed.custom_minimum_size.y = STYLE.CONTROL_HEIGHT
		fixed.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_mode_rows.add_child(STYLE.field("Game mode", fixed))
	_mode_text = STYLE.text("", true)
	_mode_rows.add_child(_mode_text)


## The option fields; built again when another game is chosen, keeping what both have.
func _fill_game(context: Dictionary) -> void:
	_shape = hash(context.get("play_options", []))
	var kept := {}
	for key: String in _options:
		if bool(_specs[key].get("reloads", false)):
			kept[key] = _read(_options[key])
	for child in _game_rows.get_children():
		_game_rows.remove_child(child)
		child.queue_free()
	_advanced.clear()
	_specs.clear()
	_options.clear()
	_fields.clear()
	var saved := MEMORY.section(_game_id(), MEMORY.OPTIONS)
	_restoring = true
	for spec: Variant in context.get("play_options", []):
		if not spec is Dictionary or str((spec as Dictionary).get("key", "")) == "":
			continue
		var d: Dictionary = (spec as Dictionary).duplicate()
		var key := str(d.key)
		if kept.has(key):
			d["default"] = kept[key]
		_specs[key] = d
		var shown := d.duplicate()
		if saved.has(key) and not bool(d.get("reloads", false)) and _takes(d, saved[key]):
			shown["default"] = saved[key]
		_options[key] = _control_for(shown)
		_fields[key] = STYLE.field(str(d.get("label", key)), _options[key], str(d.get("description", "")))
		if str(d.get("tab", "")) == "advanced":
			_advanced.add(str(d.get("group", "")), _fields[key])
		else:
			_game_rows.add_child(_fields[key])
		_watch(_options[key], _remember_options)
		if bool(d.get("reloads", false)) and _options[key] is OptionButton:
			(_options[key] as OptionButton).item_selected.connect(func(_at: int) -> void: _reload.call_deferred(key))
	_restoring = false


func _game_id() -> String:
	return str(_context().get("game_id", ""))


## Whether a saved value still fits the option: a game may have changed its choices or its type since.
static func _takes(spec: Dictionary, value: Variant) -> bool:
	var choices: Array = spec.get("choices", [])
	if not choices.is_empty():
		return choices.any(func(c: Variant) -> bool:
			return str((c as Dictionary).get("value", (c as Dictionary).get("id", "")) if c is Dictionary else c) == str(value))
	var type := str(spec.get("type", "string")).to_lower()
	if type == "int" or type == "float":
		return value is float or value is int
	return value is bool if type == "bool" else value is String


static func _watch(control: Control, changed: Callable) -> void:
	if control is OptionButton:
		(control as OptionButton).item_selected.connect(changed.unbind(1))
	elif control is SpinBox:
		(control as SpinBox).value_changed.connect(changed.unbind(1))
	elif control is Button:
		(control as Button).toggled.connect(changed.unbind(1))
	elif control is LineEdit:
		(control as LineEdit).text_changed.connect(changed.unbind(1))


## Keeps what is off its default, and forgets what was put back to it.
func _remember_options() -> void:
	if _restoring:
		return
	var saved := MEMORY.section(_game_id(), MEMORY.OPTIONS)
	for key: String in _options:
		var value: Variant = _read(_options[key])
		if _moved(value, _specs[key].get("default")):
			saved[key] = value
		else:
			saved.erase(key)
	MEMORY.store(_game_id(), MEMORY.OPTIONS, saved)


func _server_controls() -> Dictionary:
	return {"server_name": _server_name, "max_players": _max_players, "bind_ip": _bind, "port": _port,
		"web_clients": _web, "web_port": _web_port, "register_tmc": _register}


func _restore_server() -> void:
	var saved := MEMORY.section(_game_id(), MEMORY.SERVER)
	var controls := _server_controls()
	for key: String in saved:
		var control := controls.get(key) as Control
		var value: Variant = saved[key]
		if control is SpinBox and (value is float or value is int):
			(control as SpinBox).value = float(value)
		elif control is Button and value is bool:
			(control as Button).set_pressed_no_signal(value)
		elif control is LineEdit and value is String:
			(control as LineEdit).text = value
	_web_port_row.visible = _web.button_pressed
	_check_open()


func _remember_server() -> void:
	var values := {}
	var controls := _server_controls()
	for key: String in controls:
		var control := controls[key] as Control
		if control is SpinBox:
			values[key] = int((control as SpinBox).value)
		elif control is Button:
			values[key] = (control as Button).button_pressed
		else:
			values[key] = (control as LineEdit).text
	MEMORY.store(_game_id(), MEMORY.SERVER, values)


func _reset_advanced() -> void:
	for key: String in _options:
		var spec := _specs[key]
		if str(spec.get("tab", "")) != "advanced":
			continue
		var control := _options[key]
		var value: Variant = spec.get("default")
		if control is OptionButton:
			var o := control as OptionButton
			for i in o.item_count:
				if str(o.get_item_metadata(i)) == str(value):
					o.select(i)
		elif control is SpinBox:
			(control as SpinBox).value = float(value) if value != null else (control as SpinBox).min_value
		elif control is Button:
			(control as Button).button_pressed = bool(value)
		else:
			(control as LineEdit).text = "" if value == null else str(value)
	_remember_options()


func _set_tab(tab: int) -> void:
	_tab = tab
	# Both of them: without a signal the button group releases nothing.
	for i in _tabs.get_child_count():
		(_tabs.get_child(i) as Button).set_pressed_no_signal(i == tab)
	_show_tab()


func _show_tab() -> void:
	if _tabs == null or _advanced == null:
		return
	var advanced := _tab == 1 and _has_advanced
	_tabs.visible = _mode != "" and _has_advanced
	_form.visible = _mode != "" and not advanced
	_advanced.visible = _mode != "" and advanced


## An option that changes the rest of the form (which game, where the menu serves several): its owner sends a new context.
func _reload(key: String) -> void:
	var changed: Callable = _context().get("option_changed", Callable())
	if changed.is_valid() and _options.has(key):
		changed.call(key, _read(_options[key]))


func _build_footer() -> Control:
	var bar := PanelContainer.new()
	var p := STYLE.palette()
	bar.add_theme_stylebox_override(&"panel", STYLE.kit().box(Color(p.surface, 0.92), STYLE.PANEL_RADIUS, p.line, 1, Vector4(12, 10, 12, 10)))
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 14)
	bar.add_child(row)
	_summary_picture = TextureRect.new()
	_summary_picture.custom_minimum_size = Vector2(86, 48)
	_summary_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_summary_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	row.add_child(_summary_picture)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override(&"separation", 0)
	row.add_child(words)
	_summary = STYLE.heading("", 3)
	_summary.autowrap_mode = TextServer.AUTOWRAP_OFF
	_summary.clip_text = true
	_summary.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.add_child(_summary)
	_summary_detail = STYLE.text("", true)
	_summary_detail.autowrap_mode = TextServer.AUTOWRAP_OFF
	_summary_detail.clip_text = true
	words.add_child(_summary_detail)
	_status = STYLE.status_line()
	words.add_child(_status)
	_progress = ProgressBar.new()
	_progress.custom_minimum_size.y = 6.0
	_progress.max_value = 1.0
	_progress.step = 0.001
	_progress.show_percentage = false
	_progress.visible = false
	words.add_child(_progress)
	_clear = STYLE.button("Clear map")
	_clear.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_clear.pressed.connect(func() -> void: _map.select(""))
	row.add_child(_clear)
	_start = STYLE.button("Start", true)
	_start.custom_minimum_size = Vector2(170, 48)
	_start.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_start.pressed.connect(_on_start)
	row.add_child(_start)
	return bar


func _fill_maps() -> void:
	var context := _context()
	_map.picture_fn = context.get("map_picture", Callable())
	_map.set_note(str(context.get("maps_note", "")))
	_map.set_loading(bool(context.get("maps_loading", false)))
	_fill_modes()
	_fill_cards()
	_mode_picked()
	if _asked_map != "" and _map.has(_asked_map):
		_map.select(_asked_map)
		_asked_map = ""


## What the picture cards offer: the maps, or for a game without any, its pictured modes.
func _fill_cards() -> void:
	var context := _context()
	var maps: Array = context.get("maps", [])
	var loading := bool(context.get("maps_loading", false))
	_mode_cards = not loading and maps.is_empty() and _modes.size() > 1 and _modes.any(
			func(entry: Dictionary) -> bool: return str(entry.get("image", "")) != "")
	_map.offer_default = not _mode_cards
	_map.noun = "mode" if _mode_cards else "map"
	if _mode_cards:
		_map.set_rows(_modes.map(func(entry: Dictionary) -> Dictionary: return {"id": str(entry.get("id", "")),
				"name": str(entry.get("name", "")), "detail": str(entry.get("detail", "")),
				"image": entry.get("image", "")}))
	else:
		_map.browse_modes = PackedStringArray(_modes.map(func(entry: Dictionary) -> String: return str(entry.get("id", ""))))
		_map.set_rows(maps, context.get("modes", []), true)
	if _game_mode != null:
		(_mode_rows.get_child(0) as Control).visible = not _mode_cards
	_form.use_main = _mode_cards or loading or not maps.is_empty()


func _on_card_picked(id: String) -> void:
	if _mode_cards and _game_mode != null and id != "" and id != _chosen_mode():
		for i in _game_mode.item_count:
			if str(_game_mode.get_item_metadata(i)) == id:
				_game_mode.select(i)
		_mode_picked()
	else:
		_follow_map(id)
		_summarise()


## The grid lists every mode's maps: picking one the chosen mode cannot host chooses a mode that can.
func _follow_map(id: String) -> void:
	var modes: Variant = _map.row_of(id).get("modes", [])
	if _game_mode == null or not (modes is Array) or (modes as Array).is_empty() or (modes as Array).has(_chosen_mode()):
		return
	for i in _game_mode.item_count:
		if (modes as Array).has(str(_game_mode.get_item_metadata(i))):
			_game_mode.select(i)
			_mode_picked()
			return


func _chosen_mode() -> String:
	if _game_mode != null:
		return str(STYLE.option_value(_game_mode))
	return str((_modes[0] as Dictionary).get("id", "")) if _modes.size() == 1 else ""


func _mode_entry() -> Dictionary:
	var id := _chosen_mode()
	for entry: Dictionary in _modes:
		if str(entry.get("id", "")) == id:
			return entry
	return {}


func _mode_picked() -> void:
	var entry := _mode_entry()
	_mode_text.text = str(entry.get("detail", ""))
	_mode_text.visible = _mode_text.text != "" and not _mode_cards
	_map.set_mode(_chosen_mode(), bool(entry.get("needs_map", false)))
	if _mode_cards and _map.selected() != _chosen_mode():
		_map.select(_chosen_mode())
	_offer_options()
	_summarise()


## Whether an option means anything for the match as it stands.
func _offered(spec: Dictionary) -> bool:
	var modes: Array = spec.get("modes", [])
	return (modes.is_empty() or modes.has(_chosen_mode())) \
			and str(spec.get("only", _mode)) in ["", _mode]


func _offer_options() -> void:
	var any := not _modes.is_empty()
	for key: String in _fields:
		_fields[key].visible = _offered(_specs[key])
		any = any or (_fields[key].visible and str(_specs[key].get("tab", "")) != "advanced")
	_game_card.visible = any
	_has_advanced = _advanced.offer()
	_show_tab()


func _summarise() -> void:
	if _summary == null:
		return
	var row := _map.row_of(_map.selected())
	var needs_map := bool(_mode_entry().get("needs_map", false))
	_summary.text = "Pick a map" if needs_map and _map.selected() == "" else str(row.get("name", "Default map"))
	_summary_picture.texture = _map.picture_of(row)
	_summary_picture.visible = _form.use_main
	var words := PackedStringArray()
	if not _modes.is_empty() and not _mode_cards:
		words.append(str(_mode_entry().get("name", "")))
	if str(row.get("phase", "")) != "" and _map.selected() != "":
		words.append(MAP_PICKER.INFO.label(str(row["phase"])))
	if str(row.get("detail", "")) != "" and _map.selected() != "":
		words.append(str(row["detail"]))
	if not bool(row.get("downloaded", true)):
		words.append("Downloads when you start")
	if not _form.use_main and not words.is_empty():
		_summary.text = words[0]  # A game with no maps to pick says its mode, not "Default map".
		words.remove_at(0)
	_summary_detail.text = "  |  ".join(words)
	_summary_detail.visible = _summary_detail.text != "" and _status.text == ""
	_summary.visible = _form.use_main or not _modes.is_empty()
	_clear.visible = _map.selected() != "" and not _busy and not needs_map and not _mode_cards


## The footer's picture was asked for with the grid's and may arrive after it was drawn.
func _on_map_pictured(id: String) -> void:
	if _summary_picture != null and id == _map.selected():
		_summary_picture.texture = _map.picture_of(_map.row_of(id))


## What the launcher is doing with the request: a line under the map, and how far a download is (0..1, below 0 unknown).
func show_progress(fraction: float, message: String) -> void:
	set_busy(true)
	STYLE.set_status(_status, message, "busy")
	_summary_detail.visible = false
	_progress.visible = fraction >= 0.0
	_progress.value = clampf(fraction, 0.0, 1.0)


## A result line under the map; anything but "busy" lets the player press Start again.
func on_status(message: String, kind: String = "error") -> void:
	set_busy(kind == "busy")
	STYLE.set_status(_status, message, kind)
	_summary_detail.visible = message == "" and _summary_detail.text != ""


func set_busy(on: bool) -> void:
	_busy = on
	if _start == null:
		return
	_start.disabled = on
	_clear.visible = not on and _map.selected() != "" and not bool(_mode_entry().get("needs_map", false)) and not _mode_cards
	if not on:
		_progress.visible = false


## A warning, never a block: an open server on every network is a choice the host may make.
func _check_open() -> void:
	var open := _password.text == "" and _bind.text.strip_edges() in ["", "*", "0.0.0.0", "::"]
	STYLE.set_status(_open_note, "No password: anyone who can reach this computer can join. Set one, or bind to one address." \
			if open else "", "warn")


func _control_for(spec: Dictionary) -> Control:
	var type := str(spec.get("type", "string")).to_lower()
	var value: Variant = spec.get("default")
	var choices: Array = spec.get("choices", [])
	if not choices.is_empty():
		return STYLE.option(choices, value)
	if type == "bool":
		return STYLE.toggle(bool(value))
	if type == "int" or type == "float":
		# No ceiling unless the game gives one: the box accepts any larger number.
		var s := STYLE.spin(0.0, float(spec.get("min", 0.0)), float(spec.get("max", 100.0)), float(spec.get("step", 1.0 if type == "int" else 0.1)))
		s.allow_greater = not spec.has("max")
		s.value = float(value) if value != null else s.min_value
		s.set_meta(&"int", type == "int")
		return s
	return STYLE.line_edit("", "" if value == null else str(value))


func _read(control: Control) -> Variant:
	if control is OptionButton:
		return STYLE.option_value(control as OptionButton)
	if control is SpinBox:
		var s := control as SpinBox
		# Typed but not entered yet. A value set from code reaches the text a frame later, so apply would undo it.
		if s.get_line_edit().has_focus():
			s.apply()
		return int(s.value) if bool(s.get_meta(&"int", false)) else s.value
	if control is Button:
		return (control as Button).button_pressed
	return (control as LineEdit).text


func _set_mode(mode: String) -> void:
	_mode = mode if mode == "solo" or (mode == "host" and not _is_web()) else ""
	if _footer == null:
		return
	_solo_card.set_pressed_no_signal(_mode == "solo")
	_host_card.set_pressed_no_signal(_mode == "host")
	_footer.visible = _mode != ""
	_network.visible = _mode == "host"
	_start.text = "Start server" if _mode == "host" else "Start"
	_fill_modes()
	if _mode_cards:
		_fill_cards()
	_mode_picked()
	_fit()


func _on_start() -> void:
	if _map.selected() == "" and bool(_mode_entry().get("needs_map", false)):
		STYLE.set_status(_status, "Pick a map for %s." % _mode_entry().get("name", "this mode"), "error")
		return
	if _mode == "host":
		_port.apply()
		_web_port.apply()
		_max_players.apply()
		var ip := _bind.text.strip_edges()
		if not (ip.is_valid_ip_address() or ip == "*"):
			STYLE.set_status(_status, "Bind IP address: enter an address such as 0.0.0.0.", "error")
			_bind.grab_focus()
			return
	on_status("Starting...", "busy")
	menu.call(&"request_solo", options())
