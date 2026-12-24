extends Control
## Play Solo or Self-Host: choose one first; solo shows no network options. Starting emits the
## start menu's solo_requested; this page runs nothing itself.
## Optional context keys: default_port, default_web_port. on_shown args: mode ("solo"|"host"), map.

const STYLE := preload("../gs_start_style.gd")
const DEFAULT_PORT := 6070
const DEFAULT_WEB_PORT := 6065

var menu: Control = null

var _mode: String = ""
var _body: VBoxContainer = null
var _choice: HFlowContainer = null
var _form: VBoxContainer = null
var _network: Control = null
var _status: Label = null
var _start: Button = null
var _solo_card: Button = null
var _host_card: Button = null

var _map: OptionButton = null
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
	_body = STYLE.page_body(self)
	_choice = HFlowContainer.new()
	_choice.add_theme_constant_override(&"h_separation", 14)
	_choice.add_theme_constant_override(&"v_separation", 14)
	_body.add_child(_choice)
	var group := ButtonGroup.new()
	_solo_card = _mode_card("Play Solo", "Just you and the bots, on this computer. No network setup.", "solo", group)
	_host_card = _mode_card("Self-Host", "Run a server your friends can join.", "host", group)
	if _is_web():
		_host_card.disabled = true
		_body.add_child(STYLE.text("Self-hosting needs the native app: a browser cannot accept connections. Play Solo works here.", true))
	_form = VBoxContainer.new()
	_form.add_theme_constant_override(&"separation", 14)
	_body.add_child(_form)
	_build_form()
	_set_mode(_mode)


func on_shown(args: Dictionary) -> void:
	if _form == null:
		return
	var mode := str(args.get("mode", _mode))
	_set_mode(mode)
	var map := str(args.get("map", ""))
	if map != "" and _map != null:
		for i in _map.item_count:
			if str(_map.get_item_metadata(i)) == map:
				_map.select(i)
	STYLE.set_status(_status, "")
	if _mode == "":
		_solo_card.grab_focus.call_deferred()


## The dictionary solo_requested carries, from the form as it stands.
func options() -> Dictionary:
	var host := _mode == "host"
	var extra: Dictionary = {}
	for key: String in _options:
		extra[key] = _read(_options[key])
	return {
		"mode": "host" if host else "solo",
		"map": str(STYLE.option_value(_map)) if _map != null else "",
		"bind_ip": _bind.text.strip_edges() if host else "127.0.0.1",
		"port": int(_port.value) if host else 0,
		"web_clients": host and _web.button_pressed,
		"web_port": int(_web_port.value) if host and _web.button_pressed else 0,
		"server_name": _server_name.text.strip_edges() if host else "",
		"password": _password.text if host else "",
		"register_tmc": host and _register.button_pressed,
		"extra": extra,
	}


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
	b.custom_minimum_size = Vector2(300, 112)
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
	lines.add_child(STYLE.heading(title, 2))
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
	_form.add_child(network)

	var game := STYLE.card("Game")
	var rows := STYLE.card_body(game)
	var maps: Array = context.get("maps", [])
	if not maps.is_empty():
		_map = STYLE.option(maps, (maps[0] as Dictionary).get("id") if maps[0] is Dictionary else maps[0])
		rows.add_child(STYLE.field("Map", _map))
	for spec: Variant in context.get("play_options", []):
		if not spec is Dictionary or str((spec as Dictionary).get("key", "")) == "":
			continue
		var d: Dictionary = spec
		var control := _control_for(d)
		_options[str(d.key)] = control
		rows.add_child(STYLE.field(str(d.get("label", d.key)), control, str(d.get("description", ""))))
	game.visible = rows.get_child_count() > 1
	_form.add_child(game)

	_status = STYLE.status_line()
	_form.add_child(_status)
	_start = STYLE.button("Start", true)
	_start.custom_minimum_size = Vector2(220, 48)
	_start.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_start.pressed.connect(_on_start)
	_form.add_child(_start)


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
	if _form == null:
		return
	_solo_card.set_pressed_no_signal(_mode == "solo")
	_host_card.set_pressed_no_signal(_mode == "host")
	_form.visible = _mode != ""
	_network.visible = _mode == "host"
	_start.text = "Start server" if _mode == "host" else "Start"


func _on_start() -> void:
	if _mode == "host":
		_port.apply()
		_web_port.apply()
		var ip := _bind.text.strip_edges()
		if not (ip.is_valid_ip_address() or ip == "*"):
			STYLE.set_status(_status, "Bind IP address: enter an address such as 0.0.0.0.", "error")
			_bind.grab_focus()
			return
	STYLE.set_status(_status, "Starting...", "busy")
	menu.call(&"request_solo", options())
