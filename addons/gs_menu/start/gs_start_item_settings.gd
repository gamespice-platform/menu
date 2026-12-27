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


## The settings kept on this device become the signed-in account's own; another player's are set aside.
static func claim(menu: Object) -> void:
	var auth := API.auth_of(menu)
	if auth != null and auth.has_method(&"account_key"):
		GSItemSettingsStore.claim(str(auth.call(&"account_key")))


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


## Packs a server added to the Workshop list for this game: {content_id, title, settings}. The
## device's own entries, named and joined by [param data] (the `workshop/mine` answer, or {}).
static func joined(data: Dictionary, key: String) -> Array[Dictionary]:
	var at := {}
	var all := GSItemSettingsStore.entries(key)
	for id: String in all:
		var servers: Variant = (all[id] as Dictionary).get("servers")
		if servers is Dictionary and (servers["list"] as Array).any(func(s: Dictionary) -> bool: return s["from_server"]):
			at[id] = {"content_id": id, "title": id, "settings": null}
	for row in API.rows_of(data, "joined"):
		var id := API.string_of(row, "contentId")
		if id == "":
			continue
		var settings: Variant = settings_of(row, key)
		if settings != null or at.has(id):
			at[id] = {"content_id": id, "title": API.string_of(row, "name"), "settings": settings}
	for item in GSItemSettings.game_items():
		at.erase(item["content_id"])
	var out: Array[Dictionary] = []
	out.assign(at.values())
	return out


## A card titled [param title] holding the switch and settings of [param content_id]. [param host]
## outlives the card: it carries the request that sends a change.
static func card(host: Node, menu: Object, title: String, content_id: String, settings: Variant, default_on: bool = true) -> PanelContainer:
	claim(menu)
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
		claim(menu)
		var mine := GSItemSettingsStore.entry(game, content_id)
		if not mine["dirty"]:
			return
		var body := {"game": game, "content_id": content_id, "version": mine["version"]}
		for k: String in mine["touched"]:
			body[k] = mine[k]
		var res: Dictionary = await API.post(menu, PATH, body)
		if res["ok"]:
			GSItemSettingsStore.mark_synced(game, content_id, mine, API.number_of(res["data"], "version", mine["version"]))
			return
		# Not a Workshop item this account can see (a pack only a server has): kept here, not resent.
		if str(res).contains("not_found"):
			GSItemSettingsStore.mark_synced(game, content_id, mine, mine["version"])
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
