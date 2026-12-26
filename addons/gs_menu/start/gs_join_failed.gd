extends Control
## "Could not join": the server a player picked was not joined. Says why, and offers another try or
## the start menu underneath; never a match on some other server or a solo one.

const STYLE := preload("gs_start_style.gd")
const NODE_NAME := "JoinFailed"


## Puts the panel over [param parent]'s other children, replacing one already up.
## [param retry] joins the same server again; without one only the way back is offered.
static func open(parent: Node, address: String, reason: String, retry: Callable = Callable()) -> Control:
	var old := parent.get_node_or_null(NODE_NAME)
	if old != null:
		parent.remove_child(old)
		old.queue_free()
	var panel: Control = (load("res://addons/gs_menu/start/gs_join_failed.gd") as GDScript).new()
	panel.name = NODE_NAME
	panel.call(&"_build", address, reason, retry)
	parent.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return panel


func _build(address: String, reason: String, retry: Callable) -> void:
	theme = STYLE.theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color(0.0, 0.0, 0.0, 0.6)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var centre := CenterContainer.new()
	add_child(centre)
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override(&"panel", STYLE.kit().box(STYLE.palette().surface, STYLE.RADIUS,
			STYLE.palette().line, 1, Vector4(24, 20, 24, 20)))
	centre.add_child(card)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(420, 0)
	box.add_theme_constant_override(&"separation", 12)
	card.add_child(box)
	box.add_child(STYLE.heading("Could not join the server"))
	if address != "":
		box.add_child(STYLE.text(address, true))
	if reason != "":
		box.add_child(STYLE.text(reason))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override(&"separation", 8)
	box.add_child(row)
	var back := STYLE.button("Back to menu", not retry.is_valid())
	back.pressed.connect(queue_free)
	row.add_child(back)
	if retry.is_valid():
		var again := STYLE.button("Try again", true)
		again.pressed.connect(func() -> void:
			queue_free()
			retry.call())
		row.add_child(again)
