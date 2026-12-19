extends RefCounted
## Playlists: after each match everyone votes on the next one from three options
## (match_vote.gd). "custom" keeps the host's own settings: the vote then only picks
## the arena (when the host turns voting on under AFTER EACH MATCH). The others
## rotate both arena and mode, Halo "Quick Party" style, so nobody has to pick.

const Maps := preload("res://scripts/maps.gd")

const PLAYLISTS := {
	"custom": {"label": "Custom (host picks)", "modes": []},
	"quick": {"label": "Quick Party", "modes": ["deathmatch", "team_deathmatch", "ctf", "koth",
		"team_koth", "oddball", "team_oddball", "gungame"]},
	"team": {"label": "Team Party", "modes": ["team_deathmatch", "ctf", "team_koth", "team_oddball"]},
	"ffa": {"label": "Free-for-all Party", "modes": ["deathmatch", "koth", "oddball", "gungame"]},
}
const CHOICES := 3


static func is_party(playlist: String) -> bool:
	return PLAYLISTS.has(playlist) and playlist != "custom"


## Three different {map, mode} options for the next match. `team_modes_ok`: false when
## there are too few players for teams to be fun (team modes are left out).
static func options(playlist: String, cur_map: String, cur_mode: String, team_modes_ok: bool,
		modes_info: Dictionary, rng: RandomNumberGenerator) -> Array:
	var modes: Array = []
	if is_party(playlist):
		for m in PLAYLISTS[playlist]["modes"]:
			if modes_info.has(m) and (team_modes_ok or not bool(modes_info[m].get("teams", false))):
				modes.append(m)
	if modes.is_empty():
		modes = [cur_mode]
	var maps: Array = Maps.MAPS.keys()
	if maps.size() > CHOICES:
		maps.erase(cur_map)  # something new next time
	_shuffle(maps, rng)
	var out: Array = []
	var mode_pool: Array = []
	for i in mini(CHOICES, maps.size()):
		if mode_pool.is_empty():
			mode_pool = modes.duplicate()
			if mode_pool.size() > 1:
				mode_pool.erase(cur_mode)  # and a change of mode, when the playlist has one
			_shuffle(mode_pool, rng)
		out.append({"map": maps[i], "mode": mode_pool.pop_back()})
	return out


static func _shuffle(a: Array, rng: RandomNumberGenerator) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = a[i]
		a[i] = a[j]
		a[j] = t
