class_name GSMenuScoreboardUpdate
extends GSSimScoreboardUpdate

## Writes a changed snapshot into the scoreboard on screen instead of rebuilding it (tens of milliseconds on a full server), while its
## columns, teams and members per team hold. A game's `build_row` always takes the full rebuild. See docs/design.md.


var spectators: Label = null

var _shape := 0
var _blocks: Array[Control] = []
var _heads: Array[Control] = []
# The drawn rows, team by team, and how many each team has.
var _order: Array[Dictionary] = []
var _counts := PackedInt32Array()
var _names := PackedStringArray()


## Forgets the board drawn: the next [method apply] answers false.
func reset() -> void:
	_shape = 0
	_forget()


func _forget() -> void:
	_blocks.clear()
	_heads.clear()
	spectators = null


## A block of the full rebuild and the team header in it (null for none), in the order they are drawn.
func built(block: Control, head: Control) -> void:
	_blocks.append(block)
	_heads.append(head)
