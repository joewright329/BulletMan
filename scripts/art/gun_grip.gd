extends RefCounted
## Fits the first-person hands (fp_hands.gd) to each gun's real shape.
##
## For a gun it finds the pistol grip and the underside of the barrel from the
## model's own triangles, puts the wrists there, then closes each finger until
## it touches the gun. Worked out once per gun id and kept.
##
##   var fit := GunGrip.fit(gun, "rifle", hand_r, hand_l, tip)
##   fit.r / fit.l: wrist transforms in gun space; fit.r_pose / fit.l_pose: finger poses
##
## Gun space: grip near the origin, muzzle along -Z, Y up.

const FpHands := preload("res://scripts/art/fp_hands.gd")
const CELL := 0.02
const TOUCH := 0.011   # a finger joint this close to the gun is touching it

# Where the wrists sit against what was found (tuned on the rifle with
# tools/hand_fit.gd): right wrist from the grip's middle, left wrist from the
# point under the barrel.
const R_FROM_GRIP := Vector3(0.034, 0.008, 0.112)
const L_FROM_UNDER := Vector3(-0.066, -0.03, 0.055)   # fingers cross the barrel at 45 degrees
const R_MOVE := {"pan": Vector3(0, 0.06, 0)}   # guns whose grip isn't where the fit looks
# How far the fingers may close: [knuckle, middle, tip, spread] at full curl.
const CLOSED := [95, 105, 60, 0]
const THUMB_CLOSED := [55, 45, 35, 65]

static var _cache := {}


static func fit(gun: Node3D, id: String, hand_r: Node3D, hand_l: Node3D, tip: float, r_default: Transform3D, l_default: Transform3D) -> Dictionary:
	if _cache.has(id):
		return _cache[id]
	var pts := _points(gun)
	var grid := _grid(pts)
	var out := {"r": r_default, "l": l_default, "r_pose": FpHands.GRIP, "l_pose": FpHands.SUPPORT}
	# Right hand: the middle of the pistol grip, just under and behind the origin.
	var g := _centre(pts, AABB(Vector3(-0.045, -0.15, -0.09), Vector3(0.09, 0.11, 0.2)))
	if g.size() > 0:
		out.r = Transform3D(r_default.basis, (g[0] as Vector3) + R_FROM_GRIP)
	if R_MOVE.has(id):
		out.r = Transform3D(r_default.basis, (out.r as Transform3D).origin + (R_MOVE[id] as Vector3))
	# Left hand: under the barrel where the default puts it.
	var z := l_default.origin.z - 0.08
	var under := _under(pts, z)
	if under.size() > 0:
		out.l = Transform3D(l_default.basis, (under[0] as Vector3) + L_FROM_UNDER)
	if hand_r:
		out.r_pose = _close(hand_r, out.r, FpHands.GRIP, grid, false)
	if hand_l:
		out.l_pose = _close(hand_l, out.l, FpHands.SUPPORT, grid, true)
	_cache[id] = out
	return out


## Every vertex and triangle middle of the gun's meshes, in gun space.
static func _points(gun: Node3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	var inv := gun.global_transform.affine_inverse() if gun.is_inside_tree() else Transform3D()
	for n in gun.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var xf := _to_gun(gun, mi)
		var f := mi.mesh.get_faces()
		for i in range(0, f.size() - 2, 3):
			var a := xf * f[i]
			var b := xf * f[i + 1]
			var c := xf * f[i + 2]
			out.append(a)
			out.append((a + b + c) / 3.0)
	return out


static func _to_gun(gun: Node3D, n: Node3D) -> Transform3D:
	var xf := Transform3D()
	var c: Node = n
	while c != gun and c != null:
		if c is Node3D:
			xf = (c as Node3D).transform * xf
		c = c.get_parent()
	return xf


static func _grid(pts: PackedVector3Array) -> Dictionary:
	var g := {}
	for p in pts:
		var k := Vector3i((p / CELL).floor())
		if not g.has(k):
			g[k] = []   # an Array, not a PackedVector3Array: those copy on cast
		(g[k] as Array).append(p)
	return g


static func _near(grid: Dictionary, p: Vector3, r: float) -> bool:
	var k := Vector3i((p / CELL).floor())
	for x in range(-1, 2):
		for y in range(-1, 2):
			for z in range(-1, 2):
				var cell = grid.get(k + Vector3i(x, y, z))
				if cell == null:
					continue
				for q in cell:
					if p.distance_squared_to(q as Vector3) < r * r:
						return true
	return false


## The middle of the points inside box (empty if too few to be a grip).
static func _centre(pts: PackedVector3Array, box: AABB) -> Array:
	var sum := Vector3.ZERO
	var n := 0
	for p in pts:
		if box.has_point(p):
			sum += p
			n += 1
	if n < 30:
		return []
	return [sum / n]


## The underside of the barrel/handguard near z, along the middle: the lowest
## point within 7 cm of the top there (so a foregrip or magazine hanging lower
## doesn't count).
static func _under(pts: PackedVector3Array, z: float) -> Array:
	var top := -INF
	for p in pts:
		if absf(p.z - z) < 0.035 and absf(p.x) < 0.035 and p.y < 0.12:
			top = maxf(top, p.y)
	if top == -INF:
		return []
	var best := INF
	var xs := 0.0
	var n := 0
	for p in pts:
		if absf(p.z - z) < 0.035 and absf(p.x) < 0.035 and p.y > top - 0.07 and p.y <= top:
			best = minf(best, p.y)
			xs += p.x
			n += 1
	if n < 10:
		return []
	return [Vector3(xs / n, best, z)]


## Closes each finger from a little short of `base` until it touches the gun.
## A finger already touching there, or never touching, keeps `base`.
static func _close(hand: Node3D, wrist: Transform3D, base: Dictionary, grid: Dictionary, support: bool) -> Dictionary:
	var out := {}   # (a const's duplicate() stays read-only)
	for f in FpHands.FINGERS:
		var b: Array = base[f]
		out[f] = b
		var hi: Array = THUMB_CLOSED if f == "thumb" else CLOSED
		if f == "index" and not support:
			continue   # trigger finger stays out along the guard
		var found := -1.0
		for s in 21:
			var t := s / 20.0
			var a := []
			for k in 4:
				var lo := float(b[k]) * 0.85 if k < 3 else float(b[k])
				a.append(lerpf(lo, float(hi[k]) if k < 3 else float(b[k]), t))
			var p := {}
			for k2 in base:
				p[k2] = base[k2]
			p[f] = a
			var pts := FpHands.finger_points(hand, p, f)
			var touch := false
			for i in range(pts.size() - 3, pts.size()):
				# the last three joints and the middles of the bones before them
				# (the knuckles sit against the gun on purpose)
				for q in [pts[i], (pts[i] + pts[i - 1]) * 0.5]:
					if _near(grid, wrist * (q as Vector3), TOUCH):
						touch = true
						break
				if touch:
					break
			if touch and s == 0:
				break   # already in or against the gun: the designed pose is better
			if touch:
				found = t
				var keep := []
				for k in 4:
					keep.append(a[k])
				out[f] = keep
				break
		if found < 0.0:
			out[f] = b
	return out
