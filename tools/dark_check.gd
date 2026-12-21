extends Node
## Dev helper (lighting pass, 2026-12-21): can you see a fighter standing here?
## Stands a plain mid-grey figure (1.8 m, the size of a fighter) on each spot, finds a
## place 5 to 9 m away with a clear view of it, takes a picture and prints how bright
## the figure is on screen (0-255, average over its body) next to the background.
## xvfb-run -a godot --path . --rendering-driver vulkan --resolution 480x270 res://tools/dark_check.tscn -- --map=rainforest --spots="31,0.2,-18;-19,0.6,23" --out=/tmp/dark_shots
## Spots come from tools/dark_spots.gd. --phase=eclipse runs a timed map phase first.

const Maps := preload("res://scripts/maps.gd")


func _ready() -> void:
	var out := "/tmp/dark_shots"
	var spots: Array[Vector3] = []
	var phase := ""
	var tag := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--spots="):
			for s in a.substr(8).split(";"):
				var v := s.split_floats(",")
				if v.size() == 3:
					spots.append(Vector3(v[0], v[1], v[2]))
		elif a.begins_with("--phase="):
			phase = a.substr(8)
		elif a.begins_with("--tag="):
			tag = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	var id := Maps.chosen()
	var map: Node3D = Maps.build(id)
	add_child(map)
	await get_tree().create_timer(2.5).timeout
	if phase != "" and map.has_method("debug_phase"):
		map.debug_phase(phase)
	var space := map.get_world_3d().direct_space_state
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.4, 0.4, 0.4)
	mat.roughness = 0.8
	var cam := Camera3D.new()
	cam.fov = 70
	cam.current = true
	add_child(cam)
	for i in spots.size():
		var p := spots[i]
		var fig := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.35
		cap.height = 1.8
		fig.mesh = cap
		fig.material_override = mat
		fig.layers = 1
		map.add_child(fig)
		fig.global_position = p + Vector3(0, 0.9, 0)
		var eye := _view_spot(space, p)
		if eye == Vector3.INF:
			print("DUMMY %s %d (%.1f,%.1f,%.1f) no view" % [id, i, p.x, p.y, p.z])
			fig.queue_free()
			continue
		cam.current = true
		cam.look_at_from_position(eye, p + Vector3(0, 1.0, 0))
		for f in 10:
			await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		# the camera works in window units; the picture may be smaller
		var k := Vector2(img.get_size()) / get_viewport().get_visible_rect().size
		var c := cam.unproject_position(p + Vector3(0, 0.9, 0)) * k
		var top := cam.unproject_position(p + Vector3(0, 1.6, 0)) * k
		var half_h := absf(c.y - top.y)
		var half_w := half_h * 0.3
		if OS.get_environment("DARK_DEBUG") == "1":
			print("dbg size=%s fmt=%d c=%s top=%s eye=%s" % [img.get_size(), img.get_format(), c, top, eye])
		var fig_l := _mean(img, c, half_w, half_h)
		var bg_l := (_mean(img, c + Vector2(half_w * 4.0, 0), half_w, half_h) + _mean(img, c - Vector2(half_w * 4.0, 0), half_w, half_h)) / 2.0
		var name := "%s%s_%02d.png" % [id, tag, i]
		img.save_png("%s/%s" % [out, name])
		print("DUMMY %s %d (%.1f,%.1f,%.1f) dist=%.1f figure=%.0f background=%.0f %s" % [id, i, p.x, p.y, p.z, eye.distance_to(p), fig_l, bg_l, name])
		fig.queue_free()
	get_tree().quit()


## Average brightness (0-255) of a screen rectangle.
func _mean(img: Image, c: Vector2, hw: float, hh: float) -> float:
	var s := 0.0
	var n := 0
	for y in range(int(c.y - hh), int(c.y + hh), 2):
		for x in range(int(c.x - hw), int(c.x + hw), 2):
			if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
				continue
			var col := img.get_pixel(x, y)
			s += (0.2126 * col.r + 0.7152 * col.g + 0.0722 * col.b) * 255.0
			n += 1
	return s / maxf(n, 1)


## A standing eye 5 to 9 m away, on floor, that sees the figure's chest.
func _view_spot(space: PhysicsDirectSpaceState3D, p: Vector3) -> Vector3:
	for dist: float in [8.0, 6.5, 5.0]:
		for k in 16:
			var d := Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 16.0)
			var probe := p + d * dist + Vector3(0, 1.0, 0)
			var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(probe, probe - Vector3(0, 2.5, 0), 1))
			if down.is_empty() or (down.normal as Vector3).y < 0.8:
				continue
			var eye: Vector3 = down.position + Vector3(0, 1.65, 0)
			var los := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, p + Vector3(0, 1.2, 0), 1))
			if los.is_empty() or (los.position as Vector3).distance_to(p + Vector3(0, 1.2, 0)) < 0.5:
				return eye
	return Vector3.INF
