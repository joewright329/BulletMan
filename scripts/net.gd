extends Node
## Autoload "Net": connection, player names and the deathmatch score.
## The host (peer id 1) is the authority for names, scores and damage.

signal roster_changed
signal kill_feed(text: String)
signal match_over(winner_name: String)
signal hit_confirmed
signal hit_predicted                           # a joiner's own shot looked like a hit (instant marker)
signal kill_confirmed                          # your shot or blast finished someone
signal kill_detail(victim: int, how: String)   # who you just killed, and how: "head", "melee", "blast" or "" (killer's computer)
signal medal_earned(medal: String)             # you earned a medal (HUD, sounds)
signal damage_taken(from: Vector3)             # you were hurt from this spot
signal stats_changed                           # Net.stats.table was updated
# Sound hooks: emitted on every peer, for every player.
signal weapon_fired(peer_id: int, weapon_id: String)
signal reload_started(peer_id: int, weapon_id: String)
signal footstep(peer_id: int, surface: String)
signal jumped(peer_id: int)
signal landed(peer_id: int)
signal slide_started(peer_id: int)
signal melee_swung(peer_id: int)
signal emoted(peer_id: int, move: String)   # someone taunted: wave, shrug, bow or fistpump (every peer)
signal explosion(position: Vector3)
signal player_died(peer_id: int)
signal player_spawned(peer_id: int)
signal weapon_picked(peer_id: int, weapon_id: String)
signal powerup_picked(peer_id: int, kind: String)
signal match_started(mode: String)
signal settings_changed
signal pinged(position: Vector3, peer_id: int)   # a marker appeared (yours or a teammate's)
signal dry_fired(peer_id: int)                  # you pulled the trigger on an empty gun (local player)
signal countdown_tick(n: int)                    # match start: 3, 2, 1, then 0 for GO (every peer)
signal shield_broken(peer_id: int)               # someone's shield just popped (every peer)
signal shield_recharging(peer_id: int)           # someone's shield started coming back (every peer)
signal shield_full(peer_id: int)                 # someone's shield is full again (every peer)
signal bullet_impact(position: Vector3, surface: String)  # a shot landed: "flesh", "shield" or "world"
signal hit_landed(kind: String)                  # your shot landed: shield, shield_break, flesh, head, kill
signal host_ended(host_name: String)             # joiner: the host closed the game on purpose

const PORT := 24680
const MAX_PLAYERS := 6  # hosting from your own computer: the free Tailscale plan allows 6 people
const SERVER_MAX_PLAYERS := 8  # the cloud server (no Tailscale) can take up to this many (server.cfg max_players)
const KILLS_TO_WIN := 10  # default only: use kills_to_win()
const RESTART_DELAY := 15.0  # long enough to read the post-match stats
## Kill feed wording when nobody else gets the kill, by cause "w" (map hazards use these).
const SELF_DEATHS := {"fall": "fell to their death", "drown": "drowned", "molten": "fell in the molten steel",
	"cart": "got run over by a mine cart", "cold": "froze", "rocket": "blew themselves up",
	"grenade": "blew themselves up", "sticky": "blew themselves up", "prox": "stepped on their own mine",
	"remote": "blew themselves up", "bouncer": "blew themselves up", "crossbow": "pinned themselves", "laser": "walked into a laser",
	"barrel": "blew themselves up"}
const Packs := preload("res://scripts/packs.gd")
const GunGame := preload("res://scripts/gun_game.gd")
const Weapons := preload("res://scripts/weapons.gd")
const Keybinds := preload("res://scripts/keybinds.gd")
const Loadout := preload("res://scripts/loadout.gd")
## Custom game settings. The host sets these (menu or command line) before hosting;
## everyone gets a copy when they join. Read them with Net.settings["..."].
## Game modes. Kill and time limits apply to all of them; teams are Red and Blue.
## "kills" and "time" are each mode's default kill limit (a team's total in team modes)
## and time limit in minutes, picked from bot playtests (Dec 2026): about 3 to 5 minutes
## a match with 4 players, and the time limit stops a slow map dragging on.
## "points": modes scored by time on the hill or with the ball (1 point a second),
## first to "points" wins. "teams": Red against Blue.
const MODES := {
	"deathmatch": {"label": "Free for All", "kills": 10, "time": 10, "teams": false},
	"team_deathmatch": {"label": "Team Deathmatch", "kills": 25, "time": 10, "teams": true},
	"ctf": {"label": "Capture the Flag", "kills": 25, "time": 10, "teams": true},
	"koth": {"label": "King of the Hill", "kills": 0, "time": 10, "teams": false, "points": 60},
	"team_koth": {"label": "Team King of the Hill", "kills": 0, "time": 10, "teams": true, "points": 100},
	"oddball": {"label": "Oddball", "kills": 0, "time": 10, "teams": false, "points": 60},
	"team_oddball": {"label": "Team Oddball", "kills": 0, "time": 10, "teams": true, "points": 100},
	"gungame": {"label": "Gun Game", "kills": 0, "time": 10, "teams": false},
}
const TEAM_NAMES := ["Red", "Blue"]
const BOT_NAMES := ["Bot Biscuit", "Bot Noodle", "Bot Pickles", "Bot Waffles", "Bot Gravy", "Bot Muffin"]
const CHAR_IDS := ["chef", "sheriff", "fish", "ape", "businessman", "skeleton", "alien", "chicken", "hitari", "wizard"]
const TEAM_COLORS := [Color(0.95, 0.25, 0.2), Color(0.25, 0.5, 1.0)]
const DEFAULT_SETTINGS := {
	"mode": "deathmatch",
	"kills_to_win": 10,       # 0 = no kill limit (a team's total in Team Deathmatch). Per mode: MODES
	"captures_to_win": 3,     # Capture the Flag
	"points_to_win": 60,      # King of the Hill and Oddball: seconds on the hill or with the ball
	"time_limit": 10,         # minutes, 0 = none (most kills when time runs out wins)
	"respawn_time": 5.0,      # seconds
	"powerups": true,         # Overshield, Camo, Speed, Damage on the map
	"grenade_pickups": true,  # grenade pickups on the map
	"equipment": true,        # Bubble Shield, Regenerator, Drainer, Cover, Flare, Jammer on the map
	"start_grenades": 2,      # frags you spawn with
	"map_pack": "classic",    # Packs.MAP_PACKS: what the weapon spots hold
	"start_pack": "classic",  # Packs.START_PACKS: what you spawn with
	"player_packs": false,    # each player picks their own start pack
	"modifiers": [],          # any of Packs.MODIFIERS: one_hit, melee_only, paintball, big_head
	"bot_skill": "normal",    # easy / normal / hard: how well bots play (bot.gd SKILLS)
	"motion_tracker": true,   # the radar: enemies who move fast or fire show as red dots
	"weather": true,          # timed weather and events on the maps (looks and sound only)
	"bots_fill_to": 0,        # with bot_fill: bots fill up to this many players, 0 = every slot
}
## Deaths the map deals out (no point lost; the last person to hurt you gets the kill).
const HAZARD_DEATHS := ["fall", "drown", "molten", "cart", "cold", "laser"]
const PUSHED_DEATHS := {"fall": "a long drop", "drown": "a watery grave", "molten": "the molten steel",
	"cart": "the mine cart", "cold": "the deep freeze", "laser": "the lasers"}
const StatsScript := preload("res://scripts/match_stats.gd")

var player_names: Dictionary = {}  # peer id -> String
var kills: Dictionary = {}         # peer id -> int
var deaths: Dictionary = {}        # peer id -> int
var recent_deaths: Array = []      # server: [time s, victim position, killer position] of kills in the last few seconds (spawn picker)
var local_name := "Player"
var match_running := true
var slots: Dictionary = {}         # peer id -> colour slot 0..7, in join order
var bot := false                   # set by --bot: a playtest bot drives the local player
var test_loadout := ""             # --loadout=random (or a weapon id): testing, spawn with that
var test_port := PORT              # --port=N: testing, host on another port (parallel bot runs)
var max_players := MAX_PLAYERS     # players this match takes: MAX_PLAYERS, or the cloud server's max_players (told to joiners)
var play_logs := OS.has_environment("BM_PLAYLOG")  # testing: KILLLOG/SPAWNLOG lines on a dedicated server too
var dedicated := false             # this copy is a dedicated server (scripts/server.gd): it hosts but doesn't play
var _pending_names: Dictionary = {}  # server: peer id -> name, until the lobby lets them in
var join_password := ""            # joiner: the password to send to a server that asks for one
var _match_gen := 0                # stops an old restart timer touching a newer match
var stats: Node                    # match_stats.gd: per-player stats and medals
var settings: Dictionary = DEFAULT_SETTINGS.duplicate(true)
var player_packs: Dictionary = {}  # peer id -> start pack id (when settings.player_packs)
var my_pack := "classic"           # the start pack this player picked
var time_left := 0.0               # seconds left in a timed match (every peer counts down)
var teams: Dictionary = {}         # peer id -> 0 (Red) or 1 (Blue), in team modes
var team_scores: Array = [0, 0]    # team kills (Team Deathmatch), captures (CTF) or points
var points: Dictionary = {}        # peer id -> points (King of the Hill, Oddball, free for all)
var characters: Dictionary = {}    # peer id -> character id (the lobby fills this)
const COUNTDOWN := 3.0             # 3-2-1 before a match: nobody moves or shoots
const READY_TIMEOUT := 15.0        # the most the host waits for slow loaders
var countdown_left := 0.0          # every peer counts down; players are frozen meanwhile
var waiting_for_players := false   # host is waiting for everyone to finish loading the map
var _waiting_ids: Array = []       # host: who hasn't finished loading yet
# Drop-outs. Someone whose connection drops mid-match can join again with the same
# name and carry on with their score, team and stats (host keeps them here meanwhile).
var _away: Dictionary = {}         # host: lower-case name -> what they had when they dropped
# Connection health. The host sends a small beat every BEAT_EVERY; a joiner that hasn't
# heard one for a while shows a "connection problem" banner instead of a frozen game.
const BEAT_EVERY := 0.25
const ENET_TIMEOUT_MIN := 3000     # ms: how soon ENet may give up on a silent connection
const ENET_TIMEOUT_MAX := 8000     # ms: the longest it waits (its default is 30 s of frozen game)
var last_beat := 0.0               # joiner: when we last heard the host (seconds, ticks clock)
var _beat_t := 0.0
var heard: Dictionary = {}         # host: peer id -> when we last heard their beat
var _closing_peer: MultiplayerPeer = null  # host leaving: the old connection, kept a moment to say goodbye
var _closing_left := 0.0


## Host, testing: how often players' hit claims were believed or turned down (lag checks).
var audit: Dictionary = {}


## Host: this player's round trip to the host, in seconds (0 for the host and bots).
func rtt_of(id: int) -> float:
	if id <= 1 or not multiplayer.has_multiplayer_peer():
		return 0.0
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet == null:
		return 0.0
	var pp := enet.get_peer(id)
	return float(pp.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)) / 1000.0 if pp else 0.0


func audit_add(key: String) -> void:
	audit[key] = int(audit.get(key, 0)) + 1


func _ready() -> void:
	stats = StatsScript.new()
	stats.name = "Stats"
	add_child(stats)
	_setup_input()
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)


func host(port: int = PORT) -> Error:
	var peer := ENetMultiplayerPeer.new()
	# A dedicated server isn't a player, so every slot is for people. (Room for one
	# extra connection, so a full server can say "it's full" instead of timing out.)
	if not dedicated:
		max_players = MAX_PLAYERS
	var err := peer.create_server(port, max_players + 1 if dedicated else max_players - 1)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	_reset_state()
	if not dedicated:
		_register(1, local_name)
		player_packs[1] = my_pack
	_apply_map_pack()
	return OK  # the clock starts with begin_match(), when the host starts from the lobby


func join(address: String, port: int = PORT) -> Error:
	max_players = MAX_PLAYERS  # until a cloud server says it takes more
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, port)
	if err != OK:
		return err
	var hp := peer.get_peer(1)
	if hp:
		hp.set_timeout(32, ENET_TIMEOUT_MIN, ENET_TIMEOUT_MAX)
	multiplayer.multiplayer_peer = peer
	_reset_state()
	last_beat = Time.get_ticks_msec() / 1000.0
	return OK


func leave() -> void:
	var old := multiplayer.multiplayer_peer
	var hosting := old is ENetMultiplayerPeer and multiplayer.is_server() \
		and old.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED and not multiplayer.get_peers().is_empty()
	if hosting:
		# Tell everyone first, so they go back to the title at once with a clear
		# message (not a frozen game). The old connection stays open a moment so
		# the message gets through even if a packet is lost, then closes.
		_host_closing.rpc(local_name)
		(old as ENetMultiplayerPeer).host.flush()
		_closing_peer = old
		_closing_left = 0.6
	elif old:
		old.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_reset_state()


@rpc("authority", "call_remote", "reliable")
func _host_closing(host_name: String) -> void:
	host_ended.emit(host_name)


@rpc("authority", "call_remote", "unreliable")
func _beat() -> void:
	last_beat = Time.get_ticks_msec() / 1000.0


@rpc("any_peer", "call_remote", "unreliable")
func _beat_up() -> void:
	if multiplayer.is_server():
		heard[multiplayer.get_remote_sender_id()] = Time.get_ticks_msec() / 1000.0


## Joiner: seconds since we last heard from the host (0 when hosting or offline).
func host_silence() -> float:
	var p := multiplayer.multiplayer_peer
	if p == null or p is OfflineMultiplayerPeer or multiplayer.is_server() \
			or p.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return 0.0
	return Time.get_ticks_msec() / 1000.0 - last_beat


## The fighter a player picked in the menu ("sheriff", ...), or null.
func character_of(id: int) -> Variant:
	return characters.get(id)


## Host: a match starts (from the lobby). Fresh scores, stats and clock.
func begin_match() -> void:
	if not multiplayer.is_server():
		return
	_match_gen += 1
	_away.clear()
	for id in player_names.keys():
		kills[id] = 0
		deaths[id] = 0
	match_running = true
	stats.reset()
	stats.server_send()
	_sync_roster.rpc(player_names, kills, deaths, slots)
	_reset_team_scores()
	_reset_gun_game()


## Host: freeze everyone until these players have loaded the map (or a timeout),
## then count 3-2-1 and start the clock.
func server_wait_for(ids: Array) -> void:
	if not multiplayer.is_server():
		return
	_waiting_ids = ids.filter(func(id) -> bool: return int(id) > 1)  # people who join (not the host or fill bots)
	if _waiting_ids.is_empty():
		_server_countdown()
		return
	_countdown.rpc(0.0, true)
	var gen := _match_gen
	get_tree().create_timer(READY_TIMEOUT).timeout.connect(func() -> void:
		if gen == _match_gen and waiting_for_players:
			_waiting_ids.clear()
			_server_countdown())


## Host: a player finished loading. Tell them where the countdown is.
func server_player_ready(id: int) -> void:
	if not multiplayer.is_server():
		return
	_countdown.rpc_id(id, countdown_left, waiting_for_players)
	if waiting_for_players and id in _waiting_ids:
		_waiting_ids.erase(id)
		if _waiting_ids.is_empty():
			_server_countdown()


func _server_countdown() -> void:
	_countdown.rpc(COUNTDOWN, false)
	var gen := _match_gen
	get_tree().create_timer(COUNTDOWN).timeout.connect(func() -> void:
		if gen == _match_gen:
			_start_clock())


@rpc("authority", "call_local", "reliable")
func _countdown(secs: float, waiting: bool) -> void:
	countdown_left = secs
	waiting_for_players = waiting


func is_frozen() -> bool:
	return waiting_for_players or countdown_left > 0.0


## Host: everyone is going back to the lobby. Stops the clock and any pending restart.
func end_match_to_lobby() -> void:
	if not multiplayer.is_server():
		return
	_match_gen += 1
	_away.clear()
	match_running = false
	time_left = 0.0
	_sync_clock.rpc(0.0)
	_countdown.rpc(0.0, false)


func kills_to_win() -> int:
	if is_points_mode() or is_gun_game():
		return 0  # won on points, or by climbing the Gun Game ladder
	return int(settings.get("kills_to_win", KILLS_TO_WIN))


## King of the Hill and Oddball: scored in points (a second on the hill or with the ball).
func is_points_mode() -> bool:
	return MODES[mode()].has("points")


func points_to_win() -> int:
	return int(settings.get("points_to_win", 60))


## Host: give points for holding the hill or the ball (to the player, or their team).
func server_add_points(id: int, amount: int = 1) -> void:
	if not multiplayer.is_server() or not match_running or not player_names.has(id):
		return
	stats.add(id, "objective", amount)
	if is_team_mode():
		server_team_score(team_of(id), amount)
		return
	points[id] = int(points.get(id, 0)) + amount
	_sync_points.rpc(points)
	if points_to_win() > 0 and int(points[id]) >= points_to_win():
		_server_end_match(name_of(id))


@rpc("authority", "call_local", "reliable")
func _sync_points(p: Dictionary) -> void:
	points = p
	roster_changed.emit()


## A match modifier that locks everyone to a set of weapons (Packs.MODIFIERS "lock"), or {}.
func weapon_lock() -> Dictionary:
	for m in settings.get("modifiers", []):
		if Packs.MODIFIERS.has(m) and Packs.MODIFIERS[m].has("lock"):
			return Packs.MODIFIERS[m]["lock"]
	return {}


## Gun Game (gun_game.gd): each player's step on the weapon ladder, from 0. Host decides.
var gg_level := {}
signal gun_game_changed


func is_gun_game() -> bool:
	return mode() == "gungame"


## Gun Game: the weapon this player should be holding now.
func gg_weapon(id: int) -> String:
	return GunGame.weapon_at(gg_level_of(id))


## Testing: GG_TEST_START=N starts everyone on step N of the ladder.
func gg_level_of(id: int) -> int:
	return int(gg_level.get(id, int(OS.get_environment("GG_TEST_START")) if bot else 0))


func _reset_gun_game() -> void:
	gg_level.clear()
	if multiplayer.multiplayer_peer and multiplayer.is_server():
		_sync_gun_game.rpc(gg_level)


@rpc("authority", "call_local", "reliable")
func _sync_gun_game(levels: Dictionary) -> void:
	gg_level = levels
	gun_game_changed.emit()


## Host: a kill in Gun Game. A kill with your ladder weapon moves you up one; a beat-down
## with a gun knocks the victim back one. Returns true if the killer has just won.
func _server_gun_game_kill(killer: int, victim: int, cause: Dictionary) -> bool:
	var w := str(cause.get("w", ""))
	var changed := false
	var beat_down := (w == "melee" or bool(cause.get("melee", false))) and w not in ["machete", "pan"]
	if beat_down and gg_level_of(victim) > 0:
		gg_level[victim] = gg_level_of(victim) - 1
		changed = true
		server_announce("%s got knocked back to the %s" % [name_of(victim), Weapons.def(gg_weapon(victim))["name"]])
		_gg_arm(victim)
	if w == gg_weapon(killer):
		var lvl := gg_level_of(killer) + 1
		gg_level[killer] = lvl
		changed = true
		if lvl >= GunGame.steps():
			_sync_gun_game.rpc(gg_level)
			_server_end_match(name_of(killer))
			return true
		if lvl == GunGame.steps() - 1:
			server_announce("%s has the Golden Frying Pan!" % name_of(killer))
		_gg_arm(killer)
	if changed:
		_sync_gun_game.rpc(gg_level)
	return false


## Host: hand a living player their current ladder weapon.
func _gg_arm(id: int) -> void:
	var pl := player_node(id)
	if pl and pl.alive:
		pl._gg_weapon.rpc_id(pl.owner_peer(), gg_weapon(id))


## Guns don't fire (Melee Only, Swords Only).
func guns_off() -> bool:
	return has_mod("melee_only") or bool(weapon_lock().get("guns_off", false))


## No grenades at all (some weapon-lock modifiers).
func grenades_off() -> bool:
	return is_gun_game() or has_mod("melee_only") or bool(weapon_lock().get("no_grenades", false))


## Oddball: is this player carrying the ball?
func holds_ball(id: int) -> bool:
	for o in get_tree().get_nodes_in_group("oddball"):
		return o.state == "carried" and int(o.carrier) == id
	return false


func has_mod(m: String) -> bool:
	return m in settings.get("modifiers", [])


## Host, before hosting: apply settings. Also feeds the map pack to the weapon spots.
## Bots that fill empty slots run on the host. Their ids are negative.
func is_ai(id: int) -> bool:
	return id < 0


func ai_ids() -> Array:
	return player_names.keys().filter(func(i) -> bool: return int(i) < 0)


## People in the game (not bots, and not a dedicated server itself).
func human_ids() -> Array:
	return player_names.keys().filter(func(i) -> bool: return int(i) > 0)


## How many players bots fill the match up to: 0 when bots are off, else settings.bots_fill_to
## (0 = every slot), never more than max_players.
func bots_fill_to() -> int:
	if not bool(settings.get("bot_fill", false)):
		return 0
	var n := int(settings.get("bots_fill_to", 0))
	return max_players if n <= 0 else clampi(n, 1, max_players)


## Host: add bots until there are bots_fill_to() players (when settings.bot_fill is on).
## Returns the new bot ids; main.gd spawns them.
func server_fill_bots() -> Array:
	var added: Array = []
	if not multiplayer.is_server() or not bool(settings.get("bot_fill", false)):
		return added
	var used_names := player_names.values()
	var next_id := -1
	while player_names.size() < bots_fill_to():
		while player_names.has(next_id):
			next_id -= 1
		var bot_name: String = BOT_NAMES[0]
		for n in BOT_NAMES:
			if not n in used_names:
				bot_name = n
				break
		used_names.append(bot_name)
		var taken := characters.values()
		var free_chars := CHAR_IDS.filter(func(c) -> bool: return not c in taken)
		characters[next_id] = (free_chars if not free_chars.is_empty() else CHAR_IDS).pick_random()
		_register(next_id, bot_name)
		added.append(next_id)
	if not added.is_empty():
		var lobby = get_tree().current_scene.get("lobby")
		if lobby and lobby.has_method("_broadcast"):
			lobby._broadcast()
	return added


## Host: take a bot out (a person joined, or the match is over). Returns the id or 0.
func server_remove_bot(id: int = 0) -> int:
	if id == 0:
		var ids := ai_ids()
		if ids.is_empty():
			return 0
		id = ids[0]
	player_names.erase(id)
	kills.erase(id)
	deaths.erase(id)
	slots.erase(id)
	characters.erase(id)
	teams.erase(id)
	stats.forget(id)
	_sync_roster.rpc(player_names, kills, deaths, slots)
	_server_assign_teams()
	return id


func mode() -> String:
	var m := str(settings.get("mode", "deathmatch"))
	return m if MODES.has(m) else "deathmatch"


func is_team_mode() -> bool:
	return bool(MODES[mode()].get("teams", false))


## 0 (Red), 1 (Blue), or -1 outside team modes.
func team_of(id: int) -> int:
	return int(teams.get(id, -1)) if is_team_mode() else -1


func same_team(a: int, b: int) -> bool:
	return a != b and team_of(a) >= 0 and team_of(a) == team_of(b)


func team_color(id: int) -> Color:
	var t := team_of(id)
	return TEAM_COLORS[t] if t >= 0 else Color.WHITE


## Host: put everyone on a team, keeping teams even (2v2, 2v1...).
func _server_assign_teams() -> void:
	if not multiplayer.has_multiplayer_peer() or not multiplayer.is_server():
		return
	for id in teams.keys():
		if not player_names.has(id):
			teams.erase(id)
	var ids := player_names.keys()
	ids.sort_custom(func(a, b) -> bool: return slot_of(a) < slot_of(b))
	var count := [0, 0]
	for id in ids:
		if teams.has(id):
			count[int(teams[id])] += 1
	for id in ids:
		if not teams.has(id):
			var t := 0 if count[0] <= count[1] else 1
			teams[id] = t
			count[t] += 1
	# Rebalance if someone left and it's now 3v1 or worse.
	while absi(count[0] - count[1]) > 1:
		var big := 0 if count[0] > count[1] else 1
		for i in range(ids.size() - 1, -1, -1):
			if int(teams[ids[i]]) == big:
				teams[ids[i]] = 1 - big
				count[big] -= 1
				count[1 - big] += 1
				break
	_sync_teams.rpc(teams, team_scores)


@rpc("authority", "call_local", "reliable")
func _sync_teams(t: Dictionary, scores: Array) -> void:
	teams = t
	team_scores = scores
	roster_changed.emit()


## Host: a team scored (a kill in Team Deathmatch, a capture in CTF).
func server_team_score(team: int, amount: int = 1) -> void:
	if not match_running or team < 0:
		return
	team_scores[team] = int(team_scores[team]) + amount
	_sync_teams.rpc(teams, team_scores)
	var goal := int(settings.get("kills_to_win", KILLS_TO_WIN)) if mode() == "team_deathmatch" \
		else (points_to_win() if is_points_mode() else int(settings.get("captures_to_win", 3)))
	if goal > 0 and int(team_scores[team]) >= goal:
		_server_end_match("%s team" % TEAM_NAMES[team])


func _reset_team_scores() -> void:
	team_scores = [0, 0]
	points.clear()
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		_sync_points.rpc(points)
	_server_assign_teams()
	for group in ["ctf", "objective"]:
		for c in get_tree().get_nodes_in_group(group):
			c.server_reset()


func apply_settings(s: Dictionary) -> void:
	s = with_mode_defaults(s)
	for k in s.keys():
		settings[k] = s[k]
	_apply_map_pack()
	if multiplayer.multiplayer_peer and multiplayer.is_server():
		_sync_settings.rpc(settings)
		_server_assign_teams()


## Changing mode moves the kill and time limits to the new mode's defaults, unless
## the host had already picked their own (or picks them in the same change).
func with_mode_defaults(s: Dictionary) -> Dictionary:
	if not s.has("mode") or not MODES.has(str(s["mode"])) or str(s["mode"]) == mode():
		return s
	var old: Dictionary = MODES[mode()]
	var new: Dictionary = MODES[str(s["mode"])]
	var out := s.duplicate()
	if not out.has("kills_to_win") and int(settings.get("kills_to_win", 0)) == int(old["kills"]):
		out["kills_to_win"] = int(new["kills"])
	if not out.has("time_limit") and int(settings.get("time_limit", 0)) == int(old["time"]):
		out["time_limit"] = int(new["time"])
	if new.has("points") and not out.has("points_to_win") \
			and (not old.has("points") or int(settings.get("points_to_win", 0)) == int(old["points"])):
		out["points_to_win"] = int(new["points"])
	return out


func _apply_map_pack() -> void:
	var pack: Dictionary = Packs.MAP_PACKS.get(str(settings.get("map_pack", "classic")), Packs.MAP_PACKS["classic"])
	Loadout.override = pack["override"]
	if has_mod("melee_only"):
		Loadout.override = Packs.MAP_PACKS["melee"]["override"]
	var lock := weapon_lock()
	if not lock.is_empty():
		Loadout.override = lock["spots"]


@rpc("authority", "call_local", "reliable")
func _sync_settings(s: Dictionary) -> void:
	settings = s
	_apply_map_pack()
	settings_changed.emit()


## The start pack this player spawns with: their own pick when players choose, else the host's.
func start_pack_of(id: int) -> Dictionary:
	var pick := str(settings.get("start_pack", "classic"))
	if settings.get("player_packs", false):
		if id == multiplayer.get_unique_id():
			pick = my_pack
		elif player_packs.has(id):
			pick = str(player_packs[id])
	if is_gun_game():
		return {"weapons": [gg_weapon(id), gg_weapon(id)]}
	if has_mod("melee_only"):
		return {"weapons": ["machete", "rifle"]}
	var lock := weapon_lock()
	if not lock.is_empty():
		return {"weapons": lock["weapons"]}
	return Packs.START_PACKS.get(pick, Packs.START_PACKS["classic"])


## A player picks their own start pack (used when settings.player_packs is on).
func submit_pack(pack: String) -> void:
	my_pack = pack
	if multiplayer.multiplayer_peer and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		_submit_pack.rpc_id(1, pack)


@rpc("any_peer", "call_local", "reliable")
func _submit_pack(pack: String) -> void:
	if multiplayer.is_server() and Packs.START_PACKS.has(pack):
		player_packs[multiplayer.get_remote_sender_id()] = pack
		_sync_packs.rpc(player_packs)


@rpc("authority", "call_local", "reliable")
func _sync_packs(p: Dictionary) -> void:
	player_packs = p


func name_of(id: int) -> String:
	return str(player_names.get(id, "Player %d" % id))


## The player node for a peer id, or null.
func player_node(id: int) -> Node:
	for p in get_tree().get_nodes_in_group("players"):
		if p.peer_id == id:
			return p
	return null


func slot_of(id: int) -> int:
	return int(slots.get(id, 0))


func _reset_state() -> void:
	player_names.clear()
	kills.clear()
	deaths.clear()
	recent_deaths.clear()
	slots.clear()
	player_packs.clear()
	characters.clear()
	teams.clear()
	team_scores = [0, 0]
	gg_level.clear()
	time_left = 0.0
	countdown_left = 0.0
	waiting_for_players = false
	match_running = true
	_match_gen += 1
	_away.clear()
	stats.reset()


func _on_connected_to_server() -> void:
	_submit_name.rpc_id(1, local_name)
	_submit_pack.rpc_id(1, my_pack)


func _on_peer_connected(id: int) -> void:
	if multiplayer.is_server():
		var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
		if enet and enet.get_peer(id):
			enet.get_peer(id).set_timeout(32, ENET_TIMEOUT_MIN, ENET_TIMEOUT_MAX)
		_sync_settings.rpc_id(id, settings)
		_sync_packs.rpc_id(id, player_packs)
		_sync_teams.rpc_id(id, teams, team_scores)
		if time_left > 0.0:
			_sync_clock.rpc_id(id, time_left)


func _on_peer_disconnected(id: int) -> void:
	heard.erase(id)
	_pending_names.erase(id)
	if not multiplayer.is_server() or not player_names.has(id):
		return
	_forget_peer(id)


## Host: someone has gone (left, dropped, or came back on a new connection).
func _forget_peer(id: int) -> void:
	if in_match() and not (dedicated and human_ids().size() <= 1):
		_remember_away(id)
		server_announce("%s left the match (they keep their score if they rejoin)" % name_of(id))
	player_names.erase(id)
	if points.has(id):  # kept in _away; off the scoreboard meanwhile
		points.erase(id)
		_sync_points.rpc(points)
	stats.forget(id)
	kills.erase(id)
	deaths.erase(id)
	slots.erase(id)
	player_packs.erase(id)
	teams.erase(id)
	_server_assign_teams.call_deferred()
	_server_refill_bots.call_deferred()
	# Deferred: sending while ENet is still tearing down the leaving peer prints errors.
	_broadcast_roster.call_deferred()


func _broadcast_roster() -> void:
	if multiplayer.is_server():
		_sync_roster.rpc(player_names, kills, deaths, slots)


@rpc("any_peer", "reliable")
func _submit_name(n: String) -> void:
	if not multiplayer.is_server():
		return
	var clean := n.strip_edges().substr(0, 16)
	if clean.is_empty():
		clean = "Player"
	var id := multiplayer.get_remote_sender_id()
	if dedicated:
		# A server only lets a player in once the lobby has checked their version and
		# password (Lobby._hello calls server_admit).
		var lobby = get_tree().current_scene.get("lobby")
		if lobby == null or not lobby.accepted.has(id):
			_pending_names[id] = clean
			return
	_admit(id, clean)


## Server: the lobby let this player in. Register the name they sent.
func server_admit(id: int) -> void:
	if _pending_names.has(id):
		_admit(id, str(_pending_names[id]))
		_pending_names.erase(id)


func _admit(id: int, clean: String) -> void:
	_drop_stale_twin(id, clean)
	if not player_names.has(id) and player_names.size() >= max_players:
		_server_drop_bot_node(server_remove_bot())  # a person takes a bot's place
	_register(id, clean)


## Host: someone rejoined after a drop before we noticed their old connection had died.
## If a player with the same name has gone quiet, that's them: retire the old one now so
## their score carries over (instead of waiting for the old connection to time out).
func _drop_stale_twin(id: int, n: String) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	for other in player_names.keys():
		if int(other) > 1 and other != id and name_of(other).to_lower() == n.to_lower() \
				and now - float(heard.get(other, 0.0)) > 2.0:
			print("Peer %d came back as %d" % [other, id])
			_forget_peer(other)
			var main := get_tree().current_scene
			var pl := player_node(other)
			if pl:
				pl.queue_free()
			if main.get("lobby"):
				main.lobby._on_peer_left(other)
			multiplayer.multiplayer_peer.disconnect_peer(other)


func _server_drop_bot_node(id: int) -> void:
	var main := get_tree().current_scene
	if id != 0 and main.has_method("remove_ai_player"):
		main.remove_ai_player(id)


## Host: someone left mid-match, so a bot takes their place (if bots fill slots).
func _server_refill_bots() -> void:
	var main := get_tree().current_scene
	if match_running and main.has_method("spawn_ai_players") and main.get("players") != null:
		main.spawn_ai_players(server_fill_bots())


## Host: is a match on (not the lobby)?
func in_match() -> bool:
	var main := get_tree().current_scene
	var lobby: Node = main.get("lobby") if main else null
	return lobby != null and str(lobby.get("phase")) == "match"


## Host: someone left mid-match. Keep what they had, in case they come back.
func _remember_away(id: int) -> void:
	_away[name_of(id).to_lower()] = {"kills": int(kills.get(id, 0)), "deaths": int(deaths.get(id, 0)),
		"team": teams.get(id, -1), "points": int(points.get(id, 0)), "gg": gg_level.get(id, -1),
		"stats": stats.table.get(id, {}).duplicate(), "medals": stats.medal_counts.get(id, {}).duplicate(),
		"gen": _match_gen}


## Host: a player with this name dropped out of this match earlier: give them it all back.
func _restore_away(id: int, n: String) -> bool:
	var key := n.to_lower()
	if id <= 0 or not _away.has(key) or int(_away[key]["gen"]) != _match_gen:
		return false
	for other in player_names.keys():
		if other != id and name_of(other).to_lower() == key:
			return false  # someone else is using that name right now
	var a: Dictionary = _away[key]
	_away.erase(key)
	kills[id] = int(a["kills"])
	deaths[id] = int(a["deaths"])
	if int(a["team"]) >= 0:
		teams[id] = int(a["team"])
	if int(a["points"]) > 0:
		points[id] = int(a["points"])
		_sync_points.rpc(points)
	if int(a["gg"]) >= 0:
		gg_level[id] = int(a["gg"])
		_sync_gun_game.rpc(gg_level)
	if not (a["stats"] as Dictionary).is_empty():
		stats.table[id] = a["stats"]
		stats.medal_counts[id] = a["medals"]
		stats.server_send()
	return true


func _register(id: int, n: String) -> void:
	if _restore_away(id, n):
		server_announce("%s is back" % n)
	player_names[id] = n
	kills[id] = int(kills.get(id, 0))
	deaths[id] = int(deaths.get(id, 0))
	if not slots.has(id):
		var used := slots.values()
		for i in SERVER_MAX_PLAYERS:
			if not i in used:
				slots[id] = i
				break
	_sync_roster.rpc(player_names, kills, deaths, slots)
	_server_assign_teams()


@rpc("authority", "call_local", "reliable")
func _sync_roster(names: Dictionary, k: Dictionary, d: Dictionary, s: Dictionary) -> void:
	player_names = names
	kills = k
	deaths = d
	slots = s
	roster_changed.emit()


## Server only: record a kill, announce it, and end the match at KILLS_TO_WIN.
func server_report_kill(killer: int, victim: int, cause: Dictionary = {}, assists: Array = []) -> void:
	if not multiplayer.is_server() or not player_names.has(victim):
		return
	var text: String
	if killer == victim or not player_names.has(killer):
		text = "%s %s" % [name_of(victim), SELF_DEATHS.get(str(cause.get("w", "")), "died")]
		# Blowing yourself up costs a point; the map killing you only counts as a death.
		if match_running and not HAZARD_DEATHS.has(str(cause.get("w", ""))):
			kills[victim] = int(kills.get(victim, 0)) - 1
	elif cause.get("pushed", false):
		text = "%s sent %s to %s" % [name_of(killer), name_of(victim), PUSHED_DEATHS.get(str(cause.get("w", "")), "their doom")]
		if match_running:
			kills[killer] = int(kills.get(killer, 0)) + 1
	else:
		text = "%s killed %s" % [name_of(killer), name_of(victim)]
		if match_running:
			kills[killer] = int(kills.get(killer, 0)) + 1
	if (bot or play_logs) and match_running:  # playtest bots: one line per kill, for balance runs
		var vn := player_node(victim) as Node3D
		var kn := player_node(killer) as Node3D
		var vp: Vector3 = vn.global_position if vn else Vector3.ZERO
		var kp: Vector3 = kn.global_position if kn else vp
		# columns: time killer victim weapon zone victim_x y z distance killer_x y z
		print("KILLLOG %.1f %d %d %s %s %.1f %.1f %.1f %.1f %.1f %.1f %.1f" % [Time.get_ticks_msec() / 1000.0, killer, victim,
			str(cause.get("w", "?")), "head" if cause.get("head", false) else "body", vp.x, vp.y, vp.z,
			kp.distance_to(vp) if kn and vn else -1.0, kp.x, kp.y, kp.z])
	# Remember where fights just happened, so nobody spawns into one (main.pick_spawn_point).
	var vnode := player_node(victim) as Node3D
	if vnode:
		var knode := player_node(killer) as Node3D if killer != victim else null
		var now_s := Time.get_ticks_msec() / 1000.0
		recent_deaths = recent_deaths.filter(func(r) -> bool: return now_s - float(r[0]) < 15.0)
		recent_deaths.append([now_s, vnode.global_position, knode.global_position if knode else vnode.global_position])
	if match_running:
		deaths[victim] = int(deaths.get(victim, 0)) + 1
		stats.server_on_kill(killer, victim, cause, assists)
	_announce.rpc(text)
	if killer != victim and player_names.has(killer) and killer > 0:
		var how := "head" if cause.get("head", false) else ("melee" if cause.get("melee", false) or str(cause.get("w", "")) in ["melee", "machete", "pan"] \
			else ("blast" if cause.has("blast") else ""))
		_kill_detail.rpc_id(killer, victim, how)
	_sync_roster.rpc(player_names, kills, deaths, slots)
	if match_running and is_gun_game() and killer != victim and player_names.has(killer):
		_server_gun_game_kill(killer, victim, cause)
		return
	if match_running and killer != victim and player_names.has(killer) and mode() == "team_deathmatch":
		server_team_score(team_of(killer))
	elif match_running and killer != victim and not is_team_mode() and kills_to_win() > 0 \
			and int(kills.get(killer, 0)) >= kills_to_win():
		_server_end_match(name_of(killer))


## Host: the match is over (kill limit reached or time ran out).
func _server_end_match(winner: String) -> void:
	print("Match over, winner: %s" % winner)
	match_running = false
	time_left = 0.0
	_sync_clock.rpc(0.0)
	stats.server_send()
	_match_end.rpc(winner)
	var gen := _match_gen
	get_tree().create_timer(RESTART_DELAY).timeout.connect(func() -> void: _server_restart_match(gen))


## Timed matches: everyone counts down; the host decides when it ends.
func _start_clock() -> void:
	if (bot or play_logs) and multiplayer.is_server():
		print("MATCHSTART %.1f" % (Time.get_ticks_msec() / 1000.0))
	time_left = float(settings.get("time_limit", 0)) * 60.0
	if multiplayer.is_server():
		_sync_clock.rpc(time_left)


@rpc("authority", "call_local", "reliable")
func _sync_clock(t: float) -> void:
	time_left = t


func _process(delta: float) -> void:
	if _closing_peer:  # host just left: keep the old connection a moment so the goodbye gets through
		_closing_peer.poll()
		_closing_left -= delta
		if _closing_left <= 0.0:
			_closing_peer.close()
			_closing_peer = null
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server() and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		_beat_t -= delta
		if _beat_t <= 0.0:
			_beat_t = BEAT_EVERY
			if not multiplayer.get_peers().is_empty():
				_beat.rpc()
	elif multiplayer.has_multiplayer_peer() and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer \
			and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_beat_t -= delta
		if _beat_t <= 0.0:
			_beat_t = BEAT_EVERY
			_beat_up.rpc_id(1)
	countdown_left = maxf(countdown_left - delta, 0.0)
	if time_left <= 0.0:
		return
	time_left = maxf(time_left - delta, 0.0)
	if time_left <= 0.0 and multiplayer.multiplayer_peer and multiplayer.is_server() and match_running \
			and is_team_mode():
		var a := int(team_scores[0])
		var b := int(team_scores[1])
		_server_end_match("Red team" if a > b else ("Blue team" if b > a else "It's a draw: Red and Blue"))
	elif time_left <= 0.0 and multiplayer.multiplayer_peer and multiplayer.is_server() and match_running:
		var best := -999
		var leaders: Array = []
		var score := points if is_points_mode() else kills
		for id in kills.keys():
			if int(score.get(id, 0)) > best:
				best = int(score.get(id, 0))
				leaders = [id]
			elif int(score.get(id, 0)) == best:
				leaders.append(id)
		_server_end_match("Nobody" if leaders.is_empty() else (name_of(leaders[0]) if leaders.size() == 1 else "It's a draw:"
			+ " " + ", ".join(leaders.map(func(i) -> String: return name_of(i)))))


func _server_restart_match(gen: int) -> void:
	if not multiplayer.is_server() or gen != _match_gen:
		return
	_away.clear()
	for id in kills.keys():
		kills[id] = 0
		deaths[id] = 0
	match_running = true
	stats.reset()
	stats.server_send()
	_sync_roster.rpc(player_names, kills, deaths, slots)
	_reset_team_scores()
	_reset_gun_game()
	for p in get_tree().get_nodes_in_group("players"):
		p.server_force_respawn()
	for group in ["pickups", "powerups", "equipment_pickups"]:
		for p in get_tree().get_nodes_in_group(group):
			p.server_spawn_now()
	_server_countdown()
	_announce.rpc(match_goal_text())
	_started.rpc(str(settings.get("mode", "deathmatch")))


## "First to 15 kills", "Most kills in 10 minutes", plus any modifiers.
func match_goal_text() -> String:
	var parts: Array[String] = []
	match mode():
		"team_deathmatch":
			parts.append("Team Deathmatch")
			if kills_to_win() > 0:
				parts.append("first team to %d kills" % kills_to_win())
		"ctf":
			parts.append("Capture the Flag")
			if int(settings.get("captures_to_win", 3)) > 0:
				parts.append("first to %d captures" % int(settings.get("captures_to_win", 3)))
		"gungame":
			parts.append("Gun Game: first through all %d weapons" % GunGame.steps())
		"koth", "team_koth", "oddball", "team_oddball":
			parts.append(str(MODES[mode()]["label"]))
			if points_to_win() > 0:
				parts.append("first %sto %d points" % ["team " if is_team_mode() else "", points_to_win()])
		_:
			if kills_to_win() > 0:
				parts.append("First to %d kills" % kills_to_win())
	if int(settings.get("time_limit", 0)) > 0:
		parts.append("%d minute%s" % [int(settings["time_limit"]), "" if int(settings["time_limit"]) == 1 else "s"])
	var mods: Array[String] = []
	for m in settings.get("modifiers", []):
		if Packs.MODIFIERS.has(m):
			mods.append(Packs.MODIFIERS[m]["label"])
	return ", ".join(parts) + ("  ·  " + ", ".join(mods) if not mods.is_empty() else "")


## Host: a dead player's gun lands on the floor (dropped_gun.gd), on every peer.
var _drop_n := 0


func server_spawn_drop(wid: String, mag: int, reserve: int, at: Vector3) -> void:
	if not multiplayer.is_server() or is_gun_game():
		return
	_drop_n += 1
	# Keep the floor tidy: at most 12 dropped guns, the oldest goes first.
	var drops := get_tree().get_nodes_in_group("drops").filter(func(g) -> bool: return g.available)
	if drops.size() >= 12:
		drops[0].server_take()
	_spawn_drop.rpc("Drop%d" % _drop_n, wid, mag, reserve, at)


@rpc("authority", "call_local", "reliable")
func _spawn_drop(id: String, wid: String, mag: int, reserve: int, at: Vector3) -> void:
	var world: Node = get_tree().current_scene.get("world")
	var map: Node = world.get_node_or_null("Map") if world else null
	if map == null or map.has_node(id):
		return
	var g := preload("res://scripts/dropped_gun.gd").new()
	g.setup(id, wid, mag, reserve, _floor_under(at))
	map.add_child(g)


func _floor_under(at: Vector3) -> Vector3:
	var space: PhysicsDirectSpaceState3D = get_tree().current_scene.get_viewport().world_3d.direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.0, at + Vector3.DOWN * 30.0, 1))
	return hit["position"] if not hit.is_empty() else at


## Ping: mark a spot for your team (in Free for All only you see it).
const PING_TIME := 6.0


@rpc("any_peer", "call_local", "reliable")
func server_ping(at: Vector3) -> void:
	if not multiplayer.is_server():
		return
	var from := multiplayer.get_remote_sender_id()
	_send_ping(from, at)


func _send_ping(from: int, at: Vector3) -> void:
	for id in player_names.keys():
		if id > 0 and (id == from or same_team(id, from)):
			_show_ping.rpc_id(id, at, from)


@rpc("authority", "call_local", "reliable")
func _show_ping(at: Vector3, from: int) -> void:
	var main := get_tree().current_scene
	var world: Node = main.get("world")
	if world == null:
		return
	var mark := Label3D.new()
	mark.text = "▼\n%s" % name_of(from)
	mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	mark.no_depth_test = true
	mark.fixed_size = true
	mark.pixel_size = 0.0018
	mark.font_size = 36
	mark.outline_size = 10
	mark.modulate = team_color(from) if team_of(from) >= 0 else Color(1, 0.9, 0.3)
	mark.position = at + Vector3.UP * 0.6
	world.add_child(mark)
	var tw := mark.create_tween()
	tw.tween_interval(PING_TIME - 1.0)
	tw.tween_property(mark, "modulate:a", 0.0, 1.0)
	tw.tween_callback(mark.queue_free)
	pinged.emit(at, from)


## Host only: a line in everyone's kill feed.
func server_announce(text: String) -> void:
	if multiplayer.is_server():
		_announce.rpc(text)


## Host only: a line in one player's kill feed.
func server_announce_to(id: int, text: String) -> void:
	if multiplayer.is_server() and id > 0:
		_announce.rpc_id(id, text)


@rpc("authority", "call_local", "reliable")
func _started(mode: String) -> void:
	match_started.emit(mode)


@rpc("authority", "call_local", "reliable")
func _kill_detail(victim: int, how: String) -> void:
	kill_detail.emit(victim, how)


@rpc("authority", "call_local", "reliable")
func _announce(text: String) -> void:
	if bot:
		print("feed: ", text)
	kill_feed.emit(text)


@rpc("authority", "call_local", "reliable")
func _match_end(winner: String) -> void:
	match_over.emit(winner)


func _setup_input() -> void:
	Keybinds.load_and_apply()  # this player's own controls (scripts/keybinds.gd)


func _key(action: String, code: Key) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	InputMap.action_add_event(action, ev)


func _mouse(action: String, button: MouseButton) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)
