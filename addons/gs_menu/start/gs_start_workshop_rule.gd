extends RefCounted
## Which Workshop packs the running game can load, judged from the site's catalog answer.
##
## What a game takes is its own `provides.json` (`accepts.kinds`, `accepts.other_games`). A context
## may carry the same block as `accepts`; KNOWN covers a shell that has not mounted the game yet.
## The site's own answer is the outer limit: a pack it does not list on this game is never shown.

const API := preload("gs_start_api.gd")
const DECLARATION := "res://provides.json"
const MAPS: Array[String] = ["map"]
const KNOWN: Dictionary[String, Dictionary] = {
	"playlot": {"kinds": ["weapon", "prop", "npc", "entity", "tool", "map", "addon", "trail"], "other_games": true},
	"airdrift": {"kinds": MAPS}, "buses-from-hell": {"kinds": MAPS}, "dangerous-delivery": {"kinds": MAPS},
	"deathrun": {"kinds": MAPS}, "fatal-contact": {"kinds": MAPS}, "hide-n-seek": {"kinds": MAPS},
	"hungario": {"kinds": MAPS}, "look-at-me": {"kinds": MAPS}, "murder-mystery": {"kinds": MAPS},
	"prop-hunt": {"kinds": MAPS}, "smash-copter": {"kinds": MAPS}, "wipeout": {"kinds": MAPS},
	"zombie-zone": {"kinds": MAPS},
}


## The `accepts` block of the running game; empty when nothing says, and then the site decides alone.
static func accepts_of(menu: Object) -> Dictionary:
	var context: Dictionary = menu.get(&"context") if menu != null else {}
	var given: Variant = context.get("accepts")
	if given is Dictionary and not (given as Dictionary).is_empty():
		return given
	var declared := _declared()
	return declared if not declared.is_empty() else KNOWN.get(API.context_string(menu, "game_id").to_lower(), {})


## The packs of [param items] the game loads. [param games] is the catalog's whole game list.
static func supported(items: Array[Dictionary], game_id: String, accepts: Dictionary, games: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item in items:
		if supports(item, game_id, accepts, games):
			out.append(item)
	return out


static func supports(item: Dictionary, game_id: String, accepts: Dictionary, games: Array[Dictionary]) -> bool:
	var here := _row_of(API.rows_of(item, "games"), game_id)
	if here.is_empty():
		return false
	var kinds := kinds_of(item)
	var taken: Variant = accepts.get("kinds")
	if taken is Array and not (taken as Array).is_empty() and not kinds.any(func(kind: String) -> bool: return kind in taken):
		return false
	# Games share map kinds such as "arena" but cannot load each other's maps, so a map pack left on
	# "any game" belongs to the game it is published under, when that is a Workshop game at all.
	if accepts.get("other_games") == true or API.string_of(item, "compat") != "any" or kinds != MAPS:
		return true
	var home := API.number_of(item, "appId")
	if home <= 0 or home == API.number_of(here, "id"):
		return true
	return not games.any(func(game: Dictionary) -> bool: return API.number_of(game, "id") == home)


static func kinds_of(item: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var kinds: Variant = item.get("kinds")
	if kinds is Array:
		for kind: Variant in kinds:
			out.append(str(kind).to_lower())
	return out


## The row naming [param game_id], which may be the site's url, content id or number for the game.
static func _row_of(games: Array[Dictionary], game_id: String) -> Dictionary:
	var wanted := game_id.to_lower()
	if wanted != "":
		for game in games:
			for key: String in ["url", "contentId", "id"]:
				if (str(API.number_of(game, key)) if key == "id" else API.string_of(game, key).to_lower()) == wanted:
					return game
	return {}


static func _declared() -> Dictionary:
	var data: Variant = null
	if FileAccess.file_exists(DECLARATION):
		data = JSON.parse_string(FileAccess.get_file_as_string(DECLARATION))
	elif ResourceLoader.exists(DECLARATION):
		# An export may keep the file only as a JSON resource.
		var res := load(DECLARATION) as JSON
		data = res.data if res != null else null
	var accepts: Variant = (data as Dictionary).get("accepts") if data is Dictionary else null
	return accepts if accepts is Dictionary else {}
