class_name GSMenuSwitch
extends GSSimMenuSwitchNode

## An on/off switch: a rounded track and a knob that slides across it.
## A [Button] in toggle mode underneath, so focus, keyboard activation, `toggled` and `disabled` are the engine's own.
## The knob eases toward its side (about a tenth of a second), the one bit of motion in these menus.

const TRACK := Vector2(44, 24)
## The track in a dense theme.
const TRACK_DENSE := Vector2(34, 18)

var kit: GSMenuKit = null

var _t: float = 0.0
var _track: Vector2 = TRACK


func _init(p_kit: GSMenuKit = null) -> void:
	kit = p_kit if p_kit != null else GSMenuKit.new()
	_track = TRACK_DENSE if kit.dense() else TRACK
	toggle_mode = true
	flat = true
	focus_mode = Control.FOCUS_ALL
	# The track draws right-aligned in a taller, wider hit area on a touch screen.
	custom_minimum_size = Vector2(_track.x + 20.0, maxf(_track.y, kit.touch_target)) if kit.touch_target > 0 else _track
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# The flat button draws nothing of its own; the focus ring is drawn below.
	add_theme_stylebox_override(&"focus", StyleBoxEmpty.new())


func _ready() -> void:
	_t = 1.0 if button_pressed else 0.0
	toggled.connect(func(_on: bool) -> void: queue_redraw())


## Sets the state without emitting [signal BaseButton.toggled] — for showing a value, not
## choosing one.
func show_value(on: bool) -> void:
	set_pressed_no_signal(on)
	_t = 1.0 if on else 0.0
	queue_redraw()
