extends RefCounted
## The part of Markdown a pack's page uses, as BBCode for a RichTextLabel: headings, bold, italic,
## code, links, lists, quotes, rules and small tables. Pictures and HTML comments are left out.

const STYLE := preload("gs_start_style.gd")
const MAX_COLUMNS := 6

static var _patterns: Dictionary[String, RegEx] = {}


## A label showing [param markdown]; a link calls [param on_link] with its address.
static func view(markdown: String, on_link: Callable) -> RichTextLabel:
	var p := STYLE.palette()
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.selection_enabled = false
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.custom_minimum_size.x = 1.0
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_color_override(&"default_color", p.text.lerp(p.muted, 0.35))
	label.add_theme_font_override(&"normal_font", STYLE.kit().base_font())
	label.add_theme_font_override(&"bold_font", STYLE.kit().bold())
	for size_name: StringName in [&"normal_font_size", &"bold_font_size", &"italics_font_size", &"bold_italics_font_size"]:
		label.add_theme_font_size_override(size_name, STYLE.SIZE_BODY)
	label.add_theme_font_size_override(&"mono_font_size", STYLE.SIZE_SMALL)
	label.add_theme_constant_override(&"line_separation", 5)
	label.add_theme_constant_override(&"table_h_separation", 18)
	label.add_theme_constant_override(&"table_v_separation", 6)
	label.add_theme_stylebox_override(&"normal", StyleBoxEmpty.new())
	label.add_theme_stylebox_override(&"focus", StyleBoxEmpty.new())
	label.text = bbcode(markdown)
	label.meta_clicked.connect(func(meta: Variant) -> void: on_link.call(str(meta)))
	return label


static func bbcode(markdown: String) -> String:
	var source := _pattern("<!--[\\s\\S]*?-->").sub(markdown.replace("\r", ""), "", true)
	var blocks := PackedStringArray()
	var paragraph := PackedStringArray()
	var listed := PackedStringArray()
	var table: Array[PackedStringArray] = []
	var code := PackedStringArray()
	var fenced := false
	for raw in source.split("\n"):
		var line := raw.strip_edges()
		if line.begins_with("```") or line.begins_with("~~~"):
			if fenced:
				blocks.append(_code_block(code))
				code.clear()
			else:
				_flush(blocks, paragraph, listed, table)
			fenced = not fenced
			continue
		if fenced:
			code.append(raw)
			continue
		if line.begins_with("|"):
			if table.is_empty():
				_flush(blocks, paragraph, listed, table)
			table.append(_cells(line))
			continue
		if not table.is_empty():
			_flush(blocks, paragraph, listed, table)
		if line == "":
			_flush(blocks, paragraph, listed, table)
			continue
		var head := _pattern("^(#{1,6})\\s+(.+?)\\s*#*$").search(line)
		if head != null:
			_flush(blocks, paragraph, listed, table)
			blocks.append(_heading(head.get_string(2), head.get_string(1).length()))
			continue
		if _pattern("^([-*_])(\\s*\\1){2,}$").search(line) != null:
			_flush(blocks, paragraph, listed, table)
			continue
		var bullet := _pattern("^([-*+]|\\d+[.)])\\s+(.*)$").search(line)
		if bullet != null:
			if not paragraph.is_empty():
				_flush(blocks, paragraph, listed, table)
			var mark := bullet.get_string(1)
			var deep := mini((raw.length() - raw.strip_edges(true, false).length()) / 2, 4)
			listed.append("    ".repeat(deep) + ("[color=#%s]%s[/color]  " % [STYLE.palette().accent.to_html(false), "•" if mark.length() == 1 else mark]) + inline(bullet.get_string(2)))
			continue
		if not listed.is_empty():
			listed[listed.size() - 1] += " " + inline(line)
			continue
		var words := inline(line.trim_prefix(">").strip_edges())
		if words.strip_edges() != "":
			paragraph.append(words)
	if fenced and not code.is_empty():
		blocks.append(_code_block(code))
	_flush(blocks, paragraph, listed, table)
	return "\n\n".join(blocks)


## One line's marks. Code spans are set aside first, so nothing inside them is read as a mark.
static func inline(line: String) -> String:
	var spans := PackedStringArray()
	var text := line
	var span := _pattern("`+([^`]+)`+").search(text)
	while span != null:
		spans.append(span.get_string(1))
		text = text.substr(0, span.get_start()) + "\u0001%d\u0002" % (spans.size() - 1) + text.substr(span.get_end())
		span = _pattern("`+([^`]+)`+").search(text)
	text = _pattern("!\\[[^\\]]*\\]\\([^)]*\\)").sub(text, "", true)
	text = _pattern("<(https?://[^\\s>]+)>").sub(text, "$1", true)
	text = _pattern("</?[A-Za-z][^>]*>").sub(text, "", true)
	# Links leave the text before brackets are escaped, and return as tags after.
	var links: Array[PackedStringArray] = []
	var link := _pattern("\\[([^\\]]*)\\]\\(\\s*<?([^)\\s>]+)>?[^)]*\\)").search(text)
	while link != null:
		var named := link.get_string(1).strip_edges()
		if named != "":
			links.append(PackedStringArray([named, link.get_string(2)]))
		text = text.substr(0, link.get_start()) + ("\u0003%d\u0004" % (links.size() - 1) if named != "" else "") + text.substr(link.get_end())
		link = _pattern("\\[([^\\]]*)\\]\\(\\s*<?([^)\\s>]+)>?[^)]*\\)").search(text)
	text = _marks(_escape(text))
	for i in links.size():
		var address := links[i][1]
		var shown := _marks(_escape(links[i][0]))
		# A link inside the pack's repository leads nowhere from here.
		if (address.begins_with("https://") or address.begins_with("http://")) and not address.contains("]"):
			shown = "[color=#%s][url=%s]%s[/url][/color]" % [STYLE.palette().accent.to_html(false), address, shown]
		text = text.replace("\u0003%d\u0004" % i, shown)
	for i in spans.size():
		text = text.replace("\u0001%d\u0002" % i, "[code]%s[/code]" % _escape(spans[i]))
	return text


static func _marks(text: String) -> String:
	var out := _pattern("\\*\\*(.+?)\\*\\*").sub(text, "[b]$1[/b]", true)
	out = _pattern("(?<!\\w)__(.+?)__(?!\\w)").sub(out, "[b]$1[/b]", true)
	return _pattern("(?<![\\w*])\\*(?!\\s)([^*]+?)\\*(?![\\w*])").sub(out, "[i]$1[/i]", true)


static func _escape(text: String) -> String:
	return text.replace("[", "[lb]")


static func _heading(text: String, level: int) -> String:
	var size := STYLE.SIZE_HEADING if level <= 2 else STYLE.SIZE_BODY
	return "[font_size=%d][color=#%s][b]%s[/b][/color][/font_size]" % [size, STYLE.palette().text.to_html(false), inline(text)]


static func _code_block(lines: PackedStringArray) -> String:
	return "[color=#%s][code]%s[/code][/color]" % [STYLE.palette().muted.to_html(false), _escape("\n".join(lines))]


static func _cells(line: String) -> PackedStringArray:
	return line.trim_prefix("|").trim_suffix("|").replace("\\|", "\u0005").split("|")


static func _flush(blocks: PackedStringArray, paragraph: PackedStringArray, listed: PackedStringArray, table: Array[PackedStringArray]) -> void:
	if not paragraph.is_empty():
		blocks.append(" ".join(paragraph))
		paragraph.clear()
	if not listed.is_empty():
		blocks.append("\n".join(listed))
		listed.clear()
	if not table.is_empty():
		blocks.append(_table(table))
		table.clear()


static func _table(rows: Array[PackedStringArray]) -> String:
	var columns := clampi(rows[0].size(), 1, MAX_COLUMNS)
	var out := "[table=%d]" % columns
	for r in rows.size():
		if r == 1 and _pattern("^[\\s:|-]+$").search("|".join(rows[r])) != null:
			continue
		for c in columns:
			var cell := inline(rows[r][c].strip_edges().replace("\u0005", "|")) if c < rows[r].size() else ""
			out += "[cell]%s[/cell]" % ("[b]%s[/b]" % cell if r == 0 else cell)
	return out + "[/table]"


static func _pattern(source: String) -> RegEx:
	if not _patterns.has(source):
		_patterns[source] = RegEx.create_from_string(source)
	return _patterns[source]
