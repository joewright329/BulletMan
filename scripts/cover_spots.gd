extends RefCounted
## Extra cover on the four big open maps (Joe, 2026-12-20: fights felt chaotic, too
## little stalking; from almost every spot on Desert Ruins, Polar Outpost, Jungle
## Temple and Sunny Lagoon you could see more than 40 m). Each spot is where the
## most long sightlines crossed (tools/cover_spots.py over tools/map_grid JSON):
## a tall piece (2.3 m, blocks a standing player) turned across those lines, and
## on every other spot a low piece beside it to crouch behind. Kept 5 m from
## weapons, power-ups, equipment, spawns, flags and launchers, 3 m from walls.
## Solid boxes do the colliding; Meshy props in the map's own style are the look.

const Props := preload("res://scripts/art/props.gd")

## [position on the ground, yaw (degrees), "tall" or "tall+low"]
const SPOTS := {
	"desert": [
		[Vector3(6.0, 0.0, -23.0), -63.0, "tall+low"],
		[Vector3(4.0, 0.0, 18.0), -63.0, "tall"],
		[Vector3(-5.0, 0.0, -22.0), -59.0, "tall+low"],
		[Vector3(6.0, 0.0, 20.0), -59.0, "tall"],
		[Vector3(2.0, 0.0, -17.0), -60.0, "tall+low"],
		[Vector3(6.0, 0.0, 25.0), -72.0, "tall"],
		[Vector3(-2.0, 0.0, 17.0), -62.0, "tall+low"],
		[Vector3(-5.0, 0.0, -18.0), -57.0, "tall"],
		[Vector3(8.0, 0.0, -30.0), -87.0, "tall+low"],
		[Vector3(32.0, 0.0, -14.0), -13.0, "tall"],
		[Vector3(5.0, 0.0, -14.0), -63.0, "tall+low"],
		[Vector3(-21.0, 0.0, -8.0), -29.0, "tall"],
		[Vector3(6.0, 0.0, -33.0), -89.0, "tall+low"],
		[Vector3(-6.0, 0.0, -25.0), -71.0, "tall"],
		[Vector3(4.0, 0.0, 31.0), -89.0, "tall+low"],
		[Vector3(13.0, 0.0, 12.0), -85.0, "tall"],
	],
	"antarctica": [
		[Vector3(4.0, -0.0, 33.0), -92.0, "tall+low"],
		[Vector3(2.0, -0.0, -15.0), -94.0, "tall"],
		[Vector3(-4.0, -0.0, 13.0), -89.0, "tall+low"],
		[Vector3(-2.0, 0.0, -25.0), -86.0, "tall"],
		[Vector3(-8.0, -0.0, 29.0), -101.0, "tall+low"],
		[Vector3(2.0, -0.0, -12.0), -90.0, "tall"],
		[Vector3(-9.0, -0.0, 26.0), -107.0, "tall+low"],
		[Vector3(34.0, -0.0, -2.0), -7.0, "tall"],
		[Vector3(5.0, -0.0, 36.0), -91.0, "tall+low"],
		[Vector3(-4.0, -0.0, 10.0), -87.0, "tall"],
		[Vector3(-32.0, -0.0, -3.0), -14.0, "tall+low"],
		[Vector3(19.0, -0.0, -15.0), -103.0, "tall"],
		[Vector3(-9.0, -0.0, 32.0), -88.0, "tall+low"],
		[Vector3(-9.0, -0.0, -15.0), -72.0, "tall"],
		[Vector3(19.0, -0.0, -11.0), -95.0, "tall+low"],
		[Vector3(6.0, -0.0, 13.0), -103.0, "tall"],
	],
	"rainforest": [
		[Vector3(-27.0, -0.0, -5.0), -179.0, "tall+low"],
		[Vector3(29.0, -0.0, -8.0), -2.0, "tall"],
		[Vector3(-24.0, -0.0, -10.0), -170.0, "tall+low"],
		[Vector3(-5.0, -0.0, -34.0), -89.0, "tall"],
		[Vector3(-5.0, -0.0, 33.0), -91.0, "tall+low"],
		[Vector3(32.0, -0.0, 28.0), -169.0, "tall"],
		[Vector3(-27.0, -0.0, 10.0), -8.0, "tall+low"],
		[Vector3(26.0, -0.0, -10.0), -9.0, "tall"],
		[Vector3(-5.0, -0.0, 30.0), -87.0, "tall+low"],
		[Vector3(-30.0, -0.0, -16.0), -177.0, "tall"],
		[Vector3(-3.0, -0.0, 26.0), -86.0, "tall+low"],
		[Vector3(-4.0, -0.0, 36.0), -89.0, "tall"],
		[Vector3(-4.0, -0.0, -36.0), -91.0, "tall+low"],
		[Vector3(27.0, -0.0, 13.0), -0.0, "tall"],
		[Vector3(-13.0, -0.0, -30.0), -106.0, "tall+low"],
		[Vector3(24.0, -0.0, 13.0), -166.0, "tall"],
	],
	"beach": [
		[Vector3(-9.0, 0.0, 6.0), -100.0, "tall+low"],
		[Vector3(11.0, 0.0, 11.0), -95.0, "tall"],
		[Vector3(7.0, 0.0, 16.0), -97.0, "tall+low"],
		[Vector3(20.0, 0.0, 9.0), -105.0, "tall"],
		[Vector3(8.0, 0.0, 13.0), -110.0, "tall+low"],
		[Vector3(-19.0, 0.0, 11.0), -120.0, "tall"],
		[Vector3(17.0, 0.0, 11.0), -116.0, "tall+low"],
		[Vector3(-4.0, 0.0, 30.0), -89.0, "tall"],
		[Vector3(-1.0, 0.0, 19.0), -90.0, "tall+low"],
		[Vector3(-29.0, 0.0, 6.0), -72.0, "tall"],
		[Vector3(-14.0, 0.0, 12.0), -165.0, "tall+low"],
		[Vector3(1.0, 0.0, 15.0), -82.0, "tall"],
		[Vector3(31.0, 0.0, 8.0), -119.0, "tall+low"],
		[Vector3(-23.0, 0.0, 11.0), -162.0, "tall"],
		[Vector3(-3.0, 0.0, 15.0), -53.0, "tall+low"],
		[Vector3(-36.0, 0.0, 13.0), -17.0, "tall"],
	],
}

## Per map: tall pieces (cycled) and the low piece, as [kit, prop].
const STYLE := {
	"desert": {"tall": [["desert", "boulders"], ["desert", "rubble"], ["desert", "rocks"]], "low": ["desert", "sandbags"], "tint": Color(0.78, 0.68, 0.52)},
	"antarctica": {"tall": [["antarctica", "ap_iceblock"], ["antarctica", "ap_crates"], ["antarctica", "ice"]], "low": ["antarctica", "crates"], "tint": Color(0.82, 0.86, 0.9)},
	"rainforest": {"tall": [["rainforest", "rocks"], ["rainforest", "crates"], ["rainforest", "rocks"]], "low": ["rainforest", "roots"], "tint": Color(0.42, 0.45, 0.38)},
	"beach": {"tall": [["beach", "rocks"], ["beach", "crates"], ["beach", "rocks"]], "low": ["beach", "boat"], "tint": Color(0.62, 0.58, 0.5)},
}
const TALL := Vector3(3.0, 2.3, 1.6)
const LOW := Vector3(2.6, 1.05, 1.0)
const SINK := 0.3   # into the ground, for dunes and snow


static func attach(map: Node3D, id: String) -> void:
	if not SPOTS.has(id) or "--no-cover" in OS.get_cmdline_user_args():
		return
	var st: Dictionary = STYLE[id]
	var holder := Node3D.new()
	holder.name = "CoverSpots"
	map.add_child(holder)
	var plain := StandardMaterial3D.new()
	plain.albedo_color = st.tint
	plain.roughness = 0.95
	var i := 0
	for spot in SPOTS[id]:
		var at: Vector3 = spot[0]
		var yaw: float = spot[1]
		var piece := Node3D.new()
		piece.position = at
		piece.rotation_degrees.y = yaw
		holder.add_child(piece)
		var t: Array = st.tall[i % st.tall.size()]
		_piece(piece, Vector3.ZERO, TALL * Vector3(1.0 - 0.15 * (i % 3), 1.0, 1.0), t, plain)
		if str(spot[2]) == "tall+low":
			_piece(piece, Vector3(0, 0, 2.2 if i % 4 == 0 else -2.2), LOW, st.low, plain)
		i += 1


static func _piece(parent: Node3D, at: Vector3, size: Vector3, prop: Array, plain: Material) -> void:
	var b := CSGBox3D.new()
	b.size = size + Vector3(0, SINK, 0)
	b.position = at + Vector3(0, (size.y - SINK) / 2.0, 0)
	b.material = plain
	b.use_collision = true
	b.collision_layer = 1
	b.collision_mask = 0
	parent.add_child(b)
	if Props.scene(str(prop[0]), str(prop[1])) == null:
		return
	b.visible = false
	Props.place(parent, str(prop[0]), str(prop[1]), at + Vector3(0, -SINK * 0.5, 0), {"fit": size + Vector3(0.1, SINK * 0.5, 0.1)})
