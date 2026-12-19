extends Node
## Dev helper: game-cover renders of the fighters (the download page's key art).
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a -s "-screen 0 1920x1080x24" \
##     godot --path . --rendering-driver vulkan --resolution 1920x1080 res://tools/cover_shot.tscn -- \
##     --shot=lineup --out=/tmp/cover.png [--map=steel_mill] [--at=x,y,z] [--yaw=deg]
## --shot=lineup   all ten fighters in a V, the hero in front, low camera
## --shot=faceoff  two fighters nose to nose, red against blue light
## --shot=charge   five fighters running at the camera
## Without --map the fighters stand on a dark stage with smoke and fire light.

const Chars := preload("res://scripts/art/characters.gd")
const Guns := preload("res://scripts/art/weapon_models.gd")
const Maps := preload("res://scripts/maps.gd")

var shot := "lineup"
var out := "/tmp/cover.png"
var map_id := ""
var at := Vector3.ZERO
var yaw := 0.0
var cam_override := ""
var stage: Node3D
var transparent := false
var who := "sheriff"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="): shot = a.substr(7)
		elif a.begins_with("--out="): out = a.substr(6)
		elif a.begins_with("--map="): map_id = a.substr(6)
		elif a.begins_with("--yaw="): yaw = float(a.substr(6))
		elif a.begins_with("--cam="): cam_override = a.substr(6)
		elif a == "--transparent": transparent = true
		elif a.begins_with("--who="): who = a.substr(6)
		elif a.begins_with("--at="):
			var p := a.substr(5).split(",")
			at = Vector3(float(p[0]), float(p[1]), float(p[2]))
	stage = Node3D.new()
	add_child(stage)
	if map_id != "":
		var map: Node3D = Maps.build(map_id)
		add_child(map)
	elif transparent:
		_studio()   # just the lit fighters, to lay over a backdrop
	else:
		_dark_stage()
	stage.position = at
	stage.rotation_degrees.y = yaw
	match shot:
		"faceoff": _faceoff()
		"charge": _charge()
		"poses": _poses()
		"hero": _hero()
		"trio": _trio()
		_: _lineup()
	for i in 40:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out)
	print("COVER saved ", out)
	get_tree().quit()


func _fighter(id: String, accent: Color, pos: Vector3, face_deg: float, move: String, t: float, gun := "") -> Node3D:
	var c: Node3D = Chars.build(id, accent)
	stage.add_child(c)
	c.position = pos
	c.rotation_degrees.y = face_deg
	var ap: AnimationPlayer = c.get_meta("anim") if c.has_meta("anim") else null
	if ap and ap.has_animation("m/" + move):
		ap.play("m/" + move)
		ap.seek(t, true)
		ap.pause()
	if gun != "":
		_hold(c, gun)
	return c


## A gun in the right hand, pointing the way the fighter faces (like players carry them).
func _hold(c: Node3D, gun_id: String) -> void:
	var sk: Skeleton3D = c.get_meta("skeleton") if c.has_meta("skeleton") else null
	if sk == null:
		return
	var g: Node3D = Guns.build(gun_id)
	if g == null:
		print("no gun ", gun_id)
		return
	stage.add_child(g)
	await get_tree().process_frame
	await get_tree().process_frame
	var rh := sk.find_bone("RightHand")
	if rh < 0:
		return
	var hand := sk.global_transform * sk.get_bone_global_pose(rh)
	var b := c.global_basis.orthonormalized()
	g.global_transform = Transform3D(b.scaled(Vector3.ONE * 1.35), hand.origin + b * Vector3(0.0, 0.05, -0.12))


func _camera(pos: Vector3, look: Vector3, fov: float) -> void:
	var cam := Camera3D.new()
	stage.add_child(cam)
	cam.position = pos
	cam.fov = fov
	cam.look_at_from_position(cam.global_position, stage.to_global(look), Vector3.UP)
	cam.current = true
	cam.far = 400.0
	if cam_override != "":
		var p := cam_override.split(",")
		cam.position = Vector3(float(p[0]), float(p[1]), float(p[2]))
		cam.look_at(stage.to_global(look), Vector3.UP)


const RED := Color(0.95, 0.25, 0.2)
const BLUE := Color(0.25, 0.5, 1.0)
const GOLD := Color(0.91, 0.69, 0.29)


func _lineup() -> void:
	# V formation facing the camera (+Z is toward the camera; models face -Z, so turn 180).
	var order := [["sheriff", 0.0, 0.0, "victory", 0.6, "sheriff"],
		["chef", -1.4, -1.3, "crouchgun", 0.3, "machete"], ["ape", 1.6, -1.5, "victory", 1.4, ""],
		["skeleton", -2.9, -2.6, "victory", 0.6, "shotgun"], ["wizard", 3.0, -2.7, "victory", 0.6, ""],
		["alien", -4.4, -3.9, "victory", 0.6, "minigun"], ["businessman", 4.4, -4.0, "crouchgun", 0.3, "smg"],
		["fish", -5.9, -5.2, "victory", 0.6, "harpoon"], ["chicken", 5.8, -5.3, "victory", 1.4, "rocket"],
		["hitari", -1.2, -5.6, "victory", 0.6, "rifle"]]
	for i in order.size():
		var o: Array = order[i]
		var face := 180.0 - float(o[1]) * 3.0
		_fighter(o[0], RED if i % 2 == 0 else BLUE, Vector3(o[1], 0, -o[2]) * Vector3(1, 1, -1), face, o[3], o[4], o[5])
	_camera(Vector3(0, 0.55, 5.0), Vector3(0, 1.45, -2.6), 52.0)


func _faceoff() -> void:
	_fighter("sheriff", RED, Vector3(-0.6, 0, 0), -75.0, "crouchgun", 0.3, "sheriff")
	_fighter("chef", BLUE, Vector3(0.6, 0, 0), 75.0, "melee", 0.3, "machete")
	_camera(Vector3(0, 1.1, 3.2), Vector3(0, 1.15, 0), 42.0)
	_light(Vector3(-3, 2.5, 1), RED, 6.0)
	_light(Vector3(3, 2.5, 1), BLUE, 6.0)


func _charge() -> void:
	var five := [["ape", 0.0, 0.0, "gungame"], ["sheriff", -1.6, -1.2, "sheriff"], ["chicken", 1.7, -1.3, "rocket"],
		["skeleton", -3.2, -2.6, "shotgun"], ["alien", 3.3, -2.5, "minigun"]]
	for i in five.size():
		var f: Array = five[i]
		_fighter(f[0], RED if i % 2 == 0 else BLUE, Vector3(f[1], 0, -f[2]) * Vector3(1, 1, -1) + Vector3(0, 0, 0), 180.0,
			"sprint", 0.12 * i, "" if f[3] == "gungame" else f[3])
	_camera(Vector3(0, 0.4, 5.0), Vector3(0, 1.4, -2.0), 60.0)


## One fighter in every move worth a cover, left to right (for picking poses).
func _poses() -> void:
	var moves := [["idle", 0.5], ["victory", 0.6], ["victory", 1.4], ["fistpump", 0.5], ["fistpump", 1.0], ["crouchgun", 0.3],
		["throw", 0.35], ["melee", 0.3], ["reload", 0.6], ["sprint", 0.2], ["jump", 0.3], ["wave", 0.5]]
	for i in moves.size():
		_fighter(who, RED, Vector3((i - 5.5) * 1.15, 0, 0), 180.0, moves[i][0], moves[i][1], "")
	_camera(Vector3(0, 1.0, 11.0), Vector3(0, 1.0, 0), 40.0)


## Three big fighters, close and low: the sheriff in front, the ape and the chef behind.
func _trio() -> void:
	_fighter("ape", BLUE, Vector3(-1.05, 0, -0.9), 195.0, "victory", 1.4, "")
	_fighter("chef", BLUE, Vector3(1.0, 0, -0.8), 160.0, "crouchgun", 0.3, "machete")
	_fighter("sheriff", RED, Vector3(0.0, 0, 0.15), 175.0, "victory", 0.6, "sheriff")
	_camera(Vector3(0.0, 0.45, 3.3), Vector3(0, 1.35, -0.3), 48.0)


## One fighter, low and close: the solo hero cover.
func _hero() -> void:
	var parts := who.split(":")   # id:move:time:gun:face
	_fighter(parts[0], RED, Vector3.ZERO, float(parts[4]) if parts.size() > 4 else 160.0,
		parts[1] if parts.size() > 1 else "idle", float(parts[2]) if parts.size() > 2 else 0.5,
		parts[3] if parts.size() > 3 else "")
	_camera(Vector3(0.6, 0.35, 2.9), Vector3(0, 1.25, 0), 45.0)


## Transparent background: warm key, cold rim, soft fill. For laying over a backdrop.
func _studio() -> void:
	get_viewport().transparent_bg = true
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.42, 0.38)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	RenderingServer.set_default_clear_color(Color(0, 0, 0, 0))
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-30, 25, 0)
	key.light_color = Color(1.0, 0.72, 0.48)
	key.light_energy = 1.5
	key.shadow_enabled = true
	add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-15, 200, 0)
	rim.light_color = Color(1.0, 0.5, 0.2)
	rim.light_energy = 2.2
	add_child(rim)
	var rim2 := DirectionalLight3D.new()
	rim2.rotation_degrees = Vector3(-20, 140, 0)
	rim2.light_color = Color(0.5, 0.65, 1.0)
	rim2.light_energy = 1.2
	add_child(rim2)


func _light(pos: Vector3, col: Color, energy: float) -> void:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = col
	l.light_energy = energy
	l.omni_range = 12.0
	l.shadow_enabled = true
	stage.add_child(l)


## A dark stage: wet black ground, smoke, a fire glow behind and a cold rim light.
func _dark_stage() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.06, 0.035, 0.025)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.32, 0.25)
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.1
	env.glow_enabled = true
	env.glow_intensity = 1.2
	env.glow_bloom = 0.15
	env.ssao_enabled = true
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.012
	env.volumetric_fog_albedo = Color(0.9, 0.75, 0.6)
	env.volumetric_fog_emission = Color(0.08, 0.03, 0.01)
	env.volumetric_fog_emission_energy = 1.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var floor := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	floor.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.08, 0.07, 0.065)
	fm.roughness = 0.85
	fm.metallic = 0.0
	floor.material_override = fm
	add_child(floor)
	# Fire light from behind (the burning skyline), warm key from the side, cold rim.
	for x in [-9.0, -3.0, 3.0, 9.0]:
		var f := OmniLight3D.new()
		f.position = Vector3(x, 3.0, -16.0)
		f.light_color = Color(1.0, 0.45, 0.12)
		f.light_energy = 5.0
		f.omni_range = 22.0
		f.light_volumetric_fog_energy = 3.0
		add_child(f)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-18, 150, 0)
	key.light_color = Color(1.0, 0.62, 0.35)
	key.light_energy = 1.6
	key.shadow_enabled = true
	add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-25, -20, 0)
	rim.light_color = Color(0.55, 0.7, 1.0)
	rim.light_energy = 0.7
	add_child(rim)
	# A wall of glowing embers far behind.
	var wall := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(70, 14)
	wall.mesh = qm
	wall.position = Vector3(0, 5, -26)
	var wm := StandardMaterial3D.new()
	wm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 0.55, 0.15))
	grad.set_color(1, Color(0.08, 0.03, 0.02))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_from = Vector2(0.5, 1.0)
	gt.fill_to = Vector2(0.5, 0.0)
	wm.albedo_texture = gt
	wm.emission_enabled = true
	wm.emission_texture = gt
	wm.emission_energy_multiplier = 2.0
	wall.material_override = wm
	add_child(wall)
