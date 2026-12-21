extends SceneTree
## Dev helper: the finger-rigged first-person hands (scripts/art/fp_hands.gd).
##   godot --path . -s tools/hand_fit.gd -- --gun=rifle --out=x.png        hands on the gun, 3 views
##   godot --path . -s tools/hand_fit.gd -- --poses --out=x.png            each pose on its own
##   godot --path . -s tools/hand_fit.gd -- --all --out=x.png              every gun: right side + from behind
##   godot --path . -s tools/hand_fit.gd -- --eye --gun=rifle --out=x.png  roughly what the player sees
## Hand placement comes from player_look.gd (HAND_R / HAND_L and their ROTs);
## override with --r=rx,ry,rz,x,y,z --l=... to try values.
const FpHands := preload("res://scripts/art/fp_hands.gd")
const Look := preload("res://scripts/art/player_look.gd")
const GunGrip := preload("res://scripts/art/gun_grip.gd")


func _initialize() -> void:
	var gid := "rifle"; var out := "/tmp/hf.png"; var poses := false
	var cfg := {}
	var all_guns := false
	var eye := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--gun="): gid = a.substr(6)
		elif a.begins_with("--r="): cfg["r"] = a.substr(4)
		elif a.begins_with("--l="): cfg["l"] = a.substr(4)
		elif a.begins_with("--out="): out = a.substr(6)
		elif a == "--poses": poses = true
		elif a == "--all": all_guns = true
		elif a == "--eye": eye = true
		elif a.begins_with("--look="): FpHands.glove_look = a.substr(7)   # tactical | armoured
	var vp := SubViewport.new(); vp.size = Vector2i(1200, 1200); vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := WorldEnvironment.new(); env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR; env.environment.background_color = Color(0.55, 0.6, 0.65)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.environment.ambient_light_color = Color(0.55, 0.55, 0.55)
	vp.add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-40, 30, 0); vp.add_child(sun)
	var cam := Camera3D.new(); cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	vp.add_child(cam); cam.current = true
	if all_guns:
		_all(vp, cam)
	elif eye:
		_eye(vp, cam, gid)
	elif poses:
		cam.size = 1.0; cam.position = Vector3(0, 0, 3)
		var names := ["OPEN", "GRIP", "SUPPORT", "HOLD"]
		var sets := [FpHands.OPEN, FpHands.GRIP, FpHands.SUPPORT, FpHands.HOLD]
		for k in names.size():
			for side in ["r", "l"]:
				for view in 2:
					var h := FpHands.build(side)
					vp.add_child(h)
					FpHands.pose(h, sets[k])
					h.position = Vector3(-0.33 + k * 0.22, 0, 0)
					h.position.y = 0.3 - (["r", "l"].find(side) * 2 + view) * 0.22
					# view 0: back of hand towards camera; 1: side on (thumb side)
					h.rotation_degrees = Vector3(-90, 0, 0) if view == 0 else Vector3(0, 90 if side == "r" else -90, 0)
	else:
		cam.size = 1.5; cam.position = Vector3(0, 0, 3)
		var WM = load("res://scripts/art/weapon_models.gd")
		for view in 3:
			var holder := Node3D.new(); vp.add_child(holder)
			holder.position = Vector3([0.0, 0.0, 0.0][view], [0.5, 0.0, -0.45][view], 0)
			holder.rotation_degrees = [Vector3(0, -90, 0), Vector3(0, 90, 0), Vector3(25, -25, 0)][view]   # right side, left side, from behind like the player's eye
			var gun: Node3D = WM.build(gid); holder.add_child(gun)
			var dot := MeshInstance3D.new(); dot.mesh = SphereMesh.new(); dot.scale = Vector3.ONE * 0.02
			var dm := StandardMaterial3D.new(); dm.albedo_color = Color.RED; dm.no_depth_test = true; dot.material_override = dm
			gun.add_child(dot)   # the gun's origin (its grip point)
			var mz := gun.get_node_or_null("Muzzle") as Node3D
			if view == 0: print("muzzle ", mz.position if mz else Vector3.ZERO)
			var m := gun.get_node_or_null("Muzzle") as Node3D
			var tip := -0.45 if m == null else minf(m.position.z, -0.15)
			for side in ["r", "l"]:
				var h := FpHands.build(side)
				gun.add_child(h)
				FpHands.pose(h, FpHands.GRIP if side == "r" else FpHands.SUPPORT)
				var xf: Transform3D = Look.hand_on_gun(side, tip)
				if cfg.has(side):
					var v: PackedFloat64Array = str(cfg[side]).split_floats(",")
					xf = Transform3D(Basis.from_euler(Vector3(v[0], v[1], v[2]) * PI / 180.0), Vector3(v[3], v[4], v[5]))
				h.transform = xf
	for i in 6: await process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(out)
	quit()


## Every gun in a grid, two views each: right side, and from behind-above like
## the player's eye. Hands posed as in game (one-handed guns: right hand only).
func _all(vp: SubViewport, cam: Camera3D) -> void:
	var W = load("res://scripts/weapons.gd")
	var WM = load("res://scripts/art/weapon_models.gd")
	var ids := ["rifle", "pistol", "shotgun", "burst", "smg", "hornet", "revolver", "longhorn", "twinbarrel", "crossbow",
		"harpoon", "machete", "sniper", "rocket", "sheriff", "minigun", "bouncer", "railgun", "flamer", "pan"]
	vp.size = Vector2i(2000, 2000)
	cam.size = 5.0; cam.position = Vector3(0, 0, 5)
	var cols := 5
	for n in ids.size():
		var cx := -2.0 + (n % cols) * 1.0
		var cy := 2.1 - int(n / cols) * 1.2
		for view in 2:
			var holder := Node3D.new(); vp.add_child(holder)
			holder.position = Vector3(cx, cy - view * 0.5, 0)
			holder.rotation_degrees = [Vector3(0, -90, 0), Vector3(25, -25, 0)][view]
			var gun: Node3D = WM.build(ids[n]); holder.add_child(gun)
			gun.scale = Vector3.ONE * 0.8
			var m := gun.get_node_or_null("Muzzle") as Node3D
			var tip := -0.45 if m == null else minf(m.position.z, -0.15)
			var one_hand := m != null and m.position.z > -0.3
			var hs := {"r": FpHands.build("r"), "l": FpHands.build("l")}
			var fit := GunGrip.fit(gun, ids[n], hs.r, hs.l, tip, Look.hand_on_gun("r", tip), Look.hand_on_gun("l", tip))
			for side in (["r"] if one_hand else ["r", "l"]):
				var h: Node3D = hs[side]
				gun.add_child(h)
				FpHands.pose(h, fit[side + "_pose"])
				var xf: Transform3D = fit[side]
				h.transform = Transform3D(xf.basis.scaled(Vector3.ONE / 0.8), xf.origin)
		var lab := Label3D.new(); lab.text = ids[n]; lab.font_size = 64; lab.pixel_size = 0.002
		lab.position = Vector3(cx, cy + 0.35, 0.5); vp.add_child(lab)


## The gun where the viewmodel holds it (head space ~(0.22, -0.2, -0.42)),
## seen through a 75 degree camera at the eye.
func _eye(vp: SubViewport, cam: Camera3D, gid: String) -> void:
	vp.size = Vector2i(1280, 720)
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE; cam.fov = 75; cam.near = 0.02
	cam.position = Vector3.ZERO
	var gun: Node3D = load("res://scripts/art/weapon_models.gd").build(gid)
	vp.add_child(gun)
	gun.position = Vector3(0.22, -0.2, -0.42)
	var m := gun.get_node_or_null("Muzzle") as Node3D
	var tip := -0.45 if m == null else minf(m.position.z, -0.15)
	var hs := {"r": FpHands.build("r"), "l": FpHands.build("l")}
	var fit := GunGrip.fit(gun, gid, hs.r, hs.l, tip, Look.hand_on_gun("r", tip), Look.hand_on_gun("l", tip))
	for side in (["r"] if m != null and m.position.z > -0.3 else ["r", "l"]):
		var h: Node3D = hs[side]
		gun.add_child(h)
		FpHands.pose(h, fit[side + "_pose"])
		h.transform = fit[side]
