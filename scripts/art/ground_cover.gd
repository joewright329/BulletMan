extends Node
## Ground cover (next-round upgrade 3, Joe approved 2026-12-19; rebuilt 2026-12-22): grass,
## scrub, weeds, pebbles, twigs and dead leaves over the open outdoor ground, so it stops
## reading as one flat sheet. It gathers along walls, rocks and hollows and thins out on the
## worn paths between pickups. Two layers:
##   blades  tufts of fine curved blades in several shapes and shades, plus litter, made in
##           code and baked into one mesh per 12 m patch (one draw call, lighter far away)
##   clump   one Meshy plant or rock per map, drawn as MultiMesh patches
## and one soft dark blob under each plant (one draw call for the map).
## Looks only: no collision, so you walk and shoot through it. Kept off spawns, pickups,
## flags, roofs and indoors. The count follows the graphics setting.

const Props := preload("res://scripts/art/props.gd")
const Gfx := preload("res://scripts/gfx.gd")
const PLANT := preload("res://shaders/foliage_wind.gdshader")

## half: area half-size, y: ground height range, wind: metres the tips sway.
## blades: count (High), height m, tip and root colours, litter: how many of the count are
## litter instead of grass, stones / dead: litter colours.
## clump: kit, prop, height m, sink (share of the height pushed into the ground, for models with a disc of soil), count (High), tint, plant (false = rocks: no sway or leaf light).
## lush: growth everywhere, on top of the patches (0 = bare ground between them).
## flat: least upward slope it grows on (keeps it off ramps).
## skip: ground with something drawn on it (paths, water), wet: plants crowd round these.
const COVER := {
	"desert": {"half": 46.0, "y": [-0.5, 0.46], "wind": 0.09, "flat": 0.93,
		"blades": {"count": 4400, "h": 0.47, "tip": Color(0.76, 0.63, 0.38), "root": Color(0.42, 0.28, 0.15), "litter": 0.3,
			"stones": [Color(0.55, 0.34, 0.2), Color(0.42, 0.25, 0.15), Color(0.68, 0.5, 0.34)], "dead": [Color(0.45, 0.32, 0.18), Color(0.62, 0.48, 0.28)]}},
	"rainforest": {"half": 42.0, "y": [-0.5, 0.6], "wind": 0.06, "lush": 0.7, "wet": [Rect2(28, -39, 6, 78)], "skip": [Rect2(28.2, -39, 5.6, 78)],
		"blades": {"count": 3000, "h": 0.42, "tip": Color(0.36, 0.5, 0.17), "root": Color(0.1, 0.17, 0.06), "litter": 0.25,
			"stones": [Color(0.24, 0.25, 0.2), Color(0.33, 0.33, 0.28)], "dead": [Color(0.42, 0.26, 0.12), Color(0.55, 0.38, 0.17), Color(0.28, 0.18, 0.1)]},
		"clump": {"kit": "rainforest", "prop": "gc_jungle", "h": 0.58, "count": 2900, "tint": Color(0.9, 0.95, 0.9), "plant": true}},
	"beach": {"half": 46.0, "y": [-0.1, 1.2], "wind": 0.12,
		"blades": {"count": 3400, "h": 0.58, "tip": Color(0.62, 0.64, 0.36), "root": Color(0.3, 0.33, 0.16), "litter": 0.3,
			"stones": [Color(0.86, 0.8, 0.7), Color(0.7, 0.6, 0.5), Color(0.92, 0.88, 0.82)], "dead": [Color(0.6, 0.48, 0.32), Color(0.48, 0.38, 0.25)]}},
	"antarctica": {"half": 42.0, "y": [-0.5, 0.6], "wind": 0.0,
		"clump": {"kit": "antarctica", "prop": "gc_polar", "h": 0.32, "count": 330, "tint": Color(1.25, 1.25, 1.3), "plant": false}},
	"haunted_house": {"half": 34.0, "y": [-0.5, 0.6], "wind": 0.08, "lush": 0.3, "skip": [Rect2(-1.4, 7.5, 2.8, 19)],
		"blades": {"count": 3200, "h": 0.5, "tip": Color(0.46, 0.45, 0.28), "root": Color(0.15, 0.14, 0.08), "litter": 0.25,
			"stones": [Color(0.26, 0.26, 0.27), Color(0.35, 0.34, 0.33)], "dead": [Color(0.42, 0.22, 0.09), Color(0.52, 0.34, 0.12), Color(0.25, 0.16, 0.09)]},
		"clump": {"kit": "haunted_house", "prop": "gc_manor", "h": 0.78, "sink": 0.1, "count": 900, "tint": Color(0.8, 0.78, 0.72), "plant": true}},
}
const CELL := 12.0    # metres: one mesh per patch this size
const STRIPS := 46    # blades (or bits of litter) in every tuft: all the same, so patches share one index list
const FAR_STRIPS := 12 # how many are left far away, one triangle each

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
	var t0 := Time.get_ticks_msec()
	var c: Dictionary = COVER[map_id]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(map_id) + 17
	_survey(c)
	var holder := Node3D.new()
	holder.name = "GroundCoverPatches"
	var blobs: Array[Transform3D] = []
	if c.has("clump"):
		_clumps(c, rng, holder, blobs)
	if c.has("blades"):
		_grass(c, rng, holder, blobs)
	if not blobs.is_empty():
		holder.add_child(_blob_mesh(blobs))
	get_parent().add_child(holder)
	if OS.get_cmdline_user_args().has("--trim"):
		print("COVER %s clumps=%d in %d ms" % [map_id, count, Time.get_ticks_msec() - t0])


# ---------------------------------------------------------------- where things grow

var _grid := {}                   # Vector2i (metres) -> how thickly it grows there, 0 to about 2.5
var _avoid: Array[Vector3] = []


## One ray down per metre of ground: which spots are open ground, and how sheltered each is.
func _survey(c: Dictionary) -> void:
	for g in ["spawn_points", "pickups", "powerups", "ctf"]:
		for n in get_tree().get_nodes_in_group(g):
			if n is Node3D:
				_avoid.append((n as Node3D).global_position)
	var noise := FastNoiseLite.new()
	noise.seed = hash(map_id)
	noise.frequency = 0.055
	var fine := FastNoiseLite.new()
	fine.seed = hash(map_id) + 3
	fine.frequency = 0.21
	var lush := float(c.get("lush", 0.0))
	var half := int(c["half"])
	var tops := {}
	for x in range(-half - 2, half + 3):
		for z in range(-half - 2, half + 3):
			var hit := _down(x, z)
			tops[Vector2i(x, z)] = (hit.position as Vector3).y if not hit.is_empty() else -99.0
	var paths := _paths()
	for x in range(-half, half + 1):
		for z in range(-half, half + 1):
			var y: float = tops[Vector2i(x, z)]
			if y < float(c["y"][0]) or y > float(c["y"][1]):
				continue   # roofs, walkways, cover tops, pits
			var p := Vector2(x, z)
			var w := smoothstep(-0.2, 0.35, noise.get_noise_2d(x, z)) * 0.9
			w *= pow(smoothstep(-0.25, 0.35, fine.get_noise_2d(x, z)), 1.5) * 2.2
			w += lush
			# things gather at the foot of walls and rocks, and in hollows
			var wall := 0.0
			var around := 0.0
			var ledge := false
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2)]:
				var up: float = tops[Vector2i(x, z) + d] - y
				if up < -0.4:   # the top of a crate, sandbags, a deck
					ledge = true
				if up > 0.5 and up < 40.0:
					wall = maxf(wall, 1.0 if absi(d.x + d.y) == 1 else 0.45)
				around += clampf(up, -0.3, 0.3)
			if ledge:
				continue
			w += wall * smoothstep(-0.35, 0.2, fine.get_noise_2d(x + 50, z)) * 1.3 + maxf(around, 0.0) * 0.5
			for r: Rect2 in c.get("wet", []):
				if r.grow(1.6).has_point(p):
					w += 1.0
			for s: Array in paths:
				var q := Geometry2D.get_closest_point_to_segment(p, s[0], s[1])
				w *= lerpf(0.06 + lush * 0.35, 1.0, smoothstep(0.6, 1.8, q.distance_to(p)))
			if w > 0.05:
				_grid[Vector2i(x, z)] = w


func _down(x: float, z: float) -> Dictionary:
	var space := (get_parent() as Node3D).get_world_3d().direct_space_state
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 30, z), Vector3(x, -6, z), 1))


## The worn ways: from each pickup and flag to its two nearest neighbours.
func _paths() -> Array:
	var spots: Array[Vector2] = []
	for a in _avoid:
		var p := Vector2(a.x, a.z)
		if spots.all(func(q: Vector2) -> bool: return q.distance_to(p) > 4.0):
			spots.append(p)
	var out := []
	for p in spots:
		var others := spots.filter(func(q: Vector2) -> bool: return q != p and q.distance_to(p) < 26.0)
		others.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_squared_to(p) < b.distance_squared_to(p))
		for q: Vector2 in others.slice(0, 2):
			if not out.any(func(s: Array) -> bool: return s[0] == q and s[1] == p):
				out.append([p, q])
	return out


## Up to n spots on the ground, thick where _grid says so: transforms stood on the slope.
func _spots(c: Dictionary, rng: RandomNumberGenerator, n: int, keep_off := 1.3) -> Array[Transform3D]:
	var keys := _grid.keys()
	var total := 0.0
	for k in keys:
		total += _grid[k]
	var out: Array[Transform3D] = []
	if total <= 0.0:
		return out
	var each := minf(n / total, 2.6)   # small grounds don't get buried
	for k: Vector2i in keys:
		var here := float(_grid[k]) * each
		for i in floori(here + rng.randf()):
			var px := k.x + rng.randf_range(-0.6, 0.6)
			var pz := k.y + rng.randf_range(-0.6, 0.6)
			if (c.get("skip", []) as Array).any(func(r: Rect2) -> bool: return r.has_point(Vector2(px, pz))):
				continue
			var hit := _down(px, pz)
			if hit.is_empty() or (hit.normal as Vector3).y < float(c.get("flat", 0.975)):
				continue
			var p: Vector3 = hit.position
			if p.y < float(c["y"][0]) or p.y > float(c["y"][1]):
				continue
			if _avoid.any(func(a: Vector3) -> bool: return Vector2(a.x - p.x, a.z - p.z).length() < keep_off and absf(a.y - p.y) < 2.5):
				continue
			var up: Vector3 = hit.normal
			var tilt := Basis(Quaternion(Vector3.UP, up)) if up.y < 0.9999 else Basis.IDENTITY
			out.append(Transform3D(tilt * Basis(Vector3.UP, rng.randf() * TAU), p))
	return out


func _cells(xfs: Array) -> Dictionary:
	var cells := {}
	for i in xfs.size():
		var o: Vector3 = (xfs[i] as Transform3D).origin
		var key := Vector2i(floori(o.x / CELL), floori(o.z / CELL))
		if not cells.has(key):
			cells[key] = []
		cells[key].append(i)
	return cells


func _finish(g: GeometryInstance3D, layer: String, key: Vector2i) -> void:
	g.name = "%s_%d_%d" % [layer, key.x, key.y]
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	g.visibility_range_end = 70.0
	g.visibility_range_end_margin = 10.0
	g.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


# ---------------------------------------------------------------- Meshy clumps

func _clumps(c: Dictionary, rng: RandomNumberGenerator, holder: Node3D, blobs: Array[Transform3D]) -> void:
	var cl: Dictionary = c["clump"]
	var ps := Props.scene(cl["kit"], cl["prop"])
	if ps == null:
		return
	var inst := ps.instantiate()
	var found := inst.find_children("*", "MeshInstance3D", true, false)
	var mesh: Mesh = (found[0] as MeshInstance3D).mesh if not found.is_empty() else null
	inst.free()
	if mesh == null:
		return
	var b := Props.bounds(cl["kit"], cl["prop"])
	var base := float(cl["h"]) / maxf(b.size.y, 0.01)
	var wide := maxf(b.size.x, b.size.z)
	var mat: Material = mesh.surface_get_material(0)
	if mat is BaseMaterial3D:
		if cl["plant"]:
			mat = plant_material(mat, mesh.get_aabb(), {"tint": cl["tint"], "sway": float(c["wind"])})
		else:
			var m2 := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
			m2.albedo_color = m2.albedo_color * Color(cl["tint"])
			mat = m2
	var xfs := _spots(c, rng, Gfx.count(int(cl["count"])))
	for i in xfs.size():
		var s := base * lerpf(0.6, 1.4, rng.randf())   # many small, a few big
		var xf := xfs[i]
		blobs.append(Transform3D(xf.basis.scaled_local(Vector3.ONE * wide * s * 1.05), xf.origin))
		xfs[i] = Transform3D(xf.basis.scaled_local(Vector3(s, s * rng.randf_range(0.8, 1.2), s)), xf.origin + Vector3(0, -b.position.y * s - 0.02 - b.size.y * s * float(cl.get("sink", 0.0)), 0))
	count += xfs.size()
	var cells := _cells(xfs)
	for key: Vector2i in cells:
		var list: Array = cells[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, xfs[list[i]])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		_finish(mmi, "GroundCover", key)
		holder.add_child(mmi)


## The plant shader wearing a plain material's texture, tint and bumps. opts: tint, sway,
## tree (true: only the green parts are leaf), and any other shader setting by name.
static func plant_material(src: BaseMaterial3D, box: AABB, opts := {}) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = PLANT
	sm.set_shader_parameter("tint", src.albedo_color * Color(opts.get("tint", Color.WHITE)))
	if src.albedo_texture:
		sm.set_shader_parameter("albedo_tex", src.albedo_texture)
		sm.set_shader_parameter("use_tex", true)
	if src.normal_enabled and src.normal_texture:
		sm.set_shader_parameter("normal_tex", src.normal_texture)
		sm.set_shader_parameter("use_normal", true)
	sm.set_shader_parameter("use_vcol", src.vertex_color_use_as_albedo)
	sm.set_shader_parameter("vcol_srgb", src.vertex_color_is_srgb)
	sm.set_shader_parameter("roughness", minf(src.roughness, 0.62))
	if src.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
		sm.set_shader_parameter("alpha_cut", src.alpha_scissor_threshold)
	sm.set_shader_parameter("y_min", box.position.y)
	sm.set_shader_parameter("y_size", box.size.y)
	for k: String in opts:
		if k != "tint":
			sm.set_shader_parameter(k, opts[k])
	return sm


# ---------------------------------------------------------------- blades and litter

## Every tuft and handful of litter is STRIPS strips of 7 points (5 triangles), so a patch is
## just its tufts' points one after the other.
func _grass(c: Dictionary, rng: RandomNumberGenerator, holder: Node3D, blobs: Array[Transform3D]) -> void:
	var bl: Dictionary = c["blades"]
	var tufts := []    # each: {v, n, c, uv, uv2, w}
	for shape in 5:
		for shade in 3:
			tufts.append(_tuft(rng, shape, bl))
	var litter := []
	for i in 5:
		litter.append(_litter(rng, bl))
	var n := Gfx.count(int(bl["count"]))
	var xfs := _spots(c, rng, int(n * (1.0 - float(bl["litter"]))))
	var what := []
	for i in xfs.size():
		var t: Dictionary = tufts[mini(int(pow(rng.randf(), 1.15) * tufts.size()), tufts.size() - 1)]
		what.append(t)
		var s := lerpf(0.7, 1.4, pow(rng.randf(), 1.4))
		var xf := xfs[i]
		blobs.append(Transform3D(xf.basis.scaled_local(Vector3.ONE * float(t["w"]) * s), xf.origin))
		xfs[i] = Transform3D(xf.basis.scaled_local(Vector3.ONE * s), xf.origin - Vector3(0, 0.01, 0))
	for xf in _spots(c, rng, int(n * float(bl["litter"])), 0.9):
		what.append(litter[rng.randi() % litter.size()])
		xfs.append(Transform3D(xf.basis.scaled_local(Vector3.ONE * rng.randf_range(0.7, 1.4)), xf.origin))
	count += xfs.size()
	var mat := ShaderMaterial.new()
	mat.shader = PLANT
	for kv: Array in [["baked", true], ["use_vcol", true], ["vcol_srgb", false], ["sway", c["wind"]], ["roughness", 0.8],
			["foot_dark", 0.3], ["through", 0.25], ["specular", 0.15]]:
		mat.set_shader_parameter(kv[0], kv[1])
	# the shared index lists: full, and far (the first few strips of each tuft as one sliver)
	var cells := _cells(xfs)
	var most := 0
	for key in cells:
		most = maxi(most, (cells[key] as Array).size())
	var full := PackedInt32Array()
	var far := PackedInt32Array()
	for i in most * STRIPS:
		var o := i * 7
		full.append_array(PackedInt32Array([o, o + 1, o + 2, o + 1, o + 3, o + 2, o + 2, o + 3, o + 4, o + 3, o + 5, o + 4, o + 4, o + 5, o + 6]))
		if i % STRIPS < FAR_STRIPS:
			far.append_array(PackedInt32Array([o, o + 1, o + 6]))
	for key: Vector2i in cells:
		var v := PackedVector3Array()
		var nn := PackedVector3Array()
		var col := PackedColorArray()
		var uv := PackedVector2Array()
		var uv2 := PackedVector2Array()
		for i: int in cells[key]:
			var t: Dictionary = what[i]
			var xf: Transform3D = xfs[i]
			v.append_array(xf * (t["v"] as PackedVector3Array))
			nn.append_array(Transform3D(xf.basis.orthonormalized(), Vector3.ZERO) * (t["n"] as PackedVector3Array))
			uv2.append_array(Transform2D(Vector2(xf.basis.x.x, xf.basis.x.z), Vector2(xf.basis.z.x, xf.basis.z.z), Vector2.ZERO) * (t["uv2"] as PackedVector2Array))
			col.append_array(t["c"])
			uv.append_array(t["uv"])
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = nn
		arr[Mesh.ARRAY_COLOR] = col
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_TEX_UV2] = uv2
		var many: int = (cells[key] as Array).size()
		arr[Mesh.ARRAY_INDEX] = full.slice(0, many * STRIPS * 15)
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {0.05: far.slice(0, many * FAR_STRIPS * 3)})
		var mi := MeshInstance3D.new()
		mi.mesh = am
		mi.material_override = mat
		_finish(mi, "GroundBlades", key)
		holder.add_child(mi)


func _new_tuft() -> Dictionary:
	return {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "uv": PackedVector2Array(), "uv2": PackedVector2Array(), "w": 0.0}


func _tuft(rng: RandomNumberGenerator, shape: int, bl: Dictionary) -> Dictionary:
	# spread of the roots, height, how far tips lean out, droop, half width
	var s: Array = [
		[0.07, 1.0, 0.6, 0.45, 0.01],    # fountain: long blades arching over
		[0.12, 0.5, 0.75, 0.2, 0.011],    # low spiky cushion
		[0.2, 0.55, 0.5, 0.3, 0.01],    # loose sprouts over half a metre
		[0.1, 0.85, 0.3, 0.12, 0.009],    # upright, stiff
		[0.14, 0.62, 1.15, 0.75, 0.012],  # old and flattened
	][shape]
	var h: float = bl["h"]
	var shade := rng.randf_range(0.82, 1.14)
	var warm := rng.randf_range(-0.06, 0.06)
	var t := _new_tuft()
	var wind := rng.randf() * TAU   # each tuft leans a little one way
	for i in STRIPS:
		var a := rng.randf() * TAU
		var r := pow(rng.randf(), 0.8) * float(s[0])
		var base := Vector3(cos(a) * r, 0, sin(a) * r)
		var out := (Vector3(cos(a), 0, sin(a)) + Vector3(cos(wind), 0, sin(wind)) * 0.35 + Vector3(rng.randf_range(-0.5, 0.5), 0, rng.randf_range(-0.5, 0.5))).normalized()
		# the first strips are the ones left far away: keep those tall
		var bh := h * float(s[1]) * (rng.randf_range(0.85, 1.1) if i < FAR_STRIPS else rng.randf_range(0.35, 1.0))
		var lean := bh * float(s[2]) * rng.randf_range(0.5, 1.2)
		var side := Vector3(-out.z, 0, out.x).rotated(Vector3.UP, rng.randf_range(-0.9, 0.9)) * float(s[4]) * rng.randf_range(0.7, 1.25)
		var bs := shade * rng.randf_range(0.78, 1.16)
		var tip := Color(bl["tip"]) * bs
		tip.r *= 1.0 + warm
		tip.b *= 1.0 - warm
		if rng.randf() < 0.2:
			tip = tip.lerp(Color(0.62, 0.5, 0.3) * bs, 0.6)   # dead blades mixed in
		var root := Color(bl["root"]) * bs
		for lv in [[0.0, 1.0], [0.38, 0.9], [0.74, 0.6], [1.0, 0.0]]:
			var k: float = lv[0]
			var at := base + out * lean * pow(k, 1.7) + Vector3.UP * bh * (k - float(s[3]) * 0.45 * k * k * k)
			var col := root.lerp(tip, k).srgb_to_linear()
			col.a = minf(bh / h, 1.0)   # short blades sway less
			var nrm := (Vector3.UP + out * 0.35 * k).normalized()
			for sd in ([-1.0, 1.0] if k < 1.0 else [0.0]):
				t["v"].append(at + side * sd * float(lv[1]))
				t["n"].append(nrm)
				t["c"].append(col)
				t["uv"].append(Vector2(lv[1], k))
				t["uv2"].append(Vector2(side.x, side.z) * sd)
	t["w"] = (float(s[0]) + h * float(s[1]) * float(s[2]) * 0.55) * 2.0 + 0.1
	return t


## A handful of twigs, dead leaves and pebbles over about a metre.
func _litter(rng: RandomNumberGenerator, bl: Dictionary) -> Dictionary:
	var t := _new_tuft()
	var i := 0
	while i < STRIPS:
		var a := rng.randf() * TAU
		var at := Vector3(cos(a), 0, sin(a)) * sqrt(rng.randf()) * 0.75
		if i < 16:   # flat strips: twigs (long, thin) and dead leaves (short, wide in the middle)
			var leaf := i % 4 != 0
			var dir := Vector3(1, 0, 0).rotated(Vector3.UP, rng.randf() * TAU)
			var length := rng.randf_range(0.06, 0.12) if leaf else rng.randf_range(0.18, 0.4)
			var side := Vector3(-dir.z, 0, dir.x) * (length * 0.24 if leaf else 0.006)
			var dead: Array = bl["dead"]
			var col := (Color(dead[rng.randi() % dead.size()]) * rng.randf_range(0.75, 1.15)).srgb_to_linear()
			col.a = 0.0   # lies still
			var curl := rng.randf_range(0.01, 0.025) if leaf else rng.randf_range(0.0, 0.03)
			for lv in ([[0.0, 0.25], [0.35, 1.0], [0.7, 0.8], [1.0, 0.0]] if leaf else [[0.0, 1.0], [0.4, 1.0], [0.75, 0.7], [1.0, 0.0]]):
				var k: float = lv[0]
				for sd in ([-1.0, 1.0] if k < 1.0 else [0.0]):
					t["v"].append(at + dir * length * k + side * sd * float(lv[1]) + Vector3.UP * (0.014 + curl * (sin(k * PI) if not leaf else absf(sd) + k * k)))
					t["n"].append(Vector3.UP)
					t["c"].append(col)
					t["uv"].append(Vector2(0, 1))
					t["uv2"].append(Vector2.ZERO)
			i += 1
			continue
		# a pebble: two strips, each half of a low six-sided dome
		var r := lerpf(0.016, 0.075, pow(rng.randf(), 2.2))
		var stones: Array = bl["stones"]
		var pc := (Color(stones[rng.randi() % stones.size()]) * rng.randf_range(0.8, 1.15)).srgb_to_linear()
		pc.a = 0.0
		var edge := pc * 0.6
		edge.a = 0.0
		var spin := rng.randf() * TAU
		var ring := PackedVector3Array()
		for k in 6:
			ring.append(at + Vector3(cos(spin + k * TAU / 6.0) * r, -0.004, sin(spin + k * TAU / 6.0) * r * 0.75) + Vector3(rng.randf_range(-0.2, 0.2), 0, rng.randf_range(-0.2, 0.2)) * r)
		var top := at + Vector3(0, r * rng.randf_range(0.6, 0.85), 0)
		for half in [0, 3]:
			var g: Array = [ring[half], ring[half + 1], top, ring[half + 2], top, ring[(half + 3) % 6], top]
			for q: Vector3 in g:
				var is_top := q == top
				t["v"].append(q)
				t["n"].append(Vector3.UP if is_top else ((q - at) * Vector3(1, 0, 1) / r + Vector3.UP * 0.5).normalized())
				t["c"].append(pc if is_top else edge)
				t["uv"].append(Vector2(0, 1))
				t["uv2"].append(Vector2.ZERO)
		i += 2
	return t


# ---------------------------------------------------------------- contact shade

## A soft dark patch on the ground under every plant, all in one draw call, gone by 32 m.
func _blob_mesh(xfs: Array[Transform3D]) -> MultiMeshInstance3D:
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0.62))
	g.set_color(1, Color(0, 0, 0, 0))
	g.add_point(0.4, Color(0, 0, 0, 0.36))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 64
	gt.height = 64
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = gt
	m.disable_fog = true
	m.disable_receive_shadows = true
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = 32.0
	m.distance_fade_max_distance = 16.0
	var q := PlaneMesh.new()
	q.size = Vector2.ONE
	q.material = m
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = q
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i].translated(xfs[i].basis.y.normalized() * 0.013))
	var out := MultiMeshInstance3D.new()
	out.name = "GroundShade"
	out.multimesh = mm
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	return out
