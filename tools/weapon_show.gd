extends SceneTree
## Dev helper: renders the weapon models side by side, and a blood-splatter test.
## xvfb-run godot --path . --rendering-driver opengl3 -s tools/weapon_show.gd -- --out=/tmp/guns

const Guns := preload("res://scripts/art/weapon_models.gd")
const Fx := preload("res://scripts/art/hit_fx.gd")
const Chars := preload("res://scripts/art/characters.gd")
const IDS := ["pistol", "rifle", "shotgun", "sniper", "rocket"]


func _initialize() -> void:
	var out := "/tmp/guns"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("50555c")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.8, 0.85)
	env.ambient_light_energy = 0.4
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 30, 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	root.add_child(sun)
	# Guns: lying side-on, stacked vertically, muzzles pointing left.
	var holder := Node3D.new()
	root.add_child(holder)
	for i in IDS.size():
		var g: Node3D = Guns.build(IDS[i])
		g.rotation_degrees.y = -90
		g.position = Vector3(0, 1.2 - i * 0.32, 0)
		holder.add_child(g)
	var cam := Camera3D.new()
	cam.fov = 40
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0.1, 0.55, 2.4), Vector3(0.1, 0.55, 0))
	for f in 8:
		await process_frame
	root.get_texture().get_image().save_png(out + "/guns.png")
	holder.queue_free()

	# Splatter test: a character in front of a wall, hit from the camera side.
	var wall := CSGBox3D.new()
	wall.size = Vector3(6, 4, 0.4)
	wall.position = Vector3(0, 2, -1.2)
	wall.use_collision = true
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color("7a6450")
	wall.material = wm
	root.add_child(wall)
	var floor_ := CSGBox3D.new()
	floor_.size = Vector3(8, 0.2, 8)
	floor_.position = Vector3(0, -0.1, 0)
	floor_.use_collision = true
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color("b28d63")
	floor_.material = fm
	root.add_child(floor_)
	var c: Node3D = Chars.build("sheriff", Color("3a6fd6"))
	c.rotation_degrees.y = 160
	root.add_child(c)
	cam.look_at_from_position(Vector3(1.2, 1.5, 3.2), Vector3(0, 1.2, 0))
	for f in 4:
		await physics_frame
	Fx.blood(root, Vector3(0.1, 1.3, -0.1), Vector3(0.3, 0.05, -1.0), 1.5)
	Fx.impact(root, Vector3(1.6, 1.0, -1.0), Vector3(0, 0, 1))
	await create_timer(0.3).timeout
	root.get_texture().get_image().save_png(out + "/splat_mid.png")
	await create_timer(0.9).timeout
	root.get_texture().get_image().save_png(out + "/splat_after.png")
	quit()
