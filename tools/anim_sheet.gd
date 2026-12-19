extends Node
## Dev helper: one character posed mid-way through each animation clip in a folder, as a labelled grid.
## xvfb-run godot --path . --rendering-driver opengl3 res://tools/anim_sheet.tscn -- --char=chef --dir=/abs/anims --out=/tmp/sheet.png [--t=0.4]
const Chars := preload("res://scripts/art/characters.gd")

func load_anim(path: String) -> Animation:
	var doc := GLTFDocument.new(); var st := GLTFState.new()
	if doc.append_from_file(path, st) != OK: return null
	var sc := doc.generate_scene(st)
	var ap: AnimationPlayer = sc.find_child("AnimationPlayer", true, false)
	var a: Animation = ap.get_animation(ap.get_animation_list()[0]).duplicate() if ap and ap.get_animation_list().size() > 0 else null
	sc.free()
	return a

func _ready() -> void:
	var id := "chef"; var dir := ""; var out := "/tmp/sheet.png"; var tf := 0.4
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--char="): id = a.substr(7)
		elif a.begins_with("--dir="): dir = a.substr(6)
		elif a.begins_with("--out="): out = a.substr(6)
		elif a.begins_with("--t="): tf = float(a.substr(4))
	var files: Array = []
	for f in DirAccess.get_files_at(dir):
		if f.begins_with(id + "_") and f.ends_with(".glb"): files.append(f)
	files.sort()
	var env := WorldEnvironment.new(); env.environment = Environment.new(); env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.75, 0.72, 0.65); env.environment.ambient_light_color = Color.WHITE; env.environment.ambient_light_energy = 0.6
	add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-45, 30, 0); add_child(sun)
	var cols := 6
	for i in files.size():
		var root := Chars.build(id, Color.RED)
		add_child(root)
		root.position = Vector3((i % cols) * 1.6, -(i / cols) * 2.3, 0)
		root.rotation.y = deg_to_rad(200)
		var ap: AnimationPlayer = root.get_meta("anim")
		var a := load_anim(dir + "/" + files[i])
		if a:
			var lib := AnimationLibrary.new(); lib.add_animation("x", a); ap.add_animation_library("t", lib)
			ap.play("t/x"); ap.seek(a.length * tf, true); ap.pause()
		var l := Label3D.new(); l.text = files[i].trim_prefix(id + "_").trim_suffix(".glb"); l.font_size = 64; l.modulate = Color.BLACK
		l.position = root.position + Vector3(0, -0.15, 0.3); l.pixel_size = 0.003; add_child(l)
	var cam := Camera3D.new(); cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	var rows := int(ceil(files.size() / float(cols)))
	cam.size = rows * 2.3 + 0.4
	cam.position = Vector3((cols - 1) * 0.8, -(rows - 1) * 1.15 + 0.85, 8)
	add_child(cam)
	for f in 10: await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out)
	get_tree().quit()
