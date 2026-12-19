extends Node
## Dev helper (living maps / gun feel round): builds a map and reports what map_life.gd and
## breakables.gd made. godot --headless --path . res://tools/feel_check.tscn -- --map=mine --trim
## With --all it goes through every map.

const Maps := preload("res://scripts/maps.gd")


func _ready() -> void:
	var ids: Array = Maps.MAPS.keys() if "--all" in OS.get_cmdline_user_args() else [Maps.chosen()]
	for id in ids:
		var map: Node3D = Maps.build(id)
		add_child(map)
		for i in 30:
			await get_tree().physics_frame
		var life := map.get_node_or_null("MapLife")
		var br := map.get_node_or_null("Breakables")
		var line := "FEEL %s:" % id
		if life:
			var birds := 0
			for f in life._flocks:
				birds += f["birds"].size()
			line += " flocks=%d birds=%d bats=%d sparkers=%d particles=%d wind=%d" % [life._flocks.size(), birds, life._bats.size(),
				life._sparkers.size(), life.find_children("*", "CPUParticles3D", true, false).size(),
				map.find_children("*", "MultiMeshInstance3D", true, false).filter(func(m): return m.material_override is ShaderMaterial).size()]
		if br:
			var barrels: Array = br.items.filter(func(it): return it["kind"] == "barrel")
			line += " barrels=%d panes=%d" % [barrels.size(), br.items.size() - barrels.size()]
			for it in barrels:
				line += " (%.1f,%.1f,%.1f)" % [it["pos"].x, it["pos"].y, it["pos"].z]
			for it in br.items:
				if it["kind"] == "glass":
					var g: CSGBox3D = it["node"]
					print("  PANE ", g.global_position, " size=", g.size, " a=", (g.material as BaseMaterial3D).albedo_color, " parent=", g.get_parent().name)
		print(line)
		if "--shots" in OS.get_cmdline_user_args():
			await _shots(map, id, life, br)
		for m in map.find_children("*", "MultiMeshInstance3D", true, false):
			print("  MMI ", m.name, " parent=", m.get_parent().name, " vis_end=", m.visibility_range_end, " mat=", m.material_override)
		map.queue_free()
		await get_tree().process_frame
	get_tree().quit()


## Pictures: close-ups of barrels, panes and perched birds (needs a window: xvfb-run).
func _shots(map: Node3D, id: String, life: Node, br: Node) -> void:
	var out := "/tmp/feel"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	var cam := Camera3D.new()
	cam.fov = 75
	add_child(cam)
	cam.current = true
	var space := map.get_world_3d().direct_space_state
	var views: Array = []
	if br:
		var nb := 0
		for it in br.items:
			if nb >= 3:
				break
			var at: Vector3 = (it["body"] as Node3D).global_position
			var look := at + Vector3.UP * 0.5
			var away := Vector3.ZERO
			for k in 12:
				var d := Vector3(cos(k * TAU / 12.0), 0, sin(k * TAU / 12.0))
				var q := PhysicsRayQueryParameters3D.create(look, look + d * 4.0, 1)
				q.exclude = [(it["body"] as CollisionObject3D).get_rid()]
				if space.intersect_ray(q).is_empty():
					away += d
			away = away.normalized() if away.length() > 0.1 else Vector3.BACK
			if it["kind"] == "glass":
				var b: CSGBox3D = it["node"]
				var n := b.global_basis.x if b.size.x < b.size.z else b.global_basis.z
				views.append(["%s_glass%d" % [id, nb], at + n.normalized() * 4.0 + Vector3.UP * 0.3, at])
			else:
				views.append(["%s_barrel%d" % [id, nb], look + away * 3.2 + Vector3.UP * 1.0, look])
			nb += 1
	if life and not life._flocks.is_empty():
		var f: Dictionary = life._flocks[0]
		var h: Vector3 = f["home"]
		views.append(["%s_birds" % id, h + Vector3(3.0, 1.5, 3.0), h])
	for v in views:
		cam.look_at_from_position(v[1], v[2])
		for k in 10:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_jpg("%s/%s.jpg" % [out, v[0]], 0.85)
		print("SHOT ", v[0])
	# shoot the first barrel and glass, and scare the birds: before/after
	if br and "--boom" in OS.get_cmdline_user_args() and not views.is_empty():
		for it_i in br.items.size():
			br.server_blast((br.items[it_i]["body"] as Node3D).global_position, 1.0, 0)
		if life:
			life._scare(life._flocks[0]["home"] if not life._flocks.is_empty() else Vector3.ZERO, 999.0)
		for k in 25:
			await get_tree().process_frame
		for v in views:
			cam.look_at_from_position(v[1], v[2])
			for k in 6:
				await get_tree().process_frame
			get_viewport().get_texture().get_image().save_jpg("%s/%s_after.jpg" % [out, v[0]], 0.85)
	cam.queue_free()
