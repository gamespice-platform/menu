# Start menu (`addons/gs_menu/start/`)

```gdscript
var menu: Control = load("res://addons/gs_menu/start/gs_start_menu.gd").new()
add_child(menu)
menu.setup({"game_id": "fatal-contact", "game_name": "Fatal Contact", "maps": [{"id": "de_x", "name": "X"}]})
menu.solo_requested.connect(_on_solo)
```

The signals and methods are in `gs_start_menu.gd`.

## Optional context keys

| Key | Used by | Meaning |
|---|---|---|
| `default_port`, `default_web_port` | Play | Self-host defaults (6070, 6065). |
| `settings_menu` | Settings | The game's `GSMenu` or `GSMenuSettings`. Without it, a `GSMenu` in the tree is used. |
| `settings_namespace`, `settings_directory` | Settings | The settings document when there is no game menu (`game_id`, `user://settings`). |
| `credits` | Credits | Array of entries or credits file paths. |
| `map_manifests` | Credits | Map manifests, read with gs-map's `works()`. |

## Credits file

A game ships `res://credits.json` or `res://game/credits.json`; a content addon ships `res://addons/<name>/credits.json`.

```json
{"entries": [{"category": "weapons", "name": "Rifle", "author": "Someone", "licence": "CC BY 4.0", "url": "https://example.org", "note": "Modified"}]}
```

`category` is `weapons`, `avatars`, `sounds`, `maps` or `other`; only `name` is required. Workshop content is not listed here.

## Native builds (`addons/gs_menu/launch/`)

`gs_native_start.tscn` is a game's exported first scene; its data is `res://game/start.json` (keys in `gs_native_start.gd`).

| Feature | Needs |
|---|---|
| Map picker | `maps`, or `maps_script` with `static func start_menu_maps()` returning ids or `{id, name, solo_only}`; a `solo_only` map is downloaded when picked and cannot be hosted. A console-driven server also needs `map_command`. |
| Background picture | `res://game/start_background.jpg` (1920x1080, imported), or another path in `background`. |
| Register server in TMC | GameSpice Server Query (`register/`) and GameSpice Server in the export; `id` is the app slug. |
