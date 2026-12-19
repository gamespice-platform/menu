extends "res://examples/menu_selftest_base.gd"

## The team menu and the workbench and avatar action keys, run from menu_selftest.


func _test_team_menu() -> void:
	_section("the team menu lists what the server sent, spectate last")
	var two := {"teams": [{"id": 1, "name": "Red", "colour": "e04040", "count": 2, "max": 0, "closed": "", "current": true},
		{"id": 2, "name": "Blue", "colour": "4060e0", "count": 1, "max": 0, "closed": "", "current": false}],
		"ffa": false, "spectating": false, "spectate_ok": true}
	var entries := GSMenuTeamScreen.entries_for(two)
	_check(entries.size() == 3 and entries[2]["id"] == "spectate", "two teams make two cards and a Spectate card at the end")
	_check(entries[0]["name"] == "Red" and entries[0]["current"] and entries[1]["count"] == 1, "names, current and live counts come from the data")
	var four: Dictionary = two.duplicate(true)
	for i in range(3, 5):
		four["teams"].append({"id": i, "name": "Team %d" % i, "colour": "", "count": 0, "max": 0, "closed": "", "current": false})
	four["teams"][0]["name"] = "Alpha"
	entries = GSMenuTeamScreen.entries_for(four)
	_check(entries.size() == 5 and entries[0]["name"] == "Alpha", "four teams make four cards, renamed through the data")
	var ffa := {"teams": [], "ffa": true, "spectating": false, "spectate_ok": true}
	entries = GSMenuTeamScreen.entries_for(ffa)
	_check(entries.size() == 2 and entries[0]["kind"] == "play" and entries[1]["kind"] == "spectate", "a free-for-all lists Play and Spectate only")
	ffa["spectating"] = true
	entries = GSMenuTeamScreen.entries_for(ffa)
	_check(entries[0]["closed"] == "" and entries[1]["current"], "while spectating, Play is open and Spectate is the current card")
	ffa["spectate_ok"] = false
	_check(GSMenuTeamScreen.entries_for(ffa).size() == 1, "a server that turns spectate off drops that card")
	var screen := GSMenuTeamScreen.new()
	_check(screen.columns_for(2) == 2 and screen.columns_for(4) == 4 and screen.columns_for(8) <= 4, "the grid has a column per card up to a limit, then wraps")
	screen.free()
	var keys := GSMenuBindings.new().add_teams("Interface")
	var row := keys.row_for_action(GSMenuBindings.TEAMS_ACTION)
	var ev := GSInputBinding.from_text(str(row.get("default", ""))) as InputEventKey
	_check(ev != null and ev.physical_keycode == KEY_PERIOD, "the Choose team row defaults to the period key")
	_check(GSMenuBindings.new().add_avatar_actions().row_for_action(GSMenuBindings.AVATAR_POSE_ACTION).get("default", "") != row.get("default", "x"), "and no avatar action shares it")


func _test_team_menu_unwired() -> void:
	_section("the team key still opens a Play and Spectate menu when the game wired nothing")
	var menu := _menu()
	var teams := menu.use_teams()
	teams.open()
	_check(menu.team_screen.is_open() and bool(menu.team_screen.last_data.get("ffa", false)), "no link and no offer: the menu opens as a free-for-all")
	_check(teams.last_said == "" and GSMenuTeamScreen.entries_for(menu.team_screen.last_data).size() == 2, "no toast, and the cards are Play and Spectate")
	menu.team_screen.close()
	teams.default_when_unwired = false
	teams.open()
	_check(not menu.team_screen.is_open() and teams.last_said != "", "the switch off keeps the toast")
	teams.default_when_unwired = true
	teams.open()
	teams.choose("spectate")
	_check(teams.last_said == "This game cannot change teams.", "a choice nothing is wired to answer says so")
	_free_menu(menu)


func _test_workbench_key() -> void:
	_section("the workbench toggle is the semicolon, a rebindable row, and a rebind survives a restart")
	var table := GSMenuBindings.new().add_workbench("General")
	var row := table.row_for_action(GSMenuBindings.WORKBENCH_ACTION)
	var def := GSInputBinding.from_text(str(row.get("default", ""))) as InputEventKey
	_check(def != null and def.physical_keycode == KEY_SEMICOLON, "the default binding is the semicolon")
	_check(table.defaults_on("Semicolon").size() == 1, "and no other row shares it")
	_check(GSMenuBindings.new().add_avatar_actions().defaults_on("Semicolon").is_empty(), "the avatar pose no longer does")
	var store := GSSettingsStoreMemory.new()
	var a := GSMenuSettings.new()
	a.app_namespace = &"menu_wb_key"
	a.config = GSMenuConfig.new()
	a.bindings = GSMenuBindings.new().add_workbench("General")
	add_child(a)
	var _sa := a.setup(store, false)
	var ev := InputMap.action_get_events(GSMenuBindings.WORKBENCH_ACTION)
	_check(ev.size() == 1 and (ev[0] as InputEventKey).physical_keycode == KEY_SEMICOLON, "the action is in the InputMap on the semicolon")
	var done := a.bindings.rebind(a.bindings.row_for_action(GSMenuBindings.WORKBENCH_ACTION), "Backslash", a.settings)
	_check(done.ok, "it rebinds")
	var _f := a.settings.flush()
	a.queue_free()
	InputMap.erase_action(GSMenuBindings.WORKBENCH_ACTION)
	var b := GSMenuSettings.new()
	b.app_namespace = &"menu_wb_key"
	b.config = GSMenuConfig.new()
	b.bindings = GSMenuBindings.new().add_workbench("General")
	add_child(b)
	var _sb := b.setup(store, false)
	ev = InputMap.action_get_events(GSMenuBindings.WORKBENCH_ACTION)
	_check(ev.size() == 1 and (ev[0] as InputEventKey).physical_keycode == KEY_BACKSLASH, "a restart over the same store has it on the new key")
	b.queue_free()
	InputMap.erase_action(GSMenuBindings.WORKBENCH_ACTION)


func _test_map_edit_key() -> void:
	_section("the map editor key is F9, a rebindable row on the help card, and a stock key where the workbench is linked")
	var table := GSMenuBindings.new().add_map_edit("General")
	var row := table.row_for_action(GSMenuBindings.MAP_EDIT_ACTION)
	var def := GSInputBinding.from_text(str(row.get("default", ""))) as InputEventKey
	_check(def != null and def.physical_keycode == KEY_F9, "the default binding is F9")
	_check(table.defaults_on("F9").size() == 1, "and no other row shares it")
	var node := GSMenuSettings.new()
	node.app_namespace = &"menu_me_key"
	node.config = GSMenuConfig.new()
	add_child(node)
	var _s := node.setup(GSSettingsStoreMemory.new(), false)
	var has_wb := ResourceLoader.exists(GSMenuSettings.WORKBENCH_SCRIPT)
	var listed := not node.bindings.row_for_action(GSMenuBindings.MAP_EDIT_ACTION).is_empty()
	_check(listed == has_wb, "the stock table lists it exactly where the workbench is linked (workbench linked: %s)" % has_wb)
	var ev := InputMap.action_get_events(GSMenuBindings.MAP_EDIT_ACTION)
	_check(not has_wb or (ev.size() == 1 and (ev[0] as InputEventKey).physical_keycode == KEY_F9), "the action is in the InputMap on F9")
	node.queue_free()
	if InputMap.has_action(GSMenuBindings.MAP_EDIT_ACTION):
		InputMap.erase_action(GSMenuBindings.MAP_EDIT_ACTION)


func _test_avatar_action_keys() -> void:
	_section("comma, apostrophe and slash are the emote, pose and gesture rows")
	var node := GSMenuSettings.new()
	node.app_namespace = &"menu_avatar_test"
	node.avatar_actions = true
	node.config = GSMenuConfig.new()
	add_child(node)
	var _s := node.setup(GSSettingsStoreMemory.new(), false)
	var want := {GSMenuBindings.AVATAR_EMOTE_ACTION: KEY_COMMA, GSMenuBindings.AVATAR_POSE_ACTION: KEY_APOSTROPHE,
		GSMenuBindings.AVATAR_GESTURE_ACTION: KEY_SLASH}
	var good := true
	for action in want:
		var row := node.bindings.row_for_action(action)
		var ev := GSInputBinding.from_text(str(row.get("default", ""))) as InputEventKey
		good = good and ev != null and ev.physical_keycode == want[action]
	_check(good, "each default reads back as its key")
	_check(node.settings.schema.has(GSMenuBindings.AVATAR_GESTURE_SETTING), "stored as bind_avatar_gesture")
	var plain := GSMenuSettings.new()
	plain.app_namespace = &"menu_avatar_off"
	plain.config = GSMenuConfig.new()
	add_child(plain)
	var _t := plain.setup(GSSettingsStoreMemory.new(), false)
	_check(plain.bindings.row_for_action(GSMenuBindings.AVATAR_EMOTE_ACTION).is_empty(), "a game that does not ask has none")
	node.queue_free()
	plain.queue_free()
