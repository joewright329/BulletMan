extends Node
## Immersion round (2026-12-21): breaks up flat, clean-looking surfaces.
## - Every plain CSG box drawn with the real_world shader gets its half size, so the
##   shader can wear and chip its edges and dirty the foot of its sides.
## - Per map: rough rock (warped texture + uneven bumps) on cliff and cave stone,
##   per-box shade variety on brick and adobe, and how worn things are (clean in
##   the office and the station, battered in the foundry and the mine).
## Looks only. Skipped headless; --no-wear for before shots.

const RealShader := preload("res://shaders/real_world.gdshader")

const WEAR := {
	"desert": 0.6, "underwater": 0.35, "space": 0.2, "rainforest": 0.6, "antarctica": 0.45,
	"steel_mill": 0.8, "data_centre": 0.25, "mine": 0.75, "wet_market": 0.55,
	"haunted_house": 0.6, "office": 0.15, "beach": 0.5, "casino": 0.05,
}
## texture file (kit/name.jpg) -> {param: value}
const TUNE := {
	"mine/rock.jpg": {"rocky": 0.0},
	"mine/rockdark.jpg": {"rocky": 0.0},
	"rainforest/stone.jpg": {"rocky": 0.35, "box_vary": 0.5},
	"rainforest/moss.jpg": {"rocky": 0.3},
	"beach/rock.jpg": {"rocky": 0.8},
	"desert/rock.jpg": {"rocky": 0.5},
	"desert/adobe.jpg": {"box_vary": 0.45},
	"desert/slabs.jpg": {"box_vary": 0.5},
	"steel_mill/brick.jpg": {"box_vary": 0.8},
	"steel_mill/rust.jpg": {"box_vary": 0.5},
	"steel_mill/brick_soot.jpg": {"box_vary": 0.3},
	"haunted_house/stone.jpg": {"box_vary": 0.5},
	"haunted_house/siding.jpg": {"box_vary": 0.35},
	"wet_market/plaster.jpg": {"box_vary": 0.5},
	"wet_market/plaster2.jpg": {"box_vary": 0.5},
	"antarctica/hut.jpg": {"box_vary": 0.4},
	"underwater/hull.jpg": {"box_vary": 0.3},
	"underwater/bulkhead.jpg": {"box_vary": 0.25},
}


static func attach(map: Node3D, id: String) -> void:
	if DisplayServer.get_name() == "headless" or "--no-wear" in OS.get_cmdline_user_args():
		return
	var n := new()
	n.name = "SurfaceWear"
	n.set_meta("map_id", id)
	map.add_child(n)


func _ready() -> void:
	# Map scripts and the cover/trim passes add boxes as they build: wait a moment.
	await get_tree().process_frame
	await get_tree().process_frame
	var id := str(get_meta("map_id"))
	var wear: float = WEAR.get(id, 0.5)
	var done := {}
	var boxes := 0
	for node in get_parent().find_children("*", "CSGBox3D", true, false):
		var b := node as CSGBox3D
		if not b.is_root_shape():
			continue   # part of a combined shape: its mesh lives on the root
		var m := b.material as ShaderMaterial
		if m == null or m.shader != RealShader:
			continue
		b.set_instance_shader_parameter("box_half", b.size * 0.5)
		boxes += 1
		if done.has(m):
			continue
		done[m] = true
		m.set_shader_parameter("wear", wear)
		var tex := m.get_shader_parameter("albedo_tex") as Texture2D
		if tex:
			var key := tex.resource_path.get_base_dir().get_file() + "/" + tex.resource_path.get_file()
			for k in TUNE.get(key, {}):
				m.set_shader_parameter(k, TUNE[key][k])
	if OS.get_environment("WEAR_DEBUG") == "1":
		print("WEAR %s boxes=%d materials=%d" % [id, boxes, done.size()])
