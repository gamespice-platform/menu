extends RefCounted
## What the player last set on the start menu, by game: play-page options, server fields, and console
## values waiting for the next match. One JSON file in user://. The server password is never written.

const PATH := "user://gs_menu_start_choices.json"
const OPTIONS := "options"
const SERVER := "server"
const CVARS := "cvars"

## A check points this somewhere else, so it never touches the player's own file.
static var path: String = PATH


static func _read_all() -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		return {}
	return json.data


## One section of one game, a copy the caller may change. Empty when nothing was saved.
static func section(game_id: String, name: String) -> Dictionary:
	var game: Variant = _read_all().get(game_id)
	if not game is Dictionary:
		return {}
	var found: Variant = (game as Dictionary).get(name)
	return found if found is Dictionary else {}


static func store(game_id: String, name: String, values: Dictionary) -> void:
	var all := _read_all()
	var game: Dictionary = all.get(game_id) if all.get(game_id) is Dictionary else {}
	game[name] = values
	all[game_id] = game
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		var _stored := file.store_string(JSON.stringify(all, "\t"))
