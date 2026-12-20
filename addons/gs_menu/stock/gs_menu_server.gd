class_name GSMenuServer
extends RefCounted

## The pause menu's Server page: buttons for the workbench (F9 tuning), the map editor and the web interface. Duck-typed over the nodes GameSpice Game's `GSGameWorkbench` (group `gs_workbench`) and `GSGameMapEditMode` (group `gs_map_edit`) put in the tree, so a game wires nothing; a game without them has no Server page.

const WORKBENCH_GROUP := &"gs_workbench"
const MAP_EDIT_GROUP := &"gs_map_edit"


static func workbench_of(menu: Node) -> Node:
	var wb := _first(menu, WORKBENCH_GROUP)
	return wb if wb != null and bool(wb.call(&"usable")) else null


## The map editor, only where the player may write (its own admin gate).
static func map_edit_of(menu: Node) -> Node:
	var ed := _first(menu, MAP_EDIT_GROUP)
	return ed if ed != null and bool(ed.call(&"may_edit")) else null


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
	var p := GSMenuPage.make(&"server", "Server", "The tuning window, the map editor and the web interface. Shown to players who may use them.")
	p.visible_if = func() -> bool: return workbench_of(menu) != null or map_edit_of(menu) != null
	var sec := p.section("Tools")
	var wb_row := GSMenuRow.button("Workbench", "Every setting of this game as a window.", "Open", func() -> void:
		var wb := workbench_of(menu)
		menu.close_all()
		if wb != null:
			wb.call(&"open"))
	wb_row.id = &"server_workbench"
	wb_row.visible_if = func() -> bool: return workbench_of(menu) != null
	sec.add(wb_row)
	var ed_row := GSMenuRow.button("Map editor", "Move spawns and entities on this map.", "Open", func() -> void:
		var ed := map_edit_of(menu)
		menu.close_all()
		if ed != null:
			ed.call(&"toggle"))
	ed_row.id = &"server_map_edit"
	ed_row.visible_if = func() -> bool: return map_edit_of(menu) != null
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
