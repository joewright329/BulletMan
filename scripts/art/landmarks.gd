extends Node
## One big landmark per map (next-round upgrade 5, Joe approved 2026-12-19, ~480 credits).
## Meshy set pieces placed where most of the map can see them: outside the play space on
## open maps, overhead or over solid blocks indoors. Looks only, except where a "solid"
## box is listed: that is a plain hidden block under the prop in a dead corner.
## Turn off with --no-landmarks (before shots).
const Props := preload("res://scripts/art/props.gd")

## map: [[prop, position, opts, solid AABB size or null], ...]  (prop files in assets/models/<map>/)
const SPOTS := {
	"desert": [["lm_desert_tower", Vector3(14, -0.6, -56), {"height": 30.0, "yaw": 20.0, "metal": false}, null]],
	"underwater": [["lm_sub_dome", Vector3(0, -2.0, -42), {"height": 16.0}, null],
		["lm_sub_dome", Vector3(46, -3.0, 22), {"height": 11.0, "yaw": 60.0}, null]],
	"space": [["lm_space_dish", Vector3(-12, -9, -82), {"height": 34.0, "yaw": 200.0}, null]],
	"rainforest": [["lm_jungle_pyramid", Vector3(-6, -1.5, -64), {"height": 38.0, "metal": false}, null]],
	"antarctica": [["lm_polar_radome", Vector3(-14, -1.0, -62), {"height": 18.0, "yaw": 30.0}, null]],
	"steel_mill": [["lm_foundry_crane", Vector3(0, -0.2, 46), {"height": 24.0}, null],
		["lm_foundry_ladle", Vector3(0, 7.4, -3), {"height": 4.2, "yaw": 90.0}, null]],
	"data_centre": [],   # dressed in data_centre._cooling() over the middle chiller
	"mine": [["lm_mine_headframe", Vector3(0, 0, 0), {"fit": Vector3(5.6, 9.7, 5.6), "metal": false}, null],
		["lm_mine_hopper", Vector3(11.2, 0, 11.2),   # was (-11.2, 0, 11.2), on the foot of the west cavern ramp (2026-12-20)
			 {"height": 4.6, "yaw": 45.0, "metal": false}, Vector3(2.2, 4.6, 2.2)]],
	"wet_market": [["lm_market_gate", Vector3(0, 7.4, 0), {"height": 4.0, "metal": false}, null]],
	"haunted_house": [["lm_manor_tree", Vector3(-36, -0.3, 6), {"height": 18.0, "yaw": 40.0, "metal": false}, null],
		["lm_manor_mausoleum", Vector3(35, -0.2, -12), {"height": 8.0, "yaw": -90.0, "metal": false}, null]],
	"office": [["lm_office_sculpture", Vector3(0, 6.7, 0), {"fit": Vector3(4.8, 2.2, 4.8), "metal": false, "tint": Color(1.25, 1.15, 1.0), "lamp": 2.2}, null]],
	"beach": [["lm_beach_lighthouse", Vector3(-50, -0.5, -58), {"height": 28.0, "metal": false}, null]],
	"casino": [],        # dressed in casino._entrance() in place of the fountain statue
}


static func attach(map: Node3D, id: String) -> void:
	if "--no-landmarks" in OS.get_cmdline_user_args():
		return
	for s in SPOTS.get(id, []):
		if Props.scene(id, s[0]) == null:
			continue
		var opts: Dictionary = s[2].duplicate()
		var lamp := float(opts.get("lamp", 0.0))
		opts.erase("lamp")
		Props.place(map, id, s[0], s[1], opts)
		if lamp > 0.0:   # a warm light inside an indoor piece so it doesn't read as a black shape
			var l := OmniLight3D.new()
			l.position = s[1] + Vector3(0, 1.4, 0)
			l.light_energy = lamp
			l.omni_range = 7.0
			l.light_color = Color(1.0, 0.88, 0.7)
			map.add_child(l)
		if s[3] != null:
			var b := CSGBox3D.new()
			b.size = s[3]
			b.position = s[1] + Vector3(0, b.size.y / 2.0, 0)
			b.use_collision = true
			b.visible = false
			map.add_child(b)
