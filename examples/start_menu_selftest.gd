extends Node
## The start menu and the native launcher: every script loads, every page builds and opens at
## several window sizes, and the menu's requests carry the keys the shells read. No script is named
## at parse time, so one that does not parse fails a check and the run still ends.

const START := "res://addons/gs_menu/start/"
const LAUNCH := "res://addons/gs_menu/launch/"
const SIZES: Array[Vector2i] = [Vector2i(1600, 900), Vector2i(1280, 600), Vector2i(480, 854), Vector2i(800, 600), Vector2i(3440, 1440)]
const PAGES: PackedStringArray = ["home", "quickplay", "play", "browser", "workshop", "store", "settings", "credits"]
## Seconds before the run is called stuck.
const LIMIT := 150.0

var _passed := 0
var _failed := 0


func _ready() -> void:
	get_tree().create_timer(LIMIT).timeout.connect(func() -> void:
		print("ERROR: start menu self-test did not finish in %d s" % int(LIMIT))
		get_tree().quit(1))
	_run.call_deferred()


func _run() -> void:
	print("gs-menu start menu self-test")
	var all_loaded := true
	for dir: String in [START, START + "pages/", LAUNCH]:
		for file in ResourceLoader.list_directory(dir):
			if file.ends_with(".gd"):
				var script := load(dir + file) as GDScript
				var ok := script != null and script.can_instantiate()
				all_loaded = all_loaded and ok
				_check(ok, "%s%s loads" % [dir.trim_prefix("res://addons/gs_menu/"), file])
	if all_loaded:
		await _test_first_layout()
		await _test_menu()
		await _test_match()
	print("\n%d passed, %d failed" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 or _passed == 0 else 0)


## Each page opened in a window that never changes size: it starts at its top, with the title in view. The
## focus a page takes as it opens used to scroll it before it had a layout, and it stayed so until a resize.
func _test_first_layout() -> void:
	var extent := Vector2i(1152, 648)
	for id in PAGES:
		var holder := Control.new()
		holder.size = extent
		add_child(holder)
		var menu: Control = (load(START + "gs_start_menu.gd") as GDScript).new()
		menu.call(&"setup", {"game_id": "demo", "game_name": "Demo", "api_base": "http://127.0.0.1:9", "is_web": false, "maps": [{"id": "one", "name": "One"}]})
		holder.add_child(menu)
		if id != "home":
			menu.call(&"open_page", id)
		var view: Control = menu.call(&"_view", "" if id == "home" else id)
		var settled := await _settled(view)
		_check(settled and menu.size == Vector2(extent), "%s fills the window from the start" % id)
		var off := ""
		for node in view.find_children("*", "ScrollContainer", true, false):
			var scroll := node as ScrollContainer
			if scroll.is_visible_in_tree() and scroll.scroll_vertical != 0:
				off = "%s scrolled by %d" % [view.get_path_to(scroll), scroll.scroll_vertical]
		_check(off == "", "%s opens at its top%s" % [id, "" if off == "" else ": " + off])
		if id == "home":
			var list := view.find_children("*", "ScrollContainer", true, false)
			_check(not list.is_empty() and (list[0] as ScrollContainer).get_v_scroll_bar().max_value <= view.size.y + 1.0, "the home page needs no scrolling at %dx%d" % [extent.x, extent.y])
		holder.queue_free()
		await get_tree().process_frame


func _test_menu() -> void:
	var holder := Control.new()
	add_child(holder)
	var menu: Control = (load(START + "gs_start_menu.gd") as GDScript).new()
	holder.add_child(menu)
	menu.call(&"setup", {
		"game_id": "demo", "game_name": "Demo", "api_base": "http://127.0.0.1:9", "is_web": false,
		"maps": [{"id": "one", "name": "One"}, {"id": "two", "name": "Two"}],
		"play_options": [{"key": "bots", "label": "Bots", "type": "int", "default": 3}],
	})
	await get_tree().process_frame
	for extent in SIZES:
		holder.size = extent
		menu.size = extent
		for id in PAGES:
			menu.call(&"open_page", id)
			var view: Control = menu.call(&"_view", "" if id == "home" else id)
			var settled := await _settled(view)
			_check(settled and str(menu.call(&"current_page")) == ("" if id == "home" else id), "%s opens at %dx%d" % [id, extent.x, extent.y])
			var wide := _widest(menu, float(extent.x))
			_check(wide == "", "%s fits %d px wide%s" % [id, extent.x, "" if wide == "" else ": " + wide])
	var joined: Array[Dictionary] = []
	menu.connect(&"join_requested", func(target: Dictionary) -> void: joined.append(target))
	var online := load(START + "gs_start_online.gd") as GDScript
	menu.call(&"request_join", online.call(&"join_target", false, "192.0.2.1", 27015, 7, "secret"))
	_check(joined.size() == 1 and joined[0].has_all(["host", "port", "transport", "password", "server_id"]), "a join carries every key")
	var play: Control = menu.call(&"_view", "play")
	for mode: String in ["solo", "host"]:
		play.set(&"_mode", mode)
		var asked: Dictionary = play.call(&"options")
		_check(asked["mode"] == mode and asked.has_all(["map", "bind_ip", "port", "web_clients", "web_port", "server_name", "password", "register_tmc", "extra"]), "%s carries every key" % mode)
	var credits: Control = menu.call(&"_view", "credits")
	var work: Control = credits.call(&"_row", {"name": "A", "author": "B", "licence": "CC0", "note": "", "url": "https://example.com/a"})
	_check(work != null and work.find_children("*", "LinkButton", true, false).size() == 1, "a credit with a link gets its row")
	if work != null:
		work.free()
	# GameSpice Game, which owns the store panel, is not in this project: a stand-in with no offers.
	var panel := GDScript.new()
	panel.source_code = "extends Control\nstatic func offers_from(_data: Dictionary) -> Array:\n\treturn []\n"
	_check(panel.reload() == OK, "the stand-in store panel compiles")
	var store: Control = menu.call(&"_view", "store")
	store.set(&"_script", panel)
	store.call(&"_show_store", {"owner": {"kind": "app", "appId": 5}})
	store.call(&"_show_store", {"owner": {"kind": "server", "appId": 9}})
	_check(int(store.get(&"_app_id")) == 5, "a server's store leaves the game tab on its own game")
	var native := load(LAUNCH + "gs_native_start.gd") as GDScript
	var rows := [{"id": "held", "name": "Held"}, {"id": "fetched", "name": "Fetched", "solo_only": true}]
	_check(native.call(&"solo_only", rows, "fetched"), "a map only solo can fetch is refused for hosting")
	var pictured: Dictionary = native.call(&"context_from", {"background": "res://icon.svg"})
	_check(pictured.get("background") is Texture2D, "a native game's picture reaches the menu")
	_check(not (native.call(&"context_from", {}) as Dictionary).has("background"), "no picture, a plain menu")
	_check(not native.call(&"solo_only", rows, "held") and not native.call(&"solo_only", rows, ""), "a held map can be hosted")
	holder.queue_free()
	await get_tree().process_frame


## The map list, the modes and the options of the play pages, and that their buttons are in view in a small window.
func _test_match() -> void:
	var holder := Control.new()
	add_child(holder)
	var menu: Control = (load(START + "gs_start_menu.gd") as GDScript).new()
	holder.add_child(menu)
	holder.size = Vector2(1152, 648)
	menu.size = holder.size
	var maps: Array[Dictionary] = []
	for i in 240:
		maps.append({"id": "map_%d" % i, "name": "Map %d" % i, "group": "A" if i % 2 else "B", "modes": ["bomb"] if i < 40 else ["tdm"], "downloaded": i % 5 == 0})
	menu.call(&"setup", {"game_id": "demo", "game_name": "Demo", "api_base": "http://127.0.0.1:9", "is_web": false, "maps": maps.slice(0, 10),
		"modes": [{"id": "tdm", "name": "Teams"}, {"id": "bomb", "name": "Bomb"}], "default_mode": "tdm",
		"play_options": [{"key": "bot_quota", "label": "Bots", "type": "int", "default": 3, "min": 0, "max": 9},
			{"key": "mp_roundtime", "label": "Round", "type": "int", "default": 5, "min": 1, "max": 9, "modes": ["bomb"]},
			{"key": "sv_only", "label": "Host only", "type": "bool", "default": true, "only": "host"}]})
	await get_tree().process_frame
	menu.call(&"open_page", "play", {"mode": "solo"})
	var play: Control = menu.call(&"_view", "play")
	_check(await _settled(play), "the play page opens with a mode chosen")
	menu.call(&"update_context", {"maps": maps})
	await get_tree().process_frame
	await get_tree().process_frame
	var picker := play.get(&"_map") as Control
	_check(int(picker.call(&"shown_count")) == 200, "maps of another mode are not listed (%d)" % int(picker.call(&"shown_count")))
	_check((picker.get(&"_cards") as Dictionary).size() < 60, "only the cards in view exist (%d)" % (picker.get(&"_cards") as Dictionary).size())
	var asked: Dictionary = play.call(&"options")
	_check((asked["extra"] as Dictionary).keys() == ["bot_quota"], "an option of another mode or of a server is not sent: %s" % [asked["extra"]])
	_check((asked["changed"] as Array).is_empty() and asked["game_mode"] == "tdm", "nothing is marked changed at the defaults")
	((play.get(&"_options") as Dictionary)["bot_quota"] as Range).value = 7
	picker.call(&"select", "map_200")
	asked = play.call(&"options")
	_check(asked["map"] == "map_200" and asked["changed"] == ["bot_quota"] and int(asked["extra"]["bot_quota"]) == 7, "the map and a moved option are sent")
	await get_tree().process_frame
	await get_tree().process_frame
	_check((picker.get(&"_scroll") as ScrollContainer).scroll_vertical > 0, "a map chosen from elsewhere is scrolled into view")
	play.call(&"on_shown", {"mode": "host", "game_mode": "bomb"})
	asked = play.call(&"options")
	_check((asked["extra"] as Dictionary).keys() == ["bot_quota", "mp_roundtime", "sv_only"], "hosting a bomb match sends its options")
	_check(asked["map"] == "", "a map the new mode cannot play is let go")
	var search := picker.get(&"_search") as LineEdit
	search.text = "map 12"
	search.text_changed.emit(search.text)
	_check(int(picker.call(&"shown_count")) == 1, "the search narrows the list (%d)" % int(picker.call(&"shown_count")))
	for extent: Vector2 in [Vector2(1152, 648), Vector2(1920, 1080), Vector2(480, 854)]:
		holder.size = extent
		menu.size = extent
		for page: String in ["play", "quickplay"]:
			menu.call(&"open_page", page)
			var view: Control = menu.call(&"_view", page)
			await _settled(view)
			await get_tree().process_frame
			var button := view.get(&"_start" if page == "play" else &"_play") as Control
			var at := button.get_global_rect()
			_check(button.is_visible_in_tree() and Rect2(Vector2.ZERO, extent).encloses(at), "the %s button is in view at %dx%d: %s" % [page, int(extent.x), int(extent.y), at])
	await _test_modes(menu, play)
	var choice := load(LAUNCH + "gs_native_choice.gd") as GDScript
	var both: Array = choice.call(&"merge_rows", [{"id": "one", "name": "One"}], [{"id": "one", "name": "Again"}, {"id": "two", "name": "Two"}])
	_check(both.size() == 3 and both[0]["id"] == "" and both[1]["name"] == "One", "a published map a game already holds is listed once, under the default")
	holder.queue_free()
	await get_tree().process_frame


## A single mode, a mode for hosting only that sets an option, and modes that only their own maps can host.
func _test_modes(menu: Control, play: Control) -> void:
	var picker := play.get(&"_map") as Control
	menu.call(&"open_page", "play", {"mode": "solo"})
	menu.call(&"update_context", {"modes": [{"id": "only", "name": "The Mode"}], "play_options": [], "max_players": 24, "maps": [{"id": "a", "name": "A"}]})
	var asked: Dictionary = play.call(&"options")
	var line := play.find_child("FixedMode", true, false) as Label
	_check(line != null and line.text == "The Mode" and line.is_visible_in_tree() and asked["game_mode"] == "only", "a game with one mode shows it as a fixed line")
	menu.call(&"update_context", {"modes": [{"id": "sand", "name": "Sandbox"}, {"id": "arena", "name": "Arena", "only": "host", "set": {"arena_on": true}}]})
	_check(play.get(&"_game_mode") == null, "a mode for hosting only is not offered solo")
	play.call(&"on_shown", {"mode": "host", "game_mode": "arena"})
	asked = play.call(&"options")
	_check(asked["extra"] == {"arena_on": true} and asked["changed"] == ["arena_on"] and asked["max_players"] == 24, "a mode sends the option it sets, and a host its player limit: %s" % [asked])
	var search := picker.get(&"_search") as LineEdit
	search.text = ""
	search.text_changed.emit("")
	menu.call(&"update_context", {"modes": [{"id": "far", "name": "Far", "needs_map": true, "quick_play": false}, {"id": "near", "name": "Near", "needs_map": true, "quick_play": false}], "maps": []})
	play.call(&"on_shown", {"mode": "solo", "game_mode": "far"})
	var sent: Array = []
	var note := func(options: Dictionary) -> void: sent.append(options)
	menu.connect(&"solo_requested", note)
	play.call(&"_on_start")
	_check(sent.is_empty() and (play.get(&"_status") as Label).text.contains("Pick a map"), "a mode without a map does not start")
	menu.disconnect(&"solo_requested", note)
	menu.call(&"update_context", {"maps": [{"id": "", "name": "Default map"}, {"id": "f1", "name": "F1", "map_kind": "far", "downloaded": false}, {"id": "n1", "name": "N1", "map_kind": "near"}, {"id": "f2", "name": "F2", "map_kind": "far"}]})
	_check(play.call(&"options")["map"] == "f2" and int(picker.call(&"shown_count")) == 2, "its own maps are listed and one that is here is chosen")
	play.call(&"on_shown", {"mode": "solo", "game_mode": "near"})
	_check(play.call(&"options")["map"] == "n1", "the other mode picks its own map")
	menu.call(&"update_context", {"maps_note": "Could not load"})
	var said := picker.get(&"_note") as Label
	_check(said.visible and said.text == "Could not load", "the picker says why maps are missing")
	menu.call(&"update_context", {"maps_note": ""})
	_check(not said.visible, "and nothing when none are")
	menu.call(&"open_page", "quickplay")
	var quick: Control = menu.call(&"_view", "quickplay")
	quick.call(&"_fill_maps")
	_check(not (quick.get(&"_mode_field") as Control).visible and ((quick.get(&"_map") as Control).get(&"_filters") as Control).visible, "quick play filters by modes servers do not report")


## Waits for the page's slide to end; false when it has not after 3 s.
func _settled(view: Control) -> bool:
	var deadline := Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		if view.visible and is_zero_approx(view.position.x) and view.modulate.a > 0.99:
			await get_tree().process_frame
			return true
	return false


## The first visible control that reaches past the right edge outside a sideways scroll, or "".
func _widest(root: Control, limit: float) -> String:
	for node in root.find_children("*", "Control", true, false):
		var control := node as Control
		if control.is_visible_in_tree() and control.get_global_rect().end.x > limit + 1.0 and control.get_global_rect().size.x > 0.0:
			return "%s ends at %d" % [root.get_path_to(control), int(control.get_global_rect().end.x)]
	return ""


func _check(ok: bool, what: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
	print("  %s %s" % ["ok  " if ok else "FAIL", what])
