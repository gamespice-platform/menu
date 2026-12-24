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
	_check(not "banner" in text and not "note" in text and text.ends_with("last"), "pictures and comments are left out and nothing after them is lost")
