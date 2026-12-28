extends RefCounted
## A map's picture and how finished it is, by id: the start menu and the M menu both read them here.
## [constant TABLE] is `{"default": "alpha", "maps": {"<id>": "beta"}}`; a map it does not name shows its own
## `meta.phase`, else the default. Phases are for display and sorting only.

const TABLE := "res://game/map_phases.json"
## The game's map pictures, `<id>.<type>`: the same files the start menu and the M menu draw.
const PREVIEWS := "res://game/map_previews"
const PREVIEW_TYPES: PackedStringArray = ["webp", "jpg", "png"]

## Most finished first, which is also the sort order.
const PHASES: PackedStringArray = ["release", "beta", "alpha", "pre-alpha"]
const LABELS := {"release": "Release", "beta": "Beta", "alpha": "Alpha", "pre-alpha": "Pre-alpha"}
const COLOURS := {"release": Color(0.40, 0.82, 0.47), "beta": Color(0.38, 0.68, 0.96),
	"alpha": Color(0.95, 0.72, 0.30), "pre-alpha": Color(0.93, 0.45, 0.40)}

const SORT_DEFAULT := "default"
const SORT_PHASE := "phase"
const SORT_NAME := "name"
const SORTS: PackedStringArray = [SORT_DEFAULT, SORT_PHASE, SORT_NAME]
const SORT_LABELS := {SORT_DEFAULT: "Default order", SORT_PHASE: "Most finished", SORT_NAME: "Name"}

## Where the table is read from; a test points it elsewhere and calls [method forget].
static var table_path := TABLE
## The order the player last chose, shared by both choosers while the game runs.
static var sort := SORT_PHASE

static var _table: Variant = null
static var _pictures := {}


## Drops what was read, so the next call reads again.
static func forget() -> void:
	_table = null
	_pictures.clear()


## The map id of a chooser row's id: the M menu's rows are `map:<id>`, and a game whose server calls its maps
## `<prefix><id>` names that `"prefix"` in the table.
static func map_id(row_id: String) -> String:
	return row_id.trim_prefix("map:").trim_prefix(str(_read().get("prefix", "")))


## [param value] as one of [constant PHASES], or "".
static func normalise(value: Variant) -> String:
	if not (value is String or value is StringName):
		return ""
	var word := str(value).strip_edges().to_lower().replace("_", "-").replace(" ", "-")
	if word == "prealpha":
		word = "pre-alpha"
	return word if PHASES.has(word) else ""


## The phase of map [param id], or "" where nothing says. [param declared] is the map's own metadata.
static func phase_of(id: String, declared: Variant = "") -> String:
	var table := _read()
	var maps: Variant = table.get("maps")
	var key := map_id(id)
	if key == "":
		return ""
	if maps is Dictionary:
		var named := normalise((maps as Dictionary).get(key))
		if named != "":
			return named
	var own := normalise(declared)
	return own if own != "" else normalise(table.get("default"))


static func label(phase: String) -> String:
	return str(LABELS.get(phase, ""))


static func colour(phase: String) -> Color:
	return COLOURS.get(phase, Color.GRAY)


## Sort position: 0 is a finished map; one with no phase comes last.
static func rank(phase: String) -> int:
	var at := PHASES.find(phase)
	return at if at >= 0 else PHASES.size()


## [param entries] as indices in the order [param by] asks for. `key.call(i)` gives `[phase, name]`; equal entries
## keep their order.
static func order(entries: Array, by: String, key: Callable) -> Array:
	var out := entries.duplicate()
	if by == SORT_DEFAULT:
		return out
	var keys := {}
	for at in out.size():
		var pair: Array = key.call(out[at])
		keys[out[at]] = [rank(str(pair[0])) if by == SORT_PHASE else 0, str(pair[1]).to_lower(), at]
	out.sort_custom(func(a: Variant, b: Variant) -> bool: return keys[a] < keys[b])
	return out


## The game's picture of map [param id], or null.
static func picture(id: String) -> Texture2D:
	var key := map_id(id)
	if not _pictures.has(key):
		_pictures[key] = _held(key)
	return _pictures[key]


## Whether [method picture] has something to read for [param id], without decoding it.
static func has_picture(id: String) -> bool:
	var key := map_id(id)
	if _pictures.has(key):
		return _pictures[key] != null
	if key == "" or key.contains("/") or key.contains(".."):
		return false
	for type in PREVIEW_TYPES:
		var path := "%s/%s.%s" % [PREVIEWS, key, type]
		if FileAccess.file_exists(path) or ResourceLoader.exists(path):
			return true
	return false


## Whether [method picture] answers for [param id] at once.
static func picture_is_read(id: String) -> bool:
	return _pictures.has(map_id(id))


static func _held(id: String) -> Texture2D:
	if id == "" or id.contains("/") or id.contains(".."):
		return null
	for type in PREVIEW_TYPES:
		var path := "%s/%s.%s" % [PREVIEWS, id, type]
		# The file first: ResourceLoader.exists() is also true for a "keep" file, which then does not load.
		if FileAccess.file_exists(path):
			var image := Image.new()
			var bytes := FileAccess.get_file_as_bytes(path)
			var err := ERR_INVALID_DATA
			match type:
				"webp": err = image.load_webp_from_buffer(bytes)
				"jpg": err = image.load_jpg_from_buffer(bytes)
				"png": err = image.load_png_from_buffer(bytes)
			return ImageTexture.create_from_image(image) if err == OK and not image.is_empty() else null
		if ResourceLoader.exists(path):
			return load(path) as Texture2D
	return null


static func _read() -> Dictionary:
	if _table == null:
		_table = {}
		if FileAccess.file_exists(table_path):
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(table_path))
			if parsed is Dictionary:
				_table = parsed
	return _table
