extends Node
## Writes one log line for every frame of the start menu over [constant LIMIT_MS], with what the game was doing
## (gs-core's hitch record: the log lines, new nodes and time split of that frame), so a player's log names a freeze.

const LIMIT_MS := 250.0

var _log: Object = null


func _ready() -> void:
	var kind := preload("gs_native_class.gd").find("GSHitchLog")
	if kind == null:
		return
	_log = kind.new()
	_log.set(&"threshold_ms", LIMIT_MS)
	_log.set(&"keep", 1)
	_log.connect(&"hitched", _on_stall)
	_log.call(&"start", get_tree())


func _exit_tree() -> void:
	if _log != null:
		_log.call(&"stop")
		_log = null


static func line(rec: Dictionary) -> String:
	return "MENU-STALL %d ms [script %d, render %d, wait %d] %s new=%s" % [int(rec.get("ms", 0.0)), int(rec.get("script", 0.0)),
		int(rec.get("render", 0.0)), int(rec.get("wait", 0.0)), ", ".join(rec.get("marks", [])), ", ".join(rec.get("added", []))]


func _on_stall(rec: Dictionary) -> void:
	print(line(rec))
