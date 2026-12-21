extends RefCounted
## Words for the menus: a one-line story for each arena (loading screen, Join list)
## and the loading-screen tips. Tips write keys as {action}; tip() swaps in the
## player's own key (or pad button) from keybinds.gd, so a rebound key reads right.

const Keybinds := preload("res://scripts/keybinds.gd")

const BLURBS := {
	"desert": "Sun-bleached ruins around a raised temple. Snipers own the towers; the tunnel under the ruin is the quiet way in.",
	"underwater": "A sunken research base under the sea. Mind the central pit: it floods on a timer, and drains to reveal the rocket.",
	"space": "A long, bright station above a planet. Hold the sky-bridges, and when the station slips into shadow, the lanes go dark.",
	"rainforest": "A stepped temple in a jungle clearing, ringed by treehouses and rope bridges. The ferns hide you; they won't stop a bullet.",
	"antarctica": "A red research station on the ice. Warm, tight corridors inside; a wide frozen lake and a deep crevasse outside.",
	"steel_mill": "A dark casting hall with a roaring furnace, catwalks overhead and a rail yard out the back doors.",
	"data_centre": "Long aisles of humming server racks. Pre-aim the corners, and watch the control room window above the hall.",
	"mine": "A cavern dug deep underground: a timber tower in the pit, a rail tunnel looping round it, and four chambers off the dark.",
	"wet_market": "A lantern-lit fish market. Stalls, crates and corner shops: short sight lines, lots of corners, climb the rooftops.",
	"haunted_house": "An old manor in a garden of gravestones. A grand stair hall, creaking bedrooms above, and the attic eyes watching.",
	"office": "Two open-plan floors around a tall atrium. The glass is long gone above waist height, so the cubicles won't save you.",
	"beach": "A sunny beach round a turquoise lagoon. Long shots across the water, a pier to the island, and a lighthouse on the point.",
	"casino": "Neon, slot machines and a giant roulette wheel under the chandelier. The loudest floor in town, and the vault is full of gold.",
}

const TIPS := [
	"Hold {sprint} to sprint. Press {crouch} mid-sprint to slide into cover.",
	"Your shield comes back on its own. Break line of sight and let it recharge.",
	"Melee ({melee}) from behind is an instant kill.",
	"Pop their shield first, then go for the head.",
	"Press {grenade} to throw a grenade and {grenade_switch} to change grenade type.",
	"Equipment is one use only. Pick it up, then press {equipment} when it counts.",
	"A Bubble Shield stops bullets and grenades both ways. Fight inside it, or wait it out.",
	"A Regenerator refills everyone inside it, enemies too, even under fire.",
	"Overshield doubles your shield until it's shot off. It does not recharge past normal.",
	"Camo makes you nearly invisible for 20 seconds. Firing gives you away a little.",
	"Power weapons come back on a timer. The HUD counts them down.",
	"You carry two guns. Press {swap_weapon} to swap, and {interact} to pick up the one on the floor.",
	"There are no ammo boxes: walk over the same gun you carry to strip its rounds.",
	"Press {ping} to mark a spot for your team.",
	"Hold {scoreboard} to see the scores mid-match.",
	"Press {inspect} to admire your gun. It won't help you win.",
	"Sticky grenades stick to players. So does the blame.",
	"High ground wins fights, but everyone can see you up there.",
	"Jump pads and teleporters are loud. Expect company where they land.",
	"Can't hear your team? Press {voice_mic} to switch your mic on or off.",
]


static func blurb(map_id: String) -> String:
	return str(BLURBS.get(map_id, "Load up, find a gun, and be the one who walks out."))


## Tip number i (wraps round), with {action} swapped for the player's key.
static func tip(i: int) -> String:
	var t: String = TIPS[posmod(i, TIPS.size())]
	var at := t.find("{")
	while at >= 0:
		var end := t.find("}", at)
		if end < 0:
			break
		var action := t.substr(at + 1, end - at - 1)
		var key := Keybinds.hint(action)
		t = t.substr(0, at) + key + t.substr(end + 1)
		at = t.find("{", at + key.length())
	return t
