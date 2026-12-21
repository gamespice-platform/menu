extends RefCounted

const Selftest := preload("res://examples/menu_selftest.gd")

## A browser refuses a pointer lock asked for right after the user left it, as an uncaught
## SecurityError (footage 2026-12-20). The menu waits out the cooldown before it recaptures.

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
