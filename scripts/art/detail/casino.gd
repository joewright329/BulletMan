extends Node
## High Roller's own dressing (graphics swarm, 2026-12-22): makes the hall read as a casino.
##   ceiling   gilt coffers with painted rosettes, coving light and rows of bulbs
##   walls     cornice, sconces, lacquer dado, light from the neon washing up and down the silk
##   floor     pools of light under tables and chandeliers, colour spilling from the slots
##   slots     lit reels, arch and belly glass on every machine, all different, all moving
##   stage     velvet drapes, bulbs round the giant slot, stage edge, balconies and roulette
##   props     chandeliers with lit crystal and candles, coloured bottles, red and black
##             roulette pockets, green felt; a wheel and bolts on the vault door
##   staff     tiled dado, cupboard doors on the counters, ducts overhead
## Everything is merged: one mesh per material. No lamps, no collision. The light it draws
## follows the map's own: gone in the blackout (neon stays), wild in the jackpot.
## Looks only, so it is skipped on servers. --no-detail turns it off for "before" shots.

const CX := 25.0
const CZ := 20.0
const CH := 9.0
const VIP := 4.5
const DIR := "res://assets/textures/casino/"
const PINK := Color(1.0, 0.07, 0.38)
const CYAN := Color(0.06, 0.72, 1.0)
const TOP := 1 << 9        # render layer the hall lamps leave alone
const WARM := Color(1.0, 0.62, 0.28)
const NEON := [Color(1.0, 0.07, 0.38), Color(0.06, 0.72, 1.0), Color(1.0, 0.62, 0.05), Color(0.25, 1.0, 0.12), Color(0.5, 0.10, 1.0)]

var map: Node3D
var _mats := {}          # name -> ShaderMaterial
var _geo := {}           # name -> Geo
var _space: PhysicsDirectSpaceState3D
var _dial: MeshInstance3D
var _door_x := 20.0
var _party := 0.0


## A mesh being built. info = CUSTOM0.
class Geo:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var col := PackedColorArray()
	var c := PackedFloat32Array()
	var ix := PackedInt32Array()

	func vert(p: Vector3, nrm: Vector3, t: Vector2, t2: Vector2, tint: Color, info: Color) -> int:
		v.append(p)
		n.append(nrm)
		uv.append(t)
		uv2.append(t2)
		col.append(tint)
		c.append_array([info.r, info.g, info.b, info.a])
		return v.size() - 1

	func tri(a: int, b: int, d: int, nrm: Vector3) -> void:
		if (v[b] - v[a]).cross(v[d] - v[a]).dot(nrm) > 0.0:   # Godot draws clockwise faces
			ix.append_array([a, d, b])
		else:
			ix.append_array([a, b, d])

	## Middle, half vectors r and u, normal along nrm. UV runs along r, then along u.
	func quad(at: Vector3, r: Vector3, u: Vector3, nrm: Vector3, info := Color(0, 0, 0, 0), tint := Color.WHITE,
			r0 := Rect2(0, 0, 1, 1), t2 := Vector2.ZERO) -> void:
		var b := v.size()
		for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			vert(at + r * q.x + u * q.y, nrm, r0.position + r0.size * (q * 0.5 + Vector2(0.5, 0.5)), t2, tint, info)
		tri(b, b + 1, b + 2, nrm)
		tri(b, b + 2, b + 3, nrm)

	func box(at: Vector3, s: Vector3, info := Color(0, 0, 0, 0), tint := Color.WHITE, bas := Basis.IDENTITY) -> void:
		var h := s * 0.5
		for k: float in [1.0, -1.0]:
			quad(at + bas.x * h.x * k, bas.z * h.z, bas.y * h.y, bas.x * k, info, tint)
			quad(at + bas.y * h.y * k, bas.x * h.x, bas.z * h.z, bas.y * k, info, tint)
			quad(at + bas.z * h.z * k, bas.x * h.x, bas.y * h.y, bas.z * k, info, tint)

	## Cylinder or cone frustum from at along axis (unit) for length l.
	func cyl(at: Vector3, axis: Vector3, l: float, r1: float, r2: float, seg := 12, info := Color(0, 0, 0, 0), tint := Color.WHITE, caps := true) -> void:
		var s := (Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT).cross(axis).normalized()
		var t := axis.cross(s)
		for k in seg:
			var a0 := TAU * k / seg
			var a1 := TAU * (k + 1) / seg
			var d0 := s * cos(a0) + t * sin(a0)
			var d1 := s * cos(a1) + t * sin(a1)
			var b := v.size()
			vert(at + d0 * r1, d0, Vector2(0, 0), Vector2.ZERO, tint, info)
			vert(at + d1 * r1, d1, Vector2(1, 0), Vector2.ZERO, tint, info)
			vert(at + axis * l + d1 * r2, d1, Vector2(1, 1), Vector2.ZERO, tint, info)
			vert(at + axis * l + d0 * r2, d0, Vector2(0, 1), Vector2.ZERO, tint, info)
			tri(b, b + 1, b + 2, d0 + d1)
			tri(b, b + 2, b + 3, d0 + d1)
			if caps:
				for e: Array in [[at + axis * l, r2, axis], [at, r1, -axis]]:
					var q := v.size()
					vert(e[0], e[2], Vector2(0.5, 0.5), Vector2.ZERO, tint, info)
					vert(e[0] + d0 * float(e[1]), e[2], Vector2(0, 0), Vector2.ZERO, tint, info)
					vert(e[0] + d1 * float(e[1]), e[2], Vector2(1, 0), Vector2.ZERO, tint, info)
					tri(q, q + 1, q + 2, e[2])

	func mesh() -> ArrayMesh:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_TEX_UV2] = uv2
		a[Mesh.ARRAY_COLOR] = col
		a[Mesh.ARRAY_CUSTOM0] = c
		a[Mesh.ARRAY_INDEX] = ix
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		return m


static func attach(map_: Node3D) -> void:
	if DisplayServer.get_name() == "headless" or OS.get_cmdline_user_args().has("--no-detail"):
		return
	var n: Node = load("res://scripts/art/detail/casino.gd").new()
	n.name = "MapDetail"
	map_.add_child(n)


func _ready() -> void:
	set_process(false)
	map = get_parent() as Node3D
	for i in 6:   # rays need the map's collision
		await get_tree().physics_frame
	if not is_instance_valid(map) or not is_inside_tree():
		return
	_space = map.get_world_3d().direct_space_state
	_lit("gilt", "brass", 1.5, 0.34, 0.3)
	_lit("gilt_top", "brass", 1.5, 0.4, 0.3)
	_lit("coffer", "coffer", 0.0, 0.7, 0.0)
	_lit("dado", "lacquer_red", 1.0, 0.3, 0.0)
	_lit("velvet", "velvet", 0.0, 0.9, 0.0)
	_lit("tile", "staff_tile", 1.2, 0.25, 0.0)
	_lit("steel", "stainless", 1.0, 0.4, 0.3)
	_lit("black", "vault_steel", 2.0, 0.45, 0.2)
	_wash("wash_wall", "wall_silk", 2.5)
	_wash("wash_floor", "floor_deco", 1.8)
	for nm in ["bulbs", "slots", "flare"]:
		_mats[nm] = _shader(nm)
	(_mats.slots as ShaderMaterial).set_shader_parameter("symbols", load(DIR + "slot_symbols.png"))
	var trim := map.get_node_or_null("TrimKit")   # polished, not scorched
	if trim != null and trim.get("_trim") is ShaderMaterial:
		(trim.get("_trim") as ShaderMaterial).set_shader_parameter("grime", 0.12)
	_ceiling()
	_walls()
	_floor_pools()
	_slot_glass()
	_stage()
	_bulb_runs()
	_vault()
	_staff_side()
	_props()
	for nm: String in _geo:
		var mi := MeshInstance3D.new()
		mi.name = nm
		mi.mesh = (_geo[nm] as Geo).mesh()
		mi.material_override = _mats[nm]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if nm in ["gilt_top", "coffer"]:
			mi.layers = TOP
		if nm == "flare":
			mi.extra_cull_margin = 2.0
		map.add_child(mi)
	# The hall's lamps hang a hand's breadth under the beams and inside the chandeliers, and
	# burnt white patches there: those are lit by their own coving instead.
	for l: Light3D in map.get("main_lights"):
		l.light_cull_mask &= ~TOP
	_geo.clear()
	_space = null
	set_process(true)


func _shader(nm: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/casino/%s.gdshader" % nm)
	return m


func _lit(nm: String, tex: String, metres: float, rough: float, metal: float) -> void:
	var m := _shader("lit")
	m.set_shader_parameter("tex", load(DIR + tex + ".jpg"))
	m.set_shader_parameter("nrm", load(DIR + tex + "_n.png"))
	m.set_shader_parameter("metres", metres)
	m.set_shader_parameter("rough", rough)
	m.set_shader_parameter("metal", metal)
	_mats[nm] = m


func _wash(nm: String, tex: String, metres: float) -> void:
	var m := _shader("wash")
	m.set_shader_parameter("tex", load(DIR + tex + ".jpg"))
	m.set_shader_parameter("metres", metres)
	_mats[nm] = m


func _g(nm: String) -> Geo:
	if not _geo.has(nm):
		_geo[nm] = Geo.new()
	return _geo[nm]


## Light as CUSTOM0: colour x strength, then supply (0 house, 1 neon) + 2 x shape for washes.
static func _l(c: Color, k: float, supply := 0.0) -> Color:
	return Color(c.r * k, c.g * k, c.b * k, supply)


## True when there is a solid face just behind p (n points out of the wall) and air in front.
func _backed(p: Vector3, n: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(p + n * 0.25, p - n * 0.06, 1)
	q.hit_from_inside = true
	var h := _space.intersect_ray(q)
	return not h.is_empty() and p.distance_to(h.position) < 0.07 and (h.normal as Vector3).dot(n) > 0.9


# ---------------------------------------------------------------- ceiling

func _ceiling() -> void:
	var gilt := _g("gilt_top")
	var cof := _g("coffer")
	var beam := 0.35          # half width
	var y0 := CH - 0.45       # underside of the beams
	var y1 := CH - 0.22       # inner ledge
	var soft := _l(WARM, 0.32)
	var lit := _l(WARM, 1.5)
	var dim := Color(0.8, 0.76, 0.72)
	var nx := 10
	var nz := 8
	for j in nz + 1:          # long beams, wall to wall
		var z := -CZ + j * 5.0
		gilt.quad(Vector3(0, y0, z), Vector3(CX - 0.25, 0, 0), Vector3(0, 0, beam), Vector3.DOWN, soft, dim)
		if j > 0 and j < nz:
			_bulbs(Vector3(0, y0 - 0.012, z), Vector3(CX - 0.4, 0, 0), Vector3(0, 0, 0.08), Vector3.DOWN, WARM)
	for i in nx + 1:
		var x := -CX + i * 5.0
		for j in nz:
			var z := -CZ + (j + 0.5) * 5.0
			gilt.quad(Vector3(x, y0, z), Vector3(beam, 0, 0), Vector3(0, 0, 2.5 - beam), Vector3.DOWN, soft, dim)
			if i > 0 and i < nx:
				_bulbs(Vector3(x, y0 - 0.012, z), Vector3(0, 0, 2.5 - beam - 0.1), Vector3(0.08, 0, 0), Vector3.DOWN, WARM)
	for i in nx:
		for j in nz:
			var c := Vector3(-CX + (i + 0.5) * 5.0, 0, -CZ + (j + 0.5) * 5.0)
			var edge := i == 0 or j == 0 or i == nx - 1 or j == nz - 1
			var cove := _l(WARM, 4.2) if not edge else _l(Color(1.0, 0.25, 0.45), 4.0)
			cove.a = 2.0
			var h := 2.5 - beam
			var h2 := h - 0.3
			for d: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
				var s := Vector3.UP.cross(d)
				gilt.quad(c + d * h + Vector3.UP * (y0 + y1) * 0.5, s * h, Vector3.UP * (y1 - y0) * 0.5, -d, soft, dim)
				gilt.quad(c + d * (h - 0.15) + Vector3.UP * y1, s * h, d * 0.15, Vector3.DOWN, _l(WARM, 0.7), dim)
				gilt.quad(c + d * h2 + Vector3.UP * (y1 + CH - 0.03) * 0.5, s * h2, Vector3.UP * (CH - 0.03 - y1) * 0.5, -d, lit, dim)
			var tint := Color(0.6, 0.6, 0.6) if (i + j) % 2 == 0 else Color(0.26, 0.5, 1.15)     # crimson and midnight blue fields
			cof.quad(c + Vector3.UP * (CH - 0.03), Vector3(h2, 0, 0), Vector3(0, 0, h2), Vector3.DOWN, cove, tint)
	for p: Vector3 in [Vector3(-8, 0, -3), Vector3(8, 0, 3), Vector3(-8, 0, 14), Vector3(8, 0, -14)]:   # the fans' rods, up into the coffers
		gilt.cyl(p + Vector3.UP * (CH - 0.55), Vector3.UP, 0.55, 0.025, 0.025, 8, soft)


# ---------------------------------------------------------------- walls

func _walls() -> void:
	var gilt := _g("gilt")
	var wash := _g("wash_wall")
	# [middle of the wall's face, along, out, half length]
	for w: Array in [[Vector3(0, 0, CZ - 0.25), Vector3.RIGHT, Vector3.FORWARD, CX - 0.3], [Vector3(0, 0, -CZ + 0.25), Vector3.RIGHT, Vector3.BACK, CX - 0.3],
			[Vector3(-CX + 0.25, 0, 0), Vector3.BACK, Vector3.RIGHT, CZ - 0.3], [Vector3(CX - 0.25, 0, 0), Vector3.BACK, Vector3.LEFT, CZ - 0.3]]:
		var o: Vector3 = w[0]
		var a: Vector3 = w[1]
		var n: Vector3 = w[2]
		var half: float = w[3]
		# cornice with a row of bulbs, light spilling down the silk below it
		gilt.box(o + n * 0.13 + Vector3.UP * (CH - 0.58), a.abs() * half * 2.0 + n.abs() * 0.26 + Vector3.UP * 0.26, _l(WARM, 0.45))
		gilt.box(o + n * 0.07 + Vector3.UP * (CH - 0.80), a.abs() * half * 2.0 + n.abs() * 0.14 + Vector3.UP * 0.18, _l(WARM, 0.3))
		_bulbs(o + n * 0.272 + Vector3.UP * (CH - 0.58), a * half, Vector3.UP * 0.08, n, WARM)
		# neon at 3.2 m (pink) and 7.6 m (cyan): colour up and down the wall
		var step := 0.5
		var k := int(half * 2.0 / step)
		for i in k:
			var p := o + a * (-half + (i + 0.5) * half * 2.0 / k) + n * 0.014
			for s: Array in [[3.2, 1.5, PINK, 5.5], [7.6, 1.9, CYAN, 4.5]]:
				for d: float in [1.0, -1.0]:
					var reach: float = s[1]
					if d > 0.0 and s[0] > 5.0:
						reach = 0.6
					if _backed(p + Vector3.UP * (float(s[0]) + d * 0.35), n) and _backed(p + Vector3.UP * (float(s[0]) + d * reach * 0.8), n):
						wash.quad(p + Vector3.UP * (float(s[0]) + d * reach * 0.5), a * half / k, Vector3.UP * reach * 0.5 * d, n, _l(s[2], s[3], 1.0))
		# lacquer dado under the brass rail
		_panels("dado", o, a, n, half, 0.14, 1.02)
		# sconces between the columns, downstairs and on the balconies
		var x := -half + 1.7
		while x <= half - 1.0:
			for y: float in [2.35, VIP + 1.95]:
				var p := o + a * x + Vector3.UP * y
				var ok := true
				for t: Vector2 in [Vector2(0, 0), Vector2(-0.9, -0.6), Vector2(0.9, -0.6), Vector2(-0.9, 0.5), Vector2(0.9, 0.5), Vector2(0, -1.2)]:
					ok = ok and _backed(p + a * t.x + Vector3.UP * t.y, n)
				var bz := absf(p.x) < 10.5 and p.z < 0.0 and y > 3.0       # the stage's drapes and giant slot
				if absf(a.x) > 0.5:
					for cx: float in [-12.0, -4.0, 4.0, 12.0]:
						ok = ok and absf(p.x - cx) > 0.75
				var bar := p.x < 0.0 and absf(a.x) < 0.5 and absf(p.z) < 9.4 and y < 3.0      # behind the bar's shelves
				if ok and not bz and not bar:
					_sconce(p, a, n)
			x += 2.0 if absf(a.x) > 0.5 else 3.2


func _sconce(p: Vector3, a: Vector3, n: Vector3) -> void:
	var gilt := _g("gilt")
	gilt.box(p + n * 0.02 - Vector3.UP * 0.03, a.abs() * 0.16 + n.abs() * 0.04 + Vector3.UP * 0.46, _l(WARM, 0.6))
	gilt.cyl(p + n * 0.09 - Vector3.UP * 0.17, Vector3.UP, 0.05, 0.03, 0.085, 10, _l(WARM, 0.8))
	gilt.cyl(p + n * 0.09 + Vector3.UP * 0.10, Vector3.UP, 0.04, 0.085, 0.06, 10, _l(WARM, 0.8))
	gilt.cyl(p + n * 0.09 - Vector3.UP * 0.12, Vector3.UP, 0.22, 0.07, 0.07, 10, _l(Color(1.0, 0.85, 0.75), 3.2), Color.WHITE, false)
	var w := _g("wash_wall")
	for d: float in [1.0, -1.0]:
		var c := _l(WARM, 13.0 if d > 0.0 else 10.0)
		c.a = 4.0
		var h := 0.85 if d > 0.0 else 0.62
		w.quad(p + n * 0.018 + Vector3.UP * d * (h + 0.06), a * 0.95, Vector3.UP * h * d, n, c)
	_flare(p + n * 0.12, 0.38, _l(WARM, 0.22))


## Thin panels on a wall between two heights, wherever the wall is really there.
func _panels(mat: String, o: Vector3, a: Vector3, n: Vector3, half: float, y0: float, y1: float, light := Color(0, 0, 0, 0), also := []) -> void:
	var g := _g(mat)
	var step := 0.25
	var k := int(half * 2.0 / step)
	var from := -1
	for i in k + 1:
		var ok := false
		if i < k:
			var p := o + a * (-half + (i + 0.5) * step)
			ok = _backed(p + Vector3.UP * (y0 + 0.1), n) and _backed(p + Vector3.UP * (y1 - 0.05), n)
			for y: float in also:
				ok = ok and _backed(p + Vector3.UP * y, n)
		if ok and from < 0:
			from = i
		elif not ok and from >= 0:
			var mid := o + a * (-half + (from + i) * 0.5 * step) + n * 0.014 + Vector3.UP * (y0 + y1) * 0.5
			g.quad(mid, a * (i - from) * step * 0.5, Vector3.UP * (y1 - y0) * 0.5, n, light)
			from = -1


# ---------------------------------------------------------------- floor

func _pool(at: Vector3, r: float, c: Color) -> void:
	c.a += 2.0
	_g("wash_floor").quad(at, Vector3(r, 0, 0), Vector3(0, 0, r), Vector3.UP, c)


func _floor_pools() -> void:
	for p: Vector3 in [Vector3(-6, 0, 10), Vector3(6, 0, 10), Vector3(-6, 0, -10), Vector3(6, 0, -10), Vector3(-19, 0, 15), Vector3(19, 0, 15)]:
		_pool(p + Vector3.UP * 0.02, 3.3, _l(WARM, 3.4))
	for p: Vector3 in [Vector3(-14, 0, -10), Vector3(14, 0, -10), Vector3(-14, 0, 10), Vector3(14, 0, 10)]:
		_flare(p + Vector3.UP * (CH - 1.8), 2.0, _l(WARM, 0.05))
	_pool(Vector3(0, 0.02, 0), 11.0, _l(WARM, 1.4))
	_pool(Vector3(0, 0.022, 14.5), 5.5, _l(Color(1.0, 0.7, 0.4), 1.4))
	_flare(Vector3(0, CH - 2.9, 0), 3.4, _l(WARM, 0.07))
	# colour from the neon along the balcony edges
	for s: Array in [[-17.2, PINK, 19.0], [17.6, CYAN, 12.0]]:
		_g("wash_floor").quad(Vector3(float(s[0]), 0.018, 0), Vector3(0, 0, s[2]), Vector3(1.6 * signf(-float(s[0])), 0, 0), Vector3.UP, _l(s[1], 2.0, 1.0))


# ---------------------------------------------------------------- slots

func _slot_glass() -> void:
	var g := _g("slots")
	var fl := _g("wash_floor")
	var i := 0
	for h in map.get_children():
		if not h.has_meta("slot"):
			continue
		i += 1
		var x := (h as Node3D).transform
		var s := fposmod(i * 0.61803 + 0.137, 1.0)
		var f := Vector3.FORWARD
		# reels: the cabinet's own window, leaning back a little
		_glass(g, x, Vector3(0.242, 1.533, 0.158), Vector3(-0.372, 1.533, 0.158), Vector3(-0.372, 1.123, 0.232), Vector3(0.242, 1.123, 0.232), Vector2(0, s))
		_glass(g, x, Vector3(0.29, 1.268 - 0.21, 0.262), Vector3(-0.40, 1.268 - 0.21, 0.262), Vector3(-0.40, 0.962, 0.410), Vector3(0.29, 0.962, 0.410), Vector2(3, s))
		_glass(g, x, Vector3(0.285, 0.773, 0.402), Vector3(-0.405, 0.773, 0.402), Vector3(-0.405, 0.378, 0.402), Vector3(0.285, 0.378, 0.402), Vector2(2, s))
		# the arched top
		var n := x.basis * f
		var c := Vector3(-0.066, 1.672, 0.178)
		var b0 := g.vert(x * _m(c), n, Vector2(0, 0.0), Vector2(1, s), Color.WHITE, Color(0, 0, 0, 0))
		var last := -1
		for q in 13:
			var a := PI * q / 12.0
			var e := g.vert(x * _m(c + Vector3(cos(a) * 0.345, sin(a) * 0.315, 0)), n, Vector2(cos(a), sin(a)), Vector2(1, s), Color.WHITE, Color(0, 0, 0, 0))
			if last >= 0:
				g.tri(b0, last, e, n)
			last = e
		# its colours on the carpet in front (the same hue sum as the shader)
		var hue := floorf(_h1(s * 3.1) * 6.0) / 6.0 + 0.02
		var col := Color.from_hsv(fposmod(hue, 1.0), 0.9, 1.0).lerp(WARM, 0.2)
		fl.quad(x * Vector3(0, 0.018 + 0.002 * (i % 3), -0.45 - 0.75), x.basis.x * 1.05, n * 0.85, Vector3.UP, _l(col, 1.5, 3.0))


static func _h1(n: float) -> float:
	return fposmod(sin(n * 91.345) * 47453.545, 1.0)


## Slot model metres (x right of the player, z towards them) to its holder (turned round).
static func _m(p: Vector3) -> Vector3:
	return Vector3(-p.x * 1.006, p.y, -p.z)


func _glass(g: Geo, x: Transform3D, a: Vector3, b: Vector3, c: Vector3, d: Vector3, t2: Vector2) -> void:
	# corners come right-top, left-top, left-bottom, right-bottom
	var n := (x.basis * Vector3.FORWARD)
	var k := g.v.size()
	var uvs := [Vector2(1, 1), Vector2(0, 1), Vector2(0, 0), Vector2(1, 0)]
	var ps := [a, b, c, d]
	for i in 4:
		g.vert(x * _m(ps[i]), n, uvs[i], t2, Color.WHITE, Color(0, 0, 0, 0))
	g.tri(k, k + 1, k + 2, n)
	g.tri(k, k + 2, k + 3, n)


# ---------------------------------------------------------------- show stage

func _stage() -> void:
	var gilt := _g("gilt")
	# velvet drapes either side of the giant slot, clear of the doors below
	for s: float in [-1.0, 1.0]:
		_drape(5.0 * s, 10.9 * s, 3.95, 7.75, -CZ + 0.42)
		gilt.cyl(Vector3(4.8 * s, 7.78, -CZ + 0.42), Vector3(s, 0, 0), 6.3, 0.05, 0.05, 10, _l(WARM, 0.8))
	# the giant slot: bulbs round its face, gilt round each reel, a ball on its lever
	var f := -CZ + 0.4 + 0.2 + 0.012
	for s: float in [-1.0, 1.0]:
		_bulbs(Vector3(0, 5.0 + s * 2.28, f), Vector3(4.3, 0, 0), Vector3(0, 0.13, 0), Vector3.BACK, WARM)
		_bulbs(Vector3(s * 4.28, 5.0, f), Vector3(0, 2.1, 0), Vector3(0.13, 0, 0), Vector3.BACK, WARM)
	for k in 3:
		var c := Vector3(-2.8 + k * 2.8, 5.0, -CZ + 0.66)
		for s: float in [-1.0, 1.0]:
			gilt.box(c + Vector3(s * 1.14, 0, 0), Vector3(0.12, 3.18, 0.16), _l(WARM, 0.5))
			gilt.box(c + Vector3(0, s * 1.54, 0), Vector3(2.4, 0.12, 0.16), _l(WARM, 0.5))
	var ball := Vector3(5.5, 7.1, -CZ + 0.7)
	for r in 6:
		var a0 := -PI / 2.0 + PI * r / 6.0
		var a1 := -PI / 2.0 + PI * (r + 1) / 6.0
		_g("velvet").cyl(ball + Vector3.UP * sin(a0) * 0.32, Vector3.UP, (sin(a1) - sin(a0)) * 0.32, maxf(cos(a0), 0.02) * 0.32, maxf(cos(a1), 0.02) * 0.32, 14, _l(Color(1, 0.4, 0.4), 1.6, 1.0), Color(1.3, 1, 1), false)
	# speakers: cone rings on their fronts
	for x: float in [-8.0, 8.0]:
		for q: Array in [[1.72, 0.42], [2.62, 0.24]]:
			var p := Vector3(x, float(q[0]), -18.6 + 0.6)
			gilt.cyl(p, Vector3.BACK, 0.03, float(q[1]) + 0.05, float(q[1]) + 0.03, 20)
			_g("black").cyl(p + Vector3.BACK * 0.005, Vector3.BACK, 0.035, float(q[1]), float(q[1]), 20, Color(0, 0, 0, 0), Color(0.12, 0.12, 0.13))
			gilt.cyl(p + Vector3.BACK * 0.03, Vector3.BACK, 0.03, float(q[1]) * 0.35, float(q[1]) * 0.2, 12)


## A hanging curtain in soft folds. x0 is the edge by the slot, x1 the far one.
func _drape(x0: float, x1: float, y0: float, y1: float, z: float) -> void:
	var g := _g("velvet")
	var n := 72
	var rows := 5
	for i in n:
		for r in rows:
			var b := g.v.size()
			for q: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var u := float(i + q.x) / n
				var v := float(r + q.y) / rows
				var th := u * TAU * 9.0 + 0.8 * sin(u * 11.0) + 0.25 * v
				var amp := 0.085 * (1.0 - 0.45 * v)
				var slope := cos(th) * amp * TAU * 9.0 / absf(x1 - x0)
				var fold := 0.5 + 0.5 * sin(th)
				var up := pow(1.0 - v, 1.6)
				var light := _l(Color(1.0, 0.35, 0.4), (0.10 + 1.3 * up) * (0.15 + 0.9 * fold), 1.0)
				g.vert(Vector3(lerpf(x0, x1, u), lerpf(y0, y1, v), z + sin(th) * amp), Vector3(-slope * signf(x1 - x0), 0, 1).normalized(),
					Vector2(u * absf(x1 - x0), v * (y1 - y0)) * 0.6, Vector2.ZERO, Color.WHITE.darkened(0.8 * (1.0 - fold)), light)
			g.tri(b, b + 1, b + 2, Vector3.BACK)
			g.tri(b, b + 2, b + 3, Vector3.BACK)
	# gold fringe along the hem
	_g("gilt").box(Vector3((x0 + x1) * 0.5, y0 + 0.04, z + 0.02), Vector3(absf(x1 - x0), 0.09, 0.2), _l(WARM, 0.7))


# ---------------------------------------------------------------- bulbs

## A run of marquee bulbs: r = half length, u = half width.
func _bulbs(at: Vector3, r: Vector3, u: Vector3, n: Vector3, c: Color) -> void:
	_g("bulbs").quad(at, r, u, n, _l(c, 1.0, 1.0), Color.WHITE, Rect2(0, 0, r.length() * 2.0, 1), Vector2(u.length() * 2.0, 0))


func _bulb_runs() -> void:
	var gilt := _g("gilt")
	_bulbs(Vector3(0, 1.08, -15.5 + 0.012), Vector3(9.95, 0, 0), Vector3(0, 0.07, 0), Vector3.BACK, WARM)          # stage edge
	_bulbs(Vector3(-17.985, VIP - 0.075, 0), Vector3(0, 0, CZ - 0.3), Vector3(0, 0.06, 0), Vector3.RIGHT, WARM)      # balconies
	_bulbs(Vector3(18.485, VIP - 0.075, 0), Vector3(0, 0, 11.95), Vector3(0, 0.06, 0), Vector3.LEFT, WARM)
	for k in 48:                                                                                                    # round the roulette stage
		var a := (k + 0.5) * TAU / 48.0
		var d := Vector3(cos(a), 0, sin(a))
		var seg := TAU / 48.0 * 6.0
		if minf(absf(d.x), absf(d.z)) * 6.0 > 1.55:
			_g("bulbs").quad(d * 6.03 + Vector3.UP * 0.66, Vector3.UP.cross(d) * seg * 0.505, Vector3.UP * 0.07, d, _l(WARM, 1.0, 1.0), Color.WHITE, Rect2(k * seg, 0, seg, 1), Vector2(0.14, 0))
	# brass handrails along the lacquer balcony fronts
	for r: Array in [[Vector3(-18, 0, -11.5), Vector3(0, 0, 17)], [Vector3(-18, 0, 11.5), Vector3(0, 0, 17)], [Vector3(18.5, 0, -2), Vector3(0, 0, 20)], [Vector3(18.5, 0, 11), Vector3(0, 0, 2)],
			[Vector3(21.75, 0, 12), Vector3(6.5, 0, 0)], [Vector3(16.75, 0, -12), Vector3(3.5, 0, 0)], [Vector3(15, 0, -16), Vector3(0, 0, 8)]]:
		var s: Vector3 = r[1]
		gilt.box(r[0] + Vector3.UP * (VIP + 1.0), s + (Vector3(0.18, 0.05, 0.02) if s.z > s.x else Vector3(0.02, 0.05, 0.18)), _l(WARM, 0.12))
	# bar and cashier counters: brass tops
	gilt.box(Vector3(-20.5, 1.105, 0), Vector3(1.1, 0.03, 18.1), _l(WARM, 0.1))
	# giant slot's cheeks
	for s: float in [-1.0, 1.0]:
		gilt.box(Vector3(s * 4.55, 5.0, -CZ + 0.42), Vector3(0.16, 5.3, 0.55), _l(WARM, 0.5))


# ---------------------------------------------------------------- vault

## A wheel, ring and bolts that belong to the door, so they slide away with it.
func _vault() -> void:
	var door := map.get("vault_door") as Node3D
	if door == null:
		return
	_door_x = door.position.x
	var g := Geo.new()
	var z := Vector3.BACK
	var st := Color(0.85, 0.88, 0.95)
	var br := Color(1.5, 1.02, 0.45)
	g.cyl(z * 0.34, z, 0.05, 1.42, 1.36, 40, Color(0, 0, 0, 0), st)
	g.cyl(z * 0.38, z, 0.05, 1.05, 1.0, 40, Color(0, 0, 0, 0), st * 0.7)
	g.cyl(z * 0.42, z, 0.12, 0.22, 0.17, 20, Color(0, 0, 0, 0), br)
	for k in 12:
		var a := k * TAU / 12.0
		g.cyl(Vector3(cos(a), sin(a), 0) * 1.21 + z * 0.38, z, 0.05, 0.07, 0.05, 10, Color(0, 0, 0, 0), br)
	for k in 5:                                              # spokes and grips of the wheel
		var a := k * TAU / 5.0 + 0.3
		var d := Vector3(cos(a), sin(a), 0)
		g.cyl(z * 0.49, d, 0.72, 0.035, 0.03, 8, Color(0, 0, 0, 0), br)
		g.cyl(d * 0.72 + z * 0.45, z, 0.10, 0.06, 0.06, 8, Color(0, 0, 0, 0), br)
	for k in 28:                                             # its rim
		var a0 := k * TAU / 28.0
		var p0 := Vector3(cos(a0), sin(a0), 0) * 0.55 + z * 0.49
		var p1 := Vector3(cos(a0 + TAU / 28.0), sin(a0 + TAU / 28.0), 0) * 0.55 + z * 0.49
		g.cyl(p0, (p1 - p0).normalized(), p0.distance_to(p1) * 1.05, 0.035, 0.035, 8, Color(0, 0, 0, 0), br, false)
	_dial = MeshInstance3D.new()
	_dial.name = "VaultDial"
	_dial.mesh = g.mesh()
	_dial.material_override = _mats.steel
	_dial.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dial.position.z = 0.02
	door.add_child(_dial)
	# a lit gilt surround on the wall itself
	var gl := _g("gilt")
	for s: float in [-1.0, 1.0]:
		gl.box(Vector3(20.0 + s * 1.72, 1.68, -11.57), Vector3(0.24, 3.36, 0.07), _l(WARM, 0.2))
	gl.box(Vector3(20.0, 3.36, -11.57), Vector3(3.68, 0.28, 0.07), _l(WARM, 0.2))
	_bulbs(Vector3(20.0, 3.36, -11.53), Vector3(1.75, 0, 0), Vector3(0, 0.07, 0), Vector3.BACK, WARM)


# ---------------------------------------------------------------- staff side

func _staff_side() -> void:
	# glazed tile to shoulder height on every staff wall
	for w: Array in [[Vector3(3.5, 0, -28 + 0.25), Vector3.RIGHT, Vector3.BACK, 28.4], [Vector3(3.5, 0, -CZ - 0.25), Vector3.RIGHT, Vector3.FORWARD, 28.4],
			[Vector3(32 - 0.25, 0, -4), Vector3.BACK, Vector3.LEFT, 23.9], [Vector3(CX + 0.25, 0, 0), Vector3.BACK, Vector3.RIGHT, CZ], [Vector3(-CX, 0, -24), Vector3.BACK, Vector3.RIGHT, 3.7],
			[Vector3(-9.65, 0, -24), Vector3.BACK, Vector3.LEFT, 3.7], [Vector3(-9.35, 0, -24), Vector3.BACK, Vector3.RIGHT, 3.7],
			[Vector3(9.85, 0, -24), Vector3.BACK, Vector3.LEFT, 3.7], [Vector3(10.15, 0, -24), Vector3.BACK, Vector3.RIGHT, 3.7],
			[Vector3(CX - 0.15, 0, -24), Vector3.BACK, Vector3.LEFT, 3.7], [Vector3(CX + 0.15, 0, -24), Vector3.BACK, Vector3.RIGHT, 3.7],
			[Vector3(28.5, 0, CZ - 0.25), Vector3.RIGHT, Vector3.FORWARD, 3.2]]:
		_panels("tile", w[0], w[1], w[2], w[3], 0.14, 1.5)
	# and plain cream paint over the backs of the hall's silk walls
	_lit("cream", "staff_plaster", 3.0, 0.75, 0.0)
	for y: Array in [[1.52, 3.1, [2.3]], [3.1, 3.95, []], [3.95, 4.45, []], [4.45, 7.2, [5.5, 6.6]], [7.2, CH - 0.01, []]]:
		_panels("cream", Vector3(3.5, 0, -CZ - 0.25), Vector3.RIGHT, Vector3.FORWARD, 28.4, y[0], y[1], Color(0, 0, 0, 0), y[2])
		_panels("cream", Vector3(CX + 0.25, 0, 0), Vector3.BACK, Vector3.RIGHT, CZ, y[0], y[1], Color(0, 0, 0, 0), y[2])
	# cupboard doors and handles on the kitchen counters and lockers
	_doors(Vector3(-19.0, 0.5, -24.5), Vector3(6.0, 1.0, 1.4), [Vector3.BACK, Vector3.FORWARD], 0.75)
	_doors(Vector3(-13.0, 0.5, -24.5), Vector3(1.4, 1.0, 4.0), [Vector3.RIGHT, Vector3.LEFT], 0.8)
	_doors(Vector3(-21.0, 0.5, -27.2), Vector3(7.5, 1.0, 1.0), [Vector3.BACK], 0.75)
	for x: float in [14.5, 19.5]:      # counting tables
		_doors(Vector3(x, 0.45, -24.0), Vector3(3.0, 0.9, 1.6), [Vector3.BACK, Vector3.FORWARD, Vector3.RIGHT, Vector3.LEFT], 0.75)
	_doors(Vector3(27.5, 0.55, 15.5), Vector3(1.0, 1.1, 4.0), [Vector3.RIGHT, Vector3.LEFT], 0.8)
	_doors(Vector3(-12.5, 1.0, -27.3), Vector3(2.5, 2.0, 0.9), [Vector3.BACK], 1.25)
	for z: float in [12.0, -13.0, -18.5]:
		_doors(Vector3(31.4, 1.0, z), Vector3(0.9, 2.0, 3.0), [Vector3.LEFT], 0.5)
	# metal edges on the road cases backstage
	for c: Vector3 in [Vector3(-5.0, 0.7, -25.5), Vector3(-3.6, 0.7, -25.5), Vector3(3.5, 0.7, -26.5), Vector3(5.5, 0.55, -24.6), Vector3(0, 0.9, -27.0)]:
		_case_edges(c, Vector3(1.2, c.y * 2.0, 1.0))
	# ducts and pipes high overhead
	var st := _g("steel")
	for d: Array in [[Vector3(26.3, 7.4, -27.5), Vector3.BACK, 47.0, 0.38], [Vector3(-24.5, 7.4, -26.6), Vector3.RIGHT, 56.0, 0.38]]:
		var ax: Vector3 = d[1]
		st.cyl(d[0], ax, d[2], d[3], d[3], 16)
		var t := 1.0
		while t < float(d[2]):      # collars and hangers
			st.cyl((d[0] as Vector3) + ax * t, ax, 0.08, float(d[3]) + 0.03, float(d[3]) + 0.03, 16)
			st.box((d[0] as Vector3) + ax * t + Vector3.UP * 0.95, Vector3(0.03, 1.2, 0.03))
			t += 2.5
	for off: float in [0.0, 0.22]:
		_g("gilt").cyl(Vector3(27.3 + off, 7.7, -27.5), Vector3.BACK, 47.0, 0.06, 0.06, 8)
		_g("gilt").cyl(Vector3(-24.5, 7.7, -25.6 + off), Vector3.RIGHT, 50.0, 0.06, 0.06, 8)
	# pots and pans on a rack over the kitchen islands, well above heads
	for r: Array in [[Vector3(-21.6, 2.75, -24.5), 5.2]]:
		st.cyl(r[0], Vector3.RIGHT, r[1], 0.025, 0.025, 8)
		for e: float in [0.2, float(r[1]) - 0.2]:
			st.box((r[0] as Vector3) + Vector3(e, 0.33, 0), Vector3(0.02, 0.66, 0.02))
		for i in 11:
			var p: Vector3 = (r[0] as Vector3) + Vector3(0.4 + i * 0.44, 0, 0)
			var rad := 0.09 + 0.05 * float((i * 7) % 4) / 3.0
			var cu := Color(1.25, 0.62, 0.36) if i % 3 == 0 else Color(0.8, 0.82, 0.85)
			st.box(p + Vector3(0, -0.12, 0), Vector3(0.02, 0.24, 0.03), Color(0, 0, 0, 0), cu)
			st.cyl(p + Vector3(0, -0.24 - rad, -0.04), Vector3.BACK, 0.08, rad, rad * 0.9, 14, Color(0, 0, 0, 0), cu)


func _doors(c: Vector3, s: Vector3, faces: Array, w: float) -> void:
	var st := _g("steel")
	for n: Vector3 in faces:
		var a := Vector3.UP.cross(n)
		var l := absf(s.dot(a))
		var depth := absf(s.dot(n)) * 0.5
		var k := maxi(1, roundi(l / w))
		var cw := l / k
		for i in k:
			var p := c + a * (-l * 0.5 + (i + 0.5) * cw) + n * (depth + 0.009)
			var sh := 0.86 + 0.14 * float((i * 5) % 3) / 2.0
			st.box(p + Vector3.UP * 0.02, a.abs() * (cw - 0.035) + n.abs() * 0.018 + Vector3.UP * (s.y - 0.16), Color(0, 0, 0, 0), Color(sh, sh, sh))
			st.box(p + a * (cw * 0.34) * (1.0 if i % 2 == 0 else -1.0) + n * 0.02 + Vector3.UP * s.y * 0.12, a.abs() * 0.022 + n.abs() * 0.02 + Vector3.UP * 0.2, Color(0, 0, 0, 0), Color(0.25, 0.25, 0.27))
		_g("black").box(c + n * (depth + 0.004) - Vector3.UP * (s.y * 0.5 - 0.05), a.abs() * l + n.abs() * 0.008 + Vector3.UP * 0.1, Color(0, 0, 0, 0), Color(0.15, 0.15, 0.16))


func _case_edges(c: Vector3, s: Vector3) -> void:
	var st := _g("steel")
	var h := s * 0.5
	for i: float in [-1.0, 1.0]:
		for j: float in [-1.0, 1.0]:
			st.box(c + Vector3(h.x * i, 0, h.z * j), Vector3(0.05, s.y, 0.05))
			st.box(c + Vector3(0, h.y * i, h.z * j), Vector3(s.x + 0.05, 0.05, 0.05))
			st.box(c + Vector3(h.x * i, h.y * j, 0), Vector3(0.05, 0.05, s.z + 0.05))
		_g("black").box(c + Vector3(0, 0.05, (h.z + 0.012) * i), Vector3(0.26, 0.13, 0.024), Color(0, 0, 0, 0), Color(0.3, 0.3, 0.32))


# ---------------------------------------------------------------- props

func _flare(at: Vector3, r: float, c: Color) -> void:
	var g := _g("flare")
	var b := g.v.size()
	for q: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
		g.vert(at, Vector3.UP, q, Vector2(r, c.a), Color.WHITE, c)
	g.ix.append_array([b, b + 1, b + 2, b, b + 2, b + 3])


## The Meshy models keep their shapes; a shader lights the parts that should be lit.
func _props() -> void:
	var kinds := {"chandelier": 0, "barback": 1, "roulette": 2, "table": 3}
	for h in map.find_children("*", "Node3D", true, false):
		if not h.has_meta("prop") or not kinds.has(str(h.get_meta("prop"))):
			continue
		var nm := str(h.get_meta("prop"))
		for n in h.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if not _mats.has(nm):
				var src := mi.mesh.surface_get_material(0) as BaseMaterial3D
				if src == null:
					continue
				var m := _shader("prop")
				m.set_shader_parameter("tex", src.albedo_texture)
				m.set_shader_parameter("nrm", src.normal_texture)
				m.set_shader_parameter("kind", kinds[nm])
				_mats[nm] = m
			mi.set_surface_override_material(0, _mats[nm])
			if nm == "chandelier":
				mi.layers = TOP
				for a: float in [-178.0, -152.5, -113.0, -68.0, -32.0, -3.0, 27.5, 67.0, 112.0, 147.0]:
					var p := mi.global_transform * Vector3(cos(deg_to_rad(a)) * 0.683, -0.05, sin(deg_to_rad(a)) * 0.683)
					_flare(p, 0.32 if h.position.x == 0.0 else 0.22, _l(WARM, 0.45))


# ---------------------------------------------------------------- keeping up with the map

func _process(delta: float) -> void:
	var house := 1.0
	var lamps: Array = map.get("main_lights")
	if lamps.size() > 0:
		house = clampf((lamps[0] as Light3D).light_energy / maxf(float(map.get("_main_base")[lamps[0]]), 0.01), 0.0, 1.0)
	var tubes: Array = map.get("neon")
	var pulse := 1.0
	if tubes.size() > 0:       # the tubes breathe between 0.6 and 1.4
		pulse = 0.55 + 0.45 * clampf((tubes[0] as StandardMaterial3D).emission_energy_multiplier, 0.4, 2.4)
	var confetti := map.get("confetti") as CPUParticles3D
	_party = move_toward(_party, 1.0 if confetti != null and confetti.emitting else 0.0, delta * 2.0)
	var pw := Vector2(house, pulse)
	for nm: String in _mats:
		(_mats[nm] as ShaderMaterial).set_shader_parameter("power", pw)
	(_mats.slots as ShaderMaterial).set_shader_parameter("power", Vector2(house, 0.8 + 0.2 * pulse))
	for nm in ["slots", "bulbs"]:
		(_mats[nm] as ShaderMaterial).set_shader_parameter("party", _party)
	var door := map.get("vault_door") as Node3D
	if _dial != null and door != null:   # the wheel draws back into the door before it slides
		_dial.position.z = 0.02 - 0.45 * clampf(absf(door.position.x - _door_x) * 1.2, 0.0, 1.0)
