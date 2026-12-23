extends Control
## Quick Play: pick what matters, press Play, and join the best server the site finds.
## When there is none, it says so and offers solo or self-hosting instead.

const STYLE := preload("../gs_start_style.gd")
const ONLINE := preload("../gs_start_online.gd")

## Seconds the scan stays up at least, so a fast answer still reads as a search.
const MIN_SCAN := 1.1
## Seconds the found server is shown before joining.
const FOUND_PAUSE := 0.8
const REGIONS: Array[Dictionary] = [
	{"value": "", "label": "Automatic (nearest)"}, {"value": "NA", "label": "North America"},
	{"value": "SA", "label": "South America"}, {"value": "EU", "label": "Europe"},
	{"value": "AS", "label": "Asia"}, {"value": "OC", "label": "Oceania"},
	{"value": "AF", "label": "Africa"}, {"value": "AN", "label": "Antarctica"},
]

var menu: Control = null

var _map: OptionButton = null
var _region: OptionButton = null
var _mode: LineEdit = null
var _min_players: SpinBox = null
var _quiet: Button = null
var _official: Button = null
var _rotation: Button = null
var _play: Button = null
var _criteria: PanelContainer = null
var _scan: PanelContainer = null
var _radar: Radar = null
var _scan_text: Label = null
var _cancel: Button = null
var _none: PanelContainer = null
var _none_title: Label = null
var _none_text: Label = null
## Bumped by each search and each cancel; an older search's answer is dropped.
var _generation: int = 0


func _ready() -> void:
	var column := STYLE.page_body(self)
	_build_criteria(column)
	_build_scan(column)
	_build_none(column)
	_play = STYLE.button("Play", true)
	_play.custom_minimum_size = Vector2(240, STYLE.CONTROL_HEIGHT * 1.5)
	_play.add_theme_font_size_override(&"font_size", STYLE.SIZE_TITLE)
	_play.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_play.pressed.connect(_search)
	column.add_child(_play)
	_show_state(_criteria)


func on_shown(_args: Dictionary) -> void:
	_generation += 1
	_fill_maps()
	_show_state(_criteria)
	_play.grab_focus.call_deferred()


func _context() -> Dictionary:
	if menu == null:
		return {}
	return menu.get(&"context")


func _build_criteria(column: VBoxContainer) -> void:
	_criteria = STYLE.card("What to look for")
	column.add_child(_criteria)
	var body := STYLE.card_body(_criteria)
	_map = STYLE.option([{"value": "", "label": "Any map"}])
	body.add_child(STYLE.field("Map", _map))
	_mode = STYLE.line_edit("Any game mode")
	body.add_child(STYLE.field("Game mode", _mode))
	_region = STYLE.option(REGIONS, "")
	body.add_child(STYLE.field("Region", _region))
	_min_players = STYLE.spin(0, 0, 100000)
	body.add_child(STYLE.field("Fewest players", _min_players, "0 also takes empty servers."))
	_quiet = STYLE.toggle(false)
	body.add_child(STYLE.field("Prefer a quiet server", _quiet))
	_official = STYLE.toggle(false)
	body.add_child(STYLE.field("Official servers only", _official))
	_rotation = STYLE.toggle(false)
	body.add_child(STYLE.field("Include rotating servers", _rotation, "Servers of other games that run this one in their rotation."))


func _build_scan(column: VBoxContainer) -> void:
	_scan = STYLE.card()
	column.add_child(_scan)
	var body := STYLE.card_body(_scan)
	_radar = Radar.new()
	_radar.tint = STYLE.palette().accent
	_radar.custom_minimum_size = Vector2(160, 160)
	_radar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(_radar)
	_scan_text = STYLE.heading("Searching for a match...", 2)
	_scan_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(_scan_text)
	_cancel = STYLE.button("Cancel")
	_cancel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_cancel.pressed.connect(func() -> void: on_shown({}))
	body.add_child(_cancel)


func _build_none(column: VBoxContainer) -> void:
	_none = STYLE.card()
	column.add_child(_none)
	var body := STYLE.card_body(_none)
	_none_title = STYLE.heading("No servers found", 1)
	_none_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(_none_title)
	_none_text = STYLE.text("", true)
	_none_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(_none_text)
	var solo := STYLE.button("Play solo or self-host", true)
	solo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	solo.pressed.connect(func() -> void:
		if menu != null:
			menu.call(&"open_page", "play"))
	body.add_child(solo)
	var again := STYLE.button("Change what to look for")
	again.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	again.pressed.connect(func() -> void: on_shown({}))
	body.add_child(again)


func _fill_maps() -> void:
	var chosen := str(STYLE.option_value(_map))
	_map.clear()
	_map.add_item("Any map")
	_map.set_item_metadata(0, "")
	var maps: Array = _context().get("maps", [])
	for entry: Variant in maps:
		if not entry is Dictionary:
			continue
		var d: Dictionary = entry
		var id := str(d.get("id", ""))
		_map.add_item(str(d.get("name", id)))
		_map.set_item_metadata(_map.item_count - 1, id)
		if id == chosen:
			_map.select(_map.item_count - 1)


func _show_state(card: Control) -> void:
	_criteria.visible = card == _criteria
	_play.visible = card == _criteria
	_scan.visible = card == _scan
	_none.visible = card == _none
	_radar.set_process(card == _scan)


func _request_body() -> Dictionary:
	var body := {
		"app": str(_context().get("game_id", "")),
		"needAddress": true,
		"rotation": _rotation.button_pressed,
		"officialOnly": _official.button_pressed,
		"preferEmpty": _quiet.button_pressed,
		"minPlayers": int(_min_players.value),
	}
	var map := str(STYLE.option_value(_map))
	var region := str(STYLE.option_value(_region))
	var mode := _mode.text.strip_edges()
	if map != "":
		body["map"] = map
	if region != "":
		body["region"] = region
	if mode != "":
		body["gameMode"] = mode
	return body


func _search() -> void:
	_generation += 1
	var mine := _generation
	_scan_text.text = "Searching for a match..."
	_cancel.visible = true
	_show_state(_scan)
	_cancel.grab_focus()
	var started := Time.get_ticks_msec()
	var url := ONLINE.site_of(_context()) + "/api/app/v1/play/quick-match"
	var reply: Dictionary = await ONLINE.request_json(self, url, _request_body())
	var left := MIN_SCAN - (Time.get_ticks_msec() - started) / 1000.0
	if left > 0.0:
		await get_tree().create_timer(left).timeout
	if mine != _generation:
		return
	if not reply["ok"]:
		_show_none("Could not search", str(reply["error"]))
		return
	var result: Variant = (reply["body"] as Dictionary).get("data")
	var best: Variant = (result as Dictionary).get("best") if result is Dictionary else null
	if not best is Dictionary or str((best as Dictionary).get("host", "")) == "":
		_show_none("No servers found", "Nobody is running a server that matches right now. Start your own and others can join it.")
		return
	_join(best, mine)


func _join(best: Dictionary, mine: int) -> void:
	var name_text := str(best.get("name", "a server"))
	_scan_text.text = "Joining %s (%d/%d)" % [name_text, int(best.get("curUsers", 0)), int(best.get("maxUsers", 0))]
	_cancel.grab_focus()
	await get_tree().create_timer(FOUND_PAUSE).timeout
	if mine != _generation or menu == null:
		return
	_cancel.visible = false
	var web := bool(menu.call(&"is_web"))
	menu.call(&"request_join", ONLINE.join_target(web, str(best["host"]), int(best.get("port", 0)), best.get("id")))


func _show_none(title: String, message: String) -> void:
	_none_title.text = title
	_none_text.text = message
	_show_state(_none)


## The scanning icon: rings, a turning sweep with a fading tail, and a blip.
class Radar:
	extends Control

	const TAIL := 24
	const SPEED := 3.2

	var tint: Color = Color.WHITE
	var _angle: float = 0.0

	func _process(delta: float) -> void:
		_angle = fmod(_angle + delta * SPEED, TAU)
		queue_redraw()

	func _draw() -> void:
		var centre := size * 0.5
		var radius := minf(size.x, size.y) * 0.5 - 2.0
		for ring: int in 3:
			draw_arc(centre, radius * (ring + 1) / 3.0, 0.0, TAU, 64, Color(tint, 0.3), 1.5, true)
		for i: int in TAIL:
			var a := _angle - i * 0.05
			draw_line(centre, centre + Vector2.from_angle(a) * radius, Color(tint, 0.8 * (1.0 - float(i) / TAIL)), 2.0, true)
		var fade := 1.0 - fposmod(_angle - 5.3, TAU) / TAU
		draw_circle(centre + Vector2.from_angle(5.3) * radius * 0.62, 4.0, Color(tint, fade))
