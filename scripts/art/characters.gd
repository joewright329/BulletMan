extends RefCounted
## BulletMan's 8 playable characters, built from low-poly shapes and tiny pixel
## textures drawn in code (all original). FAIRNESS: every character uses the SAME
## base body (same height, width and limb sizes, matching the shared hit capsule),
## so nobody is easier or harder to hit. Costumes only add thin surface details
## and small headgear. Each model stands on its feet at the
## origin, faces -Z, is about 1.8 m tall, and has named parts for animation:
## Hips, Torso, Head, ArmL, ArmR (pivot at shoulder), LegL, LegR (pivot at hip).
## `accent` is the player's colour, used on one bold part (scarf, tie, etc.).
##
##   var Chars = preload("res://scripts/art/characters.gd")
##   add_child(Chars.build("sheriff", Color.RED))

const IDS := ["chef", "sheriff", "fish", "ape", "businessman", "skeleton", "alien", "chicken"]
const NAMES := {
	"chef": "The Chef", "sheriff": "The Sheriff", "fish": "The Fish Person", "ape": "The Ape",
	"businessman": "The Businessman", "skeleton": "The Skeleton", "alien": "Fat Alien",
	"chicken": "Dr Chicken",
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

# ---------------------------------------------------------------- shared body

## Shared body plan (metres). Fits the player capsule: radius 0.4, height 1.8.
const HIP_H := 0.9
const SHOULDER_H := 1.42
const SHOULDER_W := 0.29
const HIP_W := 0.11
const NECK_H := 1.5
const TORSO := Vector3(0.46, 0.6, 0.28)
const ARM_LEN := 0.55
const ARM_T := 0.13
const HAND := 0.11
const LEG_LEN := 0.9
const LEG_T := 0.16
const HEAD := Vector3(0.3, 0.32, 0.3)
const FRONT := -0.145  # torso front surface (z), for badges and decals


## Builds the shared body. skin keys: torso, arms, hands, legs, feet, head (materials).
## round_head: same size head but as a rounded shape (for fish, chicken, skull, alien).
## Returns the pivots: hips, torso, head, arm_l, arm_r, leg_l, leg_r.
static func _body(root: Node3D, skin: Dictionary, round_head := false) -> Dictionary:
	var hips := _pivot(root, "Hips", Vector3(0, HIP_H, 0))
	var torso := _pivot(hips, "Torso", Vector3.ZERO)
	var head := _pivot(torso, "Head", Vector3(0, NECK_H - HIP_H, 0))
	var r := {"root": root, "hips": hips, "torso": torso, "head": head,
		"arm_l": _pivot(torso, "ArmL", Vector3(-SHOULDER_W, SHOULDER_H - HIP_H, 0)),
		"arm_r": _pivot(torso, "ArmR", Vector3(SHOULDER_W, SHOULDER_H - HIP_H, 0)),
		"leg_l": _pivot(hips, "LegL", Vector3(-HIP_W, 0, 0)),
		"leg_r": _pivot(hips, "LegR", Vector3(HIP_W, 0, 0))}
	_box(torso, TORSO, Vector3(0, TORSO.y / 2 - 0.05, 0), skin.torso)
	for side in ["arm_l", "arm_r"]:
		_box(r[side], Vector3(ARM_T, ARM_LEN, ARM_T), Vector3(0, -ARM_LEN / 2, 0), skin.arms)
		_box(r[side], Vector3(HAND, HAND, HAND), Vector3(0, -ARM_LEN - HAND / 2, 0), skin.hands)
	for side in ["leg_l", "leg_r"]:
		_box(r[side], Vector3(LEG_T, LEG_LEN - 0.1, LEG_T), Vector3(0, -(LEG_LEN - 0.1) / 2, 0), skin.legs)
		_box(r[side], Vector3(LEG_T + 0.02, 0.1, 0.26), Vector3(0, -LEG_LEN + 0.05, -0.04), skin.feet)
	if round_head:
		_ball(head, 0.5, Vector3(0, HEAD.y / 2, 0), skin.head, HEAD * 1.2, 10)
	else:
		_box(head, HEAD, Vector3(0, HEAD.y / 2, 0), skin.head)
	return r


## Pixel face on the front of the head (box heads).
static func _face_decal(r: Dictionary, tex: Texture2D) -> void:
	_decal(r.head, Vector2(HEAD.x, HEAD.y), Vector3(0, HEAD.y / 2, -HEAD.z / 2 - 0.002), tex)


static func _skin(torso, arms, hands, legs, feet, head) -> Dictionary:
	return {"torso": torso, "arms": arms, "hands": hands, "legs": legs, "feet": feet, "head": head}

# ---------------------------------------------------------------- characters


static func build(id: String, accent: Color) -> Node3D:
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
		_: _businessman(root, acc)
	return root


static func _chef(root: Node3D, acc: Material) -> void:
	var skin := Color("d9a27c")
	var white := _mat("chefwhite", Color.WHITE, _noise_tex(Color("d8d5ca"), Color("b8b4a4"), 1.0, 31))
	var r := _body(root, _skin(white, white, _mat("skin_chef", skin),
		_mat("checks", Color.WHITE, _checks(Color("2b2b2b"), Color("c8c8bc"))), _mat("shoe_blk", Color("1e1e1e")), _mat("skin_chef", skin)))
	for i in 3:
		for s in [-0.08, 0.08]:
			_box(r.torso, Vector3(0.03, 0.03, 0.01), Vector3(s, 0.4 - i * 0.12, FRONT - 0.005), _mat("btn", Color("3a3a3a")))
	_box(r.torso, Vector3(TORSO.x + 0.01, 0.07, TORSO.z + 0.01), Vector3(0, 0.51, 0), acc)  # neckerchief
	_prism(r.torso, Vector3(0.16, 0.12, 0.01), Vector3(0, 0.42, FRONT - 0.01), acc, Vector3(0, 0, 180))
	_box(r.torso, Vector3(0.3, 0.3, 0.01), Vector3(0, -0.02, FRONT - 0.005), _mat("apron", Color("e4e2da")))  # apron
	_face_decal(r, _face(skin, [
		[3, 5, 3, 2, Color.BLACK], [10, 5, 3, 2, Color.BLACK],
		[2, 9, 12, 2, Color("4a2a18")], [1, 10, 2, 2, Color("4a2a18")], [13, 10, 2, 2, Color("4a2a18")],
		[6, 12, 4, 1, Color("7a3a2a")]]))
	var white2 := _mat("toque", Color("e6e4dc"))
	_cyl(r.head, 0.15, 0.15, 0.18, Vector3(0, HEAD.y + 0.09, 0), white2)
	_ball(r.head, 0.18, Vector3(0, HEAD.y + 0.2, 0), white2, Vector3(1.0, 0.6, 1.0))


static func _sheriff(root: Node3D, acc: Material) -> void:
	var skin := Color("c98d64")
	var shirt := _mat("shirt_sher", Color.WHITE, _noise_tex(Color("b9a27a"), Color("a08a64"), 1.0, 41))
	var vest := _mat("vest", Color.WHITE, _noise_tex(Color("6b4528"), Color("53351f"), 1.0, 42))
	var r := _body(root, _skin(vest, shirt, _mat("skin_sher", skin),
		_mat("jeans", Color.WHITE, _noise_tex(Color("4a5568"), Color("3a4252"), 1.0, 43)), _mat("boots", Color("4a2c18")), _mat("skin_sher", skin)))
	_box(r.torso, Vector3(0.12, TORSO.y - 0.1, 0.01), Vector3(0, 0.27, FRONT - 0.005), shirt)  # open vest shows shirt
	_box(r.torso, Vector3(TORSO.x + 0.01, 0.07, TORSO.z + 0.01), Vector3(0, -0.02, 0), _mat("belt", Color("2e1f14")))
	_box(r.torso, Vector3(0.1, 0.07, 0.01), Vector3(0, -0.02, FRONT - 0.01), _mat("gold", Color("d8b040")))
	_prism(r.torso, Vector3(0.09, 0.09, 0.01), Vector3(-0.14, 0.36, FRONT - 0.01), _mat("gold", Color("d8b040")))
	_box(r.torso, Vector3(TORSO.x * 0.7, 0.07, TORSO.z + 0.01), Vector3(0, 0.51, 0), acc)  # bandana
	_face_decal(r, _face(skin, [
		[3, 6, 3, 1, Color.BLACK], [10, 6, 3, 1, Color.BLACK],
		[3, 4, 3, 1, Color("5a3a22")], [10, 4, 3, 1, Color("5a3a22")],
		[3, 10, 10, 2, Color("8a8070")], [3, 12, 2, 2, Color("8a8070")], [11, 12, 2, 2, Color("8a8070")]]))
	var hat := _mat("hat", Color.WHITE, _noise_tex(Color("8a6a44"), Color("715434"), 1.0, 44))
	_cyl(r.head, 0.34, 0.34, 0.03, Vector3(0, HEAD.y - 0.02, 0), hat, Vector3.ZERO, 10)
	_cyl(r.head, 0.13, 0.17, 0.15, Vector3(0, HEAD.y + 0.07, 0), hat)
	_cyl(r.head, 0.172, 0.172, 0.04, Vector3(0, HEAD.y + 0.015, 0), _mat("hatband", Color("2e1f14")))


static func _fish(root: Node3D, acc: Material) -> void:
	var scales := _mat("scales", Color.WHITE, _scales(Color("3f8f86"), Color("2c6b67")))
	var fin := _mat("fin", Color("e07a3a"))
	var r := _body(root, _skin(scales, scales, scales, scales, fin, scales), true)
	_box(r.torso, Vector3(0.3, 0.42, 0.01), Vector3(0, 0.22, FRONT - 0.005), _mat("belly", Color("cfd8b0")))
	_prism(r.torso, Vector3(0.03, 0.22, 0.12), Vector3(0, 0.35, 0.2), fin, Vector3(0, 90, 0))  # dorsal fin
	_box(r.torso, Vector3(TORSO.x + 0.01, 0.08, TORSO.z + 0.01), Vector3(0, -0.02, 0), acc)  # waistband
	_box(r.head, Vector3(0.2, 0.05, 0.03), Vector3(0, 0.08, -0.16), _mat("lips", Color("b8606a")))
	for s in [-1, 1]:
		_ball(r.head, 0.06, Vector3(s * 0.15, 0.22, -0.06), _mat("eyewhite", Color("f2f0d8")), Vector3.ONE, 8)
		_ball(r.head, 0.03, Vector3(s * 0.19, 0.23, -0.08), _mat("pupil", Color.BLACK), Vector3.ONE, 6)
		_prism(r.head, Vector3(0.02, 0.1, 0.1), Vector3(s * 0.16, 0.1, 0.06), fin, Vector3(0, 0, s * 20))


static func _ape(root: Node3D, acc: Material) -> void:
	var fur := _mat("fur", Color.WHITE, _noise_tex(Color("3b2b22"), Color("241812"), 1.0, 51))
	var face_col := Color("8b6b55")
	var skin := _mat("apeskin", face_col)
	var r := _body(root, _skin(fur, fur, skin, fur, skin, fur))
	_box(r.torso, Vector3(0.32, 0.32, 0.01), Vector3(0, 0.27, FRONT - 0.005), skin)  # chest
	_box(r.torso, Vector3(TORSO.x + 0.01, 0.07, TORSO.z + 0.01), Vector3(0, -0.02, 0), acc)  # belt
	_box(r.head, Vector3(HEAD.x + 0.02, 0.06, 0.06), Vector3(0, 0.24, -0.14), fur)  # heavy brow
	_box(r.head, Vector3(0.22, 0.12, 0.04), Vector3(0, 0.08, -0.165), skin)  # muzzle
	_decal(r.head, Vector2(0.22, 0.12), Vector3(0, 0.08, -0.187), _face(face_col, [
		[4, 4, 2, 2, Color("2a1a12")], [10, 4, 2, 2, Color("2a1a12")], [3, 11, 10, 1, Color("2a1a12")]]))
	_decal(r.head, Vector2(0.24, 0.07), Vector3(0, 0.18, -0.152), _face(face_col, [
		[2, 4, 4, 8, Color.BLACK], [10, 4, 4, 8, Color.BLACK]]))


static func _businessman(root: Node3D, acc: Material) -> void:
	var skin := Color("e0b28e")
	var suit := _mat("suit", Color.WHITE, _pinstripe(Color("3a3f4a"), Color("4c525e")))
	var r := _body(root, _skin(suit, suit, _mat("skin_bm", skin), suit, _mat("shoe_shiny", Color("151515")), _mat("skin_bm", skin)))
	_prism(r.torso, Vector3(0.16, 0.3, 0.01), Vector3(0, 0.38, FRONT - 0.005), _mat("shirtw", Color("e8e8e0")), Vector3(0, 0, 180))
	_box(r.torso, Vector3(0.06, 0.32, 0.01), Vector3(0, 0.32, FRONT - 0.012), acc)  # tie
	_box(r.torso, Vector3(0.09, 0.06, 0.012), Vector3(0, 0.49, FRONT - 0.012), acc)
	_box(r.head, Vector3(HEAD.x + 0.02, 0.07, HEAD.z + 0.02), Vector3(0, HEAD.y - 0.02, 0.01), _mat("hair_slick", Color("1d1a18")))
	_face_decal(r, _face(skin, [
		[2, 5, 5, 3, Color("222222")], [9, 5, 5, 3, Color("222222")], [7, 6, 2, 1, Color("222222")],
		[3, 6, 3, 1, Color("88aacc")], [10, 6, 3, 1, Color("88aacc")], [5, 12, 6, 1, Color("8a4a3a")]]))


static func _skeleton(root: Node3D, acc: Material) -> void:
	var bone_col := Color("d8cfb4")
	var bone := _mat("bone", Color.WHITE, _noise_tex(bone_col, Color("aea384"), 1.0, 61))
	# Same chunky body, painted as bones: dark gaps between ribs and joints.
	var gap := Color("2a221c")
	var ribs := _tex(16, func(x, y):
		if x == 7 or x == 8:
			return bone_col  # spine
		if y >= 1 and y <= 9 and y % 2 == 1 and abs(x - 7.5) < 7.0 - (y - 1) * 0.25:
			return bone_col  # ribs, narrowing towards the bottom
		if y >= 13 and abs(x - 7.5) < 5:
			return bone_col  # pelvis
		return gap)
	var limbs := _tex(8, func(x, y): return bone_col if (x >= 2 and x <= 5) or y == 0 else gap)
	var r := _body(root, _skin(_mat("ribs", Color.WHITE, ribs), _mat("limbbone", Color.WHITE, limbs), bone,
		_mat("limbbone", Color.WHITE, limbs), bone, bone), true)
	_box(r.torso, Vector3(0.3, 0.1, 0.01), Vector3(0, 0.48, FRONT - 0.005), acc)  # tattered scarf
	_box(r.torso, Vector3(0.08, 0.24, 0.01), Vector3(0.1, 0.34, FRONT - 0.008), acc, Vector3(0, 0, 10))
	var dark := _mat("socket", Color("161210"))
	for s in [-1, 1]:
		_ball(r.head, 0.05, Vector3(s * 0.065, 0.19, -0.145), dark, Vector3(1, 1, 0.4), 6)
	_box(r.head, Vector3(0.03, 0.04, 0.02), Vector3(0, 0.12, -0.16), dark)
	_box(r.head, Vector3(0.14, 0.015, 0.02), Vector3(0, 0.06, -0.15), dark)


static func _alien(root: Node3D, acc: Material) -> void:
	var green := _mat("alien", Color.WHITE, _noise_tex(Color("7cb34a"), Color("5f9438"), 1.0, 71))
	var r := _body(root, _skin(green, green, green, green, _mat("alienfoot", Color("4a7a2a")), green), true)
	# Pot belly painted on (flat, so the body stays the same size as everyone else).
	_ball(r.torso, 0.2, Vector3(0, 0.15, FRONT + 0.03), _mat("alienbelly", Color("b8d88a")), Vector3(1.05, 1.15, 0.5), 10)
	_box(r.torso, Vector3(TORSO.x + 0.01, 0.07, TORSO.z + 0.01), Vector3(0, -0.02, 0), acc)  # belt
	for s in [-1, 1]:
		_ball(r.head, 0.07, Vector3(s * 0.075, 0.18, -0.12), _mat("aeye", Color("0d0d14")), Vector3(1, 1.3, 0.5), 8)
		_ball(r.head, 0.018, Vector3(s * 0.06, 0.22, -0.155), _mat("glint", Color.WHITE), Vector3.ONE, 4)
		_cyl(r.head, 0.012, 0.012, 0.18, Vector3(s * 0.08, HEAD.y + 0.06, 0), green, Vector3(0, 0, -s * 20), 4)
		_ball(r.head, 0.04, Vector3(s * 0.115, HEAD.y + 0.15, 0), acc, Vector3.ONE, 6)
	_box(r.head, Vector3(0.1, 0.02, 0.02), Vector3(0, 0.06, -0.155), _mat("amouth", Color("2c3a18")))


static func _chicken(root: Node3D, acc: Material) -> void:
	var feathers := _mat("feather", Color.WHITE, _noise_tex(Color("e6e2d6"), Color("c8c2b0"), 1.0, 81))
	var coat := _mat("labcoat", Color.WHITE, _noise_tex(Color("d4dadc"), Color("b4bec2"), 0.6, 82))
	var yellow := _mat("beak", Color("e8a52a"))
	var r := _body(root, _skin(coat, coat, feathers, yellow, yellow, feathers), true)
	_prism(r.torso, Vector3(0.18, 0.3, 0.01), Vector3(0, 0.38, FRONT - 0.005), feathers, Vector3(0, 0, 180))
	_box(r.torso, Vector3(0.08, 0.1, 0.01), Vector3(0.14, 0.24, FRONT - 0.008), _mat("pocket", Color("9fb2ba")))
	_box(r.torso, Vector3(0.015, 0.12, 0.01), Vector3(0.12, 0.3, FRONT - 0.012), acc)  # pen
	_box(r.torso, Vector3(0.03, 0.22, 0.01), Vector3(-0.09, 0.34, FRONT - 0.01), acc)  # stethoscope
	_ball(r.torso, 0.03, Vector3(-0.09, 0.22, FRONT - 0.02), _mat("steel", Color("b0b4b8")), Vector3.ONE, 6)
	# Head details: beak, comb, wattle, round spectacles.
	_prism(r.head, Vector3(0.08, 0.1, 0.05), Vector3(0, 0.13, -0.2), yellow, Vector3(-90, 0, 0))
	_box(r.head, Vector3(0.04, 0.07, 0.04), Vector3(0, 0.05, -0.15), _mat("wattle", Color("c92a2a")))
	for i in 3:
		_ball(r.head, 0.045, Vector3(0, HEAD.y + 0.02 - i * 0.01, -0.05 + i * 0.06), _mat("comb", Color("d62e2e")), Vector3(0.6, 1, 1), 6)
	for s in [-1, 1]:
		_cyl(r.head, 0.045, 0.045, 0.015, Vector3(s * 0.07, 0.2, -0.16), _mat("glassrim", Color("2a2a2a")), Vector3(90, 0, 0), 8)
		_ball(r.head, 0.02, Vector3(s * 0.07, 0.2, -0.165), _mat("pupil", Color.BLACK), Vector3.ONE, 6)
