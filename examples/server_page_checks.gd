extends RefCounted

const Selftest := preload("res://examples/menu_selftest.gd")

## The pause menu's Server page, run from menu_selftest, against stand-ins shaped like GSGameWorkbench and GSGameMapEditMode.

class FakeWorkbench extends Node:
	var opened := 0
	var ran: Array = []
	var http := false

	func usable() -> bool:
		return true

	func open() -> void:
		opened += 1

	func action_rows() -> Array:
		return [{"id": "http_off" if http else "http_on"}]

	func run_action(id: String) -> void:
		ran.append(id)


class FakeEditor extends Node:
	var allowed := true
	var toggled := 0

	func may_edit() -> bool:
		return allowed

	func toggle() -> void:
		toggled += 1


static func run(host: Selftest) -> void:
	host._section("The Server page")
	var menu := GSMenu.new()
	menu.manage_pointer = false
	host.add_child(menu)
	var _r := menu.setup()
	var page := menu.page(&"server")
	host._check(page != null, "every menu has a Server page")
	if page == null:
		menu.queue_free()
		return
	host._check(not page.is_shown(), "hidden while the game has no workbench or map editor")
	var wb := FakeWorkbench.new()
	wb.add_to_group(GSMenuServer.WORKBENCH_GROUP)
	host.add_child(wb)
	host._check(page.is_shown(), "shown once a workbench is in the tree")
	var open_row := menu.find_row(&"server_workbench")
	var ed_row := menu.find_row(&"server_map_edit")
	var on_row := menu.find_row(&"server_http_on")
	var off_row := menu.find_row(&"server_http_off")
	host._check(open_row.is_shown(null) and not ed_row.is_shown(null), "the Workbench button is there; the map editor's is not without one")
	host._check(on_row.is_shown(null) and not off_row.is_shown(null), "the web interface offers Turn on while it is off")
	wb.http = true
	host._check(off_row.is_shown(null) and not on_row.is_shown(null), "and Turn off while it is on")
	on_row.on_press.call()
	host._check(wb.ran == ["http_on"], "Turn on runs the workbench's http_on action")
	open_row.on_press.call()
	host._check(wb.opened == 1, "Open opens the workbench")
	var ed := FakeEditor.new()
	ed.add_to_group(GSMenuServer.MAP_EDIT_GROUP)
	host.add_child(ed)
	host._check(ed_row.is_shown(null), "the map editor button appears with an editor the player may use")
	ed_row.on_press.call()
	host._check(ed.toggled == 1, "and toggles it")
	ed.allowed = false
	host._check(not ed_row.is_shown(null), "an editor the player may not use gets no button")
	wb.free()
	ed.free()
	host._check(not page.is_shown(), "the page goes with them")
	menu.queue_free()
