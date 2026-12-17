extends RefCounted
## Realistic-ish low-poly weapon models, built in code (original designs).
## build(id) returns a Node3D with the grip at the origin and the muzzle along -Z.
## A Marker3D named "Muzzle" marks where shots and flashes come out.
##
##   var Guns = preload("res://scripts/art/weapon_models.gd")
##   var gun: Node3D = Guns.build("rifle")

static var _cache := {}


static func _mat(key: String, a: Color, b: Color, metal := 0.0, rough := 0.7) -> StandardMaterial3D:
	if _cache.has(key):
		return _cache[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = key.hash()
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			img.set_pixel(x, y, a.lerp(b, rng.randf()))
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	m.metallic = metal
	m.roughness = rough
	_cache[key] = m
	return m


static func _steel() -> Material:
	return _mat("steel", Color("34373c"), Color("2e3135"), 0.6, 0.45)


static func _polymer() -> Material:
	return _mat("polymer", Color("26272a"), Color("1c1d1f"), 0.0, 0.8)


static func _wood() -> Material:
	return _mat("wood", Color("5a3820"), Color("4a2c18"), 0.0, 0.7)


static func _olive() -> Material:
	return _mat("olive", Color("3c4228"), Color("343a22"), 0.0, 0.75)


static func _box(p: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = size
	return _add(p, m, pos, mat, rot)


## Cylinder lying along Z (a barrel).
static func _tube(p: Node3D, r: float, length: float, pos: Vector3, mat: Material, sides := 8) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = length
	m.radial_segments = sides
	m.rings = 1
	return _add(p, m, pos, mat, Vector3(90, 0, 0))


static func _add(p: Node3D, mesh: Mesh, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.add_child(mi)
	return mi


static func _muzzle(p: Node3D, pos: Vector3) -> void:
	var m := Marker3D.new()
	m.name = "Muzzle"
	m.position = pos
	p.add_child(m)


static func build(id: String) -> Node3D:
	var g := Node3D.new()
	g.name = "Gun_" + id
	match id:
		"pistol": _pistol(g)
		"rifle": _rifle(g)
		"shotgun": _shotgun(g)
		"sniper": _sniper(g)
		"rocket": _rocket(g)
		_: _rifle(g)
	return g


static func _pistol(g: Node3D) -> void:
	var s := _steel()
	var p := _polymer()
	_box(g, Vector3(0.032, 0.11, 0.05), Vector3(0, -0.05, 0.01), p, Vector3(-12, 0, 0))   # grip
	_box(g, Vector3(0.03, 0.03, 0.17), Vector3(0, 0.012, -0.05), p)                       # frame
	_box(g, Vector3(0.034, 0.034, 0.19), Vector3(0, 0.04, -0.055), s)                     # slide
	for i in 5:  # slide serrations
		_box(g, Vector3(0.036, 0.024, 0.004), Vector3(0, 0.04, 0.02 + i * 0.008), p)
	_box(g, Vector3(0.008, 0.008, 0.01), Vector3(0, 0.061, -0.14), s)                     # front sight
	_box(g, Vector3(0.02, 0.008, 0.008), Vector3(0, 0.061, 0.03), s)                      # rear sight
	_box(g, Vector3(0.006, 0.03, 0.04), Vector3(0, -0.015, -0.02), p)                      # trigger guard
	_tube(g, 0.008, 0.01, Vector3(0, 0.035, -0.15), _mat("bore", Color.BLACK, Color.BLACK))
	_muzzle(g, Vector3(0, 0.035, -0.155))


static func _rifle(g: Node3D) -> void:
	var s := _steel()
	var p := _polymer()
	var o := _olive()
	_box(g, Vector3(0.035, 0.1, 0.045), Vector3(0, -0.045, 0.0), p, Vector3(-15, 0, 0))     # pistol grip
	_box(g, Vector3(0.05, 0.065, 0.36), Vector3(0, 0.03, -0.1), s)                          # receiver
	_box(g, Vector3(0.056, 0.06, 0.2), Vector3(0, 0.03, -0.36), o)                          # handguard
	_box(g, Vector3(0.012, 0.012, 0.18), Vector3(0, 0.066, -0.36), s)                       # top rail
	_tube(g, 0.011, 0.16, Vector3(0, 0.035, -0.53), s)                                      # barrel
	_tube(g, 0.016, 0.04, Vector3(0, 0.035, -0.61), p, 6)                                   # flash hider
	_box(g, Vector3(0.036, 0.13, 0.06), Vector3(0, -0.055, -0.12), p, Vector3(12, 0, 0))     # curved-ish magazine
	_box(g, Vector3(0.042, 0.07, 0.2), Vector3(0, 0.0, 0.17), o)                            # stock
	_box(g, Vector3(0.044, 0.1, 0.03), Vector3(0, -0.01, 0.27), p)                          # butt pad
	# Compact red-dot sight.
	_box(g, Vector3(0.03, 0.035, 0.06), Vector3(0, 0.09, -0.08), p)
	_box(g, Vector3(0.022, 0.022, 0.004), Vector3(0, 0.094, -0.111), _mat("lens", Color("6a2a2a"), Color("8a3a3a"), 0.0, 0.1))
	_muzzle(g, Vector3(0, 0.035, -0.64))


static func _shotgun(g: Node3D) -> void:
	var s := _steel()
	var w := _wood()
	_box(g, Vector3(0.04, 0.09, 0.24), Vector3(0, -0.02, 0.16), w, Vector3(8, 0, 0))   # wooden stock
	_box(g, Vector3(0.048, 0.07, 0.2), Vector3(0, 0.02, -0.06), s)                      # receiver
	_tube(g, 0.014, 0.5, Vector3(0, 0.045, -0.41), s)                                   # barrel
	_tube(g, 0.013, 0.42, Vector3(0, 0.012, -0.37), s)                                  # magazine tube
	_box(g, Vector3(0.05, 0.05, 0.16), Vector3(0, 0.012, -0.3), w)                      # pump grip
	for i in 4:
		_box(g, Vector3(0.052, 0.052, 0.006), Vector3(0, 0.012, -0.24 - i * 0.04), _mat("woodgroove", Color("4a2a12"), Color("3a200c")))
	_box(g, Vector3(0.008, 0.008, 0.008), Vector3(0, 0.063, -0.65), _mat("bead", Color("c8c0a0"), Color("b0a888")))
	_box(g, Vector3(0.006, 0.03, 0.05), Vector3(0, -0.02, -0.02), s)                     # trigger guard
	_muzzle(g, Vector3(0, 0.045, -0.67))


static func _sniper(g: Node3D) -> void:
	var s := _steel()
	var p := _polymer()
	var stock := _mat("sniperstock", Color("3e3d30"), Color("36352a"), 0.0, 0.8)
	_box(g, Vector3(0.05, 0.07, 0.5), Vector3(0, 0.0, 0.02), stock)                     # stock body
	_box(g, Vector3(0.05, 0.11, 0.12), Vector3(0, -0.02, 0.3), stock)                   # butt
	_box(g, Vector3(0.035, 0.09, 0.04), Vector3(0, -0.06, 0.08), stock, Vector3(-20, 0, 0))  # grip
	_box(g, Vector3(0.042, 0.05, 0.22), Vector3(0, 0.05, -0.08), s)                     # receiver
	_tube(g, 0.006, 0.07, Vector3(0.04, 0.05, 0.0), s)                                  # bolt handle
	_tube(g, 0.012, 0.6, Vector3(0, 0.05, -0.47), s)                                    # long barrel
	_tube(g, 0.018, 0.08, Vector3(0, 0.05, -0.79), p, 6)                                # muzzle brake
	# Big scope with rings.
	_tube(g, 0.022, 0.3, Vector3(0, 0.11, -0.08), p, 10)
	_tube(g, 0.03, 0.06, Vector3(0, 0.11, -0.25), p, 10)
	_tube(g, 0.027, 0.04, Vector3(0, 0.11, 0.08), p, 10)
	for z in [-0.14, 0.0]:
		_box(g, Vector3(0.03, 0.04, 0.02), Vector3(0, 0.08, z), s)
	# Folded bipod legs.
	for x in [-0.015, 0.015]:
		_box(g, Vector3(0.008, 0.008, 0.18), Vector3(x, 0.02, -0.3), s)
	_muzzle(g, Vector3(0, 0.05, -0.84))


static func _rocket(g: Node3D) -> void:
	var o := _olive()
	var p := _polymer()
	_tube(g, 0.06, 0.95, Vector3(0, 0.09, -0.15), o, 10)                                # launch tube
	_tube(g, 0.072, 0.06, Vector3(0, 0.09, -0.62), p, 10)                               # front ring
	_tube(g, 0.075, 0.08, Vector3(0, 0.09, 0.32), p, 10)                                # rear flare
	_box(g, Vector3(0.035, 0.1, 0.045), Vector3(0, -0.02, 0.0), p, Vector3(-12, 0, 0))   # rear grip
	_box(g, Vector3(0.035, 0.1, 0.045), Vector3(0, -0.02, -0.3), p)                     # front grip
	_box(g, Vector3(0.04, 0.05, 0.1), Vector3(-0.08, 0.12, -0.12), p)                   # side sight
	_box(g, Vector3(0.02, 0.02, 0.6), Vector3(0, 0.155, -0.15), o)                      # top strip
	_box(g, Vector3(0.128, 0.03, 0.03), Vector3(0, 0.09, -0.4), _mat("warning", Color("c8a020"), Color("a88410")))  # warning band
	_muzzle(g, Vector3(0, 0.09, -0.66))
