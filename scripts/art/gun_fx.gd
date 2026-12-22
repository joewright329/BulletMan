extends RefCounted
## Gun effects on every shot: a muzzle flash (a star of burning gas at the muzzle plus
## tongues of it along the barrel, sized per gun), hot grains, a puff of smoke, a flash of light,
## and a brass shell casing kicked out of the side that bounces on the floor.
##
##   GunFx.muzzle(muzzle_node, offset, weapon_id)
##   GunFx.eject(gun_node, weapon_id)
##   GunFx.tracer(parent, from, to)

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
	front.mesh = Tex.quad(k * 1.3)
	front.material_override = Tex.flash_mat("flash_front%d" % (randi() % 3), col * 1.15, true)
	front.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(front)
	front.position = Vector3(0, 0, -k * 0.12)
	# Tongues of burning gas along the barrel, crossed so they show from any side.
	var pick := randi() % 3
	for i in 2:
		var t := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(k * 0.85, k * 1.9)
		t.mesh = q
		t.material_override = Tex.flash_mat("flash_side%d" % ((pick + i) % 3), col * 1.15, false)
		t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(t)
		t.basis = Basis(Vector3.BACK, i * PI * 0.5) * Basis(Vector3.RIGHT, -PI * 0.5)   # quad's up runs out along -Z
		t.position = Vector3(0, 0, -k * 0.9)
	var light := OmniLight3D.new()
	light.light_color = col
	light.light_energy = 1.1 + s * 3.4
	light.omni_range = 3.0 + s * 7.0
	light.shadow_enabled = false
	root.add_child(light)
	light.position = Vector3(0, 0, -k * 0.6)
	root.get_tree().create_timer(flash_time).timeout.connect(root.queue_free)
	var scene := at.get_tree().current_scene
	var out := -at.global_basis.z.normalized()
	if s >= 0.32 and wid != "railgun":   # the big guns spit burning grains
		var g := Tex.burst(scene, root.global_position, Tex.streak(0.01, 0.12), Tex.glow_mat(), int(s * 22.0), 0.22)
		g.lifetime_randomness = 0.6
		g.particle_flag_align_y = true
		g.direction = out
		g.spread = 14.0
		g.initial_velocity_min = 5.0
		g.initial_velocity_max = 14.0
		g.damping_min = 10.0
		g.damping_max = 20.0
		g.gravity = Vector3(0, -6, 0)
		g.color_ramp = Tex.ramp([[0.0, Color(2.5, 1.9, 1.0, 1.0)], [0.5, Color(2.0, 0.9, 0.2, 1.0)], [1.0, Color(0.9, 0.2, 0.0, 0.0)]])
	# Smoke that rolls out of the muzzle, slows and drifts up as it thins.
	var n: int = SMOKE.get(wid, 1 if randf() < 0.35 else 0)
	if n > 0:
		var p := Tex.burst(scene, root.global_position, Tex.quad(0.18 + s * 0.45), Tex.particle_mat(Tex.puff(8), true), n, 1.2)
		p.lifetime_randomness = 0.4
		p.direction = out
		p.spread = 14.0
		p.initial_velocity_min = 0.6
		p.initial_velocity_max = 2.6
		p.damping_min = 2.5
		p.damping_max = 4.0
		p.gravity = Vector3(0, 0.5, 0)
		p.angle_max = 360.0
		p.scale_amount_min = 0.7
		p.scale_amount_max = 1.2
		p.scale_amount_curve = Tex.curve([[0.0, 0.4], [1.0, 1.7]])
		p.color_ramp = Tex.ramp([[0.0, Color(0.8, 0.79, 0.77, 0.4)], [0.5, Color(0.82, 0.81, 0.79, 0.22)], [1.0, Color(0.85, 0.84, 0.82, 0.0)]])


static var _dash: Mesh
static var _wake: Mesh


## A bullet's streak: a bright pointed dash that flies from a to b, and a thin line of
## disturbed air behind it that fades in a blink.
static func tracer(parent: Node, a: Vector3, b: Vector3) -> void:
	var length := a.distance_to(b)
	if length < 0.5 or parent == null or not parent.is_inside_tree():
		return
	if _dash == null:
		_dash = Tex.streak(0.05, 1.0)
		_wake = Tex.streak(0.016, 1.0)
	var dir := (b - a) / length
	var turn := Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT) * Basis(Vector3.RIGHT, -PI * 0.5)
	var dash := minf(length * 0.6, 7.0)
	var parts := [[_dash, dash, Color(2.6, 1.9, 0.9, 1.0)], [_wake, length, Color(1.0, 0.75, 0.42, 0.3)]]
	for i in 2:
		var m := MeshInstance3D.new()
		m.mesh = parts[i][0]
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.albedo_color = parts[i][2]
		m.material_override = mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(m)
		m.global_transform = Transform3D(turn.scaled_local(Vector3(1, parts[i][1], 1)), a + dir * float(parts[i][1]) * 0.5)
		var tw := m.create_tween()
		if i == 0:
			tw.tween_property(m, "global_position", b - dir * dash * 0.5, clampf(length / 400.0, 0.03, 0.12))
		else:
			tw.tween_property(mat, "albedo_color:a", 0.0, 0.14)
		tw.tween_callback(m.queue_free)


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
