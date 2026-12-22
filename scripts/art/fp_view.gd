extends RefCounted
## How the first-person gun and gloves look: the viewmodel material (shaders/viewmodel.gdshader)
## in place of the plain painted one, glass in the scopes, and how each gun sits in the view from
## the hip. Looks only: aimed, every gun is exactly where player.gd puts it.
##
##   gun.transform = FpView.hold(id, ads)     # gun inside gun_mesh, ads 0..1
##   FpView.dress(gun, id, fit, world)        # once per gun node
##   FpView.dress_hand(hand, "r", fit, world)

const SHADER := preload("res://shaders/viewmodel.gdshader")
const GLASS := preload("res://shaders/scope_glass.gdshader")
const BASE := Vector3(0, -0.02, 0)

## Hip pose: [move, turn in degrees] on top of player.gd's. The muzzle turns in towards the
## crosshair, which swings the stock out of the corner and shows the gun's side and both hands.
const HIP := [Vector3(0.0, 0.022, -0.03), Vector3(2.5, 6.0, 0.0)]
const HIP_OF := {
	"pistol": [Vector3(-0.012, 0.045, -0.03), Vector3(2.0, 6.0, 0.0)],
	"revolver": [Vector3(-0.012, 0.045, -0.03), Vector3(2.0, 6.0, 0.0)],
	"sheriff": [Vector3(-0.012, 0.045, -0.03), Vector3(2.0, 6.0, 0.0)],
	"hornet": [Vector3(-0.012, 0.045, -0.03), Vector3(2.0, 6.0, 0.0)],
	"machete": [Vector3.ZERO, Vector3.ZERO],
	"pan": [Vector3.ZERO, Vector3.ZERO],
}

## Blades and pans are swung with one hand (the left would hold the blade).
const ONE_HAND := ["machete", "pan"]

## Scope eyepieces in the model's own space: [centre, radius].
const LENS := {
	"rifle": [Vector3(0.2775, 0.3165, 0.0), 0.046],
	"sniper": [Vector3(0.543, 0.152, 0.017), 0.027],
	"longhorn": [Vector3(0.396, 0.1855, 0.0), 0.0275],
	"crossbow": [Vector3(0.3, 0.235, 0.0), 0.042],
}

static var _mats := {}   # key -> ShaderMaterial, shared by every copy of a gun


static func hold(id: String, ads: float) -> Transform3D:
	var h: Array = HIP_OF.get(id, HIP)
	var t := ads * ads * (3.0 - 2.0 * ads)
	var turn: Vector3 = (h[1] as Vector3) * (1.0 - t) * (PI / 180.0)
	return Transform3D(Basis.from_euler(turn), BASE + (h[0] as Vector3) * (1.0 - t))


## Light level and colour for the studio reflection, from the map's own environment.
static func _room(mat: ShaderMaterial, world: World3D) -> void:
	var env: Environment = world.environment if world else null
	var level := 0.5
	var tint := Color.WHITE
	if env:
		level = 0.5 / clampf(env.tonemap_exposure, 0.4, 2.0)
		var c := env.ambient_light_color
		var top := maxf(maxf(c.r, c.g), maxf(c.b, 0.01))
		tint = Color.WHITE.lerp(Color(c.r / top, c.g / top, c.b / top), 0.35)
	mat.set_shader_parameter("room_light", level)
	mat.set_shader_parameter("room_tint", Vector3(tint.r, tint.g, tint.b))


## fit: gun_grip.gd's result, for the shadows the hands throw on the gun.
static func dress(gun: Node3D, id: String, fit: Dictionary, world: World3D, two_hands := true) -> void:
	if gun.has_meta("fp_dressed"):
		return
	gun.set_meta("fp_dressed", true)
	var wear_path := "res://assets/weapons/wear/%s.webp" % id
	if not ResourceLoader.exists(wear_path):
		return
	for c in gun.get_children():
		var mi := c as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i) as BaseMaterial3D
			if src == null or src.albedo_texture == null:
				continue
			var key := "%s/%d/%s" % [id, i, two_hands]
			if not _mats.has(key):
				var m := ShaderMaterial.new()
				m.shader = SHADER
				m.set_shader_parameter("albedo_tex", src.albedo_texture)
				m.set_shader_parameter("mr_tex", src.roughness_texture)
				m.set_shader_parameter("normal_tex", src.normal_texture)
				m.set_shader_parameter("wear_tex", load(wear_path))
				m.set_shader_parameter("has_wear", true)
				m.set_shader_parameter("to_local", Projection(mi.transform))
				_touch_gun(m, fit, two_hands)
				_mats[key] = m
			_room(_mats[key], world)
			mi.set_surface_override_material(i, _mats[key])
		if LENS.has(id) and gun.get_node_or_null("Lens") == null:
			_add_lens(gun, mi, LENS[id], world)


static func _add_lens(gun: Node3D, mi: MeshInstance3D, l: Array, world: World3D) -> void:
	var q := QuadMesh.new()
	q.size = Vector2.ONE * float(l[1]) * 2.0
	var g := MeshInstance3D.new()
	g.name = "Lens"
	g.mesh = q
	if not _mats.has("glass"):
		_mats["glass"] = ShaderMaterial.new()
		(_mats["glass"] as ShaderMaterial).shader = GLASS
	_room(_mats["glass"], world)
	g.material_override = _mats["glass"]
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# the model's back is +X; a quad faces +Z
	g.transform = mi.transform * Transform3D(Basis(Vector3.UP, PI / 2), l[0])
	gun.add_child(g)


## Palms and fingers darken the gun under them.
static func _touch_gun(m: ShaderMaterial, fit: Dictionary, two_hands: bool) -> void:
	var a := [Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]
	var b := [Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]
	var r: Transform3D = fit.r
	var l: Transform3D = fit.l
	var r0 := r * Vector3(0, -0.03, -0.03)
	var r1 := r * Vector3(0, -0.03, -0.1)
	a[0] = Vector4(r0.x, r0.y, r0.z, 0.085)
	b[0] = Vector4(r1.x, r1.y, r1.z, 0.75)
	if two_hands:
		var l0 := l * Vector3(0, -0.02, -0.02)
		var l1 := l * Vector3(0, -0.02, -0.12)
		a[1] = Vector4(l0.x, l0.y, l0.z, 0.085)
		b[1] = Vector4(l1.x, l1.y, l1.z, 0.75)
	m.set_shader_parameter("touch_a", a)
	m.set_shader_parameter("touch_b", b)


## The glove (and its gauntlet) wear the same material; the side against the gun goes dark.
static func dress_hand(hand: Node3D, side: String, base: StandardMaterial3D, world: World3D) -> void:
	var key := "hand/" + side
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter("albedo_tex", base.albedo_texture)
		m.set_shader_parameter("mr_tex", base.roughness_texture)
		m.set_shader_parameter("normal_tex", base.normal_texture)
		m.set_shader_parameter("tint", Vector3(0.8, 0.77, 0.72))
		m.set_shader_parameter("lift", Vector3(0.014, 0.0125, 0.0105))
		m.set_shader_parameter("to_local", Projection(hand.get_meta("hand_from_sk") as Transform3D))
		_mats[key] = m
	_room(_mats[key], world)
	for n in hand.find_children("*", "MeshInstance3D", true, false):
		if n.name != "Cuff":
			(n as MeshInstance3D).material_override = _mats[key]


## on: how firmly the hand is on the gun (0 while it is away reloading).
static func hand_shadow(side: String, fit: Dictionary, tip: float, on: float) -> void:
	var m: ShaderMaterial = _mats.get("hand/" + side)
	if m == null:
		return
	var inv := (fit[side] as Transform3D).affine_inverse()
	var g := inv * Vector3(0, -0.01, 0.0)
	var h := inv * Vector3(0, -0.1, 0.03)
	if side == "l":
		var z := (fit.l as Transform3D).origin.z
		g = inv * Vector3(0, (fit.l as Transform3D).origin.y + 0.05, z + 0.02)
		h = inv * Vector3(0, (fit.l as Transform3D).origin.y + 0.05, z - 0.18)
	m.set_shader_parameter("touch_a", [Vector4(g.x, g.y, g.z, 0.075), Vector4.ZERO, Vector4.ZERO])
	m.set_shader_parameter("touch_b", [Vector4(h.x, h.y, h.z, 0.8 * on), Vector4.ZERO, Vector4.ZERO])


## Sleeves: the same material round the fighter's own textures, keeping its battle damage pass.
static func dress_sleeves(arms: Node3D, char_id: String, world: World3D) -> void:
	for n in arms.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.get_surface_override_material_count():
			var src := mi.get_active_material(i) as BaseMaterial3D
			if src == null or src.albedo_texture == null:
				continue
			var key := "sleeve/%s/%s/%d" % [char_id, mi.name, i]
			if not _mats.has(key):
				var m := ShaderMaterial.new()
				m.shader = SHADER
				m.set_shader_parameter("albedo_tex", src.albedo_texture)
				m.set_shader_parameter("tint", Vector3(src.albedo_color.r, src.albedo_color.g, src.albedo_color.b))
				m.set_shader_parameter("lift", Vector3(0.008, 0.008, 0.008))
				if src.roughness_texture:
					m.set_shader_parameter("mr_tex", src.roughness_texture)
				else:
					m.set_shader_parameter("plain_cloth", true)
				if src.normal_enabled and src.normal_texture:
					m.set_shader_parameter("normal_tex", src.normal_texture)
				_mats[key] = m
			var mat: ShaderMaterial = _mats[key]
			mat.next_pass = src.next_pass
			_room(mat, world)
			mi.set_surface_override_material(i, mat)
