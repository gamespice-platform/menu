class_name GSMenuApplier
extends Node

## Pushes every setting at whatever it controls, once after load and on every change after. Example: docs/examples.md.
## Everything is pushed at [method setup] and when something new is bound: a value read from disk has not CHANGED, so applying only from `changed` would ignore every saved setting.
## Duck-typed so GameSpice Menu depends on none of what it drives; `chat_window` is left to [method on], and `ui_theme`, `hud_scale`, `show_fps`, `net_stat*` to [GSMenu].

const CHANNEL := "menu.apply"
const WINDOW_STORE := preload("gs_menu_window_store.gd")

## Degrees of view per unit of mouse motion at a sensitivity of 1.
## The family's constant, so one sensitivity number means one turning speed in every game.
const DEGREES_PER_COUNT := 0.022

## A settings key, the GameSpice Audio mixer field it sets, and the [AudioServer] bus it falls back to.
const VOLUMES := {
	&"master_volume": [&"master", &"Master"],
	&"sfx_volume": [&"sfx", &"SFX"],
	&"ui_volume": [&"ui", &"UI"],
	&"music_volume": [&"music", &"Music"],
	&"voice_volume": [&"voice", &"Voice"],
	&"ambience_volume": [&"ambience", &"Ambience"],
}

## Every stock key this applies, and which of them [GSMenu] applies instead. The suite holds
## [constant GSMenuStock.KEYS] to these two lists and [constant LEFT_TO_THE_GAME], so a stock
## setting nothing applies fails a check instead of shipping as a switch that does nothing.
const APPLIES: Array[StringName] = [
	&"master_volume", &"sfx_volume", &"ui_volume", &"music_volume", &"voice_volume", &"ambience_volume",
	&"voice_mode", &"voice_input_device",
	&"fps_max", &"vsync", &"window_mode", &"render_scale",
	&"shake_scale", &"allow_flashes", &"reduce_motion", &"fx_quality",
	&"sensitivity", &"invert_mouse", &"field_of_view", &"viewmodel_fov",
	&"graphics_preset", &"keep_aspect", &"window_size",
]
const APPLIED_BY_MENU: Array[StringName] = [
	&"ui_theme", &"hud_scale", &"show_fps", &"net_stat", &"net_stat_height", &"net_stat_position", &"net_stat_style", &"net_stat_graph", &"net_stat_opacity",
	&"scoreboard_hidden", &"ui_theme_default_version",
]

## Stock keys only the game can apply, through [method on]. See the class note.
## The render quality keys are applied by GameSpice FX's GSFxRenderQuality, and the Advanced video keys by its
## GSFxGraphics (GSGameClient wires both through `GSFxRenderQuality.follow(settings)`).
const LEFT_TO_THE_GAME: Array[StringName] = [
	&"chat_window", &"slide_volume", &"aniso", &"aa", &"mip_bias", &"sharpness",
	&"shadow_quality", &"shadow_distance", &"view_distance", &"prop_distance", &"lod_bias", &"particle_quality",
	&"detail_density", &"ambient_occlusion", &"glow", &"reflection_quality", &"brightness", &"dynamic_resolution",
	&"target_fps", &"texture_quality",
]

## Nodes in this group with `set_hands_fov_at_4_3(horizontal)` get `viewmodel_fov`, now and
## when they are added (zee-gs-weapons' `ZeeViewModel` joins it itself).
const VIEW_MODEL_GROUP := &"gs_view_model"
## GameSpice Sim's filter of the nodes entering the tree, found by name; without it every node is asked.
const WATCH_CLASS := &"GSSimTreeWatch"

## The registry name a client publishes its own player's voice under (GameSpice Voice's
## `GSVoiceManager.CLIENT_SERVICE`, as text: GameSpice Menu does not depend on GameSpice Voice).
const VOICE_SERVICE := &"gs_voice_client"

## A bound voice said whether its server allows voice (`sv_voice_enable`). [GSMenuSettings]
## hides the voice rows on false.
signal voice_available_changed(available: bool)

## Emitted after a key has been applied, with why (&"applied" at boot, else the reason
## [signal GSSettingsManager.changed] gave).
signal applied(key: StringName, value: Variant, why: StringName)

var settings: GSSettingsManager = null
var bindings: GSMenuBindings = null

## fps_max, vsync, window_mode and render_scale. Off for a host that owns its window — an
## editor plugin, a launcher showing a game inside it.
var manage_window: bool = true

## `func(sensitivity: float) -> float`, degrees per count. Unset is [constant DEGREES_PER_COUNT]
## times the setting.
var sensitivity_to_degrees: Callable = Callable()

## `func(field_of_view: float) -> float`, what the camera property is set to. Unset is the
## setting itself. For a game whose setting is in another measure (horizontal at 4:3).
var fov_transform: Callable = Callable()

## Seconds a window must stay one size before `window_size` remembers it.
var remember_window_after: float = 1.0

var _resize_timer: Timer


## The vertical field of view (what [Camera3D] takes) that is [param horizontal] degrees across a
## 4:3 frame: the same number means the same view on any window, as in the other games.
static func vertical_from_horizontal_4_3(horizontal: float) -> float:
	var half := deg_to_rad(clampf(horizontal, 20.0, 170.0) * 0.5)
	return rad_to_deg(2.0 * atan(tan(half) * 0.75))

var _audio: Array[Object] = []
var _voice: Array[Object] = []
var _fx: Array[Object] = []
var _look: Array[Object] = []
## `[camera, property]` pairs.
var _cameras: Array[Array] = []
var _handlers: Dictionary = {}
var _any: Array[Callable] = []
var _connected := false
## The native watch of the tree; null while `node_added` is connected instead.
var _watch: Object = null


## Connects to the settings and applies every value now.
func setup() -> GSResult:
	if settings == null:
		GSLog.warn(CHANNEL, "setup refused: no settings bound", {"applier": str(get_path()) if is_inside_tree() else name})
		return GSResult.fail(GSError.CODE_STATE, "GSMenuApplier has no settings.")
	if not _connected:
		settings.changed.connect(_on_changed)
		_connected = true
		if is_inside_tree():
			_setup_tree_watch()
		# The voice is found, not handed over: a game's chat client publishes its manager
		# and this binds it whichever of the two is built first. A game wires nothing.
		var bus := GSRegistry.signals()
		if not bus.service_registered.is_connected(_on_service_registered):
			bus.service_registered.connect(_on_service_registered)
	var found := GSRegistry.get_service(VOICE_SERVICE)
	if found != null:
		bind_voice(found)
	_follow_window()
	apply_all()
	return GSResult.success(self)


## Follows the view models that enter the tree; the native watch asks only for those.
func _setup_tree_watch() -> void:
	if _watch != null or get_tree().node_added.is_connected(_on_node_added):
		return
	if get_script() == GSMenuApplier and ClassDB.class_exists(WATCH_CLASS):
		_watch = ClassDB.instantiate(WATCH_CLASS)
		var none := PackedStringArray()
		_watch.call(&"watch", get_tree(), none, PackedStringArray([VIEW_MODEL_GROUP]), none, _on_node_added, Callable())
	else:
		get_tree().node_added.connect(_on_node_added)


func _on_service_registered(service: StringName, instance: Object) -> void:
	if service == VOICE_SERVICE and instance != null:
		bind_voice(instance)


func _exit_tree() -> void:
	if _connected and settings != null and settings.changed.is_connected(_on_changed):
		settings.changed.disconnect(_on_changed)
	var bus := GSRegistry.signals()
	if bus.service_registered.is_connected(_on_service_registered):
		bus.service_registered.disconnect(_on_service_registered)
	if _watch != null:
		_watch.call(&"stop")
		_watch = null
	if is_inside_tree() and get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)
	if is_inside_tree() and get_tree().root.size_changed.is_connected(_on_window_resized):
		get_tree().root.size_changed.disconnect(_on_window_resized)
	_connected = false


## Every key, as if each had just changed. See the class note for why this exists.
func apply_all() -> void:
	if settings == null or settings.schema == null:
		return
	# Two rows stored on one key (a default that moved under a saved document) are put right
	# before anything reaches the InputMap; see GSMenuBindings.settle.
	if bindings != null:
		var _settled := bindings.settle(settings)
	for key in settings.schema.keys():
		_apply(key, settings.get_value(key), &"applied")


## Calls [param handler] `(value, why)` whenever [param key] is applied, and once now if the
## settings are already loaded. Several handlers per key run in the order they were added.
func on(key: StringName, handler: Callable) -> GSMenuApplier:
	if not _handlers.has(key):
		_handlers[key] = []
	(_handlers[key] as Array).append(handler)
	if _connected and settings != null and settings.schema != null and settings.schema.has(key):
		handler.call(settings.get_value(key), &"applied")
	return self


## Calls [param handler] `(key, value, why)` for every key applied. For a game's own keys
## that it would rather `match` on in one place.
func on_any(handler: Callable) -> GSMenuApplier:
	_any.append(handler)
	return self


func bind_audio(target: Object) -> void:
	_bind(_audio, target)
	_apply_volumes()


func bind_fx(target: Object) -> void:
	_bind(_fx, target)
	_apply_fx()


func bind_look(target: Object) -> void:
	_bind(_look, target)
	_apply_look()


## [param property] is what the camera's field of view is called: `fov` on a [Camera3D], or
## a game camera's own (`fov_desired`).
func bind_camera(camera: Object, property: StringName = &"fov") -> void:
	if camera == null:
		return
	for pair in _cameras:
		if pair[0] == camera:
			return
	_cameras.append([camera, property])
	_apply_fov()


## A player's own voice: anything with `set_open_mic(bool)`, `set_input_device(String)` and `set_volume(float)`,
## optionally `server_enabled` and a `server_enabled_changed(bool)` signal, which [signal voice_available_changed] passes on.
## Bound automatically when one is published as `gs_voice_client`.
func bind_voice(target: Object) -> void:
	if target == null or _voice.has(target):
		return
	_prune(_voice)
	_voice.append(target)
	if target.has_signal(&"server_enabled_changed") and not target.is_connected(&"server_enabled_changed", _on_voice_available):
		target.connect(&"server_enabled_changed", _on_voice_available)
	_apply_voice()
	if &"server_enabled" in target:
		voice_available_changed.emit(bool(target.get(&"server_enabled")))


func _on_voice_available(available: bool) -> void:
	voice_available_changed.emit(available)


func unbind(target: Object) -> void:
	_voice.erase(target)
	_audio.erase(target)
	_fx.erase(target)
	_look.erase(target)
	for i in range(_cameras.size() - 1, -1, -1):
		if _cameras[i][0] == target:
			_cameras.remove_at(i)


func _bind(list: Array[Object], target: Object) -> void:
	if target != null and not list.has(target):
		list.append(target)


func _on_changed(key: StringName, value: Variant, why: StringName) -> void:
	_apply(key, value, why)


func _apply(key: StringName, value: Variant, why: StringName) -> void:
	if key == GSMenuGraphicsPresets.KEY:
		_apply_preset(StringName(str(value)), why)
	elif (GSMenuGraphicsPresets.TABLE[GSMenuGraphicsPresets.DEFAULT] as Dictionary).has(key):
		_preset_key_changed(key, value, why)
	if VOLUMES.has(key):
		_apply_volumes()
		if key == &"voice_volume":
			_apply_voice()
	elif key == &"voice_mode" or key == &"voice_input_device":
		_apply_voice()
	else:
		match key:
			&"fps_max":
				if manage_window:
					Engine.max_fps = maxi(int(value), 0)
			&"vsync":
				if manage_window:
					_apply_vsync(bool(value))
			&"window_mode":
				if manage_window:
					_apply_window_mode(StringName(str(value)), why)
					_store_window(why)
			&"render_scale":
				if manage_window and is_inside_tree():
					get_viewport().scaling_3d_scale = clampf(float(value), 0.25, 2.0)
			&"shake_scale", &"allow_flashes", &"reduce_motion", &"fx_quality":
				_apply_fx()
			&"sensitivity", &"invert_mouse":
				_apply_look()
			&"field_of_view":
				_apply_fov()
			&"viewmodel_fov":
				_apply_view_models()
			&"keep_aspect":
				if manage_window:
					_apply_aspect(bool(value))
			&"window_size":
				if manage_window:
					_apply_window_size(str(value), why)
					_store_window(why)
			_:
				if bindings != null:
					var _bound := bindings.apply_setting(key, value)

	if _handlers.has(key):
		for h in (_handlers[key] as Array):
			(h as Callable).call(value, why)
	for h in _any:
		h.call(key, value, why)
	applied.emit(key, value, why)


func _has(key: StringName) -> bool:
	return settings != null and settings.schema != null and settings.schema.has(key)


func _apply_volumes() -> void:
	if settings == null:
		return
	_prune(_audio)

	if _audio.is_empty():
		_volumes_to_buses()
		return

	for target in _audio:
		var mixer: Object = target.get("mixer") if "mixer" in target else target
		if mixer == null:
			continue
		for key in VOLUMES:
			var field: StringName = VOLUMES[key][0]
			if _has(key) and field in mixer:
				mixer.set(field, settings.get_float(key, 1.0))
		if mixer.has_method("apply_to_buses"):
			var _made: Variant = mixer.call("apply_to_buses")


## No mixer: each volume straight onto the bus of its name, where there is one.
func _volumes_to_buses() -> void:
	for key in VOLUMES:
		if not _has(key):
			continue
		var bus := AudioServer.get_bus_index(String(VOLUMES[key][1]))
		if bus < 0:
			continue
		var linear := clampf(settings.get_float(key, 1.0), 0.0, 1.0)
		if key == &"ambience_volume" and _has(&"sfx_volume"):
			linear *= clampf(settings.get_float(&"sfx_volume", 1.0), 0.0, 1.0)
		AudioServer.set_bus_volume_db(bus, linear_to_db(linear) if linear > 0.0 else -80.0)


func _apply_voice() -> void:
	if settings == null:
		return
	_prune(_voice)
	var device := settings.get_string(&"voice_input_device", "Default") if _has(&"voice_input_device") else ""
	if _voice.is_empty():
		# Nothing to tell, but the device is the engine's, so it can still be set.
		if device != "" and AudioServer.get_input_device_list().has(device):
			AudioServer.input_device = device
		return
	for target in _voice:
		if _has(&"voice_mode") and target.has_method(&"set_open_mic"):
			target.call(&"set_open_mic", settings.get_string(&"voice_mode", "push_to_talk") == "open_mic")
		if device != "" and target.has_method(&"set_input_device"):
			var _known: Variant = target.call(&"set_input_device", device)
		# The voice bus is already set by the volumes; a voice with no bus of its own takes
		# the level here.
		if _has(&"voice_volume") and target.has_method(&"set_volume") and AudioServer.get_bus_index(&"Voice") < 0:
			target.call(&"set_volume", settings.get_float(&"voice_volume", 1.0))


func _apply_fx() -> void:
	if settings == null:
		return
	_prune(_fx)
	for target in _fx:
		var cfg: Object = target.get("config") if "config" in target else target
		if cfg == null:
			continue
		if _has(&"shake_scale") and "shake_scale" in cfg:
			cfg.set(&"shake_scale", settings.get_float(&"shake_scale", 1.0))
		if _has(&"allow_flashes") and "allow_flashes" in cfg:
			cfg.set(&"allow_flashes", settings.get_bool(&"allow_flashes", true))
		# Duck-typed: GameSpice FX's config says reduce_motion, GameSpice UI's GSWinnerReveal reduced_motion.
		if _has(&"reduce_motion"):
			var still := settings.get_bool(&"reduce_motion", false)
			if "reduce_motion" in cfg:
				cfg.set(&"reduce_motion", still)
			if "reduced_motion" in cfg:
				cfg.set(&"reduced_motion", still)
		if _has(&"fx_quality") and "quality" in cfg:
			cfg.set(&"quality", settings.get_int(&"fx_quality", 3))


func _apply_look() -> void:
	if settings == null:
		return
	_prune(_look)
	var degrees := degrees_per_count(settings.get_float(&"sensitivity", 2.5))
	for target in _look:
		if _has(&"sensitivity") and "mouse_sensitivity" in target:
			target.set(&"mouse_sensitivity", degrees)
		if _has(&"invert_mouse") and "invert_look_y" in target:
			target.set(&"invert_look_y", settings.get_bool(&"invert_mouse", false))


func _apply_view_models() -> void:
	if is_inside_tree() and _has(&"viewmodel_fov"):
		get_tree().call_group(VIEW_MODEL_GROUP, &"set_hands_fov_at_4_3", settings.get_float(&"viewmodel_fov", float(GSMenuStock.VIEWMODEL_FOV)))


# native-twin: GSSimTreeWatch.watch
func _on_node_added(node: Node) -> void:
	if node.is_in_group(VIEW_MODEL_GROUP) and _has(&"viewmodel_fov"):
		node.call(&"set_hands_fov_at_4_3", settings.get_float(&"viewmodel_fov", float(GSMenuStock.VIEWMODEL_FOV)))


func _apply_fov() -> void:
	if settings == null or not _has(&"field_of_view"):
		return
	for i in range(_cameras.size() - 1, -1, -1):
		if not is_instance_valid(_cameras[i][0]):
			_cameras.remove_at(i)
	var fov := float(settings.get_value(&"field_of_view"))
	if fov_transform.is_valid():
		fov = float(fov_transform.call(fov))
	for pair in _cameras:
		(pair[0] as Object).set(pair[1], fov)


## Sensitivity as degrees per unit of mouse motion. See [constant DEGREES_PER_COUNT].
func degrees_per_count(sensitivity: float) -> float:
	if sensitivity_to_degrees.is_valid():
		return float(sensitivity_to_degrees.call(sensitivity))
	return maxf(sensitivity, 0.0) * DEGREES_PER_COUNT


func _prune(list: Array[Object]) -> void:
	for i in range(list.size() - 1, -1, -1):
		if not is_instance_valid(list[i]):
			list.remove_at(i)


## The window mode and size for the next launch, read by the engine before the window exists.
func _store_window(why: StringName) -> void:
	if DisplayServer.get_name() == "headless" or GSPlatform.is_web() or not _has(&"window_mode"):
		return
	# Games share the shell's file: booting one must not replace what the player last chose.
	if why == &"applied" and FileAccess.file_exists(WINDOW_STORE.file_path()):
		return
	var size := parse_size(settings.get_string(&"window_size")) if _has(&"window_size") else Vector2i.ZERO
	WINDOW_STORE.save(settings.get_string(&"window_mode"), size, why != &"applied")


## V-Sync, on a window that has one. A headless run (every suite) has no window, and the
## call is skipped rather than left to fail.
func _apply_vsync(on: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if on else DisplayServer.VSYNC_DISABLED
	)


## Windowed, borderless or fullscreen. In a browser only when the player just asked: fullscreen needs a user gesture, so applying the stored value at boot would be refused.
## It also asks the browser for the keyboard (`navigator.keyboard.lock()` in fullscreen), because Ctrl is Duck and Ctrl+W/T/N close the tab.
## Elsewhere the call does not exist and nothing happens.
func _apply_window_mode(mode: StringName, why: StringName) -> void:
	if DisplayServer.get_name() == "headless":
		return

	if GSPlatform.is_web():
		if why == &"applied":
			return
		if mode == &"windowed":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			return
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		GSWeb.lock_keyboard()
		return

	match mode:
		&"fullscreen":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		&"borderless":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		_:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_RESIZE_DISABLED, false)
			if _has(&"window_size"):
				_apply_window_size(settings.get_string(&"window_size"), &"window_mode")


## A preset chosen by the player writes its values. At boot nothing is written: the stored values already
## are what the player last had, preset or not.
func _apply_preset(preset: StringName, why: StringName) -> void:
	if why == &"applied" or why == GSMenuGraphicsPresets.REASON:
		return
	var values := GSMenuGraphicsPresets.values_of(preset)
	for k in values:
		if _has(k):
			var _r := settings.set_value(k, values[k], GSMenuGraphicsPresets.REASON)


## A hand edit of a key the preset sets makes the preset Custom, unless it is the preset's own value.
func _preset_key_changed(key: StringName, value: Variant, why: StringName) -> void:
	if why == &"applied" or why == GSMenuGraphicsPresets.REASON or not _has(GSMenuGraphicsPresets.KEY):
		return
	var preset := StringName(settings.get_string(GSMenuGraphicsPresets.KEY))
	var values := GSMenuGraphicsPresets.values_of(preset)
	if values.is_empty() or GSMenuGraphicsPresets.same(value, values.get(key)):
		return
	var _r := settings.set_value(GSMenuGraphicsPresets.KEY, GSMenuGraphicsPresets.CUSTOM, GSMenuGraphicsPresets.REASON)


## The stretch aspect: off (the default) fills the window whatever its shape, on keeps the project's shape with
## bars. A window with no stretch (content_scale_mode disabled) fills it anyway and is left alone.
func _apply_aspect(keep: bool) -> void:
	if not is_inside_tree():
		return
	var root := get_tree().root
	if root.content_scale_mode == Window.CONTENT_SCALE_MODE_DISABLED:
		return
	var want := Window.CONTENT_SCALE_ASPECT_KEEP if keep else Window.CONTENT_SCALE_ASPECT_EXPAND
	if root.content_scale_aspect != want:
		root.content_scale_aspect = want


## "1600x900" as a size; anything else is zero (the project's own size).
static func parse_size(text: String) -> Vector2i:
	var parts := text.to_lower().split("x")
	if parts.size() != 2 or not parts[0].strip_edges().is_valid_int() or not parts[1].strip_edges().is_valid_int():
		return Vector2i.ZERO
	var sz := Vector2i(parts[0].strip_edges().to_int(), parts[1].strip_edges().to_int())
	return sz if sz.x >= 320 and sz.y >= 240 else Vector2i.ZERO


## Sizes a windowed native window and centres it on its screen; "" leaves it. A size the window itself
## reported (why `window`) is already the window's.
func _apply_window_size(text: String, why: StringName) -> void:
	if why == &"window" or DisplayServer.get_name() == "headless" or GSPlatform.is_web():
		return
	if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
		return
	var sz := parse_size(text)
	if sz == Vector2i.ZERO:
		return
	var screen := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
	if screen.size.x > 0 and screen.size.y > 0:
		sz = sz.min(screen.size)
	if DisplayServer.window_get_size() != sz:
		DisplayServer.window_set_size(sz)
		DisplayServer.window_set_position(screen.position + (screen.size - sz) / 2)


## Keeps the aspect through a resize (a shell menu restores the one it saved when it closes) and, on a native
## window, remembers its windowed size once it has settled.
func _follow_window() -> void:
	if not manage_window or not is_inside_tree():
		return
	var root := get_tree().root
	if not root.size_changed.is_connected(_on_window_resized):
		root.size_changed.connect(_on_window_resized)
	if _resize_timer == null:
		_resize_timer = Timer.new()
		_resize_timer.one_shot = true
		_resize_timer.timeout.connect(_remember_window_size)
		add_child(_resize_timer, false, Node.INTERNAL_MODE_BACK)


func _on_window_resized() -> void:
	if _has(&"keep_aspect"):
		_apply_aspect(settings.get_bool(&"keep_aspect"))
	if _resize_timer != null and _resize_timer.is_inside_tree() and _has(&"window_size") \
			and DisplayServer.get_name() != "headless" and not GSPlatform.is_web():
		_resize_timer.start(maxf(remember_window_after, 0.05))


func _remember_window_size() -> void:
	if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
		return
	var sz := DisplayServer.window_get_size()
	var _r := settings.set_value(&"window_size", "%dx%d" % [sz.x, sz.y], &"window")


func describe() -> Dictionary:
	return {
		"audio": _audio.size(), "fx": _fx.size(), "look": _look.size(),
		"cameras": _cameras.size(), "handlers": _handlers.size(),
		"manage_window": manage_window,
		"aspect": get_tree().root.content_scale_aspect if is_inside_tree() else -1,
	}
