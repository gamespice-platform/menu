extends RefCounted
## GameSpice Console on the start menu, reached by path: the console key and a button. A setting is
## saved in the game's settings document; any other value is kept for the next match (`MEMORY.CVARS`).

const KIT := "res://addons/gs_console/runtime/gs_console_kit.gd"
const LATER := "res://addons/gs_console/runtime/gs_console_later.gd"
const MEMORY := preload("gs_start_memory.gd")


static func supported() -> bool:
	return ResourceLoader.exists(KIT) and ResourceLoader.exists(LATER)


## The console's controller under [param menu], or null where the build has no console.
static func attach(menu: Control) -> Node:
	if not supported():
		return null
	var game_id := str((menu.get(&"context") as Dictionary).get("game_id", ""))
	var settings: Object = null
	var page := menu.call(&"page_node", "settings") as Control
	if page != null and page.has_method(&"settings_manager"):
		settings = page.call(&"settings_manager")
	var console := (load(KIT) as GDScript).call(&"build", menu, settings, null) as Node
	var read := func() -> Dictionary: return MEMORY.section(game_id, MEMORY.CVARS)
	var write := func(values: Dictionary) -> void: MEMORY.store(game_id, MEMORY.CVARS, values)
	var sources: Array = console.call(&"sources")
	if not sources.is_empty() and (sources[0] as Object).has_method(&"add_command"):
		var local := sources[0] as Object
		local.call(&"add_command", &"stored", "List the values kept for the next match", func(_a: PackedStringArray) -> Variant:
			var lines := PackedStringArray()
			var values: Dictionary = read.call()
			for name: String in values:
				lines.append("  %s %s" % [name, values[name]])
			return lines if not lines.is_empty() else PackedStringArray(["Nothing is stored."]))
		local.call(&"add_command", &"unset", "unset <name> forgets a stored value", func(args: PackedStringArray) -> Variant:
			var values: Dictionary = read.call()
			if args.is_empty() or not values.erase(args[0].to_lower()):
				return "No stored value of that name."
			write.call(values)
			return "Forgotten.")
	console.call(&"add_source", (load(LATER) as GDScript).new(read, write))
	if settings != null and settings.has_method(&"flush"):
		console.connect(&"visibility_changed", func(open: bool) -> void:
			if not open:
				settings.call(&"flush"))
	return console
