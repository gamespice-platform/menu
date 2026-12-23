class_name GSMenuScoreboard
extends Control

## The scoreboard a player holds Tab for: the server, the teams, and a row per player (name, score, time, ping) plus the game's columns. Example: docs/examples.md.
## A snapshot in, a picture out: one dictionary (GameSpice Server's `scoreboard_snapshot` shape) feeds server, game and offline numbers through the same code. [member columns], [member decorate], [member group_by], [member sort_by] and the `build_*` callables customise it; `scoreboard_hidden` lets a player hide columns.
## Held, not opened: it never takes the mouse or keyboard, so it is not one of [GSMenu]'s overlays. [method feed_from] takes anything with `want_scoreboard(open)` and a `scoreboard_received` signal.

const CHANNEL := "menu.scoreboard"

## The stock setting holding the player's column choices. See [method parse_choices].
const SETTING := &"scoreboard_hidden"

signal opened()
signal closed()

## How a column's value is drawn.
const KIND_TEXT := &"text"
const KIND_NUMBER := &"number"
## Milliseconds, coloured by how bad they are; -1 is "-".
const KIND_PING := &"ping"
## Seconds, as 4:05 or 1:02:09.
const KIND_DURATION := &"duration"
## A Texture2D in the row; nothing when there is none.
const KIND_AVATAR := &"avatar"
## `build: func(kit, row) -> Control`.
const KIND_CUSTOM := &"custom"

## Inside a row, each side: room for the highlight's outline, which a number set flush
## right otherwise touches.
const ROW_PAD := 8

## The most of the view's height the panel takes; past it the rows scroll.
const MAX_HEIGHT_FRACTION := 0.8

## Narrowest a flowed column may be, in pixels, before [member flow_columns] stops adding columns.
const FLOW_COLUMN_WIDTH := 460.0

var kit: GSMenuKit = null

## Columns a list too tall for the panel flows into, side by side, before it scrolls: the most columns, `0` as many as the width has room for ([constant FLOW_COLUMN_WIDTH] each), `1` never flows.
var flow_columns: int = 0

var columns: Array[Dictionary] = default_columns()

## `func() -> Dictionary`: a snapshot to draw, asked for on open and every
## [member refresh_sec]. Wins over a feed when set — for offline play, or a game whose board
## is entirely its own numbers.
var source: Callable = Callable()

## `func(row: Dictionary) -> void`: edits each row before it is drawn.
var decorate: Callable = Callable()

## `func(snapshot: Dictionary) -> void`: edits the snapshot itself before it is drawn — teams
## and a header the client knows and the server did not send, rows for players that are not
## sessions. Given a copy, so the feed's own is never changed.
var prepare: Callable = Callable()

## Gives [member prepare] a copy of the snapshot's top level only (its rows and teams are the feed's own, shared): the deep copy
## of every row each redraw is what grows with the roster. Right when prepare replaces keys (`snap["players"] = rows`) and
## never edits a row or team in place; off (the default) copies deeply.
var prepare_shallow: bool = false

## The row field rows are grouped into teams by. Empty draws one list.
var group_by: StringName = &"team"

## The row field rows are ordered by, highest first, then by name.
var sort_by: StringName = &"score"

## `func(a: Dictionary, b: Dictionary) -> bool`, when one field is not enough.
var sort_with: Callable = Callable()

## Overrides, each given the kit: `func(kit, snapshot) -> Control`,
## `func(kit, team: Dictionary, rows: Array) -> Control`, `func(kit, row, columns) -> Control`. A team header's `rows` is reused by the next team: copy it to keep it.
var build_header: Callable = Callable()
var build_team_header: Callable = Callable()
var build_row: Callable = Callable()

## Used when the snapshot names no server: the game, offline.
var title_text: String = "Scoreboard"

## Two teams side by side, as the team shooters draw them, when there is room. Off stacks
## them.
var side_by_side: bool = true

## Seconds between redraws while it is held.
var refresh_sec: float = 0.5

## Refills the rows already drawn on a redraw instead of building every one again; off builds each row new (the older path).
## Only the stock rows are kept: a game's [member build_row] is always called.
var reuse_rows: bool = true

## Writes a changed snapshot into the board on screen while its shape holds ([GSMenuScoreboardUpdate]); off rebuilds it each time. Needs [member reuse_rows].
var update_in_place: bool = true

## The words under the rows for players on no team when there are teams.
var spectators_title: String = "Spectating"

var snapshot: Dictionary = {}
var _cursor: Node = (load("res://addons/gs_menu/ui/gs_menu_scoreboard_cursor.gd") as GDScript).new() # Never preloaded: its script says why.
## What clicking a row does while the board is sticky.
var players := GSMenuScoreboardPlayers.new(self)

## What the player chose, by column key: true hides it, false shows it even when the game's column says `"hidden": true`.
## Keyed by column key, not position or title, so a game that reorders or retitles columns keeps every choice.
var player_hidden: Dictionary = {}

## Shown after a bot's name.
const BOT_TAG := "  BOT"
const SPECTATORS_GAP := ":  "
## A column with no format and no kind: [method format_value] then reads a value as str() does.
const _PLAIN := {}

var _feed: Object = null
var _frame: GSMenuScoreboardFrame = null
var _flow: GSMenuScoreboardFlow = null
var _update := GSMenuScoreboardUpdate.new()
var _head: VBoxContainer = null
var _body: VBoxContainer = null
var _since := 0.0
var _built := false
var _drawn_sig := 0
var _live_rows: Array[PanelContainer] = []
var _row_pool: Array[PanelContainer] = []
var _pool_sig := 0
# Reused by every redraw, which runs on the refresh timer while the board is held: cleared, never allocated.
var _placed: Array[bool] = []
var _blocks: Array[Control] = []
var _members: Array = []
var _names := PackedStringArray()
var _lists: Array[VBoxContainer] = []


## Avatar, name, score, time connected and ping. What every game starts from.
static func default_columns() -> Array[Dictionary]:
	return [
		{"key": &"avatar", "kind": KIND_AVATAR, "width": 0.0},
		{"key": &"name", "title": "Player", "width": 3.0},
		{"key": &"score", "title": "Score", "kind": KIND_NUMBER},
		{"key": &"seconds", "title": "Time", "kind": KIND_DURATION},
		{"key": &"ping", "title": "Ping", "kind": KIND_PING},
	]


var _look: GSMenuScoreboardLook = null


func _ready() -> void:
	if kit == null:
		kit = GSMenuKit.new()
	GSMenuKit.fill_parent(self)
	# Held over a live game: it must never take a click or a key.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_build()
	add_child(_cursor)


func restyle(new_kit: GSMenuKit) -> void:
	kit = new_kit
	_look = GSMenuScoreboardLook.new(new_kit)
	if not _built:
		return
	_live_rows.clear()
	_row_pool.clear()
	_update.reset()
	remove_child(_cursor)
	GSMenuKit.clear(self)
	add_child(_cursor)
	_build()
	if visible:
		redraw()


func _build() -> void:
	_look = GSMenuScoreboardLook.new(kit)
	theme = kit.theme()
	_frame = GSMenuScoreboardFrame.new(kit)
	_flow = GSMenuScoreboardFlow.new(kit)
	_head = _frame.head
	_body = _frame.body
	add_child(_frame)
	_built = true


## Sizes the window to the view now; the frame also does on every resize.
func _fit() -> void:
	if _frame != null:
		_frame.fit()


## Adds [param column] before the column keyed [param before], or at the end. A column with
## the same key is replaced in place.
func add_column(column: Dictionary, before: StringName = &"") -> void:
	for i in range(columns.size()):
		if columns[i].get("key") == column.get("key"):
			columns[i] = column
			return
	for i in range(columns.size()):
		if columns[i].get("key") == before:
			columns.insert(i, column)
			return
	columns.append(column)


func remove_column(key: StringName) -> bool:
	for i in range(columns.size()):
		if columns[i].get("key") == key:
			columns.remove_at(i)
			return true
	return false


## Whether the column keyed [param key] is hidden now: the player's choice if they made one,
## else the column's own `"hidden"`; never a required column. An unknown key is not hidden.
func column_hidden(column: Dictionary) -> bool:
	if column_required(column):
		return false
	var key := StringName(str(column.get("key", "")))
	if player_hidden.has(key):
		return bool(player_hidden[key])
	return bool(column.get("hidden", false))


## True for a column the player may not hide: `"required": true`, and by default the name
## (a board with no names tells nobody anything).
static func column_required(column: Dictionary) -> bool:
	return bool(column.get("required", str(column.get("key", "")) == "name"))


## The columns that are drawn, in order. Titles, rows and a game's `build_row` all use this,
## so any subset lays out the same way.
func visible_columns() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c: Dictionary in columns:
		if not column_hidden(c):
			out.append(c)
	return out


## The columns a player is offered a switch for: titled and not required.
func optional_columns() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c: Dictionary in columns:
		if not column_required(c) and str(c.get("title", "")) != "":
			out.append(c)
	return out


## Hides or shows the column keyed [param key] by the player's choice, redrawing an open board.
func set_column_hidden(key: StringName, hide: bool) -> void:
	player_hidden[key] = hide
	_changed_columns()


## The `scoreboard_hidden` setting's text: `ping,seconds` hides those; `+best` shows `best`
## though the game hides it. Tokens rather than a bare list so "the player chose to show it"
## survives, which a plain hidden set could not say.
static func parse_choices(text: String) -> Dictionary:
	var out := {}
	for token in text.split(",", false):
		var t := token.strip_edges()
		if t.begins_with("+"):
			if t.length() > 1:
				out[StringName(t.substr(1))] = false
		elif t != "":
			out[StringName(t)] = true
	return out


static func format_choices(choices: Dictionary) -> String:
	var parts := PackedStringArray()
	var keys := choices.keys()
	keys.sort()
	for k in keys:
		parts.append(str(k) if bool(choices[k]) else "+" + str(k))
	return ",".join(parts)


## Reads the `scoreboard_hidden` setting and redraws if it changed. A schema without it
## leaves every column to the game.
func read_settings(settings: GSSettingsManager) -> void:
	var text := ""
	if settings != null and settings.schema != null and settings.schema.has(SETTING):
		text = settings.get_string(SETTING, "")
	var parsed := parse_choices(text)
	if parsed == player_hidden:
		return
	player_hidden = parsed
	_changed_columns()


func _changed_columns() -> void:
	GSLog.debug(CHANNEL, "columns changed", {"hidden": ",".join(hidden_keys())})
	if visible:
		redraw()


func hidden_keys() -> PackedStringArray:
	var out := PackedStringArray()
	for c: Dictionary in columns:
		if column_hidden(c):
			out.append(str(c.get("key", "")))
	return out


## Draws the server's roster: [param link] is told when the board opens and closes and its
## `scoreboard_received` is drawn. GameSpice Server's `GSClientLink`, or anything shaped like it.
func feed_from(link: Object) -> void:
	if _feed != null and _feed.has_signal(&"scoreboard_received") \
			and _feed.is_connected(&"scoreboard_received", show_snapshot):
		_feed.disconnect(&"scoreboard_received", show_snapshot)
	_feed = link
	if link != null and link.has_signal(&"scoreboard_received"):
		link.connect(&"scoreboard_received", show_snapshot)


## Draws [param snap] now, if held; otherwise keeps it for the next hold.
func show_snapshot(snap: Dictionary) -> void:
	if source.is_valid():
		return
	snapshot = snap
	if visible:
		redraw()


func is_sticky() -> bool:
	return _cursor.is_in_group(&"gs_pointer_modal")


func open() -> void:
	if visible:
		if is_sticky(): close() # The key again puts away a board a right-click kept up.
		return
	visible = true
	if _feed != null and _feed.has_method(&"want_scoreboard"):
		var _asked: Variant = _feed.call(&"want_scoreboard", true)
		var last: Variant = _feed.get(&"scoreboard")
		if last is Dictionary and not (last as Dictionary).is_empty() and not source.is_valid():
			snapshot = last
	_pull()
	redraw()
	opened.emit()


func close() -> void:
	if not visible:
		return
	visible = false
	if is_sticky(): _cursor.call(&"release")
	if _feed != null and _feed.has_method(&"want_scoreboard"):
		var _told: Variant = _feed.call(&"want_scoreboard", false)
	closed.emit()


## The hold key was let go: closes the board unless a right-click made it sticky.
func release() -> void:
	if not is_sticky(): close()


func is_open() -> bool:
	return visible


func _process(delta: float) -> void:
	if not visible or not source.is_valid():
		return
	_since += delta
	if _since >= refresh_sec:
		_since = 0.0
		_pull()
		redraw()


func _pull() -> void:
	if source.is_valid():
		var snap: Variant = source.call()
		if snap is Dictionary:
			snapshot = snap


## The snapshot as it is drawn: after [member prepare].
func drawn_snapshot() -> Dictionary:
	if not prepare.is_valid():
		return snapshot
	var copy := snapshot.duplicate(not prepare_shallow)
	prepare.call(copy)
	return copy


## The rows, decorated and sorted, as they will be drawn. Public so a suite can read them.
func rows(snap: Variant = null) -> Array:
	var from: Dictionary = snap if snap is Dictionary else drawn_snapshot()
	var out: Array = []
	var you: Variant = from.get("you", null)
	for raw in (from.get("players", []) as Array):
		if not (raw is Dictionary):
			continue
		var row := (raw as Dictionary).duplicate()
		if not row.has("you"):
			row["you"] = you != null and str(row.get("id", "")) == str(you)
		if decorate.is_valid():
			decorate.call(row)
		out.append(row)
	out.sort_custom(_before)
	return out


func _before(a: Dictionary, b: Dictionary) -> bool:
	if sort_with.is_valid():
		return bool(sort_with.call(a, b))
	var sa: Variant = a.get(sort_by, 0)
	var sb: Variant = b.get(sort_by, 0)
	if (sa is int or sa is float) and (sb is int or sb is float) and float(sa) != float(sb):
		return float(sa) > float(sb)
	return str(a.get("name", "")).naturalnocasecmp_to(str(b.get("name", ""))) < 0


func teams(snap: Variant = null) -> Array:
	var from: Dictionary = snap if snap is Dictionary else drawn_snapshot()
	var out: Array = []
	for t in (from.get("teams", []) as Array):
		if t is Dictionary:
			out.append(t)
	return out


func _signature(snap: Dictionary) -> int:
	var keys := 0
	for c: Dictionary in visible_columns():
		keys = keys * 31 + hash(c.get("key", ""))
	return [snap.hash(), keys, group_by, sort_by, side_by_side, title_text, spectators_title, kit.get_instance_id(), player_hidden.hash()].hash()


func redraw() -> void:
	if not _built:
		return
	var snap := drawn_snapshot()
	# A held board is redrawn every refresh_sec; rebuilding ~300 nodes for an unchanged snapshot cost ~50 ms of script each time, so skip when nothing visible changed.
	var sig := _signature(snap)
	if sig == _drawn_sig and _body.get_child_count() > 0:
		return
	_drawn_sig = sig
	var all := rows(snap)
	var team_list := teams(snap)
	if _update.apply(self, snap, all, team_list):
		return
	_harvest_rows()
	GSMenuKit.clear(_body)
	_redraw_body(snap, all, team_list)
	# Rows nobody needed this time (a player left) are freed, so none outlive the board.
	for spare in _row_pool:
		spare.queue_free()
	_row_pool.clear()


func _draw_head(snap: Dictionary) -> void:  # perf-lint: allow untyped_array the snapshot is a plain dictionary
	var header: Control = build_header.call(kit, snap) if build_header.is_valid() else _header(snap)  # perf-lint: allow dynamic_call the game's hook, twice a second at most
	GSMenuKit.clear(_head)
	if header != null:
		_head.add_child(header)


func _team_head(team: Dictionary, members: Array) -> Control:  # perf-lint: allow untyped_array rows are plain dictionaries, as everywhere in the board
	return build_team_header.call(kit, team, members) if build_team_header.is_valid() else _flow.team_header(team, members)  # perf-lint: allow dynamic_call the game's hook, twice a second at most


func _spectators_text(names: PackedStringArray) -> String:
	var who := ", ".join(names)
	return spectators_title + SPECTATORS_GAP + who


func _redraw_body(snap: Dictionary, all: Array, team_list: Array) -> void:
	_lists.clear()
	_draw_head(snap)
	if team_list.is_empty() or group_by == &"":
		_body.add_child(_team_block({}, all))
		_flow_lists(1)
		return

	_placed.clear()
	_placed.resize(all.size())
	_blocks.clear()
	for t in team_list:
		_members.clear()
		var id: Variant = t.get("id", "")
		for i in range(all.size()):
			if _same_id(all[i].get(group_by, ""), id):
				_members.append(all[i])
				_placed[i] = true
		_blocks.append(_team_block(t, _members))
	_members.clear()

	if side_by_side and _blocks.size() == 2:
		var pair := HBoxContainer.new()
		pair.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pair.add_theme_constant_override(&"separation", 18)
		for b in _blocks:
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			pair.add_child(b)
		_body.add_child(pair)
	else:
		for b in _blocks:
			_body.add_child(b)
	_blocks.clear()
	_flow_lists(2 if side_by_side and _lists.size() == 2 else 1)

	_names.clear()
	for i in range(all.size()):
		if not _placed[i]:
			_names.append(_as_text(all[i].get("name", "?")))
	if not _names.is_empty():
		var line := kit.paragraph(_spectators_text(_names), kit.size_small, kit.palette.dim)
		line.name = "Spectators"
		_update.spectators = line
		_body.add_child(line)


## Whether a row's group value names team [param id]: what comparing their str() said (an int 1 and a String "1" match, an
## int 1 and a float 1.0 do not), without building either string in the usual case of two values of one type.
func _same_id(a: Variant, b: Variant) -> bool:
	var ta := typeof(a)
	var tb := typeof(b)
	if ta == tb:
		if ta == TYPE_FLOAT and a != b:
			return is_equal_approx(a, b) and String.num(a) == String.num(b)
		return a == b
	if (ta == TYPE_STRING or ta == TYPE_STRING_NAME) and (tb == TYPE_STRING or tb == TYPE_STRING_NAME):
		return a == b
	return _as_text(a) == _as_text(b)


## [param value] as str() writes it.
func _as_text(value: Variant) -> String:
	if value is String:
		return value
	return "<null>" if value == null else format_value(_PLAIN, value, _PLAIN)


func _header(snap: Dictionary) -> Control:
	var p := kit.palette
	var server: Dictionary = snap.get("server", {})
	var col := VBoxContainer.new()
	col.name = "Header"
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override(&"separation", 2)

	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var name := str(server.get("name", "")) if str(server.get("name", "")) != "" else title_text
	var bar := kit.header_bar()
	var title := kit.label(name, kit.size_small if bar else kit.size_title - 2, p.accent if bar else p.text, true)
	title.uppercase = bar
	title.name = "ServerName"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.clip_text = true
	line.add_child(title)
	var counts: String = GSMenuScoreboardFlow.count_text(snap, server)
	if counts != "":
		line.add_child(kit.label(counts, kit.size_small, p.muted))
	col.add_child(line)

	var facts := PackedStringArray()
	for key in ["game", "map"]:
		if str(server.get(key, "")) != "":
			facts.append(str(server[key]))
	var extra: Variant = snap.get("header", {})
	if extra is Dictionary:
		for k in (extra as Dictionary):
			# An empty key is a fact with no label: "Round 3: the buses got everybody".
			var v := str((extra as Dictionary)[k])
			facts.append(v if str(k) == "" else "%s %s" % [str(k), v])
	if not facts.is_empty():
		var sub := kit.label("  ·  ".join(facts), kit.size_small, p.dim if bar else p.accent)
		sub.name = "Facts"
		col.add_child(sub)
	if bar:
		col.add_child(HSeparator.new())
	return col


func _team_block(team: Dictionary, members: Array) -> Control:
	var block := VBoxContainer.new()
	block.mouse_filter = Control.MOUSE_FILTER_IGNORE
	block.add_theme_constant_override(&"separation", 2 if kit.dense() else 4)
	block.name = "Team_%s" % str(team.get("id", "all")) if not team.is_empty() else "Players"

	var head: Control = _team_head(team, members) if not team.is_empty() else null
	if head != null:
		block.add_child(head)
	_update.built(block, head)

	block.add_child(_column_titles())
	if kit.dense():
		block.add_child(HSeparator.new())
	var card := kit.card()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var list := VBoxContainer.new()
	list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list.add_theme_constant_override(&"separation", 0)
	card.add_child(list)
	block.add_child(card)
	_lists.append(list)
	if members.is_empty():
		list.add_child(kit.paragraph("Nobody yet.", kit.size_small, kit.palette.dim))
	for r in members:
		var drawn: Control = build_row.call(kit, r, visible_columns()) if build_row.is_valid() else _stock_row(r)
		if drawn != null:
			drawn.set_meta(&"gs_row", r)
			list.add_child(drawn)
	return block


## Flows tall lists into side-by-side columns (see [GSMenuScoreboardFlow]); nothing to measure outside the tree.
func _flow_lists(across: int) -> void:
	if is_inside_tree():
		_flow.flow(_lists, across, flow_columns, get_viewport_rect().size, _head.get_combined_minimum_size().y, _column_titles, MAX_HEIGHT_FRACTION, FLOW_COLUMN_WIDTH)


func _column_titles() -> Control:
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override(&"separation", 6 if kit.ghost() else 12)
	var pad := MarginContainer.new()
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The card's own margin plus a row's, so a title sits over its column's numbers.
	pad.add_theme_constant_override(&"margin_left", kit.card_pad_x() + ROW_PAD)
	pad.add_theme_constant_override(&"margin_right", kit.card_pad_x() + ROW_PAD)
	pad.add_child(line)
	for c: Dictionary in visible_columns():
		var l := kit.label(str(c.get("title", "")), kit.size_small - 1, kit.palette.dim, true)
		if kit.ghost():
			l.text = l.text.to_upper()
		_look.size_cell(l, c)
		line.add_child(l)
	return pad


func _row_box(you: bool, hot: bool = false) -> StyleBox:
	if _look == null:
		_look = GSMenuScoreboardLook.new(kit)
	return _look.row_box(you, hot)


func _row(row: Dictionary) -> Control:
	var you := bool(row.get("you", false))
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.set_meta(&"gs_you", you)
	panel.add_theme_stylebox_override(&"panel", _row_box(you))
	if kit.ghost():
		_look.wire_hover(panel)
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override(&"separation", 6 if kit.ghost() else 12)
	panel.add_child(line)
	for c: Dictionary in visible_columns():
		var cell := _cell(c, row)
		_look.size_cell(cell, c)
		line.add_child(cell)
	return panel


## Takes the drawn stock rows out of their lists before the lists are freed, so the next draw refills them.
func _harvest_rows() -> void:
	if not reuse_rows:
		_live_rows.clear()
		return
	var sig := _columns_sig()
	if sig != _pool_sig:
		_pool_sig = sig
		_live_rows.clear()
		return
	for panel in _live_rows:
		if not is_instance_valid(panel) or panel.is_queued_for_deletion():
			continue
		var parent := panel.get_parent()
		if parent != null:
			parent.remove_child(panel)
		_row_pool.append(panel)
	_live_rows.clear()
	# Popped from the back, so reversed: rows keep their places when the order holds.
	_row_pool.reverse()


func _columns_sig() -> int:
	var keys := kit.get_instance_id()
	for c: Dictionary in visible_columns():
		keys = keys * 31 + hash(c.get("key", "")) * 7 + hash(c.get("kind", KIND_TEXT))
	return keys


func _stock_row(row: Dictionary) -> Control:
	if not reuse_rows:
		return _row(row)
	var panel: PanelContainer = null
	if not _row_pool.is_empty():
		panel = _row_pool.pop_back()
		_update.refill(self, panel, row)
	else:
		panel = _row(row)
	_live_rows.append(panel)
	return panel


func _cell(column: Dictionary, row: Dictionary) -> Control:
	var key: StringName = column.get("key", &"")
	var kind := StringName(str(column.get("kind", KIND_TEXT)))
	var value: Variant = row.get(key, row.get(String(key), null))

	match kind:
		KIND_CUSTOM:
			var built: Variant = (column["build"] as Callable).call(kit, row) if column.get("build") is Callable else null
			return built if built is Control else Control.new()
		KIND_AVATAR:
			var holder := Control.new()
			holder.custom_minimum_size = Vector2(28, 28)
			if value is Texture2D:
				var pic := TextureRect.new()
				pic.texture = value
				pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				pic.custom_minimum_size = Vector2(28, 28)
				GSMenuKit.fill_parent(pic)
				holder.add_child(pic)
			return holder

	var l := kit.label(_cell_text(column, row), kit.body_size(), _cell_colour(column, row), key == &"name")
	if kit.ghost() and key != &"name":
		l.add_theme_font_override(&"font", kit.table_font())
	return l


func _cell_value(column: Dictionary, row: Dictionary) -> Variant:
	var key: StringName = column.get("key", &"")
	return row.get(key, row.get(String(key), null))


func _cell_text(column: Dictionary, row: Dictionary) -> String:
	var text := format_value(column, _cell_value(column, row), row)
	if column.get("key", &"") == &"name" and bool(row.get("bot", false)):
		text += BOT_TAG
	return text


func _cell_colour(column: Dictionary, row: Dictionary) -> Color:
	var key: StringName = column.get("key", &"")
	if StringName(column.get("kind", KIND_TEXT)) == KIND_PING:
		var value: Variant = _cell_value(column, row)
		return ping_colour(int(value) if value != null else -1)
	if key == &"name" and bool(row.get("you", false)):
		return kit.palette.accent
	return kit.palette.text


## The words a column shows for [param value]: its `format` Callable, or its kind's.
func format_value(column: Dictionary, value: Variant, row: Dictionary = {}) -> String:
	if column.get("format") is Callable:
		return str((column["format"] as Callable).call(value, row))
	match StringName(str(column.get("kind", KIND_TEXT))):
		KIND_PING:
			return "-" if value == null or int(value) < 0 else "%d" % int(value)
		KIND_DURATION:
			return duration(int(value) if value != null else -1)
		KIND_NUMBER:
			if value == null:
				return "-"
			return "%d" % int(value) if is_equal_approx(float(value), roundf(float(value))) else "%.1f" % float(value)
	return "" if value == null else str(value)


## 245 as "4:05", 3729 as "1:02:09", a negative as "-".
static func duration(seconds: int) -> String:
	if seconds < 0:
		return "-"
	var h := seconds / 3600
	var m := (seconds % 3600) / 60
	var s := seconds % 60
	return "%d:%02d:%02d" % [h, m, s] if h > 0 else "%d:%02d" % [m, s]


## Good, fine, poor, bad: the HUD's ahead colour, the text, the warning, the danger.
func ping_colour(ms: int) -> Color:
	var p := kit.palette
	if ms < 0:
		return p.dim
	if ms < 60:
		return p.hud_ahead
	if ms < 120:
		return p.text
	if ms < 200:
		return p.warn
	return p.danger


func describe() -> Dictionary:
	return {
		"open": visible, "columns": columns.size(), "hidden": hidden_keys(), "rows": (snapshot.get("players", []) as Array).size(),
		"teams": teams().size(), "fed": _feed != null, "source": source.is_valid(), "reuse_rows": reuse_rows, "rows_kept": _live_rows.size(),
	}
