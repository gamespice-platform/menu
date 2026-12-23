extends Control
## The first scene of a game's exported build: the start menu, then the game.
##
## A game's one line, in `project.godot` under `[application]`:
## [codeblock]
## run/main_scene.template="res://addons/gs_menu/launch/gs_native_start.tscn"
## [/codeblock]
## and its data in `res://game/start.json`: `name`, `id`, `settings` (the game's settings namespace),
## `settings_dir` (only when it is not the default) and `bots` (the solo default; absent, no option).
##
## The editor keeps `run/main_scene` (only exports have the `template` feature). A web, headless or
## dedicated build, and any launch with user args (`-- --bots 4`, `-- --solo`), goes straight in.

const DATA := "res://game/start.json"
const MENU := "res://addons/gs_menu/start/gs_start_menu.gd"
const STYLE := "res://addons/gs_menu/start/gs_start_style.gd"

const NO_SERVERS := "This build plays solo. To join a server, use the GameSpice web player."
const NO_HOSTING := "Hosting is not in this build. Run ./server from gs-server-deploy on Linux or macOS."

## The solo bot count the game is started with; negative leaves the game's own.
static var _bots: int = -1

var _menu: Control = null
var _note: Label = null


func _ready() -> void:
	if goes_straight_in(OS.has_feature("web"), OS.has_feature("dedicated_server"),
			DisplayServer.get_name(), OS.get_cmdline_user_args()) or not ResourceLoader.exists(MENU):
		_enter_game.call_deferred()
		return
	_open_menu()


static func goes_straight_in(web: bool, dedicated: bool, display: String, user_args: PackedStringArray) -> bool:
	return web or dedicated or display == "headless" or not user_args.is_empty()


## The `setup` context for the menu, from a game's [constant DATA].
static func context_from(data: Dictionary) -> Dictionary:
	var options: Array = []
	if data.has("bots"):
		options.append({"key": "bot_quota", "label": "Bots", "type": "int",
			"default": int(data["bots"]), "min": 0, "choices": []})
	var context := {
		"game_id": str(data.get("id", "")),
		"game_name": str(data.get("name", ProjectSettings.get_setting("application/config/name", "GameSpice"))),
		"is_web": false,
		"maps": [],
		"play_options": options,
	}
	if data.has("settings"):
		context["settings_namespace"] = str(data["settings"])
	if data.has("settings_dir"):
		context["settings_directory"] = str(data["settings_dir"])
	return context


func _open_menu() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	if not data is Dictionary:
		# Exported: the .json is an imported resource.
		var res: JSON = load(DATA) as JSON if ResourceLoader.exists(DATA) else null
		data = res.data if res != null else {}
	_menu = (load(MENU) as GDScript).new() as Control
	add_child(_menu)
	_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu.connect(&"solo_requested", _on_solo)
	_menu.connect(&"join_requested", func(_target: Dictionary) -> void: _refuse(NO_SERVERS))
	_menu.connect(&"sign_in_requested", func() -> void: _refuse("Sign in from the GameSpice web player."))
	_menu.connect(&"exit_requested", func() -> void: get_tree().quit())
	_menu.call(&"setup", context_from(data as Dictionary))


func _on_solo(options: Dictionary) -> void:
	if str(options.get("mode", "solo")) == "host":
		_refuse(NO_HOSTING)
		return
	_bots = int((options.get("extra", {}) as Dictionary).get("bot_quota", -1))
	if _bots >= 0 and not get_tree().node_added.is_connected(_apply_bots):
		get_tree().node_added.connect(_apply_bots)
	_enter_game()


## The game reads `offline_bots` in `_ready`; this is set as the node enters, before that. Static:
## this scene is gone by the time the game's nodes arrive.
static func _apply_bots(node: Node) -> void:
	if _bots >= 0 and &"offline_bots" in node:
		node.set(&"offline_bots", _bots)


func _enter_game() -> void:
	# The base value: a feature override is what brought us here.
	get_tree().change_scene_to_file(str(ProjectSettings.get_setting("application/run/main_scene")))


## Said at the bottom of the menu, and on the play page's own status line when it has one.
func _refuse(message: String) -> void:
	if _note == null:
		_note = Label.new()
		_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_note.theme = _menu.theme
		add_child(_note)
		_note.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		_note.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_note.text = message
	if not ResourceLoader.exists(STYLE):
		return
	for node: Node in _menu.find_children("*", "", true, false):
		if node.has_method(&"options") and node.get(&"_status") is Label:
			(load(STYLE) as GDScript).call(&"set_status", node.get(&"_status"), message, "error")
