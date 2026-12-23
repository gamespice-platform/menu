extends HBoxContainer
## The top-right account chip: avatar and name when signed in, a Sign in button otherwise.
## The auth client is duck-typed (GSAuthClient's is_signed_in, identity, signed_in, signed_out).

const STYLE := preload("gs_start_style.gd")
const AVATAR := 34.0

var menu: Control = null

var _auth: Object = null
var _avatar: TextureRect = null
var _avatar_url: String = ""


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
	chip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	chip.pressed.connect(_open_card.bind(chip, name_text, username))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", 10)
	row.add_child(_make_avatar(name_text))
	var label := STYLE.kit().label(name_text, STYLE.SIZE_BODY, STYLE.palette().text, true)
	row.add_child(label)
	chip.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 8.0
	chip.custom_minimum_size.x = label.get_minimum_size().x + AVATAR + 30.0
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
func _make_avatar(name_text: String) -> Control:
	var circle := PanelContainer.new()
	circle.custom_minimum_size = Vector2(AVATAR, AVATAR)
	circle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	circle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	circle.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	circle.add_theme_stylebox_override(&"panel", STYLE.kit().box(STYLE.palette().accent_deep, int(AVATAR * 0.5)))
	var initial := STYLE.kit().label(name_text.left(1).to_upper(), STYLE.SIZE_BODY, Color.WHITE, true)
	initial.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	circle.add_child(initial)
	_avatar = TextureRect.new()
	_avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	circle.add_child(_avatar)
	return circle


func _fetch_avatar(url: String) -> void:
	_avatar_url = url
	if not (url.begins_with("https://") or url.begins_with("http://")):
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
		_avatar.texture = ImageTexture.create_from_image(image)


func _open_card(chip: Button, name_text: String, username: String) -> void:
	var popup := PopupPanel.new()
	popup.theme = STYLE.theme()
	popup.add_theme_stylebox_override(&"panel", STYLE.kit().surface_box())
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(260, 0)
	box.add_child(STYLE.heading(name_text, 2))
	if username != "":
		box.add_child(STYLE.text("@" + username, true))
	box.add_child(STYLE.text("Signed in to your TMC account.", true))
	popup.add_child(box)
	popup.popup_hide.connect(popup.queue_free)
	add_child(popup)
	var rect := chip.get_global_rect()
	popup.popup(Rect2i(int(rect.end.x) - 292, int(rect.end.y) + 6, 292, 0))
