# Start menu (`addons/gs_menu/start/`)

```gdscript
var menu: Control = load("res://addons/gs_menu/start/gs_start_menu.gd").new()
add_child(menu)
menu.setup({"game_id": "fatal-contact", "game_name": "Fatal Contact", "maps": [{"id": "de_x", "name": "X"}]})
menu.solo_requested.connect(_on_solo)
```

The signals and methods are in `gs_start_menu.gd`.

## Look and layout

| Rule | Why |
|---|---|
| A page scrolls in `gs_start_scroll.gd` (`STYLE.page_body` makes one), never in a bare `ScrollContainer` with `follow_focus`. | A page takes the focus as it opens, before it has a layout. A bare container scrolls to a place that does not exist yet and stays there until the window is resized. |
| A page with a view inside it (an open pack in the Workshop) has `on_back() -> bool` and returns `true` when it closed that view. | Escape, the gamepad cancel button and Back all go through `go_back`, so each closes the inner view first and the page second. |
| Fill a parent with `set_anchors_and_offsets_preset`, not `set_anchors_preset`. | The second keeps the old size, so the menu stays small until a resize. |
| Dialogs and popovers are `gs_start_overlay.gd` (`ask`, `hang`), added to the menu, not `ConfirmationDialog` or `PopupPanel`. | They share the menu's look, Escape and focus. |
| Fields, chips, tabs, cards and empty states come from `gs_start_style.gd`. | One font, one size scale, one corner radius. |
| The menu scales itself up in a window over 1920x1080 only when the game has no stretch mode, and puts the scale back when it hides. | Such a game draws one to one, so a 4K menu would be half size. |

After a visual change run `tools/screenshot.sh start 1152x648 1920x1080` and look at the pictures. It opens every page without resizing the window, and fails if one starts scrolled.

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
