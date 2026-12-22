extends Node
## Small visual fixes that belong to this map only (office).
## Looks only: adds no collision, so it is skipped on servers. --no-detail turns it off for "before" shots.
##
## Graphics swarm (2026-12-22). What it adds to Head Office:
##   - sun: the south and west walls let the low sun in through their windows (the real sun
##     and its shadows: the solid wall stops casting, a shadow-only wall with holes takes over)
##   - windows: frames, mullions, sills, a few roller blinds, soft daylight on floor and ceiling
##   - clear glass in the partitions, with metal rails above and below
##   - cubicles: metal caps and posts, fabric joints, pinned paper, desk lamps
##   - ceilings: single stained and missing tiles, air vents
##   - pictures on the core walls, drawer fronts, shelves, roof plant grilles, yard paint
## Everything is merged: one mesh per material.

const Glass := preload("res://shaders/office_glass.gdshader")
const Spill := preload("res://shaders/office_spill.gdshader")
const RM := preload("res://scripts/art/real_mat.gd")

const UP := 4.5
const TOP := 9.0
const ROOF := 9.5
const BX := 20.0
const BZ := 15.0
const WX := 32.0
const WZ := 7.0

const DARK := Color(0.045, 0.05, 0.055)      # window frames
const ALU := Color(0.42, 0.44, 0.46)
const STONE := Color(0.62, 0.61, 0.58)
const PAPER := Color(0.78, 0.77, 0.72)
const NOTES := [Color(0.80, 0.66, 0.16), Color(0.75, 0.32, 0.30), Color(0.25, 0.52, 0.62), Color(0.42, 0.58, 0.28)]

var map: Node3D
var rng := RandomNumberGenerator.new()


static func attach(m: Node3D) -> void:
	if DisplayServer.get_name() == "headless" or OS.get_cmdline_user_args().has("--no-detail"):
		return
	var n: Node = load("res://scripts/art/detail/office.gd").new()
	n.name = "MapDetail"
	m.add_child(n)


## A mesh being built: coloured boxes and flat quads.
class Build:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var ix := PackedInt32Array()

	func quad(p: Array, nrm: Vector3, col: Color, uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)], uvs2 := []) -> void:
		var b := v.size()
		for i in 4:
			v.append(p[i])
			n.append(nrm)
			c.append(col)
			uv.append(uvs[i])
			uv2.append(uvs2[i] if not uvs2.is_empty() else Vector2.ZERO)
		if ((p[1] - p[0]) as Vector3).cross(p[2] - p[0]).dot(nrm) > 0.0:   # Godot draws clockwise faces
			ix.append_array([b, b + 2, b + 1, b, b + 3, b + 2])
		else:
			ix.append_array([b, b + 1, b + 2, b, b + 2, b + 3])

	## size is measured along the basis' own axes.
	func box(at: Vector3, size: Vector3, col: Color, bas := Basis.IDENTITY) -> void:
		var h := size * 0.5
		var ax := [bas.x * h.x, bas.y * h.y, bas.z * h.z]
		var nx := [bas.x, bas.y, bas.z]
		for k in 3:
			for s: float in [-1.0, 1.0]:
				var o: Vector3 = at + ax[k] * s
				var a: Vector3 = ax[(k + 1) % 3]
				var d: Vector3 = ax[(k + 2) % 3]
				quad([o - a - d, o + a - d, o + a + d, o - a + d], nx[k] * s, col)

	## A flat sheet facing nrm: w along `along`, h across.
	func sheet(at: Vector3, along: Vector3, nrm: Vector3, w: float, h: float, col: Color, turn := 0.0, uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]) -> void:
		var up := nrm.cross(along).normalized()
		if absf(up.y) > 0.5 and up.y < 0.0:
			up = -up
		var a := (along * cos(turn) + up * sin(turn)) * w * 0.5
		var u := (up * cos(turn) - along * sin(turn)) * h * 0.5
		quad([at - a - u, at + a - u, at + a + u, at - a + u], nrm, col, uvs)

	func cone(at: Vector3, axis: Vector3, r0: float, r1: float, length: float, col: Color, sides := 10) -> void:
		var y := axis.normalized()
		var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
		var z := x.cross(y)
		for i in sides:
			var d0 := x * cos(TAU * i / sides) + z * sin(TAU * i / sides)
			var d1 := x * cos(TAU * (i + 1) / sides) + z * sin(TAU * (i + 1) / sides)
			quad([at + d0 * r0, at + d1 * r0, at + y * length + d1 * r1, at + y * length + d0 * r1], (d0 + d1).normalized(), col)

	func make(parent: Node, name_: String, mat: Material, shadows := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF) -> MeshInstance3D:
		if v.is_empty():
			return null
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_COLOR] = c
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_TEX_UV2] = uv2
		a[Mesh.ARRAY_INDEX] = ix
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		var mi := MeshInstance3D.new()
		mi.name = name_
		mi.mesh = am
		mi.material_override = mat
		mi.cast_shadow = shadows
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		parent.add_child(mi)
		return mi


var frames := Build.new()    # window frames: these throw shadows in the sunlight
var metal := Build.new()
var matte := Build.new()
var cloth := Build.new()     # roller blinds with the day behind them
var spill := Build.new()
var stains := Build.new()
var pictures := Build.new()
var glows := Build.new()     # lit undersides of desk lamps


func _ready() -> void:
	map = get_parent() as Node3D
	rng.seed = 20261222
	if not map.is_node_ready():
		await map.ready
	_sun_through_walls()
	_windows()
	_daylight()
	_partition_rails()
	_cubicles()
	_ceilings()
	_pictures()
	_furniture()
	_roof()
	_yard()
	_make()
	for i in 9:   # breakables.gd picks out the panes and gives them its own look first
		await get_tree().physics_frame
	if is_inside_tree():
		_clear_glass()


func _paint(rough: float, metallic := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = rough
	m.metallic = metallic
	m.metallic_specular = 0.4
	return m


func _make() -> void:
	frames.make(self, "WindowFrames", _paint(0.45, 0.2), GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
	metal.make(self, "MetalTrim", _paint(0.4, 0.35))
	matte.make(self, "MatteTrim", _paint(0.85))
	var cm := _paint(0.9)
	cm.emission_enabled = true
	cm.emission = Color(0.80, 0.70, 0.52)
	cm.emission_energy_multiplier = 0.45
	cloth.make(self, "RollerBlinds", cm)
	var sm := ShaderMaterial.new()
	sm.shader = Spill
	var sp := spill.make(self, "Daylight", sm)
	sp.sorting_offset = -50.0   # under glass, smoke and people's effects
	var st := _paint(0.9)
	st.albedo_texture = RM.tex("office", "stain.png")
	st.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	stains.make(self, "CeilingStains", st)
	var pm := _paint(0.6)
	pm.albedo_texture = RM.tex("office", "art.jpg")
	pictures.make(self, "Pictures", pm)
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.albedo_color = Color(3.2, 2.1, 1.1)
	glows.make(self, "LampGlow", gm)


# ---------------------------------------------------------------- windows and sun

## [solid wall's middle, its size, windows in it as [from, to, bottom, top] along the wall]
func _sun_through_walls() -> void:
	var walls := [
		[Vector3(0, TOP / 2.0, BZ), Vector3(BX * 2 + 0.6, TOP, 0.5)],
		[Vector3(-BX, TOP / 2.0, 0), Vector3(0.5, TOP, BZ * 2 + 0.6)],
		[Vector3((BX + WX) / 2.0, TOP / 2.0, WZ), Vector3(WX - BX, TOP, 0.5)],
	]
	var shade := Build.new()
	for w in walls:
		var at: Vector3 = w[0]
		var size: Vector3 = w[1]
		var solid: CSGBox3D = null
		for c in map.get_children():
			if c is CSGBox3D and (c as CSGBox3D).position.distance_to(at) < 0.02 and (c as CSGBox3D).size.distance_to(size) < 0.02:
				solid = c
				break
		if solid == null:
			continue
		var in_x := size.x > size.z
		var half := (size.x if in_x else size.z) * 0.5
		var mid := at.x if in_x else at.z
		var lo := INF
		var hi := -INF
		for win in map.windows:   # both floors have the same run
			var p: Vector3 = win[0]
			var s: Vector3 = win[2]
			if in_x == (s.x > s.z) and absf((p.z - at.z) if in_x else (p.x - at.x)) < 0.5 and absf(p.x - at.x if in_x else p.z - at.z) < half:
				var m := p.x if in_x else p.z
				var h := (s.x if in_x else s.z) * 0.5
				lo = minf(lo, m - h)
				hi = maxf(hi, m + h)
		if lo > hi:
			continue
		solid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var parts := []   # [from, to, bottom, top]
		for band in [[0.0, 1.4], [3.0, UP + 1.4], [UP + 3.0, TOP]]:
			parts.append([mid - half, mid + half, band[0], band[1]])
		for band in [[1.4, 3.0], [UP + 1.4, UP + 3.0]]:
			parts.append([mid - half, lo, band[0], band[1]])
			parts.append([hi, mid + half, band[0], band[1]])
		for q in parts:
			var m: float = (q[0] + q[1]) * 0.5
			var l: float = q[1] - q[0]
			var c := Vector3(m, (q[2] + q[3]) * 0.5, at.z) if in_x else Vector3(at.x, (q[2] + q[3]) * 0.5, m)
			shade.box(c, Vector3(l, q[3] - q[2], 0.3) if in_x else Vector3(0.3, q[3] - q[2], l), Color.WHITE)
	shade.make(self, "SunWalls", StandardMaterial3D.new(), GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)


func _windows() -> void:
	for w in map.windows:
		var c: Vector3 = w[0]
		var n: Vector3 = w[1]
		var s: Vector3 = w[2]
		var a := Vector3(1, 0, 0) if s.x > s.z else Vector3(0, 0, 1)
		var bas := Basis(a, Vector3.UP, a.cross(Vector3.UP))
		var L := maxf(s.x, s.z)
		var hh := s.y * 0.5
		frames.box(c + n * 0.055 + Vector3.UP * (hh + 0.03), Vector3(L + 0.14, 0.09, 0.15), DARK, bas)
		frames.box(c + n * 0.04 - Vector3.UP * (hh - 0.02), Vector3(L + 0.14, 0.05, 0.11), DARK, bas)
		matte.box(c + n * 0.085 - Vector3.UP * (hh + 0.03), Vector3(L + 0.2, 0.05, 0.2), STONE, bas)
		var bays := maxi(1, int(round(L / 1.5)))
		var bw := L / bays
		for i in bays + 1:
			var end := i == 0 or i == bays
			frames.box(c + a * (-L * 0.5 + bw * i) + n * 0.045, Vector3(0.08 if end else 0.055, s.y, 0.13 if end else 0.10), DARK, bas)
		for i in bays:
			var bc := c + a * (-L * 0.5 + bw * (i + 0.5))
			# a slimmer bar low down, so each bay has an opening light
			frames.box(bc + n * 0.035 - Vector3.UP * (hh - 0.42), Vector3(bw - 0.05, 0.035, 0.05), DARK, bas)
			var r := rng.randf()
			if r < 0.36:
				var drop := rng.randf_range(0.18, 0.62) if r < 0.3 else 1.1
				cloth.box(bc + n * 0.062 + Vector3.UP * (hh - drop * 0.5), Vector3(bw - 0.09, drop, 0.008), Color(0.60, 0.56, 0.47), bas)
				frames.box(bc + n * 0.062 + Vector3.UP * (hh - drop - 0.012), Vector3(bw - 0.09, 0.03, 0.022), ALU, bas)


## Soft light from the glass on the floor and ceiling next to it.
func _daylight() -> void:
	# [from, to, inward, reach, floor (or null), ceiling, strength]
	var runs := [
		[Vector3(-19.5, 0, 14.75), Vector3(19.5, 0, 14.75), 5.0, 0.1, 4.2, 0.8],
		[Vector3(-17.2, 0, -14.75), Vector3(-2.9, 0, -14.75), 4.1, 0.1, 4.2, 0.6],
		[Vector3(5.2, 0, -14.75), Vector3(17.4, 0, -14.75), 4.1, 0.1, 4.2, 0.6],
		[Vector3(19.75, 0, 7.4), Vector3(19.75, 0, 14.5), 5.0, 0.1, 4.2, 0.6],
		[Vector3(-19.5, 0, 14.75), Vector3(19.5, 0, 14.75), 5.0, UP + 0.01, TOP, 0.8],
		[Vector3(-19.5, 0, -14.75), Vector3(19.5, 0, -14.75), 5.0, UP + 0.01, TOP, 0.6],
		[Vector3(-19.75, 0, -14.5), Vector3(-19.75, 0, -5.2), 5.0, UP + 0.01, TOP, 0.7],
		[Vector3(-19.75, 0, 5.2), Vector3(-19.75, 0, 14.5), 5.0, UP + 0.01, TOP, 0.7],
		[Vector3(-19.75, 0, -5.2), Vector3(-19.75, 0, 5.2), 5.0, null, TOP, 0.7],
		[Vector3(19.75, 0, 7.4), Vector3(19.75, 0, 14.5), 5.0, UP + 0.01, TOP, 0.6],
		[Vector3(19.75, 0, -14.5), Vector3(19.75, 0, -7.4), 5.0, UP + 0.01, TOP, 0.6],
		[Vector3(31.75, 0, -4.4), Vector3(31.75, 0, 6.5), 4.5, 0.1, 4.2, 0.6],
		[Vector3(31.75, 0, -4.4), Vector3(31.75, 0, 6.5), 4.5, UP + 0.01, TOP, 0.6],
		[Vector3(23.0, 0, 6.75), Vector3(31.0, 0, 6.75), 4.5, 0.1, 4.2, 0.8],
		[Vector3(23.0, 0, 6.75), Vector3(31.0, 0, 6.75), 4.5, UP + 0.01, TOP, 0.8],
	]
	for r in runs:
		var a: Vector3 = r[0]
		var b: Vector3 = r[1]
		var in_x := absf(b.x - a.x) > absf(b.z - a.z)
		var inward := Vector3(0, 0, -signf(a.z)) if in_x else Vector3(1.0 if a.x < 0.0 else -1.0, 0, 0)
		var L := a.distance_to(b)
		var d: Vector3 = inward * float(r[2])
		var m := (a + b) * 0.5
		for y in [r[3], r[4]]:
			if y == null:
				continue
			var top: bool = y == r[4]
			var h := Vector3.UP * (float(y) + (-0.014 if top else 0.016))
			var k := float(r[5]) * (0.75 if top else 1.0)
			var col := Color(k, k, k)
			for half in [[a, m], [b, m]]:   # UV2.y runs in from each end
				spill.quad([half[0] + h, half[1] + h, half[1] + d + h, half[0] + d + h], Vector3.DOWN if top else Vector3.UP, col,
					[Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], [Vector2(0, 0), Vector2(0, L * 0.5), Vector2(1, L * 0.5), Vector2(1, 0)])


# ---------------------------------------------------------------- partitions

func _partition_rails() -> void:
	# upstairs the walls stop 30 cm short of the ceiling: close the slot, daylight glared through it
	for p in map.partitions:
		var a0: Vector3 = p[0]
		var b0: Vector3 = p[1]
		var d := (b0 - a0).normalized()
		metal.box((a0 + b0) * 0.5 + Vector3.UP * 4.342, Vector3(a0.distance_to(b0) + 0.08, 0.29, 0.10), Color(0.22, 0.235, 0.25), Basis(d, Vector3.UP, d.cross(Vector3.UP)))
	for g in map.glass_runs:
		var at: Vector3 = g[0]
		var a: Vector3 = (g[1] as Vector3).normalized()
		var L: float = g[2]
		var bas := Basis(a, Vector3.UP, a.cross(Vector3.UP))
		metal.box(at + Vector3.UP * 1.205, Vector3(L + 0.02, 0.045, 0.165), ALU, bas)
		metal.box(at + Vector3.UP * 2.215, Vector3(L + 0.02, 0.05, 0.165), ALU, bas)
		metal.box(at + Vector3.UP * 0.075, Vector3(L + 0.01, 0.13, 0.145), DARK, bas)
		# shadow gaps between the veneer panels
		var k := maxi(1, int(round(L / 1.5)))
		for i in range(1, k):
			for s: float in [-1.0, 1.0]:
				matte.sheet(at + a * (-L * 0.5 + L * i / k) + bas.z * s * 0.071 + Vector3.UP * 0.66, a, bas.z * s, 0.014, 1.02, Color(0.02, 0.015, 0.012))
		for e: float in [-1.0, 1.0]:   # end posts, no wider than the wall's own trim
			metal.box(at + a * e * (L * 0.5 - 0.02) + Vector3.UP * 1.7, Vector3(0.05, 0.98, 0.07), ALU, bas)


## The panes keep their collision and shattering (breakables.gd): only what they look like changes.
func _clear_glass() -> void:
	var gm := ShaderMaterial.new()
	gm.shader = Glass
	gm.set_shader_parameter("view_tex", RM.tex("sky", "office.jpg"))
	for n in map.get_children():
		var b := n as CSGBox3D
		if b == null or b.position.z < -BZ or b.position.y > TOP:
			continue
		var m := b.material as BaseMaterial3D
		if m != null and m.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and minf(b.size.x, b.size.z) < 0.1:
			b.material = gm
			b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _cubicles() -> void:
	var lamps := 0
	for i in map.desks.size():
		var o: Vector3 = map.desks[i]
		var back := o + Vector3(1.5, 0, 1.6)
		var side := o + Vector3(0.05, 0, 1.6)
		var bz := Basis(Vector3(0, 0, 1), Vector3.UP, Vector3(-1, 0, 0))
		metal.box(back + Vector3.UP * 1.305, Vector3(3.02, 0.035, 0.125), ALU)
		metal.box(side + Vector3.UP * 1.307, Vector3(3.02, 0.035, 0.125), ALU, bz)
		metal.box(back + Vector3.UP * 0.15, Vector3(3.01, 0.1, 0.115), DARK)
		metal.box(side + Vector3.UP * 0.15, Vector3(3.01, 0.1, 0.115), DARK, bz)
		for p in [o + Vector3(2.98, 0, 1.6), o + Vector3(0.05, 0, 0.1), o + Vector3(0.05, 0, 3.1), o + Vector3(0.05, 0, 1.6)]:
			metal.box(p + Vector3.UP * 0.67, Vector3(0.13, 1.32, 0.13), ALU)
		# joints in the fabric, both faces
		for s: float in [-1.0, 1.0]:
			for t in [1.0, 2.0]:
				matte.sheet(o + Vector3(t, 0.75, 1.6 + s * 0.061), Vector3.RIGHT, Vector3(0, 0, s), 0.012, 1.06, Color(0.03, 0.035, 0.04))
			matte.sheet(o + Vector3(1.55, 0.86, 1.6 + s * 0.0605), Vector3.RIGHT, Vector3(0, 0, s), 2.8, 0.012, Color(0.03, 0.035, 0.04))
		# things pinned up over the desk
		for k in rng.randi_range(2, 5):
			var note := rng.randf() < 0.55
			var w := 0.085 if note else 0.21
			var h := 0.085 if note else 0.29
			var col: Color = NOTES[rng.randi() % 4] if note else PAPER
			matte.sheet(o + Vector3(rng.randf_range(0.4, 2.7), rng.randf_range(0.98, 1.08), 1.538 - 0.001 * k), Vector3.RIGHT, Vector3(0, 0, -1), w, h, col, rng.randf_range(-0.09, 0.09))
		for k in rng.randi_range(0, 3):
			matte.sheet(o + Vector3(0.112 + 0.001 * k, rng.randf_range(0.98, 1.1), rng.randf_range(0.4, 1.3)), Vector3(0, 0, 1), Vector3.RIGHT, 0.085, 0.085, NOTES[rng.randi() % 4], rng.randf_range(-0.12, 0.12))
		# a lamp clamped to the side panel, bent over the desk; some were left on
		if i % 2 == 0:
			var foot := o + Vector3(0.07, 1.32, 0.45)
			var elbow := foot + Vector3(0.06, 0.24, 0.0)
			var head := foot + Vector3(0.42, 0.20, 0.08)
			metal.box(foot + Vector3(0, 0.02, 0), Vector3(0.1, 0.05, 0.08), DARK)
			_rod(foot, elbow, 0.018)
			_rod(elbow, head, 0.018)
			metal.cone(head + Vector3.UP * 0.05, Vector3.DOWN, 0.03, 0.10, 0.12, Color(0.10, 0.22, 0.25))
			if i % 4 == 0 and lamps < 7:
				lamps += 1
				glows.sheet(head + Vector3.DOWN * 0.055, Vector3.RIGHT, Vector3.DOWN, 0.12, 0.12, Color.WHITE)
				var l := SpotLight3D.new()   # shines down only: no orange patch on the ceiling
				l.light_color = Color(1.0, 0.66, 0.34)
				l.light_energy = 1.7
				l.spot_range = 4.0
				l.spot_angle = 68.0
				l.spot_angle_attenuation = 0.8
				l.spot_attenuation = 0.6
				l.rotation_degrees.x = -90.0
				l.light_specular = 0.2
				l.light_volumetric_fog_energy = 0.3
				l.position = head + Vector3(0.1, -0.12, 0.05)
				l.distance_fade_enabled = true
				l.distance_fade_begin = 26.0
				l.distance_fade_length = 8.0
				add_child(l)
			else:
				metal.sheet(head + Vector3.DOWN * 0.055, Vector3.RIGHT, Vector3.DOWN, 0.12, 0.12, Color(0.5, 0.5, 0.48))


func _rod(a: Vector3, b: Vector3, w: float) -> void:
	var y := (b - a).normalized()
	var x := y.cross(Vector3.BACK).normalized()
	metal.box((a + b) * 0.5, Vector3(w, a.distance_to(b), w), DARK, Basis(x, y, x.cross(y)))


# ---------------------------------------------------------------- ceilings

const TILE := 0.6

func _ceilings() -> void:
	# [area, height]; the tile grid sits on whole steps of 0.6 m in the world
	var areas := [[Rect2(-17, -9.8, 10.5, 24), 4.2], [Rect2(6.5, -9.8, 13, 24), 4.2], [Rect2(-6, 5.6, 12, 9), 4.2],
		[Rect2(-19, -14.5, 12.5, 29), TOP], [Rect2(6.5, -14.5, 13, 29), TOP], [Rect2(-6, 5.6, 12, 9), TOP], [Rect2(-6, -14.5, 12, 9), TOP],
		[Rect2(20.6, -6.2, 11, 12.6), TOP], [Rect2(20.6, -4, 11, 10.4), 4.2]]
	for ar in areas:
		var r: Rect2 = ar[0]
		var y: float = ar[1]
		var cells := int(r.get_area() / (TILE * TILE))
		var used := {}
		for k in int(cells * 0.05):
			var ix := floori(rng.randf_range(r.position.x, r.end.x - TILE) / TILE)
			var iz := floori(rng.randf_range(r.position.y, r.end.y - TILE) / TILE)
			var key := Vector2i(ix, iz)
			if used.has(key):
				continue
			used[key] = true
			var c := Vector3((ix + 0.5) * TILE, y, (iz + 0.5) * TILE)
			if _by_light(c):
				continue
			var what := rng.randf()
			if what < 0.40:
				stains.sheet(c + Vector3.DOWN * 0.012, Vector3.RIGHT, Vector3.DOWN, TILE, TILE, Color.WHITE, (rng.randi() % 4) * PI * 0.5)
			elif what < 0.66:
				_vent(c)
			elif what < 0.86:
				_hole(c)


func _by_light(c: Vector3) -> bool:
	for x in [-12.0, 0.0, 12.0, -10.5, 10.5, 26.0]:
		for z in [-7.0, 7.0, -12.3, 12.3, 1.5]:
			if absf(c.x - x) < 1.4 and absf(c.z - z) < 0.8:
				return true
	return false


## An air vent: sloping slats in a square frame.
func _vent(c: Vector3) -> void:
	matte.sheet(c + Vector3.DOWN * 0.012, Vector3.RIGHT, Vector3.DOWN, 0.56, 0.56, Color(0.05, 0.05, 0.055))
	for k in 5:
		metal.box(c + Vector3(0, -0.026, -0.2 + k * 0.1), Vector3(0.5, 0.012, 0.062), Color(0.52, 0.53, 0.53), Basis(Vector3.RIGHT, 0.35))
	for s: float in [-1.0, 1.0]:
		metal.box(c + Vector3(0, -0.02, s * 0.27), Vector3(0.6, 0.03, 0.06), Color(0.60, 0.61, 0.60))
		metal.box(c + Vector3(s * 0.27, -0.02, 0), Vector3(0.06, 0.03, 0.6), Color(0.60, 0.61, 0.60))


## A missing tile: the dark void above, its metal edge, now and then a cable or the tile itself hanging.
func _hole(c: Vector3) -> void:
	matte.sheet(c + Vector3.DOWN * 0.012, Vector3.RIGHT, Vector3.DOWN, 0.575, 0.575, Color(0.012, 0.012, 0.014))
	matte.sheet(c + Vector3(0.05, -0.015, 0.1), Vector3.RIGHT, Vector3.DOWN, 0.57 * 0.8, 0.09, Color(0.10, 0.10, 0.11))   # a pipe up there
	for s: float in [-1.0, 1.0]:
		metal.box(c + Vector3(0, -0.012, s * 0.292), Vector3(0.6, 0.02, 0.018), ALU)
		metal.box(c + Vector3(s * 0.292, -0.012, 0), Vector3(0.018, 0.02, 0.6), ALU)
	var r := rng.randf()
	if r < 0.4:   # the tile, hanging by one edge (well over head height)
		var tip := rng.randf_range(0.5, 1.1)
		var bas := Basis(Vector3.RIGHT, tip)
		matte.box(c + Vector3(0, -0.02, -0.28) + bas.z * 0.28, Vector3(0.56, 0.018, 0.56), Color(0.62, 0.61, 0.57), bas)
	elif r < 0.75:   # loose cable
		var p := c + Vector3(-0.15, -0.01, 0.05)
		for k in 6:
			var q := p + Vector3(0.05, -0.16 + 0.05 * k, 0.02 * sin(k * 1.3))
			_rod(p, q, 0.014)
			p = q


# ---------------------------------------------------------------- walls and furniture

func _pictures() -> void:
	# [middle, inward, width, height, which picture]
	var list := [
		[Vector3(-14.6, 1.95, -10.4), Vector3(0, 0, 1), 1.7, 1.2, 2], [Vector3(-12.2, 1.95, -10.4), Vector3(0, 0, 1), 1.2, 1.2, 0],
		[Vector3(12.0, 1.95, -10.4), Vector3(0, 0, 1), 1.2, 1.2, 3], [Vector3(14.6, 1.95, -10.4), Vector3(0, 0, 1), 1.7, 1.2, 1], [Vector3(17.2, 1.95, -10.4), Vector3(0, 0, 1), 1.2, 1.2, 2],
		[Vector3(-17.4, 1.95, -6.0), Vector3(1, 0, 0), 1.2, 1.2, 1], [Vector3(-17.4, 1.95, -2.0), Vector3(1, 0, 0), 1.7, 1.2, 3], [Vector3(-17.4, 1.95, 2.0), Vector3(1, 0, 0), 1.2, 1.2, 0],
		[Vector3(19.75, 1.95, 0.1), Vector3(-1, 0, 0), 1.2, 1.2, 0], [Vector3(19.75, 1.95, 5.2), Vector3(-1, 0, 0), 1.4, 1.2, 3],
		[Vector3(19.75, UP + 1.9, 1.0), Vector3(-1, 0, 0), 1.7, 1.2, 2], [Vector3(19.75, UP + 1.9, -5.0), Vector3(-1, 0, 0), 1.4, 1.2, 1],
		[Vector3(20.25, UP + 1.9, 1.0), Vector3(1, 0, 0), 1.7, 1.2, 3], [Vector3(20.25, 1.9, 5.0), Vector3(1, 0, 0), 1.4, 1.2, 0],
	]
	for p in list:
		var at: Vector3 = p[0]
		var n: Vector3 = p[1]
		var w: float = p[2]
		var h: float = p[3]
		var a := Vector3.UP.cross(n)
		var bas := Basis(a, Vector3.UP, n)
		metal.box(at + n * 0.02, Vector3(w + 0.08, h + 0.08, 0.04), DARK, bas)
		matte.sheet(at + n * 0.043, a, n, w, h, PAPER)
		var u0 := 0.5 * (int(p[4]) % 2) + 0.004
		var v0 := 0.5 * (int(p[4]) / 2) + 0.004
		var u := 0.492
		var ph := minf(h, w) - 0.2
		var pw := w - 0.2
		var vh := u * ph / pw if pw > ph else u
		pictures.sheet(at + n * 0.055, a, n, pw, ph, Color.WHITE, 0.0, [Vector2(u0, v0 + vh), Vector2(u0 + u, v0 + vh), Vector2(u0 + u, v0), Vector2(u0, v0)])


## Drawer fronts, doors and shelves on what were plain blocks. off: how far they stand out.
func _furniture() -> void:
	# meeting rooms: the housing and arm that hold the wall screens clear of the window frames
	for x in [-10.5, 10.5]:
		for s: float in [-1.0, 1.0]:
			metal.box(Vector3(x, UP + 1.6, s * (BZ - 0.45)), Vector3(2.36, 1.26, 0.05), DARK)
			metal.box(Vector3(x, UP + 1.6, s * (BZ - 0.35)), Vector3(0.5, 0.4, 0.2), DARK)
	# archive: filing cabinets, four side by side, both faces
	for p in [Vector3(24.5, UP, 2.5), Vector3(28.0, UP, 0.0), Vector3(28.0, UP, 5.0)]:
		metal.box(p + Vector3.UP * 1.41, Vector3(2.66, 0.04, 0.76), Color(0.12, 0.13, 0.14))
		for s: float in [-1.0, 1.0]:
			for i in 4:
				for j in 3:
					var c: Vector3 = p + Vector3(-0.975 + i * 0.65, 0.27 + j * 0.44, s * 0.356)
					metal.box(c, Vector3(0.61, 0.41, 0.025), Color(0.34, 0.37, 0.38))
					metal.box(c + Vector3(0, 0.10, s * 0.022), Vector3(0.16, 0.025, 0.025), Color(0.6, 0.61, 0.62))
					matte.sheet(c + Vector3(0, 0.02, s * 0.016), Vector3.RIGHT, Vector3(0, 0, s), 0.12, 0.05, PAPER)
	# mail room: sorting racks with parcels in the pigeonholes, both long faces
	for p in [Vector3(25.5, 0, 0.5), Vector3(29.0, 0, 3.0)]:
		for s: float in [-1.0, 1.0]:
			var n := Vector3(s, 0, 0)
			matte.sheet(p + n * 0.412 + Vector3.UP * 0.98, Vector3(0, 0, 1), n, 2.86, 1.5, Color(0.035, 0.028, 0.022))
			for j in 5:
				matte.box(p + n * 0.425 + Vector3.UP * (0.23 + j * 0.375), Vector3(0.05, 0.03, 2.96), Color(0.40, 0.30, 0.20))
			for i in 8:
				matte.box(p + n * 0.42 + Vector3(0, 0.98, -1.465 + i * 0.4186), Vector3(0.04, 1.5, 0.025), Color(0.40, 0.30, 0.20))
			for i in 7:
				for j in 4:
					if rng.randf() < 0.55:
						var hh := rng.randf_range(0.10, 0.28)
						matte.box(p + n * 0.413 + Vector3(0, 0.245 + j * 0.375 + hh * 0.5, -1.256 + i * 0.4186 + rng.randf_range(-0.05, 0.05)), Vector3(0.02, hh, rng.randf_range(0.18, 0.3)),
							[Color(0.42, 0.30, 0.18), Color(0.50, 0.38, 0.24), PAPER, Color(0.30, 0.36, 0.42)][rng.randi() % 4])
	# mail room wall unit
	var wc := Vector3(27.0, 1.6, 6.55)
	for j in 5:
		matte.box(wc + Vector3(0, -0.98 + j * 0.49, -0.01), Vector3(6.04, 0.035, 0.05), Color(0.40, 0.30, 0.20))
	for i in 13:
		matte.box(wc + Vector3(-3.0 + i * 0.5, 0, -0.01), Vector3(0.03, 1.98, 0.05), Color(0.40, 0.30, 0.20))
	for i in 12:
		for j in 4:
			if rng.randf() < 0.5:
				var hh := rng.randf_range(0.08, 0.3)
				matte.box(wc + Vector3(-2.75 + i * 0.5, -0.96 + j * 0.49 + hh * 0.5, -0.004), Vector3(rng.randf_range(0.2, 0.4), hh, 0.02), PAPER if rng.randf() < 0.6 else Color(0.45, 0.33, 0.2))
	# break room: worktop, cupboard doors, fridge door
	metal.box(Vector3(12.5, 1.012, -13.8), Vector3(9.06, 0.045, 1.26), Color(0.16, 0.165, 0.17))
	for i in 12:
		var x := 8.375 + i * 0.75
		matte.box(Vector3(x, 0.53, -13.192), Vector3(0.71, 0.82, 0.02), Color(0.60, 0.60, 0.57))
		metal.box(Vector3(x + (0.27 if i % 2 == 0 else -0.27), 0.78, -13.172), Vector3(0.022, 0.18, 0.025), ALU)
	metal.box(Vector3(12.5, 0.05, -13.195), Vector3(9.0, 0.1, 0.02), DARK)
	metal.box(Vector3(11.0, 0.812, -12.0), Vector3(2.46, 0.035, 1.26), Color(0.62, 0.61, 0.58))
	for d in [[0.42, 0.78], [1.42, 1.14]]:
		metal.box(Vector3(6.0, d[0], -13.688), Vector3(0.95, d[1], 0.03), Color(0.62, 0.64, 0.65))
	metal.box(Vector3(6.38, 1.3, -13.655), Vector3(0.03, 0.6, 0.035), ALU)


# ---------------------------------------------------------------- roof and yard

func _roof() -> void:
	var y := ROOF
	# air conditioning units: louvres on the long faces, fan rings on top
	for a in [[Vector3(8.0, y, -10.5), Vector3(3.2, 1.8, 2.0)], [Vector3(14.0, y, -10.5), Vector3(3.2, 1.8, 2.0)], [Vector3(-14.0, y, -9.0), Vector3(2.0, 1.8, 3.2)], [Vector3(26.0, y, 4.0), Vector3(3.2, 1.8, 2.0)]]:
		var at: Vector3 = a[0]
		var s: Vector3 = a[1]
		var in_x := s.x > s.z
		var along := Vector3.RIGHT if in_x else Vector3.BACK
		var n := Vector3.BACK if in_x else Vector3.RIGHT
		var bas := Basis(along, Vector3.UP, along.cross(Vector3.UP))
		for side: float in [-1.0, 1.0]:
			for k: float in [-0.78, 0.78]:
				var c := at + along * k + n * side * 1.0 + Vector3.UP * 0.84
				matte.sheet(c + n * side * 0.012, along, n * side, 1.36, 1.10, Color(0.025, 0.028, 0.03))
				for j in 9:
					metal.box(c + n * side * 0.028 + Vector3.UP * (-0.50 + j * 0.125), Vector3(1.36, 0.075, 0.02), Color(0.40, 0.43, 0.45), bas * Basis(Vector3.RIGHT, 0.6 * (1.0 if (bas.z.dot(n * side) > 0.0) else -1.0)))
				for e: float in [-0.7, 0.7]:
					metal.box(c + along * e + n * side * 0.02, Vector3(0.05, 1.16, 0.05), Color(0.30, 0.33, 0.35), bas)
		metal.box(at + Vector3.UP * 0.07, s * Vector3(1, 0, 1) + Vector3(0.1, 0.14, 0.1), Color(0.10, 0.105, 0.11))
		for k: float in [-0.78, 0.78]:
			var f := at + along * k + Vector3.UP * 1.82
			metal.cone(f, Vector3.UP, 0.62, 0.60, 0.16, Color(0.26, 0.29, 0.31), 16)
			metal.cone(f + Vector3.UP * 0.16, Vector3.DOWN, 0.55, 0.55, 0.14, Color(0.10, 0.11, 0.12), 16)
			for j in 3:
				metal.box(f + Vector3.UP * 0.13, Vector3(1.16, 0.02, 0.03), DARK, Basis(Vector3.UP, j * PI / 3.0))
	# joints in the roof felt and flashing along the parapets, over walls nobody walks on
	for v in [Vector3(-4.0, y, -10.5), Vector3(4.0, y, 10.5), Vector3(-2.0, y, 12.5), Vector3(17.5, y, 2.0)]:
		metal.box(v + Vector3.UP * 1.43, Vector3(1.08, 0.06, 1.08), Color(0.32, 0.35, 0.37))
		for s in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
			for j in 4:
				matte.sheet(v + s * 0.462 + Vector3.UP * (0.85 + j * 0.13), Vector3.UP.cross(s), s, 0.7, 0.06, Color(0.025, 0.028, 0.03))
	# the towers' roof plant and masts
	for c in map.get_children():
		if c is CSGBox3D and not (c as CSGBox3D).use_collision and (c as CSGBox3D).size.y > 18.0 and Vector2((c as CSGBox3D).position.x, (c as CSGBox3D).position.z).length() > 40.0:
			var b := c as CSGBox3D
			var top := b.position + Vector3.UP * b.size.y * 0.5
			var g := Color(0.20, 0.25, 0.31)
			matte.box(top + Vector3.UP * 0.4, Vector3(b.size.x + 0.5, 0.8, b.size.z + 0.5), g)
			matte.box(top + Vector3(b.size.x * rng.randf_range(-0.15, 0.15), 1.9, 0), Vector3(b.size.x * 0.55, 3.0, b.size.z * 0.55), g * 0.85)
			if b.size.y > 38.0:
				matte.box(top + Vector3(b.size.x * 0.2, 6.0, b.size.z * 0.1), Vector3(0.25, 9.0, 0.25), g * 0.6)
			for sx: float in [-1.0, 1.0]:   # corner piers give the slab an edge
				for sz: float in [-1.0, 1.0]:
					matte.box(b.position + Vector3(sx * b.size.x * 0.5, 0, sz * b.size.z * 0.5), Vector3(0.7, b.size.y, 0.7), g * 0.9)
	# windows on the yard side of the building, seen from the yard
	var vm: ShaderMaterial = (map.call("_view_mat") as ShaderMaterial).duplicate()
	vm.set_shader_parameter("mirror", true)
	var panes := Build.new()
	var bas := Basis.IDENTITY
	for w in [[-19.5, 19.5, UP + 2.2], [-19.5, -2.9, 2.2], [2.9, 17.45, 2.2]]:
		var L: float = w[1] - w[0]
		var c := Vector3((w[0] + w[1]) * 0.5, w[2], -BZ - 0.265)
		panes.sheet(c, Vector3.RIGHT, Vector3(0, 0, -1), L, 1.6, Color.WHITE)
		metal.box(c + Vector3(0, 0.84, -0.02), Vector3(L + 0.16, 0.08, 0.09), DARK, bas)
		matte.box(c + Vector3(0, -0.84, -0.03), Vector3(L + 0.2, 0.08, 0.12), STONE, bas)
		var bays := int(round(L / 1.5))
		for i in bays + 1:
			metal.box(c + Vector3(-L * 0.5 + L * i / bays, 0, -0.02), Vector3(0.06, 1.6, 0.07), DARK, bas)
	panes.make(self, "OutsideWindows", vm)


func _yard() -> void:
	var y := 0.056
	# worn bay lines in front of the dock and along the far wall
	for i in 6:
		_line(Vector3(-4.0 + i * 3.2, y, -26.9), Vector3(-4.0 + i * 3.2, y, -28.8), 0.1, Color(0.42, 0.42, 0.40))
	for x in [-2.5, 2.5]:
		_line(Vector3(x, y, -15.6), Vector3(x, y, -21.0), 0.12, Color(0.46, 0.34, 0.08))
	for i in 7:
		_line(Vector3(-2.3, y, -16.2 - i * 0.7), Vector3(-1.2, y, -15.5 - i * 0.7), 0.1, Color(0.46, 0.34, 0.08))
	# shut gate: a hazard band low on the shutter and its rails
	for i in 14:
		var c := Vector3(16.75 + i * 0.5, 0.35, -28.885)
		matte.sheet(c, Vector3.RIGHT, Vector3(0, 0, 1), 0.5, 0.3, Color(0.55, 0.40, 0.06) if i % 2 == 0 else Color(0.03, 0.03, 0.03))
	for x in [16.4, 23.6]:
		metal.box(Vector3(x, 1.65, -28.9), Vector3(0.22, 3.3, 0.2), DARK)
	metal.box(Vector3(20.0, 3.12, -28.86), Vector3(7.4, 0.28, 0.26), DARK)
	# coping stones on the brick wall
	matte.box(Vector3(5.5, 3.23, -29.25), Vector3(55.9, 0.09, 0.62), STONE)
	matte.box(Vector3(-22.25, 3.23, -22.0), Vector3(0.62, 0.09, 13.9), STONE)
	matte.box(Vector3(33.25, 3.23, -18.0), Vector3(0.62, 0.09, 21.9), STONE)


## A painted line, broken where tyres have worn it.
func _line(a: Vector3, b: Vector3, w: float, col: Color) -> void:
	var d := (b - a).normalized()
	var L := a.distance_to(b)
	var t := 0.0
	while t < L:
		var l := minf(rng.randf_range(0.5, 1.3), L - t)
		var side := d.cross(Vector3.UP) * w * 0.5
		var p := a + d * t
		var q := a + d * (t + l - (0.05 if rng.randf() < 0.5 else 0.0))
		matte.quad([p - side, p + side, q + side, q - side], Vector3.UP, col * rng.randf_range(0.65, 1.0))
		t += l
