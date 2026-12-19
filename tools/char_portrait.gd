extends Node
## Dev helper: renders a character in its rest (A-pose) on a plain grey
## background, evenly lit, front or 3/4: input pictures for Meshy image-to-3d.
## xvfb-run godot --path . --rendering-driver opengl3 --resolution 1024x1024 res://tools/char_portrait.tscn -- --char=chef --out=/tmp/p
const Chars := preload("res://scripts/art/characters.gd")

func _ready() -> void:
	var id := "chef"
	var out := "/tmp/portrait"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--char="): id = a.substr(7)
		elif a.begins_with("--out="): out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.82, 0.82, 0.82)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new(); we.environment = env; add_child(we)
	for d in [Vector3(-30, 20, 0), Vector3(-20, 160, 0)]:
		var l := DirectionalLight3D.new(); l.rotation_degrees = d; l.light_energy = 0.8; add_child(l)
	var m := Chars.build(id, Color(0.6, 0.6, 0.6))
	add_child(m)
	for n in m.find_children("TeamBand", "", true, false): n.queue_free()
	var h := 1.8
	var head := m.get_node_or_null("Head") as Node3D
	if head:
		h = head.position.y + 0.32
	var aabb := AABB(Vector3(-0.5, 0, -0.5), Vector3(1.0, h, 1.0))
	var cam := Camera3D.new(); cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = h * 1.1
	add_child(cam)
	var c := aabb.get_center()
	for v in [["front", Vector3(0, 0, -6)], ["three_quarter", Vector3(-4.2, 0, -4.2)]]:
		cam.look_at_from_position(c + v[1], c)
		cam.current = true
		for f in 8: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [out, id, v[0]])
	get_tree().quit()
