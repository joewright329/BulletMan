extends Node
## Side beams, lips and treads for ramps, stairs, decks and ledges, so they stop reading
## as plain wedges and floating slabs. Looks only: adds no collision, so it is skipped on
## servers. --no-ramp-kit turns it off for "before" shots; --ramps runs it headless
## (tools/ramp_kit_check.tscn counts what it finds on every map).
##
## It looks at the finished map and finds:
##   ramps   wedge polygons, and stairs() (a hidden wedge with steps drawn over it)
##   decks   thin walkable slabs with open air under an edge, level or sloped
##   ledges  the top edge of big solid blocks you can stand on
## and dresses the sides that rays say are open. Every piece hangs on the OUTSIDE of the
## edge (at most 14 cm out), rises at most 12 cm over it, and what lies on the walking
## surface is about 1 cm thick. One mesh per material per map, no shadows cast.

const RM := preload("res://scripts/art/real_mat.gd")
const RealShader := preload("res://shaders/real_world.gdshader")

const TREAD := 0.012      # how far treads stand off the walking surface
const NEAR := 0.15        # a wall closer than this to a side leaves no room for trim

## kind: what plain metal/painted surfaces get (stone and wood are told by their texture).
## metal/wood/stone: [kit, texture, metres, brightness]. accent: paint on the lips.
const STYLE := {
	"desert": {"kind": "stone", "stone": ["desert", "adobe", 2.6, Color(1.08, 0.98, 0.86)], "wood": ["desert", "planks", 1.2, Color(0.75, 0.6, 0.48)], "vigas": true},
	"rainforest": {"kind": "timber", "stone": ["rainforest", "stone", 2.1, Color(1.1, 1.08, 1.0)], "wood": ["rainforest", "bark", 1.2, Color(1.5, 1.3, 1.05)], "rope": ["trim", "tr_driftwood", 0.4, Color(0.85, 0.7, 0.45)]},
	"beach": {"kind": "timber", "stone": ["beach", "rock", 1.6, Color(1.1, 1.05, 1.0)], "wood": ["trim", "tr_driftwood", 0.9, Color(1, 1, 1)], "rope": ["trim", "tr_driftwood", 0.4, Color(0.95, 0.84, 0.62)]},
	"mine": {"kind": "timber", "wood": ["mine", "timber", 1.2, Color(1.2, 1.15, 1.05)]},
	"haunted_house": {"kind": "timber", "wood": ["haunted_house", "darkwood", 1.2, Color(1.3, 1.25, 1.2)], "stone": ["haunted_house", "stone", 1.4, Color(1, 1, 1)]},
	"wet_market": {"kind": "steel", "wood": ["wet_market", "wood", 1.2, Color(1.15, 1.1, 1.05)], "metal": ["trim", "tr_galv", 0.7, Color(0.8, 0.82, 0.85)], "accent": Color(0.95, 0.6, 0.12)},
	"underwater": {"kind": "steel", "metal": ["underwater", "bulkhead", 2.4, Color(0.46, 0.55, 0.58)], "accent": Color(1.95, 0.8, 0.2)},
	"steel_mill": {"kind": "steel", "metal": ["steel_mill", "plate", 1.6, Color(0.68, 0.70, 0.73)], "accent": Color(1.5, 0.95, 0.2)},
	"antarctica": {"kind": "steel", "metal": ["trim", "tr_galv", 0.8, Color(0.78, 0.8, 0.84)], "accent": Color(1.45, 0.72, 0.14)},
	"space": {"kind": "panel", "metal": ["trim", "tr_galv", 0.9, Color(0.66, 0.68, 0.72)], "accent": Color(1.0, 0.42, 0.1)},
	"data_centre": {"kind": "panel", "metal": ["data_centre", "dc_plate", 2.4, Color(1.3, 1.33, 1.36)], "accent": Color(0.95, 0.62, 0.12)},
	"office": {"kind": "panel", "metal": ["trim", "tr_galv", 0.8, Color(0.8, 0.8, 0.8)], "wood": ["trim", "tr_paintwood", 0.8, Color(1, 1, 1)], "stone": ["office", "concrete", 2.0, Color(0.9, 0.9, 0.9)]},
	"casino": {"kind": "panel", "metal": ["trim", "tr_brass", 0.7, Color(0.7, 0.66, 0.6)]},
}
const STONE := ["stone", "adobe", "sandstone", "slabs", "moss", "rock", "rockdark", "brick", "concrete", "dirt", "asphalt"]
const WOOD := ["plank", "planks", "wood", "timber", "darkwood", "desk", "bark"]
const NATURAL := ["sand", "wetsand", "snow", "ice", "mud", "grass", "leaf", "gravel", "moon"]   # ground, not built

var map_id := ""
var done := false
var found := {"ramps": 0, "stairs": 0, "decks": 0, "ledges": 0, "open_sides": 0, "plain": 0}
var tris := 0
var _style := {}
var _mats := {}           # style slot -> material
var _bufs := {}           # material -> [verts, normals, colours]
var _space: PhysicsDirectSpaceState3D
var _rng := RandomNumberGenerator.new()
# what is being built now
var _kind := ""
var _mat: Material
var _own: Material       # what the ramp itself is made of (panel ramps keep it on their plates)
var _o := Vector3.ZERO    # frame for flat (2D) work: origin, right, up, outwards
var _x := Vector3.RIGHT
var _y := Vector3.UP
var _z := Vector3.BACK


static func attach(map: Node3D, id: String) -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--no-ramp-kit") or not STYLE.has(id):
		return
	if DisplayServer.get_name() == "headless" and not args.has("--ramps"):
		return
	var n: Node = load("res://scripts/art/ramp_kit.gd").new()
	n.name = "RampKit"
	n.map_id = id
	map.add_child(n)


func _ready() -> void:
	for i in 6:   # let the map, its set pieces and its CSG collision finish building
		await get_tree().physics_frame
	_style = STYLE[map_id]
	_rng.seed = hash(map_id)
	var map := get_parent() as Node3D
	_space = map.get_world_3d().direct_space_state
	var moving := _held(map)
	for n in map.find_children("*", "CSGPolygon3D", true, false):
		_ramp(n)
	for n in map.find_children("*", "CSGBox3D", true, false):
		if not moving.has(n):
			_slab(n)
	_finish(map)
	done = true


## Boxes a script keeps hold of may move (shutters, lifts): leave them alone.
func _held(map: Node3D) -> Dictionary:
	var sb: Node = preload("res://scripts/art/static_batch.gd").new()
	sb.map = map
	var h: Dictionary = sb._held_by_scripts()
	sb.free()
	return h


## "stone", "timber", "steel", "panel", or "" for bare ground and see-through things.
func _kind_of(m: Material) -> String:
	if m is ShaderMaterial and (m as ShaderMaterial).shader == RealShader:
		var t: Texture2D = (m as ShaderMaterial).get_shader_parameter("albedo_tex")
		var tex := t.resource_path.get_file().get_basename() if t != null else ""
		if tex in NATURAL:
			return ""
		if tex in STONE and _style.has("stone"):
			return "stone"
		if tex in WOOD and _style.has("wood"):
			return "timber"
		return _style.kind
	return ""


func _use(kind: String) -> void:
	_kind = kind
	_mat = _slot({"stone": "stone", "timber": "wood"}.get(kind, "metal"))


func _slot(s: String) -> Material:
	if not _mats.has(s):
		var d: Array = _style[s]
		_mats[s] = RM.surface(d[0], d[1], d[2], {"grime": 0.35, "macro": 0.2})
		var t: Color = (d[3] as Color).srgb_to_linear() * 2.0   # colours are stored halved, see _tri
		(_mats[s] as ShaderMaterial).set_shader_parameter("tint", t.linear_to_srgb())
	return _mats[s]


func _shade(lo: float, hi: float) -> Color:
	var v := _rng.randf_range(lo, hi)
	return Color(v, v, v)


# ------------------------------------------------------------------------- ramps

func _ramp(w: CSGPolygon3D) -> void:
	if not w.use_collision or w.polygon.size() != 3 or w.depth < 1.0:
		return
	var kind := _kind_of(w.material)
	var stair := false
	if not w.is_visible_in_tree():
		var kids := w.get_parent().get_children()   # stairs(): the steps are the next blocks
		var i := w.get_index() + 1
		stair = i < kids.size() and kids[i] is CSGBox3D and not (kids[i] as CSGBox3D).use_collision \
			and (kids[i] as CSGBox3D).is_visible_in_tree()
		if not stair:
			return
	if kind == "":
		found.plain += 1
		return
	var g := w.global_transform
	var ln := w.polygon[1].x
	var h := w.polygon[2].y
	if ln < 1.0 or h < 0.5:
		return
	found["stairs" if stair else "ramps"] += 1
	_use(kind)
	_own = w.material
	var ex := g.basis.x.normalized()
	var ez := g.basis.z.normalized()
	for s in 2:
		var o := g.origin - ez * (w.depth if s == 1 else 0.0)
		var out := ez if s == 0 else -ez
		_frame(o, ex, Vector3.UP, out)
		var runs := _open_runs(w, ln, h)
		if stair:   # steps are drawn boxes, which zfight_fix may grow by up to 3 cm
			_o += _z * 0.028
		for r in runs:
			found.open_sides += 1
			_ramp_side(ln, h, r[0], r[1], 0.12 if stair else 0.035)
	_ramp_back(w, g.origin, ex, ez, ln, h)
	if stair:
		_nosings(g.origin, ex, ez, w.depth, ln, h)
	else:
		_treads(g.origin, ex, ez, w.depth, ln, h)


func _frame(o: Vector3, x: Vector3, y: Vector3, z: Vector3) -> void:
	_o = o
	_x = x
	_y = y
	_z = z


## Stretches [x0, x1] of a ramp's side with room beside them (in the current frame).
func _open_runs(w: CSGShape3D, ln: float, h: float) -> Array:
	var n := maxi(3, int(ceil(ln / 0.5)))
	var ok: Array = []
	for i in n:
		var x := ln * (i + 0.5) / n
		var open := false
		var s := h * x / ln
		for y: float in [s * 0.5, maxf(s - 0.12, s * 0.5)]:   # a low wall beside it only hides the foot
			var p := _o + _x * x + _y * y
			var hit := _ray(p + _z * NEAR, p - _z * 0.05)
			open = open or (not hit.is_empty() and hit.collider == w)
		ok.append(open)
	return _runs(ok, ln)


## [true, true, false ...] over a length -> [[from, to], ...] in metres.
func _runs(ok: Array, ln: float) -> Array:
	var out: Array = []
	var n := ok.size()
	var i := 0
	while i < n:
		if not ok[i]:
			i += 1
			continue
		var j := i
		while j + 1 < n and ok[j + 1]:
			j += 1
		if ln * (j + 1 - i) / n >= 0.4:
			out.append([ln * i / n, ln * (j + 1) / n])
		i = j + 1
	return out


## One open side of a ramp, from x0 to x1: a beam along the slope and a framed face under it.
func _ramp_side(ln: float, h: float, x0: float, x1: float, lift: float) -> void:
	var k := h / ln
	var c := 1.0 / cos(atan(k))   # a beam's height measured straight down
	var beam: float = {"steel": 0.24, "timber": 0.24, "stone": 0.2, "panel": 0.2}[_kind] * c
	var under := beam - lift      # how far the beam hangs below the slope
	var full := PackedVector2Array([Vector2(x0, 0), Vector2(x1, 0), Vector2(x1, k * x1 + lift), Vector2(x0, k * x0 + lift)])
	var face := PackedVector2Array([Vector2(x0, 0), Vector2(x1, 0), Vector2(x1, k * x1), Vector2(x0, k * x0)])
	# the face, under the beam
	_face(face, x0, x1, 0.0, func(x: float) -> float: return maxf(0.0, k * x - under), k)
	# the beam
	match _kind:
		"stone":
			var x := x0
			while x < x1 - 0.05:
				var e := minf(x + _rng.randf_range(0.8, 1.2), x1)
				if x1 - e < 0.4:
					e = x1
				_clip(_band(k, x, e - 0.014, lift, beam), full, 0.0, _rng.randf_range(0.085, 0.11), _shade(0.95, 1.15))
				x = e
		"timber":
			_clip(_band(k, x0, x1, lift, beam), full, 0.0, 0.09, Color(1, 1, 1))
			_clip(_band(k, x0, x1, lift + 0.01, 0.05), full, 0.0, 0.12, _shade(1.1, 1.2))
		_:
			_clip(_band(k, x0, x1, lift, beam), full, 0.0, 0.075, Color(0.8, 0.8, 0.8) if _kind == "steel" else Color(1, 1, 1))
			_clip(_band(k, x0, x1, lift, 0.05 * c), full, 0.0, 0.125, Color(1.15, 1.15, 1.15))
			_clip(_band(k, x0, x1, lift - beam + 0.045 * c, 0.045 * c), full, 0.0, 0.12, Color(1.05, 1.05, 1.05))


## A strip that follows the slope: its top `lift` above it, `deep` high.
func _band(k: float, x0: float, x1: float, lift: float, deep: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x0, k * x0 + lift), Vector2(x1, k * x1 + lift), Vector2(x1, k * x1 + lift - deep), Vector2(x0, k * x0 + lift - deep)])


## Fills an upright face (a ramp's side or back) by kind. top_at gives the height the
## framing stops at; k is the slope of the top edge.
func _face(face: PackedVector2Array, x0: float, x1: float, y0: float, top_at: Callable, k: float) -> void:
	var w := x1 - x0
	var high := maxf(top_at.call(x0), top_at.call(x1))
	if high < 0.12:
		return
	var bays := maxi(1, int(round(w / 1.7)))
	var bw := w / bays
	match _kind:
		"stone":
			_clip(face, face, 0.0, 0.012, Color(0.32, 0.32, 0.32))
			var y := y0
			var row := 0
			while y < high:
				var ch := 0.44
				var x := x0 - (0.45 if row % 2 else 0.0)
				while x < x1:
					var bl := _rng.randf_range(0.75, 1.15)
					_clip(_rect(maxf(x, x0), y, minf(x + bl, x1) - 0.022, y + ch - 0.022), face, 0.0, _rng.randf_range(0.03, 0.055), _shade(0.74, 0.98))
					x += bl
				y += ch
				row += 1
			_clip(_rect(x0, y0, x1, y0 + 0.2), face, 0.0, 0.08, Color(0.88, 0.88, 0.88))
		"timber":
			_clip(face, face, 0.0, 0.01, Color(0.1, 0.1, 0.1))
			var y := y0
			while y < high:
				_clip(_rect(x0, y, x1, y + 0.2), face, 0.0, _rng.randf_range(0.022, 0.034), _shade(0.5, 0.72))
				y += 0.22
			_clip(_rect(x0, y0, x1, y0 + 0.16), face, 0.0, 0.085, _shade(0.85, 0.95))
			for i in bays + 1:
				var x := clampf(x0 + bw * i, x0 + 0.08, x1 - 0.08)
				_clip(_rect(x - 0.08, y0, x + 0.08, high), face, 0.0, 0.075, _shade(0.9, 1.05))
			for i in bays:
				var a := x0 + bw * i
				_clip(_bar(Vector2(a, y0), Vector2(a + bw, top_at.call(a + bw)), 0.12), face, 0.0, 0.06, _shade(0.78, 0.9))
		"steel":
			_clip(face, face, 0.0, 0.012, Color(0.34, 0.34, 0.34))   # a recessed plate: dark, but plainly not a gap
			_clip(_rect(x0, y0, x1, y0 + 0.13), face, 0.0, 0.08, Color(0.95, 0.95, 0.95))
			_clip(_rect(x0, y0 + 0.115, x1, y0 + 0.15), face, 0.0, 0.11, Color(1.05, 1.05, 1.05))
			for i in bays + 1:
				var x := clampf(x0 + bw * i, x0 + 0.06, x1 - 0.06)
				_clip(_rect(x - 0.06, y0, x + 0.06, high), face, 0.0, 0.065, _shade(0.85, 1.0))
				var t: float = top_at.call(x)
				if t > 0.5:   # gusset plates where the post meets the beam and the sill
					_clip(_rect(x - 0.17, t - 0.2 - absf(k) * 0.17, x + 0.17, high), face, 0.0, 0.05, _shade(0.8, 0.9))
					_clip(_rect(x - 0.17, y0, x + 0.17, y0 + 0.32), face, 0.0, 0.05, _shade(0.8, 0.9))
			for i in bays:
				var a := x0 + bw * i
				_clip(_bar(Vector2(a, y0), Vector2(a + bw, top_at.call(a + bw)), 0.08), face, 0.0, 0.042, _shade(0.72, 0.85))
				if top_at.call(a) > 0.7:
					_clip(_bar(Vector2(a, top_at.call(a)), Vector2(a + bw, y0), 0.08), face, 0.0, 0.032, _shade(0.6, 0.7))
		_:
			_clip(face, face, 0.0, 0.012, Color(0.16, 0.16, 0.17))
			_clip(_rect(x0, y0, x1, y0 + 0.12), face, 0.0, 0.075, Color(0.8, 0.8, 0.8))
			for i in bays + 1:
				var x := clampf(x0 + bw * i, x0 + 0.05, x1 - 0.05)
				_clip(_rect(x - 0.05, y0, x + 0.05, high), face, 0.0, 0.065, Color(0.95, 0.95, 0.95))
			for i in bays:   # an inset plate in each bay, split across the middle when tall
				var a := x0 + bw * i + 0.1
				var b := x0 + bw * (i + 1) - 0.1
				var ta: float = top_at.call(a) - 0.07
				var tb: float = top_at.call(b) - 0.07
				var plate := PackedVector2Array([Vector2(a, y0), Vector2(b, y0), Vector2(b, maxf(tb, y0)), Vector2(a, maxf(ta, y0))])
				if maxf(ta, tb) < 0.3:
					continue
				var yy := y0 + 0.18
				var metal := _mat
				_mat = _own
				while yy < maxf(ta, tb):
					_clip(_rect(a, yy, b, yy + 1.1), plate, 0.0, 0.036, _shade(1.75, 2.0))   # 2 = the ramp's own brightness
					yy += 1.15
				_mat = metal


## The upright end under a ramp's high edge, when it stands free under a deck.
func _ramp_back(w: CSGPolygon3D, o: Vector3, ex: Vector3, ez: Vector3, ln: float, h: float) -> void:
	_frame(o + ex * ln, -ez, Vector3.UP, ex)
	var top := 0.0
	var y := 0.2
	while y < h:
		for x: float in [0.3, 0.7]:
			var p := _o + _x * (w.depth * x) + _y * y
			var hit := _ray(p + _z * NEAR, p - _z * 0.05)
			if hit.is_empty() or hit.collider != w:
				if y < 0.5:
					return   # built against something solid
				y = h
				break
		if y < h:
			top = y
		y += 0.2
	if top < 0.6:
		return
	top = minf(top + 0.1, h - 0.02)
	var face := _rect(0, 0, w.depth, top)
	_face(face, 0, w.depth, 0.0, func(_xx: float) -> float: return top, 0.0)


func _treads(o: Vector3, ex: Vector3, ez: Vector3, width: float, ln: float, h: float) -> void:
	var sd := (ex * ln + Vector3.UP * h).normalized()
	var nrm := ez.cross(sd).normalized()
	if nrm.y < 0.0:
		nrm = -nrm
	var sl := Vector2(ln, h).length()
	var mid := o - ez * (width / 2.0)
	var put := func(at: float, along: float, side: float, wide: float, col: Color, mat: Material) -> void:
		_block(mat, mid + sd * at + ez * side + nrm * (TREAD / 2.0 - 0.01), sd * along, nrm * (TREAD + 0.02), ez * wide, col)
	if _kind == "stone":   # paving slabs, two to a row
		var rows := maxi(2, int(round((sl - 0.1) / 0.62)))
		var pitch := (sl - 0.1) / rows
		var full := width - 0.12
		for i in rows:
			var cut := _rng.randf_range(0.36, 0.64) * full
			var at := 0.1 + pitch * (i + 0.5)
			put.call(at, pitch - 0.04, -full / 2.0 + cut / 2.0, cut - 0.035, _shade(0.84, 1.08), _mat)
			put.call(at, pitch - 0.04, -full / 2.0 + cut + (full - cut) / 2.0, full - cut, _shade(0.84, 1.08), _mat)
		return
	var every: float = {"timber": 0.6, "steel": 0.5, "panel": 0.75}[_kind]
	var strip: float = {"timber": 0.09, "steel": 0.06, "panel": 0.12}[_kind]
	var n := maxi(2, int(round((sl - 0.6) / every)))
	for i in range(0, n + 1):
		var at := 0.42 + (sl - 0.75) * i / n
		put.call(at, strip, 0.0, width - 0.2, Color(0.3, 0.3, 0.32) if _kind == "panel" else _shade(0.9, 1.05), _mat)
	var acc: Color = _style.get("accent", Color(1.2, 1.2, 1.2)) if _kind != "timber" else _shade(1.0, 1.1)
	for at: float in [0.18, sl - 0.13]:   # lips at the foot and the top
		put.call(at, 0.2, 0.0, width - 0.06, acc, _mat)


## A worn edge strip on each step of a stairs() flight (same step count as map_kit.gd).
func _nosings(o: Vector3, ex: Vector3, ez: Vector3, width: float, ln: float, h: float) -> void:
	var n := maxi(2, int(round(h / 0.2)))
	for i in n:
		var p := o - ez * (width / 2.0) + ex * (ln * i / n + 0.02) + Vector3.UP * (h * (i + 0.5) / n - 0.015)
		_block(_mat, p, ex * 0.07, Vector3.UP * 0.05, ez * (width - 0.14), _shade(1.0, 1.15))


# ------------------------------------------------------------------ decks and ledges

func _slab(b: CSGBox3D) -> void:
	if not b.use_collision or not b.is_visible_in_tree() or not b.is_root_shape():
		return
	var g := b.global_transform
	var up := g.basis.y.normalized()
	if up.y < 0.85:
		return
	var ax := g.basis.x.normalized()
	var az := g.basis.z.normalized()
	var wx := b.size.x * g.basis.x.length()
	var wz := b.size.z * g.basis.z.length()
	var th := b.size.y * g.basis.y.length()
	var thin := th <= 0.65
	if minf(wx, wz) < (1.0 if thin else 1.3) or wx * wz < 5.0:
		return
	var kind := _kind_of(b.material)
	if kind == "":
		return
	var top := g.origin + up * (th / 2.0)
	# can anyone stand on it?
	var free := 0
	for t: float in [-0.35, -0.15, 0.1, 0.25, 0.4]:
		var p := top + (ax * wx if wx >= wz else az * wz) * t + (az * wz if wx >= wz else ax * wx) * 0.2
		if _ray(p + up * 0.06, p + Vector3.UP * 1.8, true).is_empty():   # inside an invisible wall counts as blocked
			free += 1
	if free < 2:
		return
	_use(kind)
	var open := 0
	for e in [[ax, az, wx, wz], [-ax, -az, wx, wz], [az, ax, wz, wx], [-az, -ax, wz, wx]]:
		var ln: float = e[2]
		_frame(top - e[0] * (ln / 2.0) + e[1] * (float(e[3]) / 2.0), e[0], up, e[1])
		var n := maxi(3, int(ceil(ln / 0.5)))
		var ok: Array = []
		for i in n:
			var p: Vector3 = _o + _x * (ln * (i + 0.5) / n)
			var side := p - up * minf(th * 0.5, 0.1)
			var hit := _ray(side + _z * NEAR, side - _z * 0.05)
			var drop := _ray(p + _z * 0.3 + Vector3.UP * 0.2, p + _z * 0.3 - Vector3.UP * (1.4 if thin else 1.15))
			ok.append(not hit.is_empty() and hit.collider == b and drop.is_empty())
		for r in _runs(ok, ln):
			open += 1
			_edge(r[0], r[1], th, thin)
	if open == 0:
		return
	found["decks" if thin else "ledges"] += 1
	found.open_sides += open
	if thin and minf(wx, wz) <= 3.7:
		_underside(g.origin - up * (th / 2.0), up, ax if wx >= wz else az, az if wx >= wz else ax, maxf(wx, wz), minf(wx, wz))


## Trim along one open edge, from x0 to x1; y = 0 is the walking surface.
func _edge(x0: float, x1: float, th: float, thin: bool) -> void:
	var deep := th + 0.05 if thin else 0.26
	match _kind:
		"stone":
			var x := x0
			while x < x1 - 0.05:
				var e := minf(x + _rng.randf_range(0.8, 1.25), x1)
				if x1 - e < 0.4:
					e = x1
				_flat(_rect(x, -0.2, e - 0.014, 0.014), 0.0, _rng.randf_range(0.085, 0.115), _shade(0.92, 1.12))
				x = e
			if thin:
				_flat(_rect(x0, -th, x1, -0.21), 0.0, 0.035, Color(0.7, 0.7, 0.7))
			else:
				_flat(_rect(x0, -0.28, x1, -0.2), 0.0, 0.05, Color(0.75, 0.75, 0.75))
				var n := maxi(1, int(round((x1 - x0) / 1.5)))
				for i in n:   # corbels carrying the coping
					var c := x0 + (x1 - x0) * (i + 0.5) / n
					_flat(_rect(c - 0.13, -0.5, c + 0.13, -0.2), 0.0, 0.075, _shade(0.8, 0.95))
		"timber":
			_flat(_rect(x0, -deep, x1, -0.055), 0.0, 0.07, Color(0.72, 0.72, 0.72))
			var x := x0
			while x < x1 - 0.05:   # plank ends
				_flat(_rect(x, -0.055, minf(x + 0.215, x1), 0.012), 0.0, _rng.randf_range(0.085, 0.135), _shade(0.85, 1.2))
				x += 0.235
			if _style.has("rope") and x1 - x0 >= 2.5:
				_ropes(x0, x1, deep)
		_:
			var steel := _kind == "steel"
			_flat(_rect(x0, -deep, x1, 0.02), 0.0, 0.065, Color(0.7, 0.7, 0.7) if steel else Color(0.92, 0.92, 0.92))
			_flat(_rect(x0, -0.035, x1, 0.028), 0.0, 0.12, Color(1.15, 1.15, 1.15))
			_flat(_rect(x0, -deep - 0.03, x1, -deep + 0.02), 0.0, 0.115, Color(1.0, 1.0, 1.0))
			var n := maxi(1, int(round((x1 - x0) / (1.2 if steel else 2.0))))
			for i in n + 1:
				var c := clampf(x0 + (x1 - x0) * i / n, x0 + 0.04, x1 - 0.04)
				_flat(_rect(c - 0.035, -deep, c + 0.035, 0.0), 0.0, 0.1, _shade(0.9, 1.05))


## Rope along a wooden edge: a line lashed at every post; long bridges hang on a rope-and-
## timber truss below the deck, short ones get slack loops.
func _ropes(x0: float, x1: float, deep: float) -> void:
	var rope := _slot("rope")
	var w := x1 - x0
	var n := maxi(2, int(round(w / 1.7)))
	var tan_ := Color(1, 1, 1)
	var at := func(x: float, y: float, z: float) -> Vector3: return _o + _x * x + _y * y + _z * z
	_tube(rope, at.call(x0, -0.1, 0.125), at.call(x1, -0.1, 0.125), 0.032, tan_)
	var mid: Vector3 = at.call((x0 + x1) / 2.0, -deep, 0.05)
	var truss := w >= 7.0 and _ray(mid, mid - Vector3.UP * 3.4).is_empty()
	var sag := func(f: float) -> float: return -deep - (0.95 * (1.0 - pow(2.0 * f - 1.0, 2.0)) if truss else 0.0)
	for i in n + 1:
		var f := float(i) / n
		var x := clampf(x0 + w * f, x0 + 0.07, x1 - 0.07)
		_flat(_rect(x - 0.06, minf(sag.call(f), -deep) - 0.1, x + 0.06, -0.06), 0.0, 0.1, _shade(0.8, 1.0))   # post, below the deck
		var post := _mat
		_mat = rope
		_flat(_rect(x - 0.075, -0.17, x + 0.075, -0.05), 0.0, 0.14, _shade(0.75, 0.95))   # lashing
		_mat = post
	for i in n:
		var a := x0 + w * i / n
		var b := x0 + w * (i + 1) / n
		if truss:
			var fa: float = sag.call(float(i) / n)
			var fb: float = sag.call(float(i + 1) / n)
			_flat(_bar(Vector2(a, fa), Vector2(b, fb), 0.11), 0.0, 0.075, _shade(0.85, 1.0))
			var down := i < n / 2.0
			_tube(rope, at.call(a, -deep if down else fa, 0.05), at.call(b, fb if down else -deep, 0.05), 0.022, tan_)
		else:
			var last: Vector3 = at.call(a, -0.12, 0.12)
			for k in range(1, 6):
				var t := k / 5.0
				var q: Vector3 = at.call(lerpf(a, b, t), -0.12 - (deep + 0.05) * 4.0 * t * (1.0 - t), 0.12)
				_tube(rope, last, q, 0.022, tan_)
				last = q


## Cross joists and two long beams under a narrow deck, where there is headroom.
func _underside(c: Vector3, up: Vector3, along: Vector3, across: Vector3, ln: float, wide: float) -> void:
	var vigas: bool = _kind == "stone" and _style.get("vigas", false)
	var mat := _slot("wood") if vigas else _mat
	var n := maxi(1, int(round(ln / (1.3 if vigas else 1.0))))
	var ok: Array = []
	for i in n:
		var p := c + along * (ln * ((i + 0.5) / n - 0.5))
		var clear := true
		for s: float in [-0.42, 0.42]:
			var q := p + across * (wide * s) - up * 0.02
			clear = clear and _ray(q, q - Vector3.UP * 2.35).is_empty()
		ok.append(clear)
		if clear:
			if vigas:   # round log ends poking out both sides
				_tube(mat, p - across * (wide / 2.0 + 0.16) - up * 0.05, p + across * (wide / 2.0 + 0.16) - up * 0.05, 0.085, _shade(0.8, 1.05), true)
			else:
				_block(mat, p - up * 0.05, along * 0.1, up * 0.12, across * (wide - 0.02), _shade(0.65, 0.8))
	if vigas:
		return
	for r in _runs(ok, ln):
		for s: float in [-1.0, 1.0]:
			var m: Vector3 = c + along * ((r[0] + r[1]) / 2.0 - ln / 2.0) + across * (s * wide * 0.27) - up * 0.075
			_block(mat, m, along * (r[1] - r[0]), up * 0.17, across * 0.12, Color(0.85, 0.85, 0.85))


# ------------------------------------------------------------------------ geometry

func _ray(from: Vector3, to: Vector3, inside := false) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	q.hit_back_faces = true
	q.hit_from_inside = inside
	return _space.intersect_ray(q)


func _rect(x0: float, y0: float, x1: float, y1: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)])


func _bar(a: Vector2, b: Vector2, w: float) -> PackedVector2Array:
	var n := (b - a).normalized().orthogonal() * (w / 2.0)
	return PackedVector2Array([a - n, b - n, b + n, a + n])


func _clip(poly: PackedVector2Array, to: PackedVector2Array, d0: float, d1: float, col: Color) -> void:
	for p in Geometry2D.intersect_polygons(poly, to):
		_flat(p, d0, d1, col)


## A flat convex shape in the current frame, pushed out from depth d0 to d1 (no back face).
func _flat(poly: PackedVector2Array, d0: float, d1: float, col: Color) -> void:
	var n := poly.size()
	if n < 3:
		return
	var mid := Vector2.ZERO
	var f: Array[Vector3] = []
	var b: Array[Vector3] = []
	for p in poly:
		mid += p / n
		f.append(_o + _x * p.x + _y * p.y + _z * d1)
		b.append(_o + _x * p.x + _y * p.y + _z * d0)
	for i in range(1, n - 1):
		_tri(_mat, f[0], f[i], f[i + 1], _z, col)
	for i in n:
		var j := (i + 1) % n
		var e := poly[j] - poly[i]
		if e.length() < 0.002:
			continue
		var o2 := e.orthogonal().normalized()
		if o2.dot((poly[i] + poly[j]) / 2.0 - mid) < 0.0:
			o2 = -o2
		var nn := _x * o2.x + _y * o2.y
		_tri(_mat, f[i], f[j], b[j], nn, col)
		_tri(_mat, f[i], b[j], b[i], nn, col)


## A box from its middle and its three full edge vectors.
func _block(mat: Material, c: Vector3, u: Vector3, v: Vector3, w: Vector3, col: Color) -> void:
	for f in [[u, v, w], [-u, v, w], [v, u, w], [-v, u, w], [w, u, v], [-w, u, v]]:
		var o: Vector3 = c + f[0] / 2.0
		var a: Vector3 = f[1] / 2.0
		var b: Vector3 = f[2] / 2.0
		var n: Vector3 = (f[0] as Vector3).normalized()
		_tri(mat, o - a - b, o + a - b, o + a + b, n, col)
		_tri(mat, o - a - b, o + a + b, o - a + b, n, col)


func _tube(mat: Material, a: Vector3, b: Vector3, r: float, col: Color, caps := false) -> void:
	var y := (b - a).normalized()
	var x := y.cross(Vector3.UP if absf(y.y) < 0.9 else Vector3.RIGHT).normalized()
	var z := x.cross(y)
	var sides := 8 if caps else 5
	for i in sides:
		var n0 := x * cos(TAU * i / sides) + z * sin(TAU * i / sides)
		var n1 := x * cos(TAU * (i + 1) / sides) + z * sin(TAU * (i + 1) / sides)
		_tri(mat, a + n0 * r, b + n0 * r, b + n1 * r, n0, col, n0, n1)
		_tri(mat, a + n0 * r, b + n1 * r, a + n1 * r, n0, col, n1, n1)
		if caps:
			_tri(mat, a, a + n0 * r, a + n1 * r, -y, col)
			_tri(mat, b, b + n0 * r, b + n1 * r, y, col)


## One triangle facing n, whichever way round its corners come.
func _tri(mat: Material, a: Vector3, b: Vector3, c: Vector3, n: Vector3, col: Color, nb := Vector3.ZERO, nc := Vector3.ZERO) -> void:
	if not _bufs.has(mat):
		_bufs[mat] = [[], [], []]
	var buf: Array = _bufs[mat]
	var n2 := n if nb == Vector3.ZERO else nb
	var n3 := n if nc == Vector3.ZERO else nc
	if (b - a).cross(c - a).dot(n) > 0.0:   # Godot draws clockwise triangles
		buf[0].append_array([a, c, b])
		buf[1].append_array([n, n3, n2])
	else:
		buf[0].append_array([a, b, c])
		buf[1].append_array([n, n2, n3])
	var half := Color(col.r * 0.5, col.g * 0.5, col.b * 0.5)   # mesh colours stop at 1, tints go to 2
	buf[2].append_array([half, half, half])
	tris += 1


func _finish(map: Node3D) -> void:
	for mat in _bufs:
		var buf: Array = _bufs[mat]
		var inv := map.global_transform.affine_inverse()
		var verts := PackedVector3Array(buf[0])
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = inv * verts
		arr[Mesh.ARRAY_NORMAL] = PackedVector3Array(buf[1])
		arr[Mesh.ARRAY_COLOR] = PackedColorArray(buf[2])
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(0, mat)
		var mi := MeshInstance3D.new()
		mi.name = "RampTrim"
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		map.add_child(mi)
	_bufs.clear()
