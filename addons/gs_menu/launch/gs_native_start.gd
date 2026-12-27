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
## Hosting needs `server_scene` and `module` (as in `game.yml`); `max_players` is the page's first value (0: no limit).
## The map picker is `maps` (ids or `{id, name, detail, group, modes, image}`), `maps_script`, a script with a static
## `start_menu_maps()` returning the same, and every map the game's packs and collections publish; a row with
## `solo_only` is refused for hosting. `modes` are the game modes (`{id, name, detail}`, the default first;
## `set`, `only`, `needs_map` and `quick_play` as docs/start-menu.md says; a map with that `map_kind` hosts it alone) and
## `options` the match options, keyed by cvar name (docs/start-menu.md). The choice reaches the match as
## [code]gs_native_choice.gd[/code] says; the map also as `GSRegistry` `gs_solo` `start_map`, and for a hosted match
## as `--map <id>` and, when given, the console's `map_command <id>`.
## `id` is also the app the server is listed under on TMC.
## The picture behind the menu is [constant BACKGROUND], or the path in `background`; without one the menu is plain.
##
## The editor keeps `run/main_scene` (only exports have the `template` feature). A web, headless or
## dedicated build, and any launch with user args (`-- --bots 4`, `-- --solo`), goes straight in.
##
## `-- --connect <address>` (the desktop app's Join) joins that server with no menu shown; `--udp
## <host:port>`, `--transport auto|udp|ws` and `--auth-code` go with it. A join that fails, or a
## Leave, opens the menu and says why.

const JOIN_FAILED := preload("../start/gs_join_failed.gd")
const DATA := "res://game/start.json"
const BACKGROUND := "res://game/start_background.jpg"
const MENU := "res://addons/gs_menu/start/gs_start_menu.gd"
const SESSION := preload("gs_native_session.gd")
const HOST := preload("gs_native_host.gd")
const CLASSES := preload("gs_native_class.gd")
const COVER := preload("gs_native_cover.gd")
const WINDOW_STORE := preload("../runtime/gs_menu_window_store.gd")
const CHOICE := preload("gs_native_choice.gd")
const RETURN := preload("gs_native_return.gd")
const STORED := preload("gs_native_stored.gd")
const MEMORY := preload("../start/gs_start_memory.gd")
const AUTH_CONFIG := "res://client/auth.json"
const STALL_LOG := preload("gs_native_stall_log.gd")

## The solo bot count the game is started with; negative leaves the game's own.
static var _bots: int = -1
## The solo map choice; the registry holds it for the game to read.
static var _solo: SoloRequest = null

## The last join asked for, for the panel a failed one puts up.
var _retry := Callable()
var _retry_address := ""
var _menu: Control = null
var _note: Label = null
var _data: Dictionary = {}
var _auth: Node = null
var _session: Node = null
var _signing_in: bool = false
## gs-game's pack and collection maps; null where nothing can be downloaded.
var _content: Node = null
var _starting: bool = false
## The game's own map rows. A `maps_script` can take seconds to compile and run, so it is read on [member _lister].
var _own: Array = []
var _lister: Thread = null
var _maps_listed := false


## What the web shell's solo service answers, as far as a native build needs it.
class SoloRequest extends RefCounted:
	var start_map: String = ""


## Set before this enters the tree to open the menu whatever the display and arguments (the boot-stall check).
var force_menu := false


func _ready() -> void:
	if force_menu:
		_open_menu(false)
		return
	var host_config := HOST.config_argument(OS.get_cmdline_user_args())
	if host_config != "":
		var server := HOST.new()
		server.name = "Host"
		server.setup(host_config)
		add_child(server)
		return
	var direct := connect_argument(OS.get_cmdline_user_args())
	if direct != "" and not OS.has_feature("web") and not OS.has_feature("dedicated_server") \
			and DisplayServer.get_name() != "headless" and ResourceLoader.exists(MENU):
		_open_menu(false)
		_restore_window()
		_join_direct.call_deferred(direct)
		return
	if goes_straight_in(OS.has_feature("web"), OS.has_feature("dedicated_server"),
			DisplayServer.get_name(), OS.get_cmdline_user_args()) or not ResourceLoader.exists(MENU):
		if not OS.has_feature("web") and not OS.has_feature("dedicated_server") and DisplayServer.get_name() != "headless":
			_cover_launch()
		_enter_game.call_deferred()
		return
	_open_menu()
	_restore_window()


## The address after `--connect`, or "".
static func connect_argument(user_args: PackedStringArray) -> String:
	return _argument(user_args, "--connect")


static func _argument(user_args: PackedStringArray, flag: String) -> String:
	var index := user_args.find(flag)
	if index < 0 or index + 1 >= user_args.size() or user_args[index + 1].begins_with("--"):
		return ""
	return user_args[index + 1].strip_edges()


static func goes_straight_in(web: bool, dedicated: bool, display: String, user_args: PackedStringArray) -> bool:
	return web or dedicated or display == "headless" or not user_args.is_empty()


## The `setup` context for the menu, from a game's [constant DATA].
static func context_from(data: Dictionary, with_maps: bool = true) -> Dictionary:
	var context := {
		"game_id": str(data.get("id", "")),
		"game_name": str(data.get("name", ProjectSettings.get_setting("application/config/name", "GameSpice"))),
		"is_web": false,
		"maps": maps_from(data) if with_maps else [],
		"modes": data.get("modes", []) if CHOICE.supported() else [],
		"play_options": CHOICE.options_from(data),
	}
	if data.has("max_players"):
		context["max_players"] = int(data["max_players"])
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
	return CHOICE.merge_rows(rows, [])


## Whether the row for [param map] is one a self-hosted server cannot run: marked so, or the game downloads it itself
## and this build has no content client to give the server.
static func solo_only(rows: Array, map: String) -> bool:
	var fetches := ResourceLoader.exists(CHOICE.CONTENT)
	return map != "" and rows.any(func(row: Dictionary) -> bool:
		return str(row.get("id", "")) == map and (bool(row.get("solo_only", false))
			or (str(row.get("delivery", "")) == "game" and not fetches)))


## [param resume] false when the caller restores the sign-in itself.
func _open_menu(resume: bool = true) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	if not data is Dictionary:
		# Exported: the .json is an imported resource.
		var res: JSON = load(DATA) as JSON if ResourceLoader.exists(DATA) else null
		data = res.data if res != null else {}
	_data = data
	add_child(STALL_LOG.new())
	_build_auth()
	_show_menu()
	_build_busy_bar()
	_list_maps()
	if _auth != null and resume:
		_resume_sign_in()


## The menu stays built but hidden while the server is joined: it is where a failed join lands.
func _join_direct(address: String) -> void:
	_menu.visible = false
	_say("Connecting to %s…" % address, "info")
	var args := OS.get_cmdline_user_args()
	if _auth != null:
		var code := _argument(args, "--auth-code")
		# A closed character set, so a stray value never reaches the backbone.
		if code.begins_with("tmc_gh_") and code.replace("-", "_").is_valid_ascii_identifier():
			var redeemed: Object = await _auth.call(&"redeem_handoff", code)
			if redeemed.get(&"ok"):
				await _trust_first_party()
		else:
			await _resume_sign_in()
	_retry_address = address
	_retry = func() -> void:
		_open_session().join_address(address, _argument(args, "--udp"), _argument(args, "--transport"))
	_retry.call()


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


## Reads the game's maps without holding a frame, then adds the downloadable ones. The content client waits for the
## thread: its scripts loading on the main thread meanwhile would block on the ones the thread is compiling.
func _list_maps() -> void:
	if str(_data.get("maps_script", "")) == "":
		_own = maps_from(_data)
		_maps_listed = true
		_update_maps()
		# The tree's root takes no children while this scene is entering.
		_install_content.call_deferred()
		return
	# The menu is on screen and its play page built before the thread starts.
	for i in 3:
		await get_tree().process_frame
	var began := Time.get_ticks_msec()
	_lister = Thread.new()
	_lister.start(maps_from.bind(_data))
	while _lister != null and _lister.is_alive():
		await get_tree().process_frame
	_finish_listing()
	print("start menu: %d maps listed in %d ms" % [_own.size(), Time.get_ticks_msec() - began])
	_update_maps()
	_install_content()
	if _session != null and _content != null:
		_content.call(&"set_solo", false)


## Starting a match reads the map's row, and loading the game must not race the thread's compile.
func _await_own_maps() -> void:
	while _lister != null:
		await get_tree().process_frame
	if not _maps_listed:
		_own = maps_from(_data)
		_maps_listed = true


func _finish_listing() -> void:
	if _lister == null:
		return
	_own = _lister.wait_to_finish()
	_lister = null
	_maps_listed = true


func _exit_tree() -> void:
	_finish_listing()


## Downloads and mounts running behind the menu show at the bottom right, with their progress (gs-core's indicator).
func _build_busy_bar() -> void:
	var kind := CLASSES.find("GSBusyIndicator")
	if kind == null:
		return
	var bar: Node = kind.new()
	bar.set(&"warning_text", "You can keep using the menu.")
	add_child(bar)
	bar.call(&"watch_service", &"gs_cloud_client")


func _install_content() -> void:
	if not ResourceLoader.exists(CHOICE.CONTENT):
		return
	_content = (load(CHOICE.CONTENT) as GDScript).call(&"install", get_tree())
	if _content == null:
		return
	_content.connect(&"maps_changed", _update_maps)
	_content.connect(&"progress", _on_progress)
	_update_maps()


## The maps the menu lists now: the game's own, then the published ones.
func _rows() -> Array:
	return CHOICE.merge_rows(_own, _content.call(&"rows") if _content != null else [])


func _update_maps() -> void:
	if _menu == null:
		return
	var patch := {"maps": _rows(), "maps_loading": not _maps_listed}
	if _content != null:
		patch["map_picture"] = Callable(_content, &"picture")
		patch["maps_note"] = str(_content.call(&"note")) if _content.has_method(&"note") else ""
	_menu.call(&"update_context", patch)


func _on_progress(fraction: float, text: String) -> void:
	if _starting:
		_tell_page(&"show_progress", [fraction, text])


## Calls the open play page's [param method], when it has it.
func _tell_page(method: StringName, args: Array) -> void:
	if _menu == null:
		return
	for node: Node in _menu.find_children("*", "", true, false):
		if node.has_method(&"options") and node.has_method(method):
			node.callv(method, args)


func _show_menu() -> void:
	RETURN.disarm()
	CHOICE.clear()
	_menu = (load(MENU) as GDScript).new() as Control
	add_child(_menu)
	_menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu.connect(&"solo_requested", _on_solo)
	_menu.connect(&"join_requested", _on_join)
	_menu.connect(&"sign_in_requested", _on_sign_in)
	_menu.connect(&"exit_requested", func() -> void: get_tree().quit())
	var context := context_from(_data, false)
	context["maps_loading"] = not _maps_listed
	if _auth != null:
		context["auth"] = _auth
	_menu.call(&"setup", context)
	_update_maps()
	_prepare_pages()


## The play page is built once the menu has drawn: on the click it stalled the opening.
func _prepare_pages() -> void:
	for i in 2:
		await get_tree().process_frame
	if is_instance_valid(_menu):
		_menu.call(&"prepare_page", "play")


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
	CHOICE.clear()
	_retry_address = "%s:%d" % [str(target.get("host", "")), int(target.get("port", 0))]
	_retry = func() -> void: _open_session().join(target)
	_retry.call()


func _on_solo(options: Dictionary) -> void:
	if _starting:
		return
	if not _maps_listed:
		_starting = true
		await _await_own_maps()
		_starting = false
	# Console values first, so what was moved on the menu wins.
	var stored := MEMORY.section(str(_data.get("id", "")), MEMORY.CVARS)
	var extra := stored.duplicate()
	extra.merge(options.get("extra", {}), true)
	options = options.merged({"extra": extra}, true)
	var hosting := str(options.get("mode", "solo")) == "host"
	var map := str(options.get("map", ""))
	if hosting and not _can_host(map):
		return
	if not await _prepare(map):
		return
	if hosting and not await _fetch_start_map(map):
		return
	CHOICE.publish(CHOICE.of(options))
	if hosting:
		_host(options, extra)
		# The child has its copy; a later join in this process must not read it.
		CHOICE.clear.call_deferred()
		return
	_bots = int(extra.get(CHOICE.BOTS, -1))
	if _bots >= 0 and not get_tree().node_added.is_connected(_apply_bots):
		get_tree().node_added.connect(_apply_bots)
	# A game with map packs has its solo host already, and it was told in `_prepare`.
	if _content == null or _content.get(&"packs") == null:
		_ask_solo_map(map)
	RETURN.arm(scene_file_path, _forget_solo)
	if not stored.is_empty():
		var replay := STORED.new()
		replay.setup(stored)
		get_tree().root.add_child.call_deferred(replay)
	_cover_launch()
	# Two frames, so it is on screen before the scene change blocks on the game's load. Not
	# `frame_post_draw`, which a headless run never emits.
	await get_tree().process_frame
	await get_tree().process_frame
	_enter_game()


## Downloads [param map] when a pack holds it and it is not here yet. False when it could not be had, with the reason shown.
func _prepare(map: String) -> bool:
	if _content == null:
		return true
	_starting = true
	var got: Object = await _content.call(&"prepare", map)
	_starting = false
	if not is_inside_tree():
		return false
	if got.get(&"ok"):
		return true
	var error := got.get(&"error") as Object
	_say("That map could not be downloaded: %s" % (str(error.get(&"message")) if error != null else "unknown error"))
	return false


## A map the game downloads itself is fetched before the server starts, by the `maps_script`'s static
## `fetch_start_map(id, host, progress) -> String` (the reason it failed, or ""). Without it the server
## would open on its default map while this one downloads, and stay there if the download failed.
func _fetch_start_map(map: String) -> bool:
	var path := str(_data.get("maps_script", ""))
	var delivered := _rows().any(func(row: Dictionary) -> bool:
		return str(row["id"]) == map and str(row.get("delivery", "")) == "game")
	if not delivered or not ResourceLoader.exists(path):
		return true
	var script := load(path) as GDScript
	if not script.get_script_method_list().any(func(method: Dictionary) -> bool: return method["name"] == "fetch_start_map"):
		return true
	_starting = true
	_say("Downloading the map...", "info")
	var why := str(await script.call(&"fetch_start_map", map, self, _on_progress))
	_starting = false
	if not is_inside_tree() or _session != null:
		return false
	_say("" if why == "" else "That map could not be downloaded: %s" % why)
	return why == ""


## What a solo launch leaves on statics and the tree. Static: this scene is gone by then.
static func _forget_solo() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree.node_added.is_connected(_apply_bots):
		tree.node_added.disconnect(_apply_bots)
	_bots = -1
	var registry := CLASSES.find("GSRegistry")
	if registry != null and _solo != null:
		registry.call(&"unregister_instance", &"gs_solo", _solo)
	_solo = null


## On the root, so it outlives this scene.
func _cover_launch() -> void:
	var cover := COVER.new()
	cover.setup(self, str(context_from(_data, false)["game_name"]))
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


func _can_host(map: String) -> bool:
	if str(_data.get("server_scene", "")) == "" or str(_data.get("module", "")) == "":
		_say("Hosting is not set up for this game.")
		return false
	if solo_only(_rows(), map):
		_say("That map is downloaded for single player only. Pick another map to host.")
		return false
	return true


func _host(options: Dictionary, extra: Dictionary) -> void:
	var settings := options.duplicate()
	var _had := settings.erase("extra")
	settings["server_scene"] = str(_data["server_scene"])
	settings["module"] = str(_data["module"])
	settings["values"] = extra
	var map := str(settings.get("map", ""))
	settings["pack_map"] = _rows().any(func(row: Dictionary) -> bool:
		return str(row["id"]) == map and str(row.get("delivery", "")) == "pack")
	settings["map_command"] = str(_data.get("map_command", ""))
	settings["app"] = str(_data.get("id", ""))
	if _auth != null:
		settings["site"] = str((_auth.get(&"config") as Resource).get(&"backbone_url"))
	_retry = Callable()
	_open_session().host(settings)


## Takes the menu down and puts a session up; the menu returns when it ends.
func _open_session() -> SESSION:
	if _session != null:
		return _session as SESSION
	if _content != null:
		_content.call(&"set_solo", false)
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
	var failed: bool = reason != "" and not _session.get(&"joined") and _retry.is_valid()
	remove_child(_session)
	_session.queue_free()
	_session = null
	if _content != null:
		_content.call(&"set_solo", true)
	_show_menu()
	_say(reason)
	if failed:
		JOIN_FAILED.open(self, _retry_address, reason, _retry)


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
	_tell_page(&"on_status", [message, kind])
