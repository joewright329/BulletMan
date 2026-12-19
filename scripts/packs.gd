extends RefCounted
## Custom game options: weapon packs and silly match modifiers.
## The host picks them (Net.settings); see net.gd for every setting.
##
## MAP_PACKS swap what the map's weapon spots hold (fed to Loadout.override).
## START_PACKS are what you spawn with. With "player_packs" on, each player
## picks their own start pack before the match (Net.submit_pack).

const MAP_PACKS := {
	"classic": {"label": "Classic", "about": "Every weapon can turn up", "override": {}},
	"snipers": {"label": "Snipers", "about": "Long guns only",
		"override": {"power": {"any": ["sniper", "railgun", "sheriff"]},
			"heavy": {"any": ["longhorn", "crossbow"]}, "standard": {"any": ["longhorn", "revolver"]}}},
	"close": {"label": "Close Quarters", "about": "Shotguns, blades and fire",
		"override": {"power": {"any": ["pan", "flamer", "minigun"]},
			"heavy": {"any": ["shotgun", "twinbarrel", "machete"]}, "standard": {"any": ["smg", "hornet", "twinbarrel"]}}},
	"explosives": {"label": "Explosives", "about": "Things that go boom",
		"override": {"power": {"any": ["rocket", "bouncer"]},
			"heavy": {"any": ["crossbow", "bouncer"]}, "standard": {"any": ["crossbow"]}}},
	"wild_west": {"label": "Wild West", "about": "Six-shooters, twin barrels and the Sheriff",
		"override": {"power": {"any": ["sheriff"]},
			"heavy": {"any": ["twinbarrel", "harpoon"]}, "standard": {"any": ["revolver", "longhorn"]}}},
	"power": {"label": "Power Frenzy", "about": "Every spot holds a power weapon",
		"override": {"power": {"any": ["rocket", "minigun", "bouncer", "railgun", "sheriff", "flamer", "pan", "sniper"]},
			"heavy": {"any": ["rocket", "minigun", "bouncer", "railgun", "flamer", "pan", "sniper"]},
			"standard": {"any": ["rocket", "minigun", "bouncer", "railgun", "flamer", "pan", "sniper"]}}},
	"melee": {"label": "Blades", "about": "Machetes and the golden pan", "override": {
		"power": {"any": ["pan"]}, "heavy": {"any": ["machete"]}, "standard": {"any": ["machete"]}}},
}

## [main hand, second weapon]. "dual" spawns dual-wielding the main hand.
const START_PACKS := {
	"classic": {"label": "Classic", "weapons": ["rifle", "pistol"]},
	"marksman": {"label": "Marksman", "weapons": ["longhorn", "pistol"]},
	"brawler": {"label": "Brawler", "weapons": ["shotgun", "machete"]},
	"gunslinger": {"label": "Gunslinger", "weapons": ["revolver", "twinbarrel"], "dual": true},
	"spray": {"label": "Spray and Pray", "weapons": ["smg", "burst"], "dual": true},
	"hunter": {"label": "Hunter", "weapons": ["crossbow", "harpoon"]},
	"sniper": {"label": "Sniper", "weapons": ["sniper", "pistol"]},
}

const MODIFIERS := {
	"one_hit": {"label": "One Hit Kills", "about": "Any hit kills"},
	"melee_only": {"label": "Melee Only", "about": "Guns don't shoot: blades and gun butts"},
	"paintball": {"label": "Paintball", "about": "Every shot leaves a splat of your colour"},
	"big_head": {"label": "Big Heads", "about": "Huge heads, easy headshots"},
	# Weapon locks: everyone spawns with "weapons", the map's spots only hold "spots".
	# The first lock picked wins if several are on.
	"swords_only": {"label": "Swords Only", "about": "Machetes only: no guns, no grenades",
		"lock": {"weapons": ["machete", "rifle"], "guns_off": true, "no_grenades": true,
			"spots": {"power": {"any": ["machete"]}, "heavy": {"any": ["machete"]}, "standard": {"any": ["machete"]}}}},
	"snipers_only": {"label": "Snipers Only", "about": "Sniper Rifles and Longhorns, no grenades",
		"lock": {"weapons": ["sniper", "longhorn"], "no_grenades": true,
			"spots": {"power": {"any": ["sniper", "railgun"]}, "heavy": {"any": ["sniper", "longhorn"]}, "standard": {"any": ["longhorn", "sniper"]}}}},
	"shotguns_only": {"label": "Shotguns Only", "about": "Shotguns and Twin Barrels",
		"lock": {"weapons": ["shotgun", "twinbarrel"],
			"spots": {"power": {"any": ["shotgun", "twinbarrel"]}, "heavy": {"any": ["shotgun", "twinbarrel"]}, "standard": {"any": ["twinbarrel", "shotgun"]}}}},
	"rockets_only": {"label": "Rockets Only", "about": "Rocket Launchers and Bouncers, chaos",
		"lock": {"weapons": ["rocket", "bouncer"],
			"spots": {"power": {"any": ["rocket", "bouncer"]}, "heavy": {"any": ["rocket", "bouncer"]}, "standard": {"any": ["bouncer", "rocket"]}}}},
}
