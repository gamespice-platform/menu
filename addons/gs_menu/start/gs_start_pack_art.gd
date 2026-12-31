extends GSSimStartPackNode
## A Workshop pack's picture: the site's image once it arrives, a drawn plate for its kind until
## then or when it has none. The drawing is seeded by the pack's id, so two map packs differ.

const STYLE := preload("gs_start_style.gd")
const API := preload("gs_start_api.gd")
const RADIUS := 8
## How far a pack's tint may lean from the theme's accent, in hue.
const HUE_SPREAD := 0.09

var kind: String = ""
var seed_id: int = 0
var picture: TextureRect = null


static func plate(size_min: Vector2, pack_kind: String, id: int) -> Control:
	var art: Control = new()
	art.set(&"kind", pack_kind)
	art.set(&"seed_id", id)
	art.custom_minimum_size = size_min
	return art


func _init() -> void:
	set_palette(STYLE.palette())
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture = API.frame(Vector2.ZERO)
	add_child(picture)
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
