extends Node
## Dev helper: lines up weapon stands, power-ups, grenade pickups, a jump pad and a
## teleporter in a map and saves close and wide PNGs.
## xvfb-run godot --path . --rendering-driver opengl3 res://tools/pickups_shot.tscn -- --map=desert --out=/tmp/pick

const Maps := preload("res://scripts/maps.gd")
const AT := Vector3(-34, 0, 0)   # an open patch of the desert near the west spawn


func _ready() -> void:
	var out := "/tmp/pick"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	var map: Node3D = Maps.build(Maps.chosen())
	add_child(map)
	var row := Node3D.new()
	add_child(row)
	var x := 0.0
	for w in ["rifle", "sheriff", "rocket"]:
		var p: Node3D = preload("res://scripts/pickup.gd").new()
		p.setup("w_" + w, w, 30.0)
		p.position = AT + Vector3(x, 0, 6)
		row.add_child(p)
		x += 2.2
	x = 0.0
	for k in ["overshield", "camo", "speed", "damage", "nade_frag", "nade_sticky"]:
		var p: Node3D = preload("res://scripts/powerup.gd").new()
		p.setup("p_" + k, k, 30.0)
		p.position = AT + Vector3(x, 0, 2.5)
		row.add_child(p)
		x += 1.9
	var l: Node3D = preload("res://scripts/launchers.gd").new()
	add_child(l)
	l.setup([[AT + Vector3(9, 0, 7), AT + Vector3(20, 4, 7)]], [[AT + Vector3(12.5, 0, 3), AT + Vector3(40, 0, 40)]])
	var cam := Camera3D.new()
	add_child(cam)
	cam.fov = 60
	cam.current = true
	var shots := {
		"wide": [AT + Vector3(5, 3.2, -6), AT + Vector3(6, 0.6, 4.5)],
		"guns": [AT + Vector3(2.2, 1.7, 2.9), AT + Vector3(2.2, 0.6, 6)],
		"powerups": [AT + Vector3(4.7, 1.7, -1.6), AT + Vector3(4.7, 0.6, 2.5)],
		"pads": [AT + Vector3(10.5, 2.6, -2.5), AT + Vector3(11, 0.3, 4.5)],
	}
	# an empty stand, and each mode's marker at its own spot
	(row.get_child(1) as Node3D)._pad.set_live(false)
	(row.get_child(1) as Node3D)._mesh.visible = false
	(row.get_child(1) as Node3D)._glow.light_energy = 0.0
	for m in ["koth", "oddball", "ctf"]:
		if "--" + m in OS.get_cmdline_user_args():
			var o: Node3D = load("res://scripts/%s.gd" % m).new()
			map.add_child(o)
			for i in 4:
				await get_tree().physics_frame
			var c: Vector3 = o.spots[0] if m == "koth" else (o.home if m == "oddball" else o.bases[0])
			shots[m] = [c + Vector3(5, 2.6, 5), c + Vector3(0, 0.8, 0)]
	for i in 30:
		await get_tree().process_frame
	for n in shots:
		cam.look_at_from_position(shots[n][0], shots[n][1])
		for i in 4:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, n])
	get_tree().quit()
