class_name GSMenuPointerLock
extends RefCounted

## A browser refuses a pointer lock requested right after the user left it (Escape): Chrome
## throws "SecurityError: Pointer lock cannot be acquired immediately after the user has
## exited the lock" as an uncaught promise rejection. It allows it again after about 1.25 s.
const COOLDOWN_MSEC := 1300


## Milliseconds a browser still refuses a pointer lock requested at `now`, when the user left the lock (or the menu opened by Escape) at `since_msec`; 0 off the web or once the cooldown has passed.
static func wait_msec(web: bool, since_msec: int, now: int) -> int:
	if not web or since_msec <= 0:
		return 0
	return maxi(0, COOLDOWN_MSEC - (now - since_msec))
