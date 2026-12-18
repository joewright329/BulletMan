extends Node
## Dev helper: puts stand-in players dressed by player_look.gd (character + gun +
## walk/run/aim) in a map, moves some of them, and saves screenshots.
## xvfb-run godot --path . --rendering-driver opengl3 res://tools/char_test.tscn -- --out=/tmp/ct [--map=desert]
const Maps := preload("res://scripts/maps.gd")
const Look := preload("res://scripts/art/player_look.gd")
const Chars := preload("res://scripts/art/characters.gd")
const FakeSrc := """
extends CharacterBody3D
var body_mesh: MeshInstance3D
var visor: MeshInstance3D
var gun_mesh: MeshInstance3D
var head: Node3D
var weapons := ["assault_rifle"]
var active := 0
var alive := true
var peer_id := 1
"""

var fakes: Array = []
var speeds: Array = []

func _make(id: String, pos: Vector3, speed: float, aim: float, wid: String) -> void:
	var s := GDScript.new()
	s.source_code = FakeSrc
	s.reload()
	var f: CharacterBody3D = s.new()
	f.set_meta("character", id)
	add_child(f)
	f.global_position = pos
	f.rotation.y = -PI / 2   # players face -Z locally; this turns them to +X, towards the camera
	f.body_mesh = MeshInstance3D.new(); f.body_mesh.position.y = 0.9
	var m := StandardMaterial3D.new(); m.albedo_color = Color(0.9, 0.2, 0.2); f.body_mesh.material_override = m
	f.add_child(f.body_mesh)
	f.visor = MeshInstance3D.new(); f.add_child(f.visor)
	f.head = Node3D.new(); f.head.position.y = 1.6; f.head.rotation.x = aim; f.add_child(f.head)
	f.gun_mesh = MeshInstance3D.new(); f.gun_mesh.position = Vector3(0.22, -0.2, -0.42); f.head.add_child(f.gun_mesh)
	f.weapons = [wid]
	Look.attach(f)
	fakes.append(f); speeds.append(speed)

func _physics_process(delta: float) -> void:
	for i in fakes.size():
		fakes[i].global_position.z += speeds[i] * delta * 0.0  # treadmill: see _process

func _ready() -> void:
	var out := "/tmp/ct"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	add_child(Maps.build(Maps.chosen()))
	var guns := ["assault_rifle", "pistol", "shotgun", "sniper", "smg"]
	for i in Chars.IDS.size():
		var sp: float = [0.0, 3.0, 7.0][i % 3]
		_make(Chars.IDS[i], Vector3(-24, 0, (i - 4.5) * 1.9), sp, float([0.0, 0.3, -0.3][i % 3]), guns[i % guns.size()])
	var cam := Camera3D.new(); cam.fov = 60; add_child(cam)
	var views := [[Vector3(-14, 1.6, -5.5), Vector3(-24, 1.0, -5.5), "left"], [Vector3(-14, 1.6, 4.0), Vector3(-24, 1.0, 4.0), "right"],
		[Vector3(-20, 1.4, -10), Vector3(-24, 1.0, -7.5), "side"]]
	var t := 0.0
	for v in views:
		cam.look_at_from_position(v[0], v[1])
		for f in 40:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, v[2]])
	get_tree().quit()

var _bob := 0.0
func _process(delta: float) -> void:
	# Move each stand-in back and forth along +X/-X a little so Look sees speed,
	# but keep them in frame: alternate direction each half second.
	_bob += delta
	for i in fakes.size():
		var dir: float = 1.0 if fmod(_bob, 1.0) < 0.5 else -1.0
		fakes[i].global_position.x += speeds[i] * delta * dir
