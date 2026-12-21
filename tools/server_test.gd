extends Node
## Testing a dedicated server (scripts/server.gd) from a joiner:
##   godot --headless --path . -- --join=127.0.0.1:25680 --server-test --name=Tester [--password=x]
## SERVER_TEST=leader (default): checks this player became party leader, changes the
## arena and mode through the server, readies up, and checks the match starts.
## Prints SERVER TEST PASS / FAIL lines, then quits.

var _fails := 0


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("SERVER TEST %s: %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		_fails += 1


func _wait(cond: Callable, secs: float) -> bool:
	var t := 0.0
	while t < secs:
		if cond.call():
			return true
		await get_tree().create_timer(0.25).timeout
		t += 0.25
	return cond.call()


func _run() -> void:
	var main := get_parent()
	var lobby: Node = main.lobby
	var me := func() -> int: return multiplayer.get_unique_id()
	var joined := await _wait(func() -> bool: return lobby.dedicated and Net.player_names.has(me.call()), 15.0)
	_check(joined, "joined a dedicated server (%s)" % lobby.server_name)
	if not joined:
		_finish()
		return
	_check(not Net.player_names.has(1), "the server isn't a player")
	var leader := await _wait(func() -> bool: return lobby.leader_id == me.call(), 3.0)
	_check(leader and lobby.can_control(), "first one in is the party leader")
	lobby.request_settings({"map": "casino", "mode": "team_deathmatch", "time_limit": 3, "bogus_key": 1, "bot_fill": "yes",
		"bots_fill_to": 3})
	var changed := await _wait(func() -> bool: return Net.settings.get("map") == "casino" and Net.mode() == "team_deathmatch", 5.0)
	_check(changed, "leader changed the arena and mode (map=%s mode=%s)" % [Net.settings.get("map"), Net.mode()])
	_check(not Net.settings.has("bogus_key") and Net.settings.get("bot_fill") is bool, "server ignored unknown keys and wrong types")
	lobby.set_ready(true)
	var counting := await _wait(func() -> bool: return lobby.auto_start_in >= 0.0 or lobby.phase == "match", 5.0)
	_check(counting, "everyone ready: the server counts down")
	var started := await _wait(func() -> bool: return lobby.phase == "match", 12.0)
	_check(started, "the match started by itself")
	var spawned := await _wait(func() -> bool: return Net.player_node(me.call()) != null, 20.0)
	_check(spawned, "spawned in the match on %s" % main.map_id)
	_check(Net.ai_ids().size() == 2, "bots filled up to the leader's 3 players (%d bots)" % Net.ai_ids().size())
	_finish()


func _finish() -> void:
	print("SERVER TEST DONE: %d failed" % _fails)
	get_parent().quit_game()
