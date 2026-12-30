<p align="right"><a href="../README.md">← Back to README</a></p>

# Examples

The usage snippets that used to sit in class doc comments.

## gs_menu_bindings

```gdscript
var keys := GSMenuBindings.new()
keys.add_movement()                                   # gs_fps_* — WASD, Space, Ctrl
keys.add(&"mygame_reload", &"bind_reload", "Reload", "R", "Combat")
keys.add_to_schema(schema)                            # one binding setting per row
keys.apply_all(settings)                              # onto the InputMap, at boot
```

## gs_menu_config

```gdscript
{
  "brand_mark": "air", "brand_name": "drift",
  "theme": "ember", "themes_allowed": ["ember", "paper", "contrast"],
  "themes_file": "res://ui/themes.json",
  "pages_hidden": ["audio"], "rows_hidden": ["render_scale", "raw_input"],
  "settings": {
    "field_of_view": {"default": 90, "min": 75, "max": 120},
    "shake_scale":   {"default": 0.0},
    "window_mode":   {"options": ["windowed", "fullscreen"]}
  },
  "rows": {"fx_quality": {"title": "Particles", "description": "At the gates."}},
  "fps_choices": [0, 60, 144, 240]
}
```

## gs_menu_kit

```gdscript
var kit := GSMenuKit.new(themes.named(&"ember"))
kit.font = preload("res://ui/my_font.ttf")
kit.size_body = 16
```

## gs_menu_page

```gdscript
var page := GSMenuPage.make(&"gameplay", "Gameplay", "Your style and your view.")
page.section("View").add(GSMenuRow.toggle(&"show_own_body", "Your own body"))
menu.add_page(page, &"video")        # before Video
```

## gs_menu_row

```gdscript
GSMenuRow.toggle(&"show_fps", "Frame rate counter", "In the top-right corner.")
GSMenuRow.slider(&"master_volume", "Master").formatted(GSMenuRow.FORMAT_PERCENT)
GSMenuRow.select(&"window_mode", "Window")          # options from the setting itself
GSMenuRow.live_toggle("Flashlight", "", is_on, set_on).enabled_when(server_allows)
GSMenuRow.button("Arrange", "Drag the HUD around.", "Move HUD elements", open_editor)
GSMenuRow.custom("Name", "", func(kit): return LineEdit.new())
```

## gs_menu_themes

```gdscript
var themes := GSMenuThemes.stock()          # the eight this addon ships
themes.add(my_palette)                       # a game's own
themes.load_json("res://ui/themes.json")     # or a file of them
themes.keep_only(["midnight", "paper"])      # an operator's choice of which to offer
```

## gs_menu

```gdscript
var menu := GSMenu.new()
menu.settings = settings                       # a GSSettingsManager, set up
menu.bindings = keys                           # a GSMenuBindings
menu.config = config                           # a GSMenuConfig; null is the stock one
menu.help_action = &"mygame_help"              # optional: H is gs_menu_help already
menu.theme_action = &"mygame_theme_next"       # optional: a key that cycles themes
add_child(menu)
menu.setup()                                   # the stock pages, the themes, the screens
menu.page(&"general").section("HUD").add(GSMenuRow.toggle(&"show_speed", "Speed"))
menu.action_requested.connect(func(id): if id == &"leave": leave())
menu.overlays_changed.connect(func(open): sampler.suspended = open)
```

## gs_menu (apply_server_rules)

```gdscript
{
  "rows_hidden":  ["field_of_view"],        # left off every page
  "pages_hidden": ["audio"],
  "themes":       ["midnight", "contrast"], # offered; the player's own stays if allowed
  "clamps":       {"field_of_view": 100},   # through gs-settings' policy
  "leave_text":   "Disconnect"
}
```

## gs_menu_applier

```gdscript
var applier := GSMenuApplier.new()
applier.settings = settings
applier.bindings = keys
add_child(applier)
applier.bind_audio(audio)                  # a GSAudioManager, or its mixer
applier.bind_fx(fx)                        # a GSFxManager, or its config
applier.bind_look(sampler.tunables)        # sensitivity and invert
applier.bind_camera(camera)                # field of view
applier.on(&"show_own_body", func(v, _why): player.show_own_body = v)
applier.setup()                            # connects, and applies everything now
```

## gs_menu_loadout

```gdscript
var loadout := menu.use_loadout(
	func() -> Variant: return await game.loadouts.offer_for(my_key),      # solo: the offer
	func(picks: Dictionary) -> Variant: return await game.choose(picks),  # solo: save them
	func(slot_id: String, choice: Dictionary) -> Dictionary:              # art and numbers
		return {"icon": icons[choice.id], "stats": stats_for(choice.id)})
loadout.remember_as("fc", account_name)
loadout.restore()      # after joining: re-sends what this account chose last time
```

## gs_menu_maps

```gdscript
var maps := menu.use_maps(
	func() -> Array: return [{"id": "dm_atrium", "name": "Atrium", "mode": "Deathmatch",
		"thumbnail": "res://maps/atrium.png", "current": true}, ...],
	func(id: StringName) -> GSResult: return world.change_map_now(id))
```

## gs_menu_settings

```gdscript
var settings := GSMenuSettings.new()
settings.directory = "user://my_game_settings"
settings.app_namespace = &"my_game"
settings.schema = my_schema()          # null is the stock set
add_child(settings)
settings.setup()                       # loads, applies everything, builds the menu
settings.bind_look(sampler.tunables)
settings.bind_camera(camera)
settings.bind_audio(audio)
settings.menu_state_changed.connect(func(open): sampler.suspended = open)
```

## gs_menu_stock

```gdscript
var schema := GSSettingsSchema.new()
GSMenuStock.declare(schema)                 # audio, video, controls, comfort, interface
# ... the game's own settings ...
config.apply_to_schema(schema)               # the developer's defaults and ranges

var pages := GSMenuStock.pages()            # General, Video, Audio, Controls
```

## gs_addon_config_editor_screen

```gdscript
var ed := GSAddonConfigEditorScreen.new()
add_child(ed)
ed.add_file("gs-weapon", "tuning.yml", schema, "Weapon tuning")
ed.open("gs-weapon", "tuning.yml")   # Apply saves to the user tier; Reset deletes the file
```

## gs_menu_frame_clock

```gdscript
var clock := GSMenuFrameClock.new()
clock.start(get_tree())
# ... later, any number of frames on:
var s := clock.summary(1.0)   # {fps, mean_ms, worst_ms, physics_ms, steps, ...}
```

## gs_menu_layout_editor

```gdscript
editor.target = hud
editor.pieces = {&"timer": "Timer", &"keys": "Keys"}
editor.saved.connect(func(text): settings.set_value(&"hud_positions", text))
editor.open()
```

## gs_menu_loadout_screen

```gdscript
screen.open({
	"choose": true, "budget": 7, "note": "",
	"slots": [{"id": "primary", "name": "Primary", "current": "rifle", "fixed": false,
		"choices": [{"id": "rifle", "name": "Rifle", "cost": 2, "tags": ["automatic"],
			"icon": rifle_texture, "detail": "Full auto, steady at range",
			"stats": [{"label": "Damage", "value": 0.4, "text": "24"}, ...]}]}]})
screen.committed.connect(func(picks: Dictionary): send(picks))   # slot -> item, changed only
```

## gs_menu_net_stat

```gdscript
net_stat 1    # numbers: frame rate, ping and jitter, in and out, loss
net_stat 2    # and a graph of what arrives, by channel, with ping drawn across it
net_stat 3    # and what leaves, where each frame went, prediction, the server's frame
net_stat 0    # off
net_stat_graph 0     # the chosen level's numbers without its graphs
net_stat_opacity 40  # see-through panel, 1-100 percent
```

## gs_menu_picker

```gdscript
picker.title_text = "Change map — this server"
picker.open([{"id": "surf_intro", "name": "Surf Intro", "tags": ["tier 1"], "current": true}])
picker.chosen.connect(func(id): change_map(id))
# in the host's input handler, while it is open:
if picker.key(event.keycode): get_viewport().set_input_as_handled()
```

## gs_menu_scoreboard

```gdscript
var board := menu.scoreboard                      # GSMenu builds one; Tab holds it open
board.columns = GSMenuScoreboard.default_columns()
board.add_column({"key": &"kills", "title": "K"}, &"score")   # before Score
board.feed_from(link)                             # the server's roster, while held
# or, offline / for a game's own numbers:
board.source = func() -> Dictionary: return {"server": {...}, "players": [...]}
board.decorate = func(row): row["avatar"] = faces.get(row["id"])
```

## gs_menu_screen

```gdscript
var screen := GSMenuScreen.new()
screen.kit = GSMenuKit.new(themes.named(&"midnight"))
screen.settings = settings
screen.bindings = keys
screen.pages = GSMenuStock.pages()
add_child(screen)
screen.open()
```

## gs_profile_editor_screen

```gdscript
var ed := GSProfileEditorScreen.new()
add_child(ed)
ed.add_set(npc_set, "NPCs")
ed.open("npc", "zombie")   # Apply saves to the player's user tier by default
```

## gs_menu_game_spec

```gdscript
var spec := GSMenuGameSpec.new()
spec.brand_name = "Wipeout"
spec.settings_dir = "user://wipeout_settings"
spec.app_namespace = &"wipeout"
spec.ambient_text = "Quiet sounds under the course."
spec.bindings_maker = func() -> GSMenuBindings: return WoBindings.make()
spec.help_about = "Get round the course as fast as you can."
spec.help_cards = [["Points", "Finishing earns points by place."]]
var settings := GSMenuGameSettings.new(spec)         # or a shim: func _init(): super(spec_for())
```

Hooks for what a plain spec cannot say, all optional: `has_fov` (false for a 2D game), `base_schema` (a callable returning the schema the game's settings start from), `extra_defs` / `late_defs` (more settings before / after the ambient pair), `extra_rows` (`[page, section, GSMenuRow]`), `page_makers` (`[callable returning a GSMenuPage, before_page_id]`), `migrations` (schema version -> `func(doc) -> doc`), `fov_transform`, `before_setup` (`func(settings, store) -> store`, for a game's one-off file migration), `config_settings` and `manage_pointer`.
