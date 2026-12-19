extends SceneTree
## Dev helper: a gun with both gloves on it, seen from the side and from behind.
## godot --path . -s tools/glove_fit.gd -- --gun=rifle --r=rx,ry,rz,x,y,z,s --l=... --out=x.png
func _init() -> void:
	var gid := "rifle"; var out := "/tmp/gf.png"
	var cfg := {"r": "0,-90,0,0,-0.05,0.02,0.09", "l": "0,0,0,0,-0.05,-0.25,0.09"}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--gun="): gid = a.substr(6)
		elif a.begins_with("--r="): cfg.r = a.substr(4)
		elif a.begins_with("--l="): cfg.l = a.substr(4)
		elif a.begins_with("--out="): out = a.substr(6)
	var WM = load("res://scripts/art/weapon_models.gd")
	var vp := SubViewport.new(); vp.size = Vector2i(1000, 1000); vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := WorldEnvironment.new(); env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR; env.environment.background_color = Color(0.55, 0.6, 0.65)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.environment.ambient_light_color = Color(0.5, 0.5, 0.5)
	vp.add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-40, 30, 0); vp.add_child(sun)
	for view in 3:
		var holder := Node3D.new(); vp.add_child(holder)
		holder.position = Vector3(0, [0.45, 0.0, -0.45][view], 0)
		holder.rotation_degrees = [Vector3(0, -90, 0), Vector3(0, 90, 0), Vector3(90, -90, 0)][view]   # right side, left side, from below
		var gun: Node3D = WM.build(gid); holder.add_child(gun)
		for side in ["r", "l"]:
			var v: PackedFloat64Array = str(cfg[side]).split_floats(",")
			var g: Node3D = (load("res://assets/characters/fp/glove_%s.glb" % ("right_grip" if side == "r" else "left_support")) as PackedScene).instantiate()
			gun.add_child(g)
			g.transform = Transform3D(Basis.from_euler(Vector3(v[0], v[1], v[2]) * PI / 180.0).scaled(Vector3.ONE * v[6]), Vector3(v[3], v[4], v[5]))
	var cam := Camera3D.new(); cam.projection = Camera3D.PROJECTION_ORTHOGONAL; cam.size = 1.35
	cam.position = Vector3(0, 0, 3); vp.add_child(cam); cam.current = true
	for i in 6: await process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(out)
	quit()
