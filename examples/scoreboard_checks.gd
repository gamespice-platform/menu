extends RefCounted

const Selftest := preload("res://examples/menu_selftest.gd")

## The Tab scoreboard, run from menu_selftest.

## Anything shaped like GameSpice Server's GSClientLink, for the board's feed.
class FakeLink extends RefCounted:
	signal scoreboard_received(snapshot: Dictionary)
	var asked: Array = []
	var scoreboard: Dictionary = {}

	func want_scoreboard(open: bool) -> bool:
		asked.append(open)
		return true

static func run(host: Selftest) -> void:
	host._section("The scoreboard: held, themed, and the game's to change")

	host._check(GSMenuScoreboard.duration(245) == "4:05" and GSMenuScoreboard.duration(3729) == "1:02:09"
		and GSMenuScoreboard.duration(-1) == "-", "time connected reads as a clock")

	var menu := host._menu()
	menu.bindings.add(&"test_scores", &"bind_scores", "Scoreboard", "Tab", "Interface")
	menu.bindings.add_to_schema(menu.settings.schema)
	menu.bindings.apply_all(menu.settings)
	menu.scoreboard_action = &"test_scores"
	var board := menu.scoreboard
	var link := FakeLink.new()
	board.feed_from(link)

	await _held(host, menu, board, link)
	_focus_lost(host, menu, board)
	await _custom(host, board, link)
	await _hidden(host, menu, board)
	await _choices(host, menu, board)
	_persisted(host, board)

	var _e := menu.handle_event(host._key(KEY_ESCAPE))
	host._check(menu.is_open() and not board.is_open(), "Escape while it is held opens the menu instead")
	var _c := menu.handle_event(host._key(KEY_ESCAPE))

	var _t := menu.cycle_theme()
	host._check(board.kit == menu.kit, "and a theme change reaches it")
	host._free_menu(menu)
	await host.get_tree().process_frame


static func _held(host: Selftest, menu: GSMenu, board: GSMenuScoreboard, link: FakeLink) -> void:
	var tab := host._key(KEY_TAB)
	host._check(menu.handle_event(tab) and board.is_open(), "Tab held shows it")
	host._check(not menu.any_open(), "and it is not an overlay: the player keeps moving and the pointer stays")
	host._check(link.asked == [true], "the server is told to start sending")
	link.scoreboard_received.emit(host._snapshot())
	await host.get_tree().process_frame

	var texts := host._texts(board)
	host._check(texts.has("Test Server") and texts.any(func(t: String) -> bool: return t.contains("dm_yard") and t.contains("Time left 4:12")),
		"the server's name, its map and the round's own facts")
	host._check(texts.has("4 / 16 players"), "and how full it is")
	host._check(board.find_child("Team_1", true, false) != null and board.find_child("Team_2", true, false) != null,
		"a block per team")
	var red := board.find_child("Team_1", true, false)
	var red_names: Array = host._texts(red).filter(func(t: String) -> bool: return t == "ada" or t == "bea")
	host._check(red_names == ["bea", "ada"], "each ordered by score, best first")
	host._check(texts.has("1:02:09") and texts.has("4:05") and texts.has("-"), "time connected and an unknown ping")
	var spect := board.find_child("Spectators", true, false) as Label
	host._check(spect != null and spect.text.contains("dot"), "a player on no team is listed as spectating")
	var you_label: Label = null
	for l in board.find_children("*", "Label", true, false):
		if (l as Label).text == "cy":
			you_label = l
	host._check(you_label != null and you_label.get_theme_color(&"font_color") == menu.kit.palette.accent, "this player is picked out")
	host._check(board.ping_colour(30) == menu.kit.palette.hud_ahead and board.ping_colour(250) == menu.kit.palette.danger,
		"ping is coloured by how bad it is")
	var again := host._snapshot()
	for pl in again.get("players", []):
		(pl as Dictionary)["score"] = int((pl as Dictionary).get("score", 0)) + 1
	link.scoreboard_received.emit(again)
	await host.get_tree().process_frame
	var kept := board.find_children("*", "Label", true, false).filter(func(l: Label) -> bool: return l.text == "cy")
	host._check(board.reuse_rows and is_instance_valid(you_label) and kept == [you_label]
		and you_label.get_theme_color(&"font_color") == menu.kit.palette.accent,
		"a score change refills the rows already drawn rather than building new ones")

	var released := InputEventKey.new()
	released.physical_keycode = KEY_TAB
	released.keycode = KEY_TAB
	released.pressed = false
	host._check(menu.handle_event(released) and not board.is_open(), "letting go of Tab hides it")
	host._check(link.asked == [true, false], "and stops the server sending")


## No release event follows an alt-tab, so the focus notification is all the menu gets.
static func _focus_lost(host: Selftest, menu: GSMenu, board: GSMenuScoreboard) -> void:
	for what: int in [Node.NOTIFICATION_APPLICATION_FOCUS_OUT, Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		var _d := menu.handle_event(host._key(KEY_TAB))
		menu.propagate_notification(what)
		host._check(not board.is_open(), "a held board goes when the window loses focus (%d)" % what)

	board.open()
	var _again := menu.handle_event(host._key(KEY_TAB))
	menu.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	host._check(board.is_open(), "a board the game put up itself stays")
	board.close()

	var _k := menu.handle_event(host._key(KEY_TAB))
	var cursor: Node = board.get(&"_cursor")
	cursor.add_to_group(&"gs_pointer_modal")
	menu.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	host._check(board.is_open() and board.is_sticky(), "and so does one kept up with a right-click")
	board.close()


static func _custom(host: Selftest, board: GSMenuScoreboard, link: FakeLink) -> void:
	board.add_column({"key": &"kills", "title": "K", "kind": GSMenuScoreboard.KIND_NUMBER}, &"score")
	board.add_column({"key": &"rank", "title": "Rank", "kind": GSMenuScoreboard.KIND_CUSTOM,
		"build": func(kit: GSMenuKit, row: Dictionary) -> Control: return kit.label("#%d" % int(row.get("rank", 0)))})
	board.decorate = func(row: Dictionary) -> void:
		row["kills"] = int(row.get("score", 0)) / 5
		row["rank"] = 9
	host._check(board.columns.map(func(c: Dictionary) -> StringName: return c["key"]) == [&"avatar", &"name", &"kills", &"score", &"seconds", &"ping", &"rank"],
		"a game adds its own columns where it wants them")
	board.open()
	await host.get_tree().process_frame
	var texts := host._texts(board)
	host._check(texts.has("#9") and texts.has("5"), "drawn from its own decoration and its own builder")
	board.close()
	board.prepare = func(snap: Dictionary) -> void:
		snap["teams"] = []
		snap["header"] = {"Course": "Ice Works"}
	board.open()
	await host.get_tree().process_frame
	texts = host._texts(board)
	host._check(board.find_child("Team_1", true, false) == null and texts.any(func(t: String) -> bool: return t.contains("Course Ice Works"))
		and (board.snapshot.get("teams", []) as Array).size() == 2,
		"the client can rewrite what is drawn without touching what the server sent")
	board.close()
	board.prepare_shallow = true
	var seen_rows: Array = []
	board.prepare = func(snap: Dictionary) -> void:
		snap["mark"] = true
		snap["players"] = (snap["players"] as Array).slice(0, 1)
		seen_rows.append(snap)
	var kept_rows: Array = board.snapshot.get("players", [])
	var drawn := board.drawn_snapshot()
	host._check(not seen_rows.is_empty() and (board.snapshot.get("players", []) as Array) == kept_rows and (drawn["players"] as Array).size() == 1
		and kept_rows.size() > 1 and not board.snapshot.has("mark") and (drawn["players"] as Array)[0] == kept_rows[0],
		"prepare_shallow: prepare replaces top-level keys of a copy and the feed's snapshot and rows stay as they were")
	board.prepare_shallow = false
	board.prepare = Callable()

	board.source = func() -> Dictionary:
		return {"players": [{"id": "me", "name": "Solo", "score": 3, "seconds": 30, "ping": -1}], "you": "me"}
	board.build_row = func(kit: GSMenuKit, row: Dictionary, _cols: Array) -> Control:
		return kit.label("ROW %s" % row["name"])
	board.open()
	await host.get_tree().process_frame
	texts = host._texts(board)
	host._check(texts.has("ROW Solo") and texts.has("Scoreboard"), "offline, the game's own snapshot and its own rows")
	link.scoreboard_received.emit(host._snapshot())
	host._check(board.rows().size() == 1, "and a source wins over the feed")


static func _hidden(host: Selftest, menu: GSMenu, board: GSMenuScoreboard) -> void:
	# --- Columns a player hides ---
	board.build_row = Callable()
	board.source = func() -> Dictionary:
		return {"players": [{"id": "me", "name": "Solo", "score": 3, "seconds": 30, "ping": 77, "kills": 9, "rank": 4}], "you": "me"}
	board.add_column({"key": &"best", "title": "Best", "kind": GSMenuScoreboard.KIND_NUMBER, "hidden": true}, &"ping")
	board.open()
	await host.get_tree().process_frame
	var texts := host._texts(board)
	host._check(not (texts.has("Best") or texts.has("Best".to_upper())) and (texts.has("Ping") or texts.has("Ping".to_upper())) and (texts.has("Score") or texts.has("Score".to_upper())), "a column the game starts hidden is not drawn")
	menu.open(&"general")
	await host.get_tree().process_frame
	host._check(host._row_control(menu, "scoreboard_col_ping") != null and host._row_control(menu, "scoreboard_col_best") != null
		and host._row_control(menu, "scoreboard_col_kills") != null,
		"Settings lists the live board's columns, the game's own included")
	host._check(host._row_control(menu, "scoreboard_col_name") == null and host._row_control(menu, "scoreboard_col_avatar") == null,
		"but neither the required name nor an untitled column")
	var titles := menu.screen.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	host._check((titles.has("Ping") or titles.has("Ping".to_upper())) and (titles.has("Time") or titles.has("Time".to_upper())) and (titles.has("Best") or titles.has("Best".to_upper())), "by the titles the board draws")
	menu.close()
	# Opening the menu puts a held board away; hold it again.
	board.open()


static func _choices(host: Selftest, menu: GSMenu, board: GSMenuScoreboard) -> void:
	var ping_off := menu.settings.set_value(GSMenuScoreboard.SETTING, "ping,seconds")
	await host.get_tree().process_frame
	var texts := host._texts(board)
	host._check(ping_off.ok and not (texts.has("Ping") or texts.has("Ping".to_upper())) and not texts.has("77") and not (texts.has("Time") or texts.has("Time".to_upper())) and not texts.has("0:30"),
		"a setting change redraws the open board: titles and rows lose the column")
	host._check((texts.has("Score") or texts.has("Score".to_upper())) and (texts.has("Player") or texts.has("Player".to_upper())) and texts.has("3") and texts.has("Solo") and (texts.has("K") or texts.has("K".to_upper())),
		"and the rest still lays out")
	host._check(board.visible_columns().size() == board.columns.size() - 3, "visible_columns is the subset (ping, seconds, best)")

	var _nm := menu.settings.set_value(GSMenuScoreboard.SETTING, "name,score")
	await host.get_tree().process_frame
	texts = host._texts(board)
	host._check((texts.has("Player") or texts.has("Player".to_upper())) and texts.has("Solo") and not (texts.has("Score") or texts.has("Score".to_upper())), "the name column cannot be hidden")
	var _all := menu.settings.set_value(GSMenuScoreboard.SETTING, "avatar,name,score,seconds,ping,kills,rank,nonsense")
	await host.get_tree().process_frame
	host._check(board.visible_columns().size() == 1 and host._texts(board).has("Solo"), "any subset draws, an unknown key is ignored")

	var _show := menu.settings.set_value(GSMenuScoreboard.SETTING, "+best")
	await host.get_tree().process_frame
	texts = host._texts(board)
	host._check((texts.has("Best") or texts.has("Best".to_upper())) and (texts.has("Ping") or texts.has("Ping".to_upper())), "the player's choice overrides the game's default-hidden")
	var _toggle := menu.settings.set_value(GSMenuScoreboard.SETTING, "")
	menu.scoreboard_column_rows()[0].setter.call(false)
	host._check(GSMenuScoreboard.parse_choices(menu.settings.get_string(GSMenuScoreboard.SETTING, "")).size() == 1,
		"a Settings switch writes the setting")


static func _persisted(host: Selftest, board: GSMenuScoreboard) -> void:
	var req := GSMenuScoreboard.column_required({"key": &"score", "required": true})
	host._check(req and GSMenuScoreboard.column_required({"key": &"name"}) and not GSMenuScoreboard.column_required({"key": &"name", "required": false}),
		"required defaults on for the name column only")
	var rt := GSMenuScoreboard.parse_choices(GSMenuScoreboard.format_choices({&"ping": true, &"best": false}))
	host._check(rt == {&"ping": true, &"best": false}, "the stored text round-trips")

	# Persisted: a second manager over the same store sees the choice.
	var store := GSSettingsStoreMemory.new()
	var m1 := GSMenuStock.manager(host._schema(GSMenuStock.DEFAULT_GROUPS), "", &"menu_persist", &"", store)
	host.add_child(m1)
	var _s1 := m1.setup()
	var _w := m1.set_value(GSMenuScoreboard.SETTING, "ping,+best")
	var _f := m1.flush()
	var m2 := GSMenuStock.manager(host._schema(GSMenuStock.DEFAULT_GROUPS), "", &"menu_persist", &"", store)
	host.add_child(m2)
	var _s2 := m2.setup()
	host._check(m2.get_string(GSMenuScoreboard.SETTING, "") == "ping,+best", "the choice survives a restart")
	m1.queue_free()
	m2.queue_free()
	board.player_hidden = {}
	board.remove_column(&"best")
