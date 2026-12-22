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


## Whether a node in [code]gs_pointer_modal[/code] answers true to [param method]: [code]is_pointer_mode[/code] (it has freed the pointer now) or [code]owns_escape[/code] (Escape is its own while open). Duck-typed, so this names no addon.
static func modal(from: Node, method: StringName) -> bool:
	if not from.is_inside_tree():
		return false
	for node in from.get_tree().get_nodes_in_group(&"gs_pointer_modal"):
		if node.has_method(method) and bool(node.call(method)):
			return true
	return false


static func modal_up(from: Node) -> bool:
	return modal(from, &"is_pointer_mode") or modal(from, &"owns_escape")


## Anchors a button 14 px in from the named corner, growing away from it.
static func pin_to_corner(button: Control, where: StringName) -> void:
	var right := where == &"top_right" or where == &"bottom_right"
	var top := where == &"top_right" or where == &"top_left"
	button.set_anchors_preset(
		(Control.PRESET_TOP_RIGHT if right else Control.PRESET_TOP_LEFT) if top
		else (Control.PRESET_BOTTOM_RIGHT if right else Control.PRESET_BOTTOM_LEFT))
	button.grow_horizontal = Control.GROW_DIRECTION_BEGIN if right else Control.GROW_DIRECTION_END
	button.grow_vertical = Control.GROW_DIRECTION_END if top else Control.GROW_DIRECTION_BEGIN
	var x := -14.0 if right else 14.0
	var y := 14.0 if top else -14.0
	button.offset_left = x
	button.offset_right = x
	button.offset_top = y
	button.offset_bottom = y
