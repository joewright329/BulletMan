extends RefCounted
## Gun effects on every shot: a muzzle flash (a star at the muzzle plus flame
## tongues along the barrel, sized per gun), a puff of smoke, a flash of light,
## and a brass shell casing kicked out of the side that bounces on the floor.
##
##   GunFx.muzzle(muzzle_node, offset, weapon_id)
##   GunFx.eject(gun_node, weapon_id)

const Tex := preload("res://scripts/art/fx_tex.gd")
const Bits := preload("res://scripts/art/bits.gd")
const Gfx := preload("res://scripts/gfx.gd")   # effects amount (graphics setting)

## Flash size (metres) per gun, and its colour. Guns not listed get 0.25.
const SIZE := {
	"pistol": 0.2, "hornet": 0.2, "smg": 0.22, "rifle": 0.28, "burst": 0.28, "longhorn": 0.32,
	"revolver": 0.34, "sniper": 0.48, "shotgun": 0.46, "twinbarrel": 0.52, "sheriff": 0.6,
	"minigun": 0.3, "rocket": 0.5, "bouncer": 0.32, "railgun": 0.35, "crossbow": 0.0,
	"harpoon": 0.0, "flamer": 0.0,
}
const RAIL_COLOR := Color(0.55, 0.85, 1.0)
## Smoke puffs after the shot: big guns smoke more.
const SMOKE := {"shotgun": 5, "twinbarrel": 6, "sniper": 4, "sheriff": 6, "revolver": 3, "rocket": 8, "bouncer": 3}

## Casings: [kind, delay before it comes out]. Revolvers and break-action guns keep theirs.
const CASINGS := {
	"pistol": ["small", 0.0], "hornet": ["small", 0.0], "smg": ["small", 0.0],
	"rifle": ["rifle", 0.0], "burst": ["rifle", 0.0], "longhorn": ["rifle", 0.0],
	"minigun": ["rifle", 0.0], "sniper": ["big", 0.45], "shotgun": ["shell", 0.32],
}

## How long a flash shows. Screenshot tools raise it, since software rendering is slow.
static var flash_time := 0.045

static var _casing_mesh := {}
static var _brass: StandardMaterial3D
static var _hull: StandardMaterial3D


## A flash at a muzzle. `at` is the node the flash rides on (it follows the gun
## for the instant it shows), `offset` is local to it, the barrel points along -Z.
static func muzzle(at: Node3D, offset: Vector3, wid: String) -> void:
	var s: float = SIZE.get(wid, 0.25)
	if s <= 0.0 or at == null or not at.is_inside_tree():
		return
	var col := RAIL_COLOR if wid == "railgun" else Color(1.0, 0.85, 0.6)
	var root := Node3D.new()
	at.add_child(root)
	root.position = offset
	root.rotation.z = randf() * TAU   # each shot's tongues sit at a new angle
	# A local scale undoes any scale on the gun so flashes are the same size on every gun.
	var gs := at.global_basis.get_scale()
	root.scale = Vector3(1.0 / maxf(gs.x, 0.01), 1.0 / maxf(gs.y, 0.01), 1.0 / maxf(gs.z, 0.01))
	var k := s * randf_range(0.85, 1.2)
	# The star, facing the camera.
	var front := MeshInstance3D.new()
	front.mesh = Tex.quad(k * 1.35)
	var fm := _flash_mat(Tex.star(5 + randi() % 3), col, true)
	front.material_override = fm
	front.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(front)
	front.position = Vector3(0, 0, -k * 0.15)
	# Flame tongues along the barrel, crossed so they show from any side.
	for i in 2:
		var t := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(k * 0.8, k * 1.35)
		t.mesh = q
		t.material_override = _flash_mat(Tex.tongue(7 + i), col, false)
		t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(t)
		t.rotation = Vector3(-PI * 0.5, 0, i * PI * 0.5)   # quad's up runs out along -Z
		t.position = Vector3(0, 0, -k * 0.62)
	var light := OmniLight3D.new()
	light.light_color = col
	light.light_energy = 0.8 + s * 2.0
	light.omni_range = 2.0 + s * 4.0
	light.shadow_enabled = false
	root.add_child(light)
	root.get_tree().create_timer(flash_time).timeout.connect(root.queue_free)
	# A wisp of smoke left in the air where the muzzle was.
	var n: int = SMOKE.get(wid, 1 if randf() < 0.35 else 0)
	if n > 0:
		var scene := at.get_tree().current_scene
		var p := Tex.burst(scene, root.global_position, Tex.quad(0.12 + s * 0.3), Tex.particle_mat(Tex.puff(8), true), n, 1.1)
		p.lifetime_randomness = 0.4
		p.direction = -at.global_basis.z.normalized()
		p.spread = 25.0
		p.initial_velocity_min = 0.4
		p.initial_velocity_max = 1.4
		p.damping_min = 1.5
		p.damping_max = 2.5
		p.gravity = Vector3(0, 0.5, 0)
		p.scale_amount_curve = Tex.curve([[0.0, 0.4], [1.0, 2.0]])
		p.color_ramp = Tex.ramp([[0.0, Color(0.75, 0.73, 0.7, 0.4)], [1.0, Color(0.8, 0.78, 0.75, 0.0)]])


static func _flash_mat(tex: Texture2D, col: Color, billboard: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.albedo_color = col
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	if billboard:
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	return m


## A spent casing kicked out to the right of the gun, spinning, that bounces and rests.
## gun: the gun model node (barrel along -Z, a Muzzle marker at its tip).
static func eject(gun: Node3D, wid: String, carrier_velocity := Vector3.ZERO) -> void:
	if not CASINGS.has(wid) or gun == null or not gun.is_inside_tree():
		return
	if randf() > Gfx.fx_scale():   # lower graphics settings: fewer shells
		return
	var c: Array = CASINGS[wid]
	if float(c[1]) > 0.0:
		var ref: WeakRef = weakref(gun)   # the gun may be dropped or swapped before the shell comes out
		gun.get_tree().create_timer(float(c[1])).timeout.connect(func() -> void:
			var g = ref.get_ref()
			if g and (g as Node3D).is_inside_tree():
				_eject_now(g, String(c[0]), carrier_velocity))
	else:
		_eject_now(gun, String(c[0]), carrier_velocity)


static func _eject_now(gun: Node3D, kind: String, carrier_velocity: Vector3) -> void:
	_casing_mats()
	var muzzle := gun.get_node_or_null("Muzzle") as Node3D
	var tip := muzzle.position if muzzle else Vector3(0, 0.04, -0.5)
	# The ejection port: a third of the way from the grip to the muzzle, on the right.
	var port := gun.global_transform * Vector3(0.035, tip.y + 0.01, tip.z * 0.3)
	var b := gun.global_basis.orthonormalized()
	var v := b.x * randf_range(1.6, 2.6) + Vector3.UP * randf_range(1.4, 2.3) + b.z * randf_range(0.2, 0.7)
	v += carrier_velocity * 0.8
	var spin := Vector3(randf_range(-25, 25), randf_range(-8, 8), randf_range(-25, 25))
	var bits := Bits.spawn(gun.get_tree().current_scene)
	var m: MeshInstance3D = bits.add(_casing(kind), _hull if kind == "shell" else _brass, port, v, spin, 5.0, 0.4)
	m.global_basis = b * Basis(Vector3.RIGHT, PI * 0.5)   # lying along the barrel as it leaves


static func _casing_mats() -> void:
	if _brass:
		return
	_brass = StandardMaterial3D.new()
	_brass.albedo_color = Color(0.86, 0.66, 0.3)
	_brass.metallic = 0.9
	_brass.roughness = 0.3
	_hull = StandardMaterial3D.new()
	_hull.albedo_color = Color(0.7, 0.1, 0.08)
	_hull.roughness = 0.5


static func _casing(kind: String) -> Mesh:
	if _casing_mesh.has(kind):
		return _casing_mesh[kind]
	var sizes := {"small": [0.0055, 0.022], "rifle": [0.0058, 0.045], "big": [0.008, 0.07], "shell": [0.011, 0.06]}
	var sz: Array = sizes[kind]
	var cm := CylinderMesh.new()
	cm.top_radius = sz[0] * (0.8 if kind in ["rifle", "big"] else 1.0)   # bottleneck look
	cm.bottom_radius = sz[0]
	cm.height = sz[1]
	cm.radial_segments = 8
	cm.rings = 1
	# Casings are tiny: draw them a little bigger than life so they read on screen.
	var mesh := ArrayMesh.new()
	var arrays := cm.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in verts.size():
		verts[i] *= 1.6
	arrays[Mesh.ARRAY_VERTEX] = verts
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_casing_mesh[kind] = mesh
	return mesh
