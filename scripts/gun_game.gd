extends RefCounted
## Gun Game: everyone starts on the first weapon of the ladder, and every kill with
## your current weapon moves you to the next one. The first to get a kill with the
## last weapon, the Golden Frying Pan, wins. Getting beaten down (meleed with a gun)
## knocks you back one weapon. No pickups, no grenades: just the ladder.
## The host keeps the levels (Net.gg_level) and tells each player what to hold.

const LADDER := ["rifle", "smg", "burst", "shotgun", "longhorn", "revolver",
	"twinbarrel", "crossbow", "sniper", "minigun", "rocket", "pan"]


static func weapon_at(level: int) -> String:
	return LADDER[clampi(level, 0, LADDER.size() - 1)]


static func steps() -> int:
	return LADDER.size()
