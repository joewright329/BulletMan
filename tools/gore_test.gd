extends Node
## Dev helper: pictures of blood that stays on characters and the death burst/pool.
## xvfb-run godot --path . --rendering-driver opengl3 res://tools/gore_test.tscn -- --out=/tmp/gore

const Maps := preload("res://scripts/maps.gd")
const Chars := preload("res://scripts/art/characters.gd")
const LookScript := preload("res://scripts/art/player_look.gd")
const Fx := preload("res://scripts/art/hit_fx.gd")

func _ready() -> void:
	var out := "/tmp/gore"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	# A plain sandy floor in the house light, so nothing blocks the view.
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("8fb8e0")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.8, 0.75)
	env.ambient_light_energy = 0.55
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40, 1, 40)
	shape.shape = box
	shape.position = Vector3(0, -0.5, 0)
	floor_body.add_child(shape)
	var fm := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	fm.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("d2a468")
	fm.material_override = mat
	floor_body.add_child(fm)
	add_child(floor_body)
	var base := Vector3.ZERO
	var ids := ["sheriff", "alien", "fish"]
	for i in ids.size():
		var m: Node3D = Chars.build(ids[i], Color("3a6fd6"))
		add_child(m)
		m.global_position = base + Vector3(i * 1.6, 0, 0)
		m.rotation_degrees.y = 180
		var look = LookScript.new()
		look.model = m
		look._char_id = ids[i]
		for k in 6 + i * 3:
			var at := m.global_position + Vector3(randf_range(-0.2, 0.2), randf_range(0.6, 1.6), 0.3)
			look.add_stain(at, Vector3(randf_range(-0.3, 0.3), 0, -1).normalized())
	var cam := Camera3D.new()
	cam.fov = 50
	add_child(cam)
	cam.look_at_from_position(base + Vector3(1.6, 1.5, 4.2), base + Vector3(1.6, 1.0, 0))
	for f in 20:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out + "/stains.png")
	Fx.gore_death(self, base + Vector3(5.0, 0.9, 0), Vector3(0, 0, -1), Fx.blood_color("alien"))
	Fx.gore_death(self, base + Vector3(6.6, 0.9, 0.4), Vector3(0, 0, -1), Fx.blood_color("fish"))
	cam.look_at_from_position(base + Vector3(5.8, 2.4, 3.8), base + Vector3(5.8, 0.4, 0))
	for f in 9:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out + "/death_burst.png")
	for f in 120:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out + "/death_pool.png")
	get_tree().quit()
