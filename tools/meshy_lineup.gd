extends Node
## Dev helper: drops the Meshy characters (GLB files, loaded at runtime) into a map and screenshots them.
## xvfb-run godot --path . --rendering-driver opengl3 res://tools/meshy_lineup.tscn -- --dir=/path/rigged --out=/tmp/shots --map=desert
const Maps := preload("res://scripts/maps.gd")
const IDS := ["chef", "sheriff", "fish", "ape", "businessman", "skeleton", "alien", "chicken", "hitari", "wizard"]

func load_glb(path: String) -> Node3D:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(path, st) != OK:
		push_error("cannot load " + path)
		return null
	return doc.generate_scene(st)

func _ready() -> void:
	var out := "/tmp/shots"
	var dir := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
		elif a.begins_with("--dir="): dir = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	var map: Node3D = Maps.build(Maps.chosen())
	add_child(map)
	var base := Vector3(-24, 0, 0)
	for i in IDS.size():
		var anim := "walking" if i % 2 == 0 else "running"
		var c := load_glb("%s/%s_%s.glb" % [dir, IDS[i], anim])
		if c == null: continue
		add_child(c)
		c.position = base + Vector3(0, 0, (i - 4.5) * 1.9)
		c.rotation.y = -PI / 2   # Meshy faces +Z; turn to face the camera at -X
		var ap: AnimationPlayer = c.find_child("AnimationPlayer", true, false)
		if ap and ap.get_animation_list().size() > 0:
			var nm: String = ap.get_animation_list()[0]
			ap.get_animation(nm).loop_mode = Animation.LOOP_LINEAR
			ap.play(nm)
			ap.seek(0.13 * i, true)
			ap.pause()
	var cam := Camera3D.new()
	cam.fov = 70
	add_child(cam)
	var views := [[Vector3(-38, 2.0, 0), Vector3(-24, 1.0, 0), "lineup"],
		[Vector3(-29.5, 1.7, -5.5), Vector3(-24, 1.0, -6.5), "close_left"],
		[Vector3(-29.5, 1.7, 6.0), Vector3(-24, 1.0, 6.5), "close_right"]]
	for v in views:
		cam.look_at_from_position(v[0], v[1])
		for f in 15: await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, v[2]])
	get_tree().quit()
