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


static func _gold() -> Material:
	return _mat("gold", Color("d8a830"), Color("c09020"), 0.9, 0.3)


static func _brass() -> Material:
	return _mat("brass", Color("a88a48"), Color("947838"), 0.8, 0.4)


static func _chrome() -> Material:
	return _mat("chrome", Color("b4b8be"), Color("a4a8ae"), 0.55, 0.3)


static func _bore() -> Material:
	return _mat("bore", Color.BLACK, Color.BLACK)


## A material that glows (sights, coils, pilot flames). Shared per colour.
static func _glow(c: Color, strength := 2.0) -> StandardMaterial3D:
	var key := "glow" + c.to_html() + str(strength)
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = strength
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cache[key] = m
	return m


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


## Cylinder or cone (rt = top radius, rb = bottom). Upright unless rot says otherwise:
## rot (-90,0,0) lays it along Z with the top end toward -Z; (0,0,90) lays it along X.
static func _cyl(p: Node3D, rt: float, rb: float, h: float, pos: Vector3, mat: Material, rot := Vector3.ZERO, sides := 8) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.top_radius = rt
	m.bottom_radius = rb
	m.height = h
	m.radial_segments = sides
	m.rings = 1
	return _add(p, m, pos, mat, rot)


static func _ball(p: Node3D, r: float, pos: Vector3, mat: Material, scale := Vector3.ONE) -> MeshInstance3D:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 8
	m.rings = 4
	var mi := _add(p, m, pos, mat)
	mi.scale = scale
	return mi


## Thin bar from a to b (strings, levers, hoses, struts).
static func _rod(p: Node3D, a: Vector3, b: Vector3, t: float, mat: Material) -> MeshInstance3D:
	var d := b - a
	var m := BoxMesh.new()
	m.size = Vector3(t, t, d.length())
	var mi := _add(p, m, (a + b) * 0.5, mat)
	var up := Vector3.UP if absf(d.normalized().dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	mi.basis = Basis.looking_at(d, up)
	return mi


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
		"burst": _burst(g)
		"smg": _smg(g)
		"hornet": _hornet(g)
		"revolver": _revolver(g)
		"longhorn": _longhorn(g)
		"twinbarrel": _twinbarrel(g)
		"crossbow": _crossbow(g)
		"harpoon": _harpoon(g)
		"machete": _machete(g)
		"sheriff": _sheriff(g)
		"minigun": _minigun(g)
		"bouncer": _bouncer(g)
		"railgun": _railgun(g)
		"flamer": _flamer(g)
		"pan": _pan(g)
		_: _rifle(g)
	_swap_in_model(g, "res://assets/weapons/%s.glb" % id)
	return g


## Fraction of the code-built gun's length a model gets (models are chunkier).
const MODEL_LENGTH := 0.85
## Extra turn (degrees about Y) for models that came out of Meshy facing the other way.
const MODEL_TURN := {"pan": 180.0}


static func _local_bounds(g: Node3D) -> AABB:
	var bb := AABB()
	var first := true
	for c in g.get_children():
		if c is MeshInstance3D:
			var b: AABB = (c as MeshInstance3D).transform * (c as MeshInstance3D).get_aabb()
			bb = b if first else bb.merge(b)
			first = false
	return bb


static func _meshes_in(n: Node, xf: Transform3D, out: Array) -> void:
	for c in n.get_children():
		var cx := xf
		if c is Node3D:
			cx = xf * (c as Node3D).transform
		if c is MeshInstance3D:
			out.append([c, cx])
		_meshes_in(c, cx, out)


## If a finished model (Meshy GLB: barrel along X, muzzle at -X) exists for this gun,
## it replaces the code-built meshes, fitted to their size and spot. The meshes stay
## direct children of g (player_look fades those) and the Muzzle marker moves to its tip.
static func _swap_in_model(g: Node3D, path: String, size_frac := MODEL_LENGTH) -> void:
	if not ResourceLoader.exists(path):
		return
	var scene: Node = (load(path) as PackedScene).instantiate()
	var ref := _local_bounds(g)
	var found: Array = []
	_meshes_in(scene, Transform3D.IDENTITY, found)
	if found.is_empty() or ref.size == Vector3.ZERO:
		scene.free()
		return
	var id := path.get_file().get_basename()
	var turn := Transform3D(Basis(Vector3.UP, deg_to_rad(-90.0 + float(MODEL_TURN.get(id, 0.0)))), Vector3.ZERO)
	var mb := AABB()
	for i in found.size():
		var b: AABB = (turn * found[i][1]) * (found[i][0] as MeshInstance3D).get_aabb()
		mb = b if i == 0 else mb.merge(b)
	var k := ref.get_longest_axis_size() / mb.get_longest_axis_size() * size_frac
	var fit := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * k), ref.get_center() - mb.get_center() * k) * turn
	for c in g.get_children():
		if c is MeshInstance3D:
			c.free()
	for f in found:
		var mi := MeshInstance3D.new()
		mi.mesh = _tuned((f[0] as MeshInstance3D).mesh)
		mi.transform = fit * f[1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.add_child(mi)
	var tip := ref.get_center().z - mb.size.z * k * 0.5
	var muzzle := g.get_node_or_null("Muzzle") as Marker3D
	if muzzle:
		muzzle.position.z = tip
	scene.free()


## Close-up check (effects pass): a first-person gun is seen at a steep angle along
## its length, where plain mipmapped textures smear. Anisotropic filtering keeps the
## 4K Meshy colour maps (tools/gun_textures.mjs) sharp there.
static var _tuned_meshes := {}


static func _tuned(mesh: Mesh) -> Mesh:
	if mesh == null:
		return mesh
	var key := mesh.get_rid()
	if _tuned_meshes.has(key):
		return _tuned_meshes[key]
	var out: Mesh = mesh.duplicate()
	for i in out.get_surface_count():
		var m := out.surface_get_material(i)
		if m is BaseMaterial3D:
			var b: BaseMaterial3D = (m as BaseMaterial3D).duplicate()
			b.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			out.surface_set_material(i, b)
	_tuned_meshes[key] = out
	return out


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


# ---------------------------------------------------------------- everyday pickups

static func _burst(g: Node3D) -> void:
	# Bullpup burst rifle: magazine behind the grip, long body, raised optic.
	var s := _steel()
	var p := _polymer()
	var slate := _mat("slate", Color("3c434c"), Color("343a42"), 0.0, 0.75)
	_box(g, Vector3(0.034, 0.1, 0.045), Vector3(0, -0.045, 0.0), p, Vector3(-12, 0, 0))   # grip
	_box(g, Vector3(0.052, 0.08, 0.54), Vector3(0, 0.035, -0.02), slate)                 # body
	_box(g, Vector3(0.056, 0.05, 0.16), Vector3(0, 0.005, -0.21), slate)                 # lower fore-end
	_box(g, Vector3(0.054, 0.11, 0.03), Vector3(0, 0.025, 0.26), p)                      # butt pad
	_box(g, Vector3(0.034, 0.12, 0.06), Vector3(0, -0.06, 0.13), s, Vector3(10, 0, 0))   # magazine (behind grip)
	_box(g, Vector3(0.006, 0.03, 0.07), Vector3(0, -0.015, -0.045), p)                  # trigger guard
	_box(g, Vector3(0.002, 0.02, 0.06), Vector3(0.027, 0.045, 0.08), p)                  # ejection port
	_tube(g, 0.011, 0.14, Vector3(0, 0.045, -0.35), s)                                   # barrel
	_tube(g, 0.016, 0.06, Vector3(0, 0.045, -0.44), p, 6)                               # muzzle brake
	for z in [-0.43, -0.45]:
		_box(g, Vector3(0.034, 0.006, 0.006), Vector3(0, 0.045, z), _bore())
	# Raised 3x optic on two posts.
	for z in [-0.08, 0.04]:
		_box(g, Vector3(0.016, 0.04, 0.02), Vector3(0, 0.09, z), p)
	_tube(g, 0.019, 0.2, Vector3(0, 0.12, -0.02), s, 10)
	_tube(g, 0.024, 0.04, Vector3(0, 0.12, -0.13), s, 10)
	_box(g, Vector3(0.024, 0.024, 0.002), Vector3(0, 0.12, -0.151), _mat("lens", Color("6a2a2a"), Color("8a3a3a"), 0.0, 0.1))
	_muzzle(g, Vector3(0, 0.045, -0.48))


static func _smg(g: Node3D) -> void:
	# Boxy SMG with a vented barrel shroud, foregrip, long mag and wire stock.
	var s := _steel()
	var p := _polymer()
	var orange := _mat("hazard", Color("c86418"), Color("b05410"))
	_box(g, Vector3(0.032, 0.1, 0.045), Vector3(0, -0.045, 0.0), p, Vector3(-12, 0, 0))   # grip
	_box(g, Vector3(0.046, 0.072, 0.3), Vector3(0, 0.03, -0.08), p)                      # receiver
	_box(g, Vector3(0.048, 0.012, 0.3), Vector3(0, 0.0, -0.08), orange)                  # orange stripe
	_box(g, Vector3(0.03, 0.17, 0.034), Vector3(0, -0.085, -0.1), s)                     # long straight mag
	_box(g, Vector3(0.026, 0.08, 0.03), Vector3(0, -0.035, -0.2), p, Vector3(8, 0, 0))   # vertical foregrip
	_tube(g, 0.024, 0.16, Vector3(0, 0.035, -0.31), s, 8)                               # vented shroud
	for z in [-0.26, -0.3, -0.34]:
		for x in [-0.024, 0.024]:
			_box(g, Vector3(0.004, 0.014, 0.022), Vector3(x, 0.035, z), _bore())
	_tube(g, 0.01, 0.03, Vector3(0, 0.035, -0.4), s)
	_box(g, Vector3(0.012, 0.01, 0.22), Vector3(0, 0.071, -0.08), s)                     # top rail
	_box(g, Vector3(0.026, 0.03, 0.04), Vector3(0, 0.09, -0.06), p)                      # reflex sight
	_box(g, Vector3(0.018, 0.016, 0.003), Vector3(0, 0.095, -0.081), _glow(Color("ff4030"), 1.2))
	for x in [-0.018, 0.018]:  # wire stock
		_box(g, Vector3(0.008, 0.008, 0.2), Vector3(x, 0.02, 0.15), s)
	_box(g, Vector3(0.05, 0.075, 0.012), Vector3(0, 0.01, 0.25), p)
	_muzzle(g, Vector3(0, 0.035, -0.42))


static func _hornet(g: Node3D) -> void:
	# Machine pistol in black and yellow bands, long mag, compensator.
	var s := _steel()
	var p := _polymer()
	var yellow := _mat("hornet", Color("d0a420"), Color("c09418"), 0.1, 0.55)
	_box(g, Vector3(0.032, 0.11, 0.048), Vector3(0, -0.05, 0.01), p, Vector3(-10, 0, 0))  # grip
	_box(g, Vector3(0.028, 0.1, 0.034), Vector3(0, -0.15, 0.03), s, Vector3(-10, 0, 0))   # extended mag
	_box(g, Vector3(0.032, 0.032, 0.18), Vector3(0, 0.008, -0.05), p)                     # frame
	_box(g, Vector3(0.037, 0.05, 0.2), Vector3(0, 0.04, -0.055), yellow)                  # upper
	for i in 3:
		_box(g, Vector3(0.039, 0.052, 0.012), Vector3(0, 0.04, 0.0 - i * 0.05), p)        # black bands
	_box(g, Vector3(0.032, 0.036, 0.05), Vector3(0, 0.044, -0.18), s)                     # compensator
	for z in [-0.17, -0.19]:
		_box(g, Vector3(0.012, 0.004, 0.006), Vector3(0, 0.063, z), _bore())
	_box(g, Vector3(0.02, 0.05, 0.022), Vector3(0, -0.02, -0.12), p, Vector3(10, 0, 0))   # fold-down foregrip
	_box(g, Vector3(0.006, 0.03, 0.04), Vector3(0, -0.015, -0.02), p)                     # trigger guard
	_box(g, Vector3(0.008, 0.01, 0.01), Vector3(0, 0.07, -0.14), s)                       # sights
	_box(g, Vector3(0.02, 0.01, 0.008), Vector3(0, 0.07, 0.03), s)
	_muzzle(g, Vector3(0, 0.044, -0.21))


## Shared single-action revolver frame. Used by the Six-Shooter and Sheriff's Delight.
static func _revolver_body(g: Node3D, metal: Material, grip: Material, barrel: float, trim: Material) -> void:
	_box(g, Vector3(0.03, 0.06, 0.042), Vector3(0, -0.028, 0.015), grip, Vector3(-12, 0, 0))   # grip, upper
	_box(g, Vector3(0.032, 0.06, 0.044), Vector3(0, -0.075, 0.03), grip, Vector3(-26, 0, 0))   # grip, lower
	_box(g, Vector3(0.034, 0.012, 0.05), Vector3(0, -0.105, 0.045), trim, Vector3(-26, 0, 0))  # butt cap
	_box(g, Vector3(0.03, 0.05, 0.1), Vector3(0, 0.025, -0.02), metal)                        # frame
	_cyl(g, 0.027, 0.027, 0.056, Vector3(0, 0.032, -0.045), metal, Vector3(-90, 0, 0), 12)     # cylinder
	for i in 6:  # chamber mouths on the front face
		var a := TAU * i / 6.0
		_box(g, Vector3(0.008, 0.008, 0.002), Vector3(cos(a) * 0.016, 0.032 + sin(a) * 0.016, -0.074), _bore())
	_tube(g, 0.01, barrel, Vector3(0, 0.046, -0.075 - barrel * 0.5), metal, 6)                  # barrel
	_tube(g, 0.005, barrel * 0.6, Vector3(0, 0.028, -0.075 - barrel * 0.3), metal, 6)           # ejector rod
	_box(g, Vector3(0.004, 0.012, 0.01), Vector3(0, 0.06, -0.07 - barrel), metal)               # front sight
	_box(g, Vector3(0.01, 0.026, 0.014), Vector3(0, 0.058, 0.03), metal, Vector3(-30, 0, 0))    # hammer
	_box(g, Vector3(0.006, 0.006, 0.05), Vector3(0, -0.022, -0.02), metal)                      # trigger guard
	_box(g, Vector3(0.006, 0.025, 0.006), Vector3(0, -0.01, 0.003), metal)
	_box(g, Vector3(0.004, 0.02, 0.006), Vector3(0, -0.005, -0.015), trim)                      # trigger
	_tube(g, 0.006, 0.01, Vector3(0, 0.046, -0.075 - barrel), _bore())
	_muzzle(g, Vector3(0, 0.046, -0.085 - barrel))


static func _revolver(g: Node3D) -> void:
	var blued := _mat("blued", Color("2c3036"), Color("262a30"), 0.7, 0.4)
	_revolver_body(g, blued, _wood(), 0.17, _steel())


static func _longhorn(g: Node3D) -> void:
	# Lever-action marksman rifle: walnut, brass receiver, scout scope.
	var s := _steel()
	var w := _wood()
	var b := _brass()
	_box(g, Vector3(0.04, 0.085, 0.24), Vector3(0, -0.015, 0.17), w, Vector3(7, 0, 0))   # stock
	_box(g, Vector3(0.042, 0.095, 0.012), Vector3(0, -0.03, 0.29), b, Vector3(7, 0, 0))  # brass butt plate
	_box(g, Vector3(0.032, 0.05, 0.09), Vector3(0, 0.0, 0.03), w)                        # wrist
	_box(g, Vector3(0.04, 0.062, 0.16), Vector3(0, 0.03, -0.08), b)                       # brass receiver
	# Lever loop under the wrist.
	_rod(g, Vector3(0, -0.005, -0.06), Vector3(0, -0.05, -0.04), 0.008, s)
	_rod(g, Vector3(0, -0.05, -0.04), Vector3(0, -0.055, 0.04), 0.008, s)
	_rod(g, Vector3(0, -0.055, 0.04), Vector3(0, -0.02, 0.05), 0.008, s)
	_box(g, Vector3(0.042, 0.04, 0.22), Vector3(0, 0.02, -0.3), w)                        # fore-end
	_tube(g, 0.011, 0.56, Vector3(0, 0.048, -0.44), s)                                    # barrel
	_tube(g, 0.009, 0.42, Vector3(0, 0.024, -0.37), s)                                    # tube magazine
	for z in [-0.42, -0.6]:
		_box(g, Vector3(0.03, 0.05, 0.016), Vector3(0, 0.036, z), b)                      # barrel bands
	# Scout scope, mounted forward.
	for z in [-0.14, -0.26]:
		_box(g, Vector3(0.016, 0.03, 0.016), Vector3(0, 0.075, z), s)
	_tube(g, 0.016, 0.2, Vector3(0, 0.1, -0.2), s, 10)
	_tube(g, 0.021, 0.04, Vector3(0, 0.1, -0.31), s, 10)
	_tube(g, 0.019, 0.03, Vector3(0, 0.1, -0.09), s, 10)
	# Steer-horn inlay on the stock side.
	_rod(g, Vector3(0.021, 0.0, 0.16), Vector3(0.021, 0.02, 0.12), 0.006, b)
	_rod(g, Vector3(0.021, 0.0, 0.16), Vector3(0.021, 0.02, 0.2), 0.006, b)
	_muzzle(g, Vector3(0, 0.048, -0.73))


static func _twinbarrel(g: Node3D) -> void:
	# Side-by-side coach gun with outside hammers.
	var s := _steel()
	var w := _wood()
	var c := _chrome()
	_box(g, Vector3(0.042, 0.085, 0.25), Vector3(0, -0.02, 0.15), w, Vector3(9, 0, 0))   # stock
	_box(g, Vector3(0.032, 0.05, 0.08), Vector3(0, -0.005, 0.02), w)                       # wrist
	_box(g, Vector3(0.062, 0.055, 0.1), Vector3(0, 0.025, -0.04), c)                       # engraved action
	for x in [-0.015, 0.015]:
		_tube(g, 0.0145, 0.44, Vector3(x, 0.04, -0.31), s, 10)                             # barrels
		_tube(g, 0.009, 0.004, Vector3(x, 0.04, -0.531), _bore())
		_box(g, Vector3(0.008, 0.022, 0.012), Vector3(x * 1.6, 0.06, 0.0), s, Vector3(-25, 0, 0))  # hammers
		_box(g, Vector3(0.004, 0.02, 0.006), Vector3(x * 0.5, -0.01, -0.02 + x), s)        # twin triggers
	_box(g, Vector3(0.006, 0.006, 0.44), Vector3(0, 0.057, -0.31), s)                      # top rib
	_box(g, Vector3(0.054, 0.03, 0.18), Vector3(0, 0.015, -0.17), w)                       # fore-end
	_box(g, Vector3(0.006, 0.006, 0.07), Vector3(0, -0.025, -0.02), s)                     # guard
	_box(g, Vector3(0.006, 0.006, 0.006), Vector3(0, 0.063, -0.52), _mat("bead", Color("c8c0a0"), Color("b0a888")))
	_muzzle(g, Vector3(0, 0.04, -0.54))


static func _crossbow(g: Node3D) -> void:
	# Recurve crossbow with a scope and an explosive-tipped bolt loaded.
	var s := _steel()
	var p := _polymer()
	var w := _wood()
	_box(g, Vector3(0.032, 0.09, 0.042), Vector3(0, -0.04, 0.0), p, Vector3(-15, 0, 0))  # grip
	_box(g, Vector3(0.04, 0.075, 0.24), Vector3(0, -0.005, 0.15), w, Vector3(5, 0, 0))   # stock
	_box(g, Vector3(0.042, 0.04, 0.5), Vector3(0, 0.03, -0.2), w)                         # rail body
	_box(g, Vector3(0.05, 0.05, 0.05), Vector3(0, 0.035, -0.43), p)                       # riser
	_box(g, Vector3(0.006, 0.006, 0.5), Vector3(0, 0.052, -0.2), s)                       # flight groove
	# Limbs swept back, with recurve tips.
	var tips: Array[Vector3] = []
	for side in [-1.0, 1.0]:
		var root := Vector3(side * 0.02, 0.035, -0.43)
		var bend := Vector3(side * 0.2, 0.035, -0.37)
		var tip := Vector3(side * 0.27, 0.035, -0.4)
		_rod(g, root, bend, 0.024, p)
		_rod(g, bend, tip, 0.018, p)
		tips.append(tip)
	# String pulled back to the latch.
	var latch := Vector3(0, 0.055, -0.13)
	for t in tips:
		_rod(g, t, latch, 0.004, _mat("string", Color("d8d0b8"), Color("c8c0a8")))
	_box(g, Vector3(0.03, 0.02, 0.03), Vector3(0, 0.052, -0.12), s)                       # latch
	_box(g, Vector3(0.006, 0.03, 0.05), Vector3(0, -0.012, -0.02), s)                     # trigger guard
	# Bolt: shaft, fletching, red charge head.
	_tube(g, 0.005, 0.42, Vector3(0, 0.062, -0.34), s, 6)
	for x in [-0.008, 0.008]:
		_box(g, Vector3(0.002, 0.014, 0.04), Vector3(x, 0.068, -0.16), _mat("fletch", Color("b03020"), Color("902818")))
	_cyl(g, 0.011, 0.011, 0.04, Vector3(0, 0.062, -0.56), _mat("charge", Color("a02818"), Color("882010")), Vector3(-90, 0, 0))
	_cyl(g, 0.0, 0.011, 0.03, Vector3(0, 0.062, -0.595), s, Vector3(-90, 0, 0))
	# Small scope.
	for z in [-0.06, -0.16]:
		_box(g, Vector3(0.014, 0.04, 0.014), Vector3(0, 0.07, z), s)
	_tube(g, 0.015, 0.16, Vector3(0, 0.1, -0.11), p, 10)
	_muzzle(g, Vector3(0, 0.062, -0.62))


static func _harpoon(g: Node3D) -> void:
	# Speargun: teal barrel, rope reel, rubber bands and a barbed hook spear.
	var s := _steel()
	var p := _polymer()
	var teal := _mat("teal", Color("2a6a70"), Color("245a60"), 0.2, 0.5)
	var rubber := _mat("rubberband", Color("8a2a20"), Color("7a2418"))
	_box(g, Vector3(0.034, 0.1, 0.045), Vector3(0, -0.045, 0.0), p, Vector3(-15, 0, 0))   # grip
	_box(g, Vector3(0.04, 0.06, 0.13), Vector3(0, 0.015, 0.1), p)                         # butt
	_tube(g, 0.022, 0.52, Vector3(0, 0.03, -0.2), teal, 10)                               # barrel
	_cyl(g, 0.028, 0.028, 0.04, Vector3(0, 0.03, -0.47), p, Vector3(-90, 0, 0), 10)       # muzzle head
	_box(g, Vector3(0.006, 0.03, 0.05), Vector3(0, -0.015, -0.02), p)                     # trigger guard
	# Rope reel on the right side.
	_cyl(g, 0.04, 0.04, 0.02, Vector3(0.04, -0.005, -0.1), s, Vector3(0, 0, 90), 12)
	_cyl(g, 0.034, 0.034, 0.024, Vector3(0.04, -0.005, -0.1), _mat("rope", Color("d0b060"), Color("b89848")), Vector3(0, 0, 90), 12)
	# Spear, stretched rubber bands, and the hook head.
	_tube(g, 0.005, 0.66, Vector3(0, 0.057, -0.27), s, 6)
	for x in [-0.026, 0.026]:
		_rod(g, Vector3(x, 0.035, -0.47), Vector3(x * 0.3, 0.057, -0.08), 0.008, rubber)
	_cyl(g, 0.0, 0.01, 0.05, Vector3(0, 0.057, -0.625), s, Vector3(-90, 0, 0), 6)
	var tip := Vector3(0, 0.057, -0.65)
	_rod(g, tip, Vector3(0.018, 0.057, -0.6), 0.005, s)      # barbs
	_rod(g, tip, Vector3(-0.018, 0.057, -0.6), 0.005, s)
	# Fish hook curling under the head.
	_rod(g, Vector3(0, 0.05, -0.6), Vector3(0, 0.02, -0.6), 0.005, s)
	_rod(g, Vector3(0, 0.02, -0.6), Vector3(0, 0.015, -0.63), 0.005, s)
	_rod(g, Vector3(0, 0.015, -0.63), Vector3(0, 0.035, -0.645), 0.005, s)
	_muzzle(g, Vector3(0, 0.057, -0.66))


static func _machete(g: Node3D) -> void:
	# Broad jungle machete held point-forward; muzzle marks the tip.
	var c := _chrome()
	var s := _steel()
	var handle := _mat("handle", Color("2a2420"), Color("221c18"))
	_box(g, Vector3(0.03, 0.036, 0.13), Vector3(0, 0.0, 0.03), handle)                     # handle
	for z in [0.0, 0.06]:
		_box(g, Vector3(0.032, 0.008, 0.008), Vector3(0, 0.0, z), _brass())                # rivets
	_box(g, Vector3(0.034, 0.05, 0.012), Vector3(0, -0.004, -0.04), s)                      # guard
	_box(g, Vector3(0.004, 0.048, 0.34), Vector3(0, 0.0, -0.21), c)                         # blade
	_box(g, Vector3(0.0045, 0.068, 0.12), Vector3(0, -0.01, -0.4), c)                       # wide belly
	_box(g, Vector3(0.0045, 0.05, 0.08), Vector3(0, 0.0, -0.475), c, Vector3(32, 0, 0))     # angled point
	_box(g, Vector3(0.006, 0.008, 0.44), Vector3(0, 0.024, -0.25), s)                       # dark spine
	_box(g, Vector3(0.0048, 0.006, 0.42), Vector3(0, -0.026, -0.26), _mat("edge", Color("d8dce0"), Color("c8ccd0"), 0.9, 0.15))
	_muzzle(g, Vector3(0, 0.0, -0.52))


# ---------------------------------------------------------------- power weapons

static func _sheriff(g: Node3D) -> void:
	# Sheriff's Delight: long-barrel gold revolver, ivory grips with a star badge.
	var gold := _gold()
	var ivory := _mat("ivory", Color("e8dcc0"), Color("d8ccb0"), 0.0, 0.45)
	_revolver_body(g, gold, ivory, 0.25, _mat("darkgold", Color("8a6418"), Color("7a5410"), 0.9, 0.35))
	# Five-point star on each grip (two crossed bars plus a point read as a star at this size).
	for x in [-0.017, 0.017]:
		for a in [0.0, 72.0, 144.0, 216.0, 288.0]:
			var r := deg_to_rad(a)
			_rod(g, Vector3(x, -0.05, 0.022), Vector3(x, -0.05 + cos(r) * 0.012, 0.022 + sin(r) * 0.012), 0.005, gold)
	# Engraved bands on the barrel.
	for z in [-0.12, -0.2, -0.28]:
		_cyl(g, 0.012, 0.012, 0.006, Vector3(0, 0.046, z), ivory, Vector3(-90, 0, 0), 6)


static func _minigun(g: Node3D) -> void:
	# Lawnmower Minigun: six-barrel cluster driven by a red pull-start engine.
	var s := _steel()
	var p := _polymer()
	var o := _olive()
	var red := _mat("mower", Color("a82a1c"), Color("902418"), 0.3, 0.5)
	var axis := Vector3(0, 0.05, 0)
	for i in 6:
		var a := TAU * i / 6.0
		var off := Vector3(cos(a) * 0.034, sin(a) * 0.034, 0)
		_tube(g, 0.009, 0.62, axis + off + Vector3(0, 0, -0.46), s, 6)
		_tube(g, 0.006, 0.004, axis + off + Vector3(0, 0, -0.771), _bore())
	_tube(g, 0.012, 0.64, axis + Vector3(0, 0, -0.45), p, 6)                                 # spindle
	for z in [-0.36, -0.72]:
		_cyl(g, 0.05, 0.05, 0.03, axis + Vector3(0, 0, z), s, Vector3(-90, 0, 0), 12)        # clamps
	_cyl(g, 0.062, 0.062, 0.2, axis + Vector3(0, 0, -0.06), p, Vector3(-90, 0, 0), 12)       # gear housing
	# Engine block with a pull-start cord.
	_box(g, Vector3(0.12, 0.12, 0.14), Vector3(0, 0.05, 0.12), red)
	_cyl(g, 0.05, 0.05, 0.03, Vector3(0.075, 0.05, 0.12), _steel(), Vector3(0, 0, 90), 12)   # starter drum
	_rod(g, Vector3(0.09, 0.05, 0.12), Vector3(0.11, 0.06, 0.2), 0.004, _mat("cord", Color("e0d8c0"), Color("d0c8b0")))
	_box(g, Vector3(0.012, 0.012, 0.05), Vector3(0.11, 0.06, 0.2), p, Vector3(0, 90, 0))      # T handle
	for i in 3:  # cooling fins
		_box(g, Vector3(0.126, 0.006, 0.1), Vector3(0, 0.08 + i * 0.016, 0.12), _steel())
	_tube(g, 0.012, 0.06, Vector3(-0.05, 0.1, 0.18), _chrome(), 8)                          # exhaust
	# Spade grips, carry handle, ammo box with feed chute.
	_box(g, Vector3(0.034, 0.1, 0.04), Vector3(0, -0.04, 0.0), p, Vector3(-8, 0, 0))
	_box(g, Vector3(0.03, 0.08, 0.035), Vector3(0, -0.03, -0.2), p)
	_rod(g, Vector3(0, 0.11, -0.12), Vector3(0, 0.15, -0.08), 0.014, p)
	_rod(g, Vector3(0, 0.15, -0.08), Vector3(0, 0.15, 0.04), 0.014, p)
	_rod(g, Vector3(0, 0.15, 0.04), Vector3(0, 0.11, 0.06), 0.014, p)
	_box(g, Vector3(0.09, 0.11, 0.14), Vector3(-0.1, -0.05, -0.08), o)
	_rod(g, Vector3(-0.08, 0.0, -0.08), Vector3(-0.03, 0.04, -0.1), 0.03, s)
	_muzzle(g, Vector3(0, 0.05, -0.78))


static func _bouncer(g: Node3D) -> void:
	# Revolving six-shot grenade launcher with a fat barrel and collapsible stock.
	var s := _steel()
	var p := _polymer()
	var o := _olive()
	var orange := _mat("hazard", Color("c86418"), Color("b05410"))
	_box(g, Vector3(0.034, 0.1, 0.045), Vector3(0, -0.045, 0.0), p, Vector3(-12, 0, 0))     # grip
	_box(g, Vector3(0.006, 0.03, 0.05), Vector3(0, -0.015, -0.035), p)                      # trigger guard
	_box(g, Vector3(0.04, 0.05, 0.12), Vector3(0, 0.02, -0.02), s)                           # frame
	var axis := Vector3(0, 0.01, -0.15)
	_cyl(g, 0.072, 0.072, 0.14, axis, o, Vector3(-90, 0, 0), 6)                              # drum
	for i in 6:
		var a := TAU * i / 6.0 + PI / 6.0
		_cyl(g, 0.019, 0.019, 0.002, axis + Vector3(cos(a) * 0.044, sin(a) * 0.044, -0.071), _bore(), Vector3(-90, 0, 0), 8)
	_cyl(g, 0.074, 0.074, 0.02, axis + Vector3(0, 0, 0.03), orange, Vector3(-90, 0, 0), 6)  # band
	_tube(g, 0.012, 0.3, Vector3(0, 0.01, -0.22), s)                                         # centre rod
	_tube(g, 0.03, 0.2, Vector3(0, 0.07, -0.31), o, 10)                                      # barrel
	_tube(g, 0.022, 0.004, Vector3(0, 0.07, -0.411), _bore(), 10)
	_box(g, Vector3(0.012, 0.012, 0.34), Vector3(0, 0.105, -0.17), s)                        # top rail
	_box(g, Vector3(0.028, 0.06, 0.012), Vector3(0, 0.13, -0.1), p)                          # leaf sight
	_box(g, Vector3(0.03, 0.09, 0.035), Vector3(0, -0.05, -0.3), p, Vector3(6, 0, 0))        # front grip
	for x in [-0.016, 0.016]:
		_box(g, Vector3(0.01, 0.01, 0.2), Vector3(x, 0.02, 0.14), s)                         # stock rods
	_box(g, Vector3(0.05, 0.1, 0.03), Vector3(0, 0.0, 0.25), p)                              # butt pad
	_muzzle(g, Vector3(0, 0.07, -0.42))


static func _railgun(g: Node3D) -> void:
	# Twin copper rails, coil rings and a blue glowing core.
	var p := _polymer()
	var c := _chrome()
	var gun := _mat("gunmetal", Color("3a3e44"), Color("32363c"), 0.5, 0.45)
	var copper := _mat("copper", Color("b8703a"), Color("a06030"), 0.8, 0.35)
	var blue := _glow(Color("40b0ff"), 2.5)
	_box(g, Vector3(0.034, 0.1, 0.045), Vector3(0, -0.045, 0.0), p, Vector3(-12, 0, 0))     # grip
	_box(g, Vector3(0.006, 0.03, 0.05), Vector3(0, -0.015, -0.035), p)
	_box(g, Vector3(0.064, 0.075, 0.32), Vector3(0, 0.035, -0.06), gun)                      # body
	_box(g, Vector3(0.046, 0.09, 0.16), Vector3(0, 0.02, 0.18), p)                           # battery stock
	_box(g, Vector3(0.048, 0.012, 0.1), Vector3(0, 0.045, 0.18), blue)                       # charge window
	_box(g, Vector3(0.05, 0.11, 0.03), Vector3(0, 0.015, 0.275), p)                          # butt pad
	for x in [-0.024, 0.024]:
		_box(g, Vector3(0.012, 0.032, 0.46), Vector3(x, 0.04, -0.43), c)                     # rails
	_box(g, Vector3(0.01, 0.012, 0.44), Vector3(0, 0.04, -0.42), blue)                       # glowing core
	for i in 4:
		_cyl(g, 0.046, 0.046, 0.022, Vector3(0, 0.04, -0.27 - i * 0.1), copper, Vector3(-90, 0, 0), 10)
	for i in 3:  # capacitor cells along the left side
		_tube(g, 0.012, 0.06, Vector3(-0.042, 0.02, -0.02 - i * 0.07), gun)
		_tube(g, 0.008, 0.004, Vector3(-0.042, 0.02, -0.052 - i * 0.07), blue)
	_box(g, Vector3(0.024, 0.03, 0.05), Vector3(0, 0.088, -0.07), p)                         # sight
	_box(g, Vector3(0.018, 0.016, 0.003), Vector3(0, 0.092, -0.096), blue)
	_muzzle(g, Vector3(0, 0.04, -0.67))


static func _flamer(g: Node3D) -> void:
	# Hot Plate Flamethrower: red gas bottle, hose, perforated nozzle, pilot flame.
	var s := _steel()
	var p := _polymer()
	var red := _mat("gasbottle", Color("b03222"), Color("982a1c"), 0.3, 0.5)
	var b := _brass()
	_box(g, Vector3(0.034, 0.1, 0.045), Vector3(0, -0.045, 0.0), p, Vector3(-12, 0, 0))     # grip
	_box(g, Vector3(0.006, 0.03, 0.05), Vector3(0, -0.015, -0.035), p)
	_box(g, Vector3(0.05, 0.06, 0.24), Vector3(0, 0.03, -0.06), s)                           # body
	_box(g, Vector3(0.044, 0.08, 0.14), Vector3(0, 0.02, 0.13), p)                           # stock
	_tube(g, 0.05, 0.28, Vector3(0, -0.06, -0.2), red, 12)                                   # gas bottle
	_cyl(g, 0.03, 0.05, 0.03, Vector3(0, -0.06, -0.355), red, Vector3(-90, 0, 0), 12)        # bottle shoulder
	_tube(g, 0.008, 0.03, Vector3(0, -0.06, -0.38), b)                                       # valve
	_box(g, Vector3(0.03, 0.006, 0.006), Vector3(0, -0.06, -0.39), b)
	_box(g, Vector3(0.104, 0.012, 0.03), Vector3(0, -0.06, -0.12), s)                        # strap band
	_rod(g, Vector3(0, -0.06, -0.39), Vector3(0, 0.0, -0.42), 0.012, p)                      # hose
	_rod(g, Vector3(0, 0.0, -0.42), Vector3(0, 0.03, -0.3), 0.012, p)
	_tube(g, 0.016, 0.34, Vector3(0, 0.045, -0.35), s)                                       # nozzle pipe
	_tube(g, 0.028, 0.18, Vector3(0, 0.045, -0.4), _mat("shield", Color("50504c"), Color("484844"), 0.5, 0.5), 10)
	for z in [-0.35, -0.4, -0.45]:
		for x in [-0.028, 0.028]:
			_box(g, Vector3(0.004, 0.012, 0.012), Vector3(x, 0.045, z), _bore())
	_cyl(g, 0.026, 0.016, 0.04, Vector3(0, 0.045, -0.54), s, Vector3(-90, 0, 0), 10)        # flared tip
	_ball(g, 0.012, Vector3(0, 0.018, -0.55), _glow(Color("ffa030"), 3.0), Vector3(0.8, 1.2, 1.6))  # pilot flame
	_ball(g, 0.006, Vector3(0, 0.018, -0.55), _glow(Color("80c0ff"), 2.0))
	_muzzle(g, Vector3(0, 0.045, -0.57))


static func _pan(g: Node3D) -> void:
	# Golden frying pan, held handle-first; the muzzle marks the pan's middle.
	var gold := _gold()
	var dark := _mat("darkgold", Color("8a6418"), Color("7a5410"), 0.9, 0.35)
	_box(g, Vector3(0.034, 0.026, 0.13), Vector3(0, 0.0, 0.0), _polymer())                   # rubber grip
	_box(g, Vector3(0.036, 0.03, 0.01), Vector3(0, 0.0, 0.07), gold)                         # end cap
	_rod(g, Vector3(0, 0.0, -0.06), Vector3(0, 0.03, -0.2), 0.022, gold)                     # handle
	_cyl(g, 0.15, 0.125, 0.045, Vector3(0, 0.045, -0.33), gold, Vector3.ZERO, 16)            # pan body
	_cyl(g, 0.136, 0.136, 0.004, Vector3(0, 0.067, -0.33), dark, Vector3.ZERO, 16)           # cooking face
	_box(g, Vector3(0.02, 0.012, 0.03), Vector3(0, 0.035, -0.195), dark)                     # rivet plate
	_muzzle(g, Vector3(0, 0.07, -0.33))


# ---------------------------------------------------------------- throwables

## Grenade or mine model, centred on the origin (fits a 0.12 collision sphere;
## mines are flat discs lying on Y). kind: frag, sticky, prox, remote.
static func build_grenade(kind: String) -> Node3D:
	var g := Node3D.new()
	g.name = "Nade_" + kind
	match kind:
		"sticky": _sticky(g)
		"prox": _prox(g)
		"remote": _remote(g)
		_: _frag(g)
	_swap_in_model(g, "res://assets/weapons/%s.glb" % kind, 1.0)
	return g


static func _frag(g: Node3D) -> void:
	var o := _olive()
	var s := _steel()
	_ball(g, 0.1, Vector3(0, -0.01, 0), o, Vector3(1.0, 1.15, 1.0))                   # body
	for y in [-0.06, -0.01, 0.04]:                                                     # grip rings
		_cyl(g, 0.098 if y != -0.01 else 0.104, 0.098 if y != -0.01 else 0.104, 0.012, Vector3(0, y, 0), _mat("fragring", Color("30361e"), Color("2a2f1a")), Vector3.ZERO, 10)
	_cyl(g, 0.03, 0.035, 0.05, Vector3(0, 0.11, 0), s, Vector3.ZERO, 8)                # fuze
	_rod(g, Vector3(0.03, 0.13, 0), Vector3(0.07, 0.04, 0), 0.016, s)                 # spoon
	_cyl(g, 0.026, 0.026, 0.005, Vector3(-0.05, 0.12, 0), _brass(), Vector3(0, 0, 90), 10)  # pull ring


static func _sticky(g: Node3D) -> void:
	_ball(g, 0.11, Vector3.ZERO, _mat("goo", Color("2a70c0"), Color("3a88d8"), 0.0, 0.2), Vector3(1.0, 0.9, 1.0))
	_ball(g, 0.06, Vector3(0, 0.0, 0), _glow(Color("60c0ff"), 2.0))
	for a in [0.0, 2.1, 4.2]:  # goo blobs
		_ball(g, 0.035, Vector3(cos(a) * 0.09, -0.04, sin(a) * 0.09), _mat("goo", Color("2a70c0"), Color("3a88d8"), 0.0, 0.2))
	_cyl(g, 0.04, 0.045, 0.03, Vector3(0, 0.1, 0), _steel(), Vector3.ZERO, 8)         # cap
	_cyl(g, 0.012, 0.012, 0.03, Vector3(0, 0.125, 0), _glow(Color("60c0ff"), 2.0))


static func _prox(g: Node3D) -> void:
	var body := _mat("minered", Color("6a2620"), Color("5a201a"), 0.2, 0.6)
	_cyl(g, 0.15, 0.17, 0.05, Vector3(0, -0.02, 0), body, Vector3.ZERO, 12)            # disc
	_cyl(g, 0.11, 0.11, 0.012, Vector3(0, 0.01, 0), _steel(), Vector3.ZERO, 12)        # top plate
	for i in 3:  # sensor prongs
		var a := TAU * i / 3.0
		_cyl(g, 0.006, 0.008, 0.05, Vector3(cos(a) * 0.07, 0.035, sin(a) * 0.07), _steel())
	_ball(g, 0.03, Vector3(0, 0.02, 0), _glow(Color("ff3020"), 2.5), Vector3(1, 0.6, 1))  # red eye


static func _remote(g: Node3D) -> void:
	var yellow := _mat("hornet", Color("d0a420"), Color("c09418"), 0.1, 0.55)
	_cyl(g, 0.15, 0.17, 0.05, Vector3(0, -0.02, 0), yellow, Vector3.ZERO, 12)          # disc
	for i in 4:  # black hazard wedges round the rim
		var a := TAU * i / 4.0
		_box(g, Vector3(0.03, 0.052, 0.04), Vector3(cos(a) * 0.15, -0.02, sin(a) * 0.15), _polymer(), Vector3(0, -rad_to_deg(a), 0))
	_box(g, Vector3(0.09, 0.03, 0.07), Vector3(0, 0.02, 0), _polymer())                 # receiver box
	_cyl(g, 0.004, 0.004, 0.14, Vector3(0.03, 0.1, 0.02), _steel())                    # antenna
	_ball(g, 0.014, Vector3(-0.025, 0.04, 0), _glow(Color("40ff60"), 2.5))             # status light
