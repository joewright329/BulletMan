extends RefCounted
## Decides which weapon goes on each weapon spot of a map.
## Maps never name weapons: they list spots with a TIER and a ROLE, so any of the
## game's weapons can appear on any map, and modes or weapon packs can swap them.
##
##   tier: "power"    one or two per map, long respawn, HUD countdown
##         "heavy"    strong but situational (shotguns, crossbow, harpoon...)
##         "standard" everyday guns to swap your starting weapon for
##   role: "long"     the spot overlooks long sight lines (towers, balconies)
##         "close"    tight rooms and corridors
##         "any"      anything goes
##
## Each spot gets the whole pool of weapons that fit its tier+role (filtered
## to ids that exist in weapons.gd). The host picks a fresh weapon from that
## pool each time the spot respawns and syncs it to everyone (pickup.gd).
## A mode or weapon pack can replace the pools with Loadout.override = {...}.

const Weapons := preload("res://scripts/weapons.gd")

## tier -> role -> weapon ids, best fit first. Ids not in weapons.gd are skipped.
const POOLS := {
	"power": {
		"long": ["sniper", "railgun", "sheriff"],
		"close": ["pan", "flamer", "minigun", "rocket"],
		"any": ["rocket", "minigun", "bouncer", "railgun", "sheriff", "flamer", "pan", "sniper"],
	},
	"heavy": {
		"long": ["longhorn", "crossbow", "harpoon"],
		"close": ["shotgun", "twinbarrel", "machete", "harpoon"],
		"any": ["shotgun", "crossbow", "harpoon", "twinbarrel", "machete"],
	},
	"standard": {
		"long": ["longhorn", "burst", "revolver"],
		"close": ["smg", "hornet", "revolver", "burst"],
		"any": ["burst", "smg", "hornet", "revolver", "longhorn"],
	},
}
const RESPAWN := {"power": 120.0, "heavy": 30.0, "standard": 30.0}
const GRENADES := ["nade_frag", "nade_sticky", "nade_prox", "nade_remote"]
const POWERUPS := ["overshield", "camo", "speed", "damage"]

## Set by a mode or weapon pack: same shape as POOLS (any tier/role left out falls back).
static var override := {}

## Each map's own weapons (Joe, 2026-12-20: not every weapon on every map). "power":
## the power weapons that suit the map (a power spot only ever holds these). "out":
## everyday weapons that don't fit it (snipers in tight tunnels, machetes on open
## sand). Weapon packs and weapon-lock modifiers (override) ignore this.
const MAP_WEAPONS := {
	"desert": {"power": ["sniper", "rocket", "railgun", "sheriff"], "out": ["hornet", "machete"]},
	"underwater": {"power": ["flamer", "pan", "minigun", "bouncer"], "out": ["longhorn", "crossbow"]},
	"space": {"power": ["railgun", "rocket", "pan", "bouncer"], "out": ["crossbow"]},
	"rainforest": {"power": ["bouncer", "sniper", "flamer", "sheriff"], "out": ["revolver"]},
	"antarctica": {"power": ["sniper", "railgun", "rocket", "minigun"], "out": ["hornet", "machete"]},
	"steel_mill": {"power": ["flamer", "minigun", "rocket", "bouncer"], "out": ["longhorn"]},
	"data_centre": {"power": ["railgun", "minigun", "pan", "sheriff"], "out": ["crossbow"]},
	"mine": {"power": ["bouncer", "flamer", "rocket", "pan"], "out": ["longhorn", "crossbow"]},
	"wet_market": {"power": ["flamer", "pan", "sheriff", "bouncer"], "out": ["longhorn"]},
	"haunted_house": {"power": ["pan", "flamer", "sheriff", "rocket"], "out": ["longhorn"]},
	"office": {"power": ["minigun", "railgun", "pan", "rocket"], "out": ["crossbow"]},
	"beach": {"power": ["sniper", "rocket", "minigun", "sheriff"], "out": ["hornet", "machete"]},
	"casino": {"power": ["sheriff", "pan", "minigun", "rocket"], "out": ["harpoon"]},
}
## The map being played (set by Maps.build before the map places its pickups).
static var map_id := ""


## A spot's pool, trimmed to what this map uses. Power pools keep the map's power
## weapons that fit the spot (or, if none fit, all of the map's power weapons).
static func for_map(pool: Array) -> Array:
	if not override.is_empty() or not MAP_WEAPONS.has(map_id) or pool.is_empty():
		return pool
	var rules: Dictionary = MAP_WEAPONS[map_id]
	var out: Array = []
	if Weapons.is_power(str(pool[0])):
		for w in pool:
			if w in rules["power"]:
				out.append(w)
		if out.is_empty():
			out = (rules["power"] as Array).filter(func(w) -> bool: return Weapons.has(w))
	else:
		for w in pool:
			if not w in rules["out"]:
				out.append(w)
	return out if not out.is_empty() else pool


static func _pool(tier: String, role: String) -> Array:
	for src in [override, POOLS]:
		if src.has(tier):
			var t: Dictionary = src[tier]
			if t.has(role):
				return t[role]
			if t.has("any"):
				return t["any"]
	return ["rifle"]


## All weapon ids that fit this tier+role and exist in the game.
static func pool_for(tier: String, role: String) -> Array:
	var avail: Array = []
	for id in _pool(tier, role):
		if Weapons.has(id):
			avail.append(id)
	if avail.is_empty():  # nothing from this pool exists yet: fall back sensibly
		for id in (["sniper", "rocket"] if tier == "power" else (["shotgun"] if tier == "heavy" else ["rifle"])):
			if Weapons.has(id):
				avail.append(id)
	if avail.is_empty():
		avail = ["rifle"]
	return avail


## One weapon id for the n-th spot (for older pickup.gd that takes a single id).
static func weapon_for(tier: String, role: String, n: int) -> String:
	var avail := pool_for(tier, role)
	return avail[n % avail.size()]


## True if pickup.gd's setup() accepts a pool (Array) rather than one id.
static func _pickup_takes_pool() -> bool:
	var scr: Script = preload("res://scripts/pickup.gd")
	for m in scr.get_script_method_list():
		if m["name"] == "setup":
			return m["args"].size() > 1 and m["args"][1]["type"] != TYPE_STRING
	return false


static func respawn_for(tier: String) -> float:
	return RESPAWN.get(tier, 25.0)


## Builds pickups for a map. weapon_spots: [[name, tier, role, position], ...]
## powerup_spots: [[name, kind or "any" or "nade", position], ...] (kinds: overshield,
## camo, speed, damage, nade_frag, nade_sticky, nade_prox, nade_remote). Returns the holder node.
static func place(map: Node3D, weapon_spots: Array, powerup_spots: Array) -> Node3D:
	var holder := Node3D.new()
	holder.name = "Pickups"
	map.add_child(holder)
	var count := {}
	for s in weapon_spots:
		var tier: String = s[1]
		var n: int = count.get(tier, 0)
		count[tier] = n + 1
		var p: Variant = preload("res://scripts/pickup.gd").new()
		if _pickup_takes_pool():
			p.setup(s[0], pool_for(tier, s[2]), respawn_for(tier))
		else:
			p.setup(s[0], weapon_for(tier, s[2], n), respawn_for(tier))
		holder.add_child(p)
		(p as Node3D).position = s[3]
	var k := 0
	for s in powerup_spots:
		var kind: String = s[1]
		if kind == "any":
			kind = POWERUPS[k % POWERUPS.size()]
			k += 1
		elif kind == "nade":
			kind = GRENADES[k % GRENADES.size()]
			k += 1
		if not preload("res://scripts/powerup.gd").KINDS.has(kind):
			continue  # this game version doesn't have that pickup yet
		var u := preload("res://scripts/powerup.gd").new()
		u.setup(s[0], kind, 120.0 if kind in ["overshield", "camo"] else 90.0)
		holder.add_child(u)
		u.position = s[2]
	return holder
