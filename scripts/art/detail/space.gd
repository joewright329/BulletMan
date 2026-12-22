extends Node
## Small visual fixes that belong to this map only (Orbital Station), graphics swarm wave 2:
##   the view   a big planet with its own day side, dusk line and thin glowing air rising past
##              the north-east windows, a cratered moon to the south-west, solar wings beside
##              the hangars and pods
##   the pods   a plant column: planted trays, grow-light rings and steel collars in the glass
##   glass      a low sill along the clear walls of the sky-bridges and tubes, so they read as walls
##   crates     moulded cargo crates (crate(), called by space_station.gd)
##   fills      light_fix.gd's fill lamps take on their section's colour
## Looks only: adds no collision, so it is skipped on servers. --no-detail turns it off for "before" shots.

const Props := preload("res://scripts/art/props.gd")
const PLANET_R := 380.0
const PLANET_DIR := Vector3(0.68, -0.22, -0.70)   # north-east, a little below the horizon
const PLANET_FAR := 770.0
const TO_SUN := Vector3(-0.9, 0.45, -0.05)

var map: Node3D
var _planet: ShaderMaterial
var _air: ShaderMaterial
var _grow: StandardMaterial3D


static func attach(map: Node3D) -> void:
	if DisplayServer.get_name() == "headless" or OS.get_cmdline_user_args().has("--no-detail"):
		return
	var n: Node = load("res://scripts/art/detail/space.gd").new()
	n.name = "MapDetail"
	n.map = map
	map.add_child(n)


func _ready() -> void:
	_sky_bodies()
	_solar_wings()
	for s: float in [1.0, -1.0]:
		_plant_column(Vector3(0, 0, -23.0 * s))
	_glass_sills()
	for i in 4:   # light_fix.gd adds its fills a frame after the map
		await get_tree().process_frame
	if not is_instance_valid(map) or not map.has_method("section"):
		return
	for l in map.find_children("Fill*", "OmniLight3D", true, false) + map.find_children("@OmniLight3D*", "OmniLight3D", true, false):
		var o := l as OmniLight3D
		if o.get_script() == null and not o.shadow_enabled and o.light_color.is_equal_approx(Color(0.66, 0.8, 1.0)):
			o.light_color = o.light_color.lerp(map.section(o.global_position), 0.3).lerp(Color.WHITE, 0.25)


func _process(_delta: float) -> void:
	# the eclipse: the planet's day side goes out and its air turns to a red-gold ring
	var sun = map.get("sun") if is_instance_valid(map) else null
	if sun == null or _planet == null:
		return
	var e := clampf(1.0 - (sun as DirectionalLight3D).light_energy / 1.15, 0.0, 1.0)
	_planet.set_shader_parameter("eclipse", e)
	_air.set_shader_parameter("eclipse", e)
	_grow.emission_energy_multiplier = lerpf(1.15, 0.6, e)


# ---------------------------------------------------------------- outside

func _ball(r: float, at: Vector3, mat: Material, segs := 96) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = segs
	sm.rings = segs / 2
	mi.mesh = sm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(mi)
	mi.position = at
	return mi


func _sky_bodies() -> void:
	var at := PLANET_DIR.normalized() * PLANET_FAR
	_planet = ShaderMaterial.new()
	_planet.shader = preload("res://shaders/space_planet.gdshader")
	_planet.set_shader_parameter("map_tex", preload("res://assets/textures/backdrop/planet.jpg"))
	_planet.set_shader_parameter("to_sun", TO_SUN)
	var p := _ball(PLANET_R, at, _planet, 128)
	p.rotation_degrees = Vector3(12, 150, -18)
	_air = ShaderMaterial.new()
	_air.shader = preload("res://shaders/space_air.gdshader")
	_air.set_shader_parameter("radius", PLANET_R)
	_air.set_shader_parameter("to_sun", TO_SUN)
	_ball(PLANET_R * 1.06, at, _air, 128)
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/space_planet.gdshader")
	m.set_shader_parameter("map_tex", preload("res://assets/textures/space/moon.jpg"))
	m.set_shader_parameter("map_scale", Vector2(4.0, 2.0))
	m.set_shader_parameter("to_sun", Vector3(-0.3, 0.6, -0.55))
	m.set_shader_parameter("air", 0.0)
	m.set_shader_parameter("energy", 1.5)
	_ball(44.0, Vector3(-0.72, 0.24, 0.66).normalized() * 520.0, m, 64)


## Solar wings: a truss mast with panels both sides, clear of the middle of every window.
func _solar_wings() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fr := Shape.new()
	for s: float in [1.0, -1.0]:
		# beside each hangar window, turned a little toward it
		for z: float in [-1.0, 1.0]:
			_wing(st, fr, Vector3(s * 47.0, 8.5, z * 13.0), Vector3(s * 0.35, 0.12, z).normalized(), Vector3(s * -0.25, 0.8, -0.1 * z).normalized(), Vector3(s * 40.2, 8.9, z * 9.0))
		# off the outer corner of each pod
		_wing(st, fr, Vector3(s * -14.0, 8.2, s * -29.0), Vector3(s * -1.0, 0.1, s * -0.25).normalized(), Vector3(0.0, 0.75, s * 0.6).normalized(), Vector3(s * -10.2, 8.4, s * -25.8))
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = preload("res://assets/textures/space/solar.jpg")
	mat.metallic = 0.1
	mat.roughness = 0.3
	mat.emission_enabled = true   # the sheen of cells seen by planet light
	mat.emission_texture = mat.albedo_texture
	mat.emission_energy_multiplier = 0.10
	mat.metallic_specular = 0.7
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	st.generate_tangents()
	_mesh(st.commit(), mat, "SolarWings", false)
	_mesh(fr.commit(), Shape.paint(0.35, 0.5), "SolarFrames", false)


## at = root of the mast, u along it, n out of the panels' faces, from = where it joins the hull.
func _wing(st: SurfaceTool, fr: Shape, at: Vector3, u: Vector3, n: Vector3, from: Vector3) -> void:
	var v := n.cross(u).normalized()
	n = u.cross(v).normalized()
	var steel := Color(0.42, 0.44, 0.47)
	var b := Basis(u, n, v)
	if b.determinant() < 0.0:
		b = Basis(u, n, -v)
	fr.bar(from, at, 0.28, steel)
	var len_ := 15.0
	fr.bar(at, at + u * len_, 0.32, steel)
	for k in 5:
		var c := at + u * (1.9 + k * 2.9)
		for side: float in [-1.0, 1.0]:
			var m := c + v * side * 2.75
			var hu := u * 1.36
			var hv := v * 2.3
			var up := n if n.y >= 0.0 else -n
			var q := [m - hu - hv, m + hu - hv, m + hu + hv, m - hu + hv]
			var uv := [Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0)]
			for i: int in [0, 1, 2, 0, 2, 3]:
				st.set_normal(up)
				st.set_uv(uv[i])
				st.add_vertex(q[i] + n * 0.06)
			fr.box(m - n * 0.04, Vector3(2.8, 0.09, 4.7), 0.03, steel * 0.7, b)   # tray behind the cells
		fr.bar(c - v * 0.6, c + v * 0.6, 0.14, steel)
	fr.box(at + u * len_, Vector3(0.6, 0.6, 0.6), 0.1, steel, b)


func _mesh(mesh: Mesh, mat: Material, name_: String, shadow: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = name_
	mi.mesh = mesh
	mi.material_override = mat
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


## Sky-bridges (x 12.3 to 23.7 each side): a shin-high sill flat against the glass, and slim
## bright edges where the glass meets its roof.
func _glass_sills() -> void:
	var sh := Shape.new()
	var dark := Color(0.12, 0.13, 0.15)
	var pale := Color(0.27, 0.29, 0.32)
	for s: float in [1.0, -1.0]:
		var x := s * 18.0
		for z: float in [-1.0, 1.0]:
			sh.box(Vector3(x, 5.13, z * 1.46), Vector3(11.3, 0.24, 0.07), 0.015, dark)
			sh.box(Vector3(x, 5.265, z * 1.455), Vector3(11.3, 0.03, 0.085), 0.008, pale)
			sh.box(Vector3(x, 7.95, z * 1.46), Vector3(11.3, 0.07, 0.07), 0.015, pale)
			sh.box(Vector3(x, 2.86, s * -8.0 + z * 1.39), Vector3(11.3, 0.06, 0.06), 0.012, pale)   # the tube below
	_mesh(sh.commit(), Shape.paint(0.2, 0.5), "GlassSills", false)


# ---------------------------------------------------------------- hydroponics

## Fills the glass column (radius 1.1, floor to roof): collars, struts, planted trays and
## ring lights. Nothing sticks out more than 10 cm past the solid glass.
func _plant_column(at: Vector3) -> void:
	var sh := Shape.new()
	var dark := Color(0.13, 0.14, 0.16)
	var steel := Color(0.36, 0.38, 0.41)
	for c: Array in [[0.0, 0.42], [4.55, 0.5], [8.45, 0.5]]:
		sh.ring(at + Vector3(0, c[0], 0), 1.04, 1.19, c[1], dark)
		sh.ring(at + Vector3(0, float(c[0]) + float(c[1]) * 0.4, 0), 1.1, 1.215, 0.07, steel)
	sh.ring(at + Vector3(0, 0.0, 0), 0.0, 1.05, 0.4, dark)
	for k in 6:
		var a := k * TAU / 6.0 + 0.3
		var d := Vector3(cos(a), 0, sin(a)) * 1.12
		sh.bar(at + d, at + d + Vector3(0, 8.8, 0), 0.07, steel)
	sh.bar(at, at + Vector3(0, 8.8, 0), 0.16, steel)
	if _grow == null:
		_grow = StandardMaterial3D.new()
		_grow.albedo_color = Color(0.3, 0.5, 0.4)
		_grow.emission_enabled = true
		_grow.emission = Color(0.62, 1.0, 0.78)
		_grow.emission_energy_multiplier = 2.4
	var lit := Shape.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for k in 4:
		var y := 0.95 + k * 1.95 + (0.25 if k >= 2 else 0.0)
		sh.ring(at + Vector3(0, y, 0), 0.0, 0.82, 0.16, dark)
		sh.ring(at + Vector3(0, y + 0.12, 0), 0.74, 0.84, 0.1, steel)
		lit.ring(at + Vector3(0, y + 1.72, 0), 0.62, 0.74, 0.05, Color.WHITE)
		for j in 5:   # leaf clumps
			var a := j * TAU / 5.0 + k * 0.7
			_leaves(sh, at + Vector3(cos(a) * 0.5, y + 0.14, sin(a) * 0.5), rng)
	_mesh(sh.commit(), Shape.paint(0.0, 0.6), "PlantColumn", false)
	_mesh(lit.commit(), _grow, "GrowRings", false)


func _leaves(sh: Shape, at: Vector3, rng: RandomNumberGenerator) -> void:
	for i in 12:
		var a := rng.randf_range(0.0, TAU)
		var len_ := rng.randf_range(0.45, 1.0)
		var lean := rng.randf_range(0.15, 0.55)
		var out := Vector3(cos(a), 0, sin(a))
		var w := rng.randf_range(0.08, 0.15)
		var g := rng.randf_range(0.7, 1.25)
		var col := Color(0.10 * g, 0.36 * g, 0.07 * g)
		var prev := at
		var side := Vector3(-out.z, 0, out.x)
		for k in 3:   # an arching blade in three pieces
			var t := (k + 1) / 3.0
			var p := at + Vector3.UP * len_ * (t - 0.35 * t * t) + out * lean * t * t * 0.8
			p = Vector3(clampf(p.x, at.x - 0.42, at.x + 0.42), p.y, clampf(p.z, at.z - 0.42, at.z + 0.42))
			var w0: float = [0.5, 1.0, 0.75][k] * w
			var w1: float = [1.0, 0.75, 0.0][k] * w
			var n := (p - prev).cross(side).normalized()
			sh.leaf(prev, p, side, w0, w1, n, col * (0.75 + 0.35 * t))
			prev = p


# ---------------------------------------------------------------- cargo crates

static var _crate_mat: StandardMaterial3D
static var _crates := {}

## A moulded cargo crate, base centre at pos, exactly filling size (it stands over a solid block).
static func crate(parent: Node3D, pos: Vector3, size: Vector3) -> void:
	var at := Node3D.new()   # on hosts too: set_dressing.gd keeps its solid props clear of every marked prop
	at.set_meta("prop", "crates2")
	at.position = pos
	parent.add_child(at)
	if DisplayServer.get_name() == "headless":
		return
	if _crate_mat == null:
		_crate_mat = Shape.paint(0.15, 0.55)
	var key := size
	if not _crates.has(key):
		_crates[key] = _crate_mesh(size)
	var mi := MeshInstance3D.new()
	mi.name = "Crate"
	mi.mesh = _crates[key]
	mi.material_override = _crate_mat
	at.add_child(mi)


static func _crate_mesh(s: Vector3) -> Mesh:
	var sh := Shape.new()
	var shell := Color(0.25, 0.275, 0.30)
	var dark := Color(0.075, 0.08, 0.09)
	var trim := Color(0.40, 0.42, 0.44)
	var paint := Color(0.62, 0.25, 0.04)
	var h := s.y
	sh.box(Vector3(0, h * 0.5, 0), Vector3(s.x - 0.12, h - 0.1, s.z - 0.12), 0.03, dark)                 # core
	sh.box(Vector3(0, 0.07, 0), Vector3(s.x - 0.02, 0.14, s.z - 0.02), 0.03, dark * 1.4)                 # foot
	sh.box(Vector3(0, h * 0.62, 0), Vector3(s.x - 0.05, 0.035, s.z - 0.05), 0.01, dark * 0.6)             # lid joint
	sh.box(Vector3(0, h - 0.13, 0), Vector3(s.x - 0.01, 0.24, s.z - 0.01), 0.05, shell)                   # lid
	sh.box(Vector3(0, h - 0.02, 0), Vector3(s.x - 0.42, 0.04, s.z - 0.42), 0.015, shell * 0.72)           # lid plate
	for i in 3:                                                                                               # ribs across the lid
		sh.box(Vector3((i - 1) * (s.x - 0.42) * 0.3, h - 0.012, 0), Vector3(0.09, 0.035, s.z - 0.52), 0.012, shell, Basis.IDENTITY)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var c := Vector3(x * (s.x * 0.5 - 0.1), h * 0.5, z * (s.z * 0.5 - 0.1))
			sh.box(c, Vector3(0.2, h - 0.02, 0.2), 0.045, trim * 0.62)                                      # corner posts
			sh.box(c + Vector3(0, h * 0.5 - 0.09, 0), Vector3(0.215, 0.19, 0.215), 0.05, trim)              # caps
			sh.box(c - Vector3(0, h * 0.5 - 0.11, 0), Vector3(0.215, 0.2, 0.215), 0.05, trim)
	for side in 4:
		var b := Basis(Vector3.UP, side * PI / 2.0)
		var wide: float = s.x if side % 2 == 0 else s.z
		var deep: float = (s.z if side % 2 == 0 else s.x) * 0.5
		var at := func(x: float, y: float, z: float) -> Vector3: return b * Vector3(x, y, deep + z)
		var w := wide - 0.46
		sh.box(at.call(0, h * 0.36, -0.045), Vector3(w, h * 0.42, 0.06), 0.025, shell, b)                 # side panel
		sh.box(at.call(0, h * 0.36, -0.02), Vector3(w - 0.16, h * 0.26, 0.03), 0.012, shell * 0.75, b)
		sh.box(at.call(0, h * 0.60, -0.03), Vector3(w, 0.075, 0.05), 0.012, paint, b)                      # paint stripe
		for x: float in [-1.0, 1.0]:                                                                        # latches
			sh.box(at.call(x * w * 0.3, h * 0.72, -0.015), Vector3(0.1, 0.2, 0.05), 0.015, trim, b)
			sh.box(at.call(x * w * 0.3, h * 0.67, 0.0), Vector3(0.07, 0.07, 0.04), 0.012, dark, b)
		if side % 2 == 0:                                                                                   # grab handle
			sh.box(at.call(0, h * 0.40, -0.01), Vector3(0.3, 0.1, 0.03), 0.012, dark, b)
			sh.box(at.call(0, h * 0.43, 0.0), Vector3(0.26, 0.03, 0.03), 0.01, trim, b)
	return sh.commit()


# ---------------------------------------------------------------- small solid shapes, one mesh

## Bevelled boxes, bars, rings and blades with painted colours, all in one mesh.
class Shape:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()

	static func paint(metal: float, rough: float) -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.metallic = metal
		m.roughness = rough
		m.metallic_specular = 0.45
		return m

	func tri(p0: Vector3, p1: Vector3, p2: Vector3, nn: Vector3, col: Color) -> void:
		if (p1 - p0).cross(p2 - p0).dot(nn) > 0.0:   # Godot draws clockwise faces
			var t := p1
			p1 = p2
			p2 = t
		for p: Vector3 in [p0, p1, p2]:
			v.append(p)
			n.append(nn)
			c.append(col)

	func quad(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, nn: Vector3, col: Color) -> void:
		tri(p0, p1, p2, nn, col)
		tri(p0, p2, p3, nn, col)

	## A box with cut edges. The cut faces are lighter, like worn paint catching light.
	func box(at: Vector3, size: Vector3, bev: float, col: Color, b := Basis.IDENTITY) -> void:
		var h := size * 0.5
		var i := h - Vector3.ONE * minf(bev, minf(h.x, minf(h.y, h.z)) * 0.9)
		var ax := [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
		var pale := Color(minf(col.r * 1.45, 1.0), minf(col.g * 1.45, 1.0), minf(col.b * 1.45, 1.0))
		for a in 3:
			var u: Vector3 = ax[(a + 1) % 3]
			var w: Vector3 = ax[(a + 2) % 3]
			var iu := u * i.dot(u)
			var iw := w * i.dot(w)
			for s: float in [-1.0, 1.0]:
				var f: Vector3 = ax[a] * s * h[a]
				quad(at + b * (f - iu - iw), at + b * (f + iu - iw), at + b * (f + iu + iw), at + b * (f - iu + iw), b * (ax[a] * s), col)
				# the edge between this face and the next axis' face
				for t: float in [-1.0, 1.0]:
					var f2: Vector3 = u * t * h.dot(u)
					var p: Vector3 = f + u * t * i.dot(u)
					var q: Vector3 = f2 + ax[a] * s * i[a]
					quad(at + b * (p - iw), at + b * (p + iw), at + b * (q + iw), at + b * (q - iw), b * ((ax[a] * s + u * t).normalized()), pale)
		for x: float in [-1.0, 1.0]:
			for y: float in [-1.0, 1.0]:
				for z: float in [-1.0, 1.0]:
					var s := Vector3(x, y, z)
					tri(at + b * (Vector3(h.x, i.y, i.z) * s), at + b * (Vector3(i.x, h.y, i.z) * s), at + b * (Vector3(i.x, i.y, h.z) * s), b * s.normalized(), pale)

	func bar(p: Vector3, q: Vector3, w: float, col: Color) -> void:
		var y := (q - p).normalized()
		var x := y.cross(Vector3.RIGHT if absf(y.x) < 0.9 else Vector3.UP).normalized()
		box((p + q) * 0.5, Vector3(w, p.distance_to(q), w), w * 0.2, col, Basis(x, y, x.cross(y)))

	## A flat ring (or a disc when r0 is 0) standing h high from at.
	func ring(at: Vector3, r0: float, r1: float, h: float, col: Color) -> void:
		var k := 28
		var up := Vector3(0, h, 0)
		for i in k:
			var a := Vector3(cos(i * TAU / k), 0, sin(i * TAU / k))
			var b := Vector3(cos((i + 1) * TAU / k), 0, sin((i + 1) * TAU / k))
			var m := (a + b).normalized()
			quad(at + a * r1, at + b * r1, at + b * r1 + up, at + a * r1 + up, m, col)
			quad(at + a * r0 + up, at + b * r0 + up, at + b * r1 + up, at + a * r1 + up, Vector3.UP, col)
			quad(at + a * r0, at + b * r0, at + b * r1, at + a * r1, Vector3.DOWN, col)
			if r0 > 0.0:
				quad(at + a * r0, at + b * r0, at + b * r0 + up, at + a * r0 + up, -m, col)

	## One piece of a leaf, drawn both ways round.
	func leaf(p: Vector3, q: Vector3, side: Vector3, w0: float, w1: float, nn: Vector3, col: Color) -> void:
		for s: float in [-1.0, 1.0]:
			quad(p - side * w0, p + side * w0, q + side * w1, q - side * w1, nn * s, col)

	func commit() -> ArrayMesh:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_COLOR] = c
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		return m
