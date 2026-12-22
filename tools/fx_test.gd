extends Node
## Dev helper: quick pictures of the combat effects on a real map, without a match.
## VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a godot --path . --resolution 1280x720 \
##   res://tools/fx_test.tscn -- --map=desert --part=blast --out=/tmp/fx
## Parts: blast (grenade explosion over time), neck (headshot corpse, neck spurt),
## blood (body and head hits on a standing character), guns (flashes and casings),
## paint (paintball splats on a wall, the floor and a character), board (bullet hits on
## every surface, first and third person flashes, a blast, shields, a rocket: the clock
## stands still while each picture is drawn, so slow renderers show the right moment;
## run it with --fixed-fps 60 --resolution 960x540 and --only=hits,guns,blast,shield,rocket,blood to pick).

const Maps := preload("res://scripts/maps.gd")
const Chars := preload("res://scripts/art/characters.gd")
const Guns := preload("res://scripts/art/weapon_models.gd")
const LookScript := preload("res://scripts/art/player_look.gd")
const Fx := preload("res://scripts/art/hit_fx.gd")
const ExplosionFx := preload("res://scripts/art/explosion_fx.gd")
const GunFx := preload("res://scripts/art/gun_fx.gd")
const PaintFx := preload("res://scripts/art/paint_fx.gd")

var out := "/tmp/fx"
var part := "blast"
var cam: Camera3D
var map: Node3D
var spot := Vector3.ZERO     # a clear floor spot in front of the camera
var fwd := Vector3.FORWARD   # from the camera towards the spot, flat
var _n := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--part="):
			part = a.substr(7)
	DirAccess.make_dir_recursive_absolute(out)
	map = Maps.build(Maps.chosen())
	add_child(map)
	cam = Camera3D.new()
	cam.fov = 70
	add_child(cam)
	var views: Array = map.get("look_views") if map.get("look_views") != null else [[Vector3(0, 2, 8), Vector3.ZERO]]
	var v: Array = views[0]
	await _frames(3)
	# Find the floor along the view, about 7 m out.
	fwd = ((v[1] - v[0]) * Vector3(1, 0, 1)).normalized()
	var eye: Vector3 = v[0]
	var hit := _ray(eye + fwd * 7.0 + Vector3.UP * 3.0, eye + fwd * 7.0 + Vector3.DOWN * 20.0)
	spot = hit.position if not hit.is_empty() else eye + fwd * 7.0
	cam.look_at_from_position(spot - fwd * 6.0 + Vector3.UP * 1.7, spot + Vector3.UP * 0.9)
	await _frames(10)
	match part:
		"blast": await blast()
		"neck": await neck()
		"blood": await blood()
		"guns": await guns()
		"paint": await paint()
		"board": await board()
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _ray(a: Vector3, b: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b)
	q.collision_mask = 1
	return get_viewport().world_3d.direct_space_state.intersect_ray(q)


func shot(tag: String) -> void:
	_n += 1
	get_viewport().get_texture().get_image().save_png("%s/%s_%02d.png" % [out, tag, _n])


func blast() -> void:
	shot("blast_pre")
	ExplosionFx.play(self, spot + Vector3.UP * 0.15, 4.0)
	for t in [0.03, 0.08, 0.15, 0.25, 0.4, 0.6, 0.9, 1.4, 2.2, 3.5, 5.0]:
		await _wait(t - (_last if _last < t else 0.0))
		_last = t
		shot("blast")


var _last := 0.0


func _corpse(id: String, at: Vector3, face: Vector3) -> Node3D:
	var m: Node3D = Chars.build(id, Color("3a6fd6"))
	add_child(m)
	m.global_position = at
	m.look_at(at + face, Vector3.UP)
	m.rotate_y(PI)
	return m


func neck() -> void:
	var side := fwd.cross(Vector3.UP)
	var body := _corpse("sheriff", spot, side)
	cam.look_at_from_position(spot - fwd * 2.6 + side * 1.6 + Vector3.UP * 1.3, spot + Vector3.UP * 0.5)
	var ap: AnimationPlayer = body.get_meta("anim") if body.has_meta("anim") else null
	var sk: Skeleton3D = body.get_meta("skeleton") if body.has_meta("skeleton") else null
	if ap and ap.has_animation("m/die1"):
		var a: Animation = ap.get_animation("m/die1").duplicate()
		for t in range(a.get_track_count() - 1, -1, -1):
			if a.track_get_type(t) == Animation.TYPE_SCALE_3D and str(a.track_get_path(t)).ends_with(":Head"):
				a.remove_track(t)
		var lib := AnimationLibrary.new()
		lib.add_animation("die", a)
		ap.add_animation_library("c", lib)
		ap.play("c/die")
	await _frames(1)
	var col := Fx.RED
	if sk:
		var hb := sk.find_bone("Head")
		var head_pos := sk.global_transform * sk.get_bone_global_pose(hb).origin
		sk.set_bone_pose_scale(hb, Vector3.ONE * 0.001)
		var up := (Vector3.UP + fwd * 0.6).normalized()
		Fx.gore_death(self, head_pos, up, col)
		Fx.blood(self, head_pos, up, 3.0, col)
		Fx.blood(self, head_pos, fwd, 2.0, col)
		Fx.neck_spurt(self, head_pos, col, sk, 5.5)
	else:
		print("no skeleton")
	for t in [0.1, 0.35, 0.8, 1.3, 1.8, 2.4, 3.2, 4.2, 5.5]:
		await _wait(t - _last)
		_last = t
		shot("neck")


func blood() -> void:
	var side := fwd.cross(Vector3.UP)
	var ids := ["chef", "alien", "fish"]
	var looks := []
	for i in 3:
		var m := _corpse(ids[i], spot + side * (i - 1) * 1.4, -fwd)
		var look = LookScript.new()
		look.model = m
		look.p = m
		look._char_id = ids[i]
		looks.append(look)
	cam.look_at_from_position(spot - fwd * 4.5 + Vector3.UP * 1.5, spot + Vector3.UP * 1.1)
	await _frames(5)
	for i in 3:
		var at: Vector3 = spot + side * (i - 1) * 1.4 + Vector3.UP * (1.65 if i == 1 else 1.1)
		var dir := (fwd + side * 0.25).normalized()
		Fx.blood(self, at, dir, 1.7 if i == 1 else 1.0, Fx.blood_color(ids[i]))
		looks[i].add_stain(at, dir)
	for t in [0.04, 0.1, 0.2, 0.4, 1.2]:
		await _wait(t - _last)
		_last = t
		shot("blood")


func guns() -> void:
	# One gun at a time, close up from the side and a little behind, firing a few rounds.
	var side := fwd.cross(Vector3.UP)
	GunFx.flash_time = 0.25
	for wid in ["rifle", "shotgun", "sniper", "smg"]:
		var g: Node3D = Guns.build(wid)
		add_child(g)
		g.global_position = spot + Vector3.UP * 1.4
		g.look_at(g.global_position + fwd, Vector3.UP)   # barrel away from the camera, to the right
		g.rotate_y(-PI * 0.5)
		cam.look_at_from_position(g.global_position - g.global_basis.x * 0.2 + g.global_basis.z * 0.9 + Vector3.UP * 0.25 - g.global_basis.x * 1.4, g.global_position + Vector3.DOWN * 0.2)
		await _frames(3)
		for k in 3:
			var m := g.get_node_or_null("Muzzle") as Node3D
			GunFx.muzzle(m if m else g, Vector3(0, 0, -0.02), wid)
			GunFx.eject(g, wid)
			await _frames(1)
			if k == 0:
				shot("guns_" + wid)
			await _wait(0.3)
		await _wait(0.8)
		shot("guns_" + wid + "_after")
		g.queue_free()


func paint() -> void:
	# Find a wall 3 to 8 m away, stand back from it and paint it, the floor and a chef.
	var eye := spot + Vector3.UP * 1.5
	var wall := {}
	for k in 24:
		var d := Vector3(sin(TAU * k / 24.0), 0, cos(TAU * k / 24.0))
		var h := _ray(eye, eye + d * 9.0)
		if not h.is_empty() and eye.distance_to(h.position) > 3.0 and absf(h.normal.y) < 0.3:
			wall = h
			break
	if wall.is_empty():
		print("no wall")
		return
	var n: Vector3 = wall.normal
	var at: Vector3 = wall.position
	cam.look_at_from_position(at + n * 4.0 + Vector3.UP * 0.2, at + Vector3.DOWN * 0.3)
	var side := n.cross(Vector3.UP)
	var m := _corpse("chef", at + n * 1.6 - Vector3(0, at.y - spot.y, 0) + side * 0.8, n)
	var look = LookScript.new()
	look.model = m
	look.p = m
	look._char_id = "chef"
	var cols := [Color(0.95, 0.45, 0.15), Color(0.2, 0.75, 0.95), Color(0.55, 0.9, 0.25), Color(0.9, 0.3, 0.75)]
	var from := cam.global_position
	for k in 30:
		var target := at + side * randf_range(-2.5, 2.5) + Vector3.UP * randf_range(-1.4, 1.2)
		var h := _ray(from, from + (target - from).normalized() * 20.0)
		if h.is_empty():
			continue
		var col: Color = cols[k % 4]
		PaintFx._spray(self, h.position + h.normal * 0.03, h.normal, col, 1.0, true)
		PaintFx._splat(self, h.position, h.normal, col)
	for k in 6:
		var p := m.global_position + Vector3(randf_range(-0.2, 0.2), randf_range(0.6, 1.6), 0) + n * 0.25
		look.add_stain(p, -n, cols[k % 4])
	await _wait(0.05)
	shot("paint")
	await _wait(1.8)
	shot("paint")


# ---------------------------------------------------------------- the board

const SurfaceFx := preload("res://scripts/art/surface_fx.gd")


## Lets t seconds pass without drawing, then stops the clock and draws one full picture.
func _still(tag: String, t: float) -> void:
	RenderingServer.render_loop_enabled = false
	Engine.time_scale = 1.0
	for i in maxi(roundi(t * 60.0), 0):
		await get_tree().process_frame
	Engine.time_scale = 0.0
	RenderingServer.render_loop_enabled = true
	await _frames(2)
	if DisplayServer.get_name() == "headless":   # only checks for script errors
		Engine.time_scale = 1.0
		return
	await RenderingServer.frame_post_draw
	_n += 1
	get_viewport().get_texture().get_image().save_jpg("%s/%s.jpg" % [out, tag], 0.93)
	print("SHOT %s draw=%d at %d s" % [tag, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Time.get_ticks_msec() / 1000])
	RenderingServer.render_loop_enabled = false
	Engine.time_scale = 1.0


func _pad(at: Vector3, tex: String, metal := 0.0, col := Color.WHITE) -> Node3D:
	var b := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.3, 1.9, 0.2)
	b.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	if tex != "":
		m.albedo_texture = load("res://assets/textures/%s.jpg" % tex)
		m.normal_enabled = true
		m.normal_texture = load("res://assets/textures/%s_n.png" % tex)
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * 0.5
	if col.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.metallic = metal
	m.roughness = 0.6
	b.material_override = m
	add_child(b)
	b.global_position = at
	b.look_at(at + fwd, Vector3.UP)
	# Solid, with its picture first in line, so shots find it and know what it is.
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = bm.size
	cs.shape = box
	body.add_child(cs)
	add_child(body)
	body.global_transform = b.global_transform
	b.reparent(body)
	body.move_child(b, 0)
	return body


func board() -> void:
	seed(7)
	await _frames(20)   # the map's own late passes
	RenderingServer.render_loop_enabled = false
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)
	var side := fwd.cross(Vector3.UP)
	var want := func(what: String) -> bool: return only == "" or what in only.split(",")
	if want.call("hits"):
		var kinds := [["stone", "desert/sandstone"], ["metal", "steel_mill/floor"], ["wood", "desert/planks"], ["cloth", "desert/canvas"], ["glass", ""]]
		var pads := []
		for i in kinds.size():
			var at: Vector3 = spot + side * (i - 2) * 1.4 + Vector3.UP * 0.95
			pads.append(_pad(at, kinds[i][1], 0.6 if kinds[i][0] == "metal" else 0.0, Color(0.7, 0.85, 0.9, 0.3) if kinds[i][0] == "glass" else Color.WHITE))
		cam.look_at_from_position(spot - fwd * 4.4 + Vector3.UP * 1.6, spot + Vector3.UP * 0.75)
		await _wait(0.1)
		var fire := func(k: int) -> void:
			for i in kinds.size():
				var at: Vector3 = spot + side * ((i - 2) * 1.4 + [-0.3, 0.3, 0.0, -0.25, 0.3][k]) + Vector3.UP * [1.45, 1.2, 0.95, 0.65, 0.55][k] - fwd * 0.1
				SurfaceFx.kind_of(pads[i])   # its colour; the kind is ours to say
				SurfaceFx.play(self, at, -fwd, kinds[i][0], SurfaceFx.last_col)
			var g: Vector3 = spot - fwd * 1.4 + side * (k - 2) * 1.0
			SurfaceFx.hit(self, g + Vector3.UP, g)
		for k in 4:
			fire.call(k)
			await _frames(2)
		await _still("hits_1", 1.2)
		fire.call(4)
		await _still("hits_2", 0.05)
		await _still("hits_3", 0.13)
		await _still("hits_4", 0.35)
		await _still("hits_5", 1.5)
		cam.look_at_from_position(spot - fwd * 1.7 - side * 1.4 + Vector3.UP * 1.3, spot - side * 1.4 + Vector3.UP * 0.95)
		await _still("hits_close", 0.02)
		for b in pads:
			b.queue_free()
	if want.call("guns"):
		GunFx.flash_time = 0.2
		for wid in ["rifle", "shotgun", "sniper"]:
			for third in [false, true]:
				var g: Node3D = Guns.build(wid)
				add_child(g)
				if third:   # someone on the right firing across the view
					cam.look_at_from_position(spot - fwd * 3.6 + Vector3.UP * 1.6, spot + Vector3.UP * 1.25)
					g.global_position = spot + side * 0.9 + Vector3.UP * 1.4
					g.look_at(g.global_position - side - fwd * 0.45, Vector3.UP)
				else:       # your own gun, low on the right
					cam.look_at_from_position(spot - fwd * 5.0 + Vector3.UP * 1.65, spot + Vector3.UP * 1.3)
					g.global_transform = cam.global_transform * Transform3D(Basis.IDENTITY, Vector3(0.2, -0.2, -0.45))
				await _frames(3)
				var m := g.get_node_or_null("Muzzle") as Node3D
				GunFx.muzzle(m if m else g, Vector3(0, 0, -0.02), wid)
				GunFx.eject(g, wid)
				if GunFx.new().has_method("tracer"):
					var muz: Vector3 = (m if m else g).global_position
					GunFx.tracer(self, muz, muz - g.global_basis.z.normalized() * 24.0)
				var tag := "guns_%s_%s" % [wid, "3p" if third else "1p"]
				await _still(tag, 0.017)
				if wid == "shotgun":
					await _still(tag + "_after", 0.35)
				await _wait(0.6)
				g.queue_free()
	if want.call("shield"):
		cam.look_at_from_position(spot - fwd * 3.4 + Vector3.UP * 1.5, spot + Vector3.UP * 1.0)
		var looks := []
		for i in 3:
			var m := _corpse(["sheriff", "chef", "alien"][i], spot + side * (i - 1) * 1.3, -fwd)
			var look = LookScript.new()
			look.model = m
			look.p = m
			look._wear_grime(m)
			looks.append(look)
		var set_sh := func(i: int, h: float, pop: float, sw: float) -> void:
			var sm: ShaderMaterial = looks[i]._shimmer
			sm.set_shader_parameter("hit", h)
			sm.set_shader_parameter("pop", pop)
			sm.set_shader_parameter("sweep", sw)
		for i in 3:
			looks[i].shield_hit(spot + side * ((i - 1) * 1.3 + 0.1) + Vector3.UP * 1.2 - fwd * 0.2, i == 1)
		set_sh.call(0, 1.0, 0.0, 1.3)
		set_sh.call(1, 1.0, 1.0, 1.3)
		set_sh.call(2, 0.0, 0.0, 0.55)
		if Fx.new().has_method("shield_spark"):
			Fx.shield_spark(self, spot - side * 1.2 + Vector3.UP * 1.2 - fwd * 0.3, Color(0.45, 0.8, 1.0), false)
			Fx.shield_spark(self, spot + Vector3.UP * 1.2 - fwd * 0.35, Color(0.45, 0.8, 1.0), true)
		await _still("shield_1", 0.04)
		set_sh.call(0, 0.45, 0.0, 1.3)
		set_sh.call(1, 0.3, 0.5, 1.3)
		set_sh.call(2, 0.0, 0.0, 0.85)
		await _still("shield_2", 0.1)
		for l in looks:
			l.model.queue_free()
		var domes := []
		for r in [[2.2, Color(0.4, 0.8, 1.0), -1.6, 18.0], [1.4, Color(0.35, 1.0, 0.45), 2.4, 10.0]]:
			var mi := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = r[0]
			sm.height = r[0] * 2.0
			sm.radial_segments = 48
			sm.rings = 24
			mi.mesh = sm
			var mt := ShaderMaterial.new()
			mt.shader = load("res://shaders/equipment_shield.gdshader")
			mt.set_shader_parameter("tint", r[1])
			mt.set_shader_parameter("strength", 0.8)
			mt.set_shader_parameter("bands", r[3])
			mi.material_override = mt
			add_child(mi)
			mi.global_position = spot + side * r[2] + Vector3.UP * 0.2
			domes.append(mi)
		cam.look_at_from_position(spot - fwd * 5.5 + Vector3.UP * 1.7, spot + Vector3.UP * 1.0)
		await _still("shield_domes", 0.05)
		for d in domes:
			d.queue_free()
	if want.call("rocket"):
		var r: Node3D = load("res://scripts/projectile.gd").new()
		r.wid = "rocket"
		r.velocity = (-side * 1.0 + fwd * 0.25).normalized() * 22.0
		r.position = spot + side * 5.5 + Vector3.UP * 1.5
		add_child(r)
		cam.look_at_from_position(spot - fwd * 5.0 + Vector3.UP * 1.7, spot + Vector3.UP * 1.3)
		await _still("rocket", 0.27)
		if is_instance_valid(r):
			r.queue_free()
		await _wait(1.0)
	if want.call("blood"):
		cam.look_at_from_position(spot - fwd * 4.0 + side * 1.2 + Vector3.UP * 1.5, spot + Vector3.UP * 1.0)
		var ids := ["chef", "alien", "fish"]
		var ms := []
		for i in 3:
			ms.append(_corpse(ids[i], spot + side * (i - 1) * 1.4, -fwd))
		await _frames(4)
		for i in 3:
			Fx.blood(self, spot + side * (i - 1) * 1.4 + Vector3.UP * (1.65 if i == 1 else 1.1) - fwd * 0.2, (-fwd * 0.3 + side).normalized(), 1.7 if i == 1 else 1.0, Fx.blood_color(ids[i]))
		await _still("blood_1", 0.05)
		await _still("blood_2", 0.12)
		await _still("blood_3", 0.6)
		for m in ms:
			m.queue_free()
		Fx.gore_death(self, spot + Vector3.UP * 1.2, side, Fx.RED)
		await _still("blood_kill", 0.15)
		await _still("blood_pool", 2.5)
	if want.call("blast"):
		cam.look_at_from_position(spot - fwd * 9.0 + Vector3.UP * 1.7, spot + Vector3.UP * 1.6)
		ExplosionFx.play(self, spot + Vector3.UP * 0.15, 5.0)
		var was := 0.0
		for t in [0.034, 0.1, 0.25, 0.5, 0.9, 1.6, 3.0, 5.0, 8.5]:
			await _still("blast_%04d" % int(t * 1000.0), t - was)
			was = t
			if t == 0.9 or t == 8.5:   # the mark it leaves, from standing over it
				var back := cam.global_transform
				cam.look_at_from_position(spot - fwd * 4.2 + Vector3.UP * 2.6, spot)
				await _still("scorch_%d" % int(t), 0.0)
				cam.global_transform = back
