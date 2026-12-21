class_name GSMenuScoreboardLook
extends RefCounted

## A scoreboard row's look: the shared row boxes, the hover wash of the console look and each cell's size. Helper of [GSMenuScoreboard]; nothing here runs per frame.


var kit: GSMenuKit = null
var _cache: Dictionary[int, StyleBox] = {}


func _init(new_kit: GSMenuKit) -> void:
	kit = new_kit


## Drops the shared boxes and takes the new kit: the board was restyled.
func restyle(new_kit: GSMenuKit) -> void:
	_cache.clear()
	kit = new_kit


## Makes [param panel] wash on hover (console look only).
func wire_hover(panel: PanelContainer) -> void:
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.mouse_entered.connect(hover.bind(panel, true))  # perf-lint: allow dynamic_call build-time wiring, once per row
	panel.mouse_exited.connect(hover.bind(panel, false))  # perf-lint: allow dynamic_call build-time wiring, once per row


func hover(panel: PanelContainer, hot: bool) -> void:
	panel.add_theme_stylebox_override(&"panel", row_box(bool(panel.get_meta(&"gs_you", false)), hot))


## A row's look: shared by every row of a kind, so a redraw makes none. [param hot] is the hovered row (console look only).
func row_box(you: bool, hot: bool = false) -> StyleBox:
	var key := (1 if you else 0) + (2 if hot else 0)
	var cached: Variant = _cache.get(key)
	if cached is StyleBox:
		return cached
	var p := kit.palette
	var none := Color(0, 0, 0, 0)
	var v := 2 if kit.dense() else 5
	var pad := Vector4(GSMenuScoreboard.ROW_PAD, v, GSMenuScoreboard.ROW_PAD, v)
	var made: StyleBox = null
	if kit.ghost():
		# The console's look: your row is a chip of the accent, a hovered one a faint wash, neither has an edge.
		var fill := Color(p.accent, 0.2) if you else (p.card_hover if hot else none)
		made = kit.box(fill, GSMenuKit.GHOST_RADIUS, none, 0, pad)
	else:
		made = kit.box(p.accent_wash() if you else none, kit.radius_small, p.accent if you else none, 1 if you else 0, pad)
	_cache[key] = made
	return made


func size_cell(cell: Control, column: Dictionary) -> void:
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var w := float(column.get("width", 1.0))
	if w <= 0.0:
		cell.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		if cell.custom_minimum_size.x < 28.0:
			cell.custom_minimum_size.x = 28.0
		return
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.size_flags_stretch_ratio = w
	if kit.ghost() and column.get("kind", GSMenuScoreboard.KIND_TEXT) != GSMenuScoreboard.KIND_AVATAR:
		cell.custom_minimum_size.x = 100.0 if column.get("key", &"") == &"name" else ghost_min_width(column)
	if cell is Label:
		var kind := StringName(str(column.get("kind", GSMenuScoreboard.KIND_TEXT)))
		var right := kind == GSMenuScoreboard.KIND_NUMBER or kind == GSMenuScoreboard.KIND_PING or kind == GSMenuScoreboard.KIND_DURATION
		(cell as Label).horizontal_alignment = int(column.get("align",
			HORIZONTAL_ALIGNMENT_RIGHT if right else HORIZONTAL_ALIGNMENT_LEFT))
		(cell as Label).clip_text = true
		(cell as Label).text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS


## The console's monospace figures are wider than the proportional face: a column is never narrower than
## its title or five figures, so "19:07" and "SCORE" are not cut. Build time only.
func ghost_min_width(column: Dictionary) -> float:  # perf-lint: allow untyped_array columns are plain dictionaries, as everywhere in the board
	var mono: Font = kit.table_font()
	var figures: float = mono.get_string_size("00:00", HORIZONTAL_ALIGNMENT_LEFT, -1, kit.body_size()).x
	var caption: String = str(column.get("title", "")).to_upper()
	var title: float = kit.bold().get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, kit.size_small - 1).x
	return ceilf(maxf(figures, title)) + 4.0
