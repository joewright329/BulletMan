extends SceneTree
## Dev helper: renders all 20 weapon models in a labelled grid, side-on, muzzles left.
## xvfb-run godot --path . --rendering-driver opengl3 -s tools/weapon_lineup.gd -- --out=/tmp/lineup

const Guns := preload("res://scripts/art/weapon_models.gd")
const NADES := [["frag", "Frag"], ["sticky", "Sticky"], ["prox", "Prox Mine"], ["remote", "Remote Mine"]]
const ROWS := [
	["pistol", "Pistol", "revolver", "Six-Shooter", "hornet", "Hornet Machine Pistol", "smg", "Buzzsaw SMG"],
	["rifle", "Assault Rifle", "burst", "Burst Rifle", "longhorn", "Longhorn Marksman", "shotgun", "Shotgun"],
	["twinbarrel", "Twin Barrel", "crossbow", "Pin Cushion Crossbow", "harpoon", "Fish Hook Harpoon", "machete", "Machete"],
	["sniper", "Sniper Rifle*", "rocket", "Rocket Launcher*", "sheriff", "Sheriff's Delight*", "minigun", "Lawnmower Minigun*"],
	["bouncer", "Bouncer Grenade Launcher*", "railgun", "Zapper Railgun*", "flamer", "Hot Plate Flamethrower*", "pan", "Golden Frying Pan*"],
]


func _initialize() -> void:
	var out := "/tmp/lineup"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(2400, 1500)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("5a5248")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.82, 0.78)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 25, 0)
	sun.light_energy = 1.4
	root.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20, 200, 0)
	fill.light_energy = 0.5
	root.add_child(fill)
	var cell := Vector2(1.25, 0.52)
	for r in ROWS.size():
		for c in 4:
			var id: String = ROWS[r][c * 2]
			var g: Node3D = Guns.build(id)
			# Side-on, muzzle right; the camera sits a little high to show some top.
			g.rotation_degrees = Vector3(0, -90, 0)
			var aabb := _bounds(g)
			var centre := Vector3((c - 1.5) * cell.x, (2 - r) * cell.y + 0.04, 0)
			g.position = centre + Vector3(aabb.get_center().z, -aabb.get_center().y, 0)
			root.add_child(g)
			var l := Label3D.new()
			var power: bool = ROWS[r][c * 2 + 1].ends_with("*")
			l.text = ROWS[r][c * 2 + 1].trim_suffix("*")
			l.font_size = 40
			l.pixel_size = 0.0011
			l.outline_size = 10
			l.modulate = Color("ffd060") if power else Color("f0e6d0")
			l.position = Vector3((c - 1.5) * cell.x, (2 - r) * cell.y - 0.17, 0.25)
			root.add_child(l)
	var title := Label3D.new()
	title.text = "BulletMan weapons  (gold names = power weapons)"
	title.font_size = 40
	title.pixel_size = 0.0011
	title.outline_size = 10
	title.position = Vector3(0, 1.42, 0.2)
	root.add_child(title)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 3.15
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0, 0.8, 3), Vector3(0, 0.13, 0))
	for f in 8:
		await process_frame
	root.get_texture().get_image().save_png(out + "/weapons-lineup.png")
	# Throwables: a second picture, closer in.
	for ch in root.get_children():
		if ch is Node3D and not (ch is Camera3D or ch is DirectionalLight3D):
			ch.queue_free()
	for i in NADES.size():
		var n: Node3D = Guns.build_grenade(NADES[i][0])
		n.position = Vector3((i - 1.5) * 0.42, 0.0, 0)
		n.rotation_degrees.y = 20
		root.add_child(n)
		var l := Label3D.new()
		l.text = NADES[i][1]
		l.font_size = 40
		l.pixel_size = 0.0006
		l.outline_size = 10
		l.position = Vector3((i - 1.5) * 0.42, -0.2, 0.25)
		root.add_child(l)
	cam.size = 1.25
	cam.look_at_from_position(Vector3(0, 0.9, 2.5), Vector3(0, -0.03, 0))
	for f in 8:
		await process_frame
	root.get_texture().get_image().save_png(out + "/grenades.png")
	quit()


## Bounds of a gun in its own space (all meshes are direct children).
func _bounds(g: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for ch in g.get_children():
		if ch is MeshInstance3D:
			var a: AABB = ch.transform * (ch as MeshInstance3D).get_aabb()
			box = a if first else box.merge(a)
			first = false
	return box
