extends RefCounted
## The credits data: what a game ships, merged into one list. Format: docs/start-menu.md.
## A credits.json file is {"entries": [{category, name, author, licence, url, note}]}.

const CHANNEL := "menu.start"

const CATEGORIES: PackedStringArray = ["weapons", "avatars", "sounds", "maps", "other"]
## Read when the context names no files of its own.
const DEFAULT_FILES: PackedStringArray = ["res://credits.json", "res://game/credits.json"]
## Content addons carry their own file beside their art.
const ADDONS := "res://addons"
## gs-map is not a dependency of gs-menu: loaded only where the game has it.
const MAP_CREDITS := "res://addons/gs_map/credits/gs_map_credits.gd"


## Every entry a game has: context.credits (entries or file paths), else the default files;
## each addon's credits.json; and the maps' own manifests (context.map_manifests).
static func load_all(context: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen: Dictionary[String, bool] = {}
	var given: Array = context.get("credits", [])
	for item: Variant in given:
		if item is Dictionary:
			_add(out, seen, item)
		else:
			_read(out, seen, str(item))
	if given.is_empty():
		for path in DEFAULT_FILES:
			_read(out, seen, path)
	for folder in DirAccess.get_directories_at(ADDONS):
		_read(out, seen, ADDONS.path_join(folder).path_join("credits.json"))
	var map_credits: GDScript = load(MAP_CREDITS) if ResourceLoader.exists(MAP_CREDITS) else null
	for manifest: Variant in context.get("map_manifests", []):
		if manifest is Dictionary and map_credits != null:
			for work: Dictionary in map_credits.call(&"works", manifest):
				_add(out, seen, {"category": "maps", "name": work.name, "author": work.author,
					"licence": work.licence, "url": work.url, "note": work.kind})
	return out


static func _read(out: Array[Dictionary], seen: Dictionary[String, bool], path: String) -> void:
	if not (FileAccess.file_exists(path) or ResourceLoader.exists(path)):
		return
	var data: Variant = null
	if FileAccess.file_exists(path):
		data = JSON.parse_string(FileAccess.get_file_as_string(path))
	else:
		# Exported: the .json is an imported resource.
		var res := load(path) as JSON
		data = res.data if res != null else null
	if not data is Dictionary:
		GSLog.warn(CHANNEL, "not a credits file", {"path": path})
		return
	for entry: Variant in (data as Dictionary).get("entries", []):
		if entry is Dictionary:
			_add(out, seen, entry)


static func _add(out: Array[Dictionary], seen: Dictionary[String, bool], entry: Dictionary) -> void:
	var name := str(entry.get("name", ""))
	if name == "":
		return
	var category := str(entry.get("category", "other"))
	if not CATEGORIES.has(category):
		category = "other"
	var author := str(entry.get("author", ""))
	var key := "%s|%s|%s" % [category, name, author]
	if seen.has(key):
		return
	seen[key] = true
	out.append({"category": category, "name": name, "author": author, "licence": str(entry.get("licence", "")),
		"url": str(entry.get("url", "")), "note": str(entry.get("note", ""))})
