extends Node
## Dev helper: candidate loading-screen pictures of a map, rendered in-game.
## Four high establishing shots from the corners (framed from the map's size),
## then the map's own look_views, all at a narrower, more cinematic lens.
## xvfb-run godot --path . --rendering-driver vulkan (lavapipe: VK_ICD_FILENAMES=.../lvp_icd.json) --resolution 1344x768 \
##   res://tools/loading_shots.tscn -- --map=casino --out=/tmp/ls [--view=x,y,z,tx,ty,tz] [--fov=55] [--only=4,5]

const Maps := preload("res://scripts/maps.gd")


func _ready() -> void:
	var out := "/tmp/loading_shots"
	var fov := 58.0
	var extra := []
	var only := PackedInt32Array()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--fov="):
			fov = float(a.substr(6))
		elif a.begins_with("--only="):
			for o in a.substr(7).split(","):
				only.append(int(o))
		elif a.begins_with("--view="):
			var v := a.substr(7).split_floats(",")
			extra.append([Vector3(v[0], v[1], v[2]), Vector3(v[3], v[4], v[5])])
	DirAccess.make_dir_recursive_absolute(out)
	var id := Maps.chosen()
	var map: Node3D = Maps.build(id)
	add_child(map)
	map.set("phases", [])
	await get_tree().process_frame
	var views: Array = []
	if extra.is_empty():
		var bb := _bounds(map)
		var c := bb.get_center()
		var half := bb.size * 0.5
		for s in [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]:
			var from := Vector3(c.x + s.x * half.x * 0.62, bb.position.y + clampf(bb.size.y * 0.55, 6.0, 26.0), c.z + s.y * half.z * 0.62)
			views.append([from, Vector3(c.x, bb.position.y + 1.5, c.z)])
		var lv = map.get("look_views")
		if lv is Array:
			views.append_array(lv)
	else:
		views = extra
	var cam := Camera3D.new()
	cam.fov = fov
	add_child(cam)
	for i in views.size():
		if not only.is_empty() and not only.has(i):
			continue
		cam.look_at_from_position(views[i][0], views[i][1])
		for f in 14:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("%s/%s_%02d.png" % [out, id, i])
	get_tree().quit()


## The play space: every collision shape's box (falls back to meshes).
func _bounds(n: Node) -> AABB:
	var bb := AABB()
	var first := true
	for m in n.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var b := mi.global_transform * mi.get_aabb()
		if b.size.length() > 400.0:   # skyboxes, far backdrops, sea planes
			continue
		bb = b if first else bb.merge(b)
		first = false
	return bb
