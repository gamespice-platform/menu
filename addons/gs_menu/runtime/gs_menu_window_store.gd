extends RefCounted
## The window's mode and size as a project settings override, read by the engine before it makes the window.
## A project opts in with `application/config/project_settings_override="user://window.cfg"`.

const SETTING := "application/config/project_settings_override"
const SECTION := "display"
const MODE := "window/size/mode"
const WIDTH := "window/size/window_width_override"
const HEIGHT := "window/size/window_height_override"


## The override file this project reads, or "" when it has none under `user://`.
static func file_path() -> String:
	var path := str(ProjectSettings.get_setting(SETTING, ""))
	return path if path.begins_with("user://") else ""


## "1600x900" as a size; zero for anything else or a window too small to use.
static func parse_size(text: String) -> Vector2i:
	var parts := text.to_lower().split("x")
	if parts.size() != 2 or not parts[0].strip_edges().is_valid_int() or not parts[1].strip_edges().is_valid_int():
		return Vector2i.ZERO
	var size := Vector2i(parts[0].strip_edges().to_int(), parts[1].strip_edges().to_int())
	return size if size.x >= 320 and size.y >= 240 else Vector2i.ZERO


## [param mode] is the `window_mode` setting. A zero [param size] is the project's own size when
## [param erase_empty], and otherwise leaves the stored one.
static func save(mode: String, size: Vector2i, erase_empty: bool, path: String = file_path()) -> void:
	if path == "":
		return
	var file := ConfigFile.new()
	var _loaded := file.load(path)
	var before := file.encode_to_text()
	var engine_mode := DisplayServer.WINDOW_MODE_WINDOWED
	if mode == "fullscreen":
		engine_mode = DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	elif mode == "borderless":
		engine_mode = DisplayServer.WINDOW_MODE_FULLSCREEN
	file.set_value(SECTION, MODE, engine_mode)
	if size != Vector2i.ZERO:
		file.set_value(SECTION, WIDTH, size.x)
		file.set_value(SECTION, HEIGHT, size.y)
	elif erase_empty:
		for key: String in [WIDTH, HEIGHT]:
			if file.has_section_key(SECTION, key):
				file.erase_section_key(SECTION, key)
	if file.encode_to_text() != before:
		var error := file.save(path)
		if error != OK:
			push_warning("The window settings could not be written to %s: %s" % [path, error_string(error)])
