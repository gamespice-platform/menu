class_name GSMenuStats
extends GSSimMenuStatsNode

## Puts a game's per-player statistics on its Tab board: one lifetime column per stat the server lists in the snapshot's `stat_columns` (GameSpice Game's `GSGameStatsBoard` builds them), the optional ones hidden until the player turns them on.
## Child of a [GSMenuScoreboard]; it follows the snapshot, so a game that replaces `board.columns` afterwards keeps the stat columns. [member enabled] is what the `cl_stats_ui` cvar sets.


## Row field prefixes: this session's figure, and the lifetime total. Text, already formatted by the server.
const SESSION := "st_"
const LIFETIME := "lt_"
const COLUMNS_KEY := "stat_columns"

var board: GSMenuScoreboard = null

## Off removes the columns and hides the panel.
var enabled: bool = true:
	set(v):
		enabled = v
		_sync()

var _signature := ""
var _keys: Array[StringName] = []
var _seen: Dictionary = {}


## Adds a [GSMenuStats] under [param on] and returns it.
static func install(on: GSMenuScoreboard) -> GSMenuStats:
	var existing := on.get_node_or_null("Stats") as GSMenuStats
	if existing != null:
		return existing
	var made := GSMenuStats.new()
	made.name = "Stats"
	made.board = on
	on.add_child(made)
	return made


## Brings the board's columns in line with the latest snapshot.
func _sync() -> void:
	stock_sync()
