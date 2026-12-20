extends Node
## Dev helper: pictures of the dust puffs and water splashes (scripts/art/step_fx.gd) on a real
## map, without a match.
## VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a godot --path . --resolution 1280x720 \
##   --fixed-fps 30 res://tools/step_fx_test.tscn -- --map=desert --part=dust --out=/tmp/step
## (--fixed-fps keeps effect timing right when software rendering is slow)
## Parts: dust (run puffs, a sprint trail, a hard landing, a slide), water (wading steps,
## a big drop-in splash, ripples) on the map's first shallow water.
## --at=x,y,z picks the spot (dust); --gfx=low|medium|high as in the game.

const Maps := preload("res://scripts/maps.gd")
const Chars := preload("res://scripts/art/characters.gd")

var out := "/tmp/step"
var part := "dust"
var at := Vector3.INF
var cam: Camera3D
var map: Node3D
var fx: Node3D
var spot := Vector3.ZERO
var fwd := Vector3.FORWARD
var _n := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--part="):
			part = a.substr(7)
		elif a.begins_with("--at="):
			var v := a.substr(5).split(",")
			at = Vector3(float(v[0]), float(v[1]), float(v[2]))
	DirAccess.make_dir_recursive_absolute(out)
	map = Maps.build(Maps.chosen())
	add_child(map)
	fx = map.get_node("StepFx")
	cam = Camera3D.new()
	cam.fov = 60
	add_child(cam)
	await _frames(3)
	var views: Array = map.get("look_views") if map.get("look_views") != null else [[Vector3(0, 2, 8), Vector3.ZERO]]
	var v: Array = views[0]
	fwd = ((v[1] - v[0]) * Vector3(1, 0, 1)).normalized()
	if at != Vector3.INF:
		var h := _ray(at + Vector3.UP * 2.0, at + Vector3.DOWN * 10.0)
		spot = h.position if not h.is_empty() else at
	else:
		var eye: Vector3 = v[0]
		var hit := _ray(eye + fwd * 7.0 + Vector3.UP * 3.0, eye + fwd * 7.0 + Vector3.DOWN * 20.0)
		spot = hit.position if not hit.is_empty() else eye + fwd * 7.0
	match part:
		"dust": await dust()
		"water": await water()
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
	get_viewport().get_texture().get_image().save_png("%s/%s_%s_%02d.png" % [out, Maps.chosen(), tag, _n])


func _fighter(pos: Vector3, face: Vector3) -> Node3D:
	var m: Node3D = Chars.build("chef", Color("3a6fd6"))
	add_child(m)
	m.global_position = pos
	m.look_at(pos + face, Vector3.UP)
	m.rotate_y(PI)
	return m


func _view(target: Vector3, side: Vector3, dist := 3.4, h := 1.0) -> void:
	cam.current = true
	# turn round the spot until nothing (rock, wall, bank) is between the camera and it
	for i in 12:
		var s := side.rotated(Vector3.UP, i * TAU / 12.0)
		if _ray(target + Vector3.UP * 0.8, target + s * dist + Vector3.UP * h).is_empty():
			side = s
			break
	cam.look_at_from_position(target + side * dist + Vector3.UP * h, target + Vector3.UP * 0.45)


func dust() -> void:
	var kind: String = fx._floor_kind(spot)
	print("STEPFX floor kind at ", spot, ": ", kind)
	var side := fwd.cross(Vector3.UP).normalized()
	var f := _fighter(spot, fwd)
	_view(spot, side)
	await _frames(20)
	shot("0_before")
	# a sprint: puffs every 0.23 s along a line behind the runner
	f.visible = false
	for i in 5:
		fx.puff(spot - fwd * (4.0 - i * 1.0), kind, 1.0, fwd * 10.5)
		await _wait(0.23)
	shot("1_sprint")
	await _wait(1.6)
	for i in 4:
		fx.puff(spot - fwd * (3.0 - i * 1.2), kind, 0.55, fwd * 7.0)
		await _wait(0.33)
	shot("2_run")
	await _wait(1.6)
	f.visible = true
	fx.land(spot, kind, 1.0)
	for t in [0.08, 0.25, 0.6]:
		await _wait(t if t == 0.08 else t - 0.08)
		shot("3_land")
	await _wait(1.6)
	f.visible = false
	fx.skid(spot - fwd * 1.0, kind, fwd * 12.0)
	await _wait(0.25)
	shot("4_slide")


func water() -> void:
	await _wait(0.5)
	fx._scan_water()
	var ws: Array = fx._waters
	print("STEPFX water sheets: ", ws.size(), " ", ws.map(func(w): return str(w.get_path()).get_file()))
	var best := Vector3.INF
	for deep in [0.3, 0.02]:   # waist-deep if there is any, else any shallow water
		for w in ws:
			var b: AABB = fx._box(w)
			var top := b.end.y
			var step := maxf(0.5, maxf(b.size.x, b.size.z) / 80.0)
			# search from the middle outwards, so the shot isn't wedged in a corner
			var c := b.get_center()
			for k in 200:
				var dx := (k / 2) * step * (1 if k % 2 == 0 else -1)
				var x := c.x + dx
				if x < b.position.x or x > b.end.x:
					continue
				var z := b.position.z + 0.3
				while z < b.end.z:
					var h := _ray(Vector3(x, top + 0.5, z), Vector3(x, top - 3.0, z))
					if not h.is_empty() and top - h.position.y > deep and top - h.position.y < 0.9:
						best = Vector3(x, top, z)
						break
					z += step
				if best != Vector3.INF:
					break
			if best != Vector3.INF:
				break
		if best != Vector3.INF:
			break
	if best == Vector3.INF:
		print("STEPFX no shallow water found")
		return
	print("STEPFX wading spot ", best)
	var floor_h := _ray(best + Vector3.UP * 0.5, best + Vector3.DOWN * 3.0)
	var feet: Vector3 = floor_h.position
	var side := fwd.cross(Vector3.UP).normalized()
	var f := _fighter(feet, fwd)
	_view(best, side, 4.0, 1.0)
	await _frames(20)
	shot("0_before")
	for i in 4:
		fx.splash(best - fwd * (1.6 - i * 0.5) + Vector3(0, 0, 0), 0.8, fwd * 7.0)
		fx.ripple(best, 1.6, 0.9)
		await _wait(0.28)
	shot("1_wading")
	await _wait(1.5)
	fx.splash(best, 2.0, Vector3.ZERO)
	for t in [0.06, 0.2, 0.5]:
		await _wait(t if t == 0.06 else t - 0.06)
		shot("2_drop_in")
	await _wait(1.5)
	f.visible = true
	for i in 4:
		fx.ripple(best, 1.1, 1.6)
		await _wait(0.4)
	shot("3_standing")

