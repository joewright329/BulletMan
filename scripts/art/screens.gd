extends Node
## Everything that glows on a map and isn't a weapon or an effect (graphics swarm,
## 2026-12-22). The maps and the interior kit make lamps, strips, monitors and buttons as
## plain one-colour glowing boxes. Once the map is up this finds them by material and shape
## and draws them as what they are meant to be (shaders/glow_parts.gdshader):
##   strip    hot core and dim edge in a slim metal channel, joints between lengths
##   screen   a moving abstract picture (graphs, sonar, star map...) in a bezel, no two alike
##   panel    ceiling light: tubes behind a ribbed diffuser, in a frame
##   lantern  metal frame, glass and a hot heart
##   neon     shop and stage signs: bent tubes on a dark board
##   fire     embers and flame in hearths and barrels
##   button   a domed cap in a dark ring; a few blink
## plus soft light spilled on the wall, floor or ceiling round each (glow_spill.gdshader).
## Three merged meshes for the whole map; the boxes themselves stay but aren't drawn, so
## this saves draw calls. Colours follow the original materials live, so eclipse dimming,
## power cuts and flickering tubes work as before.
## Also: soft shafts of light in the sea round Sunken Base.
## Looks only, no collision. Skipped on servers; --no-screens for before shots;
## --screens-dump prints what was found (works headless).

const PartsShader := preload("res://shaders/glow_parts.gdshader")
const SpillShader := preload("res://shaders/glow_spill.gdshader")
const FrameShader := preload("res://shaders/glow_frame.gdshader")
const ShaftShader := preload("res://shaders/light_shaft.gdshader")
const WAIT := 14   # physics frames: after the interior kit (8), before the static batch (24)

enum {STRIP, SCREEN, PANEL, LANTERN, BUTTON, PORTHOLE, LAMP, NEON, FIRE, WINDOW, SKIP}
const NAMES := ["strip", "screen", "panel", "lantern", "button", "porthole", "lamp", "neon", "fire", "window", "skip"]

## Boxes to treat differently, per map: [middle of the box in the map, radius, kind].
const FORCE := {
	"office": [[Vector3(27.0, 2.75, 6.5), 1.0, NEON]],
}

var map_id := ""
var map: Node3D
var counts := {}

var _space: PhysicsDirectSpaceState3D
var _mats: Array[StandardMaterial3D] = []    # source materials, by tint index
var _index := {}
var _seen: PackedColorArray = []
var _img: Image
var _tex: ImageTexture
var _seed := 0
var _lit: Mesh_
var _metal: Mesh_
var _spill: Mesh_


## A mesh being built.
class Mesh_:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var c := PackedFloat32Array()
	var ix := PackedInt32Array()

	func quad(p: Array, nrm: Vector3, uvs: Array, u2: Vector2, info: Array) -> void:
		var b := v.size()
		for i in 4:
			v.append(p[i])
			n.append(nrm)
			uv.append(uvs[i])
			uv2.append(u2)
			c.append_array(info)
		# Godot draws clockwise faces: whichever order faces along the normal
		if ((p[1] - p[0]) as Vector3).cross(p[2] - p[0]).dot(nrm) > 0.0:
			ix.append_array([b, b + 2, b + 1, b, b + 3, b + 2])
		else:
			ix.append_array([b, b + 1, b + 2, b, b + 2, b + 3])

	func make(parent: Node, name_: String, mat: Material) -> void:
		if v.is_empty():
			return
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_TEX_UV2] = uv2
		a[Mesh.ARRAY_CUSTOM0] = c
		a[Mesh.ARRAY_INDEX] = ix
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		var mi := MeshInstance3D.new()
		mi.name = name_
		mi.mesh = am
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)


static func dumping() -> bool:
	return OS.get_cmdline_user_args().has("--screens-dump")


## Will the glowing boxes of this map be redrawn? (The interior kit asks before it builds its own.)
static func wanted() -> bool:
	if OS.get_cmdline_user_args().has("--no-screens"):
		return false
	return DisplayServer.get_name() != "headless" or dumping()


static func attach(m: Node3D, id: String) -> void:
	if not wanted():
		return
	var n: Node = load("res://scripts/art/screens.gd").new()
	n.name = "Screens"
	n.map_id = id
	m.add_child(n)


func _ready() -> void:
	set_process(false)
	map = get_parent() as Node3D
	for i in WAIT:
		await get_tree().physics_frame
	if not is_instance_valid(map) or not is_inside_tree():
		return
	_space = map.get_world_3d().direct_space_state
	_lit = Mesh_.new()
	_metal = Mesh_.new()
	_spill = Mesh_.new()
	_gather()
	_finish()
	_shafts()
	_globe()
	if dumping():
		print("SCREENS %s %s materials=%d verts=%d/%d/%d" % [map_id, counts, _mats.size(), _lit.v.size(), _metal.v.size(), _spill.v.size()])
	_motes()
	_lit = null
	_metal = null
	_spill = null


# ---------------------------------------------------------------- finding

func _gather() -> void:
	# nodes a script keeps hold of may move or hide later (laser fences, doors): left alone
	var sb: Node = load("res://scripts/art/static_batch.gd").new()
	sb.set("map", map)
	var held: Dictionary = sb.call("_held_by_scripts")
	sb.free()
	for n in map.find_children("*", "CSGShape3D", true, false):
		var c := n as CSGShape3D
		if not (c is CSGBox3D or c is CSGCylinder3D):
			continue
		var m := c.get("material") as StandardMaterial3D
		if not _glowing(m) or not c.is_root_shape() or c.layers == 0 or not c.is_visible_in_tree() or c.material_override != null:
			continue
		var p: Node = c
		var skip := false
		while p != null and p != map:
			skip = skip or held.has(p)
			p = p.get_parent()
		if skip:
			_say("held", c.global_position, Vector3.ZERO, m)
			continue
		var done := false
		if c is CSGBox3D:
			done = _box(m, c.global_transform, (c as CSGBox3D).size, false)
		else:
			done = _disc(m, c as CSGCylinder3D)
		if done:
			c.layers = 0   # still there for collision and sounds, just not drawn (as in static_batch.gd)
			c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var kit := map.get_node_or_null("Dressing")
	if kit != null:
		for g in kit.get("glow_boxes"):
			_box(g[0], g[1], Vector3.ONE, true)


func _glowing(m: StandardMaterial3D) -> bool:
	return m != null and m.emission_enabled and m.emission_energy_multiplier > 0.25 and m.emission_texture == null \
		and m.albedo_texture == null and m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED


func _say(kind: String, at: Vector3, s: Vector3, m: StandardMaterial3D) -> void:
	counts[kind] = int(counts.get(kind, 0)) + 1
	if dumping():
		print("SCR %s %-8s %s size %s col %s x%.2f" % [map_id, kind, at.snappedf(0.1), s.snappedf(0.01), m.emission.to_html(false), m.emission_energy_multiplier])


## What a glowing box is meant to be, from its size (long, middle, thin), colour and lie.
func _kind(s: Vector3, col: Color, at: Vector3, flat_lying: bool, kit: bool) -> int:
	for f in FORCE.get(map_id, []):
		if at.distance_to(f[0]) < float(f[1]):
			return f[2]
	var a := s.x
	var b := s.y
	var t := s.z
	var whitish := col.s < 0.3
	var warm := col.r > col.b * 2.5 and col.g < col.r * 0.6
	if a <= 0.14:
		return BUTTON if t < 0.6 * a or b < 0.09 else LAMP
	if warm and not kit and map_id != "wet_market" and a >= 0.45 and a <= 2.0 and b >= 0.35 and t < 0.6 and a < b * 2.0:
		return WINDOW if at.y > 6.0 else FIRE
	if a <= 0.9 and t >= 0.1 and b / a > 0.4:
		return LAMP if a < 0.2 or whitish or kit or flat_lying and t < 0.13 else LANTERN
	if a >= b * 5.0 and b <= 0.8 and t <= 0.18 and not (flat_lying and whitish):
		return STRIP
	if t > 0.13:
		return NEON if map_id == "casino" and absf(b - a) < 0.1 else SKIP   # else molten steel, pools of light
	if flat_lying and not whitish and not kit and a > b * 3.5:
		return STRIP
	if flat_lying and (whitish or kit) and b >= 0.18 and b <= 1.2:
		return PANEL
	if b < 0.18:
		return STRIP if a > b * 2.5 else LAMP
	if a > 9.0 or b > 3.0:
		return SKIP
	if col.s > 0.5 and (map_id == "wet_market" or map_id == "casino" and at.y > 2.5):
		return NEON
	var cool := maxf(col.g, col.b) > col.r * 1.2
	if (cool or kit) and not whitish and (kit or b >= 0.35):
		return SCREEN
	return WINDOW if warm or col.r > col.b * 2.5 and at.y > 6.0 else PANEL


func _box(m: StandardMaterial3D, xf: Transform3D, size: Vector3, kit: bool) -> bool:
	# axes sorted by length: along, across, out
	var ax := [[xf.basis.x.length() * size.x, xf.basis.x.normalized()], [xf.basis.y.length() * size.y, xf.basis.y.normalized()], [xf.basis.z.length() * size.z, xf.basis.z.normalized()]]
	ax.sort_custom(func(p, q): return p[0] > q[0])
	var s := Vector3(ax[0][0], ax[1][0], ax[2][0])
	var out: Vector3 = ax[2][1]
	var at := xf.origin
	var kind := _kind(s, m.emission, at, absf(out.y) > 0.7, kit)
	_say(NAMES[kind] + ("*" if kit else ""), at, s, m)
	if kind == SKIP:
		return false
	_seed += 1
	var info := [float(LANTERN if kind == WINDOW else kind), fposmod(_seed * 0.61803 + at.x * 0.013, 1.0), float(_tint(m)), 1.0]
	var along: Vector3 = ax[0][1]
	var across: Vector3 = ax[1][1]
	if kind == LANTERN or kind == LAMP or (kind == FIRE and s.z > 0.2) or (kind == BUTTON and s.z > 0.6 * s.x):
		_lantern(at, xf.basis.orthonormalized(), Vector3(xf.basis.x.length() * size.x, xf.basis.y.length() * size.y, xf.basis.z.length() * size.z), info, kind)
		return true
	# which side is the wall behind it on?
	if kind == STRIP and s.y < s.z * 1.6:   # a square bar: any side could be
		var d1 := minf(_near(at, out, 0.6), _near(at, -out, 0.6))
		var d2 := minf(_near(at, across, 0.6), _near(at, -across, 0.6))
		if d2 < d1:
			var tmp := out
			out = across
			across = tmp
			s = Vector3(s.x, s.z, s.y)
	var dp := _near(at, out, 0.6)
	var dn := _near(at, -out, 0.6)
	var backed := minf(dp, dn) < 0.6
	if absf(out.y) > 0.7 and not backed:      # hangs free: ceiling lights shine down, desk tops up
		out = Vector3.DOWN * signf(out.y) * out.y if kind == PANEL else out * signf(out.y)
		if kind == PANEL and out.y > 0.0:
			out = -out
	elif absf(out.y) > 0.7 and kind == PANEL:
		out *= -signf(out.y)
	elif absf(out.y) > 0.7 and kind == SCREEN:
		out *= signf(out.y)
	elif dp < dn:
		out = -out
	var gap := minf(dp, dn) - s.z * 0.5      # from the box's back to the surface behind
	var picture := kind in [SCREEN, NEON, FIRE, WINDOW]
	if picture or kind == PANEL:              # the picture's right way up
		if absf(out.y) < 0.9:
			if absf(along.y) > absf(across.y):
				var tmp := along
				along = across
				across = tmp
				s = Vector3(s.y, s.x, s.z)
			across *= signf(across.y) if absf(across.y) > 0.01 else 1.0
		along = across.cross(out)
	var front := at + out * (s.z * 0.5)
	var back := at - out * (s.z * 0.5)
	match kind:
		STRIP:
			var w := s.y
			var free := gap > 0.09
			if w > 0.18:      # far too wide for a light: a metal plate with narrow lights on it
				var plate := s - Vector3(0, 0, 0.024)
				_block(at, along, across, out, plate, _metal, [0.0, 0.0, 0.0, 0.0])
				if absf(out.y) > 0.7:
					w = 0.11
				else:         # a sign band or fascia: two tubes, seen from both sides if it stands free
					for k: float in [-0.28, 0.28]:
						_block(at + across * s.y * k, along, across, out, Vector3(s.x, 0.14, s.z), _lit, info, -1.0, free)
					_card(at + out * (s.z * 0.5 - 0.022), along, across, out, s.x, s.y * 0.56, s.y * 0.35, 0.4, info[2], true, gap)
					return true
			var channel := w >= 0.058 and s.x > 0.25
			_block(at, along, across, out, Vector3(s.x, w, s.z), _lit, info, 0.0 if channel else -1.0)
			if channel:
				_rails(at, along, across, out, Vector3(s.x, w, s.z), 0.028, 0.012)
			_card(back, along, across, out, s.x, w, 0.2 if free else clampf(0.35 + w * 5.0, 0.4, 0.95), 0.1 if w < 0.05 else 0.22, info[2], free, gap)
		SCREEN, NEON, FIRE, WINDOW:
			_block(at, along, across, out, s, _lit, info, 0.0, kind == NEON and gap > 0.3)
			_rails(at, along, across, out, s, clampf(minf(s.x, s.y) * 0.09, 0.02, 0.05), 0.016, false)
			if absf(out.y) < 0.5 and not kit:
				_card(back, along, across, out, s.x, s.y, 0.45 if kind == SCREEN else 0.9, 0.1 if kind == SCREEN else 0.2, info[2], false, gap)
		PANEL:
			_block(at, along, across, out, s, _lit, info)
			_rails(at, along, across, out, s, 0.045, 0.022)
			if backed and gap < 0.25:
				_card(back - out * maxf(gap, 0.0), along, across, out, s.x, s.y, 0.8, 0.16, info[2], false, 0.0)
		BUTTON:
			_block(at, along, across, out, s, _lit, info)
	return true


## Distance to something solid from p along d (or 9 when there's nothing within reach).
func _near(p: Vector3, d: Vector3, reach: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(p, p + d * reach, 1)
	q.hit_from_inside = false
	var h := _space.intersect_ray(q)
	return 9.0 if h.is_empty() else p.distance_to(h.position)


## A round window or lamp disc.
func _disc(m: StandardMaterial3D, c: CSGCylinder3D) -> bool:
	if c.height > 0.15 or c.radius < 0.15 or c.radius > 1.2 or c.cone:
		return false
	var out := c.global_basis.y.normalized()
	if absf(out.y) > 0.5:
		return false
	var at := c.global_position
	var up := Vector3.UP
	var right := up.cross(out).normalized()
	_say("porthole", at, Vector3(c.radius, c.radius, c.height), m)
	_seed += 1
	var info := [float(PORTHOLE), fposmod(_seed * 0.618, 1.0), float(_tint(m)), 1.0]
	for side: float in [1.0, -1.0]:   # seen from both sides
		var o := out * side
		var p := at + o * (c.height * 0.5)
		for k in 10:
			var pts := []
			var uvs := []
			for a: float in [k, k + 0.5, k + 1.0]:
				var w := a * TAU / 10.0
				var d := Vector2(cos(w), sin(w))
				pts.append(p + (right * d.x + up * d.y) * c.radius)
				uvs.append(Vector2(d.x, d.y) * 0.5 + Vector2(0.5, 0.5))
			pts.append(p)
			uvs.append(Vector2(0.5, 0.5))
			_lit.quad(pts, o, uvs, Vector2.ONE * c.radius * 2.0, info)
	return true


# ---------------------------------------------------------------- building

## A box with its lit face towards `out`. s = along, across, out sizes.
func _block(at: Vector3, along: Vector3, across: Vector3, out: Vector3, s: Vector3, into: Mesh_, info: Array, side_flag := 0.0, both := false) -> void:
	var h := s * 0.5
	var side := info.duplicate()
	side[3] = side_flag
	_face(into, at + out * h.z, along, across, out, s.x, s.y, info)
	_face(into, at - out * h.z, along, across, -out, s.x, s.y, info if both else side)
	for k: float in [1.0, -1.0]:
		_face(into, at + across * h.y * k, along, out, across * k, s.x, s.z, side)
		_face(into, at + along * h.x * k, across, out, along * k, s.y, s.z, side)


func _face(into: Mesh_, c: Vector3, r: Vector3, u: Vector3, n: Vector3, w: float, h: float, info: Array) -> void:
	var a := r * (w * 0.5)
	var b := u * (h * 0.5)
	into.quad([c - a - b, c + a - b, c + a + b, c - a + b], n, [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)], Vector2(w, h), info)


func _lantern(at: Vector3, b: Basis, s: Vector3, info: Array, kind: int) -> void:
	var h := s * 0.5
	var end := info.duplicate()
	if kind == LANTERN:
		end[3] = 0.0
	for k: float in [1.0, -1.0]:
		_face(_lit, at + b.x * h.x * k, b.z, b.y, b.x * k, s.z, s.y, info)
		_face(_lit, at + b.z * h.z * k, b.x, b.y, b.z * k, s.x, s.y, info)
		_face(_lit, at + b.y * h.y * k, b.x, b.z, b.y * k, s.x, s.z, end)
	if kind == LANTERN:   # a cap and a foot a little wider than the glass
		for k: float in [1.0, -1.0]:
			_block(at + b.y * (h.y + 0.012) * k, b.x, b.z, b.y * k, Vector3(s.x + 0.05, s.z + 0.05, 0.03), _metal, [0.0, 0.0, 0.0, 0.0])
		for d: Vector3 in [b.x, -b.x, b.z, -b.z]:   # warm light on the wall it hangs on
			var g := _near(at, d, 0.5)
			if g < 0.5:
				_card(at + d * g, b.y, b.y.cross(d).normalized(), -d, s.y, s.x, 1.0, 0.22, info[2], false, 0.0)
				break


## A metal frame round a lit face: w wide, standing `proud` in front of it.
func _rails(at: Vector3, along: Vector3, across: Vector3, out: Vector3, s: Vector3, w: float, proud: float, sink := true) -> void:
	var c := at + out * (proud * 0.5)
	var gone := -out * (s.z + proud + 0.01) if sink else Vector3.ZERO
	var i := [gone.x, gone.y, gone.z, 0.0]
	for k: float in [1.0, -1.0]:
		_block(c + across * k * (s.y + w) * 0.5, along, across, out, Vector3(s.x + w * 2.0, w, s.z + proud), _metal, i)
		_block(c + along * k * (s.x + w) * 0.5, along, across, out, Vector3(w, s.y, s.z + proud), _metal, i)


## Spilled light round a lit part lying at `back`. free: it stands off the wall on a rib or
## frame, so the light only hugs it; otherwise the card stops where the surface does.
func _card(back: Vector3, along: Vector3, across: Vector3, out: Vector3, l: float, w: float, reach: float, k: float, tint: float, free: bool, gap: float) -> void:
	var base := back + out * 0.012
	var ext := [reach, reach, reach, reach]   # +along, -along, +across, -across
	if not free:
		if gap > 8.0:
			return
		base = back + out * (0.012 - clampf(gap, -0.1, 0.1))
		var n := clampi(int(l / 2.0) + 1, 2, 9)
		for d in 4:
			var dir := along if d < 2 else across
			if d % 2 == 1:
				dir = -dir
			var half := (l if d < 2 else w) * 0.5
			var starts := []
			if d < 2:
				starts.append(base + dir * half)
			else:
				for i in n:
					starts.append(base + dir * half + along * l * (float(i) / (n - 1) - 0.5) * 0.96)
			for st: Vector3 in starts:
				var o := st + out * 0.05
				var e: float = minf(ext[d], _near(o, dir, ext[d]))
				while e > 0.02 and _near(o + dir * (e - 0.01), -out, 0.16) > 1.0:   # over an edge: pull back
					e -= reach * 0.2
				ext[d] = clampf(e, 0.0, ext[d])
	var h := Vector2(l, w) * 0.5
	var x0: float = -h.x - ext[1]
	var x1: float = h.x + ext[0]
	var y0: float = -h.y - ext[3]
	var y1: float = h.y + ext[2]
	var c := [Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)]
	_spill.quad(c.map(func(q: Vector2) -> Vector3: return base + along * q.x + across * q.y), out, c, h, [reach, k, tint, 0.0])


# ---------------------------------------------------------------- colours

func _tint(m: StandardMaterial3D) -> int:
	if not _index.has(m):
		_index[m] = _mats.size()
		_mats.append(m)
	return _index[m]


func _value(m: StandardMaterial3D) -> Color:
	var c := m.emission.srgb_to_linear() * m.emission_energy_multiplier
	c.a = 1.0
	return c


func _finish() -> void:
	if _mats.is_empty():
		return
	_img = Image.create_empty(_mats.size(), 1, false, Image.FORMAT_RGBAF)
	for i in _mats.size():
		_seen.append(_value(_mats[i]))
		_img.set_pixel(i, 0, _seen[i])
	_tex = ImageTexture.create_from_image(_img)
	var pm := ShaderMaterial.new()
	pm.shader = PartsShader
	pm.set_shader_parameter("tints", _tex)
	_lit.make(self, "GlowParts", pm)
	var sm := ShaderMaterial.new()
	sm.shader = SpillShader
	sm.set_shader_parameter("tints", _tex)
	_spill.make(self, "GlowSpill", sm)
	var metal := ShaderMaterial.new()
	metal.shader = FrameShader
	_metal.make(self, "GlowFrames", metal)
	set_process(true)


## The maps dim, pulse and flicker their glow materials: follow them.
func _process(_delta: float) -> void:
	var changed := false
	for i in _mats.size():
		var c := _value(_mats[i])
		if c != _seen[i]:
			_seen[i] = c
			_img.set_pixel(i, 0, c)
			changed = true
	if changed:
		_tex.update(_img)


# ---------------------------------------------------------------- light in the sea

## Sunken Base's shafts of light were hard-edged see-through sheets, some of them standing
## inside the labs. Soft now, and moved out past the hull.
func _shafts() -> void:
	if map_id != "underwater":
		return
	var mat := ShaderMaterial.new()
	mat.shader = ShaftShader
	var n := 0
	for c in map.get_children():
		var q := c as MeshInstance3D
		if q == null or not q.mesh is QuadMesh or (q.mesh as QuadMesh).size.y < 50.0:
			continue
		q.material_override = mat
		var far := maxf(absf(q.position.x), absf(q.position.z))
		if far < 46.0:
			var k := 46.0 / maxf(far, 1.0)
			q.position = Vector3(q.position.x * k, q.position.y, q.position.z * k)
		q.extra_cull_margin = 8.0   # turned to the camera in the shader
		n += 1
	counts["shaft"] = n


## Drifting specks (bubbles, dust) that pass right in front of the eye filled out into
## white balls the size of a head. They fade as they come close.
func _motes() -> void:
	await get_tree().create_timer(1.5).timeout   # map_life.gd makes them once the map is up
	if not is_inside_tree():
		return
	var n := 0
	for p in map.find_children("*", "CPUParticles3D", true, false):
		var q := (p as CPUParticles3D).mesh as QuadMesh
		if q == null or q.size.x > 0.06:
			continue
		var m := q.material as StandardMaterial3D
		if m != null and m.billboard_mode == BaseMaterial3D.BILLBOARD_PARTICLES:
			m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
			m.distance_fade_min_distance = 0.6
			m.distance_fade_max_distance = 3.0
			n += 1
	# breakable panes are made mirror smooth after light_fix.gd has softened the map's own
	# glass, and turned the nearest lamp into a huge white disc
	var seen := {}
	for c in map.find_children("*", "CSGBox3D", true, false):
		var g := (c as CSGBox3D).material as BaseMaterial3D
		if g != null and not seen.has(g) and g.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and g.roughness < 0.2:
			seen[g] = true
			g.roughness = 0.2
			var k := 1.0 - g.metallic   # part metal is darker: keep it as clear as it was
			g.albedo_color = Color(g.albedo_color.r * k, g.albedo_color.g * k, g.albedo_color.b * k, g.albedo_color.a)
			g.metallic = 0.0
			g.metallic_specular = minf(g.metallic_specular, 0.5)
	if dumping():
		print("SCREENS %s motes=%d" % [map_id, n])


## Orbital Station's hologram was a flat blue ball.
func _globe() -> void:
	var h := map.get_node_or_null("Atrium/Holo") as MeshInstance3D
	if map_id != "space" or h == null or not h.mesh is SphereMesh:
		return
	(h.mesh as SphereMesh).radial_segments = 40
	(h.mesh as SphereMesh).rings = 20
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/holo_globe.gdshader")
	h.material_override = m
	h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
