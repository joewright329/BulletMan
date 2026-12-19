extends Node
## Per-player match stats and medals. Lives under the Net autoload as Net.stats.
## The host counts everything and sends the table to all players after each kill
## and at the end of the match. Medals go only to the player who earned them.

const Weapons := preload("res://scripts/weapons.gd")
const MULTI_WINDOW := 4.5     # seconds between kills for a multi-kill
const LONG_SHOT := 50.0       # metres
const BULLSEYE := 20.0        # metres a grenade travelled for "Bullseye"

## Medal names. Mostly serious, with a few silly ones.
const MULTI := {2: "Double Kill", 3: "Triple Kill", 4: "Quad Kill", 5: "Mega Kill", 6: "Ultra Kill"}
const SPREES := {5: "On Fire", 10: "Unstoppable", 15: "Untouchable", 20: "BulletMan"}

## The columns for the scoreboard and post-match screen, in order.
const FIELDS := ["kills", "deaths", "assists", "shots", "hits", "headshots", "melee_kills",
	"grenade_kills", "power_kills", "best_spree", "damage", "medals"]

var table: Dictionary = {}      # peer id -> {field: int}; on every peer (copied from the host)
var medal_counts: Dictionary = {}  # peer id -> {medal name: count}; on every peer

# Host-only bookkeeping.
var _spree: Dictionary = {}       # peer id -> kills since last death
var _multi: Dictionary = {}       # peer id -> [count, time of last kill]
var _last_killer: Dictionary = {}  # victim id -> who killed them last
var _blasts: Dictionary = {}      # "attacker:blast id" -> kills from that blast
var _first_blood := true


func reset() -> void:
	table.clear()
	medal_counts.clear()
	_spree.clear()
	_multi.clear()
	_last_killer.clear()
	_blasts.clear()
	_first_blood = true
	stats_changed()


func forget(id: int) -> void:
	table.erase(id)
	medal_counts.erase(id)
	_spree.erase(id)
	_multi.erase(id)


func get_stat(id: int, field: String) -> int:
	return int(table.get(id, {}).get(field, 0))


## Host: count something (shots, hits, damage...).
func add(id: int, field: String, n: int) -> void:
	if not multiplayer.is_server() or not Net.match_running:
		return
	if not table.has(id):
		table[id] = {}
	table[id][field] = int(table[id].get(field, 0)) + n


## Host: everything that follows from one kill.
func server_on_kill(killer: int, victim: int, cause: Dictionary, assists: Array) -> void:
	if not multiplayer.is_server():
		return
	var now := Time.get_ticks_msec() / 1000.0
	var w := str(cause.get("w", ""))
	var victim_spree := int(_spree.get(victim, 0))
	_spree[victim] = 0
	_multi.erase(victim)
	add(victim, "deaths", 1)
	for a in assists:
		add(int(a), "assists", 1)
	if killer == victim or not Net.player_names.has(killer):
		# Hot Potato: your own blast took an enemy down with you.
		if cause.has("blast"):
			var key := "%d:%d" % [killer, int(cause["blast"])]
			_blasts["self:" + key] = 1
			if int(_blasts.get(key, 0)) > 0:
				_award(killer, "Hot Potato")
		server_send()
		return

	add(killer, "kills", 1)
	add(killer, "wk:" + (w if w != "" else "other"), 1)  # kills per weapon (post-match "best weapon")
	var killer_node: Node = Net.player_node(killer)
	var killer_dead: bool = killer_node == null or not killer_node.alive
	var medals: Array[String] = []

	if _first_blood:
		_first_blood = false
		medals.append("First Blood")
	# Multi-kills: each kill within MULTI_WINDOW of the last one.
	var m: Array = _multi.get(killer, [0, -100.0])
	var count: int = int(m[0]) + 1 if now - float(m[1]) < MULTI_WINDOW else 1
	_multi[killer] = [count, now]
	if MULTI.has(mini(count, 6)) and count >= 2:
		medals.append(MULTI[mini(count, 6)])
	# Sprees: kills without dying.
	var spree := int(_spree.get(killer, 0)) + 1
	if not killer_dead:
		_spree[killer] = spree
	table[killer]["best_spree"] = maxi(get_stat(killer, "best_spree"), spree)
	if SPREES.has(spree):
		medals.append(SPREES[spree])
	# How it was done.
	if cause.get("head", false):
		add(killer, "headshots", 1)
		medals.append("Sniper Headshot" if w == "sniper" else "Headshot")
	if cause.get("melee", false) or w == "melee":
		add(killer, "melee_kills", 1)
		if w == "pan":
			medals.append("Bonk!")
		elif w == "machete":
			medals.append("Backstab" if cause.get("back", false) else "Chop Chop")
		else:
			medals.append("Backstab" if cause.get("back", false) else "Smackdown")
	if w in ["grenade", "sticky", "prox", "remote"]:
		add(killer, "grenade_kills", 1)
	match w:
		"grenade": medals.append("Bullseye" if float(cause.get("dist", 0.0)) > BULLSEYE else "Frag")
		"sticky": medals.append("Stuck!")
		"prox", "remote": medals.append("Mined")
		"rocket": medals.append("Rocket Science")
		"sheriff": medals.append("Sheriff's Justice")
		"flamer": medals.append("Toasted")
		"crossbow": medals.append("Pinned")
		"minigun": medals.append("Mowed Down")
		"railgun": medals.append("Zapped")
		"bouncer": medals.append("Boing")
		"harpoon": medals.append("Reeled In")
	if cause.get("reeled", false) and w != "harpoon":
		medals.append("Reeled In")
	if Weapons.has(w) and Weapons.is_power(w):
		add(killer, "power_kills", 1)
	var explosive := w in ["grenade", "sticky", "prox", "remote", "rocket", "bouncer", "crossbow"]
	if not explosive and not cause.get("melee", false) and float(cause.get("dist", 0.0)) > LONG_SHOT:
		medals.append("Long Shot")
	# Two or more from one explosion.
	if cause.has("blast"):
		var key := "%d:%d" % [killer, int(cause["blast"])]
		_blasts[key] = int(_blasts.get(key, 0)) + 1
		if _blasts[key] == 2:
			medals.append("Shish Kebab" if w == "railgun" else "Two for One")
		if _blasts[key] == 1 and _blasts.has("self:" + key):
			medals.append("Hot Potato")
	# Situations.
	if killer_dead:
		medals.append("From the Grave")
	elif killer_node.shield <= 0.0 and killer_node.health < killer_node.MAX_HEALTH * 0.35:
		medals.append("Close Call")
	if int(_last_killer.get(killer, 0)) == victim:
		medals.append("Revenge")
		_last_killer.erase(killer)
	if victim_spree >= 5:
		medals.append("Spree Stopper")
	_last_killer[victim] = killer

	for medal in medals:
		_award(killer, medal)
	server_send()


func _award(id: int, medal: String) -> void:
	add(id, "medals", 1)
	if not medal_counts.has(id):
		medal_counts[id] = {}
	medal_counts[id][medal] = int(medal_counts[id].get(medal, 0)) + 1
	if id > 0:  # bots that fill slots (negative ids) run on the host, no screen
		_medal.rpc_id(id, medal)
	if Net.bot:
		print("medal: %s -> %s" % [Net.name_of(id), medal])


## Host: send the full table to everyone.
func server_send() -> void:
	if multiplayer.is_server():
		_sync.rpc(table, medal_counts)


@rpc("authority", "call_local", "reliable")
func _sync(t: Dictionary, mc: Dictionary) -> void:
	table = t
	medal_counts = mc
	stats_changed()


@rpc("authority", "call_local", "reliable")
func _medal(medal: String) -> void:
	Net.medal_earned.emit(medal)


func stats_changed() -> void:
	Net.stats_changed.emit()
