extends Control
## Settings: the in-game settings screen (GSMenuScreen) over the start menu. It borrows the game's
## menu (context.settings_menu, or a GSMenu in the tree), else builds the stock settings on
## context.settings_namespace (default game_id) and context.settings_directory.

const CHANNEL := "menu.start"

var menu: Control = null

var _screen: GSMenuScreen = null
var _own: GSMenuSettings = null


func on_shown(_args: Dictionary) -> void:
	if _screen == null:
		_build()
	if _screen == null:
		return
	_screen.visible = false
	_screen.open()


## The settings the screen edits, built on first ask; the console writes the same ones.
func settings_manager() -> Object:
	if _screen == null:
		_build()
		if _screen != null:
			_screen.visible = false
	return _screen.settings if _screen != null else null


func on_hidden() -> void:
	if _screen != null and _screen.visible:
		_screen.visible = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(_screen):
		_screen.queue_free()


func _build() -> void:
	var context: Dictionary = menu.get(&"context")
	var game_menu := _find_game_menu(context)
	_screen = GSMenuScreen.new()
	_screen.name = "StartSettings"
	_screen.heading = "Settings"
	_screen.close_text = "Close"
	_screen.escape_text = "to close"
	if game_menu != null and game_menu.screen != null:
		var source := game_menu.screen
		_screen.kit = source.kit
		_screen.settings = source.settings
		_screen.bindings = source.bindings
		_screen.config = source.config
		_screen.pages = source.pages
		_screen.extra_hidden_rows = source.extra_hidden_rows
		_screen.extra_hidden_pages = source.extra_hidden_pages.duplicate()
	else:
		_build_stock(context)
	# The Tools page drives a running server, and there is none here.
	_screen.extra_hidden_pages.append("server")
	_screen.closed.connect(_on_closed)
	menu.add_child(_screen)


func _find_game_menu(context: Dictionary) -> GSMenu:
	var given: Variant = context.get("settings_menu")
	if given is GSMenuSettings:
		return (given as GSMenuSettings).menu
	if given is GSMenu:
		return given as GSMenu
	for node in menu.get_tree().root.find_children("*", "CanvasLayer", true, false):
		if node is GSMenu:
			return node as GSMenu
	return null


func _build_stock(context: Dictionary) -> void:
	_own = GSMenuSettings.new()
	_own.name = "StartSettingsDocument"
	_own.app_namespace = StringName(str(context.get("settings_namespace", context.get("game_id", "game"))))
	_own.directory = str(context.get("settings_directory", _own.directory))
	_own.map_menu = false
	menu.add_child(_own)
	var loaded := _own.setup(null, false)
	if not loaded.ok:
		GSLog.warn(CHANNEL, "settings did not load", {"why": loaded.error.message})
	var themes := _own.config.make_themes()
	var theme_id := _own.settings.get_string(&"ui_theme", String(themes.default_id()))
	_screen.kit = GSMenuKit.new(themes.named(StringName(theme_id)))
	_own.settings.changed.connect(func(key: StringName, value: Variant, _reason: StringName) -> void:
		if key == &"ui_theme" and _screen != null:
			_screen.restyle.call_deferred(GSMenuKit.new(themes.named(StringName(str(value))))))
	_screen.settings = _own.settings
	_screen.bindings = _own.bindings
	_screen.config = _own.config
	_screen.pages = GSMenuStock.pages(_own.config)


func _on_closed() -> void:
	if _own != null and _own.settings != null:
		var _written := _own.settings.flush()
	if str(menu.call(&"current_page")) == "settings":
		menu.call(&"go_back")
