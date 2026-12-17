extends RefCounted
## Weapon definitions. Damage numbers assume 70 shield + 45 health = 115 total.
## head_mult applies once the target's shield is down, or always if head_always.
## "power": a power weapon. It sits on one spot per map, respawns on a long timer
## (with a countdown on everyone's HUD) and its ammo is never topped up.
## "projectile": fires a rocket (scripts/rocket.gd) instead of an instant hit.

const DATA := {
	"rifle": {
		"name": "Assault Rifle", "auto": true, "rate": 9.0, "damage": 7.0, "pellets": 1,
		"spread": 0.016, "mag": 32, "reserve": 160, "reload": 2.0, "range": 150.0,
		"head_mult": 1.0, "head_always": false, "zoom": 0.75, "color": Color(0.35, 0.4, 0.35),
	},
	"pistol": {
		"name": "Pistol", "auto": false, "rate": 4.0, "damage": 16.0, "pellets": 1,
		"spread": 0.003, "mag": 12, "reserve": 48, "reload": 1.4, "range": 120.0,
		"head_mult": 3.0, "head_always": false, "zoom": 0.6, "color": Color(0.3, 0.3, 0.35),
	},
	"shotgun": {
		"name": "Shotgun", "auto": false, "rate": 1.1, "damage": 11.0, "pellets": 8,
		"spread": 0.07, "mag": 6, "reserve": 18, "reload": 2.6, "range": 30.0,
		"head_mult": 1.0, "head_always": false, "zoom": 1.0, "color": Color(0.55, 0.35, 0.2),
	},
	"sniper": {
		"name": "Sniper Rifle", "auto": false, "rate": 0.9, "damage": 85.0, "pellets": 1,
		"spread": 0.0, "mag": 4, "reserve": 12, "reload": 2.8, "range": 400.0,
		"head_mult": 3.0, "head_always": true, "zoom": 0.25, "color": Color(0.2, 0.25, 0.45),
		"power": true,
	},
	"rocket": {
		"name": "Rocket Launcher", "auto": false, "rate": 0.85, "damage": 0.0, "pellets": 1,
		"spread": 0.0, "mag": 2, "reserve": 4, "reload": 3.0, "range": 200.0,
		"head_mult": 1.0, "head_always": false, "zoom": 0.6, "color": Color(0.35, 0.45, 0.25),
		"power": true, "projectile": true, "blast_damage": 160.0, "blast_radius": 5.0, "speed": 38.0,
	},
}


static func is_power(id: String) -> bool:
	return bool(DATA[id].get("power", false))


static func has(id: String) -> bool:
	return DATA.has(id)


static func def(id: String) -> Dictionary:
	return DATA[id]
