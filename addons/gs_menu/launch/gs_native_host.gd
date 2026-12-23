extends Node
## The self-hosted server of a native build: the same executable, run `--headless` as a child.
##
## A process of its own, so the host's game is an ordinary client and the server ticks without a
## window. [method start] is the parent's half; the node is the child's. The parent's settings come
## in a file (they hold the password, and every user can read argv), which the child deletes.
## The child answers in `ready` ("ok" or why not) and quits once `beat` stops being written.

const CLASSES := preload("gs_native_class.gd")

const ARG := "--gs_host"
const BEAT_STALE_SEC := 30
const DATA_DIR := "user://native_host"

var _config_path: String = ""
var _beat: String = ""
var _ready_path: String = ""
var _since_check: float = 0.0


## The config file a child was started with, or "" in any other process.
static func config_argument(args: PackedStringArray) -> String:
	var at := args.find(ARG)
	return args[at + 1] if at >= 0 and at + 1 < args.size() else ""


## Starts the child for [param settings]. Returns `{pid, ready, beat}`, or `{}` when it did not start.
static func start(settings: Dictionary) -> Dictionary:
	var _made := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DATA_DIR))
	var base := DATA_DIR.path_join("host_%d" % OS.get_process_id())
	var path := base + ".json"
	var files := {"ready": base + ".ready", "beat": base + ".beat"}
	for old: String in [path, files["ready"]]:
		if FileAccess.file_exists(old):
			var _removed := DirAccess.remove_absolute(ProjectSettings.globalize_path(old))
	touch(files["beat"])
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return {}
	var sent := settings.duplicate()
	sent.merge(files)
	# Closed to others while it is still empty.
	if not OS.has_feature("windows"):
		var _mode := FileAccess.set_unix_permissions(path, FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER)
	var _stored := file.store_string(JSON.stringify(sent))
	file.close()
	var args := PackedStringArray(["--headless"])
	# A project run needs its path; an exported executable refuses the flag.
	if OS.has_feature("editor"):
		args.append_array(["--path", ProjectSettings.globalize_path("res://")])
	args.append_array(["--", ARG, ProjectSettings.globalize_path(path)])
	var pid := OS.create_process(OS.get_executable_path(), args)
	if pid <= 0:
		var _removed := DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		return {}
	files["pid"] = pid
	return files


## The parent's sign of life.
static func touch(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		var _stored := file.store_string(str(Time.get_ticks_msec()))
		file.close()


func setup(config_path: String) -> void:
	_config_path = config_path


func _ready() -> void:
	get_tree().set_multiplayer(MultiplayerAPI.create_default_interface(), get_path())
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_config_path))
	var _removed := DirAccess.remove_absolute(_config_path)
	if not parsed is Dictionary:
		_die("The server got no settings.")
		return
	var settings: Dictionary = parsed
	_beat = str(settings.get("beat", ""))
	_ready_path = str(settings.get("ready", ""))
	_boot(settings)


func _process(delta: float) -> void:
	_since_check += delta
	if _since_check < 2.0 or _beat == "":
		return
	_since_check = 0.0
	if Time.get_unix_time_from_system() - FileAccess.get_modified_time(_beat) > BEAT_STALE_SEC:
		get_tree().quit()


func _boot(settings: Dictionary) -> void:
	var server_script := CLASSES.find("GSServer")
	var config_script := CLASSES.find("GSServerConfig")
	if server_script == null or config_script == null:
		_die("This build has no GameSpice Server.")
		return
	var port := int(settings.get("port", 6070))
	var web: bool = settings.get("web_clients", false)
	var config: Resource = config_script.new()
	if str(settings.get("server_name", "")) != "":
		config.set(&"hostname", str(settings["server_name"]))
	# Dual listens WebSocket on `port` and ENet on `enet_port`.
	config.set(&"transport_mode", "dual" if web else "enet")
	config.set(&"port", int(settings.get("web_port", 6065)) if web else port)
	config.set(&"enet_port", port)
	config.set(&"bind_address", str(settings.get("bind_ip", "*")))
	config.set(&"tickrate", int(ProjectSettings.get_setting("physics/common/physics_ticks_per_second", 60)))
	if int(settings.get("max_players", 0)) > 0:
		config.set(&"max_players", int(settings["max_players"]))
	config.set(&"password", str(settings.get("password", "")))
	config.set(&"rcon_password", "")
	config.set(&"admins_path", DATA_DIR.path_join("admins.cfg"))
	config.set(&"bans_path", DATA_DIR.path_join("bans.cfg"))
	config.set(&"audit_log_path", DATA_DIR.path_join("audit.log"))
	config.set(&"hibernate_when_empty", false)
	config.set(&"startup_config", "")
	config.set(&"autoexec_config", "")
	config.set(&"stdin_console_enabled", false)

	var server: Node = server_script.new()
	server.name = "Server"
	server.set(&"config", config)
	server.set(&"config_file", "")
	server.set(&"auto_boot", false)
	add_child(server)
	var booted: Object = await server.call(&"boot")
	if not booted.get(&"ok"):
		_die("The server did not start: %s" % _why(booted))
		return

	var scene := load(str(settings.get("server_scene", ""))) as PackedScene
	if scene == null:
		_die("This build has no server scene.")
		return
	add_child(scene.instantiate())
	var loaded: Object = await (server.get(&"modules") as Object).call(&"load_module", str(settings.get("module", "")))
	if not loaded.get(&"ok"):
		_die("The game did not load: %s" % _why(loaded))
		return
	if int(settings.get("bots", -1)) >= 0:
		var console := server.get(&"console") as Object
		var cvar := console.call(&"find_cvar", "bot_quota") as Object
		if cvar != null:
			cvar.call(&"force_set", str(int(settings["bots"])))
	_answer("ok")


func _why(result: Object) -> String:
	var error := result.get(&"error") as Object
	return str(error.get(&"message")) if error != null else "unknown error"


func _answer(text: String) -> void:
	# Renamed into place, so the parent never reads half of it.
	var file := FileAccess.open(_ready_path + ".tmp", FileAccess.WRITE)
	if file == null:
		return
	var _stored := file.store_string(text)
	file.close()
	var _moved := DirAccess.rename_absolute(ProjectSettings.globalize_path(_ready_path + ".tmp"),
			ProjectSettings.globalize_path(_ready_path))


func _die(why: String) -> void:
	push_error(why)
	if _ready_path != "":
		_answer(why)
	get_tree().quit(1)
