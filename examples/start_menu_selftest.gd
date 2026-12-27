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
	# Choices persist: the run keeps its own, so an earlier run cannot change what a page shows.
	var scratch := load(START + "gs_start_memory.gd") as GDScript
	scratch.set(&"path", "user://start_menu_selftest_choices.json")
	DirAccess.remove_absolute(str(scratch.get(&"path")))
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
		_check((load(START.path_join("../runtime/gs_menu_map_info.gd")) as GDScript).get(&"sort") == "phase", "map pickers open sorted by most finished")
		_test_workshop_rule()
		_test_markdown()
		await _test_menu()
		await _test_map_picture()
		await _test_match()
		await _test_host_fetch()
		await _test_back_and_focus()
		await _test_advanced_and_console()
	print("\n%d passed, %d failed" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 or _passed == 0 else 0)


## Each page opened in a window that never changes size: it starts at its top, with the title in view. The
## focus a page takes as it opens can scroll it before it has a layout, and it then stays so until a resize.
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


## Rows shaped like the site's catalog answer: which packs each kind of game is shown.
func _test_workshop_rule() -> void:
	var rule := load(START + "gs_start_workshop_rule.gd") as GDScript
	var arena := {"id": 1, "url": "fatal-contact", "contentId": "gamemann/game-fatal-contact", "name": "Fatal Contact"}
	var open := {"id": 2, "url": "playlot", "contentId": "gamemann/game-playlot", "name": "Playlot"}
	var bowl := {"id": 3, "url": "hungario", "contentId": "gamemann/game-hungario", "name": "Hungario"}
	var games: Array[Dictionary] = [arena, open, bowl]
	var items: Array[Dictionary] = [
		{"id": 10, "kinds": ["map"], "compat": "any", "appId": 1, "games": games},
		{"id": 11, "kinds": ["map"], "compat": "any", "appId": 2, "games": games},
		{"id": 12, "kinds": ["weapon"], "compat": "any", "appId": 1, "games": games},
		{"id": 13, "kinds": ["map"], "compat": "listed", "appId": 2, "games": [arena]},
		{"id": 14, "kinds": ["map"], "compat": "any", "appId": 99, "games": games},
		{"id": 15, "kinds": ["map"], "compat": "any", "appId": 1, "games": [open]},
	]
	var known: Dictionary = rule.get_script_constant_map()["KNOWN"]
	var ids := func(game: String, accepts: Dictionary) -> Array:
		return (rule.call(&"supported", items, game, accepts, games) as Array).map(func(item: Dictionary) -> int: return item["id"])
	_check(ids.call("fatal-contact", known["fatal-contact"]) == [10, 13, 14], "a map game is shown its own maps, maps listed for it and maps of no game")
	_check(ids.call("gamemann/game-hungario", known["hungario"]) == [14], "another game's maps stay out of a game sharing their map kind")
	_check(ids.call("playlot", known["playlot"]) == [10, 11, 12, 14, 15], "a game taking other games' content is shown all the site lists for it")
	_check(ids.call("nowhere", {}) == [] and ids.call("", {}) == [], "a game the site does not list is shown nothing")


func _test_markdown() -> void:
	var text: String = (load(START + "gs_start_markdown.gd") as GDScript).call(&"bbcode", "\n".join([
		"![banner](https://x.test/a.png)", "# Title", "Some **bold** and `a[b]` [site](https://x.test/p) [file](docs/a.md).",
		"<!-- note -->", "- one", "- two", "", "| A | B |", "| --- | --- |", "| 1 | 2 |", "", "```", "x = [1]", "```", "last"]))
	_check("[b]Title[/b]" in text and "[b]bold[/b]" in text, "Markdown headings and bold are drawn")
	_check("[url=https://x.test/p]site[/url]" in text and not "docs/a.md" in text, "only web links are clickable")
	_check("[code]a[lb]b][/code]" in text and "x = [lb]1]" in text, "brackets in code are not read as tags")
	_check(text.count("[cell]") == 4 and not "---" in text and text.count("\u2022") == 2, "Markdown tables and lists are drawn")
	var bare: String = (load(START + "gs_start_markdown.gd") as GDScript).call(&"bbcode", "See <https://x.test/q> <b>now</b>")
	_check("https://x.test/q" in bare and not "<" in bare, "a bare address in angle brackets keeps its text")
	_check(not "banner" in text and not "note" in text and text.ends_with("last"), "pictures and comments are left out and nothing after them is lost")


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
	_check(int(picker.call(&"shown_count")) == 240, "every mode's maps are listed by default (%d)" % int(picker.call(&"shown_count")))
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
	picker.call(&"select", "map_200")
	asked = play.call(&"options")
	_check(asked["map"] == "map_200" and asked["game_mode"] == "tdm", "picking a map of another mode chooses its mode")
	play.call(&"on_shown", {"mode": "host", "game_mode": "bomb"})
	var search := picker.get(&"_search") as LineEdit
	search.text = "map 12"
	search.text_changed.emit(search.text)
	_check(int(picker.call(&"shown_count")) == 13, "the search narrows the list (%d)" % int(picker.call(&"shown_count")))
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
	_check(play.call(&"options")["map"] == "f2" and int(picker.call(&"shown_count")) == 3, "every map is listed and one of the mode's that is here is chosen")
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


## Back leaves an open pack before the Workshop, and what is rebuilt under the player keeps its place.
func _test_back_and_focus() -> void:
	var holder := Control.new()
	holder.size = Vector2(1152, 648)
	add_child(holder)
	var menu: Control = (load(START + "gs_start_menu.gd") as GDScript).new()
	menu.call(&"setup", {"game_id": "demo", "game_name": "Demo", "api_base": "http://127.0.0.1:9", "is_web": false})
	holder.add_child(menu)
	await get_tree().process_frame
	var home: Control = menu.call(&"_view", "")
	var entries: Array = home.get(&"_entries")
	var held := entries[entries.size() - 1] as Button
	var held_name := held.name
	held.grab_focus()
	home.call(&"refresh")
	var now := get_viewport().gui_get_focus_owner()
	_check(now != null and now != held and now.name == held_name, "the home page keeps the focused entry when it is made again")
	menu.call(&"open_page", "workshop")
	var shop: Control = menu.call(&"_view", "workshop")
	shop.call(&"_open_item", 5)
	menu.call(&"go_back")
	_check(menu.call(&"current_page") == "workshop" and (shop.get(&"_browse") as Control).visible, "Back from a pack returns to the list")
	var cancel := InputEventAction.new()
	cancel.action = &"ui_cancel"
	cancel.pressed = true
	get_viewport().push_input(cancel)
	_check(menu.call(&"current_page") == "", "a cancel from any device then leaves the Workshop")
	menu.call(&"open_page", "credits")
	var other := Control.new()
	menu.call(&"add_page", "credits", "Credits", other, 90)
	_check(menu.call(&"current_page") == "credits" and other.is_visible_in_tree(), "replacing the open page shows the new one")
	await get_tree().process_frame
	holder.queue_free()
	for frame in 6:
		await get_tree().process_frame


## A picture that comes late (a download) reaches the footer's thumbnail, not only the map's card.
func _test_map_picture() -> void:
	var holder := Control.new()
	holder.size = Vector2(1152, 648)
	add_child(holder)
	var menu: Control = (load(START + "gs_start_menu.gd") as GDScript).new()
	var late := ImageTexture.create_from_image(Image.create_empty(32, 18, false, Image.FORMAT_RGB8))
	var tree := get_tree()
	menu.call(&"setup", {"game_id": "demo", "game_name": "Demo", "api_base": "http://127.0.0.1:9", "is_web": false,
		"maps": [{"id": "one", "name": "One"}],
		"map_picture": func(_row: Dictionary) -> Texture2D:
			for frame in 10:
				await tree.process_frame
			return late})
	holder.add_child(menu)
	menu.call(&"prepare_page", "play")
	var built := menu.call(&"page_node", "play") as Control
	_check(built.is_node_ready() and not built.visible and str(menu.call(&"current_page")) == "", "a page is built ahead, out of sight")
	menu.call(&"open_page", "play")
	var play: Control = menu.call(&"_view", "play")
	_check(await _settled(play), "a page built ahead opens")
	(play.get(&"_map") as Node).call(&"select", "one")
	play.call(&"_summarise")
	for frame in 30:
		await tree.process_frame
	_check((play.get(&"_summary_picture") as TextureRect).texture == late, "the footer shows a map picture that arrives late")
	holder.queue_free()
	await tree.process_frame


## Self-Host of a map the game downloads: the server starts only once the map is here.
func _test_host_fetch() -> void:
	var probe := GDScript.new()
	probe.source_code = "extends \"%sgs_native_start.gd\"\nvar hosted: Array = []\nfunc _ready() -> void:\n\tpass\n# gs-menu links no content client, which alone would refuse the map.\nfunc _can_host(_map: String) -> bool:\n\treturn true\nfunc _host(options: Dictionary, _extra: Dictionary) -> void:\n\thosted.append(str(options[\"map\"]))\n" % LAUNCH
	probe.reload()
	var start: Control = probe.new()
	add_child(start)
	var maps := load("res://examples/start_menu_fetch_maps.gd") as GDScript
	start.set(&"_data", {"server_scene": "res://s.tscn", "module": "m", "maps_script": maps.resource_path})
	maps.set(&"asked", [])
	maps.set(&"why", "no such pack")
	await start.call(&"_on_solo", {"mode": "host", "map": "far"})
	_check(start.get(&"hosted") == [], "a map that cannot be downloaded starts no server")
	maps.set(&"why", "")
	await start.call(&"_on_solo", {"mode": "host", "map": "far"})
	_check(start.get(&"hosted") == ["far"], "the server starts once the map is here")
	_check(maps.get(&"asked") == ["far", "far"], "the game was asked for it each time")
	start.queue_free()


## Waits for the page's slide to end; false when it has not after 3 s.
## The Advanced tab keeps what is moved on it, and the console keeps a name nobody has yet.
func _test_advanced_and_console() -> void:
	var memory := load(START + "gs_start_memory.gd") as GDScript
	DirAccess.remove_absolute(str(memory.get(&"path")))
	var context := {"game_id": "demo", "game_name": "Demo", "api_base": "http://127.0.0.1:9", "is_web": false,
		"settings_directory": "user://start_menu_selftest_settings", "maps": [{"id": "one", "name": "One"}],
		"play_options": [{"key": "sv_tickrate", "label": "Tick rate", "type": "string", "tab": "advanced", "group": "Performance",
			"default": "66", "choices": ["66", "33"]}]}
	for pass_at in 2:
		var menu: Control = (load(START + "gs_start_menu.gd") as GDScript).new()
		menu.call(&"setup", context)
		add_child(menu)
		menu.call(&"open_page", "play", {"mode": "solo", "tab": "advanced"})
		await get_tree().process_frame
		await get_tree().process_frame
		var play := menu.call(&"page_node", "play") as Control
		var tabs := play.find_child("Tabs", true, false) as Control
		_check(tabs != null and tabs.visible, "a game with an advanced option has the tab")
		_check(tabs != null and not (tabs.get_child(0) as Button).button_pressed and (tabs.get_child(1) as Button).button_pressed,
			"only the open tab looks picked")
		var option := (play.get(&"_options") as Dictionary).get("sv_tickrate") as OptionButton
		_check(option != null and option.is_visible_in_tree(), "the advanced tab shows its option")
		if option != null and pass_at == 0:
			option.select(1)
			option.item_selected.emit(1)
		elif option != null:
			_check(option.selected == 1, "an advanced choice is kept")
		var console := menu.get(&"_console") as Node
		if console != null and pass_at == 0:
			console.call(&"submit", "zz_later 3")
			var kept: Dictionary = memory.call(&"section", "demo", "cvars")
			_check(str(kept.get("zz_later", "")) == "3", "the console stores a name nothing has yet")
		menu.queue_free()
		await get_tree().process_frame
	DirAccess.remove_absolute(str(memory.get(&"path")))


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
