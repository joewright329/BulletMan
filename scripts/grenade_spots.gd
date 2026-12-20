extends RefCounted
## Where grenades sit on each map, and which kind. Like Halo, each map has Frag plus one
## second kind (Loadout.MAP_NADES, Joe 2026-12-20) and each spot always holds the same
## kind. Spots: open, reachable floor away from weapons, power-ups, equipment and
## spawns, spread over the map, never two in a line (tools/map_grid JSON + the picker
## in tools/grenade_spots.py). Desert Ruins keeps its own hand-placed frag + sticky pairs.

const Powerup := preload("res://scripts/powerup.gd")
const RESPAWN := 30.0

const SPOTS := {
	"underwater": [["nade_frag", Vector3(6.0, 0.00, 0.0)], ["nade_prox", Vector3(-16.0, 0.00, -23.0)], ["nade_frag", Vector3(-4.0, 0.00, 30.0)], ["nade_prox", Vector3(23.0, 0.00, -16.0)]],
	"space": [["nade_frag", Vector3(4.0, 0.00, -2.0)], ["nade_sticky", Vector3(-27.0, 5.00, 4.0)], ["nade_frag", Vector3(29.0, 0.00, 1.0)]],
	"rainforest": [["nade_frag", Vector3(5.0, 0.00, -11.0)], ["nade_prox", Vector3(-12.0, 0.00, 30.0)], ["nade_frag", Vector3(-35.0, 0.00, -4.0)], ["nade_prox", Vector3(17.0, 0.00, 18.0)]],
	"antarctica": [["nade_frag", Vector3(4.0, 0.00, 7.0)], ["nade_remote", Vector3(14.0, 0.00, -34.0)], ["nade_frag", Vector3(-29.0, 0.00, -16.0)], ["nade_remote", Vector3(38.0, 0.00, -6.0)]],
	"steel_mill": [["nade_frag", Vector3(3.0, 0.00, 0.0)], ["nade_sticky", Vector3(-17.0, 0.00, 27.0)], ["nade_frag", Vector3(17.0, 0.00, 21.0)], ["nade_sticky", Vector3(-11.0, 0.00, -6.0)]],
	"data_centre": [["nade_frag", Vector3(10.0, 0.00, -1.0)], ["nade_prox", Vector3(-11.0, 0.00, 16.0)], ["nade_frag", Vector3(24.0, 0.00, -15.0)], ["nade_prox", Vector3(-5.0, 0.00, 7.0)]],
	"mine": [["nade_frag", Vector3(4.0, 0.00, -4.0)], ["nade_remote", Vector3(-2.0, 0.00, 10.0)], ["nade_frag", Vector3(10.0, 0.00, 4.0)], ["nade_remote", Vector3(-16.0, 0.00, 0.0)]],
	"wet_market": [["nade_frag", Vector3(1.0, 0.00, -4.0)], ["nade_sticky", Vector3(17.0, 4.63, 21.0)], ["nade_frag", Vector3(10.0, 0.00, 13.0)], ["nade_sticky", Vector3(-19.0, 0.00, -10.0)]],
	"haunted_house": [["nade_frag", Vector3(0.0, 0.23, 6.0)], ["nade_prox", Vector3(-19.0, 3.80, -2.0)], ["nade_frag", Vector3(12.0, 0.00, -19.0)], ["nade_prox", Vector3(-10.0, 0.00, -12.0)]],
	"office": [["nade_frag", Vector3(5.0, 0.10, 0.0)], ["nade_remote", Vector3(-3.0, 4.50, 12.0)], ["nade_frag", Vector3(-14.0, 0.10, 6.0)], ["nade_remote", Vector3(17.0, 4.50, -4.0)]],
	"beach": [["nade_frag", Vector3(-4.0, 0.00, 7.0)], ["nade_sticky", Vector3(40.0, 0.00, 15.0)], ["nade_frag", Vector3(14.0, 0.00, 32.0)], ["nade_sticky", Vector3(-37.0, 0.00, -4.0)]],
	"casino": [["nade_frag", Vector3(-4.0, 0.80, 0.0)], ["nade_remote", Vector3(-21.0, 4.50, -16.0)], ["nade_frag", Vector3(20.0, 0.00, 10.0)], ["nade_remote", Vector3(-13.0, 0.00, 17.0)]],
}


static func attach(map: Node3D, id: String) -> void:
	if not SPOTS.has(id):
		return
	var holder := Node3D.new()
	holder.name = "GrenadeSpots"
	map.add_child(holder)
	var i := 0
	for spot in SPOTS[id]:
		var kind := str(spot[0])
		if not Powerup.KINDS.has(kind):
			continue
		var u := Powerup.new()
		u.setup("Nade%d" % i, kind, RESPAWN)
		holder.add_child(u)
		u.position = spot[1]
		i += 1
