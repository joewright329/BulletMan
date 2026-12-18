extends SceneTree
## Dev helper: renders every character in a row (front and 3/4 views).
## xvfb-run godot --path . --rendering-driver opengl3 -s tools/lineup.gd -- --out=/tmp/lineup

const Chars := preload("res://scripts/art/characters.gd")
const COLOURS := [Color("d63a3a"), Color("3a6fd6"), Color("e0b020"), Color("3aa85a"),
	Color("d63a3a"), Color("3a6fd6"), Color("e0b020"), Color("3aa85a"), Color("d63a3a"), Color("3a6fd6")]


func _initialize() -> void:
	var out := "/tmp/lineup"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(600, 720)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("6f8fae")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.75, 0.8)
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -30, 0)
	sun.shadow_enabled = true
	sun.light_energy = 1.2
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color("a07c55")
	ground.material_override = gm
	root.add_child(ground)
	var models := []
	for i in Chars.IDS.size():
		var c: Node3D = Chars.build(Chars.IDS[i], COLOURS[i])
		c.position = Vector3((i - (Chars.IDS.size() - 1) / 2.0) * 4.0, 0, 0)
		c.rotation_degrees.y = 180  # face the camera (+Z)
		root.add_child(c)
		models.append(c)
	var cam := Camera3D.new()
	cam.fov = 40
	root.add_child(cam)
	# One portrait per character, front then three-quarter view.
	for i in models.size():
		var x: float = models[i].position.x
		cam.look_at_from_position(Vector3(x, 1.2, 3.9), Vector3(x, 1.0, 0))
		for view in [180.0, 215.0]:
			models[i].rotation_degrees.y = view
			for f in 6:
				await process_frame
			root.get_texture().get_image().save_png("%s/%s_%d.png" % [out, Chars.IDS[i], int(view)])
	quit()
