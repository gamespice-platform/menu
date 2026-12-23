extends RefCounted

## Offers a game's remembered loadout to the signed-in player's account, through the syncer
## GameSpice Settings keeps. Without that script (an older GameSpice Settings) it does nothing.

const ACCOUNT_SYNC := "res://addons/gs_settings/runtime/gs_settings_account_sync.gd"
const SECTION := "loadouts"

# Weak: the loadout holds this object.
var _loadout: WeakRef = null
var _sync: Node = null


func _init(loadout: RefCounted) -> void:
	_loadout = weakref(loadout)
	if not ResourceLoader.exists(ACCOUNT_SYNC):
		return
	_sync = (load(ACCOUNT_SYNC) as GDScript).call(&"ensure")
	if _sync != null:
		_sync.call(&"provide", SECTION, _read, _adopt)


## The player chose something: the syncer sends it after a quiet moment.
func touched() -> void:
	if is_instance_valid(_sync):
		_sync.call(&"touched")


func _read() -> Dictionary:
	var lo: Object = _loadout.get_ref()
	if lo == null:
		return {"values": {}, "stamps": {}}
	var picks: Dictionary = lo.call(&"remembered")
	if picks.is_empty():
		return {"values": {}, "stamps": {}}
	var game: String = lo.get(&"remember_game")
	return {"values": {game: picks}, "stamps": {game: lo.call(&"remembered_at")}}


func _adopt(values: Dictionary, stamps: Dictionary) -> void:
	var lo: Object = _loadout.get_ref()
	if lo == null:
		return
	var game: String = lo.get(&"remember_game")
	if not (values.get(game) is Dictionary):
		return
	var picks := {}
	var theirs: Dictionary = values[game]
	for slot: Variant in theirs:
		if theirs[slot] is String:
			picks[str(slot)] = theirs[slot]
	lo.call(&"adopt_remembered", picks, int(stamps.get(game, 0)))
