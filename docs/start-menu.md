<p align="right"><a href="../README.md">← Back to README</a></p>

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

`--connect <ws://host:port>` (after `--`, with optional `--udp`, `--transport`, `--auth-code`) joins that server with no start menu first; a failed join or leaving opens the menu with the reason.

| Feature | Needs |
|---|---|
| Map picker | `maps`, or `maps_script` with `static func start_menu_maps()` returning ids or `{id, name, solo_only}`; a `solo_only` map is downloaded when picked and cannot be hosted. A console-driven server also needs `map_command`. |
| Game modes and other options | `modes` and `options`, below; GameSpice Game's `gs_game_start_options.gd` in the build. Without it only the bot count is shown. |
| Maps from map packs | GameSpice Game's `gs_game_start_content.gd` lists what the game's packs and `collections` publish; a picked map is downloaded before the match starts. The context's `maps_note` is a line under the maps, such as that the list could not be loaded. |
| Map pictures | `res://game/map_previews/<id>.webp` (or `.jpg`) in the game, for its own maps and for pack maps; else `previews/<id>.webp` (or `.jpg`, `.png`) in the map pack, read without downloading the pack. A pack map's thumbnail is a 320x180 `.jpg` with a committed `.jpg.import` holding `importer="keep"`, so a build carries the 13 KB file and not an imported copy eight times that. A map without one gets a drawn banner. |
| Background picture | `res://game/start_background.jpg` (1920x1080, imported), or another path in `background`. |
| Register server in TMC | GameSpice Server Query (`register/`) and GameSpice Server in the export; `id` is the app slug. |

### Game modes

A mode in `start.json` is `{id, name, detail}`, the default first. One mode is shown as a fixed line, so every game names its mode. Optional keys:

| Key | Effect |
|---|---|
| `set` | `{option key: value}` sent with the mode, for a mode that is an option in the game (`{"pg_arena_on": true}`). |
| `only` | `"solo"` or `"host"`: offered for that kind of match only. |
| `needs_map` | `true`: no "Default map"; one of the mode's maps is always chosen. |
| `quick_play` | `false`: the game's servers do not report this mode, so Quick Play does not search by it and shows its maps as a filter. |

A map says which modes it hosts with `modes`; without it, a map (a pack's too) whose `map_kind` is a mode's `id` hosts that mode alone, and any other map hosts all. The play page lists every mode's maps whichever mode is chosen, with a filter chip per mode ("All" first), and picking a map the chosen mode cannot host chooses a mode that can.

### First opening

The native launcher builds the play page two frames after the menu draws (`prepare_page`), so the click that opens it does not build it. Map pictures that are there at once are loaded three per frame.

### Console

With GameSpice Console in the build, the menu has a Console button and answers the console key. A setting is saved in the game's settings document. A value the menu cannot apply yet is stored, and applied when a solo or self-hosted match starts; `stored` lists them and `unset <name>` forgets one.

### Options

An option in `start.json` is `{key, label, type, default}` with `min`, `max`, `step` (numbers), `choices` (`[{value, label}]`) and `description`.

- `tab: "advanced"` puts the option on the Advanced tab, in the card its `group` names. What a player sets is kept in `user://gs_menu_start_choices.json`; "Reset to defaults" forgets it.
- `key` is the cvar's own name, or `<prefix>_<config field>` where the two differ; the field spelling reaches both kinds of match. The menu writes every value into `GS_START_OPTIONS`; the game's config binder takes them in solo, and the server sets the cvars when hosting.
- `modes` limits an option to some modes; `only` (`"solo"` or `"host"`) to one kind of match. List nothing the game ignores: run GameSpice Game's `res://addons/gs_game/qa/gs_game_start_probe.tscn` in the game (`-- --host` for the server), which fails on an option that did not arrive.
- The client shell carries a copy: run gs-server-deploy's `tools/sync_start_data.py` after a change.
