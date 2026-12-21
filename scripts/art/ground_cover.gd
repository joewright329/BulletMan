extends Node
## Ground cover (next-round upgrade 3, Joe approved 2026-12-19): thick, patchy grass, scrub,
## weeds and pebbles over the open outdoor ground, so it stops reading as one flat sheet.
## One Meshy clump per map, drawn as a MultiMesh (one draw call). Looks only: no collision,
## so you walk and shoot through it. Kept off spawns, pickups, flags, roofs and indoors.
## The count follows the graphics setting.

const Props := preload("res://scripts/art/props.gd")
const Gfx := preload("res://scripts/gfx.gd")

## map: [kit, prop, height m, spacing m, area half-size, ground y min, ground y max, tint]
const COVER := {
	"desert": ["@blades", "", 0.45, 1.5, 46.0, -0.5, 0.6, Color(0.6, 0.5, 0.3), Color(0.3, 0.26, 0.16)],   # dry straw tufts
	"rainforest": ["rainforest", "gc_jungle", 0.55, 1.3, 42.0, -0.5, 0.6, Color(0.9, 0.95, 0.9)],
	"beach": ["@blades", "", 0.6, 1.9, 46.0, -0.1, 1.2, Color(0.5, 0.56, 0.3), Color(0.22, 0.3, 0.14)],   # dune grass
	"antarctica": ["antarctica", "gc_polar", 0.32, 4.5, 42.0, -0.5, 0.6, Color(1.25, 1.25, 1.3)],
	"haunted_house": ["haunted_house", "gc_manor", 0.8, 1.3, 34.0, -0.5, 0.6, Color(0.8, 0.78, 0.72)],
}
const MAX := 2400
const CELL := 12.0   # metres: one MultiMesh per patch this size

var map_id := ""
var count := 0


static func attach(map: Node3D, id: String) -> void:
	if not COVER.has(id):
		return
	var g: Node = load("res://scripts/art/ground_cover.gd").new()
	g.name = "GroundCover"
	g.map_id = id
	map.add_child(g)


func _ready() -> void:
	if DisplayServer.get_name() == "headless" and not OS.get_cmdline_user_args().has("--trim"):
		return
	if OS.get_cmdline_user_args().has("--no-cover"):
		return
	for i in 5:
		await get_tree().physics_frame
	var c: Array = COVER[map_id]
	var mesh: Mesh
	var base_scale := 1.0
	var lift := 0.0
	if c[0] == "@blades":   # thin grass blades made in code: reads better than any clump model
		mesh = _blades(float(c[2]), c[7], c[8])
	else:
		var ps := Props.scene(c[0], c[1])
		if ps == null:
			return
		var inst := ps.instantiate()
		var mi: MeshInstance3D = null
		for n in inst.find_children("*", "MeshInstance3D", true, false):
			mi = n
			break
		if mi == null:
			inst.free()
			return
		mesh = mi.mesh
		inst.free()
		var b := Props.bounds(c[0], c[1])
		base_scale = float(c[2]) / maxf(b.size.y, 0.01)
		lift = -b.position.y * base_scale   # sit the clump's base on the ground
	var space := (get_parent() as Node3D).get_world_3d().direct_space_state
	var avoid: Array[Vector3] = []
	for g in ["spawn_points", "pickups", "powerups", "ctf"]:
		for n in get_tree().get_nodes_in_group(g):
			if n is Node3D:
				avoid.append((n as Node3D).global_position)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(map_id) + 17
	var noise := FastNoiseLite.new()
	noise.seed = hash(map_id)
	noise.frequency = 0.06
	var step: float = c[3]
	var half: float = c[4]
	var limit := Gfx.count(MAX)
	var xfs: Array[Transform3D] = []
	var x := -half
	while x <= half and xfs.size() < limit:
		var z := -half
		while z <= half and xfs.size() < limit:
			var px := x + rng.randf_range(-0.45, 0.45) * step
			var pz := z + rng.randf_range(-0.45, 0.45) * step
			z += step
			if noise.get_noise_2d(px, pz) < -0.15:   # patchy, with bare ground between
				continue
			var q := PhysicsRayQueryParameters3D.create(Vector3(px, 30, pz), Vector3(px, -6, pz), 1)
			var hit := space.intersect_ray(q)
			if hit.is_empty() or (hit.normal as Vector3).y < 0.85:
				continue
			var p: Vector3 = hit.position
			if p.y < float(c[5]) or p.y > float(c[6]):
				continue   # roofs, walkways, cover tops, pits
			var near := false
			for a in avoid:
				if Vector2(a.x - p.x, a.z - p.z).length() < 1.3 and absf(a.y - p.y) < 2.5:
					near = true
					break
			if near:
				continue
			var s := base_scale * rng.randf_range(0.65, 1.35)
			var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.8, 1.2), s))
			xfs.append(Transform3D(basis, p + Vector3(0, lift * (s / base_scale) - 0.02, 0)))
		x += step
	# Speed: one MultiMesh per 12 m patch instead of one for the whole map. Patches out of
	# view aren't drawn, and far patches use the model's lighter detail levels (a single
	# MultiMesh picks one detail level for all of it, from its nearest point: full detail
	# everywhere). Same clumps in the same places.
	var mat_override: Material = null
	if c[0] != "@blades" and Color(c[7]) != Color(1, 1, 1):
		var mat := mesh.surface_get_material(0)
		if mat is BaseMaterial3D:
			var m2 := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
			m2.albedo_color = m2.albedo_color * Color(c[7])
			mat_override = m2
	var cells := {}
	for xf in xfs:
		var key := Vector2i(floori(xf.origin.x / CELL), floori(xf.origin.z / CELL))
		if not cells.has(key):
			cells[key] = []
		cells[key].append(xf)
	var holder := Node3D.new()
	holder.name = "GroundCoverPatches"
	for key in cells:
		var list: Array = cells[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "GroundCover_%d_%d" % [key.x, key.y]
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.material_override = mat_override
		# The 70 m cut-off this always had, now per patch (on one map-wide MultiMesh it
		# never kicked in), fading out over 10 m instead of popping.
		mmi.visibility_range_end = 70.0
		mmi.visibility_range_end_margin = 10.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		holder.add_child(mmi)
	get_parent().add_child(holder)
	count = xfs.size()
	if OS.get_cmdline_user_args().has("--trim"):
		print("COVER %s clumps=%d" % [map_id, count])


## A tuft of thin grass blades (one mesh, vertex colours from root to tip, both sides drawn).
func _blades(h: float, tip: Color, root: Color) -> Mesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 34:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.0, 0.22)
		var base := Vector3(cos(a) * r, 0, sin(a) * r)
		var lean := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.08, 0.3) * h
		var bh := h * rng.randf_range(0.5, 1.1)
		var w := rng.randf_range(0.018, 0.035)
		var side := Vector3(-sin(a + 1.2), 0, cos(a + 1.2)) * w
		var mid := base + lean * 0.35 + Vector3(0, bh * 0.55, 0)
		var top := base + lean + Vector3(0, bh, 0)
		var shade := rng.randf_range(0.85, 1.1)
		var rc := root * shade
		var tc := tip * shade
		var mc := rc.lerp(tc, 0.55)
		for tri in [[base - side, rc, base + side, rc, mid + side * 0.7, mc], [base - side, rc, mid + side * 0.7, mc, mid - side * 0.7, mc],
				[mid - side * 0.7, mc, mid + side * 0.7, mc, top, tc]]:
			for k in 3:
				st.set_color(tri[k * 2 + 1])
				st.set_normal(Vector3.UP)
				st.add_vertex(tri[k * 2])
	var m := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.9
	m.surface_set_material(0, mat)
	return m
