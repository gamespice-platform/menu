extends HBoxContainer
## The top-right account chip: avatar and name when signed in, a Sign in button otherwise.
## The auth client is duck-typed (GSAuthClient's is_signed_in, identity, signed_in, signed_out).

const STYLE := preload("gs_start_style.gd")
const OVERLAY := preload("gs_start_overlay.gd")
const AVATAR := 32.0
const CARD_AVATAR := 52.0
const CARD_WIDTH := 300.0

var menu: Control = null

var _auth: Object = null
var _avatar: TextureRect = null
var _avatar_url: String = ""
var _picture: Texture2D = null
var _card: Control = null


func _ready() -> void:
	alignment = BoxContainer.ALIGNMENT_END
	refresh()


func refresh() -> void:
	if not is_inside_tree() or menu == null:
		return
	_follow(menu.get(&"context").get("auth") as Object)
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_avatar = null
	if is_instance_valid(_card):
		_card.call(&"close")
	var identity := _identity()
	if identity == null:
		var sign_in := STYLE.button("Sign in")
		sign_in.pressed.connect(func() -> void: menu.call(&"request_sign_in"))
		add_child(sign_in)
		return
	var name_text := str(identity.get(&"display_name"))
	var username := str(identity.get(&"username"))
	if name_text == "":
		name_text = username
	var chip := Button.new()
	chip.custom_minimum_size = Vector2(0, STYLE.CONTROL_HEIGHT + 4.0)
	chip.accessibility_name = "Account: " + name_text
	var p := STYLE.palette()
	var round_corner := int(STYLE.CONTROL_HEIGHT * 0.5) + 2
	chip.add_theme_stylebox_override(&"normal", STYLE.kit().box(Color(p.surface, 0.78), round_corner, p.line, 1))
	chip.add_theme_stylebox_override(&"hover", STYLE.kit().box(Color(p.card_hover, 0.95), round_corner, Color(p.accent, 0.6), 1))
	chip.add_theme_stylebox_override(&"pressed", STYLE.kit().box(Color(p.accent, 0.25), round_corner, p.accent, 1))
	chip.add_theme_stylebox_override(&"focus", STYLE.kit().box(Color(0, 0, 0, 0), round_corner, Color(p.accent, 0.85), 2))
	chip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	chip.pressed.connect(_open_card.bind(chip, name_text, username))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", 10)
	var face := _make_avatar(name_text, AVATAR)
	_avatar = face.get_node(^"Picture") as TextureRect
	row.add_child(face)
	var label := STYLE.kit().label(name_text, STYLE.SIZE_BODY, p.text, true)
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	chip.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 7.0
	row.offset_right = -14.0
	var wide := STYLE.kit().bold().get_string_size(name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, STYLE.SIZE_BODY).x
	chip.custom_minimum_size.x = minf(ceilf(wide) + 2.0, 200.0) + AVATAR + 31.0
	add_child(chip)
	_fetch_avatar(str(identity.get(&"avatar_url")))


func _identity() -> Object:
	if _auth == null or not _auth.has_method(&"is_signed_in") or not bool(_auth.call(&"is_signed_in")):
		return null
	var identity := _auth.call(&"identity") as Object
	if identity == null or bool(identity.get(&"is_guest")):
		return null
	return identity


func _follow(auth: Object) -> void:
	if auth == _auth:
		return
	if is_instance_valid(_auth):
		for pair: Array in [[&"signed_in", _on_signed_in], [&"signed_out", refresh]]:
			if _auth.has_signal(pair[0]) and _auth.is_connected(pair[0], pair[1]):
				_auth.disconnect(pair[0], pair[1])
	_auth = auth
	if auth == null:
		return
	if auth.has_signal(&"signed_in"):
		auth.connect(&"signed_in", _on_signed_in)
	if auth.has_signal(&"signed_out"):
		auth.connect(&"signed_out", refresh)


func _on_signed_in(_identity_now: Variant) -> void:
	refresh()


## A round picture, with the name's initial until (or unless) the image arrives.
func _make_avatar(name_text: String, across: float) -> Control:
	var circle := PanelContainer.new()
	circle.custom_minimum_size = Vector2(across, across)
	circle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	circle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	circle.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	circle.add_theme_stylebox_override(&"panel", STYLE.kit().box(STYLE.palette().accent_deep, int(across * 0.5)))
	var initial := STYLE.kit().label(name_text.left(1).to_upper(), STYLE.SIZE_BODY if across < 40.0 else STYLE.SIZE_TITLE, Color.WHITE, true)
	initial.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	circle.add_child(initial)
	var picture := TextureRect.new()
	picture.name = "Picture"
	picture.texture = _picture
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	circle.add_child(picture)
	return circle


func _fetch_avatar(url: String) -> void:
	if url != _avatar_url:
		_picture = null
		_avatar.texture = null
	_avatar_url = url
	if _picture != null or not (url.begins_with("https://") or url.begins_with("http://")):
		return
	var request := HTTPRequest.new()
	request.body_size_limit = 4 * 1024 * 1024
	request.timeout = 15.0
	add_child(request)
	request.request_completed.connect(_on_avatar.bind(url, request))
	if request.request(url) != OK:
		request.queue_free()


func _on_avatar(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray, url: String, request: HTTPRequest) -> void:
	request.queue_free()
	if result != HTTPRequest.RESULT_SUCCESS or code != 200 or url != _avatar_url or not is_instance_valid(_avatar):
		return
	var image := Image.new()
	var err := ERR_FILE_UNRECOGNIZED
	# By the file's first bytes: a loader handed the wrong format logs an engine error.
	if body.size() > 12 and body[0] == 0x89 and body[1] == 0x50:
		err = image.load_png_from_buffer(body)
	elif body.size() > 12 and body[0] == 0xFF and body[1] == 0xD8:
		err = image.load_jpg_from_buffer(body)
	elif body.size() > 12 and body.slice(8, 12).get_string_from_ascii() == "WEBP":
		err = image.load_webp_from_buffer(body)
	if err == OK:
		_picture = ImageTexture.create_from_image(image)
		_avatar.texture = _picture


func _open_card(chip: Button, name_text: String, username: String) -> void:
	if is_instance_valid(_card):
		_card.queue_free()
	_card = OVERLAY.new()
	menu.add_child(_card)
	var box: VBoxContainer = _card.get(&"body")
	var who := HBoxContainer.new()
	who.add_theme_constant_override(&"separation", 14)
	who.add_child(_make_avatar(name_text, CARD_AVATAR))
	var names := VBoxContainer.new()
	names.add_theme_constant_override(&"separation", 0)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	names.add_child(STYLE.heading(name_text, 2))
	if username != "":
		names.add_child(STYLE.text("@" + username, true))
	who.add_child(names)
	box.add_child(who)
	box.add_child(STYLE.hairline())
	box.add_child(STYLE.text("Signed in to your TMC account. Your avatar and profile are changed in the GameSpice app.", true))
	var focus: Button = null
	if _auth != null and _auth.has_method(&"sign_out"):
		focus = STYLE.button("Sign out")
		focus.pressed.connect(func() -> void:
			_card.call(&"close")
			_auth.call(&"sign_out"))
		box.add_child(focus)
	_card.call(&"hang", chip, CARD_WIDTH)
	if focus != null:
		focus.grab_focus()
