extends Node3D
## The Line 9 train platform: Hitari-san's in-joke (he drives trains), on every
## map. A station sign with the green line roundel, a timetable board and a bench
## at the edge of a platform, with the yellow safety line painted on the floor...
## and no track anywhere. No words on the maps (Joe, 2026-12-18), so the boards
## are blank.
## Looks only, except the bench seat (knee-high solid, so nobody walks through it).
##
## A map adds one with map_kit's train_stop(pos, yaw_deg), which also
## remembers the spot for tools/look_test.tscn -- --train.
## The stop faces local +x (where you stand to read it; the "track" side);
## the bench sits behind and to the side.

const LINE_GREEN := Color("2e9a4a")


static func make(pos: Vector3, yaw_deg: float) -> Node3D:
	var s := Node3D.new()
	s.name = "TrainStopLine9"
	s.position = pos
	s.rotation_degrees.y = yaw_deg
	var pole := _mat(Color("c8ccd0"))
	var white := _mat(Color("f2f2ec"))
	# station sign: a wide white board on two posts, green line stripe, the 9 roundel
	for z in [-0.75, 0.75]:
		_mesh(s, _cyl(0.05, 0.05, 2.7, 8), Vector3(0, 1.35, z), pole)
	_mesh(s, _box(Vector3(0.06, 0.55, 1.8)), Vector3(0, 2.45, 0), white)
	_mesh(s, _box(Vector3(0.065, 0.08, 1.8)), Vector3(0, 2.2, 0), _mat(LINE_GREEN))
	for x in [0.035, -0.035]:   # the green Line 9 roundel, both faces
		_mesh(s, _cyl(0.2, 0.2, 0.02, 20), Vector3(x, 2.47, -0.6 if x > 0.0 else 0.6), _mat(LINE_GREEN), Vector3(0, 0, PI / 2.0))
	# the timetable, on its own post beside the bench
	var tp := Vector3(0.2, 0, 2.6)
	_mesh(s, _cyl(0.04, 0.04, 2.0, 8), tp + Vector3(0, 1.0, 0), pole)
	_mesh(s, _box(Vector3(0.04, 0.86, 0.6)), tp + Vector3(0.05, 1.58, 0), _mat(Color("fbfaf2")))
	_mesh(s, _box(Vector3(0.045, 0.06, 0.6)), tp + Vector3(0.05, 1.98, 0), _mat(LINE_GREEN))
	# platform edge: white edge line and the yellow tactile strip (painted, flat)
	_mesh(s, _box(Vector3(0.12, 0.01, 5.0)), Vector3(1.9, 0.012, 1.0), white)
	_mesh(s, _box(Vector3(0.3, 0.012, 5.0)), Vector3(1.45, 0.012, 1.0), _mat(Color("f2c81e")))
	for i in 17:
		_mesh(s, _box(Vector3(0.26, 0.02, 0.04)), Vector3(1.45, 0.018, -1.4 + i * 0.3), _mat(Color("e0b414")))
	# the bench
	var seat := _mat(Color("7a5a3a"))
	_mesh(s, _box(Vector3(0.45, 0.06, 1.6)), Vector3(-0.2, 0.45, 1.3), seat)
	_mesh(s, _box(Vector3(0.06, 0.4, 1.6)), Vector3(-0.42, 0.7, 1.3), seat)
	for z in [0.65, 1.95]:
		_mesh(s, _box(Vector3(0.4, 0.45, 0.06)), Vector3(-0.2, 0.22, z), _mat(Color("4a4a4a")))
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


static func _mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.8
	return m


static func _mesh(p: Node3D, mesh: Mesh, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	mi.material_override = mat
	p.add_child(mi)
	return mi


static func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


static func _cyl(r_top: float, r_bot: float, h: float, sides := 10) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = sides
	return c

