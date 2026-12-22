extends Node
## Small visual fixes that belong to this map only (rainforest).
## Looks only: adds no collision, so it is skipped on servers. --no-detail turns it off for "before" shots.
##   ground   the forest floor's own shader (soil, moss, wet bank, sunlight through leaves)
##   trees    real bark and leaves on the giant trees, roots and vines
##   pyramid  mossy stone in place of the model's flat grey
##   moss     thick moss hanging over the top edges of every ruin, found by rays
##   roots    tree roots pouring over the temple and walls
##   rubble   broken stone at the feet of walls, pebbles on the river banks
##   hedge    dense undergrowth behind the edge rocks, where the view ran out into grey
##   shafts   beams of sun, torches in place of the two glowing cubes
## Everything made here is one mesh per kind.

const TEX := "res://assets/textures/rainforest/"
const TREES := ["tree1", "tree2", "roots", "vines", "palm"]

var map: Node3D
var _space: PhysicsDirectSpaceState3D
var _rng := RandomNumberGenerator.new()
var _noise := FastNoiseLite.new()
var _keep_off: Array[Vector3] = []
var _shaft_mat: ShaderMaterial
var _sun: DirectionalLight3D
var _shaft_last := -1.0


static func attach(m: Node3D) -> void:
	if DisplayServer.get_name() == "headless" or OS.get_cmdline_user_args().has("--no-detail"):
		if not OS.get_cmdline_user_args().has("--detail"):
			return
	var n: Node = load("res://scripts/art/detail/rainforest.gd").new()
	n.name = "MapDetail"
	m.add_child(n)


func _ready() -> void:
	set_process(false)
	map = get_parent() as Node3D
	_rng.seed = 2214
	_noise.seed = 31
	_noise.frequency = 1.0
	await get_tree().process_frame
	_ground()
	_pyramid()
	_torches()
	for i in 8:   # collision, cover rocks and trims are in place
		await get_tree().physics_frame
	_space = map.get_world_3d().direct_space_state
	for g in ["spawn_points", "pickups", "powerups", "ctf"]:
		for n in get_tree().get_nodes_in_group(g):
			if n is Node3D:
				_keep_off.append((n as Node3D).global_position)
	for j: Array in map.JUMP_PADS:
		_keep_off.append(j[0])
	_boulders()
	_ruins()
	_pebbles()
	_hedge()
	_shafts()
	var life := map.get_node_or_null("MapLife")   # it gives the plants their first material: go after it
	for i in 40:
		if life == null or life.get("ready_done"):
			break
		await get_tree().physics_frame
	_trees()


func _tex(n: String) -> Texture2D:
	return load(TEX + n)


func _rock_mat(tex: String, metres: float, opts := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/jungle_rock.gdshader")
	m.set_shader_parameter("albedo_tex", _tex(tex + ".jpg"))
	m.set_shader_parameter("normal_tex", _tex(tex + "_n.png"))
	m.set_shader_parameter("moss_tex", _tex("moss_carpet.jpg"))
	m.set_shader_parameter("moss_n", _tex("moss_carpet_n.png"))
	m.set_shader_parameter("metres", metres)
	for k in opts:
		m.set_shader_parameter(k, opts[k])
	return m


func _show(mesh: Mesh, mat: Material, label: String, shadow := false, far := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = label
	mi.mesh = mesh
	mi.material_override = mat
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	if far > 0.0:
		mi.visibility_range_end = far
		mi.visibility_range_end_margin = 8.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	add_child(mi)
	return mi


# ---------------------------------------------------------------- new materials on old things

func _ground() -> void:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/jungle_ground.gdshader")
	m.set_shader_parameter("albedo_tex", _tex("mud.jpg"))
	m.set_shader_parameter("soil_tex", _tex("soil.jpg"))
	m.set_shader_parameter("soil_n", _tex("soil_n.png"))
	m.set_shader_parameter("moss_tex", _tex("moss_carpet.jpg"))
	m.set_shader_parameter("moss_n", _tex("moss_carpet_n.png"))
	for n in map.get_children():
		if n is CSGBox3D and (n as CSGBox3D).material == map.mud and (n as CSGBox3D).size.x > 80.0:
			(n as CSGBox3D).material_override = m


func _props(names: Array) -> Array:
	var out := []
	for h in map.find_children("*", "Node3D", true, false):
		if str(h.get_meta("prop", "")) in names:
			for mi in h.find_children("*", "MeshInstance3D", true, false):
				out.append([str(h.get_meta("prop")), mi])
	return out


func _pyramid() -> void:
	for p: Array in _props(["lm_jungle_pyramid"]):
		var mi: MeshInstance3D = p[1]
		var src := mi.get_active_material(0) as BaseMaterial3D
		if src == null:
			continue
		mi.set_surface_override_material(0, _rock_mat("stone", 4.5, {"has_own": true, "own_tex": src.albedo_texture, "own_n": src.normal_texture,
			"moss_up": 0.62, "moss_low": 0.3, "moss_metres": 3.0, "tint": Color(0.92, 0.84, 0.72)}))


## The boulders were smooth grey-brown lumps close up: the same rocks in mossy stone.
func _boulders() -> void:
	var made := {}
	for p: Array in _props(["rocks"]):
		var mi: MeshInstance3D = p[1]
		var src := mi.mesh.surface_get_material(0) as BaseMaterial3D
		if src == null:
			continue
		if not made.has(src):
			made[src] = _rock_mat("stone", 1.9, {"has_own": true, "own_tex": src.albedo_texture, "own_n": src.normal_texture,
				"moss_up": 0.85, "moss_low": 0.3, "tint": Color(0.95, 0.88, 0.76)})
		mi.set_surface_override_material(0, made[src])


func _trees() -> void:
	var made := {}
	for p: Array in _props(TREES):
		var kind: String = p[0]
		var mi: MeshInstance3D = p[1]
		if not made.has(kind):
			var src := mi.mesh.surface_get_material(0) as BaseMaterial3D
			if src == null or src.albedo_texture == null:
				continue
			made[kind] = _tree_mat(src.albedo_texture, mi.mesh.get_aabb(), {
				"tree1": {}, "tree2": {"bark_metres": 1.9},
				"roots": {"bark_metres": 1.3, "moss_height": 2.4},
				"vines": {"bark_metres": 0.7, "moss_height": 0.1, "leaf_metres": 1.0, "under_dark": 0.6, "through": 0.5},
				"palm": {"bark_metres": 0.9, "moss_height": 2.5, "leaf_mix": 0.0, "sway": 0.12, "under_dark": 0.4, "tint": Color(0.86, 0.9, 0.8)},
			}[kind])
		mi.set_surface_override_material(0, made[kind])


func _tree_mat(own: Texture2D, box: AABB, opts: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/jungle_tree.gdshader")
	m.set_shader_parameter("albedo_tex", own)
	for t: Array in [["bark_tex", "bark.jpg"], ["bark_n", "bark_n.png"], ["leaf_tex", "canopy.jpg"], ["leaf_n", "canopy_n.png"], ["moss_tex", "moss_carpet.jpg"]]:
		m.set_shader_parameter(t[0], _tex(t[1]))
	m.set_shader_parameter("y_min", box.position.y)
	m.set_shader_parameter("y_size", box.size.y)
	for k in opts:
		m.set_shader_parameter(k, opts[k])
	return m


# ---------------------------------------------------------------- the ruins: moss, roots, rubble

func _ray(a: Vector3, b: Vector3) -> Dictionary:
	return _space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1))


func _n(x: float, y: float) -> float:
	return clampf(_noise.get_noise_2d(x, y) * 0.75 + 0.5, 0.0, 1.0)


func _ruins() -> void:
	var moss := _Grid.new()
	var rubble := SurfaceTool.new()
	rubble.begin(Mesh.PRIMITIVE_TRIANGLES)
	for n in map.find_children("*", "CSGBox3D", true, false):
		var b := n as CSGBox3D
		if not b.use_collision or not b.is_visible_in_tree() or (b.material != map.stone and b.material != map.moss):
			continue
		if b.global_basis.y.y < 0.99 or b.size.y < 0.25 or b.size.y > 7.0:
			continue
		var top := b.global_position + Vector3(0, b.size.y / 2.0, 0)
		if top.y < 0.5 or absf(top.x) > 38.4 or absf(top.z) > 38.4:
			continue   # the edge rocks look after themselves
		for s in 4:
			var out := [b.global_basis.x, b.global_basis.z, -b.global_basis.x, -b.global_basis.z][s] as Vector3
			var along := out.cross(Vector3.UP)
			var half := (b.size.x if s % 2 == 0 else b.size.z) / 2.0
			var wide := (b.size.z if s % 2 == 0 else b.size.x)
			_moss_edge(moss, top + out * half, out, along, wide, b.size.y)
			if top.y - b.size.y < 0.1 and b.size.y > 1.0:
				_rubble(rubble, Vector3(top.x, 0, top.z) + out * half, out, along, wide)
	_show(moss.commit(), _rock_mat("moss_carpet", 1.3, {"moss_up": 0.0, "bump": 1.5, "rough": 0.95}), "MossEdges")
	_show(rubble.commit(), _rock_mat("stone", 1.1, {"moss_up": 0.75, "tint": Color(1.05, 0.98, 0.88)}), "Rubble", false, 60.0)
	_roots()


## Moss growing over one top edge. Samples the edge, skips what is built against (stairs,
## bridges, taller blocks), then sweeps a drooping cross-section along each clear stretch.
func _moss_edge(g: _Grid, mid: Vector3, out: Vector3, along: Vector3, wide: float, high: float) -> void:
	var n := maxi(4, int(wide / 0.15))
	var step := wide / n
	var run := []
	for i in n + 2:
		var clear := false
		var p := mid + along * (i * step - wide / 2.0)
		if i <= n:
			var q := p + along * clampf(wide / 2.0 - i * step, -0.06, 0.06)
			var up := _ray(q - out * 0.1 + Vector3.UP * 0.7, q - out * 0.1 - Vector3.UP * 0.2)
			var off := _ray(q + out * 0.3 + Vector3.UP * 1.1, q + out * 0.3 - Vector3.UP * minf(0.6, high * 0.5))
			clear = off.is_empty() and not up.is_empty() and absf((up.position as Vector3).y - p.y) < 0.05
		if clear:
			run.append(p)
			continue
		if run.size() >= 4:
			_moss_run(g, run, out, high)
		run = []


func _moss_run(g: _Grid, run: Array, out: Vector3, high: float) -> void:
	var rows := []
	for i in run.size():
		var p: Vector3 = run[i]
		var s := p.x * 1.0 + p.z * 1.37 + p.y * 3.1
		var ends := minf(1.0, minf(i, run.size() - 1 - i) / 2.0 + 0.25)
		var amt := smoothstep(0.30, 0.62, _n(s * 0.45, p.y * 2.0)) * ends
		var tongue := pow(_n(s * 1.7, 7.0 + p.y), 3.0) * 1.5 + 0.55 * pow(_n(s * 6.5, 3.0), 2.0)
		var drop := minf(0.08 + amt * (0.10 + tongue), high * 0.72)
		var o := lerpf(-0.03, 0.13, amt) * (0.75 + 0.5 * _n(s * 5.0, 12.0))
		var rise := lerpf(-0.03, 0.12, amt) * (0.8 + 0.4 * _n(s * 3.0, 1.0))
		var into := 0.12 + 0.55 * amt * _n(s * 1.6, 20.0)
		var row := [p - out * into - Vector3(0, 0.03, 0),
			p - out * into * 0.45 + Vector3(0, rise, 0),
			p + out * o * 0.55 + Vector3(0, rise * 0.9, 0),
			p + out * o + Vector3(0, -0.05, 0),
			p + out * o * 0.95 - Vector3(0, drop * 0.55, 0),
			p + out * o * 0.55 - Vector3(0, drop * 0.88, 0),
			p - out * 0.03 - Vector3(0, drop, 0)]
		row.reverse()
		rows.append(row)
	g.sheet(rows, func(_r: int, c: int) -> Color: return Color([0.5, 0.62, 0.8, 1.0, 1.05, 1.0, 0.8][c], 1.0, 0.0))


## Broken blocks lying against the foot of a wall.
func _rubble(st: SurfaceTool, mid: Vector3, out: Vector3, along: Vector3, wide: float) -> void:
	var x := -wide / 2.0
	while x < wide / 2.0:
		x += _rng.randf_range(0.35, 1.1)
		if _n(mid.x + x * 0.5, mid.z + 50.0) < 0.42:
			continue
		for k in _rng.randi_range(1, 4):
			var d := pow(_rng.randf(), 1.8) * 0.75 + 0.05
			var p := mid + along * (x + _rng.randf_range(-0.4, 0.4)) + out * d
			if not _open_ground(p, 1.1):
				continue
			var s := lerpf(0.34, 0.10, d) * _rng.randf_range(0.6, 1.3)
			_chunk(st, p + Vector3(0, s * 0.18, 0), Vector3(s * _rng.randf_range(0.9, 1.5), s * _rng.randf_range(0.6, 0.95), s))


func _open_ground(p: Vector3, off: float) -> bool:
	for a in _keep_off:
		if Vector2(a.x - p.x, a.z - p.z).length() < off and a.y < 1.5:
			return false
	var h := _ray(p + Vector3.UP * 2.0, p - Vector3.UP * 0.5)
	return not h.is_empty() and absf((h.position as Vector3).y) < 0.06


## A rough block: a box with its corners knocked about, flat-shaded.
func _chunk(st: SurfaceTool, at: Vector3, size: Vector3) -> void:
	var basis := Basis(Vector3.UP, _rng.randf() * TAU) * Basis(Vector3(_rng.randf() - 0.5, 0, _rng.randf() - 0.5).normalized(), _rng.randf_range(0.0, 0.45))
	var c: Array[Vector3] = []
	for i in 8:
		var q := Vector3(-0.5 if i & 1 == 0 else 0.5, -0.5 if i & 2 == 0 else 0.5, -0.5 if i & 4 == 0 else 0.5)
		q *= Vector3(_rng.randf_range(0.7, 1.05), _rng.randf_range(0.7, 1.05), _rng.randf_range(0.7, 1.05))
		c.append(at + basis * (q * size))
	st.set_color(Color(_rng.randf_range(0.75, 1.1), 0.0, 0.0))
	for f: Array in [[0, 2, 3, 1], [4, 5, 7, 6], [0, 4, 6, 2], [1, 3, 7, 5], [2, 6, 7, 3]]:
		var n := (c[f[2]] - c[f[0]]).cross(c[f[1]] - c[f[0]]).normalized()
		if n.dot((c[f[0]] + c[f[2]]) * 0.5 - at) < 0.0:
			n = -n
			f = [f[0], f[3], f[2], f[1]]
		st.set_normal(n)
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(c[f[k]])


## Fans of tree roots gripping the stone: [point on a top edge, outwards, height of the top, roots].
const ROOTS := [
	[Vector3(-5.4, 3.0, 8.0), Vector3(0, 0, 1), 8], [Vector3(4.8, 3.0, 8.0), Vector3(0, 0, 1), 7],
	[Vector3(5.6, 3.0, -8.0), Vector3(0, 0, -1), 8], [Vector3(-4.4, 3.0, -8.0), Vector3(0, 0, -1), 7],
	[Vector3(-8.0, 3.0, 2.75), Vector3(-1, 0, 0), 4], [Vector3(8.0, 3.0, -2.7), Vector3(1, 0, 0), 4],
	[Vector3(5.0, 5.5, -2.0), Vector3(1, 0, 0), 6], [Vector3(-5.0, 5.5, 2.4), Vector3(-1, 0, 0), 6],
	[Vector3(-33.0, 5.2, 10.6), Vector3(1, 0, 0), 7], [Vector3(33.0, 5.2, -10.6), Vector3(-1, 0, 0), 7],
	[Vector3(-29.6, 2.4, 3.6), Vector3(1, 0, 0), 6], [Vector3(15.0, 2.2, 9.4), Vector3(0, 0, 1), 6],
	[Vector3(-13.0, 2.2, -8.4), Vector3(0, 0, -1), 6], [Vector3(-15.2, 2.2, -7.6), Vector3(0, 0, 1), 5],
]


func _roots() -> void:
	var g := _Grid.new()
	for r: Array in ROOTS:
		var top: Vector3 = r[0]
		var out: Vector3 = r[1]
		var along := out.cross(Vector3.UP)
		var h := _ray(top - out * 0.15 + Vector3.UP * 0.5, top - out * 0.15 - Vector3.UP * 0.4)
		if h.is_empty() or absf((h.position as Vector3).y - top.y) > 0.1:
			push_warning("rainforest detail: no edge for roots at %s" % top)
			continue
		var foot := _ray(top + out * 0.3, top + out * 0.3 - Vector3.UP * 8.0)
		var fall: float = top.y - ((foot.position as Vector3).y if not foot.is_empty() else 0.0)
		var count: int = int(r[2] * 1.6)
		for k in count:
			var side := (k + 0.5) / count * 2.0 - 1.0   # -1 .. 1 across the fan
			var rad := lerpf(0.10, 0.045, absf(side)) * _rng.randf_range(0.45, 1.2)
			var spread := side * _rng.randf_range(0.7, 1.25)
			var ph := _rng.randf() * 40.0
			var pts := []
			pts.append([top - out * 0.75 + along * side * 0.12 + Vector3(0, -0.06, 0), rad * 0.9])
			pts.append([top - out * 0.4 + along * side * 0.2 + Vector3(0, 0.0, 0), rad * 1.1])
			pts.append([top + out * 0.0 + along * side * 0.3 + Vector3(0, 0.03, 0), rad * 1.15])
			var m := maxi(4, int(fall / 0.3))
			for i in range(0, m + 1):
				var f := float(i) / m
				var wig := (_n(ph + f * 3.2, 2.0) - 0.5) * 0.9 * f + (_n(ph + f * 9.0, 5.0) - 0.5) * 0.14
				pts.append([top + out * (0.05 + 0.03 * f) + along * (side * 0.3 + spread * pow(f, 0.8) + wig) + Vector3(0, -0.12 - (fall - 0.16) * f, 0), rad * lerpf(1.05, 0.6, f)])
			var last: Vector3 = pts[-1][0]
			var reach := _rng.randf_range(0.35, 0.9)
			pts.append([last + out * reach * 0.45 + along * spread * 0.15 + Vector3(0, -0.02, 0), rad * 0.45])
			pts.append([last + out * reach + along * spread * 0.35 + Vector3(0, -0.10, 0), rad * 0.2])
			g.tube(pts, 6)
			if k % 2 == 0:   # a thinner one splits off part way down
				var twig := []
				var from := _rng.randi_range(4, pts.size() - 4)
				var way := signf(_rng.randf() - 0.5) * _rng.randf_range(0.10, 0.2)
				for i in range(from, pts.size() - 1):
					var u := i - from
					twig.append([pts[i][0] + along * way * pow(u, 0.8) + out * 0.005 * u, float(pts[i][1]) * 0.55 * pow(0.93, u)])
				g.tube(twig, 5)
	_show(g.commit(), _rock_mat("bark", 0.9, {"tint": Color(1.25, 1.2, 1.1), "moss_up": 0.7, "moss_low": 0.3, "moss_metres": 0.9, "bump": 1.0}), "TempleRoots")


## Stones along both banks of the river, thickest at the water's edge.
func _pebbles() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 620:
		var z := _rng.randf_range(-38.0, 38.0)
		if _n(z * 0.22, 90.0) < _rng.randf_range(0.25, 0.65):
			continue
		var side := 1.0 if _rng.randf() < 0.5 else -1.0
		var d := 2.35 + pow(_rng.randf(), 1.6) * 1.7
		var p := Vector3(31.0 + side * d, 0, z)
		if not _open_ground(p, 1.4):
			continue
		var s := lerpf(0.07, 0.34, pow(_rng.randf(), 2.4))
		_chunk(st, p + Vector3(0, s * 0.12, 0), Vector3(s * 1.25, s * 0.6, s))
	_show(st.commit(), _rock_mat("stone", 0.9, {"moss_up": 0.45, "tint": Color(0.72, 0.68, 0.62), "rough": 0.55}), "RiverStones", false, 60.0)


# ---------------------------------------------------------------- beyond the edge

## A thick band of undergrowth outside the invisible wall. Between the trunks you used to
## see bare ground running out to a grey sky.
func _hedge() -> void:
	const Props := preload("res://scripts/art/props.gd")
	var ps := Props.scene("rainforest", "bush")
	if ps == null:
		return
	var inst := ps.instantiate()
	var mesh: Mesh = (inst.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	inst.free()
	var src := mesh.surface_get_material(0) as BaseMaterial3D
	var b := mesh.get_aabb()
	var mat := _tree_mat(src.albedo_texture, b, {"leaf_mix": 0.55, "leaf_metres": 3.0, "under_dark": 0.16, "tint": Color(0.75, 0.85, 0.7), "moss_height": 9.0})
	for s in 4:
		var xfs: Array[Transform3D] = []
		for i in 40:
			var along := lerpf(-58.0, 58.0, (i + _rng.randf()) / 40.0)
			var row := i % 3
			var d := 43.5 + row * 5.0 + _rng.randf_range(0.0, 3.0)
			var p: Vector3 = [Vector3(d, 0, along), Vector3(along, 0, d), Vector3(-d, 0, along), Vector3(along, 0, -d)][s]
			var h := _rng.randf_range(3.2, 4.8) + row * 3.6
			if p.x < -37.0 and p.z > -30.0 and p.z < -7.0:
				continue   # the crashed plane and the camp
			if s == 3 and p.x > -27.0 and p.x < 15.0:
				h *= 0.45   # the clearing that shows the pyramid
			if s == 3 and absf(p.x - 31.0) < 5.0:
				continue   # the waterfall
			var k := h / b.size.y
			var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(k * 1.25, k, k * 1.25))
			xfs.append(Transform3D(basis, p + Vector3(0, -b.position.y * k - 0.5, 0)))
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = xfs.size()
		for i in xfs.size():
			mm.set_instance_transform(i, xfs[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Hedge%d" % s
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.lod_bias = 0.35   # it is all 20 m or more away: the light versions of the bush do
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		add_child(mmi)


# ---------------------------------------------------------------- light

## Beams of sun coming down through the crowns, along the real sun's direction. One draw call.
func _shafts() -> void:
	_sun = map.get("sun") as DirectionalLight3D
	if _sun == null:
		return
	var up := _sun.global_basis.z.normalized()   # back up the light
	var side := up.cross(Vector3.FORWARD).normalized()
	_shaft_mat = ShaderMaterial.new()
	_shaft_mat.shader = preload("res://shaders/light_shaft.gdshader")
	_shaft_mat.set_shader_parameter("color", Color(1.0, 0.92, 0.66))
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = q
	mm.custom_aabb = AABB(Vector3(-45, -2, -45), Vector3(90, 34, 90))
	# each beam comes out of a crown: a giant tree's, or the forest's beyond the edge
	var feet: Array[Vector3] = []
	var slide := Vector3(up.x, 0, up.z) * 21.0
	for c: Vector2 in [Vector2(22, 22), Vector2(22, -22), Vector2(-22, 22), Vector2(-22, -22)]:
		for k in 3:
			var a := TAU * (k + _rng.randf()) / 3.0
			feet.append(Vector3(c.x + cos(a) * 6.0, 0, c.y + sin(a) * 6.0) - slide)
	for p: Vector2 in [Vector2(-34, 41), Vector2(2, 42), Vector2(24, 42), Vector2(42, 8), Vector2(42, -18), Vector2(-4, -42)]:
		feet.append(Vector3(p.x, 0, p.y) - slide)
	mm.instance_count = feet.size() * 2
	for i in feet.size():
		for k in 2:   # a broad beam and a thin one beside it
			var long := _rng.randf_range(20.0, 25.0)
			var foot: Vector3 = feet[i] + Vector3(_rng.randf_range(-2.5, 2.5) * k, 0, _rng.randf_range(-2.5, 2.5) * k)
			mm.set_instance_transform(i * 2 + k, Transform3D(Basis(side, up * long, side.cross(up)), foot + up * long * 0.5))
	# the shader widens by the mesh's own x, so the beam width lives in the mesh
	q.size = Vector2(1.7, 1.0)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "SunShafts"
	mmi.multimesh = mm
	mmi.material_override = _shaft_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	set_process(true)


## The beams go when the monsoon takes the sun.
func _process(_d: float) -> void:
	var k := clampf(_sun.light_energy / float(map.SUN), 0.0, 1.0)
	if absf(k - _shaft_last) > 0.01:
		_shaft_last = k
		_shaft_mat.set_shader_parameter("strength", 0.06 * k * k)


## The two lamps by the tunnel mouths were bare glowing cubes: now torches in a wall bracket.
func _torches() -> void:
	var g := _Grid.new()
	var fire := ShaderMaterial.new()
	fire.shader = preload("res://shaders/fire.gdshader")
	fire.set_shader_parameter("wear_noise", load("res://assets/fx/wear_noise.png"))
	var q := QuadMesh.new()
	q.size = Vector2(0.42, 0.62)
	q.center_offset = Vector3(0, 0.31, 0)
	for n in map.find_children("*", "CSGBox3D", true, false):
		var b := n as CSGBox3D
		if b.use_collision or not b.size.is_equal_approx(Vector3(0.2, 0.3, 0.2)):
			continue
		b.visible = false
		var s := signf(b.global_position.x)
		var wall := Vector3(s * 7.98, 1.55, b.global_position.z)
		var tip := Vector3(s * 8.34, 2.16, b.global_position.z)
		g.tube([[wall, 0.035], [wall.lerp(tip, 0.6), 0.042], [tip - Vector3(0, 0.1, 0), 0.05], [tip - Vector3(0, 0.06, 0), 0.095], [tip + Vector3(0, 0.05, 0), 0.115], [tip + Vector3(0, 0.06, 0), 0.02]], 8)
		g.tube([[wall + Vector3(0, 0.38, -0.0), 0.02], [wall.lerp(tip, 0.65) + Vector3(0, 0.03, 0), 0.02]], 5)
		var f := MeshInstance3D.new()
		f.mesh = q
		f.material_override = fire
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f.extra_cull_margin = 0.5
		add_child(f)
		f.global_position = tip + Vector3(0, 0.0, 0)
	_show(g.commit(), _rock_mat("bark", 0.5, {"tint": Color(1.2, 1.0, 0.85), "moss_up": 0.0}), "Torches")


# ---------------------------------------------------------------- mesh building

## Collects sheets and tubes into one smooth-shaded mesh.
class _Grid:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var idx := PackedInt32Array()

	## rows of points, each row the same length. Smooth normals from the neighbours. Seen from
	## the side where the points of a row run clockwise as the rows come toward you.
	func sheet(rows: Array, col: Callable, wrap := false) -> void:
		var base := v.size()
		var w: int = rows[0].size()
		for r in rows.size():
			for k in w:
				var a: Vector3 = rows[mini(r + 1, rows.size() - 1)][k] - rows[maxi(r - 1, 0)][k]
				var hi: int = (k + 1) % w if wrap else mini(k + 1, w - 1)
				var lo: int = (k + w - 1) % w if wrap else maxi(k - 1, 0)
				var b: Vector3 = rows[r][hi] - rows[r][lo]
				var nn := b.cross(a)
				v.append(rows[r][k])
				n.append(nn.normalized() if nn.length_squared() > 1e-12 else Vector3.UP)
				c.append(col.call(r, k))
		for r in rows.size() - 1:
			for k in (w if wrap else w - 1):
				var p := base + r * w + k
				var q := base + r * w + (k + 1) % w
				idx.append_array([p, p + w, q, q, p + w, q + w])

	## pts: [[centre, radius], ...]
	func tube(pts: Array, sides: int) -> void:
		var rows := []
		var x := Vector3.ZERO
		for i in pts.size():
			var t: Vector3 = ((pts[mini(i + 1, pts.size() - 1)][0] as Vector3) - (pts[maxi(i - 1, 0)][0] as Vector3)).normalized()
			if x == Vector3.ZERO:
				x = t.cross(Vector3.UP if absf(t.y) < 0.9 else Vector3.RIGHT).normalized()
			x = (x - t * x.dot(t)).normalized()
			var y := t.cross(x)
			var ring := []
			for k in sides:
				var a := TAU * k / sides
				ring.append(pts[i][0] + (x * cos(a) + y * sin(a)) * float(pts[i][1]))
			rows.append(ring)
		sheet(rows, func(_r: int, _k: int) -> Color: return Color(1.0, 0.0, 0.0), true)

	func commit() -> ArrayMesh:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_INDEX] = idx
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		return m
