extends RefCounted
## HTTP and join-target helpers shared by the start menu's online pages.

const SITE := "https://moddingcommunity.com"
const TIMEOUT := 15.0


static func site_of(context: Dictionary) -> String:
	var base := str(context.get("api_base", "")).strip_edges().trim_suffix("/")
	return base if base != "" else SITE


## Calls a site endpoint and returns {ok: bool, body: Dictionary, error: String}. A POST when [param body]
## is not empty. [param host] owns the temporary request node, so it must be inside the tree.
static func request_json(host: Node, url: String, body: Dictionary = {}) -> Dictionary:
	var http := HTTPRequest.new()
	http.timeout = TIMEOUT
	host.add_child(http)
	var headers: PackedStringArray = ["Accept: application/json"]
	var method := HTTPClient.METHOD_GET
	var payload := ""
	if not body.is_empty():
		method = HTTPClient.METHOD_POST
		headers.append("Content-Type: application/json")
		payload = JSON.stringify(body)
	var err := http.request(url, headers, method, payload)
	if err != OK:
		http.queue_free()
		return _fail("The request could not be sent (%s)." % error_string(err))
	var reply: Array = await http.request_completed
	http.queue_free()
	if int(reply[0]) != HTTPRequest.RESULT_SUCCESS:
		return _fail("The server list could not be reached.")
	var bytes: PackedByteArray = reply[3]
	var doc: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	var code := int(reply[1])
	if code < 200 or code >= 300 or not doc is Dictionary:
		if code == 429:
			return _fail("Too many searches. Wait a moment and try again.")
		var message := str((doc as Dictionary).get("message", "")) if doc is Dictionary else ""
		return _fail(message if message != "" else "The site answered with an error (%d)." % code)
	return {"ok": true, "body": doc, "error": ""}


static func _fail(message: String) -> Dictionary:
	return {"ok": false, "body": {}, "error": message}


## The start menu's join target. A web build joins over WebSocket, secure when its page is.
static func join_target(web: bool, host: String, port: int, server_id: Variant, password: String = "") -> Dictionary:
	var transport := "udp"
	if web:
		transport = "wss"
		var location: Variant = GSWeb.get_global("location") if OS.has_feature("web") else null
		if location != null and str(location.protocol) == "http:":
			transport = "ws"
	return {"host": host, "port": port, "transport": transport, "password": password, "server_id": server_id}
