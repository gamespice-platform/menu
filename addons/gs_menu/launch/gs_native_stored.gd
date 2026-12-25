extends Node
## Replays the values typed into the start menu's console into the game's own console, each once a
## source there has its name. A server started as a child is told through `gs_native_choice.gd` instead.

const EVERY_SEC := 0.5
## A map load can take a while; a name nothing has claimed by then is not this game's.
const GIVE_UP_SEC := 180.0

var _pending: Dictionary = {}
var _total := 0.0


func setup(values: Dictionary) -> void:
	_pending = values.duplicate()


func _ready() -> void:
	var timer := Timer.new()
	timer.wait_time = EVERY_SEC
	timer.autostart = true
	var _err := timer.timeout.connect(_replay)
	add_child(timer)


func _replay() -> void:
	_total += EVERY_SEC
	var console: Object = GSRegistry.get_service(&"gs_console")
	if console != null and console.has_method(&"sources"):
		for name: String in _pending.keys():
			for source: Object in console.call(&"sources"):
				if str(source.call(&"source_name")) != "later" and bool(source.call(&"claims", name)):
					var _ran: Object = console.call(&"submit", "%s %s" % [name, _pending[name]])
					var _had := _pending.erase(name)
					break
	if _pending.is_empty() or _total >= GIVE_UP_SEC:
		queue_free()
