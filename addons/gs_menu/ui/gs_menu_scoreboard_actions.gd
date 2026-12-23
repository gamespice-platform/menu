class_name GSMenuScoreboardActions
extends RefCounted

## The stock entries of a scoreboard row's context menu, found by duck typing: each looks its addon up in GameSpice Core's [GSRegistry] by service name and calls plain methods, so nothing here names GameSpice Profile, Moderation, Friends or Report, and an entry whose addon is not installed is simply unavailable (and so not shown).
## An action is `{"id": StringName, "title": String, "available": Callable(row) -> bool, "run": Callable(row)}`. A game's own [method GSMenuScoreboardPlayers.add_row_action] with the same id replaces a stock one.
## Services (register them with `GSRegistry.register(name, node)`):
## [br]`gs_profile_view`: `open_profile(user_id: String)`.
## [br]`gs_voice_look_mute`: `set_gag(peer: int, on: bool)`, `is_gagged(peer)`, `set_muted(peer, on)`, `is_muted(peer)`; the peer is the row's `peer`, else an integer `id`.
## [br]`gs_moderation`: `ban_uid(uid, reason)`, and `viewer_may_moderate() -> bool` (absent counts as no: a ban is never offered to a viewer the service has not cleared).
## [br]`gs_friends`: `send_request(user_id)`, and `find_friend(user_id)` (a friend already is not offered again).
## [br]`gs_report`: `submit(fields)` with `{reporter, kind, category, target, text}`; the reporter is [member GSMenuScoreboardPlayers.viewer_user_id] or the `you` row's `user_id`.

const SERVICE_PROFILE := &"gs_profile_view"
const SERVICE_VOICE := &"gs_voice_look_mute"
const SERVICE_MODERATION := &"gs_moderation"
const SERVICE_FRIENDS := &"gs_friends"
const SERVICE_REPORT := &"gs_report"

const VIEW_PROFILE := &"view_profile"
const GAG := &"gag"
const MUTE := &"mute"
const FRIEND := &"add_friend"
const REPORT := &"report"
const BAN := &"ban"


## The stock actions in menu order. [param players] supplies the view-profile signal and the viewer's id.
static func stock(players: GSMenuScoreboardPlayers) -> Array[Dictionary]:
	return [
		_action(VIEW_PROFILE, "View profile",
			func(row: Dictionary) -> bool: return players.profile_requested.get_connections().size() > 0 or _has(SERVICE_PROFILE, &"open_profile"),
			func(row: Dictionary) -> void: players.activate_row(row)),
		_action(FRIEND, "Add friend",
			func(row: Dictionary) -> bool: return _has(SERVICE_FRIENDS, &"send_request") and not _is_friend(row),
			func(row: Dictionary) -> void: _svc(SERVICE_FRIENDS).call(&"send_request", _uid(row))),
		_action(GAG, "Gag voice",
			func(row: Dictionary) -> bool: return _peer(row) >= 0 and _has(SERVICE_VOICE, &"set_gag") and not _flag(SERVICE_VOICE, &"is_gagged", _peer(row)),
			func(row: Dictionary) -> void: _svc(SERVICE_VOICE).call(&"set_gag", _peer(row), true)),
		_action(&"ungag", "Unmute voice",
			func(row: Dictionary) -> bool: return _peer(row) >= 0 and _has(SERVICE_VOICE, &"set_gag") and _flag(SERVICE_VOICE, &"is_gagged", _peer(row)),
			func(row: Dictionary) -> void: _svc(SERVICE_VOICE).call(&"set_gag", _peer(row), false)),
		_action(MUTE, "Mute (voice and chat)",
			func(row: Dictionary) -> bool: return _peer(row) >= 0 and _has(SERVICE_VOICE, &"set_muted") and not _flag(SERVICE_VOICE, &"is_muted", _peer(row)),
			func(row: Dictionary) -> void: _svc(SERVICE_VOICE).call(&"set_muted", _peer(row), true)),
		_action(&"unmute", "Unmute (voice and chat)",
			func(row: Dictionary) -> bool: return _peer(row) >= 0 and _has(SERVICE_VOICE, &"set_muted") and _flag(SERVICE_VOICE, &"is_muted", _peer(row)),
			func(row: Dictionary) -> void: _svc(SERVICE_VOICE).call(&"set_muted", _peer(row), false)),
		_action(REPORT, "Report",
			func(row: Dictionary) -> bool: return _has(SERVICE_REPORT, &"submit") and players.viewer_id() != "" and players.viewer_id() != _uid(row),
			func(row: Dictionary) -> void: _svc(SERVICE_REPORT).call(&"submit", {
				"reporter": players.viewer_id(), "kind": "player", "category": "scoreboard",
				"target": _uid(row), "text": "Reported from the scoreboard"})),
		_action(BAN, "Ban",
			func(row: Dictionary) -> bool: return _has(SERVICE_MODERATION, &"ban_uid") and _has(SERVICE_MODERATION, &"viewer_may_moderate") \
				and bool(_svc(SERVICE_MODERATION).call(&"viewer_may_moderate")) and players.viewer_id() != _uid(row),
			# A coroutine in the service is started and left to finish.
			func(row: Dictionary) -> void: _svc(SERVICE_MODERATION).call(&"ban_uid", _uid(row), "Banned from the scoreboard")),
	]


static func _action(id: StringName, title: String, available: Callable, run: Callable) -> Dictionary:
	return {"id": id, "title": title, "available": available, "run": run}


static func _svc(name: StringName) -> Object:
	return GSRegistry.get_service(name)


static func _has(name: StringName, method: StringName) -> bool:
	var s := GSRegistry.get_service(name)
	return s != null and s.has_method(method)


static func _flag(name: StringName, method: StringName, peer: int) -> bool:
	var s := GSRegistry.get_service(name)
	return s != null and s.has_method(method) and bool(s.call(method, peer))


static func _uid(row: Dictionary) -> String:
	return str(row.get("user_id", ""))


static func _is_friend(row: Dictionary) -> bool:
	var s := GSRegistry.get_service(SERVICE_FRIENDS)
	return s != null and s.has_method(&"find_friend") and s.call(&"find_friend", _uid(row)) != null


## The row's network peer for voice: `peer`, else an integer `id`; -1 when it has none.
static func _peer(row: Dictionary) -> int:
	if row.has("peer"):
		return int(row["peer"])
	var id: Variant = row.get("id", null)
	if id is int:
		return id
	return int(id) if id is String and (id as String).is_valid_int() else -1
