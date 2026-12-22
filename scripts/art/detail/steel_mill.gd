extends Node3D
## Small visual fixes that belong to this map only (Foundry). Graphics swarm, 2026-12-22.
## Hall: corrugated cladding and big daylight windows over the brick, real railings, lined and
## glowing casting channels, painted lanes, drains and floor plates, shafts under the roof light.
## Yard: the hall's outside wall, wagons with ribs and running gear, a ballasted track, and the
## rest of the steelworks as a layered skyline beyond the fence.
## Looks only: adds no collision, so it is skipped on servers. --no-detail turns it off for
## "before" shots. --phase=molten holds the channels in one phase for pictures.

const RM := preload("res://scripts/art/real_mat.gd")
const HX := 25.0
const HZ := 15.0
const HH := 12.0
const CW := 5.0
const CLAD_Y := 7.2      # brick below, sheet above
const IN := 0.31         # half the wall's thickness, and a hair

var map: Node3D
var _st := {}            # material -> SurfaceTool
var _box := BoxMesh.new()
var _cyl := CylinderMesh.new()
var _spill: Array[ShaderMaterial] = []


static func attach(m: Node3D) -> void:
	if DisplayServer.get_name() == "headless" or OS.get_cmdline_user_args().has("--no-detail"):
		return
	var n: Node = load("res://scripts/art/detail/steel_mill.gd").new()
	n.name = "MapDetail"
	m.add_child(n)


func _ready() -> void:
	map = get_parent() as Node3D
	set_process(false)
	_cyl.radial_segments = 10
	_cyl.rings = 1
	_cyl.top_radius = 1.0
	_cyl.bottom_radius = 1.0
	_cyl.height = 1.0
	_walls()
	_rails()
	_channels()
	_floor()
	_yard()
	_fence()
	_skyline()
	_finish()
	_shafts()
	if not map.is_node_ready():
		await map.ready
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--phase="):   # dev helper: hold one phase
			map.set("phases", [[a.substr(8), 1.0e9]])
	set_process(true)
	for c in map.find_children("*", "CSGBox3D", false, false):   # fence redrawn above
		if (c as CSGBox3D).material == map.get("fence_m"):
			(c as CSGBox3D).visible = false
	for i in 6:   # LightPass has put the photo sky in by now: cooler, so it isn't one brown wall
		await get_tree().process_frame
	for we in map.find_children("*", "WorldEnvironment", true, false):
		var env: Environment = (we as WorldEnvironment).environment
		if env and env.sky and env.sky.sky_material is ShaderMaterial:
			(env.sky.sky_material as ShaderMaterial).set_shader_parameter("tint", Color(0.86, 0.97, 1.12))


func _process(_delta: float) -> void:
	var h := inverse_lerp(-0.75, -0.15, float(map.get("level")))
	for m in _spill:
		m.set_shader_parameter("heat", h)


# ---------------------------------------------------------------- drawing kit

func _tool(mat: Material) -> SurfaceTool:
	if not _st.has(mat):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_st[mat] = st
	return _st[mat]


func _blk(mat: Material, c: Vector3, s: Vector3) -> void:
	_tool(mat).append_from(_box, 0, Transform3D(Basis.from_scale(s), c))


func _rod(mat: Material, a: Vector3, b: Vector3, r: float) -> void:
	var y := (b - a).normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	_tool(mat).append_from(_cyl, 0, Transform3D(Basis(x * r, y * a.distance_to(b), x.cross(y) * r), (a + b) / 2.0))


## A flat rectangle: corner, its two sides (u runs along, v across), facing n. UVs run uv0..uv1.
func _quad(mat: Material, o: Vector3, u: Vector3, v: Vector3, n: Vector3, uv1 := Vector2.ONE, col := Color.WHITE) -> void:
	var st := _tool(mat)
	var p := [o, o + u, o + u + v, o + v]
	var t := [Vector2.ZERO, Vector2(uv1.x, 0), uv1, Vector2(0, uv1.y)]
	var order := [0, 1, 2, 0, 2, 3]
	if u.cross(v).dot(n) > 0.0:   # Godot draws clockwise faces
		order = [0, 2, 1, 0, 3, 2]
	for i in order:
		st.set_normal(n)
		st.set_uv(t[i])
		st.set_color(col)
		st.add_vertex(p[i])


## A painted line on a quad five times as wide (see floor_paint.gdshader).
func _line(mat: Material, a: Vector3, along: Vector3, across: Vector3, half: float, col: Color) -> void:
	var st := _tool(mat)
	var m := half * 5.0
	for k in [[0.0, -1.0], [1.0, -1.0], [1.0, 1.0], [0.0, -1.0], [1.0, 1.0], [0.0, 1.0]] if across.cross(along).y > 0.0 \
			else [[0.0, -1.0], [1.0, 1.0], [1.0, -1.0], [0.0, -1.0], [0.0, 1.0], [1.0, 1.0]]:
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(float(k[0]) * along.length(), float(k[1]) * m))
		st.set_uv2(Vector2(half, 0))
		st.set_color(col)
		st.add_vertex(a + along * float(k[0]) + across * float(k[1]) * m)


func _finish() -> void:
	for mat in _st:
		var mi := MeshInstance3D.new()
		mi.name = "Detail"
		mi.mesh = (_st[mat] as SurfaceTool).commit()
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	_st.clear()


func _shader(path: String, params := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(path)
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m


# ---------------------------------------------------------------- hall

func _walls() -> void:
	var clad := RM.surface("steel_mill", "corrug", 2.4, {"grime": 0.35, "macro": 0.3, "tint": Color(0.80, 0.85, 0.88)})
	var girt := RM.surface("steel_mill", "plate", 2.0, {"grime": 0.4, "tint": Color(0.5, 0.53, 0.58)})
	var glass := _shader("res://shaders/mill_window.gdshader")
	var glass_out := _shader("res://shaders/mill_window.gdshader", {"energy": 0.22, "day": Vector3(0.6, 0.75, 0.9)})
	var h := HH - CLAD_Y
	var y := CLAD_Y + h / 2.0
	# sheet over the brick, all four walls, 3 cm proud, on a steel girt
	for s: float in [-1.0, 1.0]:
		_blk(clad, Vector3(0, y, s * (HZ - IN - 0.015)), Vector3(HX * 2 - 0.62, h, 0.03))
		_blk(girt, Vector3(0, CLAD_Y, s * (HZ - IN - 0.05)), Vector3(HX * 2 - 0.62, 0.22, 0.1))
		_blk(clad, Vector3(s * (HX - IN - 0.015), y, 0), Vector3(0.03, h, HZ * 2 - 0.62))
		_blk(girt, Vector3(s * (HX - IN - 0.05), CLAD_Y, 0), Vector3(0.1, 0.22, HZ * 2 - 0.62))
	# ribbon windows on the long walls, tall ones at the ends of the hall
	for s: float in [-1.0, 1.0]:
		for x: float in [-20.0, -10.0, 0.0, 10.0, 20.0]:
			_window(glass, girt, Vector3(x, 10.35, s * (HZ - IN - 0.04)), Vector3.RIGHT, Vector3(0, 0, -s), 8.4, 2.1)
		for z: float in [-9.4, 0.0, 9.4]:
			_window(glass, girt, Vector3(s * (HX - IN - 0.04), 9.95, z), Vector3.BACK, Vector3(-s, 0, 0), 7.6, 2.9)
	# outside, on the yard: the same sheet, windows with the sky in them, a gutter and down-pipes
	var zo := HZ + IN
	_blk(clad, Vector3(0, y - 0.2, zo + 0.02), Vector3(HX * 2 + 0.6, h + 0.4, 0.04))
	_blk(girt, Vector3(0, CLAD_Y - 0.4, zo + 0.06), Vector3(HX * 2 + 0.6, 0.24, 0.12))
	for x: float in [-20.0, -10.0, 0.0, 10.0, 20.0]:
		_window(glass_out, girt, Vector3(x, 9.3, zo + 0.06), Vector3.RIGHT, Vector3.BACK, 7.4, 2.4)
	_blk(girt, Vector3(0, HH + 0.1, zo + 0.42), Vector3(HX * 2 + 1.4, 0.3, 0.34))
	for x: float in [-24.6, -15.0, -5.2, 5.2, 15.0, 24.6]:
		_rod(girt, Vector3(x, 4.7 if absf(x) == 15.0 else 0.0, zo + 0.2), Vector3(x, HH, zo + 0.2), 0.09)
	# stubby vents and flues along the roof, to break its straight line against the sky
	for v in [[-21.0, 7.0, 0.5, 2.6], [-12.0, 9.0, 0.8, 1.5], [-3.0, 7.5, 0.45, 3.6], [6.5, 9.0, 0.8, 1.5], [14.0, 7.0, 0.55, 2.8], [21.5, 9.0, 0.8, 1.5]]:
		var b := Vector3(v[0], HH + 0.4, v[1])
		_rod(girt, b, b + Vector3.UP * float(v[3]), v[2])
		_rod(clad, b + Vector3.UP * (float(v[3]) + 0.12), b + Vector3.UP * (float(v[3]) + 0.4), float(v[2]) * 1.45)


func _window(glass: Material, frame: Material, c: Vector3, u: Vector3, n: Vector3, w: float, h: float) -> void:
	_quad(glass, c - u * (w / 2.0) + Vector3.UP * (h / 2.0), u * w, Vector3.DOWN * h, n, Vector2(w, h))
	var a := u.abs()
	var d := n.abs() * 0.14
	for s: float in [-1.0, 1.0]:
		_blk(frame, c + Vector3.UP * s * (h / 2.0 + 0.06) + n * 0.03, a * (w + 0.36) + d + Vector3.UP * 0.18)
		_blk(frame, c + u * s * (w / 2.0 + 0.06) + n * 0.03, a * 0.18 + d + Vector3.UP * h)


## The catwalk guards are solid 1 m panels: give them posts, a yellow hand rail and a toe board.
func _rails() -> void:
	var yellow := RM.surface("trim", "tr_galv", 1.0, {"grime": 0.5, "tint": Color(0.92, 0.56, 0.10), "metal": 0.0})
	var post := RM.surface("steel_mill", "plate", 1.6, {"grime": 0.4, "tint": Color(0.55, 0.58, 0.63)})
	var runs := [   # x0, x1, z
		[-22.3, -1.2, -HZ + 2.6], [1.2, 22.3, -HZ + 2.6], [-18.0, -5.0, HZ - 2.6], [5.0, 18.0, HZ - 2.6]]
	for r in runs:
		var a: float = r[0]
		var b: float = r[1]
		var z: float = r[2]
		_rod(yellow, Vector3(a, CW + 1.04, z), Vector3(b, CW + 1.04, z), 0.045)
		_blk(post, Vector3((a + b) / 2.0, CW + 0.08, z), Vector3(b - a, 0.16, 0.14))
		_blk(post, Vector3((a + b) / 2.0, CW + 0.62, z), Vector3(b - a, 0.06, 0.13))
		var n := maxi(1, roundi((b - a) / 1.5))
		for i in n + 1:
			_blk(post, Vector3(lerpf(a, b, float(i) / n), CW + 0.5, z), Vector3(0.08, 1.0, 0.17))
	# the two shields on the south run: framed plates with a painted foot
	var haz := RM.surface("steel_mill", "hazard", 0.9, {"grime": 0.4})
	for s in [[-11.0, HZ - 0.85], [11.0, HZ - 2.15]]:
		var c := Vector3(s[0], CW + 1.1, s[1])
		for e: float in [-1.0, 1.0]:
			_blk(post, c + Vector3(0, 0, e * 0.6), Vector3(0.36, 2.24, 0.1))
			_blk(post, c + Vector3(0, e * 1.08, 0), Vector3(0.36, 0.1, 1.24))
		_blk(post, c + Vector3(0, 0.1, 0), Vector3(0.35, 0.08, 1.2))
		_blk(haz, c + Vector3(0, -0.8, 0), Vector3(0.33, 0.44, 1.12))
	# the pulpit's front
	_rod(yellow, Vector3(-2.5, CW + 1.13, 7.9), Vector3(2.5, CW + 1.13, 7.9), 0.05)
	for x: float in [-2.46, -1.25, 0.0, 1.25, 2.46]:
		_blk(post, Vector3(x, CW + 0.55, 7.9), Vector3(0.09, 1.1, 0.27))


## Casting channels: fire-brick lining, a steel lip, and the glow the metal throws.
func _channels() -> void:
	var lining := RM.surface("steel_mill", "brick_soot", 1.6, {"grime": 0.5, "tint": Color(0.62, 0.5, 0.44)})
	var lip := RM.surface("steel_mill", "plate", 1.6, {"grime": 0.3, "tint": Color(0.62, 0.64, 0.68)})
	var floor_glow := _shader("res://shaders/heat_spill.gdshader", {"strength": 0.34, "idle": 0.035})
	var wall_glow := _shader("res://shaders/heat_spill.gdshader", {"strength": 1.3, "idle": 0.30})
	_spill.append(floor_glow)
	_spill.append(wall_glow)
	for cx: float in [-8.0, 8.0]:
		for e: float in [-1.0, 1.0]:
			var x := cx + e * 1.75
			_blk(lining, Vector3(x - e * 0.01, -0.42, 0), Vector3(0.02, 0.8, HZ * 2 - 0.6))
			_blk(lip, Vector3(x, 0.0, 0), Vector3(0.12, 0.06, HZ * 2 - 0.6))
			_quad(wall_glow, Vector3(x - e * 0.03, -0.8, -HZ + 0.3), Vector3(0, 0, HZ * 2 - 0.6), Vector3(0, 0.8, 0), Vector3(-e, 0, 0))
			_quad(floor_glow, Vector3(x + e * 0.06, 0.035, -HZ + 0.3), Vector3(0, 0, HZ * 2 - 0.6), Vector3(e * 2.6, 0, 0), Vector3.UP)
		for e: float in [-1.0, 1.0]:   # the ends, under the walls
			_blk(lining, Vector3(cx, -0.42, e * (HZ - 0.33)), Vector3(3.5, 0.84, 0.06))


## Painted walkways, drains and steel plates: a working floor, not bare slabs.
func _floor() -> void:
	var paint := _shader("res://shaders/floor_paint.gdshader")
	var deck := RM.surface("steel_mill", "deck", 2.0, {"grime": 0.3, "tint": Color(0.95, 0.97, 1.0)})
	var drain := RM.surface("steel_mill", "deck", 1.0, {"grime": 0.3, "tint": Color(0.4, 0.42, 0.45)})
	var frame := RM.surface("steel_mill", "plate", 1.6, {"grime": 0.3, "tint": Color(0.8, 0.82, 0.86)})
	var yel := Color(0.62, 0.40, 0.08, 0.8).srgb_to_linear()
	var white := Color(0.62, 0.62, 0.60, 0.6).srgb_to_linear()
	var y := 0.015
	var line := func(x0: float, z0: float, x1: float, z1: float, c: Color) -> void:
		var along := Vector3(x1 - x0, 0, 0) if x1 - x0 > z1 - z0 else Vector3(0, 0, z1 - z0)
		var wide := minf(x1 - x0, z1 - z0)
		var across := Vector3(0, 0, 1) if along.x > 0.0 else Vector3(1, 0, 0)
		var mid := Vector3((x0 + x1) / 2.0, y, (z0 + z1) / 2.0)
		_line(paint, mid - along / 2.0, along, across, wide / 2.0, c)
	# walkway to the bridges, both sides of the north bays
	for z: float in [-7.75, -4.35]:
		for s in [[-15.8, -10.3], [-5.7, 5.7], [10.3, 23.0]]:
			line.call(s[0], z, s[1], z + 0.12, white)
	# lanes down the hall
	for x: float in [-13.4, -10.85, -5.2, 5.08, 10.73, 13.9]:
		line.call(x, -14.0, x + 0.12, -7.75, yel)
		line.call(x, -4.23, x + 0.12, 9.6, yel)
	# keep-clear boxes round the machines
	for m in [[-12.0, 0.0, 1.6, 3.0], [12.0, 1.0, 1.6, 3.0], [22.0, 3.0, 2.0, 2.0], [0.0, -8.0, 3.0, 1.2], [21.0, -9.0, 2.4, 1.4]]:
		var hx: float = m[2] / 2.0 + 0.45
		var hz: float = m[3] / 2.0 + 0.45
		for s: float in [-1.0, 1.0]:
			line.call(m[0] - hx, m[1] + s * hz - 0.05, m[0] + hx, m[1] + s * hz + 0.05, yel)
			line.call(m[0] + s * hx - 0.05, m[1] - hz, m[0] + s * hx + 0.05, m[1] + hz, yel)
	# trench drains across the lanes
	for s in [[-24.0, -10.5], [-5.6, 5.6], [10.5, 24.0]]:
		var w: float = s[1] - s[0]
		var cx: float = (s[0] + s[1]) / 2.0
		_blk(drain, Vector3(cx, 0.003, 9.8), Vector3(w, 0.014, 0.34))
		for e: float in [-1.0, 1.0]:
			_blk(frame, Vector3(cx, 0.005, 9.8 + e * 0.2), Vector3(w, 0.022, 0.06))
	# plates bolted over pits
	for p in [[-17.5, 1.0, 2.0, 3.0], [16.6, -8.6, 3.0, 2.0], [-2.0, -11.6, 3.0, 2.0], [1.9, 7.2, 2.0, 2.4], [-21.6, 5.2, 2.0, 2.0]]:
		_blk(deck, Vector3(p[0], 0.004, p[1]), Vector3(p[2], 0.02, p[3]))


## Daylight falling through the roof light, along the sun's own direction.
func _shafts() -> void:
	var m := _shader("res://shaders/light_shaft.gdshader", {"color": Vector3(0.62, 0.78, 1.0), "strength": 0.055})
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	q.subdivide_depth = 6
	q.material = m
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = q
	var dir := Basis.from_euler(Vector3(deg_to_rad(-56.0), deg_to_rad(-30.0), 0)) * Vector3.FORWARD
	var xs := [-20.0, -12.0, -4.0, 4.0, 12.0]
	mm.instance_count = xs.size()
	for i in xs.size():
		var top := Vector3(xs[i], HH, 0.0)
		var up := -dir * (HH / -dir.y)
		var side := up.normalized().cross(Vector3.FORWARD).normalized()
		mm.set_instance_transform(i, Transform3D(Basis(side * 2.6, up, side.cross(up.normalized())), top - up * 0.5))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-HX, 0, -HZ), Vector3(HX * 2, HH, HZ * 2))
	add_child(mi)


# ---------------------------------------------------------------- yard

func _yard() -> void:
	var frame := RM.surface("steel_mill", "plate", 1.6, {"grime": 0.5, "tint": Color(0.42, 0.42, 0.44)})
	var oxide := RM.surface("steel_mill", "plate", 1.6, {"grime": 0.4, "tint": Color(0.80, 0.48, 0.35)})
	var ballast := RM.surface("desert", "gravel", 2.4, {"grime": 0.5, "tint": Color(0.52, 0.53, 0.56)})
	# ballast under the track, in a low bed
	_blk(ballast, Vector3(0, 0.01, 25.0), Vector3(HX * 2 + 5.0, 0.03, 3.6))
	for wx: float in [-9.0, 12.0]:
		# ribs down both sides, a rolled rim and sole bar, buffers and running gear
		for s: float in [-1.0, 1.0]:
			var z := 25.0 + s * 1.4
			for i in 8:
				_blk(oxide, Vector3(wx - 3.42 + i * 0.977, 1.5, z + s * 0.035), Vector3(0.12, 2.2, 0.09))
			_blk(oxide, Vector3(wx, 2.56, z + s * 0.05), Vector3(7.16, 0.14, 0.14))
			_blk(frame, Vector3(wx, 0.52, z + s * 0.03), Vector3(7.1, 0.26, 0.1))
			for bx: float in [-2.1, 2.1]:
				_blk(frame, Vector3(wx + bx, 0.34, z - s * 0.22), Vector3(1.9, 0.2, 0.12))
				for k: float in [-0.62, 0.62]:
					_rod(frame, Vector3(wx + bx + k, 0.33, z - s * 0.2), Vector3(wx + bx + k, 0.33, z - s * 0.3), 0.33)
					_rod(oxide, Vector3(wx + bx + k, 0.33, z - s * 0.12), Vector3(wx + bx + k, 0.33, z - s * 0.2), 0.12)
		for e: float in [-1.0, 1.0]:
			for i in 3:
				_blk(oxide, Vector3(wx + e * 3.53, 1.5, 24.1 + i * 0.9), Vector3(0.08, 2.2, 0.12))
			for bz: float in [24.3, 25.7]:
				_rod(frame, Vector3(wx + e * 3.5, 0.62, bz), Vector3(wx + e * 3.75, 0.62, bz), 0.14)


## The yard's wire fence, redrawn with posts and a rail (the map's own box of mesh sparkled).
func _fence() -> void:
	var wire := _shader("res://shaders/wire_fence.gdshader")
	var post := RM.surface("trim", "tr_galv", 1.0, {"grime": 0.5, "tint": Color(0.55, 0.57, 0.6)})
	var ex := HX + 2.5
	var z1 := 33.5
	for s in [[Vector3(-ex, 1.2, HZ), Vector3(-ex, 1.2, z1)], [Vector3(ex, 1.2, HZ), Vector3(ex, 1.2, z1)], [Vector3(-ex, 1.2, z1), Vector3(ex, 1.2, z1)]]:
		var a: Vector3 = s[0]
		var b: Vector3 = s[1]
		var l := a.distance_to(b)
		_quad(wire, a, b - a, Vector3(0, 1.6, 0), (b - a).cross(Vector3.UP).normalized(), Vector2(l, 1.6))
		_rod(post, a + Vector3.UP * 1.6, b + Vector3.UP * 1.6, 0.03)
		_rod(post, a + Vector3.UP * 0.08, b + Vector3.UP * 0.08, 0.02)
		var n := roundi(l / 2.7)
		for i in n + 1:
			var p := a.lerp(b, float(i) / n)
			_rod(post, p, p + Vector3.UP * 1.72, 0.04)


## The rest of the works, in three layers that fade into the haze: sheds with saw-tooth
## roofs, blast furnaces, stoves, stacks, gas holders and pipe bridges. One mesh, no shadows.
func _skyline() -> void:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	# Shade and haze are painted in, so the works always read darker than the sky: the
	# map's own fog lit far stacks brighter than the clouds behind them.
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.disable_fog = true
	var haze := Color("565c64")
	var lit := StandardMaterial3D.new()
	lit.albedo_color = Color(0.1, 0.05, 0.02)
	lit.emission_enabled = true
	lit.emission = Color(1.0, 0.5, 0.16)
	lit.emission_energy_multiplier = 1.6
	var rng := RandomNumberGenerator.new()
	rng.seed = 211
	var parts := []   # [mesh transform, colour, is cylinder]
	var b := func(c: Vector3, s: Vector3, col: Color) -> void:
		parts.append([Transform3D(Basis.from_scale(s), c), col, false])
	var r := func(p: Vector3, rad: float, h: float, col: Color) -> void:
		parts.append([Transform3D(Basis.from_scale(Vector3(rad, h, rad)), p + Vector3.UP * h / 2.0), col, true])
	var shades := [Color("2b2e33"), Color("332e2b"), Color("26292e"), Color("35302c")]
	# sheds: near row 50-60 m out on three sides, then a taller, sparser row
	var spots := []
	for x in range(-84, 85, 24):
		spots.append([Vector3(x + rng.randf_range(-3, 3), 0, rng.randf_range(62, 72)), 0.0])
	for z in range(-30, 60, 24):
		for s: float in [-1.0, 1.0]:
			spots.append([Vector3(s * rng.randf_range(50, 60), 0, z), PI / 2.0])
	for sp in spots:
		var p: Vector3 = sp[0]
		var side: bool = sp[1] > 0.0
		var w := rng.randf_range(16, 21)
		var h := rng.randf_range(6, 10)
		var d := rng.randf_range(12, 16)
		var col: Color = shades[rng.randi() % 4]
		b.call(p + Vector3.UP * h / 2.0, Vector3(d, h, w) if side else Vector3(w, h, d), col)
		var n := 4
		for i in n:   # saw-tooth roof: tilted slabs
			var t := (float(i) + 0.5) / n - 0.5
			var off := Vector3(0, h + 0.7, t * w) if side else Vector3(t * w, h + 0.7, 0)
			var bs := Basis(Vector3.RIGHT if side else Vector3.BACK, 0.5) * Basis.from_scale(Vector3(d, 0.3, w / n * 1.05) if side else Vector3(w / n * 1.05, 0.3, d))
			parts.append([Transform3D(bs, p + off), col.darkened(0.15), false])
		var q := p + (Vector3(-signf(p.x) * (d / 2.0 + 0.05), h * 0.62, 0) if side else Vector3(0, h * 0.62, -d / 2.0 - 0.05))
		for i in 5:   # a few lit windows
			if rng.randf() < 0.4:
				var o := (float(i) - 2.0) * w * 0.17
				_blk(lit, q + (Vector3(0, 0, o) if side else Vector3(o, 0, 0)), Vector3(0.1, 0.8, 1.8) if side else Vector3(1.8, 0.8, 0.1))
	# stacks, banded near the top
	for s in [[-44, 88, 1.6, 44], [-36, 92, 1.3, 36], [28, 96, 1.8, 52], [62, 84, 1.4, 38], [-78, 70, 1.6, 42], [84, 40, 1.8, 48], [-86, 20, 1.7, 46], [92, 0, 1.4, 36], [-74, -24, 1.5, 40], [10, 118, 1.7, 48]]:
		var p := Vector3(s[0], 0, s[1])
		r.call(p, float(s[2]) * 1.25, float(s[3]) * 0.5, shades[1])
		r.call(p, s[2], s[3], shades[0])
		r.call(p + Vector3.UP * (float(s[3]) - 4.0), float(s[2]) * 1.12, 1.2, Color("4a3a32"))
	# two blast furnaces with their stoves, down-comers and skip bridges
	for f in [[-18.0, 104.0, 1.0], [52.0, 112.0, -1.0], [-92.0, 46.0, 1.0]]:
		var p := Vector3(f[0], 0, f[1])
		var dk := Color("23272c")
		r.call(p, 6.0, 9.0, dk)
		r.call(p + Vector3.UP * 9.0, 4.6, 10.0, dk.lightened(0.05))
		r.call(p + Vector3.UP * 19.0, 3.2, 8.0, dk)
		r.call(p + Vector3.UP * 27.0, 1.2, 7.0, dk)
		for lv: float in [9.0, 15.0, 21.0, 27.0]:
			b.call(p + Vector3.UP * lv, Vector3(13, 0.5, 13), dk.darkened(0.2))
		for e: float in [-1.0, 1.0]:
			for g: float in [-1.0, 1.0]:
				b.call(p + Vector3(e * 6, 17, g * 6), Vector3(0.7, 34, 0.7), dk)
		for i in 3:   # hot-blast stoves
			var q := p + Vector3(float(f[2]) * (13.0 + i * 6.5), 0, -3)
			r.call(q, 2.7, 20.0, shades[(i + 1) % 4])
			r.call(q + Vector3.UP * 20.0, 1.9, 2.0, shades[i % 4])
		var foot := p + Vector3(-float(f[2]) * 34, 1, 0)   # skip bridge
		var top := p + Vector3(0, 33, 0)
		var y := (top - foot).normalized()
		parts.append([Transform3D(Basis(Vector3.BACK.cross(y).normalized() * -1.6, y * foot.distance_to(top), Vector3.BACK * 2.4), (foot + top) / 2.0), dk, false])
		_blk(lit, p + Vector3(0, 7.0, -6.1), Vector3(2.4, 1.0, 0.2))
	# gas holders and a pipe bridge along the back fence
	for g in [[-62.0, 98.0, 9.0, 16.0], [78.0, 66.0, 8.0, 14.0]]:
		var p := Vector3(g[0], 0, g[1])
		r.call(p, g[2], g[3], Color("383f43"))
		for k in 10:
			b.call(p + Vector3(cos(k * TAU / 10.0), 0, sin(k * TAU / 10.0)) * (float(g[2]) + 0.8) + Vector3.UP * (float(g[3]) * 0.6), Vector3(0.4, float(g[3]) * 1.2, 0.4), Color("2b2f35"))
	for k in 3:
		b.call(Vector3(0, 7.2 + k * 0.9, 55.0 + k * 0.5), Vector3(150, 0.6, 0.6), [Color("463a34"), Color("3a4046"), Color("454542")][k])
	for x in range(-72, 73, 12):
		for e: float in [-0.9, 0.9]:
			b.call(Vector3(x, 3.6, 55.5 + e), Vector3(0.35, 7.2, 0.35), Color("2b2f35"))
		b.call(Vector3(x, 6.7, 55.5), Vector3(0.4, 0.35, 2.4), Color("2b2f35"))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ba := _box.get_mesh_arrays()
	var ca := _cyl.get_mesh_arrays()
	for p in parts:
		var arr: Array = ca if p[2] else ba
		var xf: Transform3D = p[0]
		var nb := xf.basis.inverse().transposed()
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		for i in (arr[Mesh.ARRAY_INDEX] as PackedInt32Array):
			var at := xf * vs[i]
			var n := (nb * ns[i]).normalized()
			var c: Color = p[1]
			c = c.lightened(0.10 * maxf(n.dot(Vector3(-0.3, 0.8, 0.5).normalized()), 0.0)).darkened(0.22 * maxf(-n.z, 0.0))
			var k := 1.0 - exp(-maxf(Vector2(at.x, at.z).length() - 30.0, 0.0) / 85.0)
			k = clampf(k + 0.12 * (1.0 - clampf(at.y / 12.0, 0.0, 1.0)), 0.0, 0.92)   # thicker low down
			st.set_normal(n)
			st.set_color(c.lerp(haze, k))
			st.add_vertex(at)
	_st[m] = st
