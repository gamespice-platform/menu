extends RefCounted
## What the start menu chose, handed to the match about to start: `{map, mode, values: {cvar: value}, changed: [cvar]}` in one environment
## variable, which this process's game and every child it starts read through gs-game's `gs_game_start_options.gd`.

const ENV := "GS_START_OPTIONS"
## gs-game's half; a build without it applies only the bot count, so the menu offers only that.
const READER := "res://addons/gs_game/runtime/gs_game_start_options.gd"
const CONTENT := "res://addons/gs_game/runtime/gs_game_start_content.gd"
const BOTS := "bot_quota"


static func supported() -> bool:
	return ResourceLoader.exists(READER)


## The choice in a play page's `options()`.
static func of(options: Dictionary) -> Dictionary:
	return {"map": str(options.get("map", "")), "mode": str(options.get("game_mode", "")),
		"values": (options.get("extra", {}) as Dictionary).duplicate(),
		"changed": options.get("changed", [])}


static func publish(choice: Dictionary) -> void:
	OS.set_environment(ENV, JSON.stringify(choice))


static func clear() -> void:
	OS.unset_environment(ENV)


## The bot option every game with `bots` has, then the game's own. Only the bot count without gs-game's reader.
static func options_from(data: Dictionary) -> Array:
	var out: Array = []
	if data.has("bots"):
		out.append({"key": BOTS, "label": "Bots", "type": "int", "default": int(data["bots"]), "min": 0, "choices": []})
	if supported():
		for spec: Variant in data.get("options", []):
			if spec is Dictionary:
				out.append(spec)
	return out


## Sets every chosen value on a server's console, over what its configs said.
static func apply(console: Object, values: Dictionary) -> void:
	for key: String in values:
		var cvar := console.call(&"find_cvar", key) as Object
		if cvar == null:
			GSLog.info("menu.start", "an option is not a console setting; the game reads it itself", {"key": key})
			continue
		var value: Variant = values[key]
		cvar.call(&"force_set", ("1" if value else "0") if value is bool else _text(value))


## JSON has one number type: 5 comes back as 5.0, which an integer cvar would refuse.
static func _text(value: Variant) -> String:
	if value is float and value == floorf(value):
		return str(int(value))
	return str(value)


## The map rows of the menu: "Default map", the game's own, then what [param published] adds.
static func merge_rows(own: Array, published: Array) -> Array:
	var rows: Array = own.duplicate()
	var seen := {}
	for at in rows.size():
		seen[str(rows[at].get("id", ""))] = at
	for row: Dictionary in published:
		var id := str(row.get("id", ""))
		if not seen.has(id):
			seen[id] = rows.size()
			rows.append(row)
	if not rows.is_empty() and str(rows[0].get("id", "")) != "":
		rows.push_front({"id": "", "name": "Default map"})
	return rows
