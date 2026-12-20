extends Node
## Dev helper: the six equipment pickups in a row, then each piece of equipment set
## down and working, in a map. Saves PNGs.
## xvfb-run -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 res://tools/equipment_shot.tscn -- --map=desert --out=/tmp/eq

const Maps := preload("res://scripts/maps.gd")
const Equipment := preload("res://scripts/equipment.gd")
const AT := Vector3(-34, 0, 0)


func _ready() -> void:
	var out := "/tmp/eq"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	var map: Node3D = Maps.build(Maps.chosen())
	add_child(map)
	var x := 0.0
	for k in Equipment.ORDER:
		var p: Node3D = preload("res://scripts/equipment_pickup.gd").new()
		p.setup("eq_" + k, Equipment.ORDER.find(k))
		add_child(p)
		p.position = AT + Vector3(x, 0, 3)
		x += 1.6
	var cam := Camera3D.new()
	add_child(cam)
	cam.fov = 60
	cam.current = true
	for i in 40:
		await get_tree().process_frame
	cam.look_at_from_position(AT + Vector3(4, 1.6, -1.8), AT + Vector3(4, 0.6, 3))
	await _snap(out + "/pickups.png")
	cam.look_at_from_position(AT + Vector3(1.6, 1.3, 1.0), AT + Vector3(1.6, 0.7, 3))
	await _snap(out + "/pickups_close_a.png")
	cam.look_at_from_position(AT + Vector3(6.4, 1.3, 1.0), AT + Vector3(6.4, 0.7, 3))
	await _snap(out + "/pickups_close_b.png")
	# Each piece in turn on the same open patch, seen from a few metres off.
	var at := Vector3(10, 0, 11.5)
	var view := {"bubble": [Vector3(-5.0, 2.2, 7.0), Vector3(0, 1.0, 0)], "regen": [Vector3(-5.0, 3.0, 7.0), Vector3(0, 0.4, 0)],
		"drainer": [Vector3(-5.0, 2.6, 7.0), Vector3(0, 0.8, 0)], "cover": [Vector3(-2.0, 1.7, -4.5), Vector3(0, 1.0, 0)],
		"flare": [Vector3(-3.0, 1.7, 6.0), Vector3(0, 1.2, 0)], "jammer": [Vector3(-0.8, 1.0, 2.0), Vector3(0, 0.4, 0)]}
	for k in Equipment.ORDER:
		var used: Node3D = Equipment.make(self, k, "used_" + k, 99, at + (Vector3.UP * 1.2 if k == "flare" else Vector3.ZERO), 0.0, 999.0)
		used.age = 2.0   # armed and fully grown
		cam.look_at_from_position(at + view[k][0], at + view[k][1])
		await _snap("%s/%s.png" % [out, k])
		used.queue_free()
	get_tree().quit()


func _snap(path: String) -> void:
	for i in 6:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(path)
