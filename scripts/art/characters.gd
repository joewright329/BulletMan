extends RefCounted
## BulletMan's 10 playable characters, built from low-poly shapes and tiny pixel
## textures drawn in code (all original). Each model stands on its feet at the
## origin, faces -Z, is about 1.8 m tall, and has named parts for animation:
## Hips, Torso, Head, ArmL, ArmR (pivot at shoulder), LegL, LegR (pivot at hip).
## `accent` is the player's colour, used on one bold part (scarf, tie, etc.).
##
##   var Chars = preload("res://scripts/art/characters.gd")
##   add_child(Chars.build("sheriff", Color.RED))

const IDS := ["chef", "sheriff", "fish", "ape", "businessman", "skeleton", "alien", "chicken", "hitari", "wizard"]
const NAMES := {
	"chef": "Chef", "sheriff": "Sheriff Joe", "fish": "Fish Person", "ape": "Ape",
	"businessman": "Businessman", "skeleton": "Skeleton", "alien": "Fat Alien",
	"chicken": "Dr Chicken", "hitari": "Hitari-san", "wizard": "Wizard",
}

# ---------------------------------------------------------------- materials

static var _cache := {}


static func _mat(key, col := Color.WHITE, tex: Texture2D = null) -> StandardMaterial3D:
	var k := str(key) + str(col)
	if _cache.has(k):
		return _cache[k]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.9
	if tex:
		m.albedo_texture = tex
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	_cache[k] = m
	return m


static func _tex(size: int, painter: Callable) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			img.set_pixel(x, y, painter.call(x, y))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _noise_tex(a: Color, b: Color, amount: float, seed: int) -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	return _tex(16, func(_x, _y): return a.lerp(b, rng.randf() * amount))


static func _checks(a: Color, b: Color) -> ImageTexture:
	return _tex(8, func(x, y): return a if (x / 2 + y / 2) % 2 == 0 else b)


static func _pinstripe(a: Color, b: Color) -> ImageTexture:
	return _tex(8, func(x, _y): return b if x % 4 == 0 else a)


static func _scales(a: Color, b: Color) -> ImageTexture:
	return _tex(8, func(x, y): return b if (x + (y / 2) * 2) % 4 == 0 or y % 2 == 0 and x % 4 == 2 else a)


## A tiny pixel face: list of [x, y, w, h, colour] rectangles on a skin colour.
static func _face(skin: Color, rects: Array, size := 16) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(skin)
	for r in rects:
		img.fill_rect(Rect2i(r[0], r[1], r[2], r[3]), r[4])
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

# ---------------------------------------------------------------- shapes


static func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = size
	return _add(parent, m, pos, mat, rot)


static func _cyl(parent: Node3D, r_top: float, r_bot: float, h: float, pos: Vector3, mat: Material, rot := Vector3.ZERO, sides := 8) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.top_radius = r_top
	m.bottom_radius = r_bot
	m.height = h
	m.radial_segments = sides
	m.rings = 1
	return _add(parent, m, pos, mat, rot)


static func _ball(parent: Node3D, r: float, pos: Vector3, mat: Material, scale := Vector3.ONE, segs := 10) -> MeshInstance3D:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2
	m.radial_segments = segs
	m.rings = segs / 2
	var mi := _add(parent, m, pos, mat)
	mi.scale = scale
	return mi


static func _prism(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var m := PrismMesh.new()
	m.size = size
	return _add(parent, m, pos, mat, rot)


## A face decal: a quad just in front of a head, facing -Z.
static func _decal(parent: Node3D, size: Vector2, pos: Vector3, tex: Texture2D) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = size
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	m.roughness = 0.9
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	return _add(parent, q, pos, m, Vector3(0, 180, 0))


static func _add(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot
	mi.material_override = mat
	parent.add_child(mi)
	return mi


static func _pivot(parent: Node3D, name: String, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = name
	n.position = pos
	parent.add_child(n)
	return n

# ---------------------------------------------------------------- body plan

## Builds the shared skeleton of pivots. Proportions vary per character.
## Returns a dict of pivots: root, hips, torso, head, arm_l, arm_r, leg_l, leg_r.
static func _rig(root: Node3D, hip_h: float, shoulder_h: float, shoulder_w: float, hip_w: float, neck_h: float) -> Dictionary:
	var hips := _pivot(root, "Hips", Vector3(0, hip_h, 0))
	var torso := _pivot(hips, "Torso", Vector3.ZERO)
	var head := _pivot(torso, "Head", Vector3(0, neck_h - hip_h, 0))
	var arm_l := _pivot(torso, "ArmL", Vector3(-shoulder_w, shoulder_h - hip_h, 0))
	var arm_r := _pivot(torso, "ArmR", Vector3(shoulder_w, shoulder_h - hip_h, 0))
	var leg_l := _pivot(hips, "LegL", Vector3(-hip_w, 0, 0))
	var leg_r := _pivot(hips, "LegR", Vector3(hip_w, 0, 0))
	return {"root": root, "hips": hips, "torso": torso, "head": head, "arm_l": arm_l,
		"arm_r": arm_r, "leg_l": leg_l, "leg_r": leg_r}


## Simple limb: upper+lower as one tapered box, plus a hand or foot.
static func _arms(r: Dictionary, len: float, thick: float, sleeve: Material, hand: Material, hand_size := 0.11) -> void:
	for side in ["arm_l", "arm_r"]:
		var p: Node3D = r[side]
		_box(p, Vector3(thick, len, thick), Vector3(0, -len / 2, 0), sleeve)
		_box(p, Vector3(hand_size, hand_size, hand_size), Vector3(0, -len - hand_size / 2, 0), hand)


static func _legs(r: Dictionary, len: float, thick: float, trouser: Material, shoe: Material, shoe_len := 0.26) -> void:
	for side in ["leg_l", "leg_r"]:
		var p: Node3D = r[side]
		_box(p, Vector3(thick, len - 0.1, thick), Vector3(0, -(len - 0.1) / 2, 0), trouser)
		_box(p, Vector3(thick + 0.02, 0.1, shoe_len), Vector3(0, -len + 0.05, -0.04), shoe)

# ---------------------------------------------------------------- characters


static func build(id: String, accent: Color) -> Node3D:
	if ResourceLoader.exists(MESHY_DIR + id + ".glb"):
		return build_meshy(id, accent)
	return build_blocky(id, accent)


# ---------------------------------------------------------------- Meshy models
# Sculpted, textured and rigged in Meshy (assets/characters/<id>.glb). Moves
# come from Meshy's animation library, one skeleton-only file per move:
# assets/characters/anims/<id>_<move>.glb (see MOVES / LOOPS).
# Root faces -Z like the blocky models; feet at the origin. The model's
# AnimationPlayer gets library "m" with every move found; the skeleton is meta "skeleton".
# The player's colour is a cloth band round each upper arm, drawn by shaders/fighter.gdshader.

const MESHY_DIR := "res://assets/characters/"
const MOVES := ["idle", "walk", "back", "strafe", "run", "sprint", "crouch", "crouchgun", "jump",
	"throw", "melee", "reload", "hit", "hit2", "headhit", "headhit2", "die1", "die2", "die3", "laugh", "dance", "flaggrab", "fistpump", "victory", "wave", "shrug", "bow",
	"runfl", "runfr", "runbl", "runbr", "slide", "slide_r"]
const LOOPS := ["idle", "walk", "back", "strafe", "run", "sprint", "crouch", "crouchgun", "laugh", "dance",
	"runfl", "runfr", "runbl", "runbr"]
static var _anims := {}
## The plain materials the clip files carry. Nothing draws them, but letting go of the last
## one throws its shader away, and the next clip then has to build it again: about a second
## each, for every clip. Holding one of each kind keeps loading quick.
static var _clip_mats := {}


static func _clip(id: String, kind: String) -> Animation:
	var key := id + kind
	if _anims.has(key):
		return _anims[key]
	var a: Animation = null
	var path := MESHY_DIR + "anims/%s_%s.glb" % [id, kind]
	if ResourceLoader.exists(path):
		var inst: Node = (load(path) as PackedScene).instantiate()
		var ap: AnimationPlayer = inst.find_child("AnimationPlayer", true, false)
		if ap and ap.get_animation_list().size() > 0:
			a = ap.get_animation(ap.get_animation_list()[0]).duplicate()
			var looped := kind in LOOPS
			a.loop_mode = Animation.LOOP_LINEAR if looped else Animation.LOOP_NONE
			# Keep looping moves in place: drop sideways/forward drift of the hips.
			for t in (a.get_track_count() if (looped or kind.begins_with("slide")) else 0):
				if a.track_get_type(t) == Animation.TYPE_POSITION_3D and str(a.track_get_path(t)).ends_with(":Hips"):
					var first: Vector3 = a.track_get_key_value(t, 0)
					for k in a.track_get_key_count(t):
						var v: Vector3 = a.track_get_key_value(t, k)
						a.track_set_key_value(t, k, Vector3(first.x, v.y, first.z))
		_keep_mats(inst)
		inst.free()
	_anims[key] = a
	return a


static func _keep_mats(inst: Node) -> void:
	for n in inst.find_children("*", "MeshInstance3D", true, false):
		var mesh := (n as MeshInstance3D).mesh
		for i in mesh.get_surface_count() if mesh else 0:
			var mat := mesh.surface_get_material(i) as BaseMaterial3D
			if mat:
				_clip_mats[[mat.cull_mode, mat.transparency, mat.albedo_texture != null, mat.normal_texture != null,
						mat.metallic_texture != null, mat.roughness_texture != null, mat.emission_enabled]] = mat


## The left-strafe clip mirrored into a right strafe: left and right bone
## tracks swap, rotations mirror across the body's centre plane (X), and the
## hips' sideways movement flips. Meshy rigs mirror their bone axes like this.
static func _mirrored(src: Animation) -> Animation:
	var a := src.duplicate() as Animation
	for t in a.get_track_count():
		var path := str(a.track_get_path(t))
		var bone := path.get_slice(":", 1)
		var other := bone
		if bone.begins_with("Left"):
			other = "Right" + bone.substr(4)
		elif bone.begins_with("Right"):
			other = "Left" + bone.substr(5)
		if other != bone:
			a.track_set_path(t, NodePath(path.get_slice(":", 0) + ":" + other))
		for k in a.track_get_key_count(t):
			var v = a.track_get_key_value(t, k)
			match a.track_get_type(t):
				Animation.TYPE_ROTATION_3D:
					var q: Quaternion = v
					a.track_set_key_value(t, k, Quaternion(q.x, -q.y, -q.z, q.w))
				Animation.TYPE_POSITION_3D:
					var p: Vector3 = v
					a.track_set_key_value(t, k, Vector3(-p.x, p.y, p.z))
	return a


static func build_meshy(id: String, accent: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "Character_" + id
	var m: Node3D = (load(MESHY_DIR + id + ".glb") as PackedScene).instantiate()
	m.rotation.y = PI   # Meshy models face +Z
	root.add_child(m)
	var sk: Skeleton3D = m.find_child("Skeleton3D", true, false)
	root.set_meta("skeleton", sk)
	root.set_meta("meshy", true)
	_surface(id, m, accent)
	# A plain "Head" marker at head height, for menus that frame the face.
	if sk and sk.find_bone("Head") >= 0:
		var mark := Node3D.new()
		mark.name = "Head"
		var hb := sk.find_bone("Head")
		var y := (sk.transform * sk.get_bone_global_rest(hb)).origin.y
		var arm: Node3D = sk.get_parent() as Node3D
		if arm:
			y = (arm.transform * sk.transform * sk.get_bone_global_rest(hb)).origin.y
		mark.position = Vector3(0, y + 0.02, 0)
		root.add_child(mark)
	var ap: AnimationPlayer = m.find_child("AnimationPlayer", true, false)
	if ap:
		var lib := AnimationLibrary.new()
		for kind in MOVES:
			var a := _clip(id, kind)
			if a:
				lib.add_animation(kind, a)
		if lib.has_animation("strafe"):
			var key := id + "strafe_r"
			if not _anims.has(key):
				_anims[key] = _mirrored(lib.get_animation("strafe"))
			lib.add_animation("strafe_r", _anims[key])
		ap.add_animation_library("m", lib)
		root.set_meta("anim", ap)
	return root


## The fighters' surface: shaders/fighter.gdshader with the model's own textures and a
## baked map of what each part is made of (tools/fighter_masks.py). One material per
## fighter and team colour, shared; player_look.gd gives each player their own copy.
const FIGHTER := preload("res://shaders/fighter.gdshader")
static var _surfaces := {}


static func _surface(id: String, m: Node, accent: Color) -> void:
	var mask_path := MESHY_DIR + "masks/%s_mask.png" % id
	if not ResourceLoader.exists(mask_path):
		return
	for n in m.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for i in mi.mesh.get_surface_count() if mi.mesh else 0:
			var key := "%s/%s/%d/%s" % [id, mi.name, i, accent.to_html()]
			if not _surfaces.has(key):
				var src := mi.mesh.surface_get_material(i) as BaseMaterial3D
				if src == null:
					continue
				var mat := ShaderMaterial.new()
				mat.shader = FIGHTER
				mat.set_shader_parameter("albedo_tex", src.albedo_texture)
				mat.set_shader_parameter("normal_tex", src.normal_texture)
				mat.set_shader_parameter("mask_tex", load(mask_path))
				mat.set_shader_parameter("team", accent)
				_surfaces[key] = mat
			mi.set_surface_override_material(i, _surfaces[key])


## Sets one of the fighter shader's values on a model that has its own material copies.
static func set_look(root: Node, param: StringName, value: Variant) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for i in mi.get_surface_override_material_count():
			var mat := mi.get_surface_override_material(i) as ShaderMaterial
			if mat and mat.shader == FIGHTER:
				mat.set_shader_parameter(param, value)


static func build_blocky(id: String, accent: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "Character_" + id
	var acc := _mat("accent", accent)
	match id:
		"chef": _chef(root, acc)
		"sheriff": _sheriff(root, acc)
		"fish": _fish(root, acc)
		"ape": _ape(root, acc)
		"businessman": _businessman(root, acc)
		"skeleton": _skeleton(root, acc)
		"alien": _alien(root, acc)
		"chicken": _chicken(root, acc)
		"hitari": _hitari(root, acc)
		"wizard": _wizard(root, acc)
		_: _businessman(root, acc)
	return root


static func _chef(root: Node3D, acc: Material) -> void:
	var skin := Color("d9a27c")
	var white := _mat("chefwhite", Color.WHITE, _noise_tex(Color("d8d5ca"), Color("b8b4a4"), 1.0, 31))
	var r := _rig(root, 0.9, 1.4, 0.29, 0.11, 1.5)
	# Round belly in a white double-breasted jacket.
	_ball(r.torso, 0.3, Vector3(0, 0.22, -0.02), white, Vector3(1.0, 1.15, 0.85))
	_box(r.torso, Vector3(0.48, 0.3, 0.3), Vector3(0, 0.45, 0), white)
	for i in 3:
		for s in [-0.08, 0.08]:
			_box(r.torso, Vector3(0.03, 0.03, 0.02), Vector3(s, 0.48 - i * 0.12, -0.27), _mat("btn", Color("3a3a3a")))
	_box(r.torso, Vector3(0.38, 0.08, 0.32), Vector3(0, 0.56, -0.01), acc)  # neckerchief
	_prism(r.torso, Vector3(0.16, 0.14, 0.02), Vector3(0, 0.47, -0.175), acc, Vector3(0, 0, 180))
	_arms(r, 0.55, 0.13, white, _mat("skin_chef", skin))
	_legs(r, 0.9, 0.16, _mat("checks", Color.WHITE, _checks(Color("2b2b2b"), Color("dcdcd0"))), _mat("shoe_blk", Color("1e1e1e")))
	var head := _box(r.head, Vector3(0.3, 0.32, 0.3), Vector3(0, 0.16, 0), _mat("skin_chef", skin))
	_decal(r.head, Vector2(0.3, 0.32), Vector3(0, 0.16, -0.152), _face(skin, [
		[3, 5, 3, 2, Color.BLACK], [10, 5, 3, 2, Color.BLACK],       # eyes
		[2, 9, 12, 2, Color("4a2a18")], [1, 10, 2, 2, Color("4a2a18")], [13, 10, 2, 2, Color("4a2a18")],  # curly moustache
		[6, 12, 4, 1, Color("7a3a2a")]]))
	# Tall puffy chef's hat.
	_cyl(r.head, 0.17, 0.16, 0.26, Vector3(0, 0.45, 0), white)
	_ball(r.head, 0.2, Vector3(0, 0.6, 0), white, Vector3(1.05, 0.7, 1.05))


static func _sheriff(root: Node3D, acc: Material) -> void:
	var skin := Color("c98d64")
	var shirt := _mat("shirt_sher", Color.WHITE, _noise_tex(Color("b9a27a"), Color("a08a64"), 1.0, 41))
	var vest := _mat("vest", Color.WHITE, _noise_tex(Color("6b4528"), Color("53351f"), 1.0, 42))
	var r := _rig(root, 0.95, 1.45, 0.27, 0.11, 1.52)
	_box(r.torso, Vector3(0.44, 0.55, 0.26), Vector3(0, 0.25, 0), shirt)
	_box(r.torso, Vector3(0.46, 0.45, 0.28), Vector3(0, 0.27, 0), vest)
	_box(r.torso, Vector3(0.48, 0.08, 0.3), Vector3(0, 0.0, 0), _mat("belt", Color("2e1f14")))
	_box(r.torso, Vector3(0.1, 0.07, 0.02), Vector3(0, 0.0, -0.16), _mat("gold", Color("d8b040")))
	_prism(r.torso, Vector3(0.09, 0.09, 0.02), Vector3(-0.12, 0.38, -0.15), _mat("gold", Color("d8b040")))  # star badge
	_box(r.torso, Vector3(0.3, 0.07, 0.26), Vector3(0, 0.55, -0.01), acc)  # bandana
	_arms(r, 0.55, 0.12, shirt, _mat("skin_sher", skin))
	_legs(r, 0.95, 0.15, _mat("jeans", Color.WHITE, _noise_tex(Color("4a5568"), Color("3a4252"), 1.0, 43)), _mat("boots", Color("4a2c18")), 0.3)
	_box(r.head, Vector3(0.28, 0.3, 0.28), Vector3(0, 0.15, 0), _mat("skin_sher", skin))
	_decal(r.head, Vector2(0.28, 0.3), Vector3(0, 0.15, -0.142), _face(skin, [
		[3, 6, 3, 1, Color.BLACK], [10, 6, 3, 1, Color.BLACK],       # squinting eyes
		[3, 4, 3, 1, Color("5a3a22")], [10, 4, 3, 1, Color("5a3a22")],  # brows
		[3, 10, 10, 2, Color("8a8070")], [3, 12, 2, 2, Color("8a8070")], [11, 12, 2, 2, Color("8a8070")]]))  # horseshoe moustache
	# Wide-brimmed hat.
	var hat := _mat("hat", Color.WHITE, _noise_tex(Color("8a6a44"), Color("715434"), 1.0, 44))
	_cyl(r.head, 0.38, 0.38, 0.03, Vector3(0, 0.31, 0), hat, Vector3.ZERO, 10)
	_cyl(r.head, 0.13, 0.17, 0.17, Vector3(0, 0.4, 0), hat)
	_cyl(r.head, 0.172, 0.172, 0.04, Vector3(0, 0.345, 0), _mat("hatband", Color("2e1f14")))


static func _fish(root: Node3D, acc: Material) -> void:
	var scales := _mat("scales", Color.WHITE, _scales(Color("3f8f86"), Color("2c6b67")))
	var belly := _mat("belly", Color("cfd8b0"))
	var fin := _mat("fin", Color("e07a3a"))
	var r := _rig(root, 0.88, 1.32, 0.27, 0.12, 1.36)
	_box(r.torso, Vector3(0.44, 0.52, 0.3), Vector3(0, 0.22, 0), scales)
	_box(r.torso, Vector3(0.3, 0.42, 0.02), Vector3(0, 0.2, -0.155), belly)
	_prism(r.torso, Vector3(0.04, 0.3, 0.35), Vector3(0, 0.35, 0.22), fin, Vector3(0, 90, 0))  # dorsal fin
	_box(r.torso, Vector3(0.46, 0.08, 0.32), Vector3(0, -0.02, 0), acc)  # swim-shorts waistband
	_arms(r, 0.5, 0.11, scales, scales)
	for side in ["arm_l", "arm_r"]:
		_prism(r[side], Vector3(0.03, 0.14, 0.12), Vector3(0, -0.25, 0.08), fin)  # arm fins
	_legs(r, 0.88, 0.15, scales, _mat("flipper", Color("e07a3a")), 0.38)
	# Big fish head, wider than tall, mouth at the front, eyes on the sides.
	_ball(r.head, 0.24, Vector3(0, 0.18, -0.04), scales, Vector3(1.1, 0.95, 1.3))
	_box(r.head, Vector3(0.24, 0.06, 0.05), Vector3(0, 0.08, -0.33), _mat("lips", Color("b8606a")))
	for s in [-1, 1]:
		_ball(r.head, 0.07, Vector3(s * 0.24, 0.26, -0.1), _mat("eyewhite", Color("f2f0d8")), Vector3.ONE, 8)
		_ball(r.head, 0.035, Vector3(s * 0.29, 0.27, -0.13), _mat("pupil", Color.BLACK), Vector3.ONE, 6)
		_prism(r.head, Vector3(0.02, 0.12, 0.14), Vector3(s * 0.27, 0.12, 0.08), fin, Vector3(0, 0, s * 20))  # gills/fins


static func _ape(root: Node3D, acc: Material) -> void:
	var fur := _mat("fur", Color.WHITE, _noise_tex(Color("3b2b22"), Color("241812"), 1.0, 51))
	var face_col := Color("8b6b55")
	var skin := _mat("apeskin", face_col)
	var r := _rig(root, 0.78, 1.38, 0.38, 0.15, 1.44)
	# Big hunched chest and shoulders.
	_box(r.torso, Vector3(0.62, 0.6, 0.42), Vector3(0, 0.32, 0.03), fur, Vector3(-10, 0, 0))
	_box(r.torso, Vector3(0.36, 0.34, 0.02), Vector3(0, 0.33, -0.19), skin, Vector3(-10, 0, 0))
	_box(r.torso, Vector3(0.5, 0.25, 0.36), Vector3(0, 0.0, 0), fur)
	_box(r.torso, Vector3(0.52, 0.07, 0.38), Vector3(0, -0.03, 0), acc)  # belt
	_arms(r, 0.78, 0.17, fur, skin, 0.16)  # long arms
	_legs(r, 0.78, 0.18, fur, skin, 0.3)
	_box(r.head, Vector3(0.32, 0.3, 0.3), Vector3(0, 0.12, -0.04), fur)
	_box(r.head, Vector3(0.36, 0.07, 0.12), Vector3(0, 0.2, -0.16), fur)  # heavy brow
	_box(r.head, Vector3(0.24, 0.14, 0.1), Vector3(0, 0.04, -0.21), skin)  # muzzle
	_decal(r.head, Vector2(0.24, 0.14), Vector3(0, 0.04, -0.262), _face(face_col, [
		[4, 4, 2, 2, Color("2a1a12")], [10, 4, 2, 2, Color("2a1a12")],  # nostrils
		[3, 11, 10, 1, Color("2a1a12")]]))
	_decal(r.head, Vector2(0.24, 0.06), Vector3(0, 0.15, -0.192), _face(face_col, [
		[2, 4, 4, 8, Color.BLACK], [10, 4, 4, 8, Color.BLACK]]))  # eyes under the brow


static func _businessman(root: Node3D, acc: Material) -> void:
	var skin := Color("e0b28e")
	var suit := _mat("suit", Color.WHITE, _pinstripe(Color("3a3f4a"), Color("4c525e")))
	var r := _rig(root, 0.92, 1.45, 0.26, 0.1, 1.53)
	_box(r.torso, Vector3(0.44, 0.58, 0.25), Vector3(0, 0.26, 0), suit)
	_prism(r.torso, Vector3(0.16, 0.3, 0.02), Vector3(0, 0.42, -0.13), _mat("shirtw", Color("f0f0ea")), Vector3(0, 0, 180))  # shirt V
	_box(r.torso, Vector3(0.06, 0.32, 0.02), Vector3(0, 0.36, -0.145), acc)  # tie
	_box(r.torso, Vector3(0.09, 0.06, 0.025), Vector3(0, 0.53, -0.145), acc)  # knot
	_arms(r, 0.56, 0.12, suit, _mat("skin_bm", skin))
	_legs(r, 0.92, 0.15, suit, _mat("shoe_shiny", Color("151515")))
	_box(r.head, Vector3(0.27, 0.31, 0.28), Vector3(0, 0.15, 0), _mat("skin_bm", skin))
	_box(r.head, Vector3(0.29, 0.08, 0.3), Vector3(0, 0.31, 0.01), _mat("hair_slick", Color("1d1a18")))
	_decal(r.head, Vector2(0.27, 0.31), Vector3(0, 0.15, -0.142), _face(skin, [
		[2, 5, 5, 3, Color("222222")], [9, 5, 5, 3, Color("222222")], [7, 6, 2, 1, Color("222222")],  # glasses
		[3, 6, 3, 1, Color("88aacc")], [10, 6, 3, 1, Color("88aacc")],
		[5, 12, 6, 1, Color("8a4a3a")]]))  # thin smile
	# Briefcase on the hip (decoration).
	_box(r.hips, Vector3(0.06, 0.28, 0.36), Vector3(0.3, -0.05, 0.12), _mat("brief", Color("5a3820")))


static func _skeleton(root: Node3D, acc: Material) -> void:
	var bone := _mat("bone", Color.WHITE, _noise_tex(Color("d8cfb4"), Color("aea384"), 1.0, 61))
	var dark := _mat("socket", Color("161210"))
	var r := _rig(root, 0.95, 1.45, 0.24, 0.1, 1.52)
	_cyl(r.torso, 0.04, 0.04, 0.5, Vector3(0, 0.25, 0.07), bone)  # spine
	for i in 4:  # ribs
		var w := 0.36 - i * 0.04
		_box(r.torso, Vector3(w, 0.04, 0.2), Vector3(0, 0.44 - i * 0.08, 0), bone)
	_box(r.torso, Vector3(0.46, 0.05, 0.12), Vector3(0, 0.5, 0.02), bone)  # collarbones
	_box(r.torso, Vector3(0.3, 0.12, 0.16), Vector3(0, 0.0, 0), bone)  # pelvis
	_box(r.torso, Vector3(0.3, 0.12, 0.02), Vector3(0, 0.56, -0.08), acc)  # tattered scarf
	_box(r.torso, Vector3(0.08, 0.24, 0.02), Vector3(0.1, 0.42, -0.1), acc, Vector3(0, 0, 10))
	_arms(r, 0.56, 0.05, bone, bone, 0.09)
	_legs(r, 0.95, 0.06, bone, bone, 0.2)
	_ball(r.head, 0.15, Vector3(0, 0.16, 0), bone, Vector3(1, 1.05, 1.1), 10)
	_box(r.head, Vector3(0.16, 0.07, 0.12), Vector3(0, 0.03, -0.07), bone)  # jaw
	for s in [-1, 1]:
		_ball(r.head, 0.045, Vector3(s * 0.06, 0.18, -0.135), dark, Vector3(1, 1, 0.5), 6)
	_box(r.head, Vector3(0.025, 0.04, 0.02), Vector3(0, 0.11, -0.16), dark)  # nose hole
	_box(r.head, Vector3(0.11, 0.015, 0.02), Vector3(0, 0.055, -0.135), dark)  # teeth line


static func _alien(root: Node3D, acc: Material) -> void:
	# Glossy black skin: the sheen keeps the shape readable, and pale rims make the
	# huge black eyes stand out against it.
	var skin := _mat("alien_blk", Color.WHITE, _noise_tex(Color("1c1c22"), Color("121216"), 1.0, 71))
	skin.roughness = 0.25
	skin.metallic_specular = 0.8
	var belly := _mat("alienbelly_blk", Color("2c2c34"))
	belly.roughness = 0.3
	# Cold, glowing blue eyes (Joe).
	var eye := _mat("aeye_blue", Color("1a6cff"))
	eye.roughness = 0.05
	eye.metallic_specular = 1.0
	eye.emission_enabled = true
	eye.emission = Color("2a7dff")
	eye.emission_energy_multiplier = 2.2
	var r := _rig(root, 0.45, 1.2, 0.42, 0.16, 1.4)
	# One big round blob body.
	_ball(r.torso, 0.48, Vector3(0, 0.42, 0), skin, Vector3(1.0, 1.0, 0.92), 12)
	_ball(r.torso, 0.33, Vector3(0, 0.36, -0.2), belly, Vector3(1, 1, 0.6), 10)
	_cyl(r.torso, 0.49, 0.47, 0.08, Vector3(0, 0.12, 0), acc, Vector3.ZERO, 12)  # belt
	_arms(r, 0.4, 0.1, skin, skin, 0.12)
	_legs(r, 0.45, 0.17, skin, _mat("alienfoot_blk", Color("0a0a0c")), 0.28)
	# Long, swept-back skull with slanted black eyes, back-curving spines and a
	# too-wide grin full of little teeth: friendly-ish, and very much not.
	var rim := _mat("aeye_rim_dark", Color("06080e"))
	var tooth := _mat("atooth", Color("ece6d2"))
	var gum := _mat("agum", Color("3a0c18"))
	_ball(r.head, 0.2, Vector3(0, 0.13, 0.04), skin, Vector3(1.05, 0.95, 1.35), 10)
	_ball(r.head, 0.12, Vector3(0, 0.2, 0.2), skin, Vector3(0.9, 0.8, 1.3), 8)   # back of the skull
	for side in [-1, 1]:
		var tilt := Vector3(0, 0, side * 28)
		var rm := _add(r.head, _eye_mesh(0.08), Vector3(side * 0.095, 0.16, -0.17), rim, tilt)
		rm.scale = Vector3(1.6, 0.85, 0.6)
		var e := _add(r.head, _eye_mesh(0.072), Vector3(side * 0.095, 0.16, -0.185), eye, tilt)
		e.scale = Vector3(1.6, 0.8, 0.6)
		_ball(r.head, 0.016, Vector3(side * 0.08, 0.18, -0.215), _mat("aglint_ice", Color("d8f0ff")), Vector3.ONE, 4)
		# Spines sweeping back off the skull, longest at the top.
		for k in 3:
			var spine := _cyl(r.head, 0.0, 0.045 - k * 0.008, 0.42 - k * 0.09,
				Vector3(side * (0.06 + k * 0.06), 0.3 - k * 0.07, 0.2 + k * 0.03), skin,
				Vector3(-62 + k * 10, 0, -side * (14 + k * 18)), 6)
			spine.material_override = skin
	# Grin: dark gums, a row of small pointed teeth top and bottom.
	_box(r.head, Vector3(0.2, 0.045, 0.02), Vector3(0, 0.035, -0.235), gum)
	for t in 7:
		var x := -0.084 + t * 0.028
		_prism(r.head, Vector3(0.022, 0.03, 0.012), Vector3(x, 0.047, -0.247), tooth, Vector3(0, 0, 180))
		_prism(r.head, Vector3(0.018, 0.024, 0.012), Vector3(x + 0.014, 0.024, -0.247), tooth)


## An almond-shaped eye (a squashed ball), tilted by the caller.
static func _eye_mesh(r: float) -> Mesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 1.1
	m.radial_segments = 10
	m.rings = 5
	return m


static func _chicken(root: Node3D, acc: Material) -> void:
	var feathers := _mat("feather", Color.WHITE, _noise_tex(Color("e6e2d6"), Color("c8c2b0"), 1.0, 81))
	var coat := _mat("labcoat", Color.WHITE, _noise_tex(Color("d4dadc"), Color("b4bec2"), 0.6, 82))
	var yellow := _mat("beak", Color("e8a52a"))
	var r := _rig(root, 0.85, 1.38, 0.26, 0.11, 1.45)
	# Long lab coat over a round feathered chest.
	_box(r.torso, Vector3(0.46, 0.56, 0.3), Vector3(0, 0.25, 0.01), coat)
	_box(r.hips, Vector3(0.46, 0.4, 0.3), Vector3(0, -0.16, 0.01), coat)
	_prism(r.torso, Vector3(0.2, 0.35, 0.02), Vector3(0, 0.38, -0.155), feathers, Vector3(0, 0, 180))
	_box(r.torso, Vector3(0.08, 0.1, 0.02), Vector3(0.14, 0.32, -0.165), _mat("pocket", Color("9fb2ba")))
	_box(r.torso, Vector3(0.015, 0.12, 0.02), Vector3(0.12, 0.38, -0.17), acc)  # pen
	# Stethoscope in the player's colour.
	_box(r.torso, Vector3(0.03, 0.22, 0.02), Vector3(-0.09, 0.4, -0.165), acc)
	_ball(r.torso, 0.03, Vector3(-0.09, 0.28, -0.17), _mat("steel", Color("b0b4b8")), Vector3.ONE, 6)
	_arms(r, 0.52, 0.12, coat, feathers)
	for side in ["arm_l", "arm_r"]:
		_prism(r[side], Vector3(0.03, 0.18, 0.14), Vector3(0, -0.5, 0.05), feathers)  # wing tips
	# Skinny yellow legs with three-toed feet.
	for side in ["leg_l", "leg_r"]:
		var p: Node3D = r[side]
		_box(p, Vector3(0.05, 0.8, 0.05), Vector3(0, -0.42, 0), yellow)
		for t in [-30, 0, 30]:
			_box(p, Vector3(0.03, 0.03, 0.16), Vector3(0, -0.83, -0.06), yellow, Vector3(0, t, 0))
	# Head: round, beak, red comb and wattle, round spectacles.
	_ball(r.head, 0.17, Vector3(0, 0.18, 0), feathers, Vector3(1, 1.15, 1.1), 10)
	_prism(r.head, Vector3(0.09, 0.14, 0.06), Vector3(0, 0.15, -0.23), yellow, Vector3(-90, 0, 0))
	_box(r.head, Vector3(0.05, 0.08, 0.05), Vector3(0, 0.07, -0.17), _mat("wattle", Color("c92a2a")))
	for i in 3:
		_ball(r.head, 0.05, Vector3(0, 0.38 - i * 0.01, -0.06 + i * 0.07), _mat("comb", Color("d62e2e")), Vector3(0.6, 1, 1), 6)
	for s in [-1, 1]:
		_cyl(r.head, 0.05, 0.05, 0.015, Vector3(s * 0.07, 0.22, -0.18), _mat("glassrim", Color("2a2a2a")), Vector3(90, 0, 0), 8)
		_ball(r.head, 0.022, Vector3(s * 0.07, 0.22, -0.18), _mat("pupil", Color.BLACK), Vector3.ONE, 6)


## Hitari-san: an old train driver (Joe: train, not bus). Wiry and a little
## stooped, crisp navy railway uniform with brass buttons and shoulder boards,
## peaked driver's cap (band in the player's colour), white gloves, a pocket
## watch on a chain, a whistle on a cord, round glasses, white moustache and a
## calm, polite smile that lasts too long.
static func _hitari(root: Node3D, acc: Material) -> void:
	var skin := Color("d6a982")
	var navy := _mat("trainnavy", Color.WHITE, _noise_tex(Color("1f2a48"), Color("182038"), 1.0, 91))
	var brass := _mat("brass", Color("c9a040"))
	var glove := _mat("glove", Color("eeeee6"))
	var r := _rig(root, 0.9, 1.4, 0.25, 0.1, 1.47)
	# Jacket, slightly stooped: the upper chest sits a little forward.
	_box(r.torso, Vector3(0.42, 0.3, 0.25), Vector3(0, 0.12, 0), navy)
	_box(r.torso, Vector3(0.43, 0.3, 0.26), Vector3(0, 0.4, -0.04), navy, Vector3(-8, 0, 0))
	_box(r.hips, Vector3(0.43, 0.14, 0.26), Vector3(0, -0.04, 0), navy)  # jacket skirt
	for i in 4:
		_box(r.torso, Vector3(0.035, 0.035, 0.02), Vector3(0.06, 0.48 - i * 0.12, -0.17 + i * 0.012), brass)
	_box(r.torso, Vector3(0.2, 0.05, 0.02), Vector3(0, 0.58, -0.17), _mat("collar", Color("f0f0ea")))
	_box(r.torso, Vector3(0.09, 0.03, 0.02), Vector3(-0.12, 0.46, -0.17), brass)  # name badge
	# Shoulder boards with a brass stripe.
	for x in [-0.17, 0.17]:
		_box(r.torso, Vector3(0.15, 0.035, 0.22), Vector3(x * 1.12, 0.57, -0.03), navy)
		_box(r.torso, Vector3(0.152, 0.037, 0.035), Vector3(x * 1.12, 0.571, -0.1), brass)
		_box(r.torso, Vector3(0.152, 0.037, 0.035), Vector3(x * 1.12, 0.571, 0.04), brass)
	# Whistle on a white cord across the chest.
	_box(r.torso, Vector3(0.012, 0.22, 0.012), Vector3(0.1, 0.42, -0.168), glove, Vector3(0, 0, -25))
	_box(r.torso, Vector3(0.06, 0.025, 0.025), Vector3(0.15, 0.31, -0.175), _mat("steel", Color("b0b4b8")))
	# Pocket watch on a brass chain: he always knows exactly how late you are.
	_box(r.hips, Vector3(0.18, 0.012, 0.012), Vector3(0.12, 0.02, -0.135), brass, Vector3(0, 0, -12))
	_cyl(r.hips, 0.035, 0.035, 0.015, Vector3(0.22, -0.02, -0.135), brass, Vector3(90, 0, 0), 10)
	_arms(r, 0.54, 0.11, navy, glove, 0.1)
	for side in ["arm_l", "arm_r"]:   # brass cuff stripes
		_box(r[side], Vector3(0.115, 0.025, 0.115), Vector3(0, -0.47, 0), brass)
	_legs(r, 0.9, 0.14, navy, _mat("shoe_blk", Color("1e1e1e")))
	# Head a touch forward, as if leaning out of the cab to check the platform.
	_box(r.head, Vector3(0.26, 0.29, 0.27), Vector3(0, 0.15, -0.04), _mat("skin_hitari", skin))
	_box(r.head, Vector3(0.275, 0.08, 0.2), Vector3(0, 0.2, -0.02), _mat("whitehair", Color("e8e6e0")))  # short white sides
	_decal(r.head, Vector2(0.26, 0.29), Vector3(0, 0.15, -0.177), _face(skin, [
		[2, 5, 5, 4, Color("2a2a2a")], [9, 5, 5, 4, Color("2a2a2a")], [7, 6, 2, 1, Color("2a2a2a")],  # round glasses
		[3, 6, 3, 2, Color("dfe6ea")], [10, 6, 3, 2, Color("dfe6ea")],   # glare: you never quite see his eyes
		[3, 4, 3, 1, Color("e8e6e0")], [10, 4, 3, 1, Color("e8e6e0")],   # white brows
		[3, 10, 10, 2, Color("c8c6c0")], [3, 11, 2, 1, Color("c8c6c0")], [11, 11, 2, 1, Color("c8c6c0")],  # trim white moustache
		[4, 12, 1, 1, Color("6a3a2a")], [5, 13, 6, 1, Color("6a3a2a")], [11, 12, 1, 1, Color("6a3a2a")]]))  # serene smile
	# Peaked driver's cap: navy crown, the player's colour on the band, black peak,
	# brass winged-wheel railway badge.
	_cyl(r.head, 0.18, 0.15, 0.09, Vector3(0, 0.375, -0.04), navy, Vector3.ZERO, 10)
	_cyl(r.head, 0.158, 0.158, 0.05, Vector3(0, 0.31, -0.04), acc, Vector3.ZERO, 10)
	_box(r.head, Vector3(0.24, 0.02, 0.12), Vector3(0, 0.29, -0.22), _mat("peak", Color("101010")), Vector3(-12, 0, 0))
	_cyl(r.head, 0.022, 0.022, 0.02, Vector3(0, 0.38, -0.2), brass, Vector3(90, 0, 0), 8)
	for x in [-0.045, 0.045]:
		_box(r.head, Vector3(0.05, 0.015, 0.02), Vector3(x, 0.385, -0.2), brass, Vector3(0, 0, -12 if x < 0 else 12))


## Wizard: tall, thin and very old. Long purple robe with gold stars and moons,
## wide sleeves, a tall crooked hat (band in the player's colour), a long white
## beard tucked into a rope belt, curly-toed shoes, a glowing staff on his back,
## and eyes that glow just a little too bright.
static func _wizard(root: Node3D, acc: Material) -> void:
	var skin := Color("d8b294")
	var robe_tex := _tex(16, func(x, y):
		var base := Color("3b2266") if (x + y) % 7 != 0 else Color("34205c")
		if (x == 3 and y == 4) or (x == 11 and y == 10) or (x == 7 and y == 13):
			return Color("e6c44a")   # stars
		if (x == 12 and y == 3) or (x == 13 and y == 3) or (x == 12 and y == 4):
			return Color("d8dcec")   # little moon
		return base)
	var robe := _mat("wizrobe", Color.WHITE, robe_tex)
	var beard := _mat("wizbeard", Color.WHITE, _noise_tex(Color("eeece6"), Color("cfccc2"), 1.0, 101))
	var wood := _mat("wizwood", Color.WHITE, _noise_tex(Color("6a4a2a"), Color("4e3620"), 1.0, 102))
	var r := _rig(root, 0.95, 1.46, 0.24, 0.1, 1.54)
	# Robe: chest, then a long flared skirt to the ankles.
	_box(r.torso, Vector3(0.4, 0.56, 0.24), Vector3(0, 0.26, 0), robe)
	_cyl(r.hips, 0.24, 0.36, 0.82, Vector3(0, -0.43, 0), robe, Vector3.ZERO, 10)
	_cyl(r.torso, 0.215, 0.215, 0.05, Vector3(0, 0.0, 0), _mat("rope", Color("b89a5a")), Vector3.ZERO, 10)  # rope belt
	# Wide bell sleeves and thin old hands.
	for side in ["arm_l", "arm_r"]:
		var arm: Node3D = r[side]
		_box(arm, Vector3(0.1, 0.34, 0.1), Vector3(0, -0.17, 0), robe)
		_cyl(arm, 0.07, 0.13, 0.22, Vector3(0, -0.44, 0), robe, Vector3.ZERO, 8)
		_box(arm, Vector3(0.08, 0.1, 0.08), Vector3(0, -0.6, 0), _mat("skin_wiz", skin))
	# Only the curly-toed shoes peek out under the robe.
	for side in ["leg_l", "leg_r"]:
		var leg: Node3D = r[side]
		_box(leg, Vector3(0.12, 0.08, 0.26), Vector3(0, -0.91, -0.05), _mat("wizshoe", Color("5a2e6e")))
		_ball(leg, 0.04, Vector3(0, -0.86, -0.19), _mat("wizshoe", Color("5a2e6e")), Vector3.ONE, 6)
	# Face: long nose, glowing eyes, a twinkly grin that's a bit too pleased.
	_box(r.head, Vector3(0.25, 0.3, 0.26), Vector3(0, 0.15, 0), _mat("skin_wiz", skin))
	_decal(r.head, Vector2(0.25, 0.3), Vector3(0, 0.15, -0.132), _face(skin, [
		[3, 4, 4, 1, Color("eeece6")], [9, 4, 4, 1, Color("eeece6")],          # bushy white brows
		[4, 6, 2, 2, Color("ffe46a")], [10, 6, 2, 2, Color("ffe46a")],         # eyes, too bright
		[4, 11, 1, 1, Color("5a2a22")], [5, 12, 6, 1, Color("5a2a22")], [11, 11, 1, 1, Color("5a2a22")]]))
	var glow := _mat("wizglow", Color("ffe46a"))
	glow.emission_enabled = true
	glow.emission = Color("ffd84a")
	glow.emission_energy_multiplier = 1.6
	for sx in [-0.0625, 0.0625]:
		_box(r.head, Vector3(0.03, 0.03, 0.01), Vector3(sx, 0.2, -0.138), glow)
	_prism(r.head, Vector3(0.05, 0.09, 0.07), Vector3(0, 0.14, -0.16), _mat("skin_wiz", skin), Vector3(-90, 0, 0))  # nose
	# Long beard from the chin down past the belt.
	_prism(r.head, Vector3(0.24, 0.5, 0.08), Vector3(0, -0.2, -0.14), beard, Vector3(0, 0, 180))
	_box(r.head, Vector3(0.27, 0.06, 0.2), Vector3(0, 0.26, 0.04), beard)  # hair at the sides
	# Tall crooked hat: brim, team band, cone, and a tip that flops sideways.
	_cyl(r.head, 0.26, 0.26, 0.025, Vector3(0, 0.31, 0), robe, Vector3.ZERO, 12)
	_cyl(r.head, 0.155, 0.16, 0.06, Vector3(0, 0.35, 0), acc, Vector3.ZERO, 10)
	_cyl(r.head, 0.06, 0.15, 0.4, Vector3(0, 0.58, 0.01), robe, Vector3(-6, 0, 0), 10)
	_cyl(r.head, 0.0, 0.06, 0.24, Vector3(0.07, 0.83, 0.04), robe, Vector3(0, 0, -40), 8)
	_ball(r.head, 0.025, Vector3(0.15, 0.91, 0.04), _mat("gold", Color("d8b040")), Vector3.ONE, 6)
	# Gnarled staff with a glowing orb, slung across his back.
	_cyl(r.torso, 0.025, 0.03, 1.5, Vector3(0.05, 0.3, 0.16), wood, Vector3(0, 0, 16), 6)
	var orb := _mat("wizorb", Color("9ad6ff"))
	orb.emission_enabled = true
	orb.emission = Color("6ab8ff")
	orb.emission_energy_multiplier = 2.0
	_ball(r.torso, 0.06, Vector3(-0.16, 1.03, 0.16), orb, Vector3.ONE, 8)
