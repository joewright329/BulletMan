extends SceneTree
## Dev helper: pictures of the hats on the fighters.
## xvfb-run godot --path . --rendering-driver opengl3 -s tools/hat_test.gd -- --out=/tmp/ht [--hats=a,b] [--chars=a,b] [--sheet=chef]
## Default: one picture per hat with every fighter wearing it. --sheet=id: one
## fighter in every hat.

const Chars := preload("res://scripts/art/characters.gd")
const Hats := preload("res://scripts/art/hats.gd")

var world: Node3D
var cam: Camera3D


func _initialize() -> void:
	var out := "/tmp/ht"
	var hats: Array = Hats.IDS.slice(1)
	var chars: Array = Chars.IDS.duplicate()
	var sheet := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
		elif a.begins_with("--hats="): hats = Array(a.substr(7).split(","))
		elif a.begins_with("--chars="): chars = Array(a.substr(8).split(","))
		elif a.begins_with("--sheet="): sheet = a.substr(8)
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(Vector2i(1600, 720))
	_stage()
	await process_frame
	if sheet != "":
		_lineup([sheet], hats, true)
		await _shoot("%s/sheet_%s.png" % [out, sheet], hats.size())
	else:
		for h in hats:
			_lineup(chars, [h], false)
			await _shoot("%s/hat_%s.png" % [out, h], chars.size())
	quit()


func _stage() -> void:
	world = Node3D.new()
	root.add_child(world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("2a2420")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.52, 0.5)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	sun.light_energy = 1.6
	sun.shadow_enabled = true
	world.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20, 200, 0)
	fill.light_energy = 0.5
	world.add_child(fill)
	var floor := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	floor.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color("3a322c")
	floor.material_override = fm
	world.add_child(floor)
	cam = Camera3D.new()
	cam.fov = 30
	world.add_child(cam)


var _models: Array = []


func _lineup(chars: Array, hats: Array, by_hat: bool) -> void:
	for m in _models:
		m.queue_free()
	_models.clear()
	var n: int = hats.size() if by_hat else chars.size()
	var gap := 0.95
	for i in n:
		var cid: String = chars[0] if by_hat else chars[i]
		var hid: String = hats[i] if by_hat else hats[0]
		var m: Node3D = Chars.build(cid, Color("a4161a"))
		world.add_child(m)
		m.position = Vector3((i - (n - 1) * 0.5) * gap, 0, 0)
		m.rotation.y = PI + 0.35   # face the camera, turned a little
		var ap: AnimationPlayer = m.get_meta("anim") if m.has_meta("anim") else null
		if ap and ap.has_animation("m/idle"):
			ap.play("m/idle")
		Hats.put_on(m, hid)
		_models.append(m)
	var width := n * gap
	cam.position = Vector3(0, 1.9, width * 0.5 / tan(deg_to_rad(cam.fov * 0.5 * 1.9)) + 0.6)
	cam.look_at(Vector3(0, 1.62, 0))


func _shoot(path: String, _n: int) -> void:
	for f in 12:
		await process_frame
	root.get_texture().get_image().save_png(path)
	print("saved ", path)
