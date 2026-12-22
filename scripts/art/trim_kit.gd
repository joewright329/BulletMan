extends Node
## Wall trim kit (visual audit fix 6, Joe approved 2026-12-19): edges, skirting, ceiling
## mouldings, corner posts, door heads, wall caps, column bases and pipe runs, so walls stop
## reading as flat boxes. Added to every map by Maps.build, like the lighting pass.
##
## It looks at the map once it is built: every visible box drawn with a photo surface
## (real_world shader) that is shaped like a wall or a column gets trim, placed by physics
## rays against the map's own collision (floor under each stretch of wall, ceiling over it,
## open wall ends, openings under door heads). Nothing here collides, so routes, cover,
## jumps and bots are untouched. All trim is merged into one mesh per material.

const RM := preload("res://scripts/art/real_mat.gd")
const RealShader := preload("res://shaders/real_world.gdshader")

## Per map style. trim: [kit, texture, metres]; pipe: [kit, texture, metres] or empty.
## skirt/crown/cap: heights in metres (0 = none). posts: wrap open wall ends and door jambs.
## rail: a dado or picture rail at this height above the floor (0 = none).
## pipes: share of long, tall wall faces that get a pipe run. tray: cable trays not pipes.
const STYLE := {
	"desert": {"pil_every": 0.0, "trim": ["desert", "slabs", 1.9], "tint": Color(0.95, 0.84, 0.72), "skirt": 0.0, "crown": 0.0, "cap": 0.0, "posts": false, "pipes": 0.0},
	"rainforest": {"pil_w": 0.5, "pil_d": 0.12, "pil_every": 4.5, "trim": ["trim", "tr_temple", 0.9], "skirt": 0.3, "crown": 0.0, "cap": 0.14, "posts": true, "pipes": 0.0},
	"casino": {"pil_w": 0.12, "pil_d": 0.05, "pil_every": 3.5, "trim": ["casino", "brass", 0.8], "skirt": 0.12, "crown": 0.1, "cap": 0.06, "posts": true, "rail": 1.05, "pipes": 0.0},
	"haunted_house": {"pil_every": 0.0, "trim": ["haunted_house", "moulding", 1.1], "skirt": 0.2, "crown": 0.18, "cap": 0.08, "posts": true, "pipes": 0.0},
	"office": {"pil_w": 0.4, "pil_d": 0.08, "pil_every": 6.0, "trim": ["office", "wall", 1.5], "tint": Color(0.62, 0.64, 0.66), "skirt": 0.12, "crown": 0.06, "cap": 0.05, "posts": true,
		"pipe": ["trim", "tr_galv", 0.5], "pipes": 0.3},
	"wet_market": {"pil_w": 0.3, "pil_d": 0.08, "pil_every": 0.0, "trim": ["wet_market", "wood", 1.6], "tint": Color(1.25, 0.8, 0.6), "skirt": 0.15, "crown": 0.0, "cap": 0.08, "posts": true,
		"pipe": ["trim", "tr_galv", 0.5], "pipes": 0.25},
	"space": {"pil_w": 0.3, "pil_d": 0.08, "pil_every": 3.0, "trim": ["space", "dark", 2.0], "tint": Color(1.3, 1.31, 1.34), "skirt": 0.18, "crown": 0.14, "cap": 0.08, "posts": true,
		"pipe": ["trim", "tr_alu", 0.5], "pipes": 0.4},
	"data_centre": {"pil_w": 0.3, "pil_d": 0.06, "pil_every": 5.0, "trim": ["data_centre", "dc_plate", 2.4], "tint": Color(1.25, 1.28, 1.3), "skirt": 0.1, "crown": 0.08, "cap": 0.06, "posts": true,
		"pipe": ["trim", "tr_galv", 0.5], "pipes": 0.45, "tray": true},
	"underwater": {"pil_w": 0.25, "pil_d": 0.1, "pil_every": 2.5, "trim": ["trim", "tr_ruststeel", 0.7], "skirt": 0.2, "crown": 0.18, "cap": 0.1, "posts": true,
		"pipe": ["trim", "tr_ruststeel", 0.6], "pipes": 0.5, "pipe_r": 0.09},
	"steel_mill": {"pil_w": 0.35, "pil_d": 0.12, "pil_every": 5.0, "trim": ["steel_mill", "plate", 1.6], "tint": Color(0.72, 0.75, 0.8), "skirt": 0.25, "crown": 0.12, "cap": 0.1, "posts": true,
		"pipe": ["trim", "tr_ruststeel", 0.6], "pipes": 0.4, "pipe_r": 0.08},
	"mine": {"pil_w": 0.26, "pil_d": 0.24, "pil_every": 3.0, "trim": ["mine", "timber", 1.2], "skirt": 0.0, "crown": 0.0, "cap": 0.1, "posts": true,
		"pipe": ["trim", "tr_ruststeel", 0.5], "pipes": 0.0, "pipe_r": 0.05},
	"antarctica": {"pil_w": 0.12, "pil_d": 0.05, "pil_every": 3.0, "trim": ["trim", "tr_galv", 0.6], "skirt": 0.15, "crown": 0.1, "cap": 0.08, "posts": true,
		"pipe": ["trim", "tr_galv", 0.5], "pipes": 0.3},
	"beach": {"pil_w": 0.12, "pil_d": 0.05, "pil_every": 0.0, "trim": ["trim", "tr_paintwood", 0.8], "skirt": 0.18, "crown": 0.0, "cap": 0.1, "posts": true, "pipes": 0.0},
}

const PROUD := 0.05      # how far skirting and mouldings stand off the wall
const SAMPLE := 0.8       # metres between floor and ceiling probes along a wall

var map_id := ""
var _st := {}             # material -> SurfaceTool
var _space: PhysicsDirectSpaceState3D
var _style := {}
var _trim: Material
var _pipe: Material
var _rng := RandomNumberGenerator.new()
var _box := BoxMesh.new()
var _cyl := CylinderMesh.new()
var count := 0            # trim pieces placed (for tests)


static func attach(map: Node3D, id: String) -> void:
	if not STYLE.has(id):
		return
	var t: Node = load("res://scripts/art/trim_kit.gd").new()
	t.name = "TrimKit"
	t.map_id = id
	map.add_child(t)


func _ready() -> void:
	if OS.get_cmdline_user_args().has("--no-trim"):
		return
	if DisplayServer.get_name() == "headless" and not OS.get_cmdline_user_args().has("--trim"):
		return   # dedicated host and bot tests: looks only, nothing to see
	for i in 4:   # let the map, its set pieces and its CSG collision finish building
		await get_tree().physics_frame
	_style = STYLE[map_id]
	_rng.seed = hash(map_id)
	var t: Array = _style.trim
	_trim = RM.surface(t[0], t[1], t[2], {"grime": 0.45, "macro": 0.15, "tint": _style.get("tint", Color.WHITE)})
	if _style.has("pipe"):
		var p: Array = _style.pipe
		_pipe = RM.surface(p[0], p[1], p[2], {"grime": 0.5, "macro": 0.1, "roughness": 0.55})
	_cyl.radial_segments = 10
	_cyl.rings = 1
	_space = (get_parent() as Node3D).get_world_3d().direct_space_state
	var boxes := get_parent().find_children("*", "CSGBox3D", true, false)
	for n in boxes:
		var b := n as CSGBox3D
		if _wants_trim(b):
			_trim_box(b)
	_finish()


func _wants_trim(b: CSGBox3D) -> bool:
	if not b.is_visible_in_tree() or not b.use_collision:
		return false
	if b.get_parent() is CSGShape3D:
		return false
	for c in b.get_children():
		if c is CSGShape3D:
			return false
	var m := b.material as ShaderMaterial
	if m == null or m.shader != RealShader:
		return false
	var bas := b.global_transform.basis
	return absf(bas.y.normalized().y) > 0.995   # upright boxes only


func _trim_box(b: CSGBox3D) -> void:
	var g := b.global_transform
	var ax := g.basis.x.normalized()
	var az := g.basis.z.normalized()
	var wx := b.size.x * g.basis.x.length()
	var wz := b.size.z * g.basis.z.length()
	var h := b.size.y * g.basis.y.length()
	var c := g.origin
	var ybot := c.y - h / 2.0
	var ytop := c.y + h / 2.0
	if wx <= 1.4 and wz <= 1.4 and h >= 2.0:
		_column(b, c, ax, az, wx, wz, ybot, ytop)
		return
	var thin := minf(wx, wz)
	var long := maxf(wx, wz)
	if thin > 1.2 or long < 0.8 or h < 0.3:
		return
	var L := ax if wx >= wz else az
	var N := az if wx >= wz else ax
	if h < 1.4:
		# low boxes are cover and furniture: only door heads (open space under) get trim
		var below := _ray(c - Vector3.UP * (h / 2.0 + 0.02), c - Vector3.UP * (h / 2.0 + 4.0))
		if not below.is_empty() and ybot - below.position.y >= 1.6:
			_add_box(_trim, c - Vector3.UP * (h / 2.0 + 0.035), L * long + N * (thin + 0.07) + Vector3.UP * 0.07, L, N)
		return
	var any_ceiling := false
	var floor_y := ybot
	for s in [-1.0, 1.0]:
		var n: Vector3 = N * s
		var r := _face(b, c, L, n, thin, long, ybot, ytop)
		any_ceiling = any_ceiling or r.ceiling
		if r.has("floor"):
			floor_y = r.floor
	# cap on open wall tops
	if not any_ceiling and _style.cap > 0.0 and h >= 1.4 and long >= 2.5 and _top_open(b, c, ytop):
		_add_box(_trim, c + Vector3.UP * (h / 2.0 + _style.cap / 2.0 - 0.03), L * (long + 0.06) + N * (thin + 0.08) + Vector3.UP * _style.cap, L, N)
	# door heads: a wall-like box with open space under it
	var under := _ray(c - Vector3.UP * (h / 2.0 + 0.02), c - Vector3.UP * (h / 2.0 + 4.0))
	if h < 2.6 and not under.is_empty() and ybot - under.position.y >= 1.6:
		_add_box(_trim, c - Vector3.UP * (h / 2.0 + 0.035), L * long + N * (thin + 0.07) + Vector3.UP * 0.07, L, N)
		return
	# posts on open ends (corners and door jambs)
	if _style.posts and h >= 1.6:
		for e in [-1.0, 1.0]:
			var q: Vector3 = c + L * e * (long / 2.0)
			if _end_open(b, q, L * e, ybot, h):
				var bot := maxf(floor_y, ybot)
				var top := ytop
				var up := _ray(Vector3(q.x, bot + 1.0, q.z) + L * e * 0.08, Vector3(q.x, ytop + 0.5, q.z) + L * e * 0.08)
				if not up.is_empty() and up.normal.y < -0.7:
					top = minf(top, up.position.y)
				var ph := top - bot
				if ph > 0.5:
					_add_box(_trim, Vector3(q.x, bot + ph / 2.0, q.z) - L * e * 0.04, L * 0.16 + N * (thin + 0.09) + Vector3.UP * ph, L, N)


## Skirting, rail, crown and pipes along one face. Returns {ceiling: bool, floor: y}.
func _face(b: CSGBox3D, c: Vector3, L: Vector3, n: Vector3, thin: float, long: float, ybot: float, ytop: float) -> Dictionary:
	var out := {"ceiling": false}
	var steps := maxi(1, int(round((long - 0.3) / SAMPLE)))
	var floors: Array = []
	var ceils: Array = []
	for i in steps:
		var t := -long / 2.0 + long * (float(i) + 0.5) / float(steps)
		var p := c + L * t + n * (thin / 2.0 + 0.12)
		var f = null
		var hit := _ray(Vector3(p.x, ybot + minf(ytop - ybot - 0.05, 1.2), p.z), Vector3(p.x, ybot - 1.0, p.z))
		if not hit.is_empty() and hit.normal.y > 0.7 and hit.position.y >= ybot - 0.05 and hit.position.y < ytop - 0.3:
			f = hit.position.y
		floors.append(f)
		var cl = null
		var from_y: float = (f if f != null else ybot) + 1.2
		if from_y < ytop:
			var up := _ray(Vector3(p.x, from_y, p.z), Vector3(p.x, ytop + 0.4, p.z))
			if not up.is_empty() and up.normal.y < -0.7:
				cl = up.position.y
		ceils.append(cl)
	var step_len := long / float(steps)
	var face_off := thin / 2.0 + PROUD / 2.0
	# skirting (and rail) on each run of samples over the same floor
	for run in _runs(floors):
		var a: float = -long / 2.0 + step_len * run[0]
		var z: float = -long / 2.0 + step_len * (run[1] + 1)
		var fy: float = run[2]
		out.floor = fy
		var mid := c + L * ((a + z) / 2.0) + n * face_off
		if _style.skirt > 0.0:
			_add_box(_trim, Vector3(mid.x, fy + _style.skirt * 0.6, mid.z), L * (z - a) + n * PROUD + Vector3.UP * _style.skirt * 1.2, L, n)
			_add_box(_trim, Vector3(mid.x, fy + _style.skirt * 1.2 + 0.02, mid.z) + n * 0.005, L * (z - a) + n * (PROUD * 0.6) + Vector3.UP * 0.04, L, n)
		var top_y := ytop
		if ceils[run[0]] != null:
			top_y = ceils[run[0]]
		_pilasters(b, c, L, n, thin, a, z, fy, top_y)
		var rail: float = _style.get("rail", 0.0)
		if rail > 0.0 and fy + rail + 0.3 < ytop:
			_add_box(_trim, Vector3(mid.x, fy + rail, mid.z) + n * 0.01, L * (z - a) + n * (PROUD + 0.02) + Vector3.UP * 0.05, L, n)
	# crown under each run of ceiling
	for run in _runs(ceils):
		out.ceiling = true
		var a: float = -long / 2.0 + step_len * run[0]
		var z: float = -long / 2.0 + step_len * (run[1] + 1)
		var cy: float = run[2]
		var mid := c + L * ((a + z) / 2.0) + n * face_off
		if _style.crown > 0.0:
			_add_box(_trim, Vector3(mid.x, cy - _style.crown / 2.0, mid.z), L * (z - a) + n * PROUD + Vector3.UP * _style.crown, L, n)
			_add_box(_trim, Vector3(mid.x, cy - _style.crown * 0.25, mid.z) + n * PROUD * 0.6, L * (z - a) + n * PROUD * 0.8 + Vector3.UP * _style.crown * 0.5, L, n)
		# pipe run high on long faces
		if _pipe != null and z - a >= 4.0 and _rng.randf() < _style.pipes:
			_pipe_run(b, c, L, n, thin, a, z, cy, _floor_for(floors, run))
	# open-air walls can carry pipes too (industrial maps), just under the top
	if not out.ceiling and _pipe != null and ytop - ybot >= 3.0 and long >= 5.0 and _rng.randf() < _style.pipes * 0.5:
		_pipe_run(b, c, L, n, thin, -long / 2.0 + 0.3, long / 2.0 - 0.3, ytop - 0.2, out.get("floor", ybot))
	return out


## Vertical strips every few metres and a band across tall walls, so big faces stop
## reading as one flat tiled sheet.
func _pilasters(b: CSGBox3D, c: Vector3, L: Vector3, n: Vector3, thin: float, a: float, z: float, fy: float, top_y: float) -> void:
	var w: float = _style.get("pil_w", 0.22)
	var d: float = _style.get("pil_d", 0.07)
	var every: float = _style.get("pil_every", 4.0)
	var ph := top_y - fy
	if every <= 0.0 or ph < 2.2:
		return
	var span := z - a
	if span >= every * 1.4:
		var k := int(floor(span / every))
		for i in range(1, k + 1):
			var t := a + span * float(i) / float(k + 1)
			var p := c + L * t + n * (thin / 2.0 + 0.1)
			p.y = fy + ph * 0.5
			var back := _ray(p, p - n * 0.3)
			if back.is_empty() or back.collider != b:
				continue
			var q := c + L * t + n * (thin / 2.0 + d / 2.0)
			_add_box(_trim, Vector3(q.x, fy + ph / 2.0, q.z), L * w + n * d + Vector3.UP * ph, L, n)
	# string course on tall faces
	if ph >= 4.4:
		var by := fy + minf(3.0, ph * 0.55)
		var mid := c + L * ((a + z) / 2.0) + n * (thin / 2.0 + d * 0.4)
		_add_box(_trim, Vector3(mid.x, by, mid.z), L * span + n * (d * 0.8) + Vector3.UP * 0.12, L, n)


func _floor_for(floors: Array, run: Array) -> float:
	for i in range(run[0], run[1] + 1):
		if floors[i] != null:
			return floors[i]
	return run[2] - 3.0


## Runs of consecutive samples with the same height: [first, last, y].
func _runs(vals: Array) -> Array:
	var out := []
	var i := 0
	while i < vals.size():
		if vals[i] == null:
			i += 1
			continue
		var j := i
		while j + 1 < vals.size() and vals[j + 1] != null and absf(vals[j + 1] - vals[i]) < 0.06:
			j += 1
		out.append([i, j, vals[i]])
		i = j + 1
	return out


func _pipe_run(b: CSGBox3D, c: Vector3, L: Vector3, n: Vector3, thin: float, a: float, z: float, top: float, floor_y: float) -> void:
	var tray: bool = _style.get("tray", false)
	var r: float = _style.get("pipe_r", 0.06)
	var lines := 1 if tray else (1 + int(_rng.randf() < 0.5))
	var y0 := top - 0.32
	if y0 - floor_y < 2.4:
		return   # too low: would sit at head height
	# keep to stretches where the wall is really there and the space in front is clear
	var ok: Array = []
	var t := a + 0.25
	while t <= z - 0.25:
		var p := c + L * t + n * (thin / 2.0 + 0.16)
		p.y = y0
		var back := _ray(p, p - n * 0.3)
		var clear := _ray(p - n * 0.1, p + n * 0.25)
		ok.append(not back.is_empty() and back.collider == b and clear.is_empty())
		t += 0.5
	var i := 0
	while i < ok.size():
		if not ok[i]:
			i += 1
			continue
		var j := i
		while j + 1 < ok.size() and ok[j + 1]:
			j += 1
		var s0 := a + 0.25 + 0.5 * i - 0.25
		var s1 := a + 0.25 + 0.5 * j + 0.25
		if s1 - s0 >= 2.0:
			for k in lines:
				var off := thin / 2.0 + 0.1 + r + k * (r * 2.0 + 0.05)
				var y := y0 - k * 0.04
				var mid := c + L * ((s0 + s1) / 2.0) + n * off
				mid.y = y
				if tray:
					_add_box(_pipe, mid, L * (s1 - s0) + n * 0.32 + Vector3.UP * 0.05, L, n)
					_add_box(_pipe, mid + n * 0.15 + Vector3.UP * 0.05, L * (s1 - s0) + n * 0.02 + Vector3.UP * 0.1, L, n)
				else:
					_add_cyl(_pipe, mid, L, r, s1 - s0)
			# brackets back to the wall
			var bt := s0 + 0.3
			while bt < s1:
				var bp := c + L * bt + n * (thin / 2.0 + 0.1)
				bp.y = y0 + (0.0 if tray else r + 0.02)
				_add_box(_pipe, bp, L * 0.05 + n * 0.2 + Vector3.UP * 0.03, L, n)
				bt += 1.6
			# sometimes the pipe drops to the floor at one end
			if not tray and _rng.randf() < 0.45 and y0 - floor_y > 1.0:
				var e := s0 + 0.15 if _rng.randf() < 0.5 else s1 - 0.15
				var dp := c + L * e + n * (thin / 2.0 + 0.1 + r)
				var dh := y0 - floor_y - 0.25
				dp.y = floor_y + 0.25 + dh / 2.0
				_add_cyl(_pipe, dp, Vector3.UP, r * 0.85, dh)
		i = j + 1


func _column(b: CSGBox3D, c: Vector3, ax: Vector3, az: Vector3, wx: float, wz: float, ybot: float, ytop: float) -> void:
	var down := _ray(c + Vector3.UP * (-(ytop - ybot) / 2.0 + 1.0) + ax * (wx / 2.0 + 0.1), c + Vector3.UP * (-(ytop - ybot) / 2.0 - 1.0) + ax * (wx / 2.0 + 0.1))
	if not down.is_empty() and down.normal.y > 0.7:
		var fy: float = down.position.y
		var bh: float = maxf(_style.skirt * 1.3, 0.18)
		_add_box(_trim, Vector3(c.x, fy + bh / 2.0, c.z), ax * (wx + 0.12) + az * (wz + 0.12) + Vector3.UP * bh, ax, az)
	var up := _ray(c + ax * (wx / 2.0 + 0.1), c + Vector3.UP * ((ytop - ybot) / 2.0 + 0.4) + ax * (wx / 2.0 + 0.1))
	if not up.is_empty() and up.normal.y < -0.7:
		var cy: float = up.position.y
		var ch: float = maxf(_style.crown, 0.14)
		_add_box(_trim, Vector3(c.x, cy - ch / 2.0, c.z), ax * (wx + 0.1) + az * (wz + 0.1) + Vector3.UP * ch, ax, az)
	elif _style.cap > 0.0 and _top_open(b, c, ytop):
		_add_box(_trim, Vector3(c.x, ytop + _style.cap / 2.0 - 0.03, c.z), ax * (wx + 0.1) + az * (wz + 0.1) + Vector3.UP * _style.cap, ax, az)


func _top_open(b: CSGBox3D, c: Vector3, ytop: float) -> bool:
	var hit := _ray(Vector3(c.x, ytop + 2.0, c.z), Vector3(c.x, ytop - 0.1, c.z))
	return not hit.is_empty() and hit.collider == b and absf(hit.position.y - ytop) < 0.05


func _end_open(b: CSGBox3D, q: Vector3, out: Vector3, ybot: float, h: float) -> bool:
	for fy in [0.35, 0.75]:
		var p := Vector3(q.x, ybot + h * fy, q.z)
		var hit := _ray(p + out * 0.4, p - out * 0.05)
		if hit.is_empty() or hit.collider != b or hit.position.distance_to(p) > 0.03:
			return false
	return true


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	q.hit_back_faces = true
	return _space.intersect_ray(q)


## A box of size given as world vectors along u (length), v (depth) and up.
func _add_box(mat: Material, centre: Vector3, size_vec: Vector3, u: Vector3, v: Vector3) -> void:
	var su := absf(size_vec.dot(u))
	var sv := absf(size_vec.dot(v))
	var sy := absf(size_vec.y)
	var basis := Basis(u * su, Vector3.UP * sy, v * sv)
	if basis.determinant() < 0.0:   # a mirrored box comes out inside-out; it is symmetric, so turn it back
		basis.x = -basis.x
	_append(mat, _box, Transform3D(basis, centre))


func _add_cyl(mat: Material, centre: Vector3, axis: Vector3, r: float, length: float) -> void:
	var y := axis.normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	var z := x.cross(y).normalized()
	# CylinderMesh is 2 m tall with radius 0.5 by default
	var basis := Basis(x * (r / 0.5), y * (length / 2.0), z * (r / 0.5))
	_append(mat, _cyl, Transform3D(basis, centre))


func _append(mat: Material, mesh: Mesh, xf: Transform3D) -> void:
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
		mi.name = "Trim"
		mi.mesh = st.commit()
		mi.material_override = mat
		get_parent().add_child(mi)
	if OS.get_cmdline_user_args().has("--trim"):
		print("TRIM %s pieces=%d" % [map_id, count])
