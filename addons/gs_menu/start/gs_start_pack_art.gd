extends Control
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
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture = API.frame(Vector2.ZERO)
	add_child(picture)
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _draw() -> void:
	var p := STYLE.palette()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_id * 7919 + 17
	var tint := p.accent
	tint.h = wrapf(tint.h + rng.randf_range(-HUE_SPREAD, HUE_SPREAD), 0.0, 1.0)
	var base := p.surface.lerp(tint, 0.10)
	base.a = 1.0
	draw_style_box(STYLE.kit().box(base, RADIUS, Color(tint, 0.22), 1), Rect2(Vector2.ZERO, size))
	var middle := size * 0.5
	var unit := minf(size.x, size.y)
	_contours(rng, tint, unit)
	draw_circle(middle, unit * 0.34, Color(base, 0.88), true, -1.0, true)
	draw_arc(middle, unit * 0.34, 0.0, TAU, 64, Color(tint, 0.35), 1.5, true)
	match kind:
		"map":
			_map(middle, unit * 0.2, tint)
		"weapon":
			_crosshair(middle, unit * 0.2, tint)
		"npc", "avatar", "wearable":
			_figure(middle, unit * 0.2, tint)
		_:
			_cube(middle, unit * 0.2, tint)


## Height lines around a point off centre, like a survey map.
func _contours(rng: RandomNumberGenerator, tint: Color, unit: float) -> void:
	var from := Vector2(size.x * rng.randf_range(0.15, 0.85), size.y * rng.randf_range(0.1, 0.9))
	var waves := rng.randi_range(3, 5)
	var turn := rng.randf_range(0.0, TAU)
	var points := PackedVector2Array()
	var steps := 72
	points.resize(steps + 1)
	for ring in range(1, 15):
		var radius := unit * 0.16 * ring
		for i in steps + 1:
			var angle := TAU * i / steps
			var bend := 1.0 + 0.10 * sin(angle * waves + turn) + 0.06 * sin(angle * (waves + 2) - turn + ring * 0.25)
			points[i] = from + Vector2.from_angle(angle) * radius * bend
		draw_polyline(points, Color(tint, 0.20 if ring % 4 == 0 else 0.09), 1.0, true)


func _map(at: Vector2, r: float, tint: Color) -> void:
	# A folded sheet of three panels and a pin.
	var top := -r * 0.55
	var low := r * 0.75
	var fold := r * 0.28
	for i in 3:
		var left := at.x - r + r * 2.0 * i / 3.0
		var right := left + r * 2.0 / 3.0
		var a := fold if i % 2 == 1 else 0.0
		var b := 0.0 if i % 2 == 1 else fold
		var panel := PackedVector2Array([Vector2(left, at.y + top + a), Vector2(right, at.y + top + b), Vector2(right, at.y + low + b), Vector2(left, at.y + low + a)])
		draw_colored_polygon(panel, Color(tint, 0.30 if i % 2 == 1 else 0.16))
		panel.append(panel[0])
		draw_polyline(panel, Color(tint, 0.9), 2.0, true)
	var pin := at + Vector2(r * 0.25, -r * 0.35)
	draw_colored_polygon(PackedVector2Array([pin + Vector2(-r * 0.24, r * 0.12), pin + Vector2(r * 0.24, r * 0.12), pin + Vector2(0, r * 0.62)]), tint)
	draw_circle(pin, r * 0.28, tint, true, -1.0, true)
	draw_circle(pin, r * 0.11, STYLE.palette().surface, true, -1.0, true)


func _crosshair(at: Vector2, r: float, tint: Color) -> void:
	draw_arc(at, r * 0.72, 0.0, TAU, 48, tint, 2.0, true)
	for i in 4:
		var way := Vector2.from_angle(TAU * i / 4.0)
		draw_line(at + way * r * 0.4, at + way * r * 1.05, tint, 2.5, true)
	draw_circle(at, 2.5, tint, true, -1.0, true)


func _figure(at: Vector2, r: float, tint: Color) -> void:
	draw_circle(at + Vector2(0, -r * 0.42), r * 0.4, tint, true, -1.0, true)
	var body := PackedVector2Array()
	for i in 25:
		var angle := PI + PI * i / 24.0
		body.append(at + Vector2(cos(angle) * r * 0.85, r * 0.9 + sin(angle) * r * 0.8))
	draw_colored_polygon(body, Color(tint, 0.55))
	draw_polyline(body, tint, 2.0, true)


func _cube(at: Vector2, r: float, tint: Color) -> void:
	var rim := PackedVector2Array()
	for i in 7:
		rim.append(at + Vector2.from_angle(TAU * i / 6.0 - PI * 0.5) * r)
	draw_colored_polygon(PackedVector2Array([rim[5], rim[0], rim[1], at]), Color(tint, 0.3))
	draw_polyline(rim, tint, 2.0, true)
	for i: int in [1, 3, 5]:
		draw_line(at, rim[i], tint, 2.0, true)
