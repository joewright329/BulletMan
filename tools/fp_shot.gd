extends Node
## Dev helper: the first-person gun and hands as the player sees them, in a real map, without
## a hosted match. The map loads in a tiny window (cheap frames), then one full-size picture
## is saved per gun, posed as player.gd holds it standing still.
##   godot --path . res://tools/fp_shot.tscn -- --map=desert --gfx=medium --out=DIR --guns=rifle,smg
## --view=x,y,z,tx,ty,tz the eye and what it looks at (default: the map's first look_view);
## --studio=dark or bright: a plain test room instead of a map, starts in seconds;
## --side also looks from outside at the hands and arms; --char=sheriff the sleeves; --ads aimed instead of from the hip; --size=1280x720.

const Maps := preload("res://scripts/maps.gd")
const Look := preload("res://scripts/art/player_look.gd")
const Player := preload("res://scripts/player.gd")
const FAKE := """
extends Node3D
var body_mesh: MeshInstance3D
var visor: MeshInstance3D
var gun_mesh: MeshInstance3D
var head: Node3D
var weapons := ["rifle"]
var active := 0
var alive := true
var peer_id := 1
var crouching := false
var sprinting := false
func body_height() -> float: return 1.8
func is_local_human() -> bool: return true
"""


func _ready() -> void:
	var out := "/tmp/fp"
	var size := Vector2i(1280, 720)
	var guns := ["rifle", "pistol", "shotgun", "sniper", "rocket", "smg"]
	var who := "sheriff"
	var chars := PackedStringArray()   # several: one per gun, in turn
	var ads := false
	var studio := ""
	var side := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--studio="):
			studio = a.substr(9)
		elif a == "--side":
			side = true
	var map: Node3D = _studio(studio == "bright") if studio != "" else Maps.build(Maps.chosen())
	var tag: String = studio if studio != "" else Maps.chosen()
	var lv: Array = [[Vector3(0, 1.7, 0), Vector3(0, 1.6, -5)]] if studio != "" else map.get("look_views") if map.get("look_views") != null else preload("res://tools/look_test.gd").VIEWS
	var eye: Vector3 = lv[0][0]
	var at: Vector3 = lv[0][1]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--guns="):
			guns = Array(a.substr(7).split(","))
		elif a.begins_with("--char="):
			chars = a.substr(7).split(",")
			who = chars[0]
		elif a == "--ads":
			ads = true
		elif a.begins_with("--view="):
			var v := a.substr(7).split_floats(",")
			eye = Vector3(v[0], v[1], v[2])
			at = Vector3(v[3], v[4], v[5])
		elif a.begins_with("--size="):
			var s := a.substr(7).split("x")
			size = Vector2i(int(s[0]), int(s[1]))
	DirAccess.make_dir_recursive_absolute(out)
	get_window().size = Vector2i(96, 54)
	add_child(map)
	var scr := GDScript.new()
	scr.source_code = FAKE
	scr.reload()
	var f: Node3D = scr.new()
	f.set_meta("character", who)
	f.set_meta("hat", "none")
	add_child(f)
	f.global_position = eye - Vector3(0, 1.6, 0)
	f.rotation.y = atan2(eye.x - at.x, eye.z - at.z)
	f.body_mesh = MeshInstance3D.new()
	f.body_mesh.position.y = 0.9
	f.body_mesh.visible = false
	f.add_child(f.body_mesh)
	f.visor = MeshInstance3D.new()
	f.add_child(f.visor)
	f.head = Node3D.new()
	f.head.position.y = 1.6
	f.head.rotation.x = atan2(at.y - eye.y, Vector2(at.x - eye.x, at.z - eye.z).length())
	f.add_child(f.head)
	var cam := Camera3D.new()
	cam.near = 0.05
	cam.fov = Player.BASE_FOV
	f.head.add_child(cam)
	cam.current = true
	f.gun_mesh = MeshInstance3D.new()
	var k := Player.VM_SQUEEZE
	f.gun_mesh.position = Player.ADS_POS if ads else Vector3(0.22 * k, -0.2 * k, -0.42)
	f.head.add_child(f.gun_mesh)
	f.weapons = [guns[0]]
	Look.attach(f)
	for i in 16:
		await get_tree().physics_frame
	for i in 14:
		await get_tree().process_frame
	get_window().size = size
	for g in guns:
		f.weapons = [g]
		if chars.size() > 1:
			f.set_meta("character", chars[guns.find(g) % chars.size()])
		for i in 5:
			await get_tree().process_frame
		if DisplayServer.get_name() != "headless": await RenderingServer.frame_post_draw
		if DisplayServer.get_name() != "headless": get_viewport().get_texture().get_image().save_jpg("%s/%s_%s.jpg" % [out, tag, g], 0.93)
		print("VIEW %s %s draw=%d prims=%d" % [tag, g,
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
		if OS.has_environment("FP_DBG"):
			var L: Node = null
			for n in f.get_children():
				if n.get_script() == Look: L = n
			if L == null:
				for n in f.find_children("*", "", true, false):
					if n.get_script() == Look: L = n
			var sk: Skeleton3D = L._fp.get_meta("skeleton")
			var inv: Transform3D = f.head.global_transform.affine_inverse()
			for b in ["LeftArm", "LeftForeArm", "LeftHand", "RightArm", "RightForeArm", "RightHand"]:
				print(g, " ", b, inv * (sk.global_transform * sk.get_bone_global_pose(sk.find_bone(b)).origin), " rest ", sk.get_bone_rest(sk.find_bone(b)).origin.length(), " kids ", sk.get_bone_children(sk.find_bone(b)).size())
			print("  gloves r ", inv * L._fp_gloves.r.global_position, " l ", inv * L._fp_gloves.l.global_position, " sc ", (sk.global_basis.get_scale()))
		if side:   # from the left and outside, to check the hands against the gun
			var c2 := Camera3D.new()
			c2.fov = 40
			f.head.add_child(c2)
			c2.look_at_from_position(f.head.to_global(Vector3(-0.8, 0.05, -0.62)), f.head.to_global(Vector3(0.12, -0.2, -0.5)))
			c2.current = true
			for i in 2:
				await get_tree().process_frame
			if DisplayServer.get_name() != "headless": await RenderingServer.frame_post_draw
			if DisplayServer.get_name() != "headless": get_viewport().get_texture().get_image().save_jpg("%s/%s_%s_side.jpg" % [out, tag, g], 0.93)
			cam.current = true
			c2.queue_free()
	get_tree().quit()


## A bare room: a floor, a back wall, a key light; bright like the desert or dim like the mill.
func _studio(bright: bool) -> Node3D:
	var r := Node3D.new()
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.6, 0.72, 0.85) if bright else Color(0.05, 0.045, 0.04)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.8, 0.8, 0.85) if bright else Color(0.9, 0.7, 0.6)
	e.ambient_light_energy = 0.5 if bright else 0.12
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	we.environment = e
	r.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 40, 0)
	sun.light_energy = 1.6 if bright else 0.06
	r.add_child(sun)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.72, 0.58, 0.42) if bright else Color(0.22, 0.17, 0.14)
	for b in [[Vector3(20, 0.2, 20), Vector3(0, -0.1, 0)], [Vector3(20, 6, 0.2), Vector3(0, 1.5, -9)]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = b[0]
		mi.mesh = bm
		mi.position = b[1]
		mi.material_override = m
		r.add_child(mi)
	return r
