extends RefCounted

## A long scoreboard flows into columns before it scrolls, and its header counts the rows' humans and bots.


static func run(host: Node) -> void:
	host._section("A long scoreboard flows into columns and counts bots")
	var vp := SubViewport.new()
	vp.size = Vector2i(1600, 720)
	vp.disable_3d = true
	host.add_child(vp)
	var board := GSMenuScoreboard.new()
	vp.add_child(board)
	var rows: Array = []
	for i in range(40):
		rows.append({"name": "P%d" % i, "score": 40 - i, "seconds": 60, "ping": 30, "bot": i > 0})
	board.source = func() -> Dictionary: return {"server": {"name": "S", "players": 1}, "players": rows}
	board.open()
	for i in 3:
		await host.get_tree().process_frame
	var flow := board.find_child("Flow", true, false) as Control
	host._check(flow != null and flow.get_child_count() >= 2, "40 rows at 720 high flow into two or more columns")
	var kept := 0
	if flow != null:
		for part in flow.get_children():
			kept += part.get_child(1).get_child(0).get_child_count()
	host._check(kept == 40, "every row is still drawn once (%d)" % kept)
	var header := board.find_child("Header", true, false) as Control
	var count := ""
	for l in header.find_children("*", "Label", true, false):
		if (l as Label).text.contains("player"):
			count = (l as Label).text
	host._check(count == "1 player, 39 bots", "the header counts humans and bots from the rows (%s)" % count)

	board.flow_columns = 1
	board.redraw()
	board._drawn_sig = 0
	board.redraw()
	for i in 2:
		await host.get_tree().process_frame
	host._check(board.find_child("Flow", true, false) == null, "flow_columns = 1 keeps the one scrolling list")
	board.flow_columns = 0
	rows.resize(4)
	board._drawn_sig = 0
	board.redraw()
	for i in 2:
		await host.get_tree().process_frame
	host._check(board.find_child("Flow", true, false) == null, "a list that fits does not flow")
	vp.queue_free()
