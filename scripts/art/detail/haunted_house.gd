extends Node
## Hollow Manor's own dressing (graphics swarm, 2026-12-22): a gothic mansion by candle and
## moonlight. Leaded windows with hoods and shutters, a rose window, eaves, bargeboards, porch
## columns, dormers, chimneys and a tower; panelled, papered rooms with curtains, rugs and
## paintings; chandeliers, a real hearth, and moonlight falling in through the front windows.
## Textures: tools/manor_textures.py.
## Looks only: adds no collision, so it is skipped on servers. --no-detail turns it off for "before" shots.
## Everything still is merged: one mesh per material (and per "casts a shadow or not").

const RM := preload("res://scripts/art/real_mat.gd")
const DIR := "res://assets/textures/haunted_house/"
const HX := 12.2      # outside faces of the house walls
const HZ := 8.2
const IX := 11.8      # inside faces
const IZ := 7.8
const UP := 3.8
const TOP := 7.0
const CELLAR := -3.2
const GABLE := [Vector2(-12.8, 7.0), Vector2(-10.5, 10.2), Vector2(-3.5, 12.6), Vector2(3.5, 12.6), Vector2(10.5, 10.2), Vector2(12.8, 7.0)]

var map: Node3D
var _buf := {}            # [material, shadow] -> Part
var _shadow := false
var _tan := {}            # materials that need tangents
var _pal := {}            # plain one-colour materials -> their place in the shared palette
var _palette: StandardMaterial3D
var _doors: Array = []    # [slamming door block, its drawn panels, height when sunk]
var _moon := Vector3(-0.3, -0.64, -0.7)
var _lamps: Array = []    # [light, base energy, phase, how unsteady]
var _flame: StandardMaterial3D
var _fire: ShaderMaterial
var _t := 0.0
# materials
var wood: Material        # polished moulding
var paint: Material       # peeling paint outdoors
var stone: Material
var siding: Material
var slate: Material
var red: Material
var green: Material
var panel: Material
var iron: Material
var gold: Material
var wax: Material
var shutter: Material
var lit: Material
var dim: Material
var moonlit: Material
var pool: Material
var shaft: ShaderMaterial
var velvet: Material
var black: Material


## A mesh being built.
class Part:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()


static func attach(m: Node3D) -> void:
	if DisplayServer.get_name() == "headless" and not OS.get_cmdline_user_args().has("--detail-test") \
			or OS.get_cmdline_user_args().has("--no-detail"):
		return
	var n: Node = load("res://scripts/art/detail/haunted_house.gd").new()
	n.name = "MapDetail"
	m.add_child(n)


func _ready() -> void:
	set_process(false)
	await get_tree().process_frame   # the map builds itself in its own _ready
	if not is_inside_tree():
		return
	map = get_parent() as Node3D
	if map.get("moon") != null:
		_moon = -(map.moon as Node3D).global_basis.z
	_materials()
	_shadow = true
	_front_and_back()
	_porch()
	_skyline()
	_glasshouse()
	_crypt()
	_posts()
	_shadow = false
	_hedges()
	_rooms()
	_gallery()
	_stair_carpet()
	_windows_inside()
	_hearth()
	_furniture()
	_rugs_and_paintings()
	_fittings()
	_cellar()
	_finish()
	set_process(true)


# ------------------------------------------------------------------ materials

func _tex(n: String) -> Texture2D:
	return load(DIR + n)


func _std(col: Color, rough := 0.7, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	m.metallic_specular = 0.35
	return m


func _pic(n: String, rough := 0.7, bump := "") -> StandardMaterial3D:
	var m := _std(Color.WHITE, rough)
	m.albedo_texture = _tex(n)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if bump != "":
		m.normal_enabled = true
		m.normal_texture = _tex(bump)
		_tan[m] = true
	return m


## Plain colours (iron, brass, wax, soot, cloth ...) are drawn with one shared material that
## looks its colour, gloss and glow up in a strip, so they all go in one draw call.
func _swatch(col: Color, rough: float, metal := 0.0, glow := Color.BLACK) -> Material:
	var m := StandardMaterial3D.new()   # only a key: never drawn
	_pal[m] = [_pal.size(), col, rough, metal, glow]
	return m


func _make_palette() -> void:
	var n := 16
	var a := Image.create_empty(n, 1, false, Image.FORMAT_RGBA8)
	var s := Image.create_empty(n, 1, false, Image.FORMAT_RGBA8)
	var e := Image.create_empty(n, 1, false, Image.FORMAT_RGBA8)
	for k in _pal:
		var p: Array = _pal[k]
		a.set_pixel(p[0], 0, p[1])
		s.set_pixel(p[0], 0, Color(1.0, p[2], p[3]))
		e.set_pixel(p[0], 0, p[4])
	_palette.albedo_texture = ImageTexture.create_from_image(a)
	var st := ImageTexture.create_from_image(s)
	_palette.roughness_texture = st
	_palette.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	_palette.metallic_texture = st
	_palette.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	_palette.metallic = 1.0
	_palette.roughness = 1.0
	_palette.metallic_specular = 0.35
	_palette.emission_enabled = true
	_palette.emission = Color.BLACK
	_palette.emission_texture = ImageTexture.create_from_image(e)
	_palette.emission_energy_multiplier = 1.7
	_palette.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST


func _lit_pic(albedo: String, em: String, energy: float) -> StandardMaterial3D:
	var m := _pic(albedo, 0.6)
	m.metallic_specular = 0.15
	m.emission_enabled = true
	m.emission = Color.BLACK
	m.emission_texture = _tex(em)
	m.emission_energy_multiplier = energy
	return m


func _materials() -> void:
	wood = RM.surface("haunted_house", "moulding", 1.1, {"grime": 0.2, "macro": 0.15})
	paint = RM.surface("haunted_house", "paint", 1.2, {"grime": 0.45, "macro": 0.2, "tint": Color(0.86, 0.87, 0.86)})
	stone = RM.surface("haunted_house", "stone", 1.8, {"grime": 0.5})
	siding = RM.surface("haunted_house", "siding", 2.5, {"grime": 0.6})
	slate = RM.surface("haunted_house", "roof", 2.5, {"grime": 0.3})
	red = RM.surface("haunted_house", "wallpaper", 2.0, {"grime": 0.3})
	green = RM.surface("haunted_house", "wallpaper2", 2.0, {"grime": 0.3})
	panel = _pic("wainscot.jpg", 0.42, "wainscot_n.png")
	_palette = StandardMaterial3D.new()
	iron = _swatch(Color(0.05, 0.05, 0.055), 0.5, 0.6)
	gold = _swatch(Color(0.46, 0.35, 0.19), 0.42, 0.6)
	wax = _swatch(Color(0.85, 0.78, 0.62), 0.6, 0.0, Color(0.42, 0.25, 0.11))
	black = _swatch(Color(0.015, 0.013, 0.012), 0.95)
	shutter = _pic("shutter.jpg", 0.75, "shutter_n.png")
	lit = _lit_pic("win_lit.jpg", "win_lit_e.jpg", 2.0)
	dim = _lit_pic("win_lit.jpg", "win_moon_e.jpg", 0.45)
	moonlit = _lit_pic("win_lit.jpg", "win_moon_e.jpg", 1.7)
	velvet = _std(Color(0.23, 0.028, 0.035), 0.9)
	(velvet as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	var p := StandardMaterial3D.new()
	p.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	p.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	p.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	p.albedo_texture = _tex("win_pool.jpg")
	p.albedo_color = Color(0.13, 0.19, 0.33)
	p.disable_fog = true
	p.cull_mode = BaseMaterial3D.CULL_DISABLED
	pool = p
	shaft = ShaderMaterial.new()
	shaft.shader = preload("res://shaders/manor_shaft.gdshader")
	_flame = StandardMaterial3D.new()
	_flame.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	_flame.albedo_color = Color.BLACK
	_flame.emission_enabled = true
	_flame.emission = Color(1.0, 0.62, 0.24)
	_flame.emission_energy_multiplier = 5.0
	_fire = ShaderMaterial.new()
	_fire.shader = preload("res://shaders/manor_fire.gdshader")


# ------------------------------------------------------------------ building

func _b(mat: Material) -> Part:
	var k := [mat, _shadow and mat in [paint, stone, siding, slate]]   # the rest is too flat or small to matter
	if not _buf.has(k):
		_buf[k] = Part.new()
	return _buf[k]


func _tri(mat: Material, p: Array, n: Array, uv: Array, u2 := Vector2.ZERO) -> void:
	if _pal.has(mat):
		var at := Vector2((float(_pal[mat][0]) + 0.5) / 16.0, 0.5)
		uv = [at, at, at]
		mat = _palette
	var b := _b(mat)
	for i in 3:
		b.v.append(p[i])
		b.n.append(n[i])
		b.uv.append(uv[i])
		b.uv2.append(u2)


## A flat four-sided piece, corners as seen from its front: bottom left, bottom right,
## top right, top left. uv: [left, top, right, bottom].
func _quad(mat: Material, a: Vector3, b: Vector3, c: Vector3, d: Vector3, uv := Rect2(0, 0, 1, 1), u2 := Vector2.ZERO) -> void:
	var n := (b - a).cross(d - a).normalized()
	var ns := [n, n, n]
	var ta := Vector2(uv.position.x, uv.end.y)
	var tb := uv.end
	var tc := Vector2(uv.end.x, uv.position.y)
	var td := uv.position
	_tri(mat, [a, d, c], ns, [ta, td, tc], u2)
	_tri(mat, [a, c, b], ns, [ta, tc, tb], u2)


## A block: middle, size along (right, up, out), and those directions.
func _box(mat: Material, c: Vector3, s: Vector3, basis := Basis.IDENTITY) -> void:
	var x := basis.x * (s.x / 2.0)
	var y := basis.y * (s.y / 2.0)
	var z := basis.z * (s.z / 2.0)
	_quad(mat, c - x - y + z, c + x - y + z, c + x + y + z, c - x + y + z)
	_quad(mat, c + x - y - z, c - x - y - z, c - x + y - z, c + x + y - z)
	_quad(mat, c + x - y + z, c + x - y - z, c + x + y - z, c + x + y + z)
	_quad(mat, c - x - y - z, c - x - y + z, c - x + y + z, c - x + y - z)
	_quad(mat, c - x + y + z, c + x + y + z, c + x + y - z, c - x + y - z)
	_quad(mat, c - x - y - z, c + x - y - z, c + x - y + z, c - x - y + z)


## Directions for something on a wall whose front faces n: right, up, out.
func _on(n: Vector3) -> Basis:
	return Basis(Vector3.UP.cross(n), Vector3.UP, n)


## A flat convex shape (points anticlockwise seen from the front) with thickness.
func _plate(mat: Material, o: Vector3, bas: Basis, pts: Array, thick: float) -> void:
	var area := 0.0
	for i in pts.size():
		area += (pts[i] as Vector2).cross(pts[(i + 1) % pts.size()])
	if (area < 0.0) != (bas.determinant() < 0.0):   # whichever way round it was given
		pts = pts.duplicate()
		pts.reverse()
	var f: Array = []
	var k: Array = []
	for p in pts:
		var q: Vector3 = o + bas.x * p.x + bas.y * p.y
		f.append(q + bas.z * thick)
		k.append(q)
	var n := pts.size()
	for i in range(1, n - 1):
		_tri(mat, [f[0], f[i + 1], f[i]], [bas.z, bas.z, bas.z], [Vector2.ZERO, Vector2.ONE, Vector2.RIGHT])
		_tri(mat, [k[0], k[i], k[i + 1]], [-bas.z, -bas.z, -bas.z], [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE])
	for i in n:
		var j := (i + 1) % n
		_quad(mat, f[j], f[i], k[i], k[j])


## A straight bar between two points on a plate-like plane: w across, d thick (along out).
func _bar(mat: Material, a: Vector3, b: Vector3, w: float, d: float, out: Vector3) -> void:
	var x := (b - a).normalized()
	_box(mat, (a + b) / 2.0, Vector3(a.distance_to(b), w, d), Basis(x, out.cross(x).normalized(), out))


## A turned shape: profile of [radius, height] from bottom to top round an upright axis.
func _turned(mat: Material, at: Vector3, prof: Array, sides := 10, bas := Basis.IDENTITY) -> void:
	for i in prof.size() - 1:
		var r0: float = prof[i][0]
		var y0: float = prof[i][1]
		var r1: float = prof[i + 1][0]
		var y1: float = prof[i + 1][1]
		var slope := Vector2(y1 - y0, r0 - r1).normalized()   # out, up
		for k in sides:
			var a0 := TAU * k / sides
			var a1 := TAU * (k + 1) / sides
			var d0 := Vector3(cos(a0), 0, -sin(a0))
			var d1 := Vector3(cos(a1), 0, -sin(a1))
			var n0 := bas * (d0 * slope.x + Vector3.UP * slope.y).normalized()
			var n1 := bas * (d1 * slope.x + Vector3.UP * slope.y).normalized()
			var p := [at + bas * (d0 * r0 + Vector3.UP * y0), at + bas * (d1 * r0 + Vector3.UP * y0), at + bas * (d1 * r1 + Vector3.UP * y1), at + bas * (d0 * r1 + Vector3.UP * y1)]
			var u0 := float(k) / sides
			var u1 := float(k + 1) / sides
			if r1 > 0.0001:
				_tri(mat, [p[0], p[3], p[2]], [n0, n0, n1], [Vector2(u0, 1), Vector2(u0, 0), Vector2(u1, 0)])
			if r0 > 0.0001:
				_tri(mat, [p[0], p[2], p[1]], [n0, n1, n1], [Vector2(u0, 1), Vector2(u1, 0), Vector2(u1, 1)])


func _finish() -> void:
	_make_palette()
	for k in _buf:
		var b: Part = _buf[k]
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = b.v
		arr[Mesh.ARRAY_NORMAL] = b.n
		arr[Mesh.ARRAY_TEX_UV] = b.uv
		arr[Mesh.ARRAY_TEX_UV2] = b.uv2
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		if _tan.has(k[0]):
			var st := SurfaceTool.new()
			st.create_from(mesh, 0)
			st.generate_tangents()
			mesh = st.commit()
		var mi := MeshInstance3D.new()
		mi.name = "Manor"
		mi.mesh = mesh
		mi.material_override = k[0]
		if not k[1]:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		map.add_child(mi)
		if map is CSGBox3D and not map.has_meta("secret"):
			_doors.append([map, mi, map.position.y])
	if OS.get_cmdline_user_args().has("--detail-test"):
		var t := 0
		for k in _buf:
			t += (_buf[k] as Part).v.size() / 3
		print("MANOR meshes=%d tris=%d" % [_buf.size(), t])
	_buf.clear()


# ------------------------------------------------------------------ outside

## A leaded gothic window on an outside wall. c is on the wall's face.
func _window(c: Vector3, n: Vector3, w: float, h: float, glass: Material, sill := 0.17, crooked := 0.0) -> void:
	var o := _on(n)
	var x := o.x
	var y := Vector3.UP
	var g := c + n * 0.045
	_quad(glass, g - x * w / 2 - y * h / 2, g + x * w / 2 - y * h / 2, g + x * w / 2 + y * h / 2, g - x * w / 2 + y * h / 2)
	for s: float in [-1.0, 1.0]:
		_box(paint, c + x * s * (w / 2 + 0.05) + n * 0.055, Vector3(0.11, h + 0.04, 0.11), o)
		_box(paint, c + x * s * (w / 2 - 0.04) - y * (h / 2 + 0.17) + n * 0.06, Vector3(0.09, 0.16, 0.12), o)
		# shutter, some hanging by one hinge
		var tilt := crooked * s
		var so := Basis(o.z, tilt) * o
		var sc := c + x * s * (w / 2 + 0.3) + n * 0.045 - y * absf(tilt) * 0.5
		_box(iron, sc - n * 0.004, Vector3(0.34, h, 0.03), so)
		var f := sc + n * 0.02
		var sx := so.x * 0.17
		var sy := so.y * h / 2
		_quad(shutter, f - sx - sy, f + sx - sy, f + sx + sy, f - sx + sy)
	_box(paint, c - y * (h / 2 + 0.05) + n * sill / 2, Vector3(w + 0.34, 0.09, sill), o)
	# steep pointed hood
	var hw := w / 2 + 0.16
	var hy := h / 2 - 0.02
	_plate(paint, c + y * hy, o, [Vector2(-hw, 0), Vector2(hw, 0), Vector2(0, 0.36)], 0.07)
	for s: float in [-1.0, 1.0]:
		_bar(paint, c + y * (hy + 0.0) + x * s * (hw + 0.06) + n * 0.09, c + y * (hy + 0.40) + n * 0.09, 0.075, 0.16, n)


func _front_and_back() -> void:
	# which windows have a light in them
	var i := 0
	for z: float in [HZ, -HZ]:
		var n := Vector3(0, 0, signf(z))
		for x: float in [-8.0, -4.5, 4.5, 8.0]:
			for y: float in [1.75, 5.4]:
				i += 1
				var on: bool = not i in [3, 8, 10, 13]
				_window(Vector3(x, y, z), n, 0.9, 1.95, lit if on else dim, 0.17, 0.09 if i in [5, 11] else 0.0)
		# belt between the floors, eaves board and brackets
		_box(paint, Vector3(0, UP + 0.08, z + n.z * 0.05), Vector3(24.5, 0.24, 0.1))
		_box(paint, Vector3(0, UP + 0.22, z + n.z * 0.08), Vector3(24.6, 0.05, 0.16))
		_box(paint, Vector3(0, TOP - 0.1, z + n.z * 0.13), Vector3(24.9, 0.16, 0.26))
		for k in 37:
			var bx := -11.88 + k * 0.66
			_box(paint, Vector3(bx, TOP - 0.3, z + n.z * 0.1), Vector3(0.1, 0.26, 0.2))
		_bargeboard(n, 8.5 if n.z > 0 else -8.5)
		for x: float in [-HX, HX]:   # corner boards
			_box(paint, Vector3(x - signf(x) * 0.12, TOP / 2.0, z + n.z * 0.03), Vector3(0.34, TOP, 0.06))
			_box(paint, Vector3(x + signf(x) * 0.03, TOP / 2.0, z - n.z * 0.12), Vector3(0.06, TOP, 0.34))
	# stone footing, and painted strips over the joints either side of the hall
	for r in [[-12.3, -7.25, 1.0], [-5.25, -1.4, 1.0], [1.4, 12.3, 1.0], [-12.3, -1.2, -1.0], [1.2, 5.25, -1.0], [7.25, 12.3, -1.0]]:
		_box(stone, Vector3((r[0] + r[1]) / 2, 0.15, r[2] * (HZ + 0.045)), Vector3(r[1] - r[0], 0.42, 0.09))
	for r in [[1.0, 5.1, 8.3], [1.0, -2.85, 5.1]]:
		_box(stone, Vector3(HX + 0.045, 0.15, (r[1] + r[2]) / 2), Vector3(0.09, 0.42, r[2] - r[1]))
	for x: float in [-3.0, 3.0]:
		for s: float in [-1.0, 1.0]:
			_box(paint, Vector3(x, 1.95, s * (HZ + 0.04)), Vector3(0.26, 3.5, 0.08))
	for z: float in [0.6, 5.0]:
		_window(Vector3(HX, 5.4, z), Vector3.RIGHT, 0.9, 1.95, lit if z > 1.0 else dim, 0.1)
	for z: float in [-5.4, -1.8, 5.6]:
		_window(Vector3(-HX, 5.45, z), Vector3.LEFT, 0.9, 1.95, lit if z < -3.0 or z > 3.0 else dim, 0.1)
	# the rose window over the porch
	var rose := _lit_pic("rose.png", "rose_e.jpg", 1.7)
	rose.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	rose.alpha_scissor_threshold = 0.5
	for s: float in [1.0, -1.0]:
		var n := Vector3(0, 0, s)
		var c: Vector3 = Vector3(0, 5.45, HZ + 0.05 if s > 0 else IZ - 0.05)
		var o := _on(n)
		var r := 1.05
		_quad(rose, c - o.x * r - o.y * r, c + o.x * r - o.y * r, c + o.x * r + o.y * r, c - o.x * r + o.y * r)
		_ring(stone if s > 0 else wood, c, o, 1.10, 1.10, 0.16, 0.2, 24)
	# side doors and front door: cased, with a pointed hood
	_doorcase(Vector3(-6.25, 0, HZ), Vector3.BACK, 1.6, 2.5)
	_doorcase(Vector3(6.25, 0, -HZ), Vector3.FORWARD, 1.6, 2.5)
	_doorcase(Vector3(0, 0, -HZ), Vector3.FORWARD, 2.0, 2.6)
	_doorcase(Vector3(0, 0, HZ), Vector3.BACK, 2.4, 2.75, false)
	# attic: the house's eyes, now leaded glass under heavy brows, and timber framing
	var eyes: StandardMaterial3D = map.get("eyes")
	if eyes != null:
		eyes.albedo_color = Color(0.02, 0.02, 0.025)
		eyes.emission_texture = _tex("eye_e.jpg")
		eyes.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		eyes.roughness = 0.4
		for b in map.find_children("*", "CSGBox3D", true, false):
			if (b as CSGBox3D).material == eyes:
				(b as CSGBox3D).visible = false
		for s: float in [-1.0, 1.0]:
			var o := Basis(Vector3.BACK, 0.30 * s)
			var c := Vector3(2.75 * s, 9.75, 8.66)
			var q: Array = []
			for k in 11:
				var u := -1.0 + 0.2 * k
				q.append(Vector2(u * 1.17, (1.0 - pow(absf(u), 1.7)) * 0.70))
			for k in 10:   # the glass, in upright strips between the lids
				var q0: Vector2 = q[k]
				var q1: Vector2 = q[k + 1]
				var at := func(p: Vector2, v: float) -> Array:
					var e := Vector2(p.x, p.y * v - 0.085)
					return [c + o.x * e.x + o.y * e.y, Vector2(0.5 + e.x / 2.3, 0.5 - e.y / 1.72)]
				var g := [at.call(q0, -1.0), at.call(q1, -1.0), at.call(q1, 1.0), at.call(q0, 1.0)]
				var nn := [Vector3.BACK, Vector3.BACK, Vector3.BACK]
				_tri(eyes, [g[0][0], g[3][0], g[2][0]], nn, [g[0][1], g[3][1], g[2][1]])
				_tri(eyes, [g[0][0], g[2][0], g[1][0]], nn, [g[0][1], g[2][1], g[1][1]])
				for v: float in [1.0, -1.0]:
					var a: Vector3 = c + o.x * q[k].x + o.y * (q[k].y * v - 0.085)
					var b2: Vector3 = c + o.x * q[k + 1].x + o.y * (q[k + 1].y * v - 0.085)
					_bar(paint, a + Vector3.BACK * 0.04, b2 + Vector3.BACK * 0.04, 0.17 if v > 0 else 0.11, 0.2 if v > 0 else 0.12, Vector3.BACK)
			_bar(paint, c - o.x * 1.5 * -s + o.y * 0.90 + Vector3.BACK * 0.08, c + o.x * 1.35 * -s + o.y * 0.74 + Vector3.BACK * 0.08, 0.2, 0.3, Vector3.BACK)
	var fz := 8.64
	for bar in [[-11.6, 8.1, 11.6, 8.1], [-9.3, 10.75, 9.3, 10.75], [0, 8.1, 0, 12.4], [-5.6, 8.1, -5.6, 10.75], [5.6, 8.1, 5.6, 10.75],
			[-9.9, 8.1, -5.7, 10.7], [9.9, 8.1, 5.7, 10.7], [-1.5, 8.1, 0, 9.4], [1.5, 8.1, 0, 9.4]]:
		_bar(paint, Vector3(bar[0], bar[1], fz), Vector3(bar[2], bar[3], fz), 0.2, 0.1, Vector3.BACK)


## Boards up the edge of the gable with pointed drops under them, and a spike at each break.
func _bargeboard(n: Vector3, z: float) -> void:
	var zz := z + n.z * 0.16
	for i in GABLE.size() - 1:
		var a := Vector3(GABLE[i].x, GABLE[i].y, zz)
		var b := Vector3(GABLE[i + 1].x, GABLE[i + 1].y, zz)
		var d := (b - a).normalized()
		var up := Vector3(-d.y, d.x, 0)
		_bar(paint, a - d * 0.05 - up * 0.12, b + d * 0.05 - up * 0.12, 0.36, 0.1, Vector3.BACK)
		_bar(slate, a - d * 0.1 + up * 0.1, b + d * 0.1 + up * 0.1, 0.1, 0.44, Vector3.BACK)
		var m := int(a.distance_to(b) / 0.5)
		for k in m:
			var p := a + d * (k + 0.5) * a.distance_to(b) / m - up * 0.29
			var o := Basis(d, up, Vector3.BACK)
			_plate(paint, p - Vector3.BACK * 0.03, o, [Vector2(-0.2, 0), Vector2(0, -0.26), Vector2(0.2, 0)], 0.06)
	for p in [GABLE[1], GABLE[4]]:
		_spike(Vector3(p.x, p.y + 0.1, zz), 1.1)


func _spike(at: Vector3, h: float) -> void:
	_turned(iron, at, [[0.07, 0.0], [0.07, h * 0.2], [0.13, h * 0.3], [0.05, h * 0.4], [0.04, h * 0.55], [0.09, h * 0.62], [0.03, h * 0.7], [0.0, h]], 6)


## A ring of short straight pieces (oval), standing on a wall.
func _ring(mat: Material, c: Vector3, o: Basis, rx: float, ry: float, w: float, d: float, sides: int) -> void:
	for k in sides:
		var a := TAU * k / sides
		var b := TAU * (k + 1.04) / sides
		_bar(mat, c + o.x * cos(a) * rx + o.y * sin(a) * ry, c + o.x * cos(b) * rx + o.y * sin(b) * ry, w, d, o.z)


func _doorcase(c: Vector3, n: Vector3, w: float, h: float, hood := true) -> void:
	var o := _on(n)
	for s: float in [-1.0, 1.0]:
		_box(paint, c + o.x * s * (w / 2 + 0.10) + Vector3.UP * h / 2 + n * 0.06, Vector3(0.18, h, 0.12), o)
		_box(paint, c + o.x * s * (w / 2 + 0.10) + Vector3.UP * (h - 0.05) + n * 0.09, Vector3(0.24, 0.12, 0.18), o)
	_box(paint, c + Vector3.UP * (h + 0.1) + n * 0.07, Vector3(w + 0.44, 0.2, 0.14), o)
	_box(paint, c + Vector3.UP * (h + 0.22) + n * 0.1, Vector3(w + 0.56, 0.06, 0.22), o)
	if hood:
		var hw := w / 2 + 0.24
		_plate(paint, c + Vector3.UP * (h + 0.24), o, [Vector2(-hw, 0), Vector2(hw, 0), Vector2(0, 0.62)], 0.08)
		for s: float in [-1.0, 1.0]:
			_bar(paint, c + Vector3.UP * (h + 0.24) + o.x * s * (hw + 0.05) + n * 0.12, c + Vector3.UP * (h + 0.90) + n * 0.12, 0.1, 0.24, n)


func _porch() -> void:
	var z := 11.6
	for x: float in [-3.6, 3.6]:
		_turned(paint, Vector3(x, 0.3, z - 0.2), [[0.0, 0.0], [0.31, 0.0], [0.31, 0.16], [0.25, 0.2], [0.27, 0.27], [0.2, 0.34], [0.2, 0.9], [0.225, 0.94], [0.2, 0.98],
			[0.18, 2.35], [0.22, 2.4], [0.2, 2.46], [0.29, 2.66], [0.31, 2.7], [0.31, 2.9]], 12)
		# curved brackets under the roof edge
		for d in [Vector3(-signf(x), 0, 0), Vector3(0, 0, -1)]:
			var o := Basis(d, Vector3.UP, d.cross(Vector3.UP))
			var c: Vector3 = Vector3(x, 3.2, z - 0.2) + d * 0.16 - o.z * 0.04
			var last := Vector2(0.0, -0.75)
			for k in range(1, 7):
				var a := PI / 2.0 * k / 6.0
				var p := Vector2(0.95 * (1.0 - cos(a)), -0.75 * (1.0 - sin(a)))
				_plate(paint, c, o, [Vector2(last.x, last.y), Vector2(p.x, p.y), Vector2(p.x, 0), Vector2(last.x, 0)], 0.08)
				last = p
	# frieze, teeth and a gabled roof over it
	_box(paint, Vector3(0, 3.3, z + 0.14), Vector3(8.6, 0.32, 0.1))
	for s: float in [-1.0, 1.0]:
		_box(paint, Vector3(s * 4.24, 3.3, 9.9), Vector3(0.1, 0.32, 3.5))
	for k in 29:
		_box(paint, Vector3(-4.2 + k * 0.3, 3.21, z + 0.22), Vector3(0.13, 0.12, 0.08))
	var rise := 0.98
	_plate(siding, Vector3(0, 3.44, z), Basis.IDENTITY, [Vector2(-4.2, 0), Vector2(4.2, 0), Vector2(0, rise)], 0.12)
	for s: float in [-1.0, 1.0]:
		var lo := Vector3(s * 4.55, 3.56, 0)
		var hi := Vector3(0, 3.56 + rise + 0.05, 0)
		var f := Vector3(0, 0, z + 0.32)
		var k := Vector3(0, 0, HZ + 0.02)
		if s < 0:
			_quad(slate, lo + k, lo + f, hi + f, hi + k)
		else:
			_quad(slate, lo + f, lo + k, hi + k, hi + f)
		_bar(paint, lo + f - Vector3.UP * 0.06, hi + f - Vector3.UP * 0.06, 0.18, 0.12, Vector3.BACK)
	_ring(paint, Vector3(0, 3.86, z + 0.15), Basis.IDENTITY, 0.26, 0.26, 0.07, 0.1, 12)
	_spike(Vector3(0, 3.44 + rise + 0.05, z + 0.3), 0.8)


## What stands against the sky: tower, chimneys, dormers, cresting. All above the play space.
func _skyline() -> void:
	# tower rising out of the front gable
	var c := Vector3(0, 0, 6.95)
	var w := 3.5
	_box(siding, c + Vector3.UP * 14.0, Vector3(w, 4.0, w))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_box(paint, c + Vector3(sx * w / 2, 14.0, sz * w / 2), Vector3(0.26, 4.0, 0.26))
			_spike(c + Vector3(sx * (w / 2 + 0.1), 16.2, sz * (w / 2 + 0.1)), 1.5)
	_box(paint, c + Vector3.UP * 12.75, Vector3(w + 0.3, 0.22, w + 0.3))
	_box(paint, c + Vector3.UP * 15.85, Vector3(w + 0.4, 0.2, w + 0.4))
	_box(paint, c + Vector3.UP * 16.08, Vector3(w + 0.8, 0.26, w + 0.8))
	for n in [Vector3.BACK, Vector3.FORWARD, Vector3.LEFT, Vector3.RIGHT]:
		var o := _on(n)
		for s: float in [-0.72, 0.72]:
			_window(c + n * (w / 2) + o.x * s + Vector3.UP * 14.25, n, 0.72, 1.9, lit, 0.14)
	# spire: flared foot, then steep
	var r := (w + 0.9) / 2.0
	var ring := [[r, 16.2], [r * 0.72, 17.3], [r * 0.40, 19.8], [0.05, 22.6]]
	for i in 3:
		for n in [Vector3.BACK, Vector3.FORWARD, Vector3.LEFT, Vector3.RIGHT]:
			var o := _on(n)
			var a: Vector3 = c + (n - o.x) * ring[i][0] + Vector3.UP * ring[i][1]
			var b: Vector3 = c + (n + o.x) * ring[i][0] + Vector3.UP * ring[i][1]
			var e: Vector3 = c + (n + o.x) * ring[i + 1][0] + Vector3.UP * ring[i + 1][1]
			var d: Vector3 = c + (n - o.x) * ring[i + 1][0] + Vector3.UP * ring[i + 1][1]
			_quad(slate, a, b, e, d)
	_spike(c + Vector3.UP * 22.4, 2.2)
	# chimneys
	for p in [Vector3(-8.7, 0, 5.6), Vector3(8.7, 0, 5.6), Vector3(-6.5, 0, -5.8), Vector3(8.2, 0, -5.0)]:
		var top := 15.0 if p.z > 0 else 14.6
		_box(stone, Vector3(p.x, (10.0 + top) / 2, p.z), Vector3(1.5, top - 10.0, 1.0))
		_box(stone, Vector3(p.x, top - 0.55, p.z), Vector3(1.66, 0.16, 1.16))
		_box(stone, Vector3(p.x, top + 0.08, p.z), Vector3(1.86, 0.26, 1.36))
		_box(stone, Vector3(p.x, top - 0.12, p.z), Vector3(1.7, 0.18, 1.2))
		for s: float in [-0.42, 0.42]:
			_turned(paint, Vector3(p.x + s, top + 0.2, p.z), [[0.24, 0], [0.2, 0.1], [0.17, 0.75], [0.23, 0.8], [0.23, 0.92], [0.12, 0.92]], 8)
	# cresting along the two roof breaks
	for x: float in [-3.5, 3.5]:
		_box(iron, Vector3(x, 12.68, 0), Vector3(0.08, 0.08, 16.8))
		for k in 42:
			_plate(iron, Vector3(x - 0.02, 12.7, -8.2 + k * 0.4), Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT), [Vector2(-0.13, 0), Vector2(0.13, 0), Vector2(0, 0.42)], 0.04)
	# dormers down both long slopes
	for s: float in [-1.0, 1.0]:
		var n := Vector3(s, 0, 0)
		var o := _on(n)
		for z: float in [-5.4, -0.2, 5.0]:
			var f := Vector3(s * 12.35, 8.55, z)
			_box(siding, f - n * 0.9, Vector3(1.5, 1.9, 1.8), o)
			_window(f - Vector3.UP * 0.12, n, 0.72, 1.35, lit if z != -0.2 else dim, 0.12)
			_plate(siding, f + Vector3.UP * 0.95 - n * 0.06, o, [Vector2(-0.75, 0), Vector2(0.75, 0), Vector2(0, 0.95)], 0.06)
			for q: float in [-1.0, 1.0]:
				var lo := f + Vector3.UP * 0.82 + o.x * q * 0.98
				var hi := f + Vector3.UP * 2.02
				var back := -n * 2.3
				var fr := n * 0.22
				if q < 0:
					_quad(slate, lo + back, lo + fr, hi + fr, hi + back)
				else:
					_quad(slate, lo + fr, lo + back, hi + back, hi + fr)
				_bar(paint, lo + fr - Vector3.UP * 0.05, hi + fr - Vector3.UP * 0.05, 0.15, 0.08, n)
			_spike(f + Vector3.UP * 2.0 + n * 0.2, 0.7)


## West wing: iron glazing bars, old dirty panes, a cornice and dead palms.
func _glasshouse() -> void:
	var x0 := -21.5
	var x1 := -12.2
	var z0 := -7.0
	var z1 := 5.0
	var verdigris := _swatch(Color(0.12, 0.17, 0.15), 0.6, 0.3)
	var glass := _pic("pane.png", 0.12)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	glass.metallic_specular = 0.7
	# [start, along, length, door middle or -1, outwards]
	for side in [[Vector3(x0, 0, z0), Vector3.RIGHT, x1 - x0, -1.0, Vector3.FORWARD], [Vector3(x0, 0, z1), Vector3.RIGHT, x1 - x0, -17.0 - x0, Vector3.BACK],
			[Vector3(x0, 0, z0), Vector3.BACK, z1 - z0, -1.0 - z0, Vector3.LEFT]]:
		var a: Vector3 = side[0]
		var dir: Vector3 = side[1]
		var ln: float = side[2]
		var door: float = side[3]
		var n: Vector3 = side[4]
		var o := _on(n)
		var bays := int(ln / 1.5)
		var bw := ln / bays
		for i in bays * 2:
			var s0 := i * bw / 2
			var s1 := s0 + bw / 2
			if door > 0.0:
				if s1 <= door - 1.4 or s0 >= door + 1.4:
					pass
				elif s0 < door - 1.4:
					s1 = door - 1.4
				elif s1 > door + 1.4:
					s0 = door + 1.4
				else:
					continue
			var m0 := a + dir * (s0 if o.x.dot(dir) > 0 else s1) + n * 0.03
			var m1 := a + dir * (s1 if o.x.dot(dir) > 0 else s0) + n * 0.03
			for row in [[1.12, 1.86], [1.86, 2.3]]:
				_quad(glass, m0 + Vector3.UP * row[0], m1 + Vector3.UP * row[0], m1 + Vector3.UP * row[1], m0 + Vector3.UP * row[1])
			_box(verdigris, (m0 + m1) / 2 + Vector3.UP * 1.86, Vector3(s1 - s0, 0.045, 0.06), o)
			if i % 2 == 0 and s1 - s0 > 0.4 and s1 < ln - 0.1:
				_box(verdigris, a + dir * s1 + n * 0.02 + Vector3.UP * 1.7, Vector3(0.045, 1.2, 0.06), o)
			# little arches in the head of each light
			for q: float in [-1.0, 1.0]:
				var mid := (m0 + m1) / 2
				_plate(verdigris, mid + o.x * q * (s1 - s0) / 2 + Vector3.UP * 2.3, o, [Vector2(0, 0), Vector2(0, -0.2), Vector2(-q * 0.2, 0)] if q < 0 else [Vector2(0, 0), Vector2(-0.2, 0), Vector2(0, -0.2)], 0.03)
		# sill cap, frieze panels, cornice and brackets
		var runs := [[0.0, ln]] if door < 0.0 else [[0.0, door - 1.4], [door + 1.4, ln]]
		for r in runs:
			_box(stone, a + dir * (r[0] + r[1]) / 2 + Vector3.UP * 1.1, Vector3(r[1] - r[0] + 0.02, 0.1, 0.42), o)
		var mid2 := a + dir * ln / 2
		_box(paint, mid2 + n * 0.17 + Vector3.UP * 2.42, Vector3(ln + 0.3, 0.2, 0.08), o)
		_box(paint, mid2 + n * 0.17 + Vector3.UP * 3.4, Vector3(ln + 0.3, 0.12, 0.08), o)
		_box(paint, mid2 + n * 0.24 + Vector3.UP * 3.62, Vector3(ln + 0.5, 0.14, 0.24), o)
		for i in int(ln / 0.75) + 1:
			var p := a + dir * (i * ln / int(ln / 0.75))
			_box(paint, p + n * 0.2 + Vector3.UP * 3.46, Vector3(0.1, 0.24, 0.14), o)
			if i % 2 == 0:
				_box(paint, p + n * 0.165 + Vector3.UP * 2.95, Vector3(0.16, 0.95, 0.07), o)
	_shadow = false
	var fr := _pic("frond.png", 0.85)
	fr.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	fr.alpha_scissor_threshold = 0.4
	fr.cull_mode = BaseMaterial3D.CULL_DISABLED
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for p in [Vector3(-20.6, 0.8, -6.1), Vector3(-20.6, 0.8, 4.1), Vector3(-13.2, 0.8, 4.1), Vector3(-13.2, 0.8, -6.1)]:
		var into: Vector3 = (Vector3(-17, 0.8, -1) - p).normalized()
		for k in 8:
			var yaw := atan2(into.x, into.z) + rng.randf_range(-1.9, 1.9)
			var d := Vector3(sin(yaw), 0, cos(yaw))
			var side := Vector3.UP.cross(d) * rng.randf_range(0.2, 0.27)
			var at: Vector3 = p
			var pitch := rng.randf_range(1.0, 1.4)
			var ln := rng.randf_range(0.36, 0.5)
			for q in 4:
				var nx := at + (d * cos(pitch) + Vector3.UP * sin(pitch)) * ln
				_quad(fr, at - side, at + side, nx + side, nx - side, Rect2(0, 0.75 - q * 0.25, 1, 0.25))
				at = nx
				pitch -= rng.randf_range(0.45, 0.75)
	_shadow = true


## The garden crypt: buttresses, pointed doorways and a steep slate roof on the old block.
func _crypt() -> void:
	var c := Vector3(17, 0, -16)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var p := c + Vector3(sx * 3.0, 0, sz * 2.5)
			_box(stone, p + Vector3.UP * 0.9, Vector3(0.62, 1.8, 0.62))
			_box(stone, p + Vector3.UP * 1.45, Vector3(0.5, 2.9, 0.5))
			_box(stone, p + Vector3.UP * 1.82, Vector3(0.7, 0.1, 0.7))
			_spike(p + Vector3(sx * 0.15, 3.05, sz * 0.15), 1.1)
	_box(stone, c + Vector3.UP * 2.7, Vector3(6.5, 0.16, 5.5))
	var rise := 2.1
	for s: float in [-1.0, 1.0]:
		var n := Vector3(s, 0, 0)
		_plate(stone, c + Vector3(s * 3.05, 3.1, 0), _on(n), [Vector2(-2.6, 0), Vector2(2.6, 0), Vector2(0, rise)], 0.2)
		_ring(paint, c + Vector3(s * 3.27, 3.75, 0), _on(n), 0.42, 0.42, 0.12, 0.1, 12)
		var q := c + Vector3(s * 3.27, 3.75, 0)
		var o := _on(n)
		var hole: Array = []
		for k in 12:
			hole.append(Vector2(cos(TAU * k / 12), sin(TAU * k / 12)) * 0.42)
		_plate(black, q, o, hole, 0.01)
		_bar(paint, q - o.x * 0.4 + n * 0.03, q + o.x * 0.4 + n * 0.03, 0.07, 0.06, n)
		_bar(paint, q - o.y * 0.4 + n * 0.03, q + o.y * 0.4 + n * 0.03, 0.07, 0.06, n)
		var lo := Vector3(0, 3.06, s * 2.98)
		var hi := Vector3(0, 3.1 + rise + 0.12, 0)
		var x := Vector3(3.5, 0, 0)
		if s > 0:
			_quad(slate, c + lo - x, c + lo + x, c + hi + x, c + hi - x)
		else:
			_quad(slate, c + lo + x, c + lo - x, c + hi - x, c + hi + x)
		for e: float in [-1.0, 1.0]:
			_bar(paint, c + lo + x * e * 0.99, c + hi + x * e * 0.99, 0.2, 0.14, Vector3.RIGHT)
	_box(paint, c + Vector3.UP * (3.1 + rise + 0.14), Vector3(7.1, 0.12, 0.2))
	for e: float in [-3.45, 0.0, 3.45]:
		_spike(c + Vector3(e, 3.1 + rise + 0.15, 0), 1.0)
	_doorcase(c + Vector3(-1.2, 0, 2.62), Vector3.BACK, 1.6, 2.2)
	_doorcase(c + Vector3(-3.13, 0, 0), Vector3.LEFT, 1.6, 2.2)
	# blind pointed niches in the plain walls
	for q in [[Vector3(1.5, 0, 2.63), Vector3.BACK], [Vector3(-1.5, 0, -2.63), Vector3.FORWARD], [Vector3(1.5, 0, -2.63), Vector3.FORWARD], [Vector3(3.13, 0, 0), Vector3.RIGHT]]:
		_window(c + q[0] + Vector3.UP * 1.45, q[1], 0.8, 1.75, dim, 0.12)


## Caps on the garden's stone gateposts.
func _posts() -> void:
	for x in range(-24, 25, 8):
		for z: float in [-22.0, 26.0]:
			var p := Vector3(x, 2.0, z)
			_box(stone, p + Vector3.UP * 0.04, Vector3(0.8, 0.14, 0.8))
			_box(stone, p + Vector3.UP * 0.15, Vector3(0.64, 0.1, 0.64))
			_turned(stone, p + Vector3.UP * 0.2, [[0.14, 0.0], [0.1, 0.08], [0.24, 0.2], [0.29, 0.34], [0.24, 0.49], [0.1, 0.58], [0.0, 0.62]], 10)


func _hedges() -> void:
	var leaf := _pic("hedge_card.png", 0.85)
	leaf.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	leaf.alpha_scissor_threshold = 0.45
	leaf.cull_mode = BaseMaterial3D.CULL_DISABLED
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for h in [[Vector3(-17, 0, 10), Vector3(1.4, 1.6, 5)], [Vector3(17, 0, -1), Vector3(1.4, 1.6, 5)], [Vector3(6, 0, -17), Vector3(7, 1.6, 1.4)]]:
		var c: Vector3 = h[0]
		var s: Vector3 = h[1]
		for n in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
			var o := _on(n)
			var ln := s.x if absf(n.z) > 0.5 else s.z
			var off := s.z / 2 if absf(n.z) > 0.5 else s.x / 2
			var m := int(ln / 0.42)
			for y: float in [0.45, 0.95, 1.38]:
				for k in m + 1:
					var p: Vector3 = c + n * (off - 0.05) + o.x * (-ln / 2 + ln * k / m + rng.randf_range(-0.1, 0.1)) + Vector3.UP * (y + rng.randf_range(-0.1, 0.1))
					var lean := rng.randf_range(0.12, 0.3)
					var hw := 0.4
					var top: Vector3 = p + Vector3.UP * rng.randf_range(0.36, 0.5) + n * lean
					var tw := o.x.rotated(Vector3.UP, rng.randf_range(-0.4, 0.4)) * hw
					_quad(leaf, p - tw - Vector3.UP * 0.12, p + tw - Vector3.UP * 0.12, top + tw, top - tw)


# ------------------------------------------------------------------ inside

## Paper and panelling along one wall. a to b: the wall's face (x, z); openings:
## [from, to, height] in metres from a. Seen from the room, a is on the left.
func _wall(a: Vector2, b: Vector2, y0: float, y1: float, paper: Material, doors := [], high := 1.0) -> void:
	var p := Vector3(a.x, 0, a.y)
	var d := (Vector3(b.x, 0, b.y) - p)
	var ln := d.length()
	d /= ln
	var n := d.cross(Vector3.UP)
	var u := Vector3.UP
	var at := 0.0
	var list: Array = doors.duplicate()
	list.append([ln, ln, 0.0])
	for o in list:
		var e: float = o[0]
		if e - at > 0.05:
			var q := p + n * 0.014
			_quad(paper, q + d * at + u * y0, q + d * e + u * y0, q + d * e + u * y1, q + d * at + u * y1)
			var s0 := at + (0.11 if at > 0.0 else 0.0)
			var s1 := e - (0.11 if e < ln else 0.0)
			if s1 - s0 > 0.25:
				var k := maxf(1.0, roundf((s1 - s0) / 0.82))
				q = p + n * 0.028
				_quad(panel, q + d * s0 + u * y0, q + d * s1 + u * y0, q + d * s1 + u * (y0 + high), q + d * s0 + u * (y0 + high), Rect2(0, 0, k, 1))
				var m := p + d * (s0 + s1) / 2
				var bas := Basis(d, u, n)
				_box(wood, m + n * 0.03 + u * (y0 + high + 0.02), Vector3(s1 - s0, 0.05, 0.075), bas)
				_box(wood, m + n * 0.025 + u * (y0 + high - 0.03), Vector3(s1 - s0, 0.05, 0.05), bas)
				if y1 - y0 > 2.6:
					_box(gold, m + n * 0.022 + u * (y1 - 0.42), Vector3(s1 - s0, 0.03, 0.035), bas)
		if o[2] > 0.0:
			var q := p + n * 0.014
			_quad(paper, q + d * o[0] + u * (y0 + o[2] + 0.0), q + d * o[1] + u * (y0 + o[2]), q + d * o[1] + u * y1, q + d * o[0] + u * y1)
		at = o[1]


func _rooms() -> void:
	var f := 0.1
	var c := 3.5
	var h := 2.4      # door heads above the floor
	var t := 0.15
	var w := 3.15
	# library (green), kitchen (green), parlour and dining room (red)
	_wall(Vector2(-IX, IZ), Vector2(-IX, t), f, c, green)
	_wall(Vector2(-w, IZ), Vector2(-IX, IZ), f, c, green, [[2.3, 3.9, h]])
	_wall(Vector2(-IX, t), Vector2(-w, t), f, c, green, [[3.4, 5.2, h]])
	_wall(Vector2(-w, t), Vector2(-w, IZ), f, c, green, [[2.95, 4.75, h]])
	_wall(Vector2(-IX, -t), Vector2(-IX, -IZ), f, c, red, [[2.65, 5.05, h + 0.2]])
	_wall(Vector2(-IX, -IZ), Vector2(-w, -IZ), f, c, red)
	_wall(Vector2(-w, -IZ), Vector2(-w, -t), f, c, red, [[2.9, 4.7, h]])
	_wall(Vector2(-w, -t), Vector2(-IX, -t), f, c, red, [[3.45, 5.25, h]])
	_wall(Vector2(IX, t), Vector2(IX, IZ), f, c, green)
	_wall(Vector2(IX, IZ), Vector2(w, IZ), f, c, green)
	_wall(Vector2(w, IZ), Vector2(w, t), f, c, green, [[2.9, 4.7, h]])
	_wall(Vector2(w, t), Vector2(IX, t), f, c, green, [[3.45, 5.25, h]])
	_wall(Vector2(IX, -IZ), Vector2(IX, -t), f, c, red, [[2.8, 4.8, h + 0.1]])
	_wall(Vector2(w, -IZ), Vector2(IX, -IZ), f, c, red, [[2.3, 3.9, h]])
	_wall(Vector2(w, -t), Vector2(w, -IZ), f, c, red, [[2.95, 4.75, h]])
	_wall(Vector2(IX, -t), Vector2(w, -t), f, c, red, [[3.4, 5.2, h]])
	# hall
	var hw := 2.85
	_wall(Vector2(-hw, IZ), Vector2(-hw, -IZ), f, c, red, [[2.9, 4.7, h], [10.9, 12.7, h]])
	_wall(Vector2(hw, -IZ), Vector2(hw, IZ), f, c, red, [[2.9, 4.7, h], [10.9, 12.7, h]])
	_wall(Vector2(hw, IZ), Vector2(-hw, IZ), f, 6.8, red, [[1.65, 4.05, 2.8]])
	_wall(Vector2(-hw, -IZ), Vector2(hw, -IZ), f, c, red, [[1.85, 3.85, 2.5]])
	# upstairs
	f = UP
	c = 6.8
	_wall(Vector2(-w, IZ), Vector2(-IX, IZ), f, c, green)
	_wall(Vector2(-IX, IZ), Vector2(-IX, t), f, c, green, [[5.0, 6.6, h]])
	_wall(Vector2(-IX, t), Vector2(-w, t), f, c, green, [[3.5, 5.1, h]])
	_wall(Vector2(IX, IZ), Vector2(w, IZ), f, c, red)
	_wall(Vector2(IX, t), Vector2(IX, IZ), f, c, red)
	_wall(Vector2(w, t), Vector2(IX, t), f, c, red, [[3.55, 5.15, h]])
	_wall(Vector2(-IX, -t), Vector2(-IX, -IZ), f, c, red)
	_wall(Vector2(-IX, -IZ), Vector2(-w, -IZ), f, c, red)
	_wall(Vector2(-w, -t), Vector2(-IX, -t), f, c, red, [[3.55, 5.15, h]])
	_wall(Vector2(-w, -IZ), Vector2(-w, -3.0), f, c, red, [[1.5, 3.1, h]])
	_wall(Vector2(w, -3.0), Vector2(w, -IZ), f, c, green, [[1.7, 3.3, h]])
	_wall(Vector2(IX, -IZ), Vector2(IX, -t), f, c, green, [[1.94, 3.74, h + 0.1]])
	_wall(Vector2(w, -IZ), Vector2(IX, -IZ), f, c, green)
	_wall(Vector2(IX, -t), Vector2(w, -t), f, c, green, [[3.5, 5.1, h]])
	_wall(Vector2(-hw, -3.0), Vector2(-hw, -IZ), f, c, red, [[1.7, 3.3, h]])
	_wall(Vector2(hw, -IZ), Vector2(hw, -3.0), f, c, red, [[1.5, 3.1, h]])
	_wall(Vector2(-hw, -IZ), Vector2(hw, -IZ), f, c, red)
	# the panels that sink away or slam: dressed to match, moving with their block
	for m in map.get("moving"):
		var b: CSGBox3D = m[0]
		var secret: bool = m[3] == "secret"
		if secret:
			b.set_meta("secret", true)
		var keep := _buf
		_buf = {}
		var s := b.size
		var along := Vector3.RIGHT if s.x > s.z else Vector3.BACK
		var out := along.cross(Vector3.UP)
		var half := (s.x if s.x > s.z else s.z) / 2.0
		var th := minf(s.x, s.z) / 2.0
		for e: float in [1.0, -1.0]:
			var n := out * e
			var d := along * e
			var o := n * (th + 0.012)
			var lo := Vector3.UP * (-s.y / 2 + 0.1)
			var mid := lo + Vector3.UP * 1.0
			var hi := Vector3.UP * s.y / 2
			if secret:
				var pm := green if (b.position.x < 0) == (n.z > 0) or n.z > 0 else red
				_quad(pm, o + lo - d * half, o + lo + d * half, o + hi + d * half, o + hi - d * half)
				o += n * 0.014
				_quad(panel, o + lo - d * half, o + lo + d * half, o + mid + d * half, o + mid - d * half, Rect2(0, 0, 2, 1))
				_box(wood, mid + Vector3.UP * 0.02 + n * (th + 0.03), Vector3(half * 2, 0.05, 0.075), Basis(d, Vector3.UP, n))
			else:
				_quad(panel, o + lo - d * half, o + lo + d * half, o + hi + d * half, o + hi - d * half, Rect2(0, 0, 2, 2))
				_turned(gold, o + d * half * 0.8 + n * 0.05, [[0.0, -0.045], [0.045, 0.0], [0.0, 0.045]], 8)
		var host := map
		map = b
		_finish()
		map = host
		_buf = keep


## The solid rails round the upstairs gallery: panelled, with a moulded handrail and posts.
func _gallery() -> void:
	for r in [[Vector3(-3, 0, -3), Vector3(-3, 0, 7.8)], [Vector3(3, 0, -3), Vector3(3, 0, 7.8)], [Vector3(-3, 0, -3), Vector3(-1.2, 0, -3)], [Vector3(1.2, 0, -3), Vector3(3, 0, -3)]]:
		var a: Vector3 = r[0]
		var b: Vector3 = r[1]
		var d := (b - a).normalized()
		var ln := a.distance_to(b)
		var mid := (a + b) / 2
		var n := d.cross(Vector3.UP)
		var k := maxf(1.0, roundf(ln / 0.72))
		for e: float in [1.0, -1.0]:
			var dd := d * e * ln / 2
			var o := mid + n * e * 0.078
			_quad(panel, o - dd + Vector3.UP * UP, o + dd + Vector3.UP * UP, o + dd + Vector3.UP * (UP + 0.95), o - dd + Vector3.UP * (UP + 0.95), Rect2(0, 0, k, 1))
		_box(wood, mid + Vector3.UP * (UP + 1.02), Vector3(ln, 0.08, 0.22), Basis(d, Vector3.UP, n))
		_box(wood, mid + Vector3.UP * (UP + 0.96), Vector3(ln, 0.05, 0.17), Basis(d, Vector3.UP, n))
		if ln > 4.0:   # the edge of the floor, from the hall
			var inn := Vector3(-signf(a.x), 0, 0)
			_box(wood, mid + inn * 0.17 + Vector3.UP * 3.66, Vector3(ln, 0.3, 0.05), Basis(d, Vector3.UP, n))
			_box(gold, mid + inn * 0.2 + Vector3.UP * 3.72, Vector3(ln, 0.03, 0.03), Basis(d, Vector3.UP, n))
	for p in [Vector3(-3, 0, -3), Vector3(3, 0, -3), Vector3(-1.28, 0, -3), Vector3(1.28, 0, -3), Vector3(-3, 0, 2.4), Vector3(3, 0, 2.4)]:
		_box(wood, p + Vector3.UP * (UP + 0.56), Vector3(0.2, 1.12, 0.2))
		_turned(wood, p + Vector3.UP * (UP + 1.12), [[0.13, 0.0], [0.13, 0.03], [0.05, 0.06], [0.1, 0.13], [0.1, 0.18], [0.0, 0.25]], 10)
	_box(wood, Vector3(0, 3.66, -2.97), Vector3(5.7, 0.3, 0.06))


func _stair_carpet() -> void:
	var carpet := _pic("runner.jpg", 0.95)
	var n := 19
	var run := 8.0 / n
	var w := 0.72
	var v := 0.0
	for i in n:
		var z0 := 5.0 - run * i + 0.05
		var z1 := 5.0 - run * (i + 1) + 0.05
		var y0 := UP * (i - 0.5) / n + 0.042 if i > 0 else 0.1
		var y1 := UP * (i + 0.5) / n + 0.042
		var rise := (y1 - y0) / (w * 2)
		var go := (z0 - z1) / (w * 2)
		if y1 > y0:
			_quad(carpet, Vector3(-w, y0, z0), Vector3(w, y0, z0), Vector3(w, y1, z0), Vector3(-w, y1, z0), Rect2(0, v, 1, rise))
			v -= rise
		_quad(carpet, Vector3(-w, y1, z0), Vector3(w, y1, z0), Vector3(w, y1, z1), Vector3(-w, y1, z1), Rect2(0, v, 1, go))
		v -= go
		if i > 0:   # brass rod in the corner of each step
			_box(gold, Vector3(0, y0 + 0.02, z0 + 0.012), Vector3(w * 2 + 0.16, 0.022, 0.022))
	# on from the foot of the stair to the front door, and round the landing
	_quad(carpet, Vector3(-w, 0.122, IZ), Vector3(w, 0.122, IZ), Vector3(w, 0.122, 5.03), Vector3(-w, 0.122, 5.03), Rect2(0, 0, 1, 1.92))
	_quad(carpet, Vector3(-w, UP + 0.02, -3.0), Vector3(w, UP + 0.02, -3.0), Vector3(w, UP + 0.02, -7.6), Vector3(-w, UP + 0.02, -7.6), Rect2(0, 0, 1, 3.2))
	_quad(carpet, Vector3(-w, 0.122, -3.4), Vector3(w, 0.122, -3.4), Vector3(w, 0.122, -IZ), Vector3(-w, 0.122, -IZ), Rect2(0, 0, 1, 3.05))


func _curtain(at: Vector3, o: Basis, w: float, h: float, side: float) -> void:
	# gathered velvet: narrow at the tie, folds running down
	var cols := 14
	var rows := 5
	var pts: Array = []
	for r in rows + 1:
		var fy := float(r) / rows
		var pinch := lerpf(1.0, 0.55, exp(-pow((fy - 0.58) / 0.16, 2.0)))
		var line: Array = []
		for k in cols + 1:
			var fx := float(k) / cols
			line.append(at + o.x * side * (w * fx * pinch) - Vector3.UP * h * fy + o.z * (0.05 + 0.035 * sin(fx * 26.0 + fy * 0.8)))
		pts.append(line)
	for r in rows:
		for k in cols:
			var a: Vector3 = pts[r + 1][k]
			var b: Vector3 = pts[r + 1][k + 1]
			var c: Vector3 = pts[r][k + 1]
			var d: Vector3 = pts[r][k]
			if side > 0:
				_quad(velvet, a, b, c, d)
			else:
				_quad(velvet, b, a, d, c)


## Inside faces of the windows: a cold sky behind leaded glass, velvet either side, and at
## the front of the house the moon coming in.
func _windows_inside() -> void:
	var w := 0.9
	var h := 1.95
	for z: float in [IZ, -IZ]:
		var n := Vector3(0, 0, -signf(z))
		var o := _on(n)
		for x: float in [-8.0, -4.5, 4.5, 8.0]:
			for y: float in [1.95, 5.5]:
				if x == 4.5 and y < 3.0 and z > 0.0:
					continue   # the old fridge stands here
				var c: Vector3 = Vector3(x, y, z)
				var g := c + n * 0.05
				_quad(moonlit, g - o.x * w / 2 - o.y * h / 2, g + o.x * w / 2 - o.y * h / 2, g + o.x * w / 2 + o.y * h / 2, g - o.x * w / 2 + o.y * h / 2)
				for s: float in [-1.0, 1.0]:
					_box(wood, c + o.x * s * (w / 2 + 0.045) + n * 0.05, Vector3(0.1, h + 0.1, 0.1), o)
					_curtain(c + o.x * s * (w / 2 + 0.28) + Vector3.UP * (h / 2 + 0.12) + n * 0.09, o, 0.38, h + 0.25, -s)
				_box(wood, c - Vector3.UP * (h / 2 + 0.04) + n * 0.08, Vector3(w + 0.3, 0.08, 0.16), o)
				_box(wood, c + Vector3.UP * (h / 2 + 0.04) + n * 0.05, Vector3(w + 0.2, 0.1, 0.1), o)
				_box(gold, c + Vector3.UP * (h / 2 + 0.15) + n * 0.14, Vector3(w + 0.72, 0.035, 0.035), o)
				if z > 0.0:
					_moonbeam(c + n * 0.06, w - 0.1, h - 0.15, 0.1 if y < 3.0 else UP, true)
	_moonbeam(Vector3(0, 5.45, IZ - 0.08), 1.8, 1.8, -9.0, false)
	for s in [[Vector3(-8.0, 2.3, IZ - 0.1), 1.6, 5.0], [Vector3(-8.0, 6.0, IZ - 0.1), 1.6, 5.0], [Vector3(8.0, 6.0, IZ - 0.1), 1.6, 5.0], [Vector3(0, 5.6, IZ - 0.1), 2.6, 11.0]]:
		var l := SpotLight3D.new()
		l.light_color = Color(0.5, 0.68, 1.0)
		l.light_energy = s[1] * 1.6
		l.spot_range = s[2]
		l.spot_angle = 30.0
		l.spot_angle_attenuation = 0.7
		l.light_specular = 0.3
		l.light_volumetric_fog_energy = 0.4
		l.shadow_enabled = false
		map.add_child(l)
		l.look_at_from_position(s[0], s[0] + _moon)


## A shaft of moonlight from a window (c: middle of the glass) down to height `ground`.
func _moonbeam(c: Vector3, w: float, h: float, ground: float, floor_too: bool) -> void:
	var x := Vector3.RIGHT * w / 2
	var y := Vector3.UP * h / 2
	var far := func(p: Vector3) -> Vector3: return p + _moon * minf((p.y - ground) / -_moon.y, 7.5)
	for k: float in [-0.8, -0.27, 0.27, 0.8]:
		var a: Vector3 = c - x + y * k
		var b: Vector3 = c + x + y * k
		_quad(shaft, far.call(a), far.call(b), b, a, Rect2(0, 0, 1, 1), Vector2(k, 0))
		a = c - y + x * k
		b = c + y + x * k
		_quad(shaft, far.call(a), far.call(b), b, a, Rect2(0, 0, 1, 1), Vector2(k + 3.0, 0))
	if floor_too:
		var up := Vector3.UP * 0.035
		_quad(pool, far.call(c - x + y) + up, far.call(c + x + y) + up, far.call(c + x - y) + up, far.call(c - x - y) + up, Rect2(0, 1, 1, -1))


## The dining-room fireplace: stone breast with a real opening, logs and flames.
func _hearth() -> void:
	var x := 7.5
	var f := 0.1
	var top := 3.4
	for s: float in [-1.0, 1.0]:
		_box(stone, Vector3(x + s * 1.18, (f + top) / 2, -0.45), Vector3(0.84, top - f, 0.5))
		_box(wood, Vector3(x + s * 0.92, f + 0.66, -0.76), Vector3(0.26, 1.32, 0.14))
		_box(wood, Vector3(x + s * 0.92, f + 0.1, -0.78), Vector3(0.32, 0.2, 0.2))
		_box(wood, Vector3(x + s * 0.92, f + 1.24, -0.79), Vector3(0.32, 0.14, 0.22))
		_plate(wood, Vector3(x + s * 0.92 + 0.07, f + 1.12, -0.72), Basis(Vector3.FORWARD, Vector3.UP, Vector3.LEFT), [Vector2(0, 0), Vector2(0.24, 0.26), Vector2(0, 0.26)], 0.14)
	_box(stone, Vector3(x, (1.2 + top) / 2 + 0.05, -0.45), Vector3(1.52, top - 1.1, 0.5))
	_box(wood, Vector3(x, f + 1.2, -0.75), Vector3(1.6, 0.24, 0.12))
	_box(wood, Vector3(x, f + 1.43, -0.84), Vector3(2.5, 0.09, 0.42))
	_box(wood, Vector3(x, f + 1.36, -0.8), Vector3(2.3, 0.07, 0.3))
	_box(black, Vector3(x, f + 0.55, -0.22), Vector3(1.52, 1.1, 0.03))
	for s: float in [-1.0, 1.0]:
		_box(black, Vector3(x + s * 0.755, f + 0.55, -0.45), Vector3(0.02, 1.1, 0.48))
	_box(stone, Vector3(x, f + 0.02, -0.95), Vector3(2.5, 0.05, 0.55))
	# grate, embers, logs, flames
	var ember := _swatch(Color(0.05, 0.02, 0.01), 1.0, 0.0, Color(1.0, 0.54, 0.22))
	_box(ember, Vector3(x, f + 0.1, -0.46), Vector3(1.0, 0.08, 0.3))
	for k in 7:
		_box(iron, Vector3(x - 0.54 + k * 0.18, f + 0.13, -0.66), Vector3(0.025, 0.24, 0.025))
	_box(iron, Vector3(x, f + 0.24, -0.66), Vector3(1.16, 0.03, 0.03))
	for s: float in [-0.6, 0.6]:
		_turned(gold, Vector3(x + s, f, -0.72), [[0.07, 0.0], [0.03, 0.06], [0.03, 0.34], [0.07, 0.4], [0.0, 0.48]], 8)
	var bark := RM.surface("haunted_house", "darkwood", 0.7, {})
	for g in [[Vector3(-0.45, 0.2, -0.36), 0.05, 0.9, 0.09], [Vector3(-0.4, 0.2, -0.54), -0.12, 0.82, 0.08], [Vector3(-0.36, 0.34, -0.45), 0.2, 0.75, 0.075]]:
		_turned(bark, Vector3(x, f, 0) + g[0], [[0.0, 0.0], [g[3], 0.0], [g[3], g[2]], [0.0, g[2]]], 8, Basis(Vector3.UP, g[1]) * Basis(Vector3.BACK, -PI / 2))
	for k in 3:
		var z := -0.34 - k * 0.1
		var w := 0.52 - k * 0.07
		var h := 0.86 - k * 0.16
		var o := Vector3(x + [0.0, -0.1, 0.12][k], f + 0.12, z)
		_quad(_fire, o + Vector3(w, 0, 0), o - Vector3(w, 0, 0), o + Vector3(-w, h, 0), o + Vector3(w, h, 0), Rect2(0, 0, 1, 1), Vector2(k * 0.37, 0))
	# overmantel: a gilt mirror gone dark
	_frame(Vector3(x, 2.42, -0.715), Vector3.FORWARD, 1.0, 1.25, 1)
	for s: float in [-0.95, -0.7, 0.74, 1.0]:
		_candle(Vector3(x + s, f + 1.475, -0.88), 0.16 + 0.1 * absf(s) * absf(s))
	_warm(Vector3(x, 0.95, -1.25), 2.0, 6.5, 0.22, Color(1.0, 0.45, 0.16))


func _furniture() -> void:
	var st: Dictionary = map.get("styled")
	# dining table: a cloth to the floor over the solid block
	if st.has("table"):
		var b: CSGBox3D = st.table
		b.visible = false
		var cloth := _swatch(Color(0.56, 0.49, 0.38), 0.95)
		var c: Vector3 = b.global_position + Vector3.UP * 0.45
		var hx := 1.98
		var hz := 0.78
		_box(cloth, c - Vector3.UP * 0.01, Vector3(hx * 2, 0.03, hz * 2))
		var runner := _pic("runner.jpg", 0.95)
		_quad(runner, c + Vector3(-hx - 0.01, 0.012, -0.3), c + Vector3(-hx - 0.01, 0.012, 0.3), c + Vector3(hx + 0.01, 0.012, 0.3), c + Vector3(hx + 0.01, 0.012, -0.3), Rect2(0, 0, 1, 6.6))
		var edge: Array = []
		for side in [[Vector3(-hx, 0, hz), Vector3(hx, 0, hz)], [Vector3(hx, 0, hz), Vector3(hx, 0, -hz)], [Vector3(hx, 0, -hz), Vector3(-hx, 0, -hz)], [Vector3(-hx, 0, -hz), Vector3(-hx, 0, hz)]]:
			var m := int((side[0] as Vector3).distance_to(side[1]) / 0.07)
			var n := ((side[1] - side[0]) as Vector3).normalized().cross(Vector3.UP)
			for k in m:
				edge.append([(side[0] as Vector3).lerp(side[1], float(k) / m), n])
		var e := edge.size()
		for k in e:
			var p: Array = edge[k]
			var q: Array = edge[(k + 1) % e]
			var w0 := 0.024 * sin(k * 1.05) + 0.014 * sin(k * 0.37)
			var w1 := 0.024 * sin(((k + 1) % e) * 1.05) + 0.014 * sin(((k + 1) % e) * 0.37)
			var lo := Vector3.DOWN * 0.79
			_quad(cloth, c + p[0] + lo + p[1] * (0.03 + w0), c + q[0] + lo + q[1] * (0.03 + w1), c + q[0], c + p[0])
		for s in [Vector3(-1.45, 0, 0.52), Vector3(-0.45, 0, 0.52), Vector3(0.5, 0, 0.52), Vector3(1.45, 0, 0.52), Vector3(-1.45, 0, -0.52), Vector3(-0.45, 0, -0.52), Vector3(0.5, 0, -0.52), Vector3(1.45, 0, -0.52)]:
			_turned(gold, c + s + Vector3.UP * 0.008, [[0.09, 0.0], [0.17, 0.018], [0.16, 0.024], [0.0, 0.014]], 14)
			_turned(gold, c + s + Vector3(0.24, 0.005, -signf(s.z) * 0.1), [[0.04, 0.0], [0.012, 0.02], [0.012, 0.08], [0.05, 0.12], [0.045, 0.19]], 8)
	# parlour sofa: buttoned velvet
	if st.has("sofa"):
		var b: CSGBox3D = st.sofa
		b.visible = false
		var c: Vector3 = b.global_position - Vector3.UP * 0.45
		var v := _swatch(Color(0.26, 0.035, 0.04), 0.85)
		_box(v, c + Vector3(0, 0.27, 0.05), Vector3(2.5, 0.3, 0.86))
		_box(v, c + Vector3(0, 0.6, -0.34), Vector3(2.9, 0.62, 0.26))
		for s: float in [-1.0, 1.0]:
			_box(v, c + Vector3(s * 1.33, 0.38, 0.03), Vector3(0.3, 0.52, 0.9))
			_turned(v, c + Vector3(s * 1.33, 0.66, 0.49), [[0.0, 0.0], [0.17, 0.0], [0.17, 0.96], [0.0, 0.96]], 12, Basis(Vector3.RIGHT, -PI / 2))
			_box(v, c + Vector3(s * 0.6, 0.47, 0.1), Vector3(1.16, 0.13, 0.78))
			for z: float in [-0.4, 0.42]:
				_turned(wood, c + Vector3(s * 1.36, 0.1, z), [[0.03, 0.0], [0.06, 0.08], [0.05, 0.1]], 8)
		_turned(v, c + Vector3(-1.45, 0.86, -0.34), [[0.0, 0.0], [0.15, 0.0], [0.15, 2.9], [0.0, 2.9]], 12, Basis(Vector3.BACK, -PI / 2))
		for r in 2:
			for k in 9:
				_turned(gold, c + Vector3(-1.2 + k * 0.3, 0.62 + r * 0.14, -0.215), [[0.022, 0.0], [0.0, 0.012]], 6, Basis(Vector3.RIGHT, PI / 2))
	# larder cupboard where the block of the old fridge stands
	if st.has("larder"):
		var b: CSGBox3D = st.larder
		b.visible = false
		var c: Vector3 = b.global_position
		_box(wood, c, Vector3(1.16, 1.78, 0.62))
		_box(wood, c + Vector3(0, 0.87, 0), Vector3(1.3, 0.1, 0.78))
		_box(wood, c - Vector3(0, 0.83, 0), Vector3(1.24, 0.14, 0.7))
		var z := -0.325
		_quad(panel, c + Vector3(0.56, -0.74, z), c + Vector3(-0.56, -0.74, z), c + Vector3(-0.56, 0.8, z), c + Vector3(0.56, 0.8, z), Rect2(0, 0, 2, 2))
		for s: float in [-1.0, 1.0]:
			_quad(panel, c + Vector3(s * 0.592, -0.74, s * 0.3), c + Vector3(s * 0.592, -0.74, -s * 0.3), c + Vector3(s * 0.592, 0.8, -s * 0.3), c + Vector3(s * 0.592, 0.8, s * 0.3), Rect2(0, 0, 1, 2))
			_turned(gold, c + Vector3(s * 0.05, 0.08, z - 0.03), [[0.0, -0.028], [0.028, 0.0], [0.0, 0.028]], 8)
	# a high shelf of copper and crocks on the kitchen's outside wall
	var copper := _swatch(Color(0.52, 0.24, 0.12), 0.35, 0.7)
	var crock := _swatch(Color(0.42, 0.38, 0.30), 0.5)
	var sh := Vector3(11.66, 2.2, 4.0)
	_box(wood, sh, Vector3(0.28, 0.05, 4.4))
	_box(wood, sh + Vector3(0.11, -0.13, 0), Vector3(0.04, 0.2, 4.4))
	for k in 5:
		_plate(wood, sh + Vector3(0.13, -0.02, -2.0 + k * 1.0), Basis(Vector3.LEFT, Vector3.UP, Vector3.FORWARD), [Vector2(0, 0), Vector2(0, -0.24), Vector2(0.24, 0)], 0.04)
	for k in 11:
		var p := sh + Vector3(-0.01, 0.025, -1.95 + k * 0.39)
		var r := 0.08 + 0.05 * fmod(k * 0.618, 1.0)
		if k % 3 == 0:
			_turned(crock, p, [[r, 0.0], [r * 1.15, 0.1], [r * 1.1, 0.24], [r * 0.6, 0.3], [r * 0.7, 0.34], [0.0, 0.34]], 10)
		else:
			_turned(copper, p, [[r, 0.0], [r * 1.05, r * 1.5], [r * 1.12, r * 1.55], [r * 0.4, r * 1.8], [0.02, r * 1.85], [0.0, r * 2.2]], 10)
	for k in 5:   # pans on hooks under it
		var r := 0.13 - 0.012 * k
		_turned(copper, sh + Vector3(0.05, -0.36, -1.5 + k * 0.72), [[0.0, 0.0], [r, 0.0], [r * 1.05, 0.06], [r * 0.98, 0.06], [r * 0.9, 0.012], [0.0, 0.012]], 14, Basis(Vector3.BACK, PI / 2))
		_box(iron, sh + Vector3(0.06, -0.17, -1.5 + k * 0.72), Vector3(0.012, 0.22, 0.025))
	# kitchen counter: cupboard doors and a stone top
	if st.has("counter"):
		var b: CSGBox3D = st.counter
		b.visible = false
		var c: Vector3 = b.global_position
		var o := Vector3(0, 0, -0.485)
		_box(wood, c + Vector3(0, -0.06, 0), Vector3(3.9, 0.86, 0.94))
		_box(stone, c + Vector3(0, 0.45, 0), Vector3(4.06, 0.1, 1.06))
		_quad(panel, c + o + Vector3(1.95, -0.4, 0), c + o + Vector3(-1.95, -0.4, 0), c + o + Vector3(-1.95, 0.38, 0), c + o + Vector3(1.95, 0.38, 0), Rect2(0, 0, 6, 1))
		_quad(panel, c + Vector3(-1.965, -0.4, -0.45), c + Vector3(-1.965, -0.4, 0.45), c + Vector3(-1.965, 0.38, 0.45), c + Vector3(-1.965, 0.38, -0.45), Rect2(0, 0, 1, 1))
		for k in 6:
			_turned(gold, c + o + Vector3(-1.7 + k * 0.65, 0.05, -0.03), [[0.0, -0.025], [0.025, 0.0], [0.0, 0.025]], 8)


func _frame(c: Vector3, n: Vector3, w: float, h: float, which: int) -> void:
	var o := _on(n)
	var art: Material = _art()
	var x := o.x * w / 2
	var y := o.y * h / 2
	var f := c + n * 0.03
	_quad(art, f - x - y, f + x - y, f + x + y, f - x + y, Rect2(which / 3.0 + 0.003, 0.0, 1.0 / 3.0 - 0.006, 1.0))
	for s: float in [-1.0, 1.0]:
		_box(gold, c + x * s + n * 0.035, Vector3(0.1, h + 0.1, 0.07), o)
		_box(gold, c + y * s + n * 0.035, Vector3(w + 0.1, 0.1, 0.07), o)
		_box(gold, c + x * s * 0.92 + n * 0.03, Vector3(0.025, h, 0.06), o)
		for q: float in [-1.0, 1.0]:
			_box(gold, c + x * s + y * q + n * 0.045, Vector3(0.15, 0.15, 0.07), o)


var _art_mat: Material
func _art() -> Material:
	if _art_mat == null:
		_art_mat = _pic("paintings.jpg", 0.75)
		(_art_mat as StandardMaterial3D).albedo_color = Color(1.5, 1.45, 1.35)
	return _art_mat


func _rugs_and_paintings() -> void:
	var rug := _pic("rug.jpg", 0.95)
	# [middle, long side, short side, turned]
	for r in [[Vector3(-7.4, 0.12, 4.3), 5.2, 3.5, true], [Vector3(-6.4, 0.12, -3.6), 4.6, 3.1, false], [Vector3(7.5, 0.12, -4.4), 6.4, 4.0, true],
			[Vector3(-7.2, UP + 0.02, 3.8), 5.0, 3.4, true], [Vector3(6.2, UP + 0.02, 3.6), 4.6, 3.1, false], [Vector3(-6.2, UP + 0.02, -4.2), 4.6, 3.1, false], [Vector3(7.2, UP + 0.02, -4.0), 5.0, 3.4, true]]:
		var c: Vector3 = r[0]
		var l: Vector3 = (Vector3.RIGHT if r[3] else Vector3.FORWARD) * r[1] / 2
		var s: Vector3 = (Vector3.BACK if r[3] else Vector3.RIGHT) * r[2] / 2
		_quad(rug, c - l - s, c - l + s, c + l + s, c + l - s)
	for p in [[Vector3(-2.836, 2.15, 1.5), Vector3.RIGHT, 0.8, 1.0, 2], [Vector3(2.836, 2.15, -1.6), Vector3.LEFT, 0.8, 1.0, 2], [Vector3(-2.836, 2.15, -1.7), Vector3.RIGHT, 0.8, 1.0, 0],
			[Vector3(2.836, 2.15, 1.5), Vector3.LEFT, 0.8, 1.0, 1], [Vector3(-11.786, 2.2, 3.9), Vector3.RIGHT, 1.3, 1.5, 0], [Vector3(-4.6, 2.2, -0.164), Vector3.FORWARD, 1.0, 1.2, 2],
			[Vector3(-10.4, 2.2, -0.164), Vector3.FORWARD, 1.0, 1.2, 1], [Vector3(11.786, 2.2, -1.6), Vector3.LEFT, 1.0, 1.2, 0], [Vector3(4.4, 2.2, 0.164), Vector3.BACK, 1.0, 1.2, 1],
			[Vector3(-4.6, 5.65, 0.164), Vector3.BACK, 1.0, 1.2, 0], [Vector3(-10.4, 5.65, 0.164), Vector3.BACK, 1.0, 1.2, 2], [Vector3(4.6, 5.65, 0.164), Vector3.BACK, 1.0, 1.2, 2], [Vector3(10.4, 5.65, 0.164), Vector3.BACK, 1.0, 1.2, 1],
			[Vector3(-4.6, 5.65, -0.164), Vector3.FORWARD, 1.0, 1.2, 1], [Vector3(4.6, 5.65, -0.164), Vector3.FORWARD, 1.0, 1.2, 0], [Vector3(0, 5.6, -IZ + 0.014), Vector3.BACK, 1.6, 1.9, 2]]:
		_frame(p[0], p[1], p[2], p[3], p[4])


# ------------------------------------------------------------------ lights

func _candle(at: Vector3, h: float) -> void:
	_turned(wax, at, [[0.022, 0.0], [0.02, h], [0.0, h]], 6)
	_turned(_flame, at + Vector3.UP * (h + 0.012), [[0.0, 0.0], [0.016, 0.018], [0.013, 0.04], [0.0, 0.085]], 6)


## Iron ring with candles on chains from the ceiling. at: height of the flames.
func _chandelier(at: Vector3, r: float, n: int, ceiling: float, tiers := 1) -> void:
	for t in tiers:
		var rr := r * (1.0 - 0.42 * t)
		var y := at.y - 0.2 + t * 0.42
		var c: Vector3 = Vector3(at.x, y, at.z)
		var k := maxi(12, n * 2)
		for i in k:
			var a := TAU * i / k
			var b := TAU * (i + 1.03) / k
			_bar(iron, c + Vector3(cos(a), 0, sin(a)) * rr, c + Vector3(cos(b), 0, sin(b)) * rr, 0.035, 0.06, Vector3.UP)
		var m := n - t * 3
		for i in m:
			var a := TAU * (i + 0.5 * t) / m
			var p := c + Vector3(cos(a), 0, sin(a)) * rr
			_turned(iron, p, [[0.015, 0.0], [0.05, 0.05], [0.045, 0.06]], 8)
			_candle(p + Vector3.UP * 0.055, 0.1 + 0.05 * fmod(i * 0.618, 1.0))
			if i % 2 == 0:   # scrolled arm to the stem
				_bar(iron, p, Vector3(at.x, y + 0.16, at.z), 0.022, 0.022, Vector3.UP.cross(p - c).normalized())
	_turned(iron, Vector3(at.x, at.y - 0.42, at.z), [[0.0, 0.0], [0.05, 0.06], [0.02, 0.12], [0.07, 0.24], [0.02, 0.36], [0.016, ceiling - at.y + 0.36], [0.09, ceiling - at.y + 0.38], [0.09, ceiling - at.y + 0.42]], 8)


## A four-sided glass lantern hanging from a ceiling. at: the flame.
func _lantern(at: Vector3, ceiling: float) -> void:
	var s := 0.11
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_box(iron, at + Vector3(sx * s, 0.02, sz * s), Vector3(0.02, 0.32, 0.02))
	_box(iron, at + Vector3.DOWN * 0.15, Vector3(0.27, 0.03, 0.27))
	_box(iron, at + Vector3.UP * 0.18, Vector3(0.28, 0.025, 0.28))
	_turned(iron, at + Vector3.UP * 0.19, [[0.2, 0.0], [0.06, 0.13], [0.05, 0.17], [0.012, 0.19], [0.012, ceiling - at.y - 0.19]], 4, Basis(Vector3.UP, PI / 4))
	_candle(at + Vector3.DOWN * 0.13, 0.1)


## A bracket on a wall with two candles.
func _sconce(at: Vector3, n: Vector3) -> void:
	var o := _on(n)
	_plate(gold, at - Vector3.UP * 0.16, o, [Vector2(-0.05, 0), Vector2(0, -0.08), Vector2(0.05, 0), Vector2(0.07, 0.2), Vector2(0, 0.32), Vector2(-0.07, 0.2)], 0.02)
	for s: float in [-1.0, 1.0]:
		var p := at + o.x * s * 0.1 + n * 0.12
		_bar(gold, at - Vector3.UP * 0.06, p, 0.02, 0.02, o.y)
		_turned(gold, p, [[0.012, -0.01], [0.04, 0.025], [0.036, 0.035]], 8)
		_candle(p + Vector3.UP * 0.03, 0.1)


## A new lamp that gutters, dims with the haunting like the map's own.
func _warm(at: Vector3, energy: float, reach: float, wild: float, col := Color(1.0, 0.64, 0.34)) -> void:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = reach
	l.omni_attenuation = 1.3
	l.light_specular = 0.4
	l.light_volumetric_fog_energy = 0.5
	l.shadow_enabled = false
	l.position = at
	map.add_child(l)
	map.flicker.append(l)
	map._flicker_base[l] = energy
	_lamps.append([l, energy, at.x * 3.1 + at.z, wild])


func _fittings() -> void:
	for l: OmniLight3D in map.get("flicker"):
		if not _lamps.any(func(e: Array) -> bool: return e[0] == l):
			_lamps.append([l, float(map._flicker_base[l]), l.position.x * 3.1 + l.position.z, 0.07])
	_chandelier(Vector3(0, 5.5, 2.0), 1.0, 10, 6.8, 2)
	for x: float in [-7.5, 7.5]:
		for z: float in [-4.0, 4.0]:
			_chandelier(Vector3(x, 3.02, z), 0.46, 6, 3.5)
	for p in [Vector3(-7.5, 6.35, -4.0), Vector3(7.5, 6.35, 4.0), Vector3(0, 6.35, -5.5)]:
		_chandelier(p, 0.42, 6, 6.8)
	for p in [Vector3(-6, -0.75, 0), Vector3(3, -0.75, 0), Vector3(-4.5, -0.75, -7.5), Vector3(9.0, -0.8, -3.5)]:
		_lantern(p, -0.3)
	_lantern(Vector3(-16.85, 3.05, -1.0), 3.5)
	_lantern(Vector3(0, 2.72, 10.2), 3.2)
	_lantern(Vector3(17, 2.3, -16), 2.8)
	_warm(Vector3(0, 2.6, 10.3), 1.7, 6.5, 0.07)
	for s: float in [-1.0, 1.0]:
		_sconce(Vector3(s * 2.836, 2.2, 0.0), Vector3(-s, 0, 0))
		_sconce(Vector3(s * 2.836, 2.2, 6.6), Vector3(-s, 0, 0))
		_sconce(Vector3(s * 2.836, 2.2, -6.4), Vector3(-s, 0, 0))
		_warm(Vector3(s * 2.45, 2.35, 0.0), 0.9, 4.5, 0.1)
	_warm(Vector3(0, 2.5, -6.4), 1.1, 5.5, 0.08)


func _cellar() -> void:
	# timbers under the floor
	for x: float in [-8.4, -6.0, -3.0, 0.0, 3.0, 6.0, 8.6]:
		_box(wood, Vector3(x, -0.42, 0), Vector3(0.26, 0.24, 13.0))


# ------------------------------------------------------------------ life

func _process(delta: float) -> void:
	_t += delta
	if map == null or _lamps.is_empty():
		return
	for e in _lamps:
		var p: float = e[2]
		var k := 1.0 + float(e[3]) * (sin(_t * 7.1 + p) * 0.45 + sin(_t * 12.7 + p * 1.7) * 0.35 + sin(_t * 2.3 + p * 0.6) * 0.5)
		map._flicker_base[e[0]] = float(e[1]) * k
	for d in _doors:   # slamming doors: drawn only while they stand above the floor
		d[1].visible = d[0].position.y > d[2] + 0.02
	# flames and fire sink with the lamps when the house is haunted
	var first: Array = _lamps[0]
	var now := clampf((first[0] as Light3D).light_energy / maxf(float(map._flicker_base[first[0]]), 0.01), 0.0, 1.0)
	_flame.emission_energy_multiplier = 0.3 + 4.7 * now
	_fire.set_shader_parameter("strength", 0.5 + 1.7 * now)
