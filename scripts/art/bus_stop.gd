extends Node3D
## The Route 9 bus stop: Hitari-san's in-joke, carried over from the Desert
## pilot onto every map (Joe, 2026-12-18). There is never a bus. Each map's
## timetable has its own line, always cheerful, always a little off.
## Looks only, except the bench seat (knee-high solid, so nobody walks through it).
##
## A map adds one with: add_child(BusStop.make(pos, yaw_deg, "map line"))
## The stop faces local +x (where you stand to read it); the bench sits behind
## and to the side. map_kit's bus_stop() does this and remembers the spot.

const NAVY := Color("1a3a80")


static func make(pos: Vector3, yaw_deg: float, note: String) -> Node3D:
	var s := Node3D.new()
	s.name = "BusStopRoute9"
	s.position = pos
	s.rotation_degrees.y = yaw_deg
	var pole := _mat(Color("c8ccd0"))
	_mesh(s, _cyl(0.05, 0.05, 2.8, 8), Vector3(0, 1.4, 0), pole)
	_mesh(s, _cyl(0.38, 0.38, 0.05, 20), Vector3(0, 2.6, 0), _mat(Color("2a6ad0")), Vector3(0, 0, PI / 2.0))
	_mesh(s, _cyl(0.38, 0.38, 0.05, 20), Vector3(-0.001, 2.6, 0), _mat(Color("2a6ad0")), Vector3(0, 0, PI / 2.0))
	_label(s, "BUS\nROUTE 9", Vector3(0.04, 2.6, 0), PI / 2.0, 0.008, Color.WHITE, NAVY)
	_label(s, "BUS\nROUTE 9", Vector3(-0.04, 2.6, 0), -PI / 2.0, 0.008, Color.WHITE, NAVY)
	# the timetable: same first line everywhere, then the map's own line
	_mesh(s, _box(Vector3(0.04, 0.86, 0.6)), Vector3(0.05, 1.58, 0), _mat(Color("f0f0e8")))
	_label(s, "NEXT BUS:\nVERY SOON", Vector3(0.08, 1.82, 0), PI / 2.0, 0.0036, Color("202020"), Color(1, 1, 1, 0))
	var line := _label(s, note, Vector3(0.08, 1.68, 0), PI / 2.0, 0.0021, Color("202020"), Color(1, 1, 1, 0))
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.width = 250.0
	line.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_label(s, "Your driver: Hitari-san", Vector3(0.08, 1.21, 0), PI / 2.0, 0.0015, NAVY, Color(1, 1, 1, 0))
	# the bench
	var seat := _mat(Color("7a5a3a"))
	_mesh(s, _box(Vector3(0.45, 0.06, 1.6)), Vector3(0.6, 0.45, 1.3), seat)
	_mesh(s, _box(Vector3(0.06, 0.4, 1.6)), Vector3(0.82, 0.7, 1.3), seat)
	for z in [0.65, 1.95]:
		_mesh(s, _box(Vector3(0.4, 0.45, 0.06)), Vector3(0.6, 0.22, z), _mat(Color("4a4a4a")))
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(0.5, 0.5, 1.6)
	shape.shape = b
	shape.position = Vector3(0.6, 0.25, 1.3)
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


static func _label(p: Node3D, text: String, pos: Vector3, yaw: float, size: float, col: Color, outline: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.pixel_size = size
	l.position = pos
	l.rotation.y = yaw
	l.modulate = col
	l.outline_modulate = outline
	l.outline_size = 6
	l.double_sided = false
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	return l
