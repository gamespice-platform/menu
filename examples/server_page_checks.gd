extends RefCounted

const Selftest := preload("res://examples/menu_selftest.gd")

## The pause menu's Server page, run from menu_selftest, against stand-ins shaped like GSGameWorkbench and GSGameMapEditMode.

class FakeWorkbench extends Node:
	var opened := 0
	var ran: Array = []
	var http := false
	var granted := true

	func usable() -> bool:
		return granted

	func denied_reason() -> String:
		return "" if granted else "The server has not granted you the workbench (needs an admin account)."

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

	func refuse_reason() -> String:
		return "" if allowed else "Map editing needs an admin account on this server."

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
	var button := Button.new()
	GSMenuKit.new().dress_row_button(button, false)
	host._check(button.has_theme_stylebox_override(&"normal"), "a row's button is filled at rest, not only on hover")
	button.free()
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
	host._check(open_row.is_enabled() and ed_row.is_enabled() and ed_row.text_under() == ed_row.description, "both are enabled with their own text for a player who may use them")
	ed.allowed = false
	host._check(ed_row.is_shown(null) and not ed_row.is_enabled() and ed_row.text_under().contains("admin"), "an editor the player may not use keeps its button, disabled, with the reason")
	ed_row.on_press.call()
	host._check(ed.toggled == 1 and menu.toast_text().contains("admin"), "pressing it anyway toasts the reason and opens nothing")
	wb.granted = false
	host._check(page.is_shown() and open_row.is_shown(null) and not open_row.is_enabled() and open_row.text_under().contains("not granted"), "an online non-admin still sees the Workbench button, disabled, with the server's refusal")
	open_row.on_press.call()
	host._check(wb.opened == 1, "and pressing it opens nothing")
	wb.free()
	ed.free()
	host._check(not page.is_shown(), "the page goes with them")
	menu.queue_free()
