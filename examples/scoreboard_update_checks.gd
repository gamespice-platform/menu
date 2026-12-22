extends RefCounted

## A changed snapshot is written into the board on screen, and every hook a game sets still takes effect while it is.


static func _board(host: Node, roster: Array) -> GSMenuScoreboard:
	var board := GSMenuScoreboard.new()
	host.add_child(board)
	board.source = func() -> Dictionary: return {
		"server": {"name": "S"}, "teams": [{"id": 1, "name": "Red", "score": roster[0]["score"]}, {"id": 2, "name": "Blue"}], "players": roster,
	}
	board.open()
	return board


static func _texts(node: Node) -> PackedStringArray:
	var out := PackedStringArray()
	for l in node.find_children("*", "Label", true, false):
		out.append((l as Label).text)
	return out


static func _again(board: GSMenuScoreboard, roster: Array, score: int) -> void:
	roster[0]["score"] = score
	board._pull()
	board.redraw()


static func run(host: Node) -> void:
	host._section("A changed scoreboard is written in place, hooks and all")
	var roster: Array = [{"name": "ann", "team": 1, "score": 5, "ping": 20}, {"name": "bob", "team": 2, "score": 3, "ping": 30},
		{"name": "cal", "team": 0, "score": 0, "ping": 40}]
	var board := _board(host, roster)
	var block := board.find_child("Team_1", true, false)
	_again(board, roster, 71)
	host._check(board.find_child("Team_1", true, false) == block and _texts(block).count("71") == 2,
		"a new score reaches the row and the team header without a new block")

	board.decorate = func(row: Dictionary) -> void: row["name"] = "<%s>" % row["name"]
	_again(board, roster, 72)
	host._check(board.find_child("Team_1", true, false) == block and _texts(block).has("<ann>"), "decorate still edits every row")
	board.build_team_header = func(_kit: GSMenuKit, team: Dictionary, rows: Array) -> Control:
		var l := Label.new()
		l.text = "MY %s %d" % [team["name"], rows.size()]
		return l
	_again(board, roster, 73)
	host._check(_texts(block).has("MY Red 1"), "a game's team header is asked for and drawn")
	board.build_header = func(_kit: GSMenuKit, _snap: Dictionary) -> Control:
		var l := Label.new()
		l.text = "MY HEAD"
		return l
	_again(board, roster, 74)
	host._check(_texts(board).has("MY HEAD"), "a game's header is asked for and drawn")
	board.build_row = func(_kit: GSMenuKit, row: Dictionary, _columns: Array) -> Control:
		var l := Label.new()
		l.text = "MY ROW %s" % row["score"]
		return l
	_again(board, roster, 75)
	host._check(_texts(board).has("MY ROW 75"), "a game's rows replace the stock ones, by the full rebuild")
	board.build_row = Callable()

	roster.append({"name": "dee", "team": 1, "score": 1, "ping": 50})
	_again(board, roster, 76)
	host._check(_texts(board).has("<dee>") and _texts(board).has("76"), "a joining player rebuilds the board")
	board.update_in_place = false
	block = board.find_child("Team_1", true, false)
	_again(board, roster, 77)
	host._check(board.find_child("Team_1", true, false) != block and _texts(board).has("77"), "update_in_place = false rebuilds every time")
	board.queue_free()
