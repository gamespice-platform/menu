extends Control
## The first scene of a game's exported build: the start menu, then the game. Also the entry of the
## self-hosted server's child process ([code]gs_native_host.gd[/code]).
##
## A game's one line, in `project.godot` under `[application]`:
## [codeblock]
## run/main_scene.template="res://addons/gs_menu/launch/gs_native_start.tscn"
## [/codeblock]
## and its data in `res://game/start.json`: `name`, `id`, `settings` (the game's settings namespace),
## `settings_dir` (only when it is not the default) and `bots` (the solo default; absent, no option).
## Hosting needs `server_scene` and `module` (as in `game.yml`); `max_players` is optional.
## The map picker is `maps` (ids or `{id, name}`) or `maps_script`, a script with a static
## `start_menu_maps()` returning the same; a row with `solo_only` (downloaded when picked) is refused
## for hosting. The choice reaches a solo game as `GSRegistry` `gs_solo`
## `start_map`, a hosted one as `--map <id>` and, when given, the console's `map_command <id>`.
## `id` is also the app the server is listed under on TMC.
## The picture behind the menu is [constant BACKGROUND], or the path in `background`; without one the menu is plain.
##
## The editor keeps `run/main_scene` (only exports have the `template` feature). A web, headless or
## dedicated build, and any launch with user args (`-- --bots 4`, `-- --solo`), goes straight in.

const DATA := "res://game/start.json"
const BACKGROUND := "res://game/start_background.jpg"
const MENU := "res://addons/gs_menu/start/gs_start_menu.gd"
const STYLE := "res://addons/gs_menu/start/gs_start_style.gd"
const SESSION := preload("gs_native_session.gd")
const HOST := preload("gs_native_host.gd")
const CLASSES := preload("gs_native_class.gd")
const COVER := preload("gs_native_cover.gd")
const WINDOW_STORE := preload("../runtime/gs_menu_window_store.gd")
const AUTH_CONFIG := "res://client/auth.json"

## The solo bot count the game is started with; negative leaves the game's own.
static var _bots: int = -1
## The solo map choice; the registry holds it for the game to read.
static var _solo: SoloRequest = null

var _menu: Control = null
var _note: Label = null
var _data: Dictionary = {}
var _auth: Node = null
var _session: Node = null
var _signing_in: bool = false


## What the web shell's solo service answers, as far as a native build needs it.
class SoloRequest extends RefCounted:
	var start_map: String = ""


func _ready() -> void:
	var host_config := HOST.config_argument(OS.get_cmdline_user_args())
	if host_config != "":
		var server := HOST.new()
		server.name = "Host"
		server.setup(host_config)
		add_child(server)
		return
	if goes_straight_in(OS.has_feature("web"), OS.has_feature("dedicated_server"),
			DisplayServer.get_name(), OS.get_cmdline_user_args()) or not ResourceLoader.exists(MENU):
		if not OS.has_feature("web") and not OS.has_feature("dedicated_server") and DisplayServer.get_name() != "headless":
			_cover_launch()
		_enter_game.call_deferred()
		return
	_open_menu()
	_restore_window()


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
		"maps": maps_from(data),
		"play_options": options,
	}
	if data.has("settings"):
		context["settings_namespace"] = str(data["settings"])
	if data.has("settings_dir"):
		context["settings_directory"] = str(data["settings_dir"])
	var picture := str(data.get("background", BACKGROUND))
	if ResourceLoader.exists(picture):
		context["background"] = load(picture) as Texture2D
	return context


## The map picker's rows, "Default map" first; none when the game names no maps.
static func maps_from(data: Dictionary) -> Array:
	var listed: Array = (data.get("maps", []) as Array).duplicate()
	var path := str(data.get("maps_script", ""))
	if path != "" and ResourceLoader.exists(path):
		var script := load(path) as GDScript
		if script != null:
			listed.append_array(Array(script.call(&"start_menu_maps")))
	var rows: Array = []
	for entry: Variant in listed:
		if entry is Dictionary:
			rows.append(entry)
		elif str(entry) != "":
			rows.append({"id": str(entry), "name": str(entry)})
	if not rows.is_empty():
		rows.push_front({"id": "", "name": "Default map"})
	return rows


## Whether the row for [param map] is one only a solo game can fetch: a self-hosted server has no content client.
static func solo_only(rows: Array, map: String) -> bool:
	return map != "" and rows.any(func(row: Dictionary) -> bool: return str(row.get("id", "")) == map and bool(row.get("solo_only", false)))


func _open_menu() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	if not data is Dictionary:
		# Exported: the .json is an imported resource.
		var res: JSON = load(DATA) as JSON if ResourceLoader.exists(DATA) else null
		data = res.data if res != null else {}
	_data = data
	_build_auth()
	_show_menu()
	if _auth != null:
		_resume_sign_in()


## The saved window before any game has applied it: a player whose settings are older than the override file.
func _restore_window() -> void:
	var path := WINDOW_STORE.file_path()
	if path == "" or FileAccess.file_exists(path) or not _data.has("settings"):
		return
	var document := "%s/%s.local.json" % [str(_data.get("settings_dir", "user://settings")), str(_data["settings"])]
	if not FileAccess.file_exists(document):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(document))
	if not parsed is Dictionary or not (parsed as Dictionary).get("values") is Dictionary:
		return
	var values: Dictionary = (parsed as Dictionary)["values"]
	var mode := str(values.get("window_mode", "windowed"))
	var size := WINDOW_STORE.parse_size(str(values.get("window_size", "")))
	WINDOW_STORE.save(mode, size, false)
	if mode == "fullscreen":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
	elif mode == "borderless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	elif size != Vector2i.ZERO:
		var screen := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
		if screen.size.x > 0 and screen.size.y > 0:
			size = size.min(screen.size)
		DisplayServer.window_set_size(size)
		DisplayServer.window_set_position(screen.position + (screen.size - size) / 2)


func _show_menu() -> void:
	_menu = (load(MENU) as GDScript).new() as Control
	add_child(_menu)
	_menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu.connect(&"solo_requested", _on_solo)
	_menu.connect(&"join_requested", _on_join)
	_menu.connect(&"sign_in_requested", _on_sign_in)
	_menu.connect(&"exit_requested", func() -> void: get_tree().quit())
	var context := context_from(_data)
	if _auth != null:
		context["auth"] = _auth
	_menu.call(&"setup", context)


## The web shell's device-code sign-in: a code here, approved on the site in the player's browser.
func _build_auth() -> void:
	var client := CLASSES.find("GSAuthClient")
	var config_script := CLASSES.find("GSAuthConfig")
	if client == null or config_script == null:
		return
	_auth = client.new()
	_auth.name = "Auth"
	_auth.set(&"auto_sign_in", false)
	var config: Resource = config_script.new()
	config.set(&"client_name", str(_data.get("name", "GameSpice")))
	_auth.set(&"config", config)
	_auth.set(&"config_file", AUTH_CONFIG if FileAccess.file_exists(AUTH_CONFIG) else "")
	add_child(_auth)


func _resume_sign_in() -> void:
	var restored: Object = await _auth.call(&"restore_session")
	if restored.get(&"ok"):
		_trust_first_party()


## Which servers may be handed a join token; the site enforces the list again when minting.
func _trust_first_party() -> void:
	var result: Object = await _auth.call(&"get_app", "play/first-party")
	if not result.get(&"ok") or not result.get(&"value") is Dictionary:
		return
	var config_script := CLASSES.find("GSAuthConfig")
	var audiences := PackedStringArray()
	for entry: Variant in (result.get(&"value") as Dictionary).get("audiences", []):
		if config_script.call(&"is_audience", str(entry)):
			audiences.append(str(entry))
	(_auth.get(&"config") as Resource).set(&"first_party_audiences", audiences)


## The menu's Sign in; pressed again while a code is showing, it cancels.
func _on_sign_in() -> void:
	if _auth == null:
		_say("This build cannot sign in: GameSpice Auth is not in it.")
		return
	if _signing_in:
		_auth.call(&"cancel_sign_in")
		return
	_signing_in = true
	_say("Asking for a sign-in code…", "info")
	_auth.connect(&"device_code_ready", _on_device_code, CONNECT_ONE_SHOT)
	var result: Object = await _auth.call(&"start_device_login")
	_signing_in = false
	if _auth.is_connected(&"device_code_ready", _on_device_code):
		_auth.disconnect(&"device_code_ready", _on_device_code)
	if result.get(&"ok"):
		_say("")
		_trust_first_party()
		return
	var error := result.get(&"error") as Object
	_say("Sign-in did not finish: %s" % (str(error.get(&"message")) if error != null else "unknown error"))


func _on_device_code(user_code: String, uri: String, _expires_in: int) -> void:
	_say("Enter the code %s at %s (Sign in again cancels)." % [user_code, uri], "info")
	if uri.begins_with("https://") or uri.begins_with("http://"):
		OS.shell_open(uri)


func _on_join(target: Dictionary) -> void:
	_open_session().join(target)


func _on_solo(options: Dictionary) -> void:
	var extra: Dictionary = options.get("extra", {})
	if str(options.get("mode", "solo")) == "host":
		_host(options, extra)
		return
	_bots = int(extra.get("bot_quota", -1))
	if _bots >= 0 and not get_tree().node_added.is_connected(_apply_bots):
		get_tree().node_added.connect(_apply_bots)
	_ask_solo_map(str(options.get("map", "")))
	_cover_launch()
	# Two frames, so it is on screen before the scene change blocks on the game's load. Not
	# `frame_post_draw`, which a headless run never emits.
	await get_tree().process_frame
	await get_tree().process_frame
	_enter_game()


## On the root, so it outlives this scene.
func _cover_launch() -> void:
	var cover := COVER.new()
	cover.setup(self, str(context_from(_data)["game_name"]))
	get_tree().root.add_child.call_deferred(cover)


func _ask_solo_map(map: String) -> void:
	var registry := CLASSES.find("GSRegistry")
	if registry == null:
		return
	if _solo != null:
		registry.call(&"unregister_instance", &"gs_solo", _solo)
		_solo = null
	if map == "":
		return
	_solo = SoloRequest.new()
	_solo.start_map = map
	registry.call(&"register", &"gs_solo", _solo)


func _host(options: Dictionary, extra: Dictionary) -> void:
	if str(_data.get("server_scene", "")) == "" or str(_data.get("module", "")) == "":
		_say("Hosting is not set up for this game.")
		return
	if solo_only(context_from(_data)["maps"], str(options.get("map", ""))):
		_say("That map is downloaded for single player only. Pick another map to host.")
		return
	var settings := options.duplicate()
	var _had := settings.erase("extra")
	settings["server_scene"] = str(_data["server_scene"])
	settings["module"] = str(_data["module"])
	settings["max_players"] = int(_data.get("max_players", 0))
	settings["bots"] = int(extra.get("bot_quota", -1))
	settings["map_command"] = str(_data.get("map_command", ""))
	settings["app"] = str(_data.get("id", ""))
	if _auth != null:
		settings["site"] = str((_auth.get(&"config") as Resource).get(&"backbone_url"))
	_open_session().host(settings)


## Takes the menu down and puts a session up; the menu returns when it ends.
func _open_session() -> SESSION:
	if _session != null:
		return _session as SESSION
	var session := SESSION.new()
	session.name = "Session"
	session.theme = _menu.theme
	session.player_name = _player_name()
	session.ended.connect(_on_session_ended, CONNECT_DEFERRED)
	_menu.queue_free()
	_menu = null
	if _note != null:
		_note.queue_free()
		_note = null
	_session = session
	add_child(session)
	return session


func _on_session_ended(reason: String) -> void:
	if _session == null:
		return
	remove_child(_session)
	_session.queue_free()
	_session = null
	_show_menu()
	_say(reason)


func _player_name() -> String:
	if _auth != null and _auth.call(&"is_signed_in"):
		var identity := _auth.call(&"identity") as Object
		if identity != null and str(identity.get(&"display_name")) != "":
			return str(identity.get(&"display_name"))
	return "Player"


## The game reads `offline_bots` in `_ready`; this is set as the node enters, before that. Static:
## this scene is gone by the time the game's nodes arrive.
static func _apply_bots(node: Node) -> void:
	if _bots >= 0 and &"offline_bots" in node:
		node.set(&"offline_bots", _bots)


func _enter_game() -> void:
	# The base value: a feature override is what brought us here.
	if get_tree().change_scene_to_file(str(ProjectSettings.get_setting("application/run/main_scene"))) != OK:
		get_tree().call_group(&"gs_launch_cover", &"queue_free")


## Said at the bottom of the menu, and on the play page's own status line when it has one.
func _say(message: String, kind: String = "error") -> void:
	if _menu == null:
		return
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
			(load(STYLE) as GDScript).call(&"set_status", node.get(&"_status"), message, kind)
