extends Node
## Dev helper: a top-down floor plan of a map, roofs and upper floors cut away.
## xvfb-run godot --path . --rendering-driver opengl3 res://tools/map_plan.tscn -- --map=office --cut=3 --center=6,0 --size=70 --out=/tmp/plan.png

const Maps := preload("res://scripts/maps.gd")


func _ready() -> void:
	var out := "/tmp/plan.png"
	var cut := 3.0
	var center := Vector2.ZERO
	var size := 70.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--cut="):
			cut = float(a.substr(6))
		elif a.begins_with("--size="):
			size = float(a.substr(7))
		elif a.begins_with("--center="):
			var p := a.substr(9).split(",")
			center = Vector2(float(p[0]), float(p[1]))
	var map: Node3D = Maps.build(Maps.chosen())
	add_child(map)
	map.set("phases", [])
	await get_tree().process_frame
	_cut(map, cut)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-70, 30, 0)
	sun.light_energy = 0.8
	add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = size
	cam.far = 200.0
	add_child(cam)
	cam.look_at_from_position(Vector3(center.x, 80, center.y), Vector3(center.x, 0, center.y), Vector3(0, 0, -1))
	for f in 12:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out)
	get_tree().quit()


func _cut(n: Node, cut: float) -> void:
	for c in n.get_children():
		if c is GeometryInstance3D:
			var g := c as GeometryInstance3D
			var bb := g.get_aabb()
			var lo := (g.global_transform * bb).position.y
			if lo > cut:
				g.visible = false
		if c is Label3D:
			(c as Label3D).visible = false
		_cut(c, cut)
