extends RefCounted

const Selftest := preload("res://examples/menu_selftest.gd")

## The Escape card is wholly on screen, run from menu_selftest.

## 16:9 and 4:3, and the logical size each leaves at a UI scale of 150%.
const SIZES: Array[Vector2i] = [Vector2i(1920, 1080), Vector2i(1600, 900), Vector2i(1280, 720),
	Vector2i(1024, 768), Vector2i(1066, 600), Vector2i(853, 480), Vector2i(682, 512)]

## Air the card keeps on every side.
const AIR := 8.0


static func run(host: Selftest) -> void:
	host._section("the Escape card fits the screen")
	for id in GSMenuThemes.stock().ids():
		var port := SubViewport.new()
		port.size = SIZES[0]
		host.add_child(port)
		var menu := host._menu()
		host.remove_child(menu)
		port.add_child(menu)
		var _t := menu.settings.set_value(&"ui_theme", String(id))
		var out := PackedStringArray()
		for size in SIZES:
			port.size = size
			menu.open(&"general")
			for _f in 3:
				await host.get_tree().process_frame
			var card := menu.screen._window.get_global_rect()
			if not card.has_area() or not Rect2(Vector2.ZERO, size).grow(-AIR).encloses(card):
				out.append("%s: %s" % [size, card])
			menu.close()
		host._check(out.is_empty(), "%s: the whole card is on screen at every size %s" % [id, out])
		host._free_menu(menu)
		port.queue_free()
		await host.get_tree().process_frame
