class_name GSMenuServer
extends RefCounted

## The pause menu's Tools page (id `server`): buttons for the workbench (F9 tuning), the map editor and the web interface. Duck-typed over the nodes GameSpice Game's `GSGameWorkbench` (group `gs_workbench`) and `GSGameMapEditMode` (group `gs_map_edit`) put in the tree, so a game wires nothing; a game without them has no Tools page. A tool the player may not use keeps its button, disabled, with the reason under it (never a missing button, which reads as a key that does nothing).

const WORKBENCH_GROUP := &"gs_workbench"
const MAP_EDIT_GROUP := &"gs_map_edit"


## The workbench, only where its panel opens for this player.
static func workbench_of(menu: Node) -> Node:
	var wb := _first(menu, WORKBENCH_GROUP)
	return wb if wb != null and bool(wb.call(&"usable")) else null


## The map editor, only where the player may write (its own admin gate).
static func map_edit_of(menu: Node) -> Node:
	var ed := _first(menu, MAP_EDIT_GROUP)
	return ed if ed != null and bool(ed.call(&"may_edit")) else null


## Why the workbench's button is disabled: its `denied_reason()`, empty when it opens or there is none.
static func workbench_refusal(menu: Node) -> String:
	var wb := _first(menu, WORKBENCH_GROUP)
	if wb == null or bool(wb.call(&"usable")):
		return ""
	var why := str(wb.call(&"denied_reason")) if wb.has_method(&"denied_reason") else ""
	return why if not why.is_empty() else "The workbench is not open to you here."


## Why the map editor's button is disabled: its `refuse_reason()` (gs-game 83), empty when the player may edit or there is none.
static func map_edit_refusal(menu: Node) -> String:
	var ed := _first(menu, MAP_EDIT_GROUP)
	if ed == null or bool(ed.call(&"may_edit")):
		return ""
	var why := str(ed.call(&"refuse_reason")) if ed.has_method(&"refuse_reason") else ""
	return why if not why.is_empty() else "Map editing needs an admin account on this server."


static func _first(menu: Node, group: StringName) -> Node:
	var tree := menu.get_tree() if menu != null and menu.is_inside_tree() else null
	return tree.get_first_node_in_group(group) if tree != null else null


## Whether the workbench's action table offers [param id] to this player now.
static func offers(menu: Node, id: String) -> bool:
	var wb := workbench_of(menu)
	if wb == null or not wb.has_method(&"action_rows"):
		return false
	for row: Variant in wb.call(&"action_rows"):
		if row is Dictionary and str((row as Dictionary).get("id", "")) == id:
			return true
	return false


static func page(menu: GSMenu) -> GSMenuPage:
	# The map editor closes the pause menu through this group when its key opens it over the menu.
	menu.add_to_group(&"gs_menu")
	var p := GSMenuPage.make(&"server", "Tools", "The tuning window, the map editor and the web interface. A tool you may not use is greyed out with the reason.")
	p.visible_if = func() -> bool: return _first(menu, WORKBENCH_GROUP) != null or _first(menu, MAP_EDIT_GROUP) != null
	var sec := p.section("Tools")
	var wb_row := GSMenuRow.button("Workbench", "Every setting of this game as a window.", "Open", func() -> void:
		var wb := workbench_of(menu)
		if wb == null:
			menu.toast(workbench_refusal(menu))
			return
		menu.close_all()
		wb.call(&"open"))
	wb_row.id = &"server_workbench"
	wb_row.visible_if = func() -> bool: return _first(menu, WORKBENCH_GROUP) != null
	wb_row.enabled_if = func() -> bool: return workbench_of(menu) != null
	wb_row.describe_with = func() -> String:
		var why := workbench_refusal(menu)
		return "Every setting of this game as a window." if why.is_empty() else why
	sec.add(wb_row)
	var ed_row := GSMenuRow.button("Map editor", "Move spawns and entities on this map.", "Open", func() -> void:
		var ed := map_edit_of(menu)
		if ed == null:
			menu.toast(map_edit_refusal(menu))
			return
		menu.close_all()
		var res: Variant = ed.call(&"toggle")
		if res is GSResult and not (res as GSResult).ok:
			menu.toast((res as GSResult).error.message))
	ed_row.id = &"server_map_edit"
	ed_row.visible_if = func() -> bool: return _first(menu, MAP_EDIT_GROUP) != null
	ed_row.enabled_if = func() -> bool: return map_edit_of(menu) != null
	ed_row.describe_with = func() -> String:
		var why := map_edit_refusal(menu)
		return "Move spawns and entities on this map." if why.is_empty() else why
	sec.add(ed_row)
	var on_row := GSMenuRow.button("Web interface", "Serves the workbench to a browser on this machine's network. Off.", "Turn on", func() -> void:
		var wb := workbench_of(menu)
		if wb != null:
			wb.call(&"run_action", "http_on"))
	on_row.id = &"server_http_on"
	on_row.visible_if = func() -> bool: return offers(menu, "http_on")
	sec.add(on_row)
	var off_row := GSMenuRow.button("Web interface", "Serving the workbench to a browser. On.", "Turn off", func() -> void:
		var wb := workbench_of(menu)
		if wb != null:
			wb.call(&"run_action", "http_off"))
	off_row.id = &"server_http_off"
	off_row.visible_if = func() -> bool: return offers(menu, "http_off")
	sec.add(off_row)
	return p
