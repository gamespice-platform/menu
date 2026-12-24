extends Control
## Play Solo or Self-Host: choose one first; solo shows no network options. Starting emits the
## start menu's solo_requested; this page runs nothing itself.
## Optional context keys: default_port, default_web_port, modes ([{id, name, detail}], the default first),
## map_picture (row -> Texture2D, may await), option_changed ((key, value), for an option with `reloads`). on_shown args: mode ("solo"|"host"), map, game_mode.
## A play option may add `modes` (the game modes it means something in) and `only` ("solo" or "host").

const STYLE := preload("../gs_start_style.gd")
const MAP_PICKER := preload("../gs_start_map_picker.gd")
## Narrower than this, the options go under the maps.
const TWO_COLUMNS := 860.0
const OPTIONS_WIDTH := 400.0
const DEFAULT_PORT := 6070
const DEFAULT_WEB_PORT := 6065

var menu: Control = null

var _mode: String = ""
var _body: VBoxContainer = null
var _choice: HFlowContainer = null
var _form: BoxContainer = null
var _network: Control = null
var _status: Label = null
var _start: Button = null
var _solo_card: Button = null
var _host_card: Button = null

var _view: Control = null
var _side: VBoxContainer = null
var _maps_card: PanelContainer = null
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
var _game_mode: OptionButton = null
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
	_view = Control.new()
	_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(_view)
	_body = STYLE.page_body(_view, 0.0)
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	(_body.get_parent() as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL
	_form = BoxContainer.new()
	_form.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_form.add_theme_constant_override(&"separation", 16)
	_body.add_child(_form)
	_build_form()
	_footer = _build_footer()
	page.add_child(_footer)
	resized.connect(_fit)
	_fit()
	_set_mode(_mode)
	_summarise()


## Maps beside the options when there is room, above them when there is not.
func _fit() -> void:
	if _form == null:
		return
	var wide := size.x >= TWO_COLUMNS
	_form.vertical = not wide or not _maps_card.visible
	_side.custom_minimum_size.x = clampf(size.x * 0.34, 300.0, OPTIONS_WIDTH) if wide and _maps_card.visible else 0.0
	_side.size_flags_horizontal = Control.SIZE_FILL if wide and _maps_card.visible else Control.SIZE_EXPAND_FILL
	_maps_card.custom_minimum_size.y = 0.0 if wide else clampf(size.y * 0.7, 340.0, 620.0)


## The menu's context changed: a map list that arrived after the page was built.
func on_context() -> void:
	var context := _context()
	var shape := hash([context.get("modes", []), context.get("play_options", [])])
	if shape != _shape:
		_fill_game(context)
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
		_map.select(map)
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
	return {
		"mode": "host" if host else "solo",
		"map": _map.selected(),
		"game_mode": _chosen_mode(),
		"bind_ip": _bind.text.strip_edges() if host else "127.0.0.1",
		"port": int(_port.value) if host else 0,
		"web_clients": host and _web.button_pressed,
		"web_port": int(_web_port.value) if host and _web.button_pressed else 0,
		"server_name": _server_name.text.strip_edges() if host else "",
		"password": _password.text if host else "",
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
	b.add_theme_stylebox_override(&"normal", kit.box(Color(p.surface, 0.82), 12, p.line, 1))
	var lit := kit.box(Color(p.accent, 0.18), 12, p.accent, 2)
	for state: StringName in [&"pressed", &"hover_pressed"]:
		b.add_theme_stylebox_override(state, lit)
	b.add_theme_stylebox_override(&"hover", kit.box(Color(p.accent, 0.10), 12, Color(p.accent, 0.5), 1))
	b.add_theme_stylebox_override(&"disabled", kit.box(Color(p.surface, 0.4), 12, p.line, 1))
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
	_maps_card = STYLE.card()
	_maps_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_maps_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map = MAP_PICKER.new()
	_map.picked.connect(func(_id: String) -> void: _summarise())
	STYLE.card_body(_maps_card).add_child(_map)
	_form.add_child(_maps_card)
	_side = VBoxContainer.new()
	_side.add_theme_constant_override(&"separation", 14)
	_form.add_child(_side)
	_build_game(context)

	var network := STYLE.card("Server")
	_network = network
	var net := STYLE.card_body(network)
	_server_name = STYLE.line_edit("%s server" % context.get("game_name", "My"), "")
	net.add_child(STYLE.field("Server name", _server_name))
	_password = STYLE.line_edit("Leave empty for no password", "", true)
	net.add_child(STYLE.field("Password", _password))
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
	_side.add_child(network)
	_fill_maps()


func _build_game(context: Dictionary) -> void:
	_game_card = STYLE.card("Match")
	_game_rows = VBoxContainer.new()
	_game_rows.add_theme_constant_override(&"separation", 12)
	STYLE.card_body(_game_card).add_child(_game_rows)
	_side.add_child(_game_card)
	_fill_game(context)


## The mode and option fields; built again when another game is chosen, keeping what both have.
func _fill_game(context: Dictionary) -> void:
	_shape = hash([context.get("modes", []), context.get("play_options", [])])
	var kept := {}
	for key: String in _options:
		if bool(_specs[key].get("reloads", false)):
			kept[key] = _read(_options[key])
	for child in _game_rows.get_children():
		_game_rows.remove_child(child)
		child.queue_free()
	_specs.clear()
	_options.clear()
	_fields.clear()
	_game_mode = null
	_mode_text = null
	var rows := _game_rows
	var modes: Array = context.get("modes", [])
	if modes.size() > 1:
		_game_mode = STYLE.option(modes, context.get("default_mode", (modes[0] as Dictionary).get("id", "")))
		_game_mode.item_selected.connect(func(_at: int) -> void: _mode_picked())
		rows.add_child(STYLE.field("Game mode", _game_mode))
		_mode_text = STYLE.text("", true)
		rows.add_child(_mode_text)
	for spec: Variant in context.get("play_options", []):
		if not spec is Dictionary or str((spec as Dictionary).get("key", "")) == "":
			continue
		var d: Dictionary = (spec as Dictionary).duplicate()
		var key := str(d.key)
		if kept.has(key):
			d["default"] = kept[key]
		_specs[key] = d
		_options[key] = _control_for(d)
		_fields[key] = STYLE.field(str(d.get("label", key)), _options[key], str(d.get("description", "")))
		rows.add_child(_fields[key])
		if bool(d.get("reloads", false)) and _options[key] is OptionButton:
			(_options[key] as OptionButton).item_selected.connect(func(_at: int) -> void: _reload.call_deferred(key))


## An option that changes the rest of the form (which game, where the menu serves several): its owner sends a new context.
func _reload(key: String) -> void:
	var changed: Callable = _context().get("option_changed", Callable())
	if changed.is_valid() and _options.has(key):
		changed.call(key, _read(_options[key]))


func _build_footer() -> Control:
	var bar := PanelContainer.new()
	var p := STYLE.palette()
	bar.add_theme_stylebox_override(&"panel", STYLE.kit().box(Color(p.surface, 0.92), 12, p.line, 1, Vector4(12, 10, 12, 10)))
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
	var maps: Array = context.get("maps", [])
	_map.picture_fn = context.get("map_picture", Callable())
	_map.set_rows(maps)
	_maps_card.visible = not maps.is_empty()
	_mode_picked()
	_fit()


func _chosen_mode() -> String:
	return "" if _game_mode == null else str(STYLE.option_value(_game_mode))


func _mode_picked() -> void:
	var id := _chosen_mode()
	for entry: Dictionary in _context().get("modes", []) if _mode_text != null else []:
		if str(entry.get("id", "")) == id:
			_mode_text.text = str(entry.get("detail", ""))
			_mode_text.visible = _mode_text.text != ""
	_map.set_mode(id)
	_offer_options()
	_summarise()


## Whether an option means anything for the match as it stands.
func _offered(spec: Dictionary) -> bool:
	var modes: Array = spec.get("modes", [])
	return (modes.is_empty() or modes.has(_chosen_mode())) \
			and str(spec.get("only", _mode)) in ["", _mode]


func _offer_options() -> void:
	var any := _game_mode != null
	for key: String in _fields:
		_fields[key].visible = _offered(_specs[key])
		any = any or _fields[key].visible
	_game_card.visible = any


func _summarise() -> void:
	if _summary == null:
		return
	var row := _map.row_of(_map.selected())
	_summary.text = str(row.get("name", "Default map"))
	_summary_picture.texture = _map.picture_of(row)
	_summary_picture.visible = _maps_card.visible
	var words := PackedStringArray()
	if _game_mode != null:
		words.append(_game_mode.get_item_text(_game_mode.selected))
	if str(row.get("detail", "")) != "" and _map.selected() != "":
		words.append(str(row["detail"]))
	if not bool(row.get("downloaded", true)):
		words.append("Downloads when you start")
	_summary_detail.text = "  |  ".join(words)
	_summary_detail.visible = _summary_detail.text != "" and _status.text == ""
	_summary.visible = _maps_card.visible or _game_mode != null
	_clear.visible = _map.selected() != "" and not _busy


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
	_clear.visible = not on and _map.selected() != ""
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
	_form.visible = _mode != ""
	_footer.visible = _mode != ""
	_network.visible = _mode == "host"
	_start.text = "Start server" if _mode == "host" else "Start"
	_offer_options()


func _on_start() -> void:
	if _mode == "host":
		_port.apply()
		_web_port.apply()
		var ip := _bind.text.strip_edges()
		if not (ip.is_valid_ip_address() or ip == "*"):
			STYLE.set_status(_status, "Bind IP address: enter an address such as 0.0.0.0.", "error")
			_bind.grab_focus()
			return
	on_status("Starting...", "busy")
	menu.call(&"request_solo", options())
