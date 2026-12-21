extends RefCounted
## Weapon definitions. Damage numbers assume 90 shield + 55 health = 145 total.
## Toughness pass (2026-12-20, Joe: "dying too fast to react"): 70+45 (Halo 3) -> 90+55, so the
## rifle kills in 20 hits (~2.1 s). Pistol 16 -> 17 and Burst Rifle 8 dmg at 2.7 -> 10 dmg at 2.0
## bursts/s keep their headshot finish; Twin Barrel 12 -> 14.5 a pellet keeps its point-blank
## kill; blasts of power weapons, stickies, mines and crossbow scaled x1.26 so they kill as before.
## Weapon balance pass (bot test round 3, 2026-12-19): rifle 7 -> 7.5 damage (a kill in
## 16 hits, ~1.7 s, Joe's ~2 s target with misses), Longhorn 2.8 -> 2.4 shots a second (it
## out-killed everything), Hornet 5.5 -> 6 damage, Shotgun 11 -> 12.5 damage and tighter
## spread (a sure two-shot kill out to ~12 m), Twin Barrel slightly tighter.
## head_mult applies once the target's shield is down, or always if head_always.
## "scope": "sniper", "marksman" or "rail": aiming looks through that scope
##   (hud_scope.gd); guns without one raise to the eye with plain sights.
##
## "type" says how a weapon works (default "hitscan": instant bullets):
##   "rocket"  flies straight, explodes on contact        (scripts/projectile.gd)
##   "bouncer" bouncing grenade; fire again to pop it early (scripts/grenade.gd)
##   "bolt"    flies in an arc, sticks, pops a second later (scripts/projectile.gd)
##   "harpoon" instant hit that drags the target toward you
##   "rail"    hold fire to charge, release: a beam through everyone in line
##   "flame"   short cone of fire that sets people burning
##   "melee"   fire swings it. "mag" is swings left (0 = unlimited)
## "dual": one-handed, can be held in both hands (hold E on a second one).
## "power": sits on a power spot, respawns on a long timer with a HUD countdown,
## and its ammo is never topped up.
## Optional: "burst" shots per click, "spin_up" seconds before firing,
## "move_mult" speed while holding it, "charge" seconds, "blocks_back" (pan).

## Bot test round 4 (2026-12-20, Joe approved "apply all five"): Six-Shooter 2.0 -> 1.7
## shots a second (most kills per spot of any gun), Minigun 5 -> 7 damage (with spin-up
## it killed no faster than the rifle), Machete 80 -> 100 damage and 6 -> 8 m lunge (a
## swing hit softer than a punch). Frag 110 -> 125 (grenade.gd), melee wait 0.6 -> 0.75 s.
## 2026-12-20: spare ammo up 50% on every ordinary gun (Joe: "you run out of ammo
## pretty quickly"); power weapons unchanged.
const DATA := {
	# ---- you spawn with these
	"rifle": {
		"name": "Assault Rifle", "auto": true, "rate": 9.0, "damage": 7.5, "pellets": 1,
		"spread": 0.016, "mag": 32, "reserve": 240, "reload": 2.0, "range": 150.0,
		"head_mult": 1.0, "head_always": false, "zoom": 0.75, "color": Color(0.35, 0.4, 0.35),
	},
	"pistol": {
		"name": "Pistol", "auto": false, "rate": 3.0, "damage": 17.0, "pellets": 1,
		"spread": 0.003, "mag": 12, "reserve": 72, "reload": 1.4, "range": 120.0,
		"head_mult": 3.0, "head_always": false, "zoom": 0.6, "color": Color(0.3, 0.3, 0.35),
		"dual": true,
	},
	# ---- everyday pickups
	"shotgun": {
		"name": "Shotgun", "auto": false, "rate": 1.1, "damage": 12.5, "pellets": 8,
		"spread": 0.06, "mag": 6, "reserve": 30, "reload": 2.6, "range": 30.0,
		"head_mult": 1.0, "head_always": false, "zoom": 1.0, "color": Color(0.55, 0.35, 0.2),
	},
	"burst": {
		"name": "Burst Rifle", "auto": false, "rate": 2.0, "damage": 10.0, "pellets": 1, "burst": 3,
		"spread": 0.006, "mag": 36, "reserve": 162, "reload": 2.1, "range": 180.0,
		"head_mult": 2.0, "head_always": false, "zoom": 0.55, "color": Color(0.3, 0.35, 0.4),
	},
	"smg": {
		"name": "Buzzsaw SMG", "auto": true, "rate": 14.0, "damage": 5.5, "pellets": 1,
		"spread": 0.026, "mag": 48, "reserve": 288, "reload": 1.8, "range": 60.0,
		"head_mult": 1.0, "head_always": false, "zoom": 1.0, "color": Color(0.25, 0.25, 0.28),
		"dual": true,
	},
	"hornet": {
		"name": "Hornet Machine Pistol", "auto": true, "rate": 11.0, "damage": 6.0, "pellets": 1,
		"spread": 0.028, "mag": 30, "reserve": 225, "reload": 1.5, "range": 70.0,
		"head_mult": 1.0, "head_always": false, "zoom": 1.0, "color": Color(0.7, 0.6, 0.15),
		"dual": true,
	},
	"revolver": {
		"name": "Six-Shooter", "auto": false, "rate": 1.7, "damage": 36.0, "pellets": 1,
		"spread": 0.002, "mag": 6, "reserve": 45, "reload": 2.2, "range": 120.0,
		"head_mult": 2.0, "head_always": false, "zoom": 0.6, "color": Color(0.45, 0.3, 0.2),
		"dual": true,
	},
	"longhorn": {
		"name": "Longhorn Marksman", "auto": false, "rate": 2.4, "damage": 24.0, "pellets": 1,
		"spread": 0.0, "mag": 10, "reserve": 60, "reload": 2.2, "range": 250.0,
		"head_mult": 2.5, "head_always": false, "scope": "marksman", "zoom": 0.45, "color": Color(0.5, 0.42, 0.3),
	},
	"twinbarrel": {
		"name": "Twin Barrel", "auto": false, "rate": 3.0, "damage": 14.5, "pellets": 10,
		"spread": 0.08, "mag": 2, "reserve": 24, "reload": 2.4, "range": 22.0,
		"head_mult": 1.0, "head_always": false, "zoom": 1.0, "color": Color(0.4, 0.25, 0.15),
	},
	"crossbow": {
		"name": "Pin Cushion Crossbow", "type": "bolt", "auto": false, "rate": 1.2, "damage": 30.0, "pellets": 1,
		"spread": 0.0, "mag": 5, "reserve": 15, "reload": 2.0, "range": 200.0, "speed": 70.0, "gravity": 4.0,
		"blast_damage": 150.0, "blast_radius": 2.5, "fuse": 1.0,
		"head_mult": 1.0, "head_always": false, "zoom": 0.6, "color": Color(0.35, 0.25, 0.15),
	},
	"harpoon": {
		"name": "Fish Hook Harpoon", "type": "harpoon", "auto": false, "rate": 1.0, "damage": 35.0, "pellets": 1,
		"spread": 0.0, "mag": 1, "reserve": 12, "reload": 1.3, "range": 35.0,
		"head_mult": 1.0, "head_always": false, "zoom": 1.0, "color": Color(0.2, 0.45, 0.5),
	},
	"machete": {
		"name": "Machete", "type": "melee", "auto": false, "rate": 1.6, "damage": 100.0, "pellets": 1,
		"spread": 0.0, "mag": 0, "reserve": 0, "reload": 0.0, "range": 3.2, "lunge": 8.0, "back_mult": 3.0,
		"head_mult": 1.0, "head_always": false, "zoom": 1.0, "color": Color(0.6, 0.6, 0.55),
	},
	# ---- power weapons
	"sniper": {
		"name": "Sniper Rifle", "auto": false, "rate": 0.9, "damage": 85.0, "pellets": 1,
		"spread": 0.0, "mag": 4, "reserve": 12, "reload": 2.8, "range": 400.0,
		"head_mult": 3.0, "head_always": true, "scope": "sniper", "zoom": 0.25, "color": Color(0.2, 0.25, 0.45),
		"power": true,
	},
	"rocket": {
		"name": "Rocket Launcher", "type": "rocket", "auto": false, "rate": 0.85, "damage": 0.0, "pellets": 1,
		"spread": 0.0, "mag": 2, "reserve": 4, "reload": 3.0, "range": 200.0,
		"head_mult": 1.0, "head_always": false, "zoom": 0.6, "color": Color(0.35, 0.45, 0.25),
		"power": true, "blast_damage": 200.0, "blast_radius": 5.0, "speed": 45.0,
	},
	"sheriff": {
		"name": "Sheriff's Delight", "auto": false, "rate": 1.0, "damage": 9999.0, "pellets": 1,
		"spread": 0.0, "mag": 1, "reserve": 0, "reload": 1.0, "range": 300.0,
		"head_mult": 1.0, "head_always": false, "zoom": 0.5, "color": Color(1.0, 0.8, 0.2),
		"power": true,
	},
	"minigun": {
		"name": "Lawnmower Minigun", "auto": true, "rate": 20.0, "damage": 7.0, "pellets": 1,
		"spread": 0.03, "mag": 200, "reserve": 0, "reload": 1.0, "range": 100.0, "spin_up": 0.6,
		"move_mult": 0.55, "head_mult": 1.0, "head_always": false, "zoom": 1.0, "color": Color(0.3, 0.3, 0.3),
		"power": true,
	},
	"bouncer": {
		"name": "Bouncer Grenade Launcher", "type": "bouncer", "auto": false, "rate": 1.3, "damage": 0.0, "pellets": 1,
		"spread": 0.0, "mag": 6, "reserve": 6, "reload": 2.8, "range": 0.0, "speed": 28.0,
		"blast_damage": 150.0, "blast_radius": 4.5, "fuse": 2.0,
		"head_mult": 1.0, "head_always": false, "zoom": 1.0, "color": Color(0.3, 0.4, 0.2), "power": true,
	},
	"railgun": {
		"name": "Zapper Railgun", "type": "rail", "auto": false, "rate": 0.8, "damage": 150.0, "pellets": 1,
		"spread": 0.0, "mag": 4, "reserve": 4, "reload": 2.5, "range": 300.0, "charge": 0.7,
		"head_mult": 1.0, "head_always": false, "scope": "rail", "zoom": 0.5, "color": Color(0.2, 0.6, 0.9), "power": true,
	},
	"flamer": {
		"name": "Hot Plate Flamethrower", "type": "flame", "auto": true, "rate": 12.0, "damage": 3.0, "pellets": 2,
		"spread": 0.08, "mag": 150, "reserve": 0, "reload": 1.0, "range": 9.0, "burn_time": 3.0, "burn_dps": 12.0,
		"head_mult": 1.0, "head_always": false, "zoom": 1.0, "color": Color(0.85, 0.35, 0.1), "power": true,
	},
	"pan": {
		"name": "Golden Frying Pan", "type": "melee", "auto": false, "rate": 1.2, "damage": 999.0, "pellets": 1,
		"spread": 0.0, "mag": 15, "reserve": 0, "reload": 0.0, "range": 3.4, "lunge": 7.0, "back_mult": 1.0,
		"blocks_back": true, "head_mult": 1.0, "head_always": false, "zoom": 1.0, "color": Color(1.0, 0.75, 0.2),
		"power": true,
	},
}

## Every player carries at most this many grenades and mines in total, of any
## kinds, whatever guns they hold (Joe, 2026-12-19).
const MAX_GRENADES := 4
## Throwables. G throws the selected kind; X picks the next kind you have.
const GRENADES := {
	"frag": {"name": "Frag", "start": 2, "max": 4},
	"sticky": {"name": "Sticky", "start": 0, "max": 4},
	"prox": {"name": "Prox Mine", "start": 0, "max": 2},
	"remote": {"name": "Remote Mine", "start": 0, "max": 2},
}


static func has(id: String) -> bool:
	return DATA.has(id)


static func def(id: String) -> Dictionary:
	return DATA[id]


static func is_power(id: String) -> bool:
	return bool(DATA[id].get("power", false))


## One-handed: can be dual-wielded (hold E on a second one).
static func is_dual(id: String) -> bool:
	return bool(DATA[id].get("dual", false))


static func type_of(id: String) -> String:
	return str(DATA[id].get("type", "hitscan"))


static func is_melee(id: String) -> bool:
	return type_of(id) == "melee"


## Melee weapons with mag 0 never run out.
static func unlimited(id: String) -> bool:
	return is_melee(id) and int(DATA[id]["mag"]) == 0
