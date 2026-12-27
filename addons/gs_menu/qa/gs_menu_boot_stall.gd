extends Node
## Boots a game's native start menu and fails when any frame holds the main thread too long. Run inside a game project:
##   res://addons/gs_menu/qa/gs_menu_boot_stall.tscn [-- --limit=250 --boot-limit=8000 --seconds=40 --seed]
## A native build boots through `gs_native_start.tscn`; this does the same and times every frame until the menu's content
## work is over. The first frame builds the menu behind the
## splash and is held to `--boot-limit`; every frame after it is held to `--limit`. `--seed` downloads every map pack first and quits: the next run then measures a player who holds them.
## `--trace` prints every log line with its time.
## `--shot=res://x.png` saves the screen each second the background bar is up (needs a renderer). Exits 1 on a stall, 2 when the menu never came up. Tool only.

const MENU := "res://addons/gs_menu/launch/gs_native_start.tscn"
const HITCH := "res://addons/gs_core/profile/gs_hitch_log.gd"
const CONTENT_NODE := "GSStartContent"
## The longest a whole run may take, so a broken build never hangs a suite.
const DEADLINE_SEC := 900.0
const BOOT_MARK := "load the start menu"

var _limit := 250.0
var _boot_limit := 8000.0
var _seconds := 40.0
var _began := 0
var _log: RefCounted = null
var _menu: Node = null
var _shot := ""
var _shot_at := 0
## The background bar, noted as it enters the tree.
var _bar: CanvasLayer = null


func _ready() -> void:
	get_tree().node_added.connect(_note_bar)
	var seed_only := false
	var trace := false
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--limit="):
			_limit = arg.get_slice("=", 1).to_float()
		elif arg.begins_with("--boot-limit="):
			_boot_limit = arg.get_slice("=", 1).to_float()
		elif arg.begins_with("--seconds="):
			_seconds = arg.get_slice("=", 1).to_float()
		elif arg == "--seed":
			seed_only = true
		elif arg.begins_with("--shot="):
			_shot = arg.trim_prefix("--shot=")
		elif arg == "--trace":
			trace = true
	get_tree().create_timer(DEADLINE_SEC).timeout.connect(_quit.bind(2, "deadline"))
	var hitch_script := load(HITCH) as GDScript
	if hitch_script == null or not ResourceLoader.exists(MENU):
		_quit(2, "the menu or the hitch log is missing")
		return
	await get_tree().process_frame
	_began = Time.get_ticks_msec()
	if trace:
		GSLog.signals().record.connect(_trace)
	_log = hitch_script.new()
	_log.set(&"threshold_ms", _limit)
	_log.call(&"start", get_tree())
	await get_tree().process_frame
	_log.call(&"mark", BOOT_MARK)
	var packed := load(MENU) as PackedScene
	_menu = packed.instantiate()
	# Headless, or with our own arguments, it would go straight into the game.
	_menu.set(&"force_menu", true)
	get_tree().root.add_child(_menu)
	if seed_only:
		await _seed()
		return
	var until := Time.get_ticks_msec() + int(_seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		await get_tree().process_frame
	_finish()


func _process(_delta: float) -> void:
	if _shot == "" or Time.get_ticks_msec() < _shot_at:
		return
	if not is_instance_valid(_bar) or not _bar.visible:
		return
	_shot_at = Time.get_ticks_msec() + 1000
	get_viewport().get_texture().get_image().save_png(_shot)
	print("SHOT saved")


func _note_bar(node: Node) -> void:
	var script := node.get_script() as Script
	if node is CanvasLayer and script != null and script.resource_path.ends_with("gs_busy_indicator.gd"):
		_bar = node as CanvasLayer


func _content() -> Node:
	return get_tree().root.get_node_or_null(CONTENT_NODE)


func _seed() -> void:
	var content: Node = null
	while content == null or bool(content.call(&"is_listing")):
		await get_tree().create_timer(0.5).timeout
		content = _content()
	var packs: Node = content.get(&"packs")
	if packs == null:
		_quit(2, "this game publishes no map packs")
		return
	var added: int = await packs.call(&"download_all")
	print("SEED maps packs added=%d" % added)
	_quit(0, "seeded")


func _finish() -> void:
	# The last frame's split is recorded by the next one.
	await get_tree().process_frame
	_log.call(&"stop")
	for line: String in _log.call(&"report", 25):
		print(line)
	if not is_instance_valid(_menu) or _menu.get(&"_menu") == null:
		_quit(2, "the menu never came up")
		return
	var boot := 0.0
	var worst := 0.0
	var hitches: Array = _log.get(&"hitches")
	for hitch: Dictionary in hitches:
		if (hitch.get("marks", []) as Array).has(BOOT_MARK):
			boot = hitch.get("ms", 0.0)
		else:
			worst = maxf(worst, hitch.get("ms", 0.0))
	_quit(1 if worst >= _limit or boot >= _boot_limit else 0,
		"boot frame %.0f ms (limit %.0f), worst frame after it %.0f ms (limit %.0f, 0 = none over)" % [boot, _boot_limit, worst, _limit])


func _trace(rec: Dictionary) -> void:
	print("AT %6d ms %s: %s" % [Time.get_ticks_msec() - _began, rec.get("channel", ""), String(rec.get("message", "")).left(80)])


func _quit(code: int, why: String) -> void:
	print("BOOT-STALL %s %s" % ["ok" if code == 0 else "not ok", why])
	get_tree().quit(code)
