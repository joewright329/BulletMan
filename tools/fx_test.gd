extends Node
## Dev helper: quick pictures of the combat effects on a real map, without a match.
## VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a godot --path . --resolution 1280x720 \
##   res://tools/fx_test.tscn -- --map=desert --part=blast --out=/tmp/fx
## Parts: blast (grenade explosion over time), neck (headshot corpse, neck spurt),
## blood (body and head hits on a standing character), guns (flashes and casings),
## paint (paintball splats on a wall, the floor and a character).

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
