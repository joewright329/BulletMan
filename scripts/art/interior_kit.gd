extends Node3D
## Interior dressing kit (free map list item 1, Joe approved 2026-12-20): turns bare box
## rooms into Halo-style interiors with code-built pieces only: structural ribs and
## columns, wall panels and glowing seams, door frames, ceiling beams and light panels,
## cable and pipe runs, wall consoles, vents and floor hatches.
##
## Looks only. Nothing here collides, so layouts, cover, jumps and bots never change.
## Every piece is either flat on a wall (a few cm proud), on a ceiling well over head
## height, or wraps existing solid cover. Walls, doorways and ceilings are found with
## physics rays against the map's own collision, so dressing never covers a door or
## a window, and wall pieces stay clear of spawns, pickups, power-ups and props.
## All pieces are merged into one mesh per material.
##
## Each map has its own script (scripts/art/dress_<map>.gd) that extends this one and
## overrides dress(). Maps.build attaches it. Skipped on headless hosts unless --dress;
## --no-dress turns it off (before pictures).

const RM := preload("res://scripts/art/real_mat.gd")
const Screens := preload("res://scripts/art/screens.gd")

const MAPS := {
	"space": "res://scripts/art/dress_space.gd",
	"underwater": "res://scripts/art/dress_underwater.gd",
	"steel_mill": "res://scripts/art/dress_steel_mill.gd",
}

var map_id := ""
var count := 0                 # pieces placed (for tests)
var map: Node3D
var _st := {}                  # material -> SurfaceTool
var _mats := {}
var _space: PhysicsDirectSpaceState3D
var _avoid: Array[Vector3] = []
var _props: Array[AABB] = []
var _used: Array[AABB] = []    # wall items already placed by this kit
var _box := BoxMesh.new()
var _cyl := CylinderMesh.new()
var rng := RandomNumberGenerator.new()
var glow_mats: Array[StandardMaterial3D] = []   # every emissive material made here
var glow_boxes: Array = []     # [material, transform] of each glowing box, drawn by screens.gd
var _hand_over := false


static func attach(m: Node3D, id: String) -> void:
	if not MAPS.has(id):
		return
	var d: Node3D = load(MAPS[id]).new()
	d.name = "Dressing"
	d.map_id = id
	m.add_child(d)


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--no-dress"):
		return
	if DisplayServer.get_name() == "headless" and not args.has("--dress"):
		return   # dedicated host and bot tests: looks only, nothing to see
	map = get_parent() as Node3D
	for i in 8:   # the map, its clutter and its CSG collision must be finished first
		await get_tree().physics_frame
	_space = get_world_3d().direct_space_state
	rng.seed = hash(map_id) + 17
	_cyl.radial_segments = 12
	_cyl.rings = 1
	for g in ["spawn_points", "pickups", "powerups", "ctf"]:
		for n in get_tree().get_nodes_in_group(g):
			if n is Node3D:
				_avoid.append((n as Node3D).global_position)
	for n in map.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.owner != null and mi.mesh != null and mi.is_visible_in_tree():   # a Meshy prop
			_props.append(mi.global_transform * mi.mesh.get_aabb())
	_hand_over = Screens.wanted()
	dress()
	_finish()
	if args.has("--dress"):
		print("DRESS %s pieces=%d" % [map_id, count])


## Override in the per-map script.
func dress() -> void:
	pass


# ---------------------------------------------------------------- materials

func surf(kit: String, tex: String, metres: float, opts := {}) -> Material:
	var key := "%s/%s/%s/%s" % [kit, tex, metres, str(opts)]
	if not _mats.has(key):
		_mats[key] = RM.surface(kit, tex, metres, opts)
	return _mats[key]


func lit(col: Color, energy := 2.0) -> StandardMaterial3D:
	var key := "glow/%s/%s" % [col, energy]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = col * 0.4
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = energy
		m.roughness = 0.4
		_mats[key] = m
		glow_mats.append(m)
	return _mats[key]


func flat(col: Color, rough := 0.5, metal := 0.6) -> StandardMaterial3D:
	var key := "flat/%s/%s/%s" % [col, rough, metal]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.roughness = rough
		m.metallic = metal
		_mats[key] = m
	return _mats[key]


# ---------------------------------------------------------------- primitives

## A box: centre, lengths along u (along), up, v (out of the wall), with u and v unit and flat.
func blk(mat: Material, c: Vector3, len_u: float, h: float, len_v: float, u := Vector3.RIGHT, v := Vector3.BACK) -> void:
	if len_u <= 0.005 or h <= 0.005 or len_v <= 0.005:
		return
	var b := Basis(u * len_u, Vector3.UP * h, v * len_v)
	if b.determinant() < 0.0:   # keep it right-handed, or the faces turn inside out
		b.z = -b.z
	_append(mat, _box, Transform3D(b, c))


## A box turned freely (basis columns already scaled to size).
func blk_basis(mat: Material, c: Vector3, b: Basis) -> void:
	if b.determinant() < 0.0:
		b.z = -b.z
	_append(mat, _box, Transform3D(b, c))


## A cylinder from a to b.
func tube(mat: Material, a: Vector3, b: Vector3, r: float) -> void:
	var d := b - a
	var l := d.length()
	if l < 0.01:
		return
	var y := d / l
	var x := y.cross(Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	var z := x.cross(y).normalized()
	_append(mat, _cyl, Transform3D(Basis(x * (r / 0.5), y * (l / 2.0), z * (r / 0.5)), (a + b) / 2.0))


## An upright cone or shade (open ended), centre of its base at p.
func cone(mat: Material, p: Vector3, r_top: float, r_bot: float, h: float) -> void:
	var key := "cone/%s/%s" % [snappedf(r_top / maxf(r_bot, 0.001), 0.01), 0]
	if not _mats.has(key):
		var cm := CylinderMesh.new()
		cm.top_radius = r_top / maxf(r_bot, 0.001) * 0.5
		cm.bottom_radius = 0.5
		cm.height = 1.0
		cm.radial_segments = 14
		cm.rings = 1
		cm.cap_top = true
		cm.cap_bottom = true
		_mats[key] = cm
	_append(mat, _mats[key], Transform3D(Basis.from_scale(Vector3(r_bot * 2.0, h, r_bot * 2.0)), p + Vector3.UP * (h / 2.0)))


## A pipe that follows points, with a ring clamp at each bend.
func pipe(mat: Material, pts: Array, r: float, clamp_mat: Material = null) -> void:
	for i in pts.size() - 1:
		tube(mat, pts[i], pts[i + 1], r)
	if clamp_mat != null:
		for i in range(1, pts.size() - 1):
			var d: Vector3 = (pts[i + 1] - pts[i]).normalized()
			tube(clamp_mat, pts[i] - d * 0.06, pts[i] + d * 0.06, r * 1.35)


## A horizontal I-beam (two flanges and a web) from a to b, depth d, width w.
func ibeam(mat: Material, a: Vector3, b: Vector3, d: float, w: float) -> void:
	var u := (b - a)
	var l := u.length()
	u /= l
	var v := u.cross(Vector3.UP).normalized()
	var c := (a + b) / 2.0
	var f := d * 0.12
	blk(mat, c + Vector3.UP * (d / 2.0 - f / 2.0), l, f, w, u, v)
	blk(mat, c - Vector3.UP * (d / 2.0 - f / 2.0), l, f, w, u, v)
	blk(mat, c, l, d - f * 2.0, w * 0.18, u, v)


## A vertical I-beam column standing against a wall (flange flat on the wall).
## base = floor point on the wall face, n = out of the wall, u = along the wall.
func icolumn(mat: Material, base: Vector3, top: float, n: Vector3, u: Vector3, w: float, d: float) -> void:
	var h := top - base.y
	var f := d * 0.14
	blk(mat, base + Vector3.UP * (h / 2.0) + n * (f / 2.0), w, h, f, u, n)
	blk(mat, base + Vector3.UP * (h / 2.0) + n * (d - f / 2.0), w, h, f, u, n)
	blk(mat, base + Vector3.UP * (h / 2.0) + n * (d / 2.0), w * 0.18, h, d - f * 2.0, u, n)


func _append(mat: Material, mesh: Mesh, xf: Transform3D) -> void:
	if _hand_over and mesh == _box and mat is StandardMaterial3D and (mat as StandardMaterial3D).emission_enabled:
		glow_boxes.append([mat, xf])   # screens, strips, lamps and buttons: screens.gd draws them properly
		count += 1
		return
	if not _st.has(mat):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_st[mat] = st
	(_st[mat] as SurfaceTool).append_from(mesh, 0, xf)
	count += 1


func _finish() -> void:
	for mat in _st:
		var st: SurfaceTool = _st[mat]
		var mi := MeshInstance3D.new()
		mi.name = "Dress"
		mi.mesh = st.commit()
		mi.material_override = mat
		if mat is StandardMaterial3D and (mat as StandardMaterial3D).emission_enabled:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


# ---------------------------------------------------------------- probes

func ray(a: Vector3, b: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	q.hit_back_faces = false
	return _space.intersect_ray(q)


## Opaque collision (not glass).
func _opaque(hit: Dictionary) -> bool:
	if hit.is_empty():
		return false
	var c: Object = hit.get("collider")
	if c is CSGShape3D:
		var m: Material = (c as CSGShape3D).get("material")
		if m is BaseMaterial3D and (m as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			return false
		if not (c as CSGShape3D).is_visible_in_tree():
			return false   # hidden solid blocks under props are not walls
	return true


## Free of spawns, pickups and other props (horizontal radius r around p).
func clear_at(p: Vector3, r: float) -> bool:
	for a in _avoid:
		if Vector2(a.x - p.x, a.z - p.z).length() < r + 1.4 and absf(a.y - p.y) < 2.5:
			return false
	return true


func box_free(bb: AABB) -> bool:
	var g := bb.grow(0.1)
	for a in _props:
		if a.intersects(g):
			return false
	for a in _used:
		if a.intersects(g):
			return false
	return true


## Nothing solid (stairs, cover, rails) in the space a wall item takes.
func solid_free(c: Vector3, half: Vector3, u: Vector3, n: Vector3) -> bool:
	var sh := BoxShape3D.new()
	sh.size = Vector3(half.x * 2.0, half.y * 2.0, maxf(half.z * 2.0 - 0.06, 0.04))
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sh
	q.transform = Transform3D(Basis(u, Vector3.UP, u.cross(Vector3.UP)), c)
	q.collision_mask = 1
	return _space.intersect_shape(q, 1).is_empty()


## Walls along a line inside a room. From each sample point on a..b (at floor height y),
## looks along `out` for a wall within reach, at three heights up to `top`. Returns runs
## of continuous opaque wall: [{a, b (points on the wall face at floor height), n, len}].
func wall_runs(a: Vector3, b: Vector3, out: Vector3, top: float, reach := 1.6, step := 0.25) -> Array:
	var runs := []
	var along := b - a
	var L := along.length()
	var u := along / L
	var cur := {}
	var heights := [0.35, minf(1.6, top - 0.3), maxf(0.4, top - 0.25)]
	var t := 0.0
	while t <= L + 0.001:
		var p := a + u * t
		var face := Vector3.INF
		var ok := true
		for hgt in heights:
			var o: Vector3 = p + Vector3.UP * float(hgt)
			var hit := ray(o, o + out * reach)
			if not _opaque(hit) or (hit.normal as Vector3).dot(out) > -0.9:
				ok = false
				break
			var f: Vector3 = hit.position
			if face != Vector3.INF and absf((f - o).dot(out) - (face - p).dot(out)) > 0.08:
				ok = false
				break
			if face == Vector3.INF:
				face = Vector3(f.x, p.y, f.z)
		if ok:
			if cur.is_empty():
				cur = {"a": face, "b": face, "n": -out, "u": u}
			else:
				cur.b = face
		elif not cur.is_empty():
			runs.append(cur)
			cur = {}
		t += step
	if not cur.is_empty():
		runs.append(cur)
	for r in runs:
		# square the run up to the wall line and give it its length
		var d: float = (r.b - r.a).dot(u)
		r.b = r.a + u * d
		r.len = d
	return runs.filter(func(r): return r.len >= 0.4)


## Height of the first opaque thing above p (or fallback).
func ceiling_at(p: Vector3, fallback: float, reach := 14.0) -> float:
	var hit := ray(p + Vector3.UP * 0.3, p + Vector3.UP * reach)
	if hit.is_empty():
		return fallback
	return (hit.position as Vector3).y


## Lowest height where an opening (between two runs) is closed overhead: the door head.
func door_head(p: Vector3, out: Vector3, y0: float, y1: float, reach := 1.6) -> float:
	var y := y0
	while y < y1:
		var hit := ray(p + Vector3.UP * (y - p.y), p + Vector3.UP * (y - p.y) + out * reach)
		if _opaque(hit):
			return y
		y += 0.1
	return y1


# ---------------------------------------------------------------- room dressing

## Dresses one rectangular room. r keys:
##   rect: Rect2 in x/z (the room's inside), y: floor height, top: wall height to dress,
##   sides: which sides to scan ("n" = -z, "s" = +z, "e" = +x, "w" = -x), default all.
## Style keys (st): see the per-map scripts; anything missing is skipped.
func room(r: Dictionary, st: Dictionary) -> void:
	var rect: Rect2 = r.rect
	var y: float = r.y
	var top: float = r.get("top", 3.2)
	var inset := 0.45
	var sides: String = r.get("sides", "nsew")
	var x0 := rect.position.x + inset
	var x1 := rect.end.x - inset
	var z0 := rect.position.y + inset
	var z1 := rect.end.y - inset
	var specs := []
	if sides.contains("n"):
		specs.append([Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(0, 0, -1)])
	if sides.contains("s"):
		specs.append([Vector3(x1, y, z1), Vector3(x0, y, z1), Vector3(0, 0, 1)])
	if sides.contains("e"):
		specs.append([Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(1, 0, 0)])
	if sides.contains("w"):
		specs.append([Vector3(x0, y, z1), Vector3(x0, y, z0), Vector3(-1, 0, 0)])
	var scan_top := minf(top, float(r.get("scan_top", 3.0)))
	for sp in specs:
		var runs := wall_runs(sp[0], sp[1], sp[2], scan_top, inset + 1.2)
		if OS.get_environment("DRESS_DEBUG") != "":
			print("DRESS room %s side %s runs %s" % [rect, sp[2], runs.map(func(r): return snappedf(r.len, 0.1))])
		for i in runs.size():
			wall_run(runs[i], y, top, st)
			if i + 1 < runs.size() and st.has("frame"):
				_door(runs[i], runs[i + 1], y, top, st)
		# a door at either end of the side, between this wall and the corner
	if st.has("beam") and r.get("ceiling", true):
		_ceiling(rect, y, r, st)


## Dresses a stretch of wall. run: {a, b, n, u, len} at floor height y.
func wall_run(run: Dictionary, y: float, top: float, st: Dictionary) -> void:
	var a: Vector3 = run.a
	var u: Vector3 = run.u
	var n: Vector3 = run.n
	var L: float = run.len
	var c := a + u * (L / 2.0)
	# horizontal bands: [y0, y1, proud, material]
	for band in st.get("bands", []):
		var b0: float = band[0]
		var b1: float = minf(band[1], top - 0.05)
		if b1 > b0:
			blk(band[3], c + Vector3.UP * (b0 + b1) / 2.0 + n * (float(band[2]) / 2.0), L - 0.04, b1 - b0, band[2], u, n)
	# glowing seams: [height, thickness, material]
	for sm in st.get("seams", []):
		if float(sm[0]) < top - 0.1:
			blk(sm[2], c + Vector3.UP * float(sm[0]) + n * 0.035, L - 0.3, sm[1], 0.03, u, n)
	# ribs or columns every so often
	if st.has("rib"):
		var rb: Dictionary = st.rib
		# spaced like the trim kit's pilasters, so each rib sits over one
		var every: float = rb.every
		var k := int(floor(L / every))
		if L < every * 1.4:
			k = 0
		for i in range(1, k + 1):
			var t := L * float(i) / float(k + 1)
			var p := a + u * t
			call(rb.get("fn", "rib_flat"), p, n, u, y, top, rb)
	# cable bundle near the top
	if st.has("cables") and L > 2.0:
		var cb: Dictionary = st.cables
		var hy: float = (y + float(cb.at)) if cb.has("at") else top - float(cb.get("below", 0.35))
		hy -= a.y
		for j in int(cb.get("count", 3)):
			var off := n * (0.08 + j * float(cb.r) * 2.1) + Vector3.UP * (j % 2) * float(cb.r) * 1.4
			tube(cb.mat, a + Vector3.UP * hy + off + u * 0.1, a + u * (L - 0.1) + Vector3.UP * hy + off, cb.r * (1.0 - 0.2 * (j % 2)))
		var steps := int(L / 1.6)
		for i in steps + 1:
			var p := a + u * (0.3 + i * (L - 0.6) / maxf(steps, 1)) + Vector3.UP * hy
			blk(cb.get("clamp", cb.mat), p + n * (float(cb.count) * float(cb.r)), 0.06, float(cb.r) * 3.5, float(cb.count) * float(cb.r) * 2.4 + 0.1, u, n)
	# wall fittings: consoles, vents, boxes
	for item in st.get("items", []):
		if rng.randf() < float(item.get("chance", 0.5)) * clampf(L / 6.0, 0.3, 1.5):
			_wall_item(run, y, top, item)


## Simple flat rib: a back plate and a proud core, floor to top.
func rib_flat(p: Vector3, n: Vector3, u: Vector3, y: float, top: float, rb: Dictionary) -> void:
	var w: float = rb.w
	var d: float = rb.d
	var h := top - y
	blk(rb.mat, p + Vector3.UP * (y - p.y + h / 2.0) + n * (d * 0.3), w * 1.5, h, d * 0.6, u, n)
	blk(rb.mat, p + Vector3.UP * (y - p.y + h / 2.0) + n * (d * 0.8), w, h - 0.1, d * 0.4, u, n)
	if rb.has("glow"):
		blk(rb.glow, p + Vector3.UP * (y - p.y + h * 0.5) + n * (d + 0.01), w * 0.18, h * 0.4, 0.02, u, n)


func _wall_item(run: Dictionary, y: float, top: float, item: Dictionary) -> void:
	var L: float = run.len
	var w: float = item.w
	if L < w + 0.8:
		return
	var u: Vector3 = run.u
	var n: Vector3 = run.n
	for attempt in 6:
		var t := rng.randf_range(w / 2.0 + 0.4, L - w / 2.0 - 0.4)
		var base: Vector3 = (run.a as Vector3) + u * t
		var y0: float = y + float(item.y)
		var hh: float = item.h
		if y0 + hh > top - 0.1:
			return
		var centre := base + Vector3.UP * (y0 - base.y + hh / 2.0) + n * (float(item.d) / 2.0)
		var bb := AABB(centre - Vector3(w, hh, w) / 2.0, Vector3(w, hh, w))
		if item.get("floor", false) and not clear_at(base, w / 2.0):
			continue
		if not box_free(bb) or not solid_free(centre + n * 0.06, Vector3(w, hh, float(item.d)) * 0.5, u, n):
			continue
		_used.append(bb)
		call(item.fn, base, n, u, y0, item)
		return


func _door(r0: Dictionary, r1: Dictionary, y: float, top: float, st: Dictionary) -> void:
	var u: Vector3 = r0.u
	var n: Vector3 = r0.n
	var a: Vector3 = r0.b
	var b: Vector3 = r1.a
	var gap := (b - a).dot(u)
	if gap < 0.8 or gap > 7.5:
		return
	var fr: Dictionary = st.frame
	var mid := (a + b) / 2.0
	var head := door_head(mid + n * 0.6, -n, y + 1.9, top + 2.0)
	if head > top + 1.5:
		head = minf(top, y + 4.5)
	var jw: float = fr.w
	var jd: float = fr.d
	var hh := head - y
	for side: float in [-1.0, 1.0]:
		var p: Vector3 = (a if side < 0 else b) + u * side * (jw / 2.0)
		blk(fr.mat, p + Vector3.UP * (hh / 2.0) + n * (jd / 2.0), jw, hh, jd, u, n)
		if fr.has("glow"):
			blk(fr.glow, p - u * side * (jw / 2.0 - 0.04) + Vector3.UP * (hh * 0.5) + n * (jd + 0.005), 0.05, hh * 0.8, 0.02, u, n)
		if fr.has("chamfer"):   # angled corner piece at the top of each jamb
			var cp: Vector3 = p - u * side * (jw / 2.0) + Vector3.UP * (hh - 0.0) + n * (jd / 2.0)
			var bs := Basis(u * 0.42, Vector3.UP * 0.42, n * jd).rotated(n, side * PI / 4.0)
			blk_basis(fr.mat, cp, bs)
	var hc := mid + Vector3.UP * (head - y + float(fr.get("head", 0.35)) / 2.0) + n * (jd / 2.0)
	blk(fr.mat, hc, gap + jw * 2.0, fr.get("head", 0.35), jd, u, n)
	if fr.has("glow"):
		blk(fr.glow, mid + Vector3.UP * (head - y + 0.06) + n * (jd + 0.005), gap * 0.9, 0.05, 0.02, u, n)
	if fr.has("sign"):   # a lit panel over the door
		blk(fr.sign, mid + Vector3.UP * (head - y + float(fr.get("head", 0.35)) + 0.22) + n * 0.03, minf(gap * 0.5, 1.2), 0.22, 0.04, u, n)
	# floor threshold plate
	blk(fr.get("sill", fr.mat), mid + Vector3.UP * 0.012 + n * 0.0, gap + 0.1, 0.025, jd * 2.0 + 0.6, u, n)


func _ceiling(rect: Rect2, y: float, r: Dictionary, st: Dictionary) -> void:
	var cy: float = r.get("ceil", ceiling_at(Vector3(rect.get_center().x, y, rect.get_center().y), y + 4.0))
	var bm: Dictionary = st.beam
	var bd: float = bm.d
	if cy - bd < y + 2.7:
		bd = cy - (y + 2.7)
		if bd < 0.12:
			return
	var along_x := rect.size.x >= rect.size.y   # beams cross the short way
	var L := rect.size.x if along_x else rect.size.y
	var W := rect.size.y if along_x else rect.size.x
	var every: float = bm.every
	var k := maxi(1, int(L / every))
	var step := L / (k + 1)
	var c0 := rect.get_center()
	for i in k:
		var t := -L / 2.0 + step * (i + 1)
		var p := Vector3(c0.x + (t if along_x else 0.0), cy - bd / 2.0, c0.y + (0.0 if along_x else t))
		var u := Vector3(0, 0, 1) if along_x else Vector3(1, 0, 0)
		var v := Vector3(1, 0, 0) if along_x else Vector3(0, 0, 1)
		if bm.get("ibeam", false):
			ibeam(bm.mat, p - u * (W / 2.0 - 0.05), p + u * (W / 2.0 - 0.05), bd, bm.w)
		else:
			blk(bm.mat, p, W - 0.1, bd, bm.w, u, v)
	# light panels between beams
	if st.has("lights"):
		var lp: Dictionary = st.lights
		for i in k + 1:
			var t := -L / 2.0 + step * (i + 0.5)
			var p := Vector3(c0.x + (t if along_x else 0.0), cy - 0.04, c0.y + (0.0 if along_x else t))
			var u := Vector3(0, 0, 1) if along_x else Vector3(1, 0, 0)
			var v := Vector3(1, 0, 0) if along_x else Vector3(0, 0, 1)
			var lw := minf(float(lp.len), W - 1.0)
			blk(lp.frame, p + Vector3.UP * 0.0, lw + 0.16, 0.06, float(lp.w) + 0.16, u, v)
			blk(lp.mat, p - Vector3.UP * 0.02, lw, 0.04, lp.w, u, v)
	# pipes along the length, near one side
	if st.has("ceil_pipes"):
		var cp: Dictionary = st.ceil_pipes
		var u := Vector3(1, 0, 0) if along_x else Vector3(0, 0, 1)
		var v := Vector3(0, 0, 1) if along_x else Vector3(1, 0, 0)
		for j in int(cp.count):
			var off := v * (W / 2.0 - 0.45 - j * (float(cp.r) * 2.6))
			var hy := cy - bd - float(cp.r) - 0.05
			if hy - float(cp.r) < y + 2.7:
				hy = cy - float(cp.r) - 0.05
			var p := Vector3(c0.x, hy, c0.y)
			tube(cp.mat, p + off - u * (L / 2.0 - 0.1), p + off + u * (L / 2.0 - 0.1), cp.r)


# ---------------------------------------------------------------- common fittings

## A wall console: a body, a slanted desk with a lit screen, and a few lit buttons.
func console(base: Vector3, n: Vector3, u: Vector3, y0: float, it: Dictionary) -> void:
	var w: float = it.w
	var d: float = it.d
	var h: float = it.h
	var b := Vector3(base.x, y0, base.z)
	blk(it.mat, b + Vector3.UP * (h * 0.4) + n * (d * 0.5), w, h * 0.8, d, u, n)
	var tilt := Basis(u * w, Vector3.UP * 0.05, n * (d * 0.75)).rotated(u, -0.45)
	blk_basis(it.mat, b + Vector3.UP * (h * 0.82) + n * (d * 0.55), tilt)
	var scr := Basis(u * (w * 0.8), Vector3.UP * 0.02, n * (d * 0.55)).rotated(u, -0.45)
	blk_basis(it.screen, b + Vector3.UP * (h * 0.845) + n * (d * 0.55), scr)
	blk(it.mat, b + Vector3.UP * (h + 0.45) + n * 0.06, w * 0.9, 0.7, 0.1, u, n)          # wall display
	blk(it.screen, b + Vector3.UP * (h + 0.45) + n * 0.115, w * 0.8, 0.58, 0.01, u, n)
	if it.has("buttons"):
		for k in 4:
			blk(it.buttons[k % it.buttons.size()], b + Vector3.UP * (h * 0.35) + n * (d + 0.005) + u * ((k - 1.5) * w * 0.18), 0.07, 0.07, 0.02, u, n)


## A vent: frame with slats.
func vent(base: Vector3, n: Vector3, u: Vector3, y0: float, it: Dictionary) -> void:
	var w: float = it.w
	var h: float = it.h
	var c := Vector3(base.x, y0 + h / 2.0, base.z)
	blk(it.mat, c + n * 0.03, w, h, 0.06, u, n)
	blk(it.dark, c + n * 0.065, w - 0.12, h - 0.12, 0.01, u, n)
	var k := int(h / 0.09)
	for i in k:
		var sl := Basis(u * (w - 0.14), Vector3.UP * 0.02, n * 0.07).rotated(u, 0.6)
		blk_basis(it.mat, c + Vector3.UP * (-h / 2.0 + 0.08 + i * (h - 0.16) / maxf(k - 1, 1)) + n * 0.07, sl)


## An electrical box with a conduit up the wall and a lamp.
func junction(base: Vector3, n: Vector3, u: Vector3, y0: float, it: Dictionary) -> void:
	var w: float = it.w
	var h: float = it.h
	var d: float = it.d
	var c := Vector3(base.x, y0 + h / 2.0, base.z)
	blk(it.mat, c + n * (d / 2.0), w, h, d, u, n)
	blk(it.dark, c + n * (d + 0.005) + Vector3.UP * 0.0, w * 0.85, h * 0.85, 0.01, u, n)
	blk(it.mat, c + n * (d + 0.02) + u * (w * 0.3), 0.05, h * 0.3, 0.04, u, n)   # handle
	tube(it.mat, c + Vector3.UP * (h / 2.0) + n * 0.06, c + Vector3.UP * (h / 2.0 + float(it.get("conduit", 1.2))) + n * 0.06, 0.03)
	if it.has("lamp"):
		blk(it.lamp, c + Vector3.UP * (h / 2.0 - 0.1) + n * (d + 0.02) - u * (w * 0.3), 0.07, 0.07, 0.03, u, n)


## A wheel valve on a stub pipe.
func valve(base: Vector3, n: Vector3, u: Vector3, y0: float, it: Dictionary) -> void:
	var c := Vector3(base.x, y0, base.z)
	tube(it.mat, c, c + n * 0.25, 0.06)
	var hub := c + n * 0.28
	var r: float = it.get("r", 0.22)
	for k in 8:
		var a0 := k * TAU / 8.0
		var a1 := (k + 1) * TAU / 8.0
		var p0 := hub + (u * cos(a0) + Vector3.UP * sin(a0)) * r
		var p1 := hub + (u * cos(a1) + Vector3.UP * sin(a1)) * r
		tube(it.wheel, p0, p1, 0.022)
	for k in 3:
		var a := k * TAU / 3.0
		tube(it.wheel, hub, hub + (u * cos(a) + Vector3.UP * sin(a)) * r, 0.015)


## A floor hatch: frame and plate with a grab bar, almost flush.
func hatch(p: Vector3, size: float, mat: Material, plate: Material, yaw := 0.0) -> void:
	if not clear_at(p, size / 2.0):
		return
	var u := Vector3.RIGHT.rotated(Vector3.UP, yaw)
	var v := Vector3.BACK.rotated(Vector3.UP, yaw)
	for s: float in [-1.0, 1.0]:
		blk(mat, p + Vector3.UP * 0.012 + v * s * (size / 2.0), size + 0.1, 0.024, 0.1, u, v)
		blk(mat, p + Vector3.UP * 0.012 + u * s * (size / 2.0), 0.1, 0.024, size - 0.1, u, v)
	blk(plate, p + Vector3.UP * 0.008, size - 0.1, 0.016, size - 0.1, u, v)
	blk(mat, p + Vector3.UP * 0.02 + u * (size * 0.25), 0.05, 0.02, size * 0.3, u, v)
