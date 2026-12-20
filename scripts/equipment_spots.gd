extends RefCounted
## Where equipment sits on each map, and what. Like Halo, each spot always holds the
## same item, and each map only has the two or three items that suit it (Joe,
## 2026-12-20: no rows of identical spots, not every item on every map).
## Spots: open, reachable floor away from other pickups and spawns, spread over the
## map, an upper floor first where there is one, never two in a line (tools/map_grid
## JSON + the picker in tools/equipment_spots.py).

const SPOTS := {
	"desert": [["bubble", Vector3(-1.0, 3.0, -3.0)], ["cover", Vector3(-11.0, 0.0, 36.0)], ["jammer", Vector3(34.0, 0.0, 14.0)], ["cover", Vector3(-36.0, 0.0, -15.0)]],
	"underwater": [["regen", Vector3(29.0, 3.5, 0.0)], ["flare", Vector3(-23.0, 0.0, 14.0)], ["drainer", Vector3(-2.0, 0.0, -29.0)]],
	"space": [["bubble", Vector3(27.0, 5.0, -4.0)], ["drainer", Vector3(-31.0, 5.0, 7.0)], ["jammer", Vector3(-5.0, 0.0, 1.0)]],
	"rainforest": [["cover", Vector3(-9.0, 0.0, 0.0)], ["flare", Vector3(28.0, 0.0, -23.0)], ["regen", Vector3(22.0, 0.0, 18.0)], ["flare", Vector3(-15.0, 0.2, -35.0)]],
	"antarctica": [["bubble", Vector3(-1.0, 0.1, 2.0)], ["cover", Vector3(36.0, 0.0, 22.0)], ["jammer", Vector3(30.0, 0.0, -24.0)], ["bubble", Vector3(-13.0, 0.0, 38.0)]],
	"steel_mill": [["drainer", Vector3(-4.0, 0.0, 8.0)], ["regen", Vector3(18.0, 0.0, 26.0)], ["flare", Vector3(12.0, 0.0, -12.0)]],
	"data_centre": [["flare", Vector3(5.0, 0.0, 0.0)], ["jammer", Vector3(-17.0, 0.0, 16.0)], ["drainer", Vector3(-10.0, 0.0, -17.0)]],
	"mine": [["regen", Vector3(0.0, 0.0, -1.0)], ["flare", Vector3(10.0, 0.0, -8.0)], ["bubble", Vector3(-10.0, 0.0, 7.0)]],
	"wet_market": [["jammer", Vector3(17.0, 4.6, 15.0)], ["cover", Vector3(-20.0, 0.0, -18.0)], ["drainer", Vector3(5.0, 0.0, -1.0)]],
	"haunted_house": [["flare", Vector3(-14.0, 3.8, 2.0)], ["drainer", Vector3(22.0, 0.0, -6.0)], ["regen", Vector3(4.0, 0.0, 23.0)]],
	"office": [["cover", Vector3(8.0, 4.5, 6.0)], ["jammer", Vector3(-6.0, 0.1, -8.0)], ["bubble", Vector3(25.0, 4.5, -1.0)]],
	"beach": [["bubble", Vector3(5.0, 0.0, 6.0)], ["cover", Vector3(-33.0, 0.0, -13.0)], ["regen", Vector3(-27.0, 0.0, 28.0)], ["cover", Vector3(42.0, 0.0, -1.0)]],
	"casino": [["flare", Vector3(-20.0, 4.5, 2.0)], ["bubble", Vector3(21.0, 0.0, -9.0)], ["jammer", Vector3(-1.0, 0.0, 9.0)]],
}


static func attach(map: Node3D, id: String) -> void:
	if not SPOTS.has(id):
		return
	var holder := Node3D.new()
	holder.name = "Equipment"
	map.add_child(holder)
	var i := 0
	for spot in SPOTS[id]:
		var e: Node3D = load("res://scripts/equipment_pickup.gd").new()
		e.setup("Equip%d" % i, str(spot[0]))
		holder.add_child(e)
		e.position = spot[1]
		i += 1
