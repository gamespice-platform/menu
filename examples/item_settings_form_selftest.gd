extends Node

## The item settings card: what it keeps on the device, its server list, and whose settings it shows.

const FORM := preload("res://addons/gs_menu/ui/gs_item_settings_form.gd")
const PAGE := preload("res://addons/gs_menu/start/gs_start_item_settings.gd")
const STORE := "user://item_settings_form_selftest.json"
const CHECKS := 11
const FIELDS := [
	{"name": "speed", "type": "int", "default": 3, "min": 1, "max": 9},
	{"name": "loud", "type": "bool", "default": true},
]

var _passed := 0
var _failed := 0


class FakeAuth extends RefCounted:
	var account := ""

	func account_key() -> String:
		return account


class FakeMenu extends RefCounted:
	var context: Dictionary = {}


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	_clear()
	await _test_values()
	await _test_servers()
	_test_accounts()
	_clear()
	print("item_settings_form_selftest: %d passed, %d failed" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 and _passed == CHECKS else 1)


func _test_values() -> void:
	var form := await _form()
	var told: Array[String] = []
	form.kept.connect(func() -> void: told.append("kept"))
	form.changed.connect(func() -> void: told.append("changed"))
	form._show_form(true)
	form._form.set_value("speed", 7)
	form._save()
	_check("the page hears of a change at once", told.has("kept"))
	_check("and the account waits for the timer", not told.has("changed"))
	_check("a changed value is kept", int(_entry()["values"].get("speed", 0)) == 7 and _entry()["values"].size() == 1)
	_check("and can be reset", not form._reset.disabled)
	form._form.set_value("speed", 3)
	form._save()
	_check("a value set back to its default is not kept", (_entry()["values"] as Dictionary).is_empty())
	_check("and there is nothing to reset", form._reset.disabled)
	form.queue_free()


func _test_servers() -> void:
	var form := await _form()
	_check("no list, no hint", not _shows(form, "off everywhere"))
	form._keep_servers(true, [])
	await get_tree().process_frame
	_check("an empty list says the item is off everywhere", _shows(form, "off everywhere"))
	form._keep_servers(true, [{"key": "h:1", "name": "One", "from_server": false}])
	await get_tree().process_frame
	_check("a listed server takes the hint away", not _shows(form, "off everywhere") and _shows(form, "One"))
	form.queue_free()


## The page claims the store for whoever is signed in, before it reads it.
func _test_accounts() -> void:
	var auth := FakeAuth.new()
	var menu := FakeMenu.new()
	menu.context = {"auth": auth}
	auth.account = "backbone:selftest-a"
	PAGE.claim(menu)
	GSItemSettingsStore.save("selftest-game", "o/p", {}, false)
	auth.account = "backbone:selftest-b"
	PAGE.claim(menu)
	_check("the next account does not get the last one's switch",
		GSItemSettingsStore.entry("selftest-game", "o/p")["enabled"] == null)
	auth.account = "backbone:selftest-a"
	PAGE.claim(menu)
	_check("which is back with its account", GSItemSettingsStore.entry("selftest-game", "o/p")["enabled"] == false)


func _form() -> FORM:
	var form := FORM.new()
	add_child(form)
	form.setup("game-x", "o/p", {"provides": FIELDS, "path": STORE})
	await get_tree().process_frame
	return form


func _entry() -> Dictionary:
	return GSItemSettingsStore.entry("game-x", "o/p", STORE)


func _shows(form: Node, text: String) -> bool:
	return form.find_children("*", "Label", true, false).any(
		func(l: Node) -> bool: return not l.is_queued_for_deletion() and (l as Label).text.contains(text))


func _clear() -> void:
	if FileAccess.file_exists(STORE):
		DirAccess.remove_absolute(STORE)


func _check(what: String, ok: bool) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: ", what)
