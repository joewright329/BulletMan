extends Node3D
## The Line 9 train platform: Hitari-san's in-joke (he drives trains), on every
## map. A station sign with the green line roundel, a timetable board and a bench
## at the edge of a platform, with the yellow safety line painted on the floor...
## and no track anywhere. No words on the maps (Joe, 2026-12-18): the boards carry
## only the line colour, the roundel and a route line with stops.
## Three meshes (metal, timber, floor paint), built with mesh_kit.gd.
## Looks only, except the bench seat (knee-high solid, so nobody walks through it).
##
## A map adds one with map_kit's train_stop(pos, yaw_deg), which also
## remembers the spot for tools/look_test.tscn -- --train.
## The stop faces local +x (where you stand to read it; the "track" side);
## the bench sits behind and to the side.

const MeshKit := preload("res://scripts/art/mesh_kit.gd")
const PadKit := preload("res://scripts/art/pad_kit.gd")


static func make(pos: Vector3, yaw_deg: float) -> Node3D:
	var s := Node3D.new()
	s.name = "TrainStopLine9"
	s.position = pos
	s.rotation_degrees.y = yaw_deg
	var steel := Color(0.50, 0.53, 0.54)      # posts and frames: weathered grey paint
	var dark := Color(0.17, 0.19, 0.20)
	var cream := Color(0.66, 0.65, 0.58)      # the boards: enamel gone dull in the weather
	var green := Color(0.075, 0.27, 0.115)
	var k := MeshKit.new()
	# station sign: an enamel board held in a steel frame between two posts, with a rain
	# hood, bolts, the green line stripe and the green Line 9 roundel on both faces
	for z in [-0.93, 0.93]:
		_post(k, Vector3(0, 0, z), 0.045, 2.84, steel, dark)
		for y in [2.26, 2.64]:   # clamps
			k.box(Transform3D(Basis.IDENTITY, Vector3(0, y, z)), Vector3(0.12, 0.05, 0.12), dark, 0.008)
			for x in [-1.0, 1.0]:
				k.bolt(Vector3(x * 0.06, y, z), Vector3(x, 0, 0), 0.014)
	var sign_at := Vector3(0, 2.45, 0)
	k.box(Transform3D(Basis.IDENTITY, sign_at), Vector3(0.05, 0.52, 1.72), cream, 0.004)
	_frame(k, sign_at, Vector3(0.10, 0.60, 1.80), 0.045, dark)
	k.box(Transform3D(Basis.IDENTITY, Vector3(0, 2.775, 0)), Vector3(0.24, 0.02, 1.92), steel, 0.006)
	for x in [-1.0, 1.0]:
		var n := Vector3(x, 0, 0)
		k.box(Transform3D(Basis.IDENTITY, Vector3(x * 0.026, 2.235, 0)), Vector3(0.012, 0.09, 1.70), green, 0.0)
		# roundel: a raised green ring with the board showing through
		var rz: float = -0.58 * x
		k.lathe(Transform3D(Basis(Vector3.UP.cross(n), n, Vector3.UP), Vector3(x * 0.025, 2.475, rz)),
			[[0.175, 0.0, green, 0.0, 0.0], [0.175, 0.012, green, 0.0, 0.0], [0.168, 0.018, green, 0.0, 0.0],
			[0.112, 0.018, green, 0.0, 0.0], [0.105, 0.012, green, 0.0, 0.0], [0.105, 0.0, green, 0.0, 0.0]], 28)
		for z in [-0.80, 0.80]:
			for y in [2.32, 2.66]:
				k.bolt(Vector3(x * 0.026, y, z), n, 0.013)
	# the timetable: a framed case on its own post beside the bench; the route as a green
	# line with stops down it, faint ruled rows, and nothing to read
	var tp := Vector3(0.2, 0, 2.6)
	_post(k, tp, 0.04, 2.06, steel, dark)
	var at := tp + Vector3(0.075, 1.58, 0)
	k.box(Transform3D(Basis.IDENTITY, at), Vector3(0.04, 0.84, 0.58), cream, 0.003)
	_frame(k, at, Vector3(0.075, 0.92, 0.66), 0.04, dark)
	k.box(Transform3D(Basis.IDENTITY, at + Vector3(-0.01, 0.485, 0)), Vector3(0.17, 0.02, 0.72), steel, 0.005)
	k.box(Transform3D(Basis.IDENTITY, at + Vector3(0.021, 0.375, 0)), Vector3(0.006, 0.075, 0.57), green, 0.0)
	k.box(Transform3D(Basis.IDENTITY, at + Vector3(0.021, -0.045, 0.19)), Vector3(0.006, 0.66, 0.022), green, 0.0)
	for i in 6:
		var y := 0.25 - i * 0.12
		k.tube(at + Vector3(0.02, y, 0.19), at + Vector3(0.03, y, 0.19), 0.026, green.darkened(0.3), 12)
		k.tube(at + Vector3(0.03, y, 0.19), at + Vector3(0.033, y, 0.19), 0.015, cream.lightened(0.2), 10)
		k.box(Transform3D(Basis.IDENTITY, at + Vector3(0.0205, y - 0.06, -0.07)), Vector3(0.003, 0.006, 0.36), cream.darkened(0.45), 0.0)
	for y in [-0.25, 0.25]:   # straps back to the post
		k.box(Transform3D(Basis.IDENTITY, tp + Vector3(0.025, 1.58 + y, 0)), Vector3(0.09, 0.04, 0.10), dark, 0.006)
	# bench legs: two steel frames, bolted down
	for z in [0.62, 1.98]:
		k.box(Transform3D(Basis.IDENTITY, Vector3(-0.03, 0.21, z)), Vector3(0.05, 0.40, 0.05), dark, 0.008)
		k.box(Transform3D(Basis(Vector3.BACK, 0.10), Vector3(-0.40, 0.45, z)), Vector3(0.05, 0.90, 0.05), dark, 0.008)
		k.box(Transform3D(Basis.IDENTITY, Vector3(-0.2, 0.395, z)), Vector3(0.46, 0.05, 0.05), dark, 0.008)
		for x in [-0.36, -0.03]:
			k.box(Transform3D(Basis.IDENTITY, Vector3(x, 0.012, z)), Vector3(0.13, 0.024, 0.11), dark, 0.005)
			k.bolt(Vector3(x + 0.045, 0.024, z), Vector3.UP, 0.012)
	_put(s, k.commit(), PadKit.metal_mat({"wear": 0.72, "rust": 0.55, "dirt": 0.38, "metal": 0.05, "rough": 0.5,
		"chip_color": Color(0.24, 0.20, 0.17)}))
	# bench slats: weathered timber, one mesh
	var w := MeshKit.new()
	var tones := [0.92, 0.78, 1.0, 0.84, 0.95, 0.8, 0.9]
	for i in 4:
		var c := Color(0.62, 0.42, 0.26) * float(tones[i])
		w.box(Transform3D(Basis.IDENTITY, Vector3(-0.035 - i * 0.112, 0.442, 1.3)), Vector3(0.10, 0.04, 1.6), Color(c, 1.0), 0.008)
	for i in 3:
		var c := Color(0.62, 0.42, 0.26) * float(tones[i + 4])
		w.box(Transform3D(Basis(Vector3.BACK, 0.10), Vector3(-0.385 - i * 0.012, 0.58 + i * 0.125, 1.3)), Vector3(0.035, 0.105, 1.6), Color(c, 1.0), 0.008)
	var wood := StandardMaterial3D.new()
	wood.albedo_texture = load("res://assets/textures/trim/tr_driftwood.jpg")
	wood.vertex_color_use_as_albedo = true
	wood.uv1_scale = Vector3(2.0, 0.8, 1.0)
	wood.roughness = 0.85
	_put(s, w.commit(), wood)
	# platform edge: the white line and the yellow tactile strip, worn through in places
	var g := MeshKit.new()
	g.box(Transform3D(Basis.IDENTITY, Vector3(1.9, 0.012, 1.0)), Vector3(0.12, 0.01, 5.0), Color(0.62, 0.61, 0.56), 0.0)
	g.box(Transform3D(Basis.IDENTITY, Vector3(1.45, 0.012, 1.0)), Vector3(0.3, 0.012, 5.0), Color(0.62, 0.44, 0.07), 0.0)
	for i in 17:
		g.box(Transform3D(Basis.IDENTITY, Vector3(1.45, 0.02, -1.4 + i * 0.3)), Vector3(0.25, 0.02, 0.05), Color(0.66, 0.47, 0.08), 0.008)
	_put(s, g.commit(), PadKit.metal_mat({"wear": 0.5, "rust": 0.0, "dirt": 0.55, "metal": 0.0, "rough": 0.85, "cut": 0.45,
		"chip_color": Color(0.35, 0.33, 0.30)})).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(0.5, 0.5, 1.6)
	shape.shape = b
	shape.position = Vector3(-0.2, 0.25, 1.3)
	body.add_child(shape)
	s.add_child(body)
	return s


## A round post with a bolted foot and a cap.
static func _post(k: MeshKit, at: Vector3, r: float, h: float, c: Color, dark: Color) -> void:
	k.tube(at, at + Vector3.UP * h, r, c, 14)
	k.box(Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.012), Vector3(r * 4.6, 0.024, r * 4.6), dark, 0.006)
	k.tube(at + Vector3.UP * 0.02, at + Vector3.UP * 0.09, r * 1.45, dark, 14, 0.0, r * 1.15)
	k.tube(at + Vector3.UP * (h - 0.01), at + Vector3.UP * (h + 0.025), r * 1.25, dark, 14, 0.0, r * 0.9)
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			k.bolt(at + Vector3(x * r * 1.75, 0.024, z * r * 1.75), Vector3.UP, 0.013)


## Four rails round a board that faces x.
static func _frame(k: MeshKit, at: Vector3, size: Vector3, w: float, c: Color) -> void:
	for y in [-1.0, 1.0]:
		k.box(Transform3D(Basis.IDENTITY, at + Vector3(0, y * (size.y - w) * 0.5, 0)), Vector3(size.x, w, size.z), c, 0.007)
	for z in [-1.0, 1.0]:
		k.box(Transform3D(Basis.IDENTITY, at + Vector3(0, 0, z * (size.z - w) * 0.5)), Vector3(size.x - 0.004, size.y - w * 2.0, w), c, 0.007)


static func _put(p: Node3D, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.layers = PadKit.LAYER   # map grime decals stay on the map
	p.add_child(mi)
	return mi
