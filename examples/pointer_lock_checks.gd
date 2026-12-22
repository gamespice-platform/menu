extends RefCounted

const Selftest := preload("res://examples/menu_selftest.gd")

## A browser refuses a pointer lock asked for right after the user left it, as an uncaught
## SecurityError (footage 2026-12-20). The menu waits out the cooldown before it recaptures.

## Shaped like the map editor's window: it frees the pointer on purpose and keeps Escape.
class FakeEditor extends Node:
	func owns_escape() -> bool:
		return true

	func is_pointer_mode() -> bool:
		return true

static func run(host: Selftest) -> void:
	host._section("a browser pointer lock waits out the cooldown after the user left it")
	var cool := GSMenuPointerLock.COOLDOWN_MSEC
	host._check(cool >= 1250, "the cooldown covers the browser's 1.25 s")
	host._check(GSMenuPointerLock.wait_msec(true, 10000, 10100) == cool - 100, "web: just after the exit it waits the rest")
	host._check(GSMenuPointerLock.wait_msec(true, 10000, 10000 + cool) == 0, "web: once the cooldown has passed it captures")
	host._check(GSMenuPointerLock.wait_msec(true, 10000, 20000) == 0, "web: long after the exit it captures at once")
	host._check(GSMenuPointerLock.wait_msec(false, 10000, 10100) == 0, "desktop: never waits")
	host._check(GSMenuPointerLock.wait_msec(true, 0, 10) == 0, "web: no exit seen, no wait")
	host._check(GSMenuPointerLock.wait_msec(true, 5000, 5001) > 1000, "web: a close one tick after the open waits about a second")

	host._section("the menu stays out of the way of a window that owns the pointer")
	var menu := GSMenu.new()
	host.add_child(menu)
	var editor := FakeEditor.new()
	host.add_child(editor)
	editor.add_to_group(&"gs_pointer_modal")
	var escape := InputEventKey.new()
	escape.physical_keycode = KEY_ESCAPE
	escape.pressed = true
	host._check(not menu.handle_event(escape) and not menu.is_open(), "Escape is the editor's: no menu over it")
	menu.set(&"_lock_seen", true)
	menu.call(&"_watch_pointer")
	host._check(not menu.is_open(), "a pointer the editor freed is not a lost browser lock")
	editor.free()
	menu.free()
