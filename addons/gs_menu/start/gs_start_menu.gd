extends Control
## The start menu every game opens on: a background, a home page, and pages other code adds.
## [method setup] takes game_id, game_name, api_base, auth, background, is_web, maps, play_options.
## It never starts a game itself: it emits what the player asked for and the shell or game does it.

signal join_requested(target: Dictionary)
signal solo_requested(options: Dictionary)
signal exit_requested
signal sign_in_requested

const STYLE := preload("gs_start_style.gd")
const CONSOLE := preload("gs_start_console.gd")
const CHANNEL := "menu.start"

## Pages registered when their file exists: id, title, order, home subtitle.
const STOCK_PAGES: Array[Array] = [
	["quickplay", "Quick Play", 10, "Find a match and drop in"],
	["play", "Play Solo or Self-Host", 20, "Practise alone or run your own server"],
	["browser", "Server Browser", 30, "Pick a server yourself"],
	["workshop", "Workshop", 40, "Community maps and add-ons"],
	["store", "Store", 50, "Items for the game and your servers"],
	["settings", "Settings", 60, "Video, audio, controls"],
	["credits", "Credits", 70, "Who made what"],
]
## Seconds a page takes to slide in.
const TRANSITION := 0.22
const SLIDE := 36.0
## How much darker the picture gets behind a page than behind the home page.
const PAGE_DIM := 0.5
## The window a pixel is drawn one to one in; a larger one without a stretch mode is scaled up.
const DESIGN_SIZE := Vector2(1920, 1080)

## The setup dictionary, readable by pages.
var context: Dictionary = {}

## id to {title, page: Control, order, subtitle}.
var _pages: Dictionary[String, Dictionary] = {}
## Page ids behind the current one; "" is home.
var _back: PackedStringArray = []
var _current: String = ""
var _built: bool = false

var _art: TextureRect = null
var _margin: MarginContainer = null
var _back_button: Button = null
var _title: Label = null
var _eyebrow: Label = null
var _hint: Control = null
var _note: Label = null
var _dim: ColorRect = null
var _dim_tween: Tween = null
var _scaled: bool = false
var _host: Control = null
var _home: Control = null
var _user: Control = null
var _tweens: Dictionary[Control, Tween] = {}
var _console: Node = null
var _console_button: Button = null


func setup(p_context: Dictionary) -> void:
	context = p_context
	if _built:
		_apply_context()
	elif is_inside_tree():
		_build()


## Changes some setup keys while the menu is up (a map list that arrived late). Pages with `on_context()` are told.
func update_context(patch: Dictionary) -> void:
	context.merge(patch, true)
	for id: String in _pages:
		var page := _pages[id].page as Control
		if is_instance_valid(page) and page.is_node_ready() and page.has_method(&"on_context"):
			page.call(&"on_context")


func _ready() -> void:
	if not _built:
		_build()
	get_window().size_changed.connect(_scale_window)
	_scale_window()


## Adds or replaces a page. It enters the tree the first time it is opened.
func add_page(id: String, title: String, page: Control, order: int, subtitle: String = "") -> void:
	if _pages.has(id):
		_free_page(_pages[id].page as Control)
	if &"menu" in page:
		page.set(&"menu", self)
	_pages[id] = {"title": title, "page": page, "order": order, "subtitle": subtitle}
	if _built:
		_home.call(&"refresh")
		if _current == id:
			_show(id, {}, false)


func _attach_console() -> void:
	if _console != null or not is_inside_tree():
		return
	_console = CONSOLE.attach(self)
	_console_button.visible = _console != null
	if _console != null:
		_console_button.pressed.connect(func() -> void: _console.call(&"toggle"))


## A registered page, or null.
func page_node(id: String) -> Control:
	return _pages[id].page as Control if _pages.has(id) else null


func has_page(id: String) -> bool:
	return _pages.has(id)


## The registered pages in order, as {id,title,subtitle}: what the home page lists.
func page_list() -> Array[Dictionary]:
	var ids: Array[String] = []
	ids.assign(_pages.keys())
	ids.sort_custom(func(a: String, b: String) -> bool: return int(_pages[a].order) < int(_pages[b].order))
	var out: Array[Dictionary] = []
	for id in ids:
		out.append({"id": id, "title": _pages[id].title, "subtitle": _pages[id].subtitle})
	return out


## Shows a page ("" or "home" for the home page) and calls its on_shown.
func open_page(id: String, args: Dictionary = {}) -> void:
	if not _built:
		return
	var key := "" if id == "home" else id
	if key != "" and not _pages.has(key):
		GSLog.warn(CHANNEL, "no such start menu page", {"page": key})
		return
	if key != _current:
		if key == "":
			_back.clear()
		elif _back.has(key):
			_back = _back.slice(0, _back.find(key))
		else:
			_back.append(_current)
	_show(key, args, key != "")


## Builds page [param id] out of sight, so that its first opening does not stall a frame.
func prepare_page(id: String) -> void:
	if not _built or not _pages.has(id) or (_pages[id].page as Control).get_parent() != null:
		return
	var page := _pages[id].page as Control
	page.visible = false
	_host.add_child(page)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func current_page() -> String:
	return _current


func go_back() -> void:
	if _current == "":
		return
	var open := _view(_current)
	# A page inside a page, such as one Workshop pack, is left first.
	if open.has_method(&"on_back") and bool(open.call(&"on_back")):
		return
	var to := ""
	if not _back.is_empty():
		to = _back[_back.size() - 1]
		_back.remove_at(_back.size() - 1)
	_show(to, {}, false)


func request_join(target: Dictionary) -> void:
	join_requested.emit(target)


func request_solo(options: Dictionary) -> void:
	solo_requested.emit(options)


func request_exit() -> void:
	exit_requested.emit()


func request_sign_in() -> void:
	sign_in_requested.emit()


func is_web() -> bool:
	return bool(context.get("is_web", OS.has_feature("web")))


func _unhandled_key_input(event: InputEvent) -> void:
	_cancel(event)


## A gamepad's cancel button; keys were seen above, before anything behind the menu.
func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey:
		_cancel(event)


func _cancel(event: InputEvent) -> void:
	if is_visible_in_tree() and _current != "" and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		go_back()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _margin != null:
		_fit()
	elif what == NOTIFICATION_VISIBILITY_CHANGED and is_node_ready():
		_scale_window()
	elif what == NOTIFICATION_EXIT_TREE:
		_restore_window()
	elif what == NOTIFICATION_PREDELETE:
		for id: String in _pages:
			var page := _pages[id].page as Control
			if is_instance_valid(page) and page.get_parent() == null:
				page.free()


func _build() -> void:
	_built = true
	theme = STYLE.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_backdrop()

	_margin = MarginContainer.new()
	add_child(_margin)
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 12)
	_margin.add_child(column)

	var top := HBoxContainer.new()
	top.add_theme_constant_override(&"separation", 14)
	column.add_child(top)
	_back_button = STYLE.button("Back")
	_back_button.visible = false
	_back_button.pressed.connect(go_back)
	top.add_child(_back_button)
	_console_button = STYLE.button("Console")
	_console_button.tooltip_text = "Open the console (the key under Escape)"
	_console_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var names := VBoxContainer.new()
	names.add_theme_constant_override(&"separation", -2)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(names)
	_eyebrow = STYLE.heading("", 3)
	_eyebrow.clip_text = true
	names.add_child(_eyebrow)
	_title = STYLE.heading("", 1)
	_title.autowrap_mode = TextServer.AUTOWRAP_OFF
	_title.clip_text = true
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	names.add_child(_title)
	_user = preload("gs_start_user.gd").new()
	_user.set(&"menu", self)
	top.add_child(_console_button)
	top.add_child(_user)

	_host = Control.new()
	_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_host.clip_contents = true
	column.add_child(_host)

	column.add_child(_build_foot())

	_home = preload("pages/home_page.gd").new()
	_home.set(&"menu", self)
	_register_stock_pages()
	_host.add_child(_home)
	_home.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_apply_context()
	_fit()
	_home.call(&"on_shown", {})
	_console_button.visible = false
	# The console needs the tree, and setup() may run before the menu is in it.
	_attach_console.call_deferred()


## The way back on the left, the account note on the right.
func _build_foot() -> Control:
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override(&"separation", 16)
	var hint := HBoxContainer.new()
	hint.add_theme_constant_override(&"separation", 8)
	hint.add_child(STYLE.kit().keycap("Esc"))
	hint.add_child(STYLE.kit().label("Back", STYLE.SIZE_SMALL, STYLE.palette().muted))
	_hint = hint
	foot.add_child(hint)
	_note = STYLE.text("Change your avatar and customise your experience in the GameSpice app.", true)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(_note)
	return foot


## Shows the parts around the page that depend on which page is open.
func _dress(id: String) -> void:
	_title.text = _title_for(id)
	_eyebrow.text = "" if id == "" else str(context.get("game_name", "")).to_upper()
	_eyebrow.visible = _eyebrow.text != ""
	_back_button.visible = id != ""
	# Hidden by its alpha, so the footer keeps its height and the page does not jump.
	_hint.modulate.a = 0.0 if id == "" else 1.0
	if _dim_tween != null:
		_dim_tween.kill()
	_dim_tween = create_tween()
	_dim_tween.tween_property(_dim, ^"color:a", 0.0 if id == "" else PAGE_DIM, TRANSITION)


func _register_stock_pages() -> void:
	var dir := (get_script() as Script).resource_path.get_base_dir()
	for row in STOCK_PAGES:
		var id: String = row[0]
		var path := dir.path_join("pages/%s_page.gd" % id)
		if _pages.has(id) or not ResourceLoader.exists(path):
			continue
		var script := load(path) as GDScript
		if script == null or not script.can_instantiate():
			GSLog.warn(CHANNEL, "a start menu page did not load", {"path": path})
			continue
		var page: Control = script.new()
		if &"menu" in page:
			page.set(&"menu", self)
		_pages[id] = {"title": row[1], "page": page, "order": row[2], "subtitle": row[3]}


func _build_backdrop() -> void:
	var base := ColorRect.new()
	base.color = STYLE.palette().sidebar
	_add_full(base)
	# The fallback when a game ships no art: a soft accent glow from the top right.
	_add_full(_gradient(
		PackedColorArray([Color(STYLE.palette().accent_deep, 0.28), Color(STYLE.palette().accent_deep, 0.0)]),
		PackedFloat32Array([0.0, 1.0]), Vector2(0.85, 0.1), Vector2(0.2, 0.9), true))
	_art = TextureRect.new()
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_add_full(_art)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.025, 0.035, 0.45)
	_add_full(dim)
	# Darker behind the menu column and along the top and bottom, where the text is.
	_add_full(_gradient(
		PackedColorArray([Color(0, 0, 0, 0.7), Color(0, 0, 0, 0.25), Color(0, 0, 0, 0.1)]),
		PackedFloat32Array([0.0, 0.55, 1.0]), Vector2(0, 0), Vector2(1, 0), false))
	_add_full(_gradient(
		PackedColorArray([Color(0, 0, 0, 0.45), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.6)]),
		PackedFloat32Array([0.0, 0.2, 0.75, 1.0]), Vector2(0, 0), Vector2(0, 1), false))
	_dim = ColorRect.new()
	_dim.color = Color(0.02, 0.025, 0.035, 0.0)
	_add_full(_dim)


func _add_full(c: Control) -> void:
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _gradient(colors: PackedColorArray, offsets: PackedFloat32Array, from: Vector2, to: Vector2, radial: bool) -> TextureRect:
	var g := Gradient.new()
	g.colors = colors
	g.offsets = offsets
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 256
	tex.height = 256
	tex.fill = GradientTexture2D.FILL_RADIAL if radial else GradientTexture2D.FILL_LINEAR
	tex.fill_from = from
	tex.fill_to = to
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	return r


func _apply_context() -> void:
	_art.texture = context.get("background") as Texture2D
	_user.call(&"refresh")
	_home.call(&"refresh")
	_dress(_current)


## Margins follow the window, so a small window keeps its room for the page.
func _fit() -> void:
	var side := int(clampf(size.x * 0.045, 12.0, 72.0))
	var edge := int(clampf(size.y * 0.04, 8.0, 40.0))
	_margin.add_theme_constant_override(&"margin_left", side)
	_margin.add_theme_constant_override(&"margin_right", side)
	_margin.add_theme_constant_override(&"margin_top", edge)
	_margin.add_theme_constant_override(&"margin_bottom", edge)


## Most games draw with no stretch mode, so on a 4K screen the menu would be half the size it was designed at.
## Such a window is scaled while the menu shows and put back when it hides; one with a scale of its own is left alone.
func _scale_window() -> void:
	var window := get_window()
	if not is_visible_in_tree() or window == null or window.content_scale_mode != Window.CONTENT_SCALE_MODE_DISABLED:
		_restore_window()
		return
	if not _scaled and not is_equal_approx(window.content_scale_factor, 1.0):
		return
	var room := Vector2(window.size) / DESIGN_SIZE
	var factor := maxf(1.0, floorf(minf(room.x, room.y) * 4.0) / 4.0)
	_scaled = factor > 1.0
	if not is_equal_approx(window.content_scale_factor, factor):
		window.content_scale_factor = factor


func _restore_window() -> void:
	if _scaled and get_window() != null:
		get_window().content_scale_factor = 1.0
	_scaled = false


func _title_for(id: String) -> String:
	return "" if id == "" else str(_pages[id].title)


func _view(id: String) -> Control:
	return _home if id == "" else _pages[id].page as Control


func _show(id: String, args: Dictionary, forward: bool) -> void:
	var from := _view(_current) if _current == "" or _pages.has(_current) else null
	var to := _view(id)
	_current = id
	if to.get_parent() == null:
		_host.add_child(to)
		to.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Home clips itself, with room for its focus ring.
	_host.clip_contents = id != ""
	_dress(id)
	if from != to:
		if from != null and from.has_method(&"on_hidden"):
			from.call(&"on_hidden")
		var slide := SLIDE if forward else -SLIDE
		if from != null:
			_animate(from, 0.0, -slide, false)
		_animate(to, slide, 0.0, true)
	if to.has_method(&"on_shown"):
		to.call(&"on_shown", args)


func _animate(view: Control, from_x: float, to_x: float, show_after: bool) -> void:
	if _tweens.has(view):
		_tweens[view].kill()
	if show_after:
		view.visible = true
		view.modulate.a = 0.0
		view.move_to_front()
	view.position.x = from_x
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(view, ^"position:x", to_x, TRANSITION)
	tween.tween_property(view, ^"modulate:a", 1.0 if show_after else 0.0, TRANSITION if show_after else TRANSITION * 0.6)
	tween.chain().tween_callback(func() -> void:
		view.visible = show_after
		view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT))
	_tweens[view] = tween


func _free_page(page: Control) -> void:
	if not is_instance_valid(page):
		return
	if _tweens.has(page):
		_tweens[page].kill()
		_tweens.erase(page)
	if page.get_parent() != null:
		page.get_parent().remove_child(page)
	page.queue_free()
