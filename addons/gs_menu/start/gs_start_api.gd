extends RefCounted
## What the Workshop and Store pages need from the site: app API reads (signed in through the
## auth client, anonymous over HTTP otherwise), signed-in posts and remote pictures.
## The auth client is duck-typed (GSAuthClient's is_signed_in, get_app, post_app, config).

const DEFAULT_SITE := "https://moddingcommunity.com"
const APP_PATH := "/api/app/v1/"


static func auth_of(menu: Object) -> Object:
	if menu == null:
		return null
	var context: Dictionary = menu.get(&"context")
	var auth: Variant = context.get("auth")
	return auth as Object if auth is Object and is_instance_valid(auth) else null


static func context_string(menu: Object, key: String) -> String:
	if menu == null:
		return ""
	var context: Dictionary = menu.get(&"context")
	var value: Variant = context.get(key)
	return str(value) if value != null else ""


static func signed_in(menu: Object) -> bool:
	var auth := auth_of(menu)
	return auth != null and auth.has_method(&"is_signed_in") and bool(auth.call(&"is_signed_in"))


## The website's origin, without a trailing slash.
static func site(menu: Object) -> String:
	var base := context_string(menu, "api_base")
	if base == "":
		var auth := auth_of(menu)
		var config: Variant = auth.get(&"config") if auth != null else null
		if config is Object:
			base = str((config as Object).get(&"backbone_url"))
	if base == "" or base == "<null>":
		base = DEFAULT_SITE
	var cut := base.find("/api/")
	if cut >= 0:
		base = base.substr(0, cut)
	return base.trim_suffix("/")


## [param url] made absolute against the site; "" for anything that is not a web address.
static func absolute(menu: Object, url: String) -> String:
	if url.begins_with("https://") or url.begins_with("http://"):
		return url
	if url.begins_with("/") and not url.begins_with("//"):
		return site(menu) + url
	return ""


## GET [param path] of the app API: {ok: bool, data: Dictionary, message: String}.
static func fetch(host: Node, menu: Object, path: String, query: Dictionary) -> Dictionary:
	if signed_in(menu) and auth_of(menu).has_method(&"get_app"):
		var res: GSResult = await auth_of(menu).call(&"get_app", path, query)
		return _from_result(res)
	var parts := PackedStringArray()
	for key: Variant in query:
		parts.append("%s=%s" % [str(key).uri_encode(), str(query[key]).uri_encode()])
	var url := site(menu) + APP_PATH + path
	if not parts.is_empty():
		url += "?" + "&".join(parts)
	var request := HTTPRequest.new()
	request.timeout = 20.0
	host.add_child(request)
	if request.request(url, PackedStringArray(["Accept: application/json"])) != OK:
		request.queue_free()
		return _failure("Could not reach the site.")
	var answer: Array = await request.request_completed
	request.queue_free()
	var result: int = answer[0]
	var code: int = answer[1]
	var bytes: PackedByteArray = answer[3]
	if result != HTTPRequest.RESULT_SUCCESS:
		return _failure("Could not reach the site.")
	var parsed: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	var body: Dictionary = parsed if parsed is Dictionary else {}
	if code != 200 or body.get("ok") == false:
		var message: Variant = body.get("message")
		return _failure(str(message) if message is String else "The site answered %d." % code)
	var data: Variant = body.get("data", body)
	if not data is Dictionary:
		return _failure("The site sent an answer this game cannot read.")
	return {"ok": true, "data": data, "message": ""}


## POST as the signed-in player; fails without a session.
static func post(menu: Object, path: String, body: Dictionary) -> Dictionary:
	if not signed_in(menu) or not auth_of(menu).has_method(&"post_app"):
		return _failure("Sign in first.")
	var res: GSResult = await auth_of(menu).call(&"post_app", path, body)
	return _from_result(res)


## Downloads [param url] into [param target]. [param cache] is the calling page's, url to Texture2D.
static func picture(host: Node, menu: Object, url: String, target: TextureRect, cache: Dictionary) -> void:
	var full := absolute(menu, url)
	if full == "":
		return
	if cache.has(full):
		target.texture = cache[full]
		return
	var request := HTTPRequest.new()
	request.body_size_limit = 8 * 1024 * 1024
	request.timeout = 20.0
	host.add_child(request)
	if request.request(full) != OK:
		request.queue_free()
		return
	var answer: Array = await request.request_completed
	request.queue_free()
	var result: int = answer[0]
	var code: int = answer[1]
	var bytes: PackedByteArray = answer[3]
	if result != HTTPRequest.RESULT_SUCCESS or code != 200 or bytes.size() <= 12:
		return
	var image := Image.new()
	var err := ERR_FILE_UNRECOGNIZED
	# By the file's first bytes: a loader handed the wrong format logs an engine error.
	if bytes[0] == 0x89 and bytes[1] == 0x50:
		err = image.load_png_from_buffer(bytes)
	elif bytes[0] == 0xFF and bytes[1] == 0xD8:
		err = image.load_jpg_from_buffer(bytes)
	elif bytes.slice(8, 12).get_string_from_ascii() == "WEBP":
		err = image.load_webp_from_buffer(bytes)
	if err != OK:
		return
	var texture := ImageTexture.create_from_image(image)
	cache[full] = texture
	if is_instance_valid(target):
		target.texture = texture


## A picture box of a fixed minimum size that covers its area.
static func frame(size: Vector2) -> TextureRect:
	var art := TextureRect.new()
	art.custom_minimum_size = size
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.clip_contents = true
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return art


## A web link opened in the system browser (a new tab in a web build).
static func open_link(menu: Object, url: String) -> void:
	var full := absolute(menu, url)
	if full != "":
		var _err := OS.shell_open(full)


## A field of an answer as text; "" for null or missing.
static func string_of(row: Dictionary, key: String) -> String:
	var value: Variant = row.get(key)
	return str(value) if value != null else ""


static func number_of(row: Dictionary, key: String, missing: int = 0) -> int:
	var value: Variant = row.get(key)
	return int(value) if value is int or value is float else missing


## The dictionaries of a list field; anything else is left out.
static func rows_of(row: Dictionary, key: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var value: Variant = row.get(key)
	if value is Array:
		for entry: Variant in value:
			if entry is Dictionary:
				out.append(entry)
	return out


static func _from_result(res: GSResult) -> Dictionary:
	if res == null or not res.ok:
		return _failure(res.error.message if res != null and res.error != null else "The request failed.")
	var data: Variant = res.value
	return {"ok": true, "data": data if data is Dictionary else {}, "message": ""}


static func _failure(message: String) -> Dictionary:
	return {"ok": false, "data": {}, "message": message}
