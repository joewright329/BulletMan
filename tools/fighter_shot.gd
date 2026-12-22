extends Node
## Dev helper: all ten fighters, dressed by player_look.gd (gun, team colour, grime), standing in
## a row in a real map: close-ups from 3.4 m, the whole row from 10 m, a face and the feet.
##   godot --path . res://tools/fighter_shot.tscn -- --map=mine --gfx=medium --out=DIR
## --row=x,z,yaw   middle of the row and the way the camera looks (degrees, 0 = -Z)
## --studio: a plain grey floor with a low step instead of a map (quick)
## --shots=near_a,near_b,far,face,feet,back,camo   --hats=a,b,...   --fight (some walk, crouch, aim)

const Maps := preload("res://scripts/maps.gd")
const Look := preload("res://scripts/art/player_look.gd")
const Chars := preload("res://scripts/art/characters.gd")
const ROWS := {"studio": [0.0, 0.0, 0.0], "desert": [-23.0, 0.0, -90.0], "mine": [-4.0, 5.0, -40.0], "steel_mill": [-14.0, 2.0, -90.0]}
const GUNS := ["assault_rifle", "shotgun", "sniper", "pistol", "smg"]
const FakeSrc := """
extends Node3D
var body_mesh: MeshInstance3D
var visor: MeshInstance3D
var gun_mesh: MeshInstance3D
var head: Node3D
var weapons := ["assault_rifle"]
var active := 0
var alive := true
var peer_id := 1
var crouching := false
var sprinting := false
func body_height() -> float: return 1.8
func is_local_human() -> bool: return false
"""

var fakes: Array[Node3D] = []


func _make(id: String, pos: Vector3, yaw: float, wid: String, col: Color, hat: String) -> void:
	var s := GDScript.new()
	s.source_code = FakeSrc
	s.reload()
	var f: Node3D = s.new()
	f.set_meta("character", id)
	f.set_meta("hat", hat)
	add_child(f)
	f.global_position = pos
	f.rotation.y = yaw
	f.body_mesh = MeshInstance3D.new()
	f.body_mesh.position.y = 0.9
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	f.body_mesh.material_override = m
	f.add_child(f.body_mesh)
	f.visor = MeshInstance3D.new()
	f.add_child(f.visor)
	f.head = Node3D.new()
	f.head.position.y = 1.6
	f.add_child(f.head)
	f.gun_mesh = MeshInstance3D.new()
	f.gun_mesh.position = Vector3(0.22, -0.2, -0.42)
	f.head.add_child(f.gun_mesh)
	f.weapons = [wid]
	Look.attach(f)
	fakes.append(f)


func _studio() -> Node3D:
	var root := Node3D.new()
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_COLOR
	we.environment.background_color = Color(0.45, 0.47, 0.5)
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color(0.8, 0.85, 0.95)
	we.environment.ambient_light_energy = 0.5
	we.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	root.add_child(we)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(-2, 4, 3)
	lamp.omni_range = 14.0
	lamp.light_energy = 3.0
	root.add_child(lamp)
	for b in [[Vector3(30, 1, 30), Vector3(0, -0.5, 0)], [Vector3(2.0, 0.3, 8), Vector3(-3.6, 0.0, 0)]]:
		var c := CSGBox3D.new()
		c.size = b[0]
		c.position = b[1]
		c.use_collision = true
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.5, 0.49, 0.46)
		c.material = m
		root.add_child(c)
	return root


func _ready() -> void:
	var out := "/tmp/fighters"
	var row: Array = ROWS.get("studio" if "--studio" in OS.get_cmdline_user_args() else Maps.chosen(), [0.0, 0.0, 0.0])
	var shots := ["near_a", "near_b", "far", "face", "feet"]
	var hats := ["none"]
	var fight := false
	var size := Vector2i(1280, 720)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
		elif a.begins_with("--row="): row = Array(a.substr(6).split_floats(","))
		elif a.begins_with("--shots="): shots = Array(a.substr(8).split(","))
		elif a.begins_with("--hats="): hats = Array(a.substr(7).split(","))
		elif a == "--fight": fight = true
	DirAccess.make_dir_recursive_absolute(out)
	get_window().size = Vector2i(96, 54)
	var studio := "--studio" in OS.get_cmdline_user_args()
	add_child(_studio() if studio else Maps.build(Maps.chosen()))
	var cam := Camera3D.new()
	add_child(cam)
	var yaw := deg_to_rad(float(row[2]))
	var fwd := Vector3.FORWARD.rotated(Vector3.UP, yaw)
	var right := fwd.cross(Vector3.UP)
	var mid := Vector3(row[0], 0, row[1])
	cam.look_at_from_position(mid - fwd * 8.0 + Vector3.UP * 1.6, mid + Vector3.UP)
	for i in 16:
		await get_tree().physics_frame
	var space := get_viewport().world_3d.direct_space_state
	for i in Chars.IDS.size():
		var at := mid + right * (i - 4.5) * 1.15
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.2, at + Vector3.DOWN * 6.0, 1))
		if not hit.is_empty():
			at.y = hit.position.y
		print("%s at %s" % [Chars.IDS[i], at])
		# Faces the camera, turned a little so the gun side shows.
		_make(Chars.IDS[i], at, yaw + PI + 0.45, GUNS[i % 5], Color(0.85, 0.16, 0.13) if i % 2 == 0 else Color(0.16, 0.36, 0.9), hats[i % hats.size()])
	if fight:
		for i in fakes.size():
			match i % 5:
				1: fakes[i].head.rotation.x = 0.4
				2:
					fakes[i].crouching = true
					fakes[i].body_mesh.scale.y = 0.667
					fakes[i].body_mesh.position.y = 0.6
				3: fakes[i].head.rotation.x = -0.4
	for i in 14:
		await get_tree().process_frame
	get_window().size = size
	for s in shots:
		var y := fakes[4].global_position.y
		var a := mid - right * 2.9
		var b := mid + right * 2.9
		a.y = y
		b.y = y
		cam.fov = 50.0
		match s:
			"near_a": cam.look_at_from_position(a - fwd * 3.6 + Vector3.UP * 1.5, a + Vector3.UP * 0.92)
			"near_b": cam.look_at_from_position(b - fwd * 3.6 + Vector3.UP * 1.5, b + Vector3.UP * 0.92)
			"back": cam.look_at_from_position(a + fwd * 3.6 + Vector3.UP * 1.5, a + Vector3.UP * 0.92)
			"far", "camo":
				cam.fov = 58.0
				cam.look_at_from_position(Vector3(mid.x, y + 1.6, mid.z) - fwd * 10.0, Vector3(mid.x, y + 1.0, mid.z))
			"face": cam.look_at_from_position(a - fwd * 1.5 + Vector3.UP * 1.55, a + Vector3.UP * 1.45)
			"feet": cam.look_at_from_position(a - fwd * 1.7 + Vector3.UP * 0.9, a + Vector3.UP * 0.1)
		if s == "camo":
			for f in fakes:
				f.body_mesh.transparency = 0.92
				f.gun_mesh.transparency = 0.92
		for f in 5:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_jpg("%s/%s_%s.jpg" % [out, Maps.chosen(), s], 0.93)
		print("VIEW %s %s draw=%d prims=%d" % [Maps.chosen(), s,
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	get_tree().quit()
