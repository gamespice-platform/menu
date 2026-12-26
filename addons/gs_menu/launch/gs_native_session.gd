extends Node
## One visit to a server from a native build, the join half of the web shell: a `GSClientLink`
## named "Server" (RPCs route by node path), a game root beside it, and, when this player hosts,
## the child server's process. Freeing the session leaves the server and stops that process.

## The visit is over, with why ("" when the player left).
signal ended(reason: String)

const CLASSES := preload("gs_native_class.gd")
const HOST := preload("gs_native_host.gd")
const STYLE := "res://addons/gs_menu/start/gs_start_style.gd"
const HOST_WAIT_SEC := 90.0

## The menu's theme, for the status line and Leave.
var theme: Theme = null
var player_name: String = "Player"

var _link: Node = null
var _game: Node = null
var _status: Label = null
var _leave: Button = null
var _server: Dictionary = {}
## Beats off the main thread: a big map's load holds a frame longer than the child waits.
var _beat_thread: Thread = null
var _beat_stop := Semaphore.new()
var _over: bool = false
## The server's game is up: what ends after this is a disconnect, not a failed join.
var joined: bool = false


func _ready() -> void:
	get_tree().set_multiplayer(MultiplayerAPI.create_default_interface(), get_path())
	_game = Node.new()
	_game.name = "Game"
	add_child(_game)
	_build_overlay()


func _exit_tree() -> void:
	_stop_server()
	get_tree().set_multiplayer(null, get_path())
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _process(_delta: float) -> void:
	# Only while the cursor is free: in a game that captured it, its own menu frees it first.
	_leave.visible = Input.mouse_mode == Input.MOUSE_MODE_VISIBLE


## A server browser's or quick play's target: `host`, `port`, `transport`, `password`.
func join(target: Dictionary) -> void:
	var address := "%s:%d" % [str(target.get("host", "")), int(target.get("port", 0))]
	var transport := str(target.get("transport", ""))
	if transport == "ws" or transport == "wss":
		address = "%s://%s" % [transport, address]
	await _connect(address, str(target.get("password", "")), transport == "udp")


## A server the launcher named (`--connect`), with its `--udp` address and `--transport` choice.
func join_address(address: String, udp_address: String = "", transport: String = "") -> void:
	await _connect(address, "", false, udp_address, transport)


## A server of this player's own, joined once it answers. [param settings] as [method HOST.start].
func host(settings: Dictionary) -> void:
	_status.text = "Starting the server…"
	_server = HOST.start(settings)
	if _server.is_empty():
		_end("The server did not start.")
		return
	_beat_thread = Thread.new()
	var _started := _beat_thread.start(_keep_beating.bind(str(_server["beat"]), _beat_stop))
	var deadline := Time.get_ticks_msec() + int(HOST_WAIT_SEC * 1000.0)
	while not FileAccess.file_exists(_server["ready"]):
		if Time.get_ticks_msec() > deadline or not OS.is_process_running(_server["pid"]):
			_end("The server did not start. Its log is in %s." % OS.get_user_data_dir().path_join("logs"))
			return
		await get_tree().create_timer(0.25).timeout
		if _over:
			return
	var answer := FileAccess.get_file_as_string(_server["ready"])
	if answer != "ok":
		_end(answer)
		return
	var web: bool = settings.get("web_clients", false)
	var bind := str(settings.get("bind_ip", ""))
	if bind == "" or bind == "*" or bind == "0.0.0.0" or bind == "::":
		bind = "127.0.0.1"
	var port := int(settings.get("port", 6070))
	await _connect("%s:%d" % [bind, port], str(settings.get("password", "")), true)
	var notes := PackedStringArray()
	if web:
		notes.append("Browsers join on port %d (ws, no TLS)." % int(settings.get("web_port", 6065)))
	if settings.get("register_tmc", false):
		notes.append("It appears in TMC's server browser once the site has reached it (forward the game port, UDP)." \
				if HOST.can_list() else "This build cannot list the server in TMC's browser.")
	if not _over:
		_status.text = " ".join(notes)


func _connect(address: String, password: String, udp: bool,
		udp_address: String = "", transport: String = "") -> void:
	var link_script := CLASSES.find("GSClientLink")
	var ref_script := CLASSES.find("GSNodeRef")
	if link_script == null or ref_script == null:
		_end("This build cannot join servers: GameSpice Server is not in it.")
		return
	# A public server runs its game as a pack, which needs a content client to fetch and mount.
	var content := CLASSES.find("GSGameStandaloneContent")
	if content != null:
		content.call(&"install", self)

	_status.text = "Connecting to %s…" % address
	_link = link_script.new()
	_link.name = "Server"
	_link.set(&"player_name", player_name)
	if udp:
		_link.set(&"transport_preference", "udp")
	if udp_address != "":
		_link.set(&"udp_address", udp_address)
	if transport in ["auto", "udp", "ws"]:
		_link.set(&"transport_preference", transport)
	_link.set(&"game_root_ref", ref_script.call(&"of_path", _game.get_path()))
	add_child(_link)
	# While it is still in the tree: by the session's `_exit_tree` it has no multiplayer to close.
	_link.tree_exiting.connect(_disconnect)
	_link.connect(&"phase_changed", _on_link_phase)
	_link.connect(&"download_progress",
			func(fraction: float, text: String) -> void: _status.text = "%s %d%%" % [text, int(fraction * 100.0)])
	_link.connect(&"spawned", _on_spawned)
	_link.connect(&"disconnected", func(reason: String) -> void: _end.call_deferred("Disconnected: %s" % reason))

	var result: Object = await _link.call(&"connect_to_server", address, password)
	if not _over and not result.get(&"ok"):
		var error := result.get(&"error") as Object
		_end("Could not connect: %s" % (str(error.get(&"message")) if error != null else "unknown error"))


func _on_link_phase(phase: int, text: String) -> void:
	_status.text = text
	# A failed download or scene leaves the socket up and says nothing more. Deferred: a refusal
	# disconnects right after it fails, and a transport still connecting has not failed yet.
	if str(_link.call(&"phase_name", phase)) == "FAILED":
		_end_if_failed.call_deferred()


func _end_if_failed() -> void:
	if not joined and _link.call(&"is_connected_to_server") \
			and str(_link.call(&"phase_name", _link.get(&"phase"))) == "FAILED":
		_end("Could not join: %s" % str((_link.get(&"last_error") as Object).get(&"message")))


func _disconnect() -> void:
	if _link.has_method(&"disconnect_from_server"):
		_link.call(&"disconnect_from_server", "left")


func _on_spawned() -> void:
	_status.text = ""
	if _game.get_child_count() > 0:
		joined = true
		return  # The link built the server's pack.
	if str(_link.get(&"server_content_id")) != "":
		_end.call_deferred("The server's game could not be loaded.")
		return
	# No pack: the server runs this build's own game.
	var scene := load(str(ProjectSettings.get_setting("application/run/main_scene"))) as PackedScene
	var game: Node = scene.instantiate() if scene != null else null
	if game == null or not &"link" in game:
		if game != null:
			game.free()
		_end.call_deferred("This game cannot join that server.")
		return
	game.set(&"link", _link)
	_game.add_child(game)
	joined = true


func _end(reason: String) -> void:
	if _over:
		return
	_over = true
	ended.emit(reason)


static func _keep_beating(path: String, stop: Semaphore) -> void:
	while not stop.try_wait():
		HOST.touch(path)
		for _i in 10:
			if stop.try_wait():
				return
			OS.delay_msec(200)


func _stop_server() -> void:
	if _beat_thread != null:
		_beat_stop.post()
		_beat_thread.wait_to_finish()
		_beat_thread = null
	if not _server.is_empty() and OS.is_process_running(_server["pid"]):
		var _killed := OS.kill(_server["pid"])
	_server = {}


func _build_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	var box := VBoxContainer.new()
	box.theme = theme
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_leave = (load(STYLE) as GDScript).call(&"button", "Leave server") if ResourceLoader.exists(STYLE) else Button.new()
	_leave.text = "Leave server"
	_leave.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_leave.focus_mode = Control.FOCUS_NONE
	_leave.pressed.connect(_end.bind(""))
	box.add_child(_leave)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_status)
