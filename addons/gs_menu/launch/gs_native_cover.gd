extends CanvasLayer
## "Loading …" from the start menu until the game has drawn, so the change of scene never shows an empty window.

const DRAWN_FRAMES := 2

var _from: Node = null
var _frames: int = 0


func setup(from: Node, title: String) -> void:
	_from = from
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


func _process(_delta: float) -> void:
	var current := get_tree().current_scene
	if current == null or current == _from or not current.is_node_ready():
		return
	_frames += 1
	if _frames > DRAWN_FRAMES:
		queue_free()
