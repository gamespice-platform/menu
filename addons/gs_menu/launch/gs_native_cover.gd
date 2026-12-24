extends CanvasLayer
## "Loading …" until the game has drawn. A game that waits before its own loading screen holds it by the group.

const DRAWN_FRAMES := 2
## A game that never releases its hold must still be usable.
const GIVE_UP_MSEC := 180000

var _from: Node = null
var _frames: int = 0
var _held: bool = false
var _until: int = 0


func setup(from: Node, title: String) -> void:
	_from = from
	_until = Time.get_ticks_msec() + GIVE_UP_MSEC
	add_to_group(&"gs_launch_cover")
	layer = 128
	var back := ColorRect.new()
	back.color = RenderingServer.get_default_clear_color()
	add_child(back)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var label := Label.new()
	label.text = "Loading %s…" % title
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override(&"font_size", 28)
	back.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func hold() -> void:
	_held = true


func release() -> void:
	_held = false


func _process(_delta: float) -> void:
	if Time.get_ticks_msec() > _until:
		queue_free()
		return
	if _held:
		return
	var current := get_tree().current_scene
	if current == null or current == _from or not current.is_node_ready():
		return
	_frames += 1
	if _frames > DRAWN_FRAMES:
		queue_free()
