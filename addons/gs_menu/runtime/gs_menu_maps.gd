class_name GSMenuMaps
extends RefCounted

## The map menu: M opens a picker of the game's maps (or courses, layouts, modes) and choosing one changes to it. Solo directly; on a server the SERVER decides. Example: docs/examples.md.
## Connected, this sends `/mapmenu` through the client link's chat and reads the `map_menu` notice (list, whether this player may change directly via `sv_map_menu_flag`, whether a vote can start); choosing sends `/mapmenu <id>`.
## Nothing here names GameSpice Server or GameSpice Vote; a row is `{id, name, mode, detail, thumbnail, current, tags}`.

const CHANNEL := "menu.maps"
const INFO := preload("gs_menu_map_info.gd")
## The start menu's downloader (GameSpice Game), looked up by name: it can fetch a pack map's picture.
const CONTENT_NODE := ^"GSStartContent"

## The notice topic the server answers on, and the command it answers.
const TOPIC := &"map_menu"
const COMMAND := "mapmenu"

## Solo: the map changed. [param result] is what the change returned.
signal changed(id: StringName, result: GSResult)

## A line for the player: a refusal, a vote started, a change made. Also drawn by
## [method GSMenu.toast] unless [member toast] is off.
signal said(text: String)

## `func() -> Array` of rows, for solo. Read every time M is pressed: a delivered map pack
## that arrives later is in the next list.
var rows_fn: Callable = Callable()

## `func(id: StringName) -> GSResult` (may await), for solo: change now.
var change_fn: Callable = Callable()

## `func(rows: Array) -> Array`, connected: the server's list with whatever this client can add to it, such as a
## hosted solo's maps not downloaded yet.
var server_rows_fn: Callable = Callable()

## `func(id: StringName) -> GSResult` (may await), connected: runs before a picked map is sent. A failure is said and
## nothing is sent.
var before_ask_fn: Callable = Callable()

## Whether M opens anything. A game whose server is the only judge (no solo world) still
## sets this; one with a single map leaves the menu unwired instead.
var enabled: bool = true

## The menu it draws in. Set by [method GSMenu.use_maps].
var menu: CanvasLayer = null  # a GSMenu (untyped: see gs_menu_huds.gd)

## What is asked when connected: anything with `send_chat(text)` and `notice_received`.
## Null looks up [member link_service] in [GSRegistry] when M is pressed.
var link: Object = null
var link_service: StringName = &"gs_client_link"

## The command prefix sent to the server. `/` is a command on every GameSpice Server by default
## (`chat_command_prefixes`), and a command line is never broadcast.
var command_prefix: String = "/"

## The Game modes tab (default: none). Rows in the list with `kind: "mode"` (or whose `mode` line equals [member mode_group]) go there, with whatever [member modes_fn] returns solo and a server notice's `modes`.
## A game that provides no modes shows no tab and the menu is one list as before.
var modes_fn: Callable = Callable()
var mode_group: String = ""

## `&"auto"` shows the tab when there are modes, `&"show"` always, `&"hide"` never. Set by `--menu-modes-tab=show|hide` after the game's `--`.
var modes_tab: StringName = &"auto"

## A mode picked on the Game modes tab is applied at once and closes the menu (the mode changes on this map). False: it is kept, the list returns to Maps, and the next map pick carries map and mode.
var apply_mode_now: bool = false

## The mode picked this session (its row id), empty until one is. Passed as the second argument of [member change_fn] when it takes two.
var mode: StringName = &""
## The tab showing: `&"maps"` or `&"modes"`.
var tab: StringName = TAB_MAPS

## A map with no banner and no thumbnail gets [method generated_banner], so every row has a picture of its own colour.
var generated_banners: bool = true

const TAB_MAPS := &"maps"
const TAB_MODES := &"modes"

## The picker's heading, and the word for one row ("maps", "courses", "layouts").
var title: String = "Change map"
var noun: String = "maps"

## Draw [signal said] lines as a toast on the menu's layer.
var toast: bool = true

## Seconds to wait for a server that never answers (one from before the map menu) before
## saying so.
var answer_timeout_sec: float = 4.0

## The last server answer: `{allowed, flag, vote, maps, where}`. For a suite and describe().
var last_offer: Dictionary = {}
## The last result line, solo or from the server.
var last_said: String = ""
## Whether the picker that is open (or was last) changes directly or starts a vote.
var direct: bool = true

var _map_rows: Array = []
var _mode_rows: Array = []
var _tabbed := false
var _waiting_since_msec: int = -1
## A long list arrives in parts (`part` of `parts`, a notice carries 8 KB): rows by part,
## until every one is here.
var _parts: Dictionary = {}
var _bound_link: Object = null
var _head := ""
var _instructions := ""


## Opens the menu: the solo list now, or asks the server and opens on its answer.
func open() -> void:
	if not enabled or menu == null:
		return
	var l := _link()
	if _connected(l):
		_ask(l, "")
		return
	if not rows_fn.is_valid():
		_say("This game has no map list.")
		return
	open_rows(rows_fn.call(), true, "solo")


## Opens the picker on [param rows]. [param allowed] false is the vote fallback: the heading
## and instructions say so, and choosing asks for a vote. Public so a game with its own wire
## for the list (or a suite) can open it.
func open_rows(rows: Array, allowed: bool, where: String = "", flag: String = "", vote: bool = true) -> void:
	if menu == null:
		return
	direct = allowed
	_split(rows)
	_tabbed = modes_tab == &"show" or (modes_tab != &"hide" and not _mode_rows.is_empty())
	tab = TAB_MAPS
	var items := _map_rows
	var p: GSMenuPicker = menu.picker
	p.noun = noun
	p.pick_closes = true
	p.footer_extra = Callable()
	if not p.sort_clicked.is_connected(cycle_sort):
		p.sort_clicked.connect(cycle_sort)
	var key: String = menu.bindings.key_for(menu.maps_action) if menu.bindings != null and not menu.bindings.row_for_action(menu.maps_action).is_empty() \
		else GSInputBinding.describe_action(menu.maps_action)
	var heading := title
	if allowed:
		p.instructions = "1–7 or click to change to it. 8 and 9 turn the page. 0, %s or Esc closes." % key
	elif vote:
		heading = "Vote for a map"
		p.instructions = "Changing the map here needs the '%s' permission. Choosing one nominates it and rocks the vote. 0, %s or Esc closes." % [flag, key]
	else:
		p.instructions = "Changing the map here needs the '%s' permission, and voting is off on this server." % flag
	if where != "":
		heading += " — " + where
	_head = heading
	_instructions = p.instructions
	menu.open_picker(sorted_items(items), heading, menu.maps_action, _chosen)
	p.sort_label = INFO.SORT_LABELS[INFO.sort]
	_draw_tab()


## Splits [param rows] into the Maps and Game modes lists, as picker items.
func _split(rows: Array) -> void:
	var maps_in: Array = []
	var modes_in: Array = []
	for r: Variant in rows:
		if r is Dictionary and _is_mode(r as Dictionary):
			modes_in.append(r)
		else:
			maps_in.append(r)
	if modes_fn.is_valid():
		var more: Variant = modes_fn.call()
		if more is Array:
			modes_in.append_array(more as Array)
	_map_rows = items_for(maps_in)
	_mode_rows = items_for(modes_in)
	for it: Variant in _mode_rows:
		if mode != &"" and str((it as Dictionary)["id"]) == String(mode):
			(it as Dictionary)["current"] = true
			(it as Dictionary)["tags"] = ["playing"]


func _is_mode(row: Dictionary) -> bool:
	if str(row.get("kind", "")) == "mode":
		return true
	return mode_group != "" and str(row.get("mode", "")).to_lower() == mode_group.to_lower()


## True when the menu shows the Maps and Game modes tabs now.
func has_tabs() -> bool:
	return _tabbed


## Switches to the other tab; false when there are none.
func toggle_tab() -> bool:
	if not _tabbed or menu == null or not menu.picker.is_open():
		return false
	show_tab(TAB_MAPS if tab == TAB_MODES else TAB_MODES)
	return true


func show_tab(id: StringName, to_current: bool = true) -> void:
	tab = id
	var p: GSMenuPicker = menu.picker
	p.items = _mode_rows if id == TAB_MODES else sorted_items(_map_rows)
	p.sort_label = "" if id == TAB_MODES else str(INFO.SORT_LABELS[INFO.sort])  # perf-lint: allow all once per menu draw
	p.page = 0
	for i in p.items.size() if to_current else 0:
		if bool((p.items[i] as Dictionary).get("current", false)):
			p.page = i / GSMenuPicker.PAGE_SIZE
			break
	p.pick_closes = id == TAB_MAPS or apply_mode_now
	p.noun = tr("modes") if id == TAB_MODES else noun
	_draw_tab()


func _draw_tab() -> void:
	var p: GSMenuPicker = menu.picker
	if not _tabbed:
		p.tabs = []
		p.tab = &""
		p.tab_key_text = ""
		p._rebuild()
		return
	if not p.tab_clicked.is_connected(show_tab):
		p.tab_clicked.connect(show_tab)
	p.tabs = [{"id": TAB_MAPS, "name": tr("Maps")}, {"id": TAB_MODES, "name": tr("Game modes")}]
	p.tab = tab
	p.tab_key_text = GSInputBinding.describe_action(menu.modes_action)
	p.instructions = _instructions if tab == TAB_MAPS else tr("Pick a game mode. It applies with the next map you choose.") if not apply_mode_now else tr("Pick a game mode; it changes on this map now.")
	p._rebuild()


## [param items] in the order the player chose.
func sorted_items(items: Array) -> Array:  # perf-lint: allow all once per menu draw
	return INFO.order(items, INFO.sort, func(item: Dictionary) -> Array: return [item.get("phase", ""), item.get("name", "")])  # perf-lint: allow all once per menu draw


## The next of the sort orders, shown at once.
func cycle_sort() -> void:
	INFO.sort = INFO.SORTS[(INFO.SORTS.find(INFO.sort) + 1) % INFO.SORTS.size()]
	show_tab(tab, false)


## `--menu-modes-tab=show|hide` after the game's `--` forces the tab on or off.
func read_command_line() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--menu-modes-tab="):
			var v := a.get_slice("=", 1)
			if v in ["show", "hide", "auto"]:
				modes_tab = StringName(v)


## Picker items from rows: the mode (or detail) as the second line, "playing" on the current one.
func items_for(rows: Array) -> Array:
	var out: Array = []
	for r: Variant in rows:
		if not (r is Dictionary):
			continue
		var row := r as Dictionary
		var id := str(row.get("id", ""))
		if id == "":
			continue
		var tags: Array = []
		var current := bool(row.get("current", false))
		if current:
			tags.append("playing")
		for t: Variant in row.get("tags", []):
			tags.append(str(t))
		var detail := str(row.get("mode", ""))
		var extra := str(row.get("detail", ""))
		if extra != "":
			detail = extra if detail == "" else "%s  ·  %s" % [detail, extra]
		var item := {"id": id, "name": str(row.get("name", id)), "tags": tags, "current": current, "detail": detail,
			"warn": bool(row.get("warn", false))}
		var mode_row := _is_mode(row)
		var phase := "" if mode_row else INFO.phase_of(id, row.get("phase", ""))
		if phase != "":
			item["phase"] = phase
		# A picture not read yet is decoded when its row is drawn (`fetch`): reading a few hundred maps' pictures
		# here held the first open for half a second.
		var later := not mode_row and not INFO.picture_is_read(id) and INFO.has_picture(id)
		var held: Texture2D = null if mode_row or later else INFO.picture(id)
		if row.get("thumbnail") != null and str(row.get("thumbnail")) != "":
			item["thumbnail"] = row["thumbnail"]
		# The game's own picture first: it is the one the start menu draws.
		if held != null:
			item["banner"] = held
		elif later:
			item["banner"] = generated_banner(id)
			item["fetch"] = INFO.picture.bind(id)
		elif row.get("banner") != null and str(row.get("banner")) != "":
			item["banner"] = row["banner"]
		elif generated_banners and not item.has("thumbnail"):
			item["banner"] = generated_banner(id)
			if not mode_row and _content() != null:
				item["fetch"] = _fetch_picture.bind(INFO.map_id(id))
		out.append(item)
	return out


func _content() -> Node:
	if menu == null or not menu.is_inside_tree():
		return null
	return menu.get_tree().root.get_node_or_null(CONTENT_NODE)  # perf-lint: allow all once per menu draw


## The picture in map [param id]'s published pack, as the start menu downloads it, or null.
func _fetch_picture(id: String) -> Texture2D:
	var content := _content()
	if content == null:
		return null
	for row: Dictionary in content.call(&"rows"):  # perf-lint: allow all once per menu draw
		if str(row.get("id", "")) == id:  # perf-lint: allow all once per menu draw
			return await content.call(&"picture", row)  # perf-lint: allow all once per menu draw
	return null


## A wide gradient keyed by [param id]: the same map is the same colour in every game and on every client.
static func generated_banner(id: String) -> Texture2D:
	var hue := float(hash(id) % 360) / 360.0
	var gradient := Gradient.new()
	gradient.set_color(0, Color.from_hsv(hue, 0.55, 0.42))
	gradient.set_color(1, Color.from_hsv(fmod(hue + 0.08, 1.0), 0.6, 0.18))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(0.0, 0.0)
	texture.fill_to = Vector2(1.0, 1.0)
	texture.width = 256
	texture.height = 64
	return texture


## A row was picked: change it solo, or ask the server.
func _chosen(id: StringName) -> void:
	var picked_mode := tab == TAB_MODES
	var with_mode := mode
	if picked_mode:
		mode = id
		for it: Variant in _mode_rows:
			var d := it as Dictionary
			d["current"] = str(d["id"]) == String(id)
		if not apply_mode_now:
			show_tab(TAB_MAPS)
			return
		with_mode = id
	var l := _link()
	if _connected(l):
		if before_ask_fn.is_valid() and not picked_mode:
			var ready: Variant = await before_ask_fn.call(id)  # perf-lint: allow dynamic_call once per menu pick
			if ready is GSResult and not (ready as GSResult).ok:
				_say((ready as GSResult).error.message)
				return
		_ask(l, String(id), String(with_mode) if not picked_mode and with_mode != &"" else "")
		return
	if not change_fn.is_valid():
		_say("This game cannot change the map.")
		return
	var res: Variant
	if change_fn.get_argument_count() >= 2:
		res = await change_fn.call(id, with_mode)
	else:
		res = await change_fn.call(id)
	var result: GSResult = res if res is GSResult else GSResult.success(id)
	changed.emit(id, result)
	if result.ok:
		GSLog.info(CHANNEL, "map changed from the menu", {"map": String(id)})
	else:
		_say(result.error.message)


func _ask(l: Object, id: String, with_mode: String = "") -> void:
	_bind(l)
	_waiting_since_msec = Time.get_ticks_msec()
	var tail := (" " + id) if id != "" else ""
	if with_mode != "" and id != "":
		tail += " " + with_mode
	l.call(&"send_chat", "%s%s%s" % [command_prefix, COMMAND, tail])
	if menu != null and menu.is_inside_tree() and answer_timeout_sec > 0.0:
		var asked := _waiting_since_msec
		menu.get_tree().create_timer(answer_timeout_sec).timeout.connect(func() -> void:
			if _waiting_since_msec != asked:
				return
			_waiting_since_msec = -1
			if not stalled(asked, Time.get_ticks_msec()):
				_say("The server did not answer. Type !rtv to vote for another map."))


## True when the client itself was not running between the ask and [param now_msec]: a map change
## freezes it for seconds, and the timer then fires before the answer queued meanwhile is read.
## The silence says nothing about the server, so no "did not answer" toast.
func stalled(asked_msec: int, now_msec: int) -> bool:
	return now_msec - asked_msec > int(answer_timeout_sec * 2000.0)


func _bind(l: Object) -> void:
	if l == _bound_link or not l.has_signal(&"notice_received"):
		return
	if _bound_link != null and is_instance_valid(_bound_link) and _bound_link.is_connected(&"notice_received", _on_notice):
		_bound_link.disconnect(&"notice_received", _on_notice)
	l.connect(&"notice_received", _on_notice)
	_bound_link = l


## A notice from the server. Only the `map_menu` topic is this file's.
func _on_notice(notice: Object) -> void:
	if notice == null or StringName(str(notice.get("topic"))) != TOPIC:
		return
	var data: Variant = notice.get("data")
	if data is Dictionary:
		receive(data as Dictionary)


## The server's answer, as the notice's data. Public for a game with its own wire and for the
## suite: `{maps: [...], allowed, flag, vote, where}` opens the picker, put back together first
## when it came in `part`s of `parts`; `{result: {ok, text}}` is the outcome of a choice.
func receive(data: Dictionary) -> void:
	if data.has("maps") and int(data.get("parts", 1)) > 1:
		var parts := int(data["parts"])
		if int(data.get("part", 1)) == 1:
			_parts.clear()
		_parts[int(data.get("part", 1))] = data["maps"] if data["maps"] is Array else []
		if _parts.size() < parts:
			return
		var whole: Array = []
		for i in range(1, parts + 1):
			whole.append_array(_parts.get(i, []))
		_parts.clear()
		data = data.duplicate()
		data["maps"] = whole
	_waiting_since_msec = -1
	if data.has("maps"):
		last_offer = data.duplicate(true)
		var allowed := bool(data.get("allowed", false))
		var vote := bool(data.get("vote", false))
		var flag := str(data.get("flag", ""))
		if not allowed and not vote:
			_say("Changing the map here needs the '%s' permission, and voting is off." % flag)
			return
		var rows: Array = data["maps"] if data["maps"] is Array else []
		if data.get("modes") is Array:
			rows = rows.duplicate()
			for m: Variant in data["modes"]:
				if m is Dictionary:
					var md := (m as Dictionary).duplicate()
					md["kind"] = "mode"
					rows.append(md)
		if server_rows_fn.is_valid():
			rows = server_rows_fn.call(rows)  # perf-lint: allow dynamic_call once per server answer
		if rows.is_empty():
			_say("The server has no other map to offer.")
			return
		open_rows(rows, allowed, str(data.get("where", "this server")), flag, vote)
	else:
		# "pending" is GameSpice Vote's "the change started": the result follows only after every peer's
		# download and the host's build, so this is what the player sees meanwhile, never "did not answer".
		var reply: Variant = data.get("result", data.get("pending"))
		if reply is Dictionary:
			_say(str((reply as Dictionary).get("text", "")))


func _say(text: String) -> void:
	if text == "":
		return
	last_said = text
	said.emit(text)
	if toast and menu != null:
		menu.toast(text)


func _link() -> Object:
	if link != null and is_instance_valid(link):
		return link
	if link_service == &"":
		return null
	return GSRegistry.get_node_service(link_service)


## Connected to a server: the server is asked. Anything else is solo.
static func _connected(l: Object) -> bool:
	if l == null or not is_instance_valid(l) or not l.has_method(&"send_chat"):
		return false
	return not l.has_method(&"is_connected_to_server") or bool(l.call(&"is_connected_to_server"))


func is_online() -> bool:
	return _connected(_link())


func describe() -> Dictionary:
	return {
		"enabled": enabled, "solo_rows": rows_fn.is_valid(), "solo_change": change_fn.is_valid(),
		"online": is_online(), "direct": direct, "tabs": _tabbed, "tab": String(tab), "mode": String(mode), "last_said": last_said,
		"offer": {"allowed": last_offer.get("allowed", null), "flag": last_offer.get("flag", ""),
			"maps": (last_offer.get("maps", []) as Array).size() if last_offer.get("maps") is Array else 0},
	}
