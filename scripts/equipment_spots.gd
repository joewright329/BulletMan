extends RefCounted
## Where equipment sits on each map: four spots per map, on open floor away from
## the other pickups (found with tools/spawn_finder.gd --items --want=4, the open
## maps with --max-r=30 so nothing ends up out in a far corner).

const SPOTS := {
	"desert": [Vector3(10.0, 0.0, 11.5), Vector3(10.0, 0.0, -11.0), Vector3(-9.5, 0.0, 11.5), Vector3(25.0, 0.0, 11.5)],
	"underwater": [Vector3(-14.0, 0.0, -9.5), Vector3(-9.5, 0.0, -24.5), Vector3(-5.0, 0.0, 28.0), Vector3(7.0, 0.0, -24.5)],
	"space": [Vector3(-35.0, 0.0, -8.0), Vector3(-30.5, 5.0, 8.5), Vector3(-26.0, 0.0, 8.5), Vector3(10.0, 0.0, 10.0)],
	"rainforest": [Vector3(29.5, 0.0, -29.0), Vector3(-12.5, 0.0, 16.0), Vector3(13.0, 0.0, -15.5), Vector3(-24.5, 0.0, -21.5)],
	"antarctica": [Vector3(-29.0, 0.0, 16.0), Vector3(-6.5, 0.0, 13.0), Vector3(10.0, 0.0, 13.0), Vector3(29.5, 0.0, 14.5)],
	"steel_mill": [Vector3(-5.0, 0.0, 16.0), Vector3(-14.0, 0.0, -14.0), Vector3(-26.0, 0.0, 29.5), Vector3(11.5, 0.0, -11.0)],
	"data_centre": [Vector3(-11.0, 0.0, 11.5), Vector3(11.5, 0.0, 2.5), Vector3(8.5, 0.0, -11.0), Vector3(-21.5, 0.0, 7.0)],
	"mine": [Vector3(22.0, 0.0, 16.0), Vector3(-15.5, 0.0, -21.5), Vector3(-15.5, 4.5, 4.0), Vector3(11.5, 0.0, 20.5)],
	"wet_market": [Vector3(34.0, 0.0, 5.5), Vector3(8.5, 0.0, -24.5), Vector3(13.0, 0.0, 11.5), Vector3(10.0, 0.0, -11.0)],
	"haunted_house": [Vector3(14.5, 0.0, 25.0), Vector3(11.5, 0.0, 10.0), Vector3(-5.0, 0.0, -20.0), Vector3(-11.0, 0.0, -11.0)],
	"office": [Vector3(16.0, 4.5, -0.5), Vector3(-11.0, 0.1, -0.5), Vector3(10.0, 0.1, -0.5), Vector3(26.5, 0.1, 7.0)],
	"beach": [Vector3(11.5, 0.0, 5.5), Vector3(-29.0, 0.0, 5.5), Vector3(-14.0, 0.0, 5.5), Vector3(14.5, 0.0, 29.5)],
	"casino": [Vector3(-15.5, 0.0, 19.0), Vector3(-5.0, 0.0, 19.0), Vector3(14.5, 0.0, 19.0), Vector3(-23.0, 0.0, -11.0)],
}


static func attach(map: Node3D, id: String) -> void:
	if not SPOTS.has(id):
		return
	var holder := Node3D.new()
	holder.name = "Equipment"
	map.add_child(holder)
	var i := 0
	for at in SPOTS[id]:
		var e: Node3D = load("res://scripts/equipment_pickup.gd").new()
		e.setup("Equip%d" % i, i)
		holder.add_child(e)
		e.position = at
		i += 1
