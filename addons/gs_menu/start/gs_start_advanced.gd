extends Control
## The play page's Advanced tab: a card per option `group`, side by side where the page is wide enough,
## scrolling as one. The page owns the fields and their controls; this only lays them out.

const STYLE := preload("gs_start_style.gd")
const CARD_WIDTH := 440.0
## What an option with `tab: "advanced"` and no `group` is filed under.
const OTHER := "Other"

signal reset_asked

var _cards: HFlowContainer = null
var _groups: Dictionary[String, PanelContainer] = {}


func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var body := STYLE.page_body(self, 0.0)
	_cards = HFlowContainer.new()
	_cards.add_theme_constant_override(&"h_separation", 14)
	_cards.add_theme_constant_override(&"v_separation", 14)
	body.add_child(_cards)
	var foot := HFlowContainer.new()
	foot.add_theme_constant_override(&"h_separation", 14)
	body.add_child(foot)
	var reset := STYLE.button("Reset to defaults")
	reset.name = "Reset"
	reset.pressed.connect(func() -> void: reset_asked.emit())
	foot.add_child(reset)
	var note := STYLE.text("Kept for next time.", true)
	note.autowrap_mode = TextServer.AUTOWRAP_OFF
	note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(note)


func clear() -> void:
	for card: PanelContainer in _groups.values():
		_cards.remove_child(card)
		card.queue_free()
	_groups.clear()


func add(group: String, field: Control) -> void:
	var title := group if group != "" else OTHER
	if not _groups.has(title):
		var card := STYLE.card(title)
		card.custom_minimum_size.x = CARD_WIDTH
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		STYLE.card_body(card).add_theme_constant_override(&"separation", 12)
		_groups[title] = card
		_cards.add_child(card)
	STYLE.card_body(_groups[title]).add_child(field)


## Hides the cards whose every field is hidden. True when any card is left.
func offer() -> bool:
	var any := false
	for card: PanelContainer in _groups.values():
		var shown := false
		for child in STYLE.card_body(card).get_children():
			if child is VBoxContainer:  # a field; the other child is the card's title
				shown = shown or (child as Control).visible
		card.visible = shown
		any = any or shown
	return any
