extends ColorRect
## A panel over the whole start menu: a dialog with a title, message and buttons, or a small card
## hung under a control. While it is up the menu behind takes no focus or clicks; Escape and a click
## outside close it. Add it to the menu (or the page), fill [member body], then [method ask] or [method hang].

signal confirmed
signal closed

const STYLE := preload("gs_start_style.gd")
const DIALOG_WIDTH := 420.0

## The caller's own controls, between the message and the buttons.
var body: VBoxContainer = null

var _card: PanelContainer = null
var _title: Label = null
var _message: Label = null
var _buttons: HBoxContainer = null
var _ok: Button = null
var _under: Control = null
var _width: float = DIALOG_WIDTH
var _held: Control = null
var _behind: Array[Control] = []


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card = PanelContainer.new()
	var look := STYLE.kit().surface_box()
	look.bg_color.a = 0.98
	look.set_content_margin_all(20.0)
	_card.add_theme_stylebox_override(&"panel", look)
	add_child(_card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 12)
	_card.add_child(column)
	_title = STYLE.heading("", 2)
	column.add_child(_title)
	_message = STYLE.text("")
	_message.add_theme_color_override(&"font_color", STYLE.palette().muted)
	column.add_child(_message)
	body = VBoxContainer.new()
	body.add_theme_constant_override(&"separation", 10)
	column.add_child(body)
	_buttons = HBoxContainer.new()
	_buttons.alignment = BoxContainer.ALIGNMENT_END
	_buttons.add_theme_constant_override(&"separation", 8)
	column.add_child(_buttons)
	var cancel := STYLE.button("Cancel")
	cancel.pressed.connect(close)
	_buttons.add_child(cancel)
	_ok = STYLE.button("OK", true)
	_ok.pressed.connect(accept)
	_buttons.add_child(_ok)
	resized.connect(_place)
	_card.minimum_size_changed.connect(func() -> void: _place.call_deferred())


## A question in the middle of the menu. [param focus] takes the keyboard; the confirm button without it.
func ask(title: String, message: String, ok_text: String, focus: Control = null) -> void:
	_under = null
	_width = DIALOG_WIDTH
	color = Color(0.01, 0.015, 0.02, 0.66)
	_title.text = title
	_message.text = message
	_ok.text = ok_text
	_open(true)
	(focus if focus != null else _ok).grab_focus()


## A card right-aligned under [param control], with only [member body] in it.
func hang(control: Control, width: float) -> void:
	_under = control
	_width = width
	color = Color(0, 0, 0, 0.25)
	_open(false)


func accept() -> void:
	close()
	confirmed.emit()


func close() -> void:
	if not visible:
		return
	visible = false
	_release()
	if is_instance_valid(_held) and _held.is_visible_in_tree():
		_held.grab_focus()
	_held = null
	closed.emit()


func _open(dialog: bool) -> void:
	_title.visible = dialog
	_message.visible = dialog and _message.text != ""
	_buttons.visible = dialog
	body.visible = body.get_child_count() > 0
	if not visible:
		_held = get_viewport().gui_get_focus_owner()
		for node in get_parent().get_children():
			var c := node as Control
			if c != null and c != self and c.focus_behavior_recursive == Control.FOCUS_BEHAVIOR_INHERITED:
				c.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
				_behind.append(c)
	move_to_front()
	visible = true
	_place()
	modulate.a = 0.0
	create_tween().tween_property(self, ^"modulate:a", 1.0, 0.12)


func _release() -> void:
	for c in _behind:
		if is_instance_valid(c):
			c.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	_behind.clear()


func _place() -> void:
	if not visible or size.x <= 1.0:
		return
	var margin := 12.0
	_card.custom_minimum_size.x = minf(_width, size.x - margin * 2.0)
	_card.size = _card.get_combined_minimum_size()
	var at := (size - _card.size) * 0.5
	if is_instance_valid(_under):
		var rect := get_global_transform().affine_inverse() * _under.get_global_rect()
		at = Vector2(rect.end.x - _card.size.x, rect.end.y + 8.0)
	_card.position = at.clamp(Vector2(margin, margin), (size - _card.size - Vector2(margin, margin)).max(Vector2(margin, margin))).floor()


func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		accept_event()
		close()


## Before the menu's own Escape, which would leave the page.
func _input(event: InputEvent) -> void:
	if visible and is_visible_in_tree() and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func _exit_tree() -> void:
	_release()
