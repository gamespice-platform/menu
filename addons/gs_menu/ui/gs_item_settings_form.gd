extends VBoxContainer
## One workshop item in one game: its on/off switch and, behind a button, the settings it declares.
## Every change is kept on the device at once ([GSItemSettingsStore]), signed in or not; [signal changed]
## then says it is time to send it to the account. The start menu and the in-game panel both use it.
## Preload it by path.

## A change was saved on the device. Debounced, so dragging a slider sends one request.
signal changed()
## A change was just saved on the device: for whatever shows the item's state.
signal kept()

const PUSH_DELAY := 0.8

var game: String = ""
var content_id: String = ""

var _fields: Array[Dictionary] = []
var _default_on: bool = true
var _text: Callable = Callable()
var _button: Callable = Callable()
var _path: String = GSItemSettingsStore.PATH
var _toggle: CheckButton = null
var _reset: Button = null
var _open: Button = null
var _form: GSUiForm = null
var _timer: Timer = null
var _server_keys: PackedStringArray = []
var _server_name: String = ""
var _required: bool = false
var _servers_box: VBoxContainer = null


## The key a game's settings are kept under: the last segment of its slug or content id.
static func game_key(named: String) -> String:
	return named.strip_edges().trim_suffix("/").get_file()


## The declared fields, from the first that has them: the site's answer, the pack's
## provides.settings, the addons linked into this project.
static func schema_for(settings: Variant, provides: Variant, item: String) -> Variant:
	if settings is Dictionary and (settings as Dictionary).get("schema") is Array:
		return (settings as Dictionary)["schema"]
	if provides is Array:
		return provides
	var local: Variant = GSItemSettings.load_local().get(item)
	return (local as Dictionary).get("settings", []) if local is Dictionary else []


## The items the game ships with, {content_id, title, default}.
static func game_items() -> Array:
	return GSItemSettings.game_items()


## [param options]: settings (the site's answer for this item, or null), provides (the pack's
## provides.settings), default_on (bool), text (Callable(key, fallback) -> String),
## button (Callable(label) -> Button), path (the device store); in an online game server_keys (the
## server's aliases), server_name and required (the server needs this item, so its switch is locked).
func setup(for_game: String, for_content: String, options: Dictionary = {}) -> void:
	game = game_key(for_game)
	content_id = for_content
	_default_on = bool(options.get("default_on", true))
	_text = options.get("text", Callable())
	_button = options.get("button", Callable())
	_path = str(options.get("path", GSItemSettingsStore.PATH))
	add_theme_constant_override(&"separation", 8)
	_server_keys = GSItemSettingsStore.server_aliases(options.get("server_keys", PackedStringArray()))
	_server_name = str(options.get("server_name", ""))
	_required = bool(options.get("required", false))
	var settings: Variant = options.get("settings")
	_fields = _fields_of(schema_for(settings, options.get("provides"), content_id))
	_take_account(settings)

	var line := HFlowContainer.new()
	line.add_theme_constant_override(&"h_separation", 10)
	add_child(line)
	_toggle = CheckButton.new()
	_toggle.custom_minimum_size.y = 44
	_toggle.text = _say("enabled", "Enabled in this game")
	_toggle.button_pressed = GSItemSettingsStore.is_enabled(game, content_id, _default_on, _path)
	_toggle.toggled.connect(func(_on: bool) -> void: _save())
	if _required:
		_toggle.set_pressed_no_signal(true)
		_toggle.disabled = true
	line.add_child(_toggle)
	if not _fields.is_empty():
		_open = _make_button(_say("settings", "Settings"))
		_open.toggle_mode = true
		_open.toggled.connect(_show_form)
		line.add_child(_open)
	_reset = _make_button(_say("reset", "Reset to defaults"))
	_reset.pressed.connect(_reset_all)
	line.add_child(_reset)
	_offer_reset()

	if _required:
		add_child(_line(_say("required", "Required by this server")))
	_servers_box = VBoxContainer.new()
	add_child(_servers_box)
	_draw_servers()

	var note := Label.new()
	note.text = _say("next_match", "Changes apply at the next match.")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = 1.0
	note.modulate.a = 0.7
	add_child(note)

	_timer = Timer.new()
	_timer.one_shot = true
	_timer.wait_time = PUSH_DELAY
	_timer.timeout.connect(func() -> void: changed.emit())
	add_child(_timer)


## A change still waiting for the timer is sent when the page goes away.
func _exit_tree() -> void:
	if _timer != null and not _timer.is_stopped():
		_timer.stop()
		changed.emit()


## A field's `games` may name this game by slug, content id or name half.
func _fields_of(raw: Variant) -> Array[Dictionary]:
	var out: Array = []
	for entry: Variant in (raw if raw is Array else []):
		if not entry is Dictionary:
			continue
		var field := (entry as Dictionary).duplicate()
		if field.get("games") is Array:
			field["games"] = (field["games"] as Array).map(func(g: Variant) -> String:
				var named := game_key(str(g))
				return game if _short(named) == _short(game) else named)
		out.append(field)
	var fields := GSItemSettings.fields_for(out, game)
	# The form refuses the whole schema over a condition on a field this game does not have.
	var names := fields.map(func(f: Dictionary) -> String: return f["name"])
	for field in fields:
		var cond: Variant = field.get("visible_if")
		if cond is Dictionary and not (cond as Dictionary).keys().all(
				func(k: Variant) -> bool: return str(k) != field["name"] and names.has(str(k))):
			field.erase("visible_if")
	return fields


static func _short(named: String) -> String:
	return named.trim_prefix("game-").trim_prefix("mg-")


## The account's copy, taken unless a change here is still waiting to be sent.
func _take_account(settings: Variant) -> void:
	if not settings is Dictionary or not (settings as Dictionary).has("version"):
		return
	var row: Dictionary = settings
	# A saved list can be older than what a sync has since brought to this device.
	if int(row.get("version", 0)) < int(GSItemSettingsStore.entry(game, content_id, _path)["version"]):
		return
	var values: Variant = row.get("values")
	GSItemSettingsStore.apply_account(game, content_id, values if values is Dictionary else {},
		row.get("enabled"), int(row.get("version", 0)), _path, row.get("servers", false))


func _line(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 1.0
	return label


## Which servers the item is on for: all of them, or a list.
func _draw_servers() -> void:
	for child in _servers_box.get_children():
		_servers_box.remove_child(child)
		child.queue_free()
	var kept: Variant = GSItemSettingsStore.entry(game, content_id, _path)["servers"]
	var only: bool = kept != null and kept["mode"] == GSItemSettingsStore.MODE_ONLY
	var list: Array = kept["list"] if kept != null else []

	var mode := OptionButton.new()
	mode.name = "ServerMode"
	mode.custom_minimum_size.y = 44
	mode.add_item(_say("all_servers", "All servers"))
	mode.add_item(_say("only_servers", "Only these servers"))
	mode.select(1 if only else 0)
	mode.item_selected.connect(func(i: int) -> void: _keep_servers(i == 1, list))
	_servers_box.add_child(mode)

	if not _server_keys.is_empty() and not _required:
		var here := CheckButton.new()
		here.name = "OnThisServer"
		here.custom_minimum_size.y = 44
		here.text = _say("this_server", "On for this server")
		here.button_pressed = GSItemSettingsStore.on_for_server(kept, _server_keys)
		here.toggled.connect(func(on: bool) -> void:
			var next := list.filter(func(s: Dictionary) -> bool: return not s["key"] in _server_keys)
			if on:
				next.append({"key": _server_keys[0], "name": _server_name, "from_server": false})
			# Turning it off under "all" leaves a list without this server.
			_keep_servers(true, next))
		_servers_box.add_child(here)

	if not only:
		return
	if list.is_empty():
		_servers_box.add_child(_line(_say("no_servers", "No server is listed, so this is off everywhere, solo too.")))
	for server: Dictionary in list:
		var row := HBoxContainer.new()
		var named: String = server["name"] if server["name"] != "" else server["key"]
		if server["from_server"]:
			named = _say("added_by", "Added by {server}").replace("{server}", named)
		var label := _line(named)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		var drop := _make_button(_say("remove_server", "Remove"))
		drop.pressed.connect(func() -> void:
			_keep_servers(true, list.filter(func(s: Dictionary) -> bool: return s["key"] != server["key"])))
		row.add_child(drop)
		_servers_box.add_child(row)


func _keep_servers(only: bool, list: Array) -> void:
	var mode: String = GSItemSettingsStore.MODE_ONLY if only else GSItemSettingsStore.MODE_ALL
	var saved := GSItemSettingsStore.set_servers(game, content_id, {"mode": mode, "list": list}, _path)
	if not saved.ok:
		GSLog.warn("item.settings", "not saved", {"content": content_id, "why": saved.error.message})
		return
	_timer.start()
	kept.emit()
	# Deferred: the control that asked is one of those rebuilt.
	_draw_servers.call_deferred()


func _values() -> Dictionary:
	var kept: Dictionary = GSItemSettingsStore.entry(game, content_id, _path)["values"]
	return GSItemSettings.resolve(_fields, [kept])


func _show_form(on: bool) -> void:
	if _form == null and on:
		_form = GSUiForm.new()
		_form.chrome = false
		var built := _form.build(_fields, _values())
		if not built.ok:
			GSLog.warn("item.settings", "settings not shown", {"content": content_id, "why": built.error.message})
		_form.value_changed.connect(func(_name: String, _value: Variant) -> void: _save())
		_form.resized.connect(func() -> void: _label_options.call_deferred())
		add_child(_form)
		_label_options()
	if _form != null:
		_form.visible = on


## GSUiForm shows an enum's values; `enum_labels` is put on top. Again after it rebuilds its rows.
func _label_options() -> void:
	for field in _fields:
		var labels: Variant = field.get("enum_labels")
		if not labels is Dictionary or not field.has("enum") or _form.row(field["name"]) == null:
			continue
		for found in _form.row(field["name"]).find_children("*", "OptionButton", true, false):
			var option := found as OptionButton
			var choices: Array = field["enum"]
			for i in mini(option.item_count, choices.size()):
				option.set_item_text(i, str((labels as Dictionary).get(choices[i], choices[i])))


func _save() -> void:
	var was := GSItemSettingsStore.entry(game, content_id, _path)
	var values: Dictionary = (was["values"] as Dictionary).duplicate()
	if _form != null:
		var now := _form.values()
		for field in _fields:
			var key: String = field["name"]
			var value: Variant = GSItemSettings.coerce(field, now.get(key))
			if value == null:
				continue
			# A default is not kept, so a later default of the pack's reaches the player.
			if value == field["default"]:
				values.erase(key)
			else:
				values[key] = value
	var on: Variant = null if _toggle.button_pressed == _default_on else _toggle.button_pressed
	if _required:
		on = was["enabled"]
	_keep(values, on)


func _reset_all() -> void:
	_toggle.set_pressed_no_signal(_default_on or _required)
	if _form != null:
		var _set := _form.set_values(GSItemSettings.resolve(_fields))
	_keep({}, null)


func _keep(values: Dictionary, on: Variant) -> void:
	var saved := GSItemSettingsStore.save(game, content_id, values, on, _path)
	if not saved.ok:
		GSLog.warn("item.settings", "not saved", {"content": content_id, "why": saved.error.message})
		return
	_offer_reset()
	_timer.start()
	kept.emit()


func _offer_reset() -> void:
	var e := GSItemSettingsStore.entry(game, content_id, _path)
	_reset.disabled = (e["values"] as Dictionary).is_empty() and e["enabled"] == null


func _say(key: String, fallback: String) -> String:
	return str(_text.call(key, fallback)) if _text.is_valid() else fallback


func _make_button(label: String) -> Button:
	if _button.is_valid():
		return _button.call(label) as Button
	var button := Button.new()
	button.text = label
	return button
