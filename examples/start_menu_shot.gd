extends Control
## Opens the start menu in a real window the way a native build or the shell does, prints where the
## first frames put it, saves every page, and quits. No resize is sent: what the first layout got wrong stays wrong.
## Scripts load by path at run time, so one that does not parse ends the run. Run by tools/start_menu_shot.sh.

const START := "res://addons/gs_menu/start/gs_start_menu.gd"
const PAGES: PackedStringArray = ["home", "quickplay", "play", "browser", "workshop", "store", "settings", "credits"]
const LIMIT := 100.0
## A background to try, if there is one: any game's start_background.jpg.
const ART := "res://build/start_bg.jpg"


## Stands in for GSAuthClient: signed in, with nothing behind it.
class Account extends RefCounted:
	var display_name := "Christian"
	var username := "christian"
	var avatar_url := ""
	var is_guest := false

	func is_signed_in() -> bool:
		return true

	func identity() -> Object:
		return self


var _args: Dictionary[String, String] = {}
var _bad := 0


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var pair := arg.trim_prefix("--").split("=", true, 1)
		_args[pair[0]] = pair[1] if pair.size() > 1 else "1"
	get_tree().create_timer(LIMIT).timeout.connect(func() -> void:
		print("ERROR: the start menu shots did not finish")
		get_tree().quit(1))
	_run()


func _run() -> void:
	var script := load(START) as GDScript
	if script == null or not script.can_instantiate():
		print("ERROR: the start menu does not load")
		get_tree().quit(1)
		return
	var shell := _args.has("shell")
	var parent: Node = self
	if shell:
		var root := get_tree().root
		root.content_scale_size = Vector2i(1280, 720)
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
		parent = CanvasLayer.new()
		add_child(parent)
	var menu: Control = script.new()
	parent.add_child(menu)
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	var context := {
		"game_id": str(_args.get("game", "fatal-contact")), "game_name": str(_args.get("name", "Fatal Contact")), "is_web": false,
		"maps": [{"id": "", "name": "Default map"}, {"id": "one", "name": "Harbor"}],
		"play_options": [{"key": "bots", "label": "Bots", "type": "int", "default": 9}],
	}
	if FileAccess.file_exists(ART):
		context["background"] = ImageTexture.create_from_image(Image.load_from_file(ART))
	if _args.has("signed"):
		context["auth"] = Account.new()
	menu.call(&"setup", context)
	if shell:
		# The shell sets the menu up again when a sign-in resumes.
		await get_tree().process_frame
		menu.call(&"setup", context)
	for frame in 4:
		_state(menu, "home", "frame %d" % frame)
		await get_tree().process_frame
	for id in str(_args.get("pages", ",".join(PAGES))).split(","):
		menu.call(&"open_page", id)
		await get_tree().create_timer(float(_args.get("wait", "0.8" if id in ["home", "credits", "play"] else "4"))).timeout
		_state(menu, id, "settled")
		await _save(id)
	print("start menu shots done, %d scrolled" % _bad)
	get_tree().quit(1 if _bad > 0 else 0)


func _state(menu: Control, id: String, when: String) -> void:
	var view: Control = menu.call(&"_view", "" if id == "home" else id)
	var scroll: ScrollContainer = null
	for node in view.find_children("*", "ScrollContainer", true, false):
		if (node as Control).is_visible_in_tree():
			scroll = node
			break
	var held := get_viewport().gui_get_focus_owner()
	var line := "%-9s %-8s menu %s page %s" % [id, when, menu.size, view.get_global_rect()]
	if scroll != null:
		line += " scroll %d of %d in %d" % [scroll.scroll_vertical, int(scroll.get_v_scroll_bar().max_value), int(scroll.size.y)]
		if when == "settled" and scroll.scroll_vertical > 0:
			_bad += 1
	print(line, " focus ", held.get_class() if held != null else "none")


func _save(id: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var name_of := "%s_%s_%dx%d.png" % [_args.get("tag", "now"), id, image.get_width(), image.get_height()]
	image.save_png(str(_args.get("out", "screenshots/start")).path_join(name_of))
