extends Control
## The store: the game's items, and the stores of servers attached to the account (owned,
## favourited or bought from). Offers are parsed and bought by GameSpice Game's store panel.
## on_shown args: server (a server id whose store to open).

const STYLE := preload("../gs_start_style.gd")
const API := preload("../gs_start_api.gd")
const PANEL_PATH := "res://addons/gs_game/runtime/gs_game_store_panel.gd"
const OVERLAY := preload("../gs_start_overlay.gd")
const PAGE_WIDTH := 1360.0
const CARD_WIDTH := 250.0
const GAP := 14
const WALLET_KEYS: Dictionary = {"POINTS": "points", "CREDITS": "credits", "APP_POINTS": "appPoints"}

var menu: Control = null

var _sign_in: Control = null
var _tabs_slot: VBoxContainer = null
var _balance: Label = null
var _status: Label = null
var _grid: HFlowContainer = null
var _web: Button = null
var _empty: PanelContainer = null
var _confirm: Control = null

var _script: GDScript = null
var _buyer: Control = null
var _auth: Object = null
var _server: int = 0
var _servers: Array[Dictionary] = []
var _app_id: int = 0
var _serial: int = 0
var _loaded: bool = false
var _busy: bool = false
var _store_url: String = ""
var _pending_offer: Dictionary = {}
var _pictures: Dictionary = {}


func _ready() -> void:
	var body := STYLE.page_body(self, PAGE_WIDTH)
	var banner := HFlowContainer.new()
	banner.add_theme_constant_override(&"h_separation", 14)
	banner.add_theme_constant_override(&"v_separation", 8)
	var why := STYLE.text("Sign in to buy and to see your servers' stores.")
	why.custom_minimum_size = Vector2(240, STYLE.CONTROL_HEIGHT)
	why.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	banner.add_child(why)
	var sign_in := STYLE.button("Sign in", true)
	sign_in.pressed.connect(_ask_sign_in)
	banner.add_child(sign_in)
	_sign_in = STYLE.card()
	STYLE.card_body(_sign_in).add_child(banner)
	body.add_child(_sign_in)
	_tabs_slot = VBoxContainer.new()
	_tabs_slot.visible = false
	body.add_child(_tabs_slot)
	_balance = STYLE.text("")
	_balance.visible = false
	body.add_child(_balance)
	_status = STYLE.status_line()
	body.add_child(_status)
	_grid = HFlowContainer.new()
	_grid.add_theme_constant_override(&"h_separation", GAP)
	_grid.add_theme_constant_override(&"v_separation", GAP)
	body.add_child(_grid)
	_web = STYLE.button("Open the store on the website")
	_web.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_web.visible = false
	_web.pressed.connect(func() -> void: API.open_link(menu, _store_url))
	body.add_child(_web)
	_confirm = OVERLAY.new()
	_confirm.connect(&"confirmed", _buy)
	(menu if menu != null else self).add_child(_confirm)
	resized.connect(_fit_cards)


func on_shown(args: Dictionary) -> void:
	if _grid == null:
		return
	_follow(API.auth_of(menu))
	var server := API.number_of(args, "server")
	if server > 0:
		_server = server
		_loaded = false
	# Re-read every time: balances and ownership change while the menu is open.
	_sign_in.visible = not API.signed_in(menu)
	_load()


func on_hidden() -> void:
	_confirm.call(&"close")


## As many equal columns as fit, so the last row lines up with the ones above it.
func _fit_cards() -> void:
	var room := minf(size.x, PAGE_WIDTH) - 12.0
	var columns := maxi(1, floori((room + GAP) / (CARD_WIDTH + GAP)))
	var wide := floorf((room - GAP * (columns - 1)) / columns)
	for c: Control in _grid.get_children():
		c.custom_minimum_size.x = wide


## Replaces the grid with one card that says why there is nothing in it.
func _show_empty(title: String, why: String) -> void:
	_drop_empty()
	STYLE.set_status(_status, "")
	_empty = STYLE.empty_state(title, why)
	_grid.get_parent().add_child(_empty)


func _drop_empty() -> void:
	if _empty != null:
		_empty.queue_free()
		_empty = null


func _follow(auth: Object) -> void:
	if auth == _auth:
		return
	_auth = auth
	if auth == null:
		return
	if auth.has_signal(&"signed_in"):
		auth.connect(&"signed_in", func(_identity: Variant) -> void: _session_changed())
	if auth.has_signal(&"signed_out"):
		auth.connect(&"signed_out", _session_changed)


func _session_changed() -> void:
	_server = 0
	_servers.clear()
	_sign_in.visible = not API.signed_in(menu)
	if is_visible_in_tree():
		_load()


func _ask_sign_in() -> void:
	if menu != null:
		menu.call(&"request_sign_in")


func _panel_script() -> GDScript:
	if _script == null and ResourceLoader.exists(PANEL_PATH):
		_script = load(PANEL_PATH) as GDScript
	return _script


func _load() -> void:
	_serial += 1
	var serial := _serial
	if _panel_script() == null:
		_sign_in.visible = false
		_show_empty("No store in this build", "This copy of the game was made without its store.")
		return
	if not _loaded:
		_clear_grid()
		STYLE.set_status(_status, "Loading the store...", "busy")
	var query := {}
	if _server > 0:
		query["serverId"] = _server
	elif _app_id > 0:
		query["appId"] = _app_id
	elif API.context_string(menu, "game_id") != "":
		query["app"] = API.context_string(menu, "game_id")
	var res: Dictionary = await API.fetch(self, menu, "store/front", query)
	if serial != _serial:
		return
	_clear_grid()
	if not res["ok"]:
		_loaded = false
		_balance.visible = false
		_web.visible = false
		_show_empty("The store did not load", str(res["message"]))
		return
	_loaded = true
	_show_store(res["data"])


func _clear_grid() -> void:
	_drop_empty()
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()


func _show_store(data: Dictionary) -> void:
	var owner_value: Variant = data.get("owner")
	var owner_row: Dictionary = owner_value if owner_value is Dictionary else {}
	# A server's store names that server's game, which need not be this one: the game tab keeps its own.
	if API.string_of(owner_row, "kind") == "app":
		_app_id = API.number_of(owner_row, "appId", _app_id)
		_servers.clear()
		for server in API.rows_of(data, "servers"):
			if server.get("attached") == true:
				_servers.append(server)
	_build_tabs()
	_store_url = API.string_of(data, "storeUrl")
	_web.visible = _store_url != ""
	var wallet_value: Variant = data.get("wallet")
	var wallet: Dictionary = wallet_value if wallet_value is Dictionary else {}
	var labels_value: Variant = data.get("labels")
	var labels: Dictionary = labels_value if labels_value is Dictionary else {}
	_show_balance(wallet, labels)

	var open_value: Variant = data.get("availability")
	var open: bool = not (open_value is Dictionary and (open_value as Dictionary).get("open") == false)
	var offers: Array = _panel_script().call("offers_from", data)
	var listed: Dictionary[int, Dictionary] = {}
	for item in API.rows_of(data, "items"):
		listed[API.number_of(item, "id")] = item
	if not open:
		STYLE.set_status(_status, "This store is closed right now.", "warn")
	elif offers.is_empty():
		_show_empty("Nothing for sale yet", "Items for this game show up here when they go on sale.")
	else:
		STYLE.set_status(_status, "")
	for offer: Dictionary in offers:
		var item: Dictionary = listed.get(int(str(offer["id"])), {})
		_grid.add_child(_card(offer, item, wallet, labels, open))
	_fit_cards()


func _build_tabs() -> void:
	for c in _tabs_slot.get_children():
		_tabs_slot.remove_child(c)
		c.queue_free()
	_tabs_slot.visible = not _servers.is_empty()
	if _servers.is_empty():
		return
	var names := PackedStringArray([_game_label()])
	var ids := PackedInt32Array([0])
	for server in _servers:
		names.append(API.string_of(server, "name"))
		ids.append(API.number_of(server, "id"))
	var pick := func(index: int) -> void:
		_server = ids[index]
		_loaded = false
		_load()
	_tabs_slot.add_child(STYLE.tabs(names, pick, maxi(ids.find(_server), 0)))


func _game_label() -> String:
	var title := API.context_string(menu, "game_name")
	return title if title != "" else "Game store"


func _currency_name(currency: String, labels: Dictionary) -> String:
	var key: String = WALLET_KEYS.get(currency, "points")
	var label := API.string_of(labels, key)
	if label != "":
		return label
	return "credits" if key == "credits" else "points"


func _show_balance(wallet: Dictionary, labels: Dictionary) -> void:
	var parts := PackedStringArray()
	for currency: String in WALLET_KEYS:
		var key: String = WALLET_KEYS[currency]
		if wallet.get(key) != null:
			parts.append("%d %s" % [API.number_of(wallet, key), _currency_name(currency, labels)])
	_balance.visible = not parts.is_empty()
	_balance.text = "Your balance: " + ",  ".join(parts)


func _card(offer: Dictionary, item: Dictionary, wallet: Dictionary, labels: Dictionary, open: bool) -> Control:
	var card := STYLE.card()
	card.custom_minimum_size.x = CARD_WIDTH
	card.size_flags_vertical = Control.SIZE_FILL
	var box := STYLE.card_body(card)
	var image_url := API.string_of(item, "imageUrl")
	if image_url != "":
		var art := API.frame(Vector2(0, 150))
		box.add_child(art)
		API.picture(self, menu, image_url, art, _pictures)
	box.add_child(STYLE.heading(str(offer["name"]), 2))
	var description := API.string_of(item, "description")
	if description != "":
		var about := STYLE.text(description, true)
		about.max_lines_visible = 3
		about.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		box.add_child(about)
	var amount := "%d %s" % [int(offer["price"]), _currency_name(str(offer["currency"]), labels)]
	var period := "every %d days" % int(offer["days"]) if int(offer["days"]) > 0 else ""
	# Pushes the price and the button to the foot, level across a row.
	var push := Control.new()
	push.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(push)
	var cost := STYLE.heading(amount, 2)
	cost.add_theme_color_override(&"font_color", STYLE.palette().accent)
	box.add_child(cost)
	var facts := PackedStringArray([period] if period != "" else [])
	if offer["owned"]:
		facts.append("Owned")
	if int(offer["left"]) >= 0:
		facts.append("%d left" % int(offer["left"]))
	if not facts.is_empty():
		box.add_child(STYLE.text(" · ".join(facts), true))
	box.add_child(_buy_button(offer, (amount + " " + period).strip_edges(), wallet, open))
	return card


func _buy_button(offer: Dictionary, price: String, wallet: Dictionary, open: bool) -> Button:
	var button := STYLE.button("Buy", true)
	var held := maxi(int(offer["held"]), 1 if offer["owned"] else 0)
	var has_more: bool = (not offer["owned"] or int(offer["days"]) == 0) and (int(offer["limit"]) <= 0 or held < int(offer["limit"]))
	var key: String = WALLET_KEYS.get(str(offer["currency"]), "points")
	if not has_more:
		button.text = "Owned"
		button.disabled = true
	elif not open or not offer["open"]:
		button.text = "Not on sale now"
		button.disabled = true
	elif int(offer["left"]) == 0:
		button.text = "Sold out"
		button.disabled = true
	elif not API.signed_in(menu):
		button.text = "Sign in to buy"
		button.pressed.connect(_ask_sign_in)
	elif str(offer["currency"]) == "CREDITS":
		# Real-money credits are spent on the website, not in the game.
		button.text = "Buy on website"
		button.pressed.connect(func() -> void: API.open_link(menu, _store_url))
	elif API.number_of(wallet, key) < int(offer["price"]):
		button.text = "Not enough to buy"
		button.disabled = true
	else:
		if offer["owned"]:
			button.text = "Buy again"
		button.disabled = _busy
		button.pressed.connect(_ask_buy.bind(offer, price))
	return button


func _ask_buy(offer: Dictionary, price: String) -> void:
	_pending_offer = offer
	_confirm.call(&"ask", "Confirm purchase", "Buy %s for %s?" % [str(offer["name"]), price], "Buy")


## Buys through GameSpice Game's store panel, which keeps the idempotency key across retries.
func _buy() -> void:
	if _busy or _pending_offer.is_empty():
		return
	var offer := _pending_offer
	_pending_offer = {}
	_busy = true
	STYLE.set_status(_status, "Buying %s..." % str(offer["name"]), "busy")
	if _buyer == null:
		_buyer = _panel_script().new()
		_buyer.visible = false
		add_child(_buyer)
	if _app_id > 0:
		_panel_script().set(&"app_id", _app_id)
	var account := ""
	if _auth.has_method(&"account_key"):
		account = str(_auth.call(&"account_key"))
	var read: GSResult = await _buyer.call(&"refresh", _auth, account, _server)
	var message := ""
	if not read.ok:
		message = str(_buyer.call(&"error_text"))
	else:
		var current: Array = _buyer.call(&"offers")
		var same := current.any(func(o: Dictionary) -> bool: return o["id"] == offer["id"] and o["price"] == offer["price"] and o["currency"] == offer["currency"])
		if not same:
			message = "The price changed. Check it and buy again."
		else:
			var bought: GSResult = await _buyer.call(&"buy", str(offer["id"]))
			if not bought.ok:
				message = str(_buyer.call(&"error_text"))
	_busy = false
	await _load()
	if message != "":
		STYLE.set_status(_status, message, "error")
	else:
		STYLE.set_status(_status, "You bought %s." % str(offer["name"]), "good")
