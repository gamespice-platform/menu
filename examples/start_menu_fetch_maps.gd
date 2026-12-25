extends RefCounted
## A `maps_script` with one map the game downloads itself, for `start_menu_selftest.gd`.

static var asked: Array = []
static var why := ""


static func start_menu_maps() -> Array[Dictionary]:
	return [{"id": "far", "name": "Far", "delivery": "game"}]


static func fetch_start_map(id: String, host: Node, _progress: Callable) -> String:
	await host.get_tree().process_frame
	asked.append(id)
	return why
