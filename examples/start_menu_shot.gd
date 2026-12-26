extends Control
## Opens the start menu in a real window the way a native build or the shell does, prints where the
## first frames put it, saves every page, and quits. No resize is sent: what the first layout got wrong stays wrong.
## Scripts load by path at run time, so one that does not parse ends the run. Run by tools/start_menu_shot.sh.

const START := "res://addons/gs_menu/start/gs_start_menu.gd"
const PAGES: PackedStringArray = ["home", "quickplay", "play", "solo", "host", "browser", "workshop", "store", "settings", "credits"]
const LIMIT := 100.0
## A background to try, if there is one: any game's start_background.jpg.
const ART := "res://build/start_bg.jpg"
## `--real=<slug>` shows a game's own start data and previews, copied here from gs-server-deploy's client/start.
const REAL := "res://build/start"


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


## Stands in for GameSpice Game's store panel, which is not in this project.
const PANEL := """extends Control
static func offers_from(body: Dictionary) -> Array:
	return body.items
"""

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
	if _args.has("sample"):
		context["credits"] = _credits()
		context.merge(_match(), true)
	if _args.has("loading"):
		context.merge({"maps": [{"id": "", "name": "Default map"}], "maps_loading": true}, true)
	if _args.has("real"):
		context.merge(_real(_args["real"]), true)
	menu.call(&"setup", context)
	if shell:
		# The shell sets the menu up again when a sign-in resumes.
		await get_tree().process_frame
		menu.call(&"setup", context)
	for frame in 4:
		_state(menu, "home", "frame %d" % frame)
		await get_tree().process_frame
	for id in str(_args.get("pages", ",".join(PAGES))).split(","):
		if id in ["solo", "host"]:
			await _shoot_play(menu, id)
			continue
		if id == "advanced":
			for mode: String in ["solo", "host"]:
				menu.call(&"open_page", "play", {"mode": mode, "tab": "advanced"})
				await get_tree().create_timer(1.0).timeout
				await _save(id + "_" + mode)
			continue
		if id == "console":
			await _shoot_console(menu)
			continue
		menu.call(&"open_page", id)
		await get_tree().create_timer(float(_args.get("wait", "0.8" if id in ["home", "credits", "play"] else "4"))).timeout
		if _args.has("sample"):
			_fill(menu, id)
			await get_tree().create_timer(0.6).timeout
		_state(menu, id, "settled")
		await _save(id)
		if _args.has("sample"):
			await _save_overlay(menu, id)
	print("start menu shots done, %d scrolled or unsaved" % _bad)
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
	var folder := str(_args.get("out", "screenshots/start"))
	DirAccess.make_dir_recursive_absolute(folder)
	if image.save_png(folder.path_join(name_of)) != OK:
		_bad += 1


## The play page with its choice made: a map picked half way down the list, then the list searched.
func _shoot_play(menu: Control, id: String) -> void:
	menu.call(&"open_page", "play", {"mode": id})
	await get_tree().create_timer(0.8).timeout
	_state(menu, "play", "settled")
	await _save(id)
	if not _args.has("sample") and not _args.has("pick"):
		return
	var picker := menu.call(&"_view", "play").get(&"_map") as Control
	picker.call(&"_pick", str(_args.get("pick", "map_7")))
	await get_tree().create_timer(0.6).timeout
	await _save(id + "_picked")
	var words := str(_args.get("search", "old"))
	(picker.get(&"_search") as LineEdit).text = words
	(picker.get(&"_search") as LineEdit).text_changed.emit(words)
	await get_tree().create_timer(0.6).timeout
	await _save(id + "_search")
	# The other tab shares the search, so leave it as found.
	(picker.get(&"_search") as LineEdit).text = ""
	(picker.get(&"_search") as LineEdit).text_changed.emit("")


## The console over the menu, with one value the menu cannot apply yet typed into it.
func _shoot_console(menu: Control) -> void:
	menu.call(&"open_page", "home")
	await get_tree().create_timer(0.8).timeout
	var console := menu.get(&"_console") as Node
	if console == null:
		print("ERROR: the start menu has no console")
		_bad += 1
		return
	console.call(&"open")
	console.call(&"submit", "fc_respawn_delay_sec 2")
	console.call(&"submit", "stored")
	await get_tree().create_timer(0.8).timeout
	await _save("console")
	console.call(&"close")


## One game's shipped maps, modes, options and previews.
func _real(slug: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(REAL.path_join(slug + ".json")))
	var data: Dictionary = parsed if parsed is Dictionary else {}
	var options: Array = [{"key": "bot_quota", "label": "Bots", "type": "int", "default": int(data.get("bots", 0)), "min": 0, "max": 63}]
	options.append_array(data.get("options", []))
	return {"maps": data.get("maps", []), "modes": data.get("modes", []), "play_options": options,
		"map_picture": func(row: Dictionary) -> Texture2D:
			var path := REAL.path_join("previews/%s/%s.webp" % [slug, row.get("id", "")])
			return ImageTexture.create_from_image(Image.load_from_file(path)) if FileAccess.file_exists(path) else null}


## 240 maps in three modes, a few with a picture and most not downloaded, and one option of each type.
func _match() -> Dictionary:
	var maps: Array[Dictionary] = []
	var places: PackedStringArray = ["Harbor", "Dust Yard", "Old Mill", "Quarry", "Rooftops", "Substation", "Long Valley Crossing By Night"]
	for i in 240:
		maps.append({"id": "map_%d" % i, "name": "%s %d" % [places[i % places.size()], i + 1], "group": ["Built in", "Bomb maps", "Community"][0 if i < 5 else 1 + i % 2],
			"modes": ["tdm", "ffa"] if i % 3 else ["bomb"], "downloaded": i < 5, "size_bytes": 0 if i < 5 else 4_000_000 + i * 90_000})
	return {"maps": maps, "map_picture": _picture, "default_mode": "tdm",
		"modes": [{"id": "tdm", "name": "Team Deathmatch", "description": "Two teams, first to the kill limit."},
			{"id": "ffa", "name": "Free for All", "description": "Everyone for themselves."}, {"id": "bomb", "name": "Bomb", "description": "Plant it or defuse it."}],
		"play_options": [{"key": "bot_quota", "label": "Bots", "type": "int", "default": 9, "min": 0, "max": 63},
			{"key": "bot_difficulty", "label": "Bot difficulty", "type": "choice", "default": "normal", "choices": [
				{"value": "easy", "label": "Easy"}, {"value": "normal", "label": "Normal"}, {"value": "hard", "label": "Hard"}]},
			{"key": "mp_timelimit", "label": "Time limit (minutes)", "type": "int", "default": 20, "min": 0, "max": 120, "description": "0 for no limit."},
			{"key": "mp_fraglimit", "label": "Kill limit", "type": "int", "default": 75, "min": 0, "max": 500, "modes": ["tdm", "ffa"]},
			{"key": "mp_friendlyfire", "label": "Friendly fire", "type": "bool", "default": false, "modes": ["tdm", "bomb"]}]}


func _picture(row: Dictionary) -> Texture2D:
	var at := str(row.get("id", "")).trim_prefix("map_").to_int()
	if at % 4 == 3:
		return null
	var ramp := GradientTexture2D.new()
	ramp.gradient = Gradient.new()
	ramp.gradient.set_color(0, Color.from_hsv(fmod(at * 0.13, 1.0), 0.45, 0.75))
	ramp.gradient.set_color(1, Color.from_hsv(fmod(at * 0.13 + 0.1, 1.0), 0.6, 0.2))
	ramp.fill_to = Vector2(0.3, 1.0)
	ramp.width = 480
	ramp.height = 270
	return ramp


## Made-up rows, to look at a page with something in it; nothing here reaches a server.
func _fill(menu: Control, id: String) -> void:
	var page: Control = menu.call(&"_view", "" if id == "home" else id)
	match id:
		"browser":
			page.set(&"_generation", int(page.get(&"_generation")) + 1)
			var names: PackedStringArray = ["Harbor Nights EU", "Sample Arena 24/7", "Weekend Warmup", "Duel Yard", "Private Practice", "Empty Lot", "Long Server Name That Goes On And On For The Narrow Layout"]
			for i in names.size():
				var row: Dictionary = page.call(&"_record", {"id": i + 1, "host": "192.0.2.%d" % (i + 1), "port": 27015, "info": {
					"name": names[i], "map": ["Harbor", "Dust Yard", "Old Mill"][i % 3], "gameMode": ["Casual", "Deathmatch"][i % 2],
					"online": i != 5, "players": [24, 18, 9, 2, 1, 0, 32][i], "maxPlayers": 32, "password": i == 4}})
				row["ping"] = -1 if i == 5 else 14 + i * 23
				page.call(&"_add", row)
			page.call(&"_fill_choices")
			page.call(&"_queue_redraw_list")
		"workshop":
			_fill_workshop(page)
		"store":
			var panel := GDScript.new()
			panel.source_code = PANEL
			panel.reload()
			page.set(&"_script", panel)
			page.set(&"_serial", int(page.get(&"_serial")) + 1)
			(page.get(&"_sign_in") as Control).visible = not _args.has("signed")
			page.call(&"_clear_grid")
			page.call(&"_show_store", {"owner": {"kind": "app", "appId": 1}, "wallet": {"points": 900, "credits": 5}, "storeUrl": "https://example.com",
				"servers": [{"id": 3, "name": "Harbor Nights EU", "attached": true}], "items": [
				_offer(1, "Desert Camo", 250, "A sand pattern for every rifle you own."), _offer(2, "Supporter", 500, "A badge beside your name, a coloured name in chat and a reserved slot on every official server.", 30),
				_offer(3, "Gold Knife", 5000, ""), _offer(4, "Night Goggles", 300, "See in the dark.", 0, true), _offer(5, "Launch Poster", 100, "A signed print for the clubhouse wall.", 0, false, 0)]})


func _fill_workshop(page: Control) -> void:
	var names: PackedStringArray = ["Harbor District", "Old Mill", "Dust Yard Remastered With A Very Long Pack Name", "Night Rail", "Quarry"]
	var items: Array[Dictionary] = []
	for i in names.size():
		items.append({"id": i + 1, "name": names[i], "kinds": ["map"], "summary": "A sample pack with a short line about the place, its size and the modes it suits." if i != 3 else "",
			"version": "1.%d.0" % i, "bytes": 48_000_000 * (i + 1), "subscribers": 900 - i * 170, "createdAt": "2026-11-0%dT10:00:00Z" % (i + 1), "updatedAt": "2026-12-1%dT10:00:00Z" % i,
			"official": i == 0, "owner": {"name": "Sample Author", "url": "https://example.com/author"},
			"description": "# About\n\nA **sample** pack.\n\n- One map\n- Two modes\n\n[Website](https://example.com)"})
	page.set(&"_serial", int(page.get(&"_serial")) + 1)
	page.set(&"_items", items)
	page.set(&"_loaded", true)
	(page.get(&"_retry") as Control).visible = false
	(page.get(&"_empty") as Control).visible = false
	(page.get(&"_status") as Label).visible = false
	page.call(&"_fill_kinds")
	page.call(&"_draw_grid")


func _offer(id: int, title: String, price: int, about: String, days: int = 0, owned: bool = false, left: int = -1) -> Dictionary:
	return {"id": id, "name": title, "price": price, "currency": "POINTS", "description": about, "days": days, "open": true, "left": left, "limit": 0, "held": 0, "owned": owned}


func _credits() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in 7:
		out.append({"category": "weapons" if i < 5 else "maps", "name": "Sample work %d" % (i + 1), "author": "Sample Author",
			"licence": "CC BY 4.0", "url": "https://example.com/work", "note": "Retextured" if i % 2 == 0 else ""})
	return out


## What opens over a page: the account card, the password prompt and the purchase question.
func _save_overlay(menu: Control, id: String) -> void:
	var page: Control = menu.call(&"_view", "" if id == "home" else id)
	match id:
		"home":
			if not _args.has("signed"):
				return
			((menu.get(&"_user") as Control).get_child(0) as Button).pressed.emit()
		"browser":
			page.call(&"_on_join", "192.0.2.5:27015")
		"store":
			page.call(&"_ask_buy", {"name": "Desert Camo"}, "250 points")
		"workshop":
			page.call(&"_open_item", 1)
			page.set(&"_item_serial", int(page.get(&"_item_serial")) + 1)
			page.call(&"_present", (page.get(&"_items") as Array)[0], [
				{"name": "Sample Author", "role": "Level design", "date": "2026-11-01", "url": "https://example.com/author"},
				{"name": "Second Author", "role": "Textures", "about": "Painted the brick set."}] as Array[Dictionary])
		_:
			return
	await get_tree().create_timer(0.5).timeout
	await _save(id + "_overlay")
	get_viewport().push_input(_escape())
	await get_tree().create_timer(0.4).timeout


func _escape() -> InputEventKey:
	var key := InputEventKey.new()
	key.keycode = KEY_ESCAPE
	key.pressed = true
	return key
