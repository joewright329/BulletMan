extends RefCounted
## This player's lifetime profile, saved on this computer (user://profile.cfg):
## lifetime stats, kills per weapon, a medal collection, XP and rank, and the
## hat they wear. Everything is static, so any script can use it:
##
##   const Profile := preload("res://scripts/profile.gd")
##   Profile.rank()            Profile.hat()            Profile.set_hat("tophat")
##   Profile.record_match(winner)   # match_over: adds this match (once)
##
## XP: kills, assists and medals earn XP; finishing a match and winning add more.
## Ranks get further apart as you climb. Hats unlock by rank or by milestones
## (scripts/art/hats.gd UNLOCKS).

const Hats := preload("res://scripts/art/hats.gd")
const PATH := "user://profile.cfg"

const XP_KILL := 10
const XP_ASSIST := 4
const XP_MEDAL := 3
const XP_MATCH := 20
const XP_WIN := 40

const RANKS := ["Recruit", "Private", "Gunslinger", "Sharpshooter", "Corporal",
	"Sergeant", "Hotshot", "Lieutenant", "Deadeye", "Captain", "Major", "Commander",
	"Colonel", "Brigadier", "General", "Warlord", "Legend", "Mythic", "Hall of Famer", "BulletMan"]

## Lifetime counters kept from each match's stats table (match_stats.gd FIELDS).
const KEPT := ["kills", "deaths", "assists", "shots", "hits", "headshots", "melee_kills",
	"grenade_kills", "power_kills", "damage", "medals"]

static var _data: Dictionary = {}
static var _loaded := false
static var _armed := false          # a match is running that hasn't been recorded yet
static var _hooked := false
static var last_result: Dictionary = {}  # what the last match earned, for the post-match screen


static func data() -> Dictionary:
	if not _loaded:
		_load()
	return _data


static func _load() -> void:
	_loaded = true
	_data = {"stats": {}, "weapons": {}, "medals": {}, "xp": 0, "hat": "none",
		"hat_picked": false, "matches": 0, "wins": 0, "best_spree": 0}
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	for k in _data.keys():
		var v = cfg.get_value("profile", k, _data[k])
		if typeof(v) == typeof(_data[k]):
			_data[k] = v
	# Older profiles saved the party hat as everyone's default; only a hat the
	# player actually picked on PROFILE & HATS stays on.
	if not bool(_data["hat_picked"]):
		_data["hat"] = "none"


static func save() -> void:
	var cfg := ConfigFile.new()
	for k in data().keys():
		cfg.set_value("profile", k, _data[k])
	cfg.save(PATH)


## Wipes the profile (testing, or a fresh start).
static func reset() -> void:
	_loaded = true
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	_loaded = false
	data()


# ---------------------------------------------------------------- reading

static func stat(field: String) -> int:
	match field:
		"matches", "wins", "best_spree", "xp":
			return int(data()[field])
	return int(data()["stats"].get(field, 0))


static func xp() -> int:
	return int(data()["xp"])


## XP needed in all to reach rank r (rank 1 = 0, 2 = 120, 3 = 360, 4 = 720, 5 = 1200...).
static func xp_for(r: int) -> int:
	return 60 * (r - 1) * r


static func rank_for_xp(x: int) -> int:
	var r := 1
	while xp_for(r + 1) <= x:
		r += 1
	return r


static func rank() -> int:
	return rank_for_xp(xp())


static func rank_name(r: int = -1) -> String:
	if r < 0:
		r = rank()
	if r <= RANKS.size():
		return RANKS[r - 1]
	return "BulletMan ★%d" % (r - RANKS.size())


## How far through the current rank (0..1), and the XP still needed.
static func rank_progress() -> float:
	var r := rank()
	return float(xp() - xp_for(r)) / float(xp_for(r + 1) - xp_for(r))


static func xp_to_next() -> int:
	return xp_for(rank() + 1) - xp()


## The weapon id with the most lifetime kills ("" before the first kill).
static func favourite_weapon() -> String:
	var w: Dictionary = data()["weapons"]
	var best := ""
	var most := 0
	for k in w.keys():
		if int(w[k]) > most:
			most = int(w[k])
			best = str(k)
	return best


static func medals() -> Dictionary:
	return data()["medals"]


# ---------------------------------------------------------------- hats

static func hat() -> String:
	var h := str(data()["hat"])
	return h if has_hat(h) else "none"


static func set_hat(id: String) -> void:
	if not has_hat(id):
		return
	data()["hat"] = id
	_data["hat_picked"] = true
	save()


static func has_hat(id: String) -> bool:
	if not Hats.UNLOCKS.has(id):
		return false
	if OS.has_environment("BULLETMAN_ALL_HATS") or "--all-hats" in OS.get_cmdline_user_args():
		return true
	var u: Dictionary = Hats.UNLOCKS[id]
	if u.has("rank"):
		return rank() >= int(u["rank"])
	if u.has("stat"):
		return stat(str(u["stat"])) >= int(u["n"])
	return false


## How to earn a hat, in words ("REACH RANK 5", "40 / 50 KILLS").
static func unlock_text(id: String) -> String:
	var u: Dictionary = Hats.UNLOCKS.get(id, {})
	if u.has("rank"):
		return "REACH RANK %d · %s" % [int(u["rank"]), rank_name(int(u["rank"])).to_upper()]
	if u.has("stat"):
		var what: String = {"kills": "KILLS", "matches": "MATCHES PLAYED", "melee_kills": "MELEE KILLS",
			"wins": "WINS", "headshots": "HEADSHOT KILLS"}.get(str(u["stat"]), str(u["stat"]).to_upper())
		return "%d / %d %s" % [mini(stat(str(u["stat"])), int(u["n"])), int(u["n"]), what]
	return ""


static func unlocked_hats() -> Array:
	return Hats.IDS.filter(func(h) -> bool: return has_hat(h))


# ---------------------------------------------------------------- recording

## Listens to Net so every finished match is recorded. Safe to call twice.
static func hook(net: Node) -> void:
	if _hooked or net == null or not net.has_signal("match_over"):
		return
	_hooked = true
	net.match_started.connect(func(_m: String) -> void:
		_armed = true
		last_result = {})
	net.match_over.connect(func(w: String) -> void: record_match(net, w))


## Adds the match that just ended to the profile, once (match_over can reach
## more than one listener). Returns what it earned (also in last_result).
static func record_match(net: Node, winner: String) -> Dictionary:
	if net == null or net.get("stats") == null:
		return {}
	if not _armed:
		return last_result
	_armed = false
	if bool(net.get("bot")) and not OS.has_environment("PROFILE_TEST"):
		last_result = {}
		return {}   # playtest bots don't touch the profile
	var me: int = net.multiplayer.get_unique_id()
	var row: Dictionary = net.stats.table.get(me, {})
	var mc: Dictionary = net.stats.medal_counts.get(me, {})
	var d := data()
	var rank_before := rank()
	var hats_before := unlocked_hats()
	for f in KEPT:
		d["stats"][f] = int(d["stats"].get(f, 0)) + int(row.get(f, 0))
	for k in row.keys():
		if str(k).begins_with("wk:"):
			var w := str(k).substr(3)
			d["weapons"][w] = int(d["weapons"].get(w, 0)) + int(row[k])
	for m in mc.keys():
		d["medals"][m] = int(d["medals"].get(m, 0)) + int(mc[m])
	d["best_spree"] = maxi(int(d["best_spree"]), int(row.get("best_spree", 0)))
	d["matches"] = int(d["matches"]) + 1
	var won := _i_won(net, me, winner)
	if won:
		d["wins"] = int(d["wins"]) + 1
	var medal_n := 0
	for m in mc.keys():
		medal_n += int(mc[m])
	var gained := XP_MATCH + int(row.get("kills", 0)) * XP_KILL + int(row.get("assists", 0)) * XP_ASSIST \
		+ medal_n * XP_MEDAL + (XP_WIN if won else 0)
	d["xp"] = int(d["xp"]) + gained
	var new_hats: Array = unlocked_hats().filter(func(h) -> bool: return not h in hats_before)
	save()
	last_result = {"xp": gained, "won": won, "rank_before": rank_before, "rank": rank(), "new_hats": new_hats}
	return last_result


static func _i_won(net: Node, me: int, winner: String) -> bool:
	if winner.ends_with(" team") and net.has_method("team_of"):
		var names = net.get("TEAM_NAMES")
		return names is Array and names.find(winner.trim_suffix(" team")) == int(net.team_of(me))
	return winner == str(net.name_of(me))
