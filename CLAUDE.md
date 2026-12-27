# GameSpice Menu

In-game menus as data: an Escape menu whose rows are views of GameSpice Settings, stock settings and pages every game shares, a key table, themes, the held Tab scoreboard, and the `net_stat` connection overlay. Extracted from game-airdrift's menu.

**The distributable is `addons/gs_menu/`.** It depends on gs-core, gs-ui, gs-input (gs-ui requires it) and gs-settings and nothing else; gs-audio, gs-fx, gs-player-controller and gs-server are reached duck-typed or through gs-core. Read the family [CLAUDE.md](../../CLAUDE.md) first, and gs-ui's and gs-settings' own, because this sits on both and keeps their rules.

Also requires **GameSpice Profile** (`GSProfileSet`, `GSProfile`, `GSProfileRuntime`, split from GameSpice Core): link `addons/gs_profile` next to `addons/gs_core`.

## Read before

| Read | Before |
| --- | --- |
| [docs/design.md](docs/design.md) | rows and pages, stock keys, themes, the key table, server rules, Escape and the pointer, help, the map menu and the loadout menu, `GSMenuSettings`, the scoreboard |
| [docs/net-stat.md](docs/net-stat.md) | changing how net_stat scales, where it sits or what it draws |

## Layout

| Path | What |
| --- | --- |
| `addons/gs_menu/core/` | `gs_menu_page.gd`, `_section.gd`, `_row.gd` (a page is data), `gs_menu_config.gd` (`apply_to_schema`), `gs_menu_bindings.gd` (the key table), `gs_menu_kit.gd`, `_palette.gd`, `_themes.gd` |
| `addons/gs_menu/runtime/` | `gs_menu.gd` (overlays, Escape, pointer, theme, server rules, toast), `gs_menu_applier.gd` (the one place a stock setting is applied), `gs_menu_settings.gd` (the node games subclass), `gs_menu_game_settings.gd` (the same node declared by a `core/gs_menu_game_spec.gd` spec, so a game needs no settings class), `gs_menu_maps.gd` (the map menu on M), `gs_menu_loadout.gd` (the loadout menu on B) |
| `addons/gs_menu/stock/gs_menu_stock.gd` | the stock keys, groups and pages; `declare`, `declare_net_stat`; the Video page: Quality preset, Display (window mode, window size, vsync, fps), Image, Texture quality, Advanced (GameSpice FX's `GSFxGraphics` keys, `keep_aspect`). Rows a renderer cannot honour are hidden (`has_mip_bias`, `has_aniso`, `has_fsr`, `has_ssao`) |
| `addons/gs_menu/stock/gs_menu_server.gd` | `GSMenuServer`: the Tools page, id `server` (Workbench, Map editor, Web interface), duck-typed over GameSpice Game's `gs_workbench` and `gs_map_edit` groups; shown whenever either node exists, and a tool the player may not use is disabled with its reason under it, never hidden. `examples/server_page_checks.gd` |
| `addons/gs_menu/core/gs_menu_graphics_presets.gd` | `GSMenuGraphicsPresets`: Low/Medium/High/Ultra/Custom; High is every key's default. The applier writes a chosen preset and turns a hand edit into Custom. `keep_aspect` off (default) makes the root stretch aspect expand, so a window of any shape has no bars; `window_size` sizes a windowed native window and remembers a resize. `examples/graphics_checks.gd`; `examples/aspect_probe.tscn` + `tools/aspect_shot.sh` (staging02) save 16:9, 21:9, 4:3 and portrait with and without bars |
| `addons/gs_menu/ui/` | `gs_menu_screen.gd`, `gs_menu_team_screen.gd` (`GSMenuTeamScreen`: the team cards, keys 1-9, arrows, pad; `runtime/gs_menu_teams.gd` asks the server over chat and `GSMenu.use_teams` binds the Period key), `_scoreboard.gd` (its window and the sizing to the view in `_scoreboard_frame.gd`), `_net_stat.gd`, `_help.gd`, `_picker.gd`, `_loadout_screen.gd`, `_layout_editor.gd`, `_key_button.gd`, `_switch.gd`, `gs_menu_screen_chrome.gd` (`GSMenuScreenChrome`: the header-bar toolbar and the row hover wrap, split from the screen), `gs_profile_editor_screen.gd` (`GSProfileEditorScreen`: kinds and ids of `GSProfileSet`s, one opened in GameSpice UI's `GSUiForm`; `save_target`/`reset_target` are callables, default GameSpice Core's user tier; not wired into any game; `examples/profile_editor_selftest`, `tools/profile_editor_shot.gd`), `gs_addon_config_editor_screen.gd` (`GSAddonConfigEditorScreen`: `add_file(addon, file, schema)`, Apply writes `GSAddonConfig.save_user`, Reset deletes the user file, `undo()` takes back the last edit; `GSMenu.use_mods(editor)` puts it behind a Mods action in Escape; needs `set_user_tier(true)`, so solo or listen host only; `examples/addon_config_editor_selftest`, `tools/addon_config_editor_shot.gd`) |
| `addons/gs_menu/ui/gs_item_settings_form.gd` | one workshop item in one game: On/Off and its declared settings, kept in `GSItemSettingsStore`; preload by path (the start menu and the in-game Workshop panel share it); `examples/item_settings_form_selftest` |
| `addons/gs_menu/gs_menu_api.gd` | the API level |
| `examples/` | `menu_selftest` (the suite), `start_menu_selftest` (loads every script in `start/` and `launch/`, opens each page at three sizes), `menu_demo` (what the screenshots render) |
| `tools/screenshot.sh` | every page, theme and screen, net_stat levels |

## Running and testing

```bash
godot --headless --path . --import
godot --headless --path . res://examples/menu_selftest.tscn
tools/screenshot.sh
```

- **`tools/screenshot.sh` is not optional after a visual change**: a menu is the thing no assertion can judge. Its first run found an engine error per unnamed row that the suite never drew. Look at `screenshots/theme_paper.png` after touching the kit: the light theme is where a hard-coded colour shows.
- A scene that fails to parse HANGS the render rather than failing it; parse-check `examples/menu_demo.gd` first.

## Rules that bite

- A row is a view of a setting: read when drawn, written when changed, applied only by `GSMenuApplier`. No Apply button, no Controls kept between draws. [design](docs/design.md#the-one-idea)
- A row's range and options come from its `GSSettingsDef`; a row whose setting is not declared is not drawn. [design](docs/design.md#the-one-idea)
- Stock keys and scopes never change; a game overrides a default in `GSMenuConfig.settings`, and leaves out what it cannot apply with `declare(..., except)`. [design](docs/design.md#the-stock-keys-are-a-contract)
- Every stock key is covered by `APPLIES`, `APPLIED_BY_MENU` or `LEFT_TO_THE_GAME`, and has a row; the suite enforces it. [design](docs/design.md#the-stock-keys-are-a-contract)
- `GSMenuConfig.apply_to_schema` runs before `settings.setup()`, or an added theme is reset at every start. [design](docs/design.md#themes-go-into-the-schema-before-the-settings-load)
- A theme change rebuilds the screen; never walk the tree to recolour. [design](docs/design.md#themes-go-into-the-schema-before-the-settings-load)
- A game's HUD follows the theme and `hud_scale` through `follow_hud(root, accent)` (through `has_method` in a delivered game); Console's HUD (the same plates as Midnight's) is dark and the default (Midnight stays for a game that sets `theme` to it), the bright one is Arcade; an accent theme never sets plate, text or ink. [design](docs/design.md#the-hud-follows-the-theme)
- Rebinding a taken key swaps; compare effective bindings (`stored()`, in GameSpice UI's current spelling), never stored text. [design](docs/design.md#the-keys-table)
- A second key on one action is an extra row (`add_extra`), never a second `add` (which replaces the row) nor a second `GSInputBinding.apply` (which wipes the action). The wheel is `add_wheel_jump()` in a game with nothing to switch, `add_wheel_weapons(prev, next)` in one with weapons; `add_movement()` includes neither. [design](docs/design.md#extra-keys-and-the-wheel)
- A row whose default moves declares the old one: `keys.renamed(&"bind_x", ["OLD"])` before `add_to_schema`; `settle` (run by both `apply_all`s) gives a key two rows are stored on to the row whose default it is. [design](docs/design.md#a-default-that-moved)
- A server may hide and clamp, never set or read; a clamped row shows the player's own choice. [design](docs/design.md#a-server-may-hide-and-clamp-it-may-never-set-or-read)
- Help is on H (`gs_menu_help`, `bind_help`) and Escape has Help & commands and Leave in every game by default; `GSMenuSettings` adds the help row and does the stock Leave. Nothing else in a game's table may default to H. [design](docs/design.md#help-on-h-and-leave-in-every-game)
- The map menu is on M (`gs_menu_maps`, `bind_maps`) in every game with more than one map: `use_maps(rows_fn, change_fn)`; solo it changes directly, connected it asks the server (`/mapmenu`, the `map_menu` notice, GameSpice Vote's `GSVoteMapMenu`). Nothing else in a game's table may default to M. A map choice never reaches the game's `picked`. A Game modes tab (`-`) exists only when the game provides mode rows; none by default. [design](docs/design.md#the-map-menu-on-m-in-every-game)
- Both map choosers take a map's picture and phase (release, beta, alpha, pre-alpha; `game/map_phases.json`, else the map's `meta.phase`) from `runtime/gs_menu_map_info.gd`; never give one chooser its own source. [design](docs/design.md#map-pictures-and-phases)
- The loadout menu is on B (`gs_menu_loadout`, `bind_loadout`) in every game where players choose what they carry (`GSMenuSettings.loadout_menu`): `use_loadout(offer_fn, choose_fn, decorate_fn)`; the offer is the server's (GameSpice Loadout's `offer_for`, over `/loadout` and the `loadout_menu` notice connected), the art and statistics the client's; the draft is sent once, on close; a choice is remembered per account on the client (`remember_as`, `restore`) and follows the signed-in account (`gs_menu_loadout_sync.gd`, found by path in GameSpice Settings, silent without it). Nothing else in such a game's table may default to B. [design](docs/design.md#the-loadout-menu-on-b)
- `GSMenu` owns overlays, Escape and the pointer; while anything is open every key is the menu's. [design](docs/design.md#the-pointer-escape-and-overlays-one-list)
- The scoreboard is held, not opened: it closes on release wherever that arrives and takes the pointer only after a right click, which keeps it open; a game's own key handling calls `release()`, not `close()`. [design](docs/design.md#the-scoreboard-the-servers-numbers-held)
- Voice is a stock group: `voice_mode`, `voice_input_device`, and the Push to talk key (`bind_voice_talk` on `gs_voice_talk`, V) that `GSMenuSettings` adds to a game's table. The applier binds whatever is published as `gs_voice_client`; a server with voice off hides `VOICE_ROWS` through `GSMenu.hide_rows`, never through the server's own rules. Never name GameSpice Voice. [design](docs/design.md#voice)
- Never name GameSpice Server: the scoreboard feed and net_stat's meter are duck-typed or GameSpice Core's. [design](docs/design.md#the-scoreboard-the-servers-numbers-held), [net_stat](docs/net-stat.md)
- `GSMenuNetStat.follow` connects a method, never a lambda capturing the overlay. [net_stat](docs/net-stat.md)
- **A delivered game that uses `GSMenu*` needs a client shell built with gs-menu in it**; in an older shell every script naming `GSMenu` fails to parse. Tag gs-menu, lock it in gs-server-deploy and rebuild the shell before publishing such a game ([gs-server-deploy releases](../gs-server-deploy/docs/releases.md)).

## Who uses it

Every game uses GameSpice Menu's Tab scoreboard. The Escape menu: game-airdrift (where it came from), the `mg-*` games, game-zombie-zone, game-hide-n-seek, game-hungario (its `GSConfig` keys read into the document with `from_config`, and its old GameSpice UI files migrated once) and GameSpice Game Template through `GSMenuSettings`; game-playlot (Escape only; its spawn menu and server browser stay on its own stack); game-fatal-contact (with its server browser as a page).

- **Console is the default theme and `ghost` is its flag.** `GSMenuPalette.ghost` 1 makes `GSMenuKit` draw flat ghost buttons, small-radius fields, a bottom edge and shadow on the window, hover rows and a monospace scoreboard (`kit.ghost()`, `kit.table_font()`); a scoreboard row's box is cached and shared, so a redraw allocates none. Switch at run time with the `ui_theme` setting; a game restyles by `GSMenuThemes.add` with `base: console`. [design](docs/design.md#the-consoles-layout-is-theme-tokens)
- **The console layout is the tokens `header_bar`, `dense`, `mono` and `corner`**, never the theme id; node names are the same in both layouts, and a new screen asks `kit.dense()` / `kit.header_bar()`. [design](docs/design.md#the-consoles-layout-is-theme-tokens)
