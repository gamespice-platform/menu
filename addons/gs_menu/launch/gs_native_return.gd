extends RefCounted
## The way from a game back to the native start menu. `gs_native_start.gd` sets [member scene] when its
## menu starts a solo game; empty anywhere else, where Leave does what it did. A game with its own
## Leave loads this script by path and asks [method available].

## The start menu's scene, or "".
static var scene: String = ""
## Takes down what the launch put up, before the scene changes.
static var _cleanup: Callable = Callable()


static func arm(start_scene: String, cleanup: Callable = Callable()) -> void:
	scene = start_scene
	_cleanup = cleanup


static func disarm() -> void:
	scene = ""
	_cleanup = Callable()


static func available() -> bool:
	return scene != ""


## Ends the running game and opens the start menu.
static func back(tree: SceneTree) -> void:
	if not available():
		return
	var path := scene
	var cleanup := _cleanup
	disarm()
	if cleanup.is_valid():
		cleanup.call()
	tree.paused = false
	Engine.time_scale = 1.0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	tree.call_group(&"gs_launch_cover", &"queue_free")
	# Deferred: the caller is a button of the scene being freed.
	tree.change_scene_to_file.call_deferred(path)
