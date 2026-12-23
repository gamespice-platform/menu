extends RefCounted

## The remembered loadout follows the account, run from menu_selftest.

const GAME := "menu_sync_test"


class FakeAuth:
	extends Node

	signal signed_in(identity: Variant)
	signal signed_out

	var document: Dictionary = {}
	var puts := 0

	func is_signed_in() -> bool:
		return true

	func account_key() -> String:
		return "menu-sync-player"

	func get_app(_path: String, _query: Dictionary = {}) -> GSResult:
		return GSResult.success({"document": document.duplicate(true), "updated_at": 1})

	func put_app(_path: String, body: Dictionary) -> GSResult:
		puts += 1
		document = JSON.parse_string(JSON.stringify(body["document"]))
		return GSResult.success({"updated_at": 2})


static func run(host: Node) -> void:
	host._section("The remembered loadout follows the account")
	var kept := FileAccess.get_file_as_string(GSMenuLoadout.REMEMBER_FILE)
	var _rm := DirAccess.remove_absolute(GSMenuLoadout.REMEMBER_FILE)

	var here := GSMenuLoadout.new()
	here.remember_as(GAME)
	host._check(here.remembered().is_empty(), "with nobody signed in there is nothing, and no error")
	here._remember({"primary": "rifle"})
	host._check(here.remembered() == {"primary": "rifle"} and here.remembered_at() > 1, "a guest's choice is filed and stamped")

	var sync: Node = here._loadout_sync._sync
	await host.get_tree().process_frame
	sync.marker_store = GSSettingsStoreMemory.new()
	var auth := FakeAuth.new()
	host.add_child(auth)
	GSRegistry.register(&"gs_auth_client", auth)
	await sync.sync()
	var section: Dictionary = auth.document.get("loadouts", {})
	host._check(section.get(GAME) == {"primary": "rifle"}, "signing in sends it to the account")

	var newer := int(Time.get_unix_time_from_system() * 1000.0) + 60000
	auth.document = {"loadouts": {GAME: {"primary": "launcher", "bad": 3}, "other": {"primary": "bow"}, "_stamps": {GAME: newer}}}
	auth.signed_in.emit(null)
	await sync.sync()
	host._check(here.remembered() == {"primary": "launcher"}, "a newer choice from another machine is taken, text only")
	host._check(here.remembered_at() == newer, "with the time it was made")

	var puts := auth.puts
	await sync.sync()
	host._check(auth.puts == puts, "and is not sent straight back")
	var late := GSMenuLoadout.new()
	late.remember_as(GAME, "second")
	host._check(late.remembered() == {"primary": "launcher"}, "a loadout set up after the sign-in has the choice at once")

	here._remember({"primary": "pistol"})
	await sync.sync()
	section = auth.document["loadouts"]
	host._check(here.remembered() == {"primary": "pistol"} and section.get(GAME) == {"primary": "pistol"},
		"a choice made here afterwards wins, though the other machine's clock runs ahead")

	auth.document = {"loadouts": {"other": {"primary": "bow"}}}
	auth.signed_in.emit(null)
	await sync.sync()
	host._check((auth.document["loadouts"] as Dictionary).get("other") == {"primary": "bow"}, "another game's loadout is left as it was")

	GSRegistry.unregister(&"gs_auth_client")
	sync.queue_free()
	auth.queue_free()
	await host.get_tree().process_frame
	var f := FileAccess.open(GSMenuLoadout.REMEMBER_FILE, FileAccess.WRITE)
	f.store_string(kept if kept != "" else "{}")
	f.close()
