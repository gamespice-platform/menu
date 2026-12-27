extends RefCounted
## The Workshop page's side of item settings: which items the game ships with, one item's card, and
## sending a saved choice to the account. The switch and the form are gs_item_settings_form.gd.

const STYLE := preload("gs_start_style.gd")
const API := preload("gs_start_api.gd")
const FORM := preload("../ui/gs_item_settings_form.gd")
const PATH := "workshop/settings"


## The current game's settings key, "" outside a game.
static func game_key(menu: Object) -> String:
	var slug := API.context_string(menu, "game_slug")
	if slug == "":
		slug = API.context_string(menu, "game_id")
		if slug != "" and not slug.begins_with("game-") and not slug.begins_with("mg-"):
			slug = "game-" + slug
	return FORM.game_key(slug)


## The items the game ships with: the build's own list, with what the site adds laid over it.
## Each is {content_id, title, default, settings}.
static func builtins(data: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var at := {}
	for item in GSItemSettings.game_items():
		at[item["content_id"]] = out.size()
		out.append(item.duplicate())
	for row in API.rows_of(data, "builtin"):
		var id := API.string_of(row, "contentId")
		if id == "":
			continue
		var item := {"content_id": id, "title": API.string_of(row, "title"), "default": row.get("default") != false, "settings": row.get("settings")}
		if item["title"] == "":
			item["title"] = API.string_of(row, "name")
		if at.has(id):
			out[at[id]] = item
		else:
			out.append(item)
	return out


## The site's settings for [param item] in this game, from a list row or an item's page; null when it
## sent none.
static func settings_of(item: Dictionary, key: String) -> Variant:
	if item.get("settings") is Dictionary:
		return item["settings"]
	for row in API.rows_of(item, "gameSettings"):
		for named: String in ["url", "game"]:
			if FORM.game_key(API.string_of(row, named)) == key:
				return row.get("settings")
	return null


## A card titled [param title] holding the switch and settings of [param content_id]. [param host]
## outlives the card: it carries the request that sends a change.
static func card(host: Node, menu: Object, title: String, content_id: String, settings: Variant, default_on: bool = true) -> PanelContainer:
	var key := game_key(menu)
	var out := STYLE.card(title)
	var form := FORM.new()
	form.setup(key, content_id, {
		"settings": settings,
		"default_on": default_on,
		"button": func(label: String) -> Button: return STYLE.button(label),
	})
	STYLE.card_body(out).add_child(form)
	form.changed.connect(func() -> void: push(host, menu, key, content_id))
	return out


## Sends a saved choice to the account. Signed out or offline it stays on the device, marked unsent,
## and goes with the next Workshop sync.
static func push(host: Node, menu: Object, game: String, content_id: String) -> void:
	for attempt in 3:
		if not API.signed_in(menu):
			return
		var mine := GSItemSettingsStore.entry(game, content_id)
		if not mine["dirty"]:
			return
		var res: Dictionary = await API.post(menu, PATH, {
			"game": game, "content_id": content_id, "values": mine["values"],
			"enabled": mine["enabled"], "version": mine["version"],
		})
		if res["ok"]:
			GSItemSettingsStore.mark_synced(game, content_id, mine, API.number_of(res["data"], "version", mine["version"]))
			return
		if not is_instance_valid(host) or not host.is_inside_tree():
			return
		# A newer version on the account is the one refusal worth another go: the change here is
		# the later one, so it goes again on top of it.
		var got: Dictionary = await API.fetch(host, menu, PATH, {"game": game})
		if not got["ok"]:
			return
		var version := -1
		for row in API.rows_of(got["data"], "items"):
			if API.string_of(row, "content_id") == content_id:
				version = API.number_of(row, "version")
		if version < 0 or version == mine["version"]:
			return
		GSItemSettingsStore.mark_synced(game, content_id, {}, version)
