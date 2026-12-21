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
## On the 13 game maps each spot is FIXED to one gun (MAP_GUNS, Joe 2026-12-20).
## Otherwise a spot gets the whole pool of weapons that fit its tier+role and the
## host picks a fresh one each time it respawns (pickup.gd).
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
## 2026-12-20 fix: maps name their "any" power-up spots, but the old round-robin gave
## e.g. SpeedBoost a second Camo and left Damage Boost out. A named spot gets its own kind.
const NAMED_KIND := {"Overshield": "overshield", "Camo": "camo", "SpeedBoost": "speed", "DamageBoost": "damage"}

## Set by a mode or weapon pack: same shape as POOLS (any tier/role left out falls back).
static var override := {}

## Each map's own guns, Halo style (Joe, 2026-12-20): all 20 weapons stay in the game,
## but a map only puts out 6-8 of them and every spot ALWAYS holds the same gun, so
## players learn where the shotgun and the sniper live. Keyed by spot name (the first
## field of a map's weapon spot). No map has both of a near-twin pair (smg/hornet,
## burst/longhorn, shotgun/twinbarrel, sniper/railgun). A spot not listed here (a new
## one) gets a gun from its tier+role pool that this map already uses (fixed_gun).
## Weapon packs and weapon-lock modifiers (override) replace all of this.
const MAP_GUNS := {
	"desert": {"PowerCentre": "rocket", "PowerTower": "sniper", "PowerTunnel": "sheriff", "TowerTop": "crossbow", "RoomWest": "shotgun", "RoomEast": "shotgun", "RoofWest": "longhorn", "RoofEast": "longhorn", "FieldNorth": "smg", "FieldSouth": "smg", "PostWest": "smg", "PostEast": "smg"},
	"underwater": {"PitPower": "bouncer", "NorthLedge": "minigun", "EastPod": "twinbarrel", "WestPod": "harpoon", "NorthEastCorner": "hornet", "SouthWestCorner": "hornet", "SouthLedge": "burst", "Extra1": "revolver", "Extra2": "revolver"},
	"space": {"BalconyPower": "railgun", "HangarPower": "pan", "EastCorridor": "shotgun", "WestCorridor": "shotgun", "EastUpper": "burst", "WestUpper": "burst", "AtriumNE": "smg", "AtriumSW": "smg", "Extra1": "machete", "Extra2": "revolver"},
	"rainforest": {"ShrinePower": "sniper", "TunnelPower": "flamer", "NWDeck": "longhorn", "SEDeck": "longhorn", "NEDeck": "crossbow", "SWDeck": "crossbow", "WestRuin": "twinbarrel", "EastRuin": "hornet", "River": "hornet", "NorthFlank": "longhorn", "SouthFlank": "machete", "Extra1": "hornet", "Extra2": "hornet"},
	"antarctica": {"FieldPower": "sniper", "CrevassePower": "rocket", "Field": "smg", "Radar": "longhorn", "LabUpstairs": "longhorn", "LabFloor": "shotgun", "WestHut": "smg", "EastHut": "smg", "Garage": "harpoon", "Lake": "crossbow", "WestTower": "longhorn", "Extra1": "revolver", "Extra2": "revolver"},
	"steel_mill": {"PulpitPower": "rocket", "BayPower": "flamer", "Furnace": "smg", "NorthCatwalk": "burst", "EastCatwalk": "crossbow", "WestLane": "smg", "EastLane": "smg", "MiddleLane": "twinbarrel", "Yard": "burst", "Wagon": "harpoon", "Extra1": "revolver", "Extra2": "revolver"},
	"data_centre": {"NOCPower": "sheriff", "CoolingPower": "minigun", "Cooling": "hornet", "MainAisle": "burst", "WestCross": "shotgun", "EastCross": "shotgun", "NorthAisle": "revolver", "SouthAisle": "revolver", "Dock": "hornet", "Extra1": "machete", "Extra2": "burst"},
	"mine": {"TowerPower": "bouncer", "CrystalPower": "flamer", "Lookout": "burst", "GalleryN": "burst", "GallerySouth": "burst", "Dynamite": "shotgun", "Lift": "shotgun", "Sump": "smg", "Cavern": "smg", "OldWorkings": "machete", "Extra1": "revolver", "Extra2": "revolver"},
	"wet_market": {"HallPower": "flamer", "RoofPower": "sheriff", "Hall": "hornet", "NWRoof": "burst", "SERoof": "crossbow", "SWShop": "twinbarrel", "NorthSquare": "burst", "SouthSquare": "burst", "WestAlley": "hornet", "EastAlley": "twinbarrel", "ColdStore": "harpoon", "Dock": "hornet", "Extra1": "hornet", "Extra2": "burst"},
	"haunted_house": {"LandingPower": "pan", "CellarPower": "sheriff", "WestBedroom": "smg", "EastBedroom": "smg", "Dining": "shotgun", "Shed": "machete", "FrontYard": "revolver", "Balcony": "burst", "Conservatory": "smg", "Terrace": "burst", "Extra1": "revolver", "Extra2": "revolver"},
	"office": {"CornerOffice": "railgun", "ServerRoom": "pan", "AtriumNorth": "longhorn", "UpWest": "hornet", "Lobby": "revolver", "BreakRoom": "twinbarrel", "MeetingNW": "longhorn", "FireStair": "hornet", "MailRoom": "hornet", "Archive": "machete", "Extra1": "revolver", "Extra2": "longhorn"},
	"beach": {"TreasurePower": "rocket", "LighthousePower": "sniper", "PierEnd": "crossbow", "Lifeguard": "burst", "ShackRoof": "burst", "Wreck": "shotgun", "Huts": "smg", "Sandbar": "harpoon", "Extra1": "smg", "Extra2": "smg"},
	"casino": {"VaultPower": "pan", "VIPPower": "sheriff", "Roulette": "crossbow", "ShowStage": "longhorn", "Cashier": "twinbarrel", "Bar": "smg", "WestSlots": "smg", "EastSlots": "smg", "Extra1": "revolver", "Extra2": "longhorn"},
}
## Grenades the same way: every map has Frag plus one second kind (Joe, 2026-12-20),
## each grenade spot fixed to one kind (scripts/grenade_spots.gd places them).
const MAP_NADES := {"desert": "nade_sticky", "underwater": "nade_prox", "space": "nade_sticky", "rainforest": "nade_prox", "antarctica": "nade_remote", "steel_mill": "nade_sticky", "data_centre": "nade_prox", "mine": "nade_remote", "wet_market": "nade_sticky", "haunted_house": "nade_prox", "office": "nade_remote", "beach": "nade_sticky", "casino": "nade_remote"}
## The map being played (set by Maps.build before the map places its pickups).
static var map_id := ""


## The guns this map puts out (every gun in its MAP_GUNS table).
static func map_set() -> Array:
	var out: Array = []
	for w in (MAP_GUNS.get(map_id, {}) as Dictionary).values():
		if not w in out and Weapons.has(w):
			out.append(w)
	return out


## The one gun a spot always holds on this map, or "" when spots are not fixed
## (a weapon pack or lock modifier is on, or the map has no table). A spot the table
## doesn't name gets the first gun of its tier+role pool that the map already uses,
## else the first of the map's guns of the same kind (power or not), so it is still fixed.
static func fixed_gun(spot: String, tier: String, role: String) -> String:
	if not override.is_empty() or not MAP_GUNS.has(map_id):
		return ""
	var table: Dictionary = MAP_GUNS[map_id]
	if table.has(spot) and Weapons.has(str(table[spot])):
		return str(table[spot])
	var have := map_set()
	for w in pool_for(tier, role):
		if w in have:
			return str(w)
	for w in have:
		if Weapons.is_power(w) == (tier == "power"):
			return str(w)
	return ""


## Older callers (pickup.setup) pass a pool: a fixed spot passes one gun, so it is kept.
## A pool on a mapped map is trimmed to the map's guns (never emptied).
static func for_map(pool: Array) -> Array:
	if not override.is_empty() or not MAP_GUNS.has(map_id) or pool.size() <= 1:
		return pool
	var have := map_set()
	var out := pool.filter(func(w) -> bool: return w in have)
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
		var fixed := fixed_gun(s[0], tier, s[2])
		if fixed != "":   # this map's gun for this spot, every time it comes back
			p.setup(s[0], [fixed], respawn_for("power" if Weapons.is_power(fixed) else "standard"))
		elif _pickup_takes_pool():
			p.setup(s[0], pool_for(tier, s[2]), respawn_for(tier))
		else:
			p.setup(s[0], weapon_for(tier, s[2], n), respawn_for(tier))
		holder.add_child(p)
		(p as Node3D).position = s[3]
	var k := 0
	for s in powerup_spots:
		var kind: String = s[1]
		if kind == "nade" and MAP_NADES.has(map_id):
			continue   # this map's grenades sit on their own fixed spots (grenade_spots.gd)
		if kind == "any" and NAMED_KIND.has(str(s[0])):
			kind = NAMED_KIND[str(s[0])]   # an "any" spot named for a power-up holds that one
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
