extends Node
## Desert Ruins, graphics swarm (2026-12-22). Looks only: every solid block keeps its
## collision exactly as it was; only what is drawn changes.
##   - ruins: each plain stone box is redrawn as weathered masonry: chipped edges, pillars
##     stacked from separate worn blocks with broken heads, the outer wall crumbled in steps.
##     Stone is only ever taken away from inside the old box, never added outside it.
##   - sand drifts and fallen stones along the foot of walls (low, no collision)
##   - the far mesas, the great tower, the boulders and the carved head get real rock
##   - broken columns standing in the sand beyond the wall
##   - worn paving under the train platform's painted lines
## Skipped on servers. --no-detail turns it off for "before" shots.

const RM := preload("res://scripts/art/real_mat.gd")
const RealShader := preload("res://shaders/real_world.gdshader")
const CliffShader := preload("res://shaders/desert_cliff.gdshader")
const CELL := 42.0
const EDGE := 38.0          # past this the ground is the outer wall: nobody stands on it

var _map: Node3D
var _space: PhysicsDirectSpaceState3D
var _rng := RandomNumberGenerator.new()
var _noise := FastNoiseLite.new()
var _bufs := {}             # [material, cell, shadow] -> arrays
var _keep_clear: Array[Vector3] = []   # pickups, pads, teleporters
var _tris := 0


static func attach(map: Node3D) -> void:
	var args := OS.get_cmdline_user_args()   # --detail: build it headless too, for checks
	if (DisplayServer.get_name() == "headless" and not args.has("--detail")) or args.has("--no-detail"):
		return
	var n: Node = load("res://scripts/art/detail/desert.gd").new()
	n.name = "MapDetail"
	map.add_child(n)


func _ready() -> void:
	_map = get_parent() as Node3D
	for i in 10:   # after the kits and the z-fight fix, before StaticBatch merges the boxes
		await get_tree().physics_frame
	if not is_instance_valid(_map):
		return
	_space = _map.get_world_3d().direct_space_state
	_rng.seed = 4107
	_noise.seed = 91
	_noise.frequency = 1.0
	_noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	var t0 := Time.get_ticks_msec()
	_find_clear()
	_rock_props()
	var feet: Array[CSGBox3D] = []
	for n in _map.find_children("*", "CSGBox3D", true, false):
		var b := n as CSGBox3D
		if not b.is_root_shape() or not b.use_collision or not _is_stone(b.material):
			continue
		var g := b.global_transform
		if g.basis.y.normalized().y > 0.99 and g.origin.y - b.size.y / 2.0 < 0.06 and b.size.y >= 1.0:
			feet.append(b)   # hidden ones too: the sandbag walls stand on them
		if b.is_visible_in_tree() and b.layers != 0:
			_weather(b)
	for b in feet:
		_foot(b)
	_colonnade()
	_platform()
	_false_door(Vector3(-24.9, 0, 11.2), Vector3(0, 0, -1))   # blank back wall of the west room
	_false_door(Vector3(19.2, 0, -16.6), Vector3(-1, 0, 0))   # and its twin on the east room
	_finish()
	if OS.has_environment("DETAIL_DEBUG"):
		print("DETAIL desert ms=%d" % (Time.get_ticks_msec() - t0))


func _is_stone(m: Material) -> bool:
	return m == _map.get("stone") or m == _map.get("dark") or m == _map.get("block") or m == _map.get("brick") or m == _map.get("accent")


func _find_clear() -> void:
	for h in _map.find_children("Pickups", "", true, false):
		for c in h.get_children():
			if c is Node3D:
				_keep_clear.append((c as Node3D).global_position)
	var fixed: Dictionary = (_map.get_script() as GDScript).get_script_constant_map()
	for list: Array in [fixed["JUMP_PADS"], fixed["TELEPORTERS"]]:
		for pair: Array in list:
			for p: Vector3 in pair:
				_keep_clear.append(p)
	for p: Vector3 in fixed["FLAG_BASES"]:
		_keep_clear.append(p)


# ------------------------------------------------------------------- weathered boxes

func _weather(b: CSGBox3D) -> void:
	var g := b.global_transform
	var s := b.size
	var c := g.origin
	var upright := g.basis.y.normalized().y > 0.99
	var on_ground := upright and s.y >= 1.0   # stands on something: no gap chipped under it
	var outer := upright and maxf(absf(c.x), absf(c.z)) > EDGE
	var mat := b.material
	if upright and s.x < 1.7 and s.z < 1.7 and s.y > 4.0:
		_pillar(g, s, mat, on_ground)
	elif outer:
		_block(g, s, mat, {"chip": 0.2, "drop": minf(s.y * 0.5, 0.95), "ground": true})
	elif s.y < 1.0 or s.y < 1.3 and minf(s.x, s.z) < 0.8:   # roofs, bridges, waist-high cover: a light touch
		_block(g, s, mat, {"chip": 0.075, "ground": on_ground})
	else:
		_block(g, s, mat, {"chip": 0.13, "ground": on_ground})
	b.layers = 0   # still solid, just not drawn (as StaticBatch does)
	b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.gi_mode = GeometryInstance3D.GI_MODE_DISABLED


## Separate courses of cut stone, each a little out of line, narrowing toward a broken head.
func _pillar(g: Transform3D, s: Vector3, mat: Material, on_ground: bool) -> void:
	var y := -s.y / 2.0
	var top := s.y / 2.0
	var k := 0
	while y < top - 0.05:
		var ch := _rng.randf_range(0.55, 0.95)
		if top - y - ch < 0.5:
			ch = top - y
		var last := y + ch >= top - 0.01
		var f := (y + s.y / 2.0) / s.y
		var inset := 0.015 + f * 0.05 + _rng.randf_range(0.0, 0.045)
		var size := Vector3(s.x - inset * 2.0, ch, s.z - inset * 2.0)
		var slack := inset * 0.6
		var at := Vector3(_rng.randf_range(-slack, slack), y + ch / 2.0, _rng.randf_range(-slack, slack))
		var turn := Basis(Vector3.UP, deg_to_rad(_rng.randf_range(-1.6, 1.6)))
		_block(g * Transform3D(turn, at), size, mat, {"chip": 0.085, "drop": ch * 0.75 if last else 0.0,
			"ground": on_ground and k == 0, "fine": true})
		y += ch
		k += 1


## One box of stone with its edges knocked about. opts: chip (metres off the edges),
## drop (metres off the top, in broken steps), ground (leave the bottom alone).
func _block(g: Transform3D, s: Vector3, mat: Material, opts: Dictionary) -> void:
	var h := s / 2.0
	var chip: float = opts.get("chip", 0.1)
	var drop: float = opts.get("drop", 0.0)
	var ground: bool = opts.get("ground", false)
	var w := minf(maxf(chip * 1.25, 0.09), minf(h.x, minf(h.y, h.z)) * 0.8)
	var seed_v := g.origin * 0.71
	var step := 0.36 if opts.has("fine") or drop > 0.0 else 0.5
	var line := [_cuts(h.x, w, step), _cuts(h.y, w, step), _cuts(h.z, w, step)]
	var buf := _buf(mat, g.origin, true)
	for axis in 3:
		var ua := (axis + 1) % 3
		var va := (axis + 2) % 3
		var us: PackedFloat32Array = line[ua]
		var vs: PackedFloat32Array = line[va]
		for side: float in [-1.0, 1.0]:
			if axis == 1 and side < 0.0 and ground:
				continue
			var face := Vector3.ZERO
			face[axis] = side
			var pts: Array[Vector3] = []
			for v in vs:
				for u in us:
					var p := Vector3.ZERO
					p[axis] = side * h[axis]
					p[ua] = u
					p[va] = v
					pts.append(_worn(p, h, w, chip, drop, ground, seed_v))
			var nu := us.size()
			var nv := vs.size()
			var flat := drop <= 0.0 and nu > 4 and nv > 4   # the middle of a face is still flat: one fan does it
			if flat:
				var rim: Array[Vector3] = []
				for i in range(1, nu - 1):
					rim.append(pts[nu + i])
				for j in range(2, nv - 1):
					rim.append(pts[j * nu + nu - 2])
				for i in range(nu - 3, 0, -1):
					rim.append(pts[(nv - 2) * nu + i])
				for j in range(nv - 3, 1, -1):
					rim.append(pts[j * nu + 1])
				# off the exact middle: the shader works out which way the box is turned from each
				# corner's place against its normal, and the very middle can't tell it
				var hub := face * h[axis]
				hub[ua] = us[1] * 0.37
				hub[va] = vs[1] * 0.41
				for i in rim.size():
					_tri_box(buf, g, h, hub, rim[i], rim[(i + 1) % rim.size()], face)
			for j in nv - 1:
				for i in nu - 1:
					if flat and i > 0 and i < nu - 2 and j > 0 and j < nv - 2:
						continue
					var a := pts[j * nu + i]
					var b := pts[j * nu + i + 1]
					var c := pts[(j + 1) * nu + i + 1]
					var d := pts[(j + 1) * nu + i]
					if (i + j) % 2 == 0:
						_tri_box(buf, g, h, a, b, c, face)
						_tri_box(buf, g, h, a, c, d, face)
					else:
						_tri_box(buf, g, h, a, b, d, face)
						_tri_box(buf, g, h, b, c, d, face)


func _cuts(half: float, w: float, step: float) -> PackedFloat32Array:
	var out := PackedFloat32Array([-half, -half + w])
	var inner := (half - w) * 2.0
	var n := maxi(1, int(round(inner / step)))
	for i in range(1, n):
		out.append(-half + w + inner * i / n + 0.017)
	out.append(half - w)
	out.append(half)
	return out


## Where a point on the old box's surface ends up. Same answer for the same point whichever
## face asks, so faces never come apart.
func _worn(p: Vector3, h: Vector3, w: float, chip: float, drop: float, ground: bool, sd: Vector3) -> Vector3:
	var near := Vector3.ZERO   # 1 on that axis's face, 0 a chip's width inside it
	for a in 3:
		near[a] = clampf(1.0 - (h[a] - absf(p[a])) / w, 0.0, 1.0)
	if ground and p.y < 0.0:
		near.y = 0.0
	var q := p * 1.9 + sd
	var n := _noise.get_noise_3dv(q) * 0.5 + 0.5
	var n2 := _noise.get_noise_3dv(q * 2.7 + Vector3(9, 4, 2)) * 0.5 + 0.5
	var bite := chip * clampf(0.18 + 1.5 * pow(maxf(n - 0.28, 0.0) * 1.3, 1.5) + (n2 - 0.5) * 0.5, 0.08, 1.35)
	var r := p
	for a in 3:
		var other := maxf(near[(a + 1) % 3], near[(a + 2) % 3])
		r[a] -= signf(p[a]) * near[a] * other * bite * (0.7 + 0.6 * absf(n2 - n))
	if drop > 0.0:
		# broken off in block-high steps, with a ragged slope inside each step
		var t := Vector2(p.x + sd.x * 3.0, p.z + sd.z * 3.0)
		var d := clampf((_noise.get_noise_2dv(t * 0.55) * 0.5 + 0.5) * 1.7 - 0.5, 0.0, 1.0)
		d += (_noise.get_noise_2dv(t * 1.7 + Vector2(40, 0)) * 0.5) * 0.3
		var steps := maxf(2.0, roundf(drop / 0.22))
		d = clampf(lerpf(roundf(d * steps) / steps, d, 0.12), 0.0, 1.0)
		r.y = -h.y + (r.y + h.y) * (1.0 - d * drop / (h.y * 2.0))
	return r


## Corners carry what the real_world shader expects of a merged box (see static_batch.gd).
func _tri_box(buf: Array, g: Transform3D, h: Vector3, a: Vector3, b: Vector3, c: Vector3, face: Vector3) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-10:
		return
	n = n.normalized()
	if n.dot(face) < 0.0:
		n = -n
		var t := b
		b = c
		c = t
	var wn := (g.basis * n).normalized()
	var o := g.origin
	for p: Vector3 in [a, b, c]:
		buf[0].append(g * p)
		buf[1].append(wn)
		buf[2].append_array([p.x, p.y, p.z, 0.0])
		buf[3].append_array([h.x, h.y, h.z, 1.0])
		buf[4].append_array([n.x, n.y, n.z, 0.0])
		buf[5].append_array([o.x, o.y, o.z, 0.0])


# --------------------------------------------------------------- drifts and fallen stone

func _foot(b: CSGBox3D) -> void:
	var g := b.global_transform
	var outer := maxf(absf(g.origin.x), absf(g.origin.z)) > EDGE
	var ax := g.basis.x.normalized()
	var az := g.basis.z.normalized()
	for f in [[ax, az, b.size.x, b.size.z], [-ax, az, b.size.x, b.size.z], [az, ax, b.size.z, b.size.x], [-az, ax, b.size.z, b.size.x]]:
		var out: Vector3 = f[0]
		var along: Vector3 = f[1]
		var ln: float = f[3]
		var base := Vector3(g.origin.x, 0, g.origin.z) + out * (float(f[2]) / 2.0)
		_drift_run(base, along, out, ln, outer, b)


func _drift_run(base: Vector3, along: Vector3, out: Vector3, ln: float, outer: bool, own: CSGBox3D) -> void:
	var n := maxi(3, int(ceil(ln / 0.55)))
	var ok: Array[float] = []
	var floors: Array[float] = []
	for i in n + 1:
		var p := base + along * (ln * (float(i) / n - 0.5))
		var y := _open_floor(p, out, own)
		ok.append(0.0 if is_nan(y) else 1.0)
		floors.append(0.0 if is_nan(y) else y)
	# wind from the west and north piles sand on the lee sides
	var lee := 0.65 + 0.35 * out.dot(Vector3(0.8, 0, 0.6))
	var top := (0.6 if outer else 0.34) * lee
	var rows: Array = []
	var norms: Array = []
	for i in n + 1:
		var p := base + along * (ln * (float(i) / n - 0.5))
		var k := ok[i]
		if i > 0:
			k = minf(k, ok[i - 1])
		if i < n:
			k = minf(k, ok[i + 1])
		var e := minf(i, n - i) * ln / n
		k *= smoothstep(-0.12, 0.7, e)
		var w := _noise.get_noise_3dv(p * 0.35 + out * 3.0) * 0.5 + 0.5
		var w2 := _noise.get_noise_3dv(p * 1.3) * 0.5
		var hh := top * k * clampf(0.12 + w * 1.15 + w2 * 0.3, 0.05, 1.15)
		var dd := (0.35 + hh * 2.6) * (0.85 + w2 * 0.5)
		var row: Array[Vector3] = []
		for q: Vector2 in [Vector2(-0.1, 1.0), Vector2(0.18, 0.72), Vector2(0.42, 0.34), Vector2(0.7, 0.1), Vector2(1.0, -0.06)]:
			row.append(p + out * (dd * q.x) + Vector3.UP * (floors[i] - 0.015 + hh * q.y))
		rows.append(row)
	for i in n + 1:
		var nr: Array[Vector3] = []
		for j in 5:
			var du: Vector3 = rows[mini(i + 1, n)][j] - rows[maxi(i - 1, 0)][j]
			var dv: Vector3 = rows[i][mini(j + 1, 4)] - rows[i][maxi(j - 1, 0)]
			var nn := du.cross(dv).normalized()
			if nn.y < 0.0:
				nn = -nn
			nr.append(nn.lerp(Vector3.UP, 0.25 + 0.75 * float(j) / 4.0).normalized())   # flat at the rim: no line on the ground
		norms.append(nr)
	var sand: Material = _map.get("sand")
	var buf := _buf(sand, base, false)
	for i in n:
		if ok[i] == 0.0 and ok[i + 1] == 0.0:
			continue
		for j in 4:
			_tri(buf, rows[i][j], rows[i + 1][j], rows[i + 1][j + 1], norms[i][j], norms[i + 1][j], norms[i + 1][j + 1])
			_tri(buf, rows[i][j], rows[i + 1][j + 1], rows[i][j + 1], norms[i][j], norms[i + 1][j + 1], norms[i][j + 1])
	# stones that came off this wall, thinning out from its foot
	if not own.visible:
		return
	var stones := int(ln * (1.5 if outer else 0.8) * _rng.randf_range(0.4, 1.3))
	if ln < 2.0:
		stones = 1 + int(_rng.randf() * 2.5)
	var heart := _rng.randf_range(-0.4, 0.4)
	for i in stones:
		var t := clampf(heart + _rng.randfn(0.0, 0.22), -0.47, 0.47)
		var at := int(round((t + 0.5) * n))
		if ok[at] == 0.0:
			continue
		var size := _rng.randf_range(0.1, 0.27) * (1.7 if outer else 1.0)
		if i == 0 and outer:
			size *= 1.4
		var away := 0.05 + size * 0.4 + absf(_rng.randfn(0.0, 0.32 if not outer else 0.6))
		var p := base + along * (ln * t) + out * away
		p.y = floors[at] + size * 0.12
		_stone(p, size, own.material)


## The ground just outside a wall at p, or NAN if something is in the way or it isn't ground.
func _open_floor(p: Vector3, out: Vector3, own: CSGBox3D) -> float:
	for q in _keep_clear:
		if absf(q.y - p.y) < 2.0 and Vector2(q.x - p.x, q.z - p.z).length() < 1.5:
			return NAN
	var a := p + out * 0.45 + Vector3.UP * 1.0
	var hit := _ray(a, a - Vector3.UP * 1.4)
	if hit.is_empty() or hit.normal.y < 0.9 or hit.position.y > 0.6:
		return NAN
	if not (hit.collider is CSGShape3D and (hit.collider as Object).get("material") == _map.get("sand") or hit.collider is CSGCombiner3D):
		return NAN
	var low: Vector3 = p + Vector3.UP * (hit.position.y + 0.3) + out * 0.03
	var side := _ray(low, low + out * 0.8)
	if not side.is_empty() and side.collider != own:
		return NAN
	return hit.position.y


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	q.hit_from_inside = true
	return _space.intersect_ray(q)


## A broken lump of masonry lying at any angle, partly sunk.
func _stone(at: Vector3, size: float, mat: Material) -> void:
	var s := Vector3(size * _rng.randf_range(0.9, 1.7), size * _rng.randf_range(0.6, 0.9), size * _rng.randf_range(0.8, 1.2))
	var turn := Basis.from_euler(Vector3(_rng.randfn(0, 0.25), _rng.randf() * TAU, _rng.randfn(0, 0.3)))
	var buf := _buf(mat, at, false)
	var pts: Array[Vector3] = []
	for x: float in [-0.5, 0.5]:
		for y: float in [-0.5, 0.5]:
			for z: float in [-0.5, 0.5]:
				var cut := _rng.randf_range(0.68, 1.0)
				pts.append(at + turn * (Vector3(x, y, z) * s * Vector3(cut, _rng.randf_range(0.8, 1.0), _rng.randf_range(0.7, 1.0))))
	for f: Array in [[0, 1, 3, 2], [4, 5, 7, 6], [0, 1, 5, 4], [2, 3, 7, 6], [0, 2, 6, 4], [1, 3, 7, 5]]:
		var mid: Vector3 = (pts[f[0]] + pts[f[1]] + pts[f[2]] + pts[f[3]]) / 4.0
		for t: Array in [[0, 1, 2], [0, 2, 3]]:
			var a := pts[f[t[0]]]
			var b := pts[f[t[1]]]
			var c := pts[f[t[2]]]
			var nn := (b - a).cross(c - a).normalized()
			if nn.dot(mid - at) < 0.0:
				nn = -nn
			_tri(buf, a, b, c, nn, nn, nn)


func _tri(buf: Array, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3) -> void:
	if (b - a).cross(c - a).dot(na + nb + nc) > 0.0:   # Godot draws clockwise triangles
		buf[0].append_array([a, c, b])
		buf[1].append_array([na, nc, nb])
	else:
		buf[0].append_array([a, b, c])
		buf[1].append_array([na, nb, nc])
	for i in 3:   # not a box: no worn edges
		buf[2].append_array([0.0, 0.0, 0.0, 0.0])
		buf[3].append_array([0.0, 0.0, 0.0, 0.0])
		buf[4].append_array([0.0, 0.0, 0.0, 0.0])
		buf[5].append_array([0.0, 0.0, 0.0, 0.0])


# ------------------------------------------------------------------- beyond the wall

## What is left of a temple front, out past the east and south walls: broken columns in a
## row, one fallen in drums. All beyond the invisible edge wall.
func _colonnade() -> void:
	var mat: Material = _map.get("block")
	for row in [[Vector3(45.5, 0, -36), Vector3(0, 0, 4.2), [5.8, 7.4, 2.2, 6.6, 1.1]],
			[Vector3(-41, 0, 47), Vector3(4.4, 0, 0), [6.8, 3.0, 7.6, 1.3]],
			[Vector3(-47, 0, -8), Vector3(0, 0, 4.4), [2.4, 6.9, 1.2, 5.4]]]:
		for i in (row[2] as Array).size():
			_column(row[0] + row[1] * i, float(row[2][i]), mat)
	for d in [[Vector3(48.3, 0.45, -25.5), 24.0], [Vector3(49.6, 0.4, -24.2), 60.0], [Vector3(-33.5, 0.45, 49.5), -20.0], [Vector3(-49.6, 0.42, 0.2), 80.0]]:
		_drum(Transform3D(Basis(Vector3.UP, deg_to_rad(d[1])) * Basis(Vector3.RIGHT, PI / 2.0 + 0.1), d[0]), 0.62, 1.5, 0.12, mat)


func _column(at: Vector3, height: float, mat: Material) -> void:
	_block(Transform3D(Basis.IDENTITY, at + Vector3(0, 0.15, 0)), Vector3(2.0, 0.5, 2.0), mat, {"chip": 0.12, "ground": true})
	var y := 0.4
	while y < height:
		var ch := minf(_rng.randf_range(0.9, 1.3), maxf(height - y, 0.4))
		var last := y + ch >= height - 0.01
		var turn := Basis(Vector3.UP, _rng.randf() * 0.4) * Basis(Vector3.RIGHT, _rng.randfn(0, 0.008))
		_drum(Transform3D(turn, at + Vector3(_rng.randfn(0, 0.02), y + ch / 2.0, _rng.randfn(0, 0.02))), 0.72 - y * 0.014, ch, 0.5 if last else 0.05, mat)
		y += ch


## A fluted stone drum; ragged is how unevenly its top is broken.
func _drum(g: Transform3D, r: float, h: float, ragged: float, mat: Material) -> void:
	var buf := _buf(mat, g.origin, true)
	var sides := 28
	var ring := func(y: float, rr: float, rag: float) -> Array[Vector3]:
		var out: Array[Vector3] = []
		for i in sides:
			var a := TAU * i / sides
			var flute := 0.045 if i % 2 else 0.0
			var k := rr - flute - 0.05 * maxf(0.0, _noise.get_noise_3dv(g.origin + Vector3(cos(a) * 2.0, y * 2.0, sin(a) * 2.0)))
			var yy := y - rag * clampf(_noise.get_noise_2dv(Vector2(cos(a), sin(a)) * 1.1 + Vector2(g.origin.x, g.origin.z)) + 0.45, 0.0, 1.0)
			out.append(g * Vector3(cos(a) * k, yy, sin(a) * k))
		return out
	var rings := [ring.call(-h / 2.0, r - 0.05, 0.0), ring.call(-h / 2.0 + 0.05, r, 0.0), ring.call(h / 2.0 - 0.05, r, ragged), ring.call(h / 2.0, r - 0.06, ragged)]
	for k in 3:
		for i in sides:
			var j := (i + 1) % sides
			var a: Vector3 = rings[k][i]
			var b: Vector3 = rings[k][j]
			var c: Vector3 = rings[k + 1][j]
			var d: Vector3 = rings[k + 1][i]
			var nn := (b - a).cross(d - a).normalized()
			if nn.dot((a + b + c + d) / 4.0 - g.origin) < 0.0:
				nn = -nn
			_tri(buf, a, b, c, nn, nn, nn)
			_tri(buf, a, c, d, nn, nn, nn)
	for e in [[0, -1.0], [3, 1.0]]:
		var mid := Vector3.ZERO
		for p: Vector3 in rings[e[0]]:
			mid += p / sides
		for i in sides:
			var a: Vector3 = rings[e[0]][i]
			var b: Vector3 = rings[e[0]][(i + 1) % sides]
			var nn := (a - mid).cross(b - mid).normalized()
			if nn.dot(g.basis.y * float(e[1])) < 0.0:
				nn = -nn
			_tri(buf, mid, a, b, nn, nn, nn)


## A walled-up doorway carved on a blank wall: jambs, lintel and cornice in cut stone, never
## more than 11 cm proud, round a panel of the same stone
## (light enough that nobody takes it for a way in).
func _false_door(at: Vector3, out: Vector3) -> void:
	var mat: Material = _map.get("block")
	var b := Basis(out.cross(Vector3.UP), Vector3.UP, -out)   # x along the wall, -z out of it
	var put := func(x: float, y: float, w: float, h: float, proud: float, m: Material) -> void:
		var d := proud + 0.1
		_block(Transform3D(b, at + b.x * x + Vector3.UP * y + out * (proud - d / 2.0)), Vector3(w, h, d), m, {"chip": 0.035})
	var panel := RM.surface("desert", "slabs", 2.0, {"tint": Color(0.74, 0.68, 0.66), "grime": 0.7, "macro": 0.6})
	put.call(0.0, 1.15, 1.2, 2.3, 0.02, panel)
	put.call(0.0, 1.15, 0.5, 2.2, 0.045, panel)
	for side: float in [-1.0, 1.0]:
		var y := 0.0
		while y < 2.25:
			var h := minf(_rng.randf_range(0.42, 0.62), 2.3 - y)
			if 2.3 - y - h < 0.25:
				h = 2.3 - y
			put.call(side * 0.8, y + h / 2.0, _rng.randf_range(0.42, 0.52), h - 0.015, _rng.randf_range(0.07, 0.09), mat)
			y += h
	put.call(-0.42, 2.5, 1.36, 0.38, 0.1, mat)   # lintel, cracked in two
	put.call(0.7, 2.49, 0.84, 0.36, 0.085, mat)
	put.call(0.0, 2.77, 2.4, 0.15, 0.11, mat)


## Worn paving along the platform edge, so the painted lines lie on stone, not on sand.
func _platform() -> void:
	var stop := _map.find_child("TrainStopLine9", true, false) as Node3D
	if stop == null:
		return
	var g := stop.global_transform
	var mat := RM.surface("desert", "slabs", 1.8, {"tint": Color(0.56, 0.5, 0.47), "cover": 0.85, "grime": 0.6, "macro": 0.6})
	var z := -1.75
	while z < 3.7:
		var d := _rng.randf_range(0.75, 1.1)
		var x := 1.0 + _rng.randf_range(0.0, 0.12)
		for wide: float in [0.62, 0.55]:
			var t := Basis(Vector3.UP, deg_to_rad(_rng.randf_range(-0.8, 0.8)))
			_block(g * Transform3D(t, Vector3(x + wide / 2.0, -0.028, z + d / 2.0)), Vector3(wide - 0.02, 0.09, d - 0.025), mat, {"chip": 0.022, "ground": true})
			x += wide
		z += d
	for c in stop.get_children():   # lift the paint onto the stone
		if c is MeshInstance3D and (c as MeshInstance3D).mesh.get_aabb().size.y < 0.06:
			(c as MeshInstance3D).position.y += 0.02


# ----------------------------------------------------------------------------- props

## Models whose own textures are soft and pale get real rock, by place in the world.
func _rock_props() -> void:
	var cliff := ShaderMaterial.new()
	cliff.shader = CliffShader
	cliff.set_shader_parameter("rock_tex", RM.tex("desert", "rock.jpg"))
	cliff.set_shader_parameter("rock_nrm", RM.tex("desert", "rock_n.png"))
	var tower := RM.surface("desert", "sandstone", 4.2, {"tint": Color(0.86, 0.82, 0.84), "cover": 0.5, "grime": 0.8, "macro": 0.9, "bump": 1.5,
		"patch": "adobe", "patch_amount": 0.5, "patch_tile": 5.0})
	tower.set_shader_parameter("detail", 0.0)
	var boulder := cliff.duplicate() as ShaderMaterial   # same rock, close up
	for k in [["carve", 0.0], ["tile", 3.0], ["tile_fine", 1.1], ["strata", 2.6], ["slope_foot", 0.0], ["fluting", 0.0], ["bump", 1.3],
			["light_band", Color(0.72, 0.52, 0.38)], ["dark_band", Color(0.55, 0.34, 0.23)]]:
		boulder.set_shader_parameter(k[0], k[1])
	var carved := RM.surface("desert", "slabs", 5.0, {"tint": Color(0.95, 0.82, 0.7), "cover": 0.6, "grime": 0.6, "macro": 0.8, "bump": 1.3})
	var rubble := RM.surface("desert", "adobe", 1.6, {"tint": Color(0.98, 0.86, 0.74), "cover": 0.6, "grime": 0.5, "macro": 0.4})
	var kinds := {"mesa": cliff, "lm_desert_tower": tower, "boulders": boulder, "rocks": boulder, "head": carved, "rubble": rubble}
	for n in _map.find_children("*", "Node3D", true, false):
		if not n.has_meta("prop") or not kinds.has(str(n.get_meta("prop"))):
			continue
		for m in n.find_children("*", "MeshInstance3D", true, false):
			(m as MeshInstance3D).material_override = kinds[str(n.get_meta("prop"))]


# --------------------------------------------------------------------------- meshes

func _buf(mat: Material, at: Vector3, shadow: bool) -> Array:
	var key := [mat, Vector2i(floori(at.x / CELL), floori(at.z / CELL)), shadow]
	if not _bufs.has(key):
		_bufs[key] = [PackedVector3Array(), PackedVector3Array(), PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
	return _bufs[key]


func _finish() -> void:
	var inv := _map.global_transform.affine_inverse()
	var flags := 0
	for sh in [Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT, Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT, Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT, Mesh.ARRAY_FORMAT_CUSTOM3_SHIFT]:
		flags |= Mesh.ARRAY_CUSTOM_RGBA_FLOAT << sh
	for key: Array in _bufs:
		var b: Array = _bufs[key]
		if b[0].is_empty():
			continue
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = inv * (b[0] as PackedVector3Array)
		arr[Mesh.ARRAY_NORMAL] = b[1]
		for i in 4:
			arr[Mesh.ARRAY_CUSTOM0 + i] = b[2 + i]
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)
		mesh.surface_set_material(0, key[0])
		var mi := MeshInstance3D.new()
		mi.name = "Ruin"
		mi.mesh = mesh
		if not key[2]:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_map.add_child(mi)
		_tris += b[0].size() / 3
	if OS.has_environment("DETAIL_DEBUG"):
		print("DETAIL desert meshes=%d tris=%d" % [_bufs.size(), _tris])
	_bufs.clear()
