extends RefCounted
## Unlockable hats, built in code (original designs, no downloaded models).
## A hat sits on a fighter's head and follows the Head bone, so it bobs with the
## walk, grows with Big Heads and flies off when its wearer dies.
##
##   const Hats := preload("res://scripts/art/hats.gd")
##   Hats.put_on(model, "tophat")           # model = characters.gd build()
##   Hats.knock_off(scene_root, model, dir)  # death: the hat goes flying
##
## Every hat is modelled for a head 0.2 m wide, with its origin where it rests
## on the crown, +Y up and -Z forward (the way the fighter faces). put_on()
## measures each fighter's head and scales the hat to fit.

const IDS := ["none", "party", "propeller", "fez", "cone", "duck", "viking",
	"tophat", "sombrero", "pirate", "crown", "halo"]

const NAMES := {
	"none": "No Hat",
	"party": "Party Hat",
	"propeller": "Propeller Beanie",
	"fez": "Fez",
	"cone": "Traffic Cone",
	"duck": "Rubber Duck",
	"viking": "Viking Helmet",
	"tophat": "Really Big Top Hat",
	"sombrero": "Sombrero",
	"pirate": "Pirate Hat",
	"crown": "Crown",
	"halo": "Halo",
}

## How each hat is earned (scripts/profile.gd checks these).
##   rank: reach this rank · stat: reach n of a lifetime stat
const UNLOCKS := {
	"none": {"rank": 1},
	"party": {"rank": 1},
	"propeller": {"rank": 2},
	"fez": {"rank": 3},
	"cone": {"stat": "kills", "n": 50},
	"duck": {"stat": "matches", "n": 10},
	"viking": {"stat": "melee_kills", "n": 20},
	"tophat": {"rank": 5},
	"sombrero": {"rank": 7},
	"pirate": {"rank": 9},
	"crown": {"stat": "wins", "n": 10},
	"halo": {"stat": "headshots", "n": 50},
}

const HEAD_W := 0.2   # the head width the hats are modelled for
const Wobble := preload("res://scripts/art/hat_wobble.gd")

static var _fits := {}   # character id -> {"at": Vector3, "w": float} (root space)
static var _mats := {}


# ---------------------------------------------------------------- wearing

## Puts hat `id` on a fighter built by characters.gd (replacing any hat already
## there). "none" or "" just takes the hat off. Returns the hat node.
static func put_on(model: Node3D, id: String) -> Node3D:
	take_off(model)
	if id == "" or id == "none" or not NAMES.has(id) or model == null:
		return null
	var sk: Skeleton3D = model.get_meta("skeleton") if model.has_meta("skeleton") else null
	var hat := build(id)
	hat.name = "Hat"
	var cid := str(model.name).trim_prefix("Character_")
	var fit := _fit(cid, model, sk)
	var s := float(fit["w"]) / HEAD_W
	var want := Transform3D(Basis.from_scale(Vector3.ONE * s), fit["at"])   # in model (root) space
	if sk and sk.find_bone("Head") >= 0:
		var hb := sk.find_bone("Head")
		var att := BoneAttachment3D.new()
		att.name = "HatMount"
		att.bone_name = "Head"
		sk.add_child(att)
		# The attachment sits at the head bone; place the hat relative to its rest.
		# Where the head was when the mesh was bound to it (Meshy's rest pose is tilted
		# differently, which left hats hanging in the air).
		var bind := _head_bind(model, sk)
		if bind.is_empty():
			hat.transform = (_chain(model, sk) * sk.get_bone_global_rest(hb)).affine_inverse() * want
		else:
			hat.transform = (bind["pose"] as Transform3D) * FLIP * want
		att.add_child(hat)
	else:
		var head: Node3D = model.find_child("Head", true, false) as Node3D
		var parent: Node3D = head if head else model
		hat.transform = _chain(model, parent).affine_inverse() * want
		parent.add_child(hat)
	model.set_meta("hat", hat)
	model.set_meta("hat_id", id)
	return hat


const FLIP := Transform3D(Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1)), Vector3.ZERO)   # the sculpts face +Z


## The sculpted mesh and its bind pose for the Head bone ({} for blocky fighters).
static func _head_bind(model: Node3D, sk: Skeleton3D) -> Dictionary:
	if sk == null:
		return {}
	var hb := sk.find_bone("Head")
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var skin: Skin = (n as MeshInstance3D).skin
		if skin == null:
			continue
		for i in skin.get_bind_count():
			if skin.get_bind_name(i) == &"Head" or (skin.get_bind_name(i) == &"" and skin.get_bind_bone(i) == hb):
				return {"mesh": n, "pose": skin.get_bind_pose(i)}
	return {}


static func take_off(model: Node3D) -> void:
	if model == null or not model.has_meta("hat"):
		return
	var old = model.get_meta("hat")
	if is_instance_valid(old):
		var mount: Node = old.get_parent()
		old.queue_free()
		if mount is BoneAttachment3D:
			mount.queue_free()
	model.remove_meta("hat")
	model.remove_meta("hat_id")


## Death: a copy of the hat tumbles away from where it was and lies there a while.
static func knock_off(root: Node, model: Node3D, dir: Vector3, headshot := false) -> void:
	if model == null or not model.has_meta("hat") or not is_instance_valid(model.get_meta("hat")):
		return
	var hat: Node3D = model.get_meta("hat")
	if not hat.is_inside_tree():
		return
	var id := str(model.get_meta("hat_id", ""))
	var xf := hat.global_transform
	var s := xf.basis.get_scale()
	var body := RigidBody3D.new()
	body.collision_layer = 0
	body.collision_mask = 1
	body.mass = 0.4
	body.angular_damp = 0.6
	root.add_child(body)
	body.global_transform = Transform3D(xf.basis.orthonormalized(), xf.origin)
	var copy := build(id)
	copy.scale = s
	for n in copy.find_children("*", "Node3D", true, false):   # no spinning props on the floor
		if n.get_script() == Wobble:
			n.set_script(null)
	body.add_child(copy)
	var size := _size_of(id) * s
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size.max(Vector3.ONE * 0.06)
	shape.shape = box
	shape.position = Vector3(0, size.y * 0.5, 0)
	body.add_child(shape)
	var flat := Vector3(dir.x, 0, dir.z)
	flat = flat.normalized() if flat.length() > 0.05 else Vector3.ZERO
	var push := flat * (3.5 if headshot else 2.0) + Vector3.UP * (5.5 if headshot else 3.0)
	body.linear_velocity = push
	body.angular_velocity = Vector3(randf_range(-6, 6), randf_range(-4, 4), randf_range(-6, 6))
	var tw := body.create_tween()
	tw.tween_interval(8.0)
	tw.tween_property(copy, "scale", Vector3.ONE * 0.001, 0.6)
	tw.tween_callback(body.queue_free)


## Rough size of each hat (metres, for a 0.2 m head), for the knocked-off copy's collider.
static func _size_of(id: String) -> Vector3:
	match id:
		"tophat": return Vector3(0.62, 1.15, 0.62)
		"sombrero": return Vector3(0.7, 0.28, 0.7)
		"cone": return Vector3(0.26, 0.36, 0.26)
		"party": return Vector3(0.18, 0.3, 0.18)
		"halo": return Vector3(0.3, 0.05, 0.3)
	return Vector3(0.24, 0.16, 0.24)


## Where a fighter's head top is and how wide the head is, measured once from
## the mesh in its rest pose. Hats sit on the skull (not on any headwear the
## fighter already has, which sticks up through or under them).
static func _fit(cid: String, model: Node3D, sk: Skeleton3D) -> Dictionary:
	if _fits.has(cid):
		return _fits[cid]
	var fit := {"at": Vector3(0, 1.8, 0), "w": HEAD_W}
	var head_y := -1.0
	var hx := 0.0
	var hz := 0.0
	var bind := _head_bind(model, sk)
	if not bind.is_empty():
		var hp := FLIP * (bind["pose"] as Transform3D).affine_inverse().origin
		head_y = hp.y
		hx = hp.x
		hz = hp.z
	elif sk and sk.find_bone("Head") >= 0:
		var hp := (_chain(model, sk) * sk.get_bone_global_rest(sk.find_bone("Head"))).origin
		head_y = hp.y
		hx = hp.x
		hz = hp.z
	else:
		var head: Node3D = model.find_child("Head", true, false) as Node3D
		if head:
			var hp := _chain(model, head).origin
			head_y = hp.y
			hx = hp.x
			hz = hp.z
	# Gather the mesh points above the head bone (root space).
	var pts := PackedVector3Array()
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		# A skinned mesh is drawn where its bones put it, whatever node it hangs under.
		var xf := FLIP if not bind.is_empty() and mi == bind["mesh"] else _chain(model, mi)
		for si in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(si)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			for i in range(0, verts.size(), 2):
				var v := xf * verts[i]
				if v.y > head_y - 0.02:
					pts.append(v)
	if pts.size() > 20 and head_y > 0.0:
		var top := head_y
		for v in pts:
			top = maxf(top, v.y)
		# Head width: the widest x spread just above the head bone, near its centre
		# line (shoulders and hat brims further out are ignored).
		var band_lo := head_y + 0.03
		var band_hi := head_y + minf(0.16, (top - head_y) * 0.6)
		var xmin := INF
		var xmax := -INF
		for v in pts:
			if v.y > band_lo and v.y < band_hi and absf(v.z - hz) < 0.2 and absf(v.x - hx) < 0.25:
				xmin = minf(xmin, v.x)
				xmax = maxf(xmax, v.x)
		var w := clampf(xmax - xmin, 0.17, 0.26) if xmax > xmin else HEAD_W
		var crown: float = top
		var tweak: Dictionary = FIT_TWEAKS.get(cid, {})
		if tweak.has("crown"):   # the skull top, for fighters who already wear something tall
			crown = head_y + float(tweak["crown"])
		w *= float(tweak.get("w", 1.0))
		fit = {"at": Vector3(hx, crown - 0.015, hz + float(tweak.get("z", 0.0))), "w": w}
	_fits[cid] = fit
	return fit


## Per-fighter fit: crown = where a hat rests above the head bone (metres; shoulders, spines
## and combs can stand higher than the skull), z = skull centre from the bone (- is forward).
const FIT_TWEAKS := {
	"chef": {"crown": 0.46}, "sheriff": {"crown": 0.28}, "fish": {"crown": 0.27, "z": -0.05},
	"ape": {"crown": 0.25, "z": -0.09}, "businessman": {"crown": 0.28, "z": -0.08},
	"skeleton": {"crown": 0.32, "z": -0.05}, "alien": {"crown": 0.31}, "chicken": {"crown": 0.28, "z": -0.02},
	"hitari": {"crown": 0.32, "z": -0.05}, "wizard": {"crown": 0.38},
}


## Transform of `node` in `root`'s space (works before either is in the tree).
static func _chain(root: Node3D, node: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var n: Node = node
	while n and n != root:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf


# ---------------------------------------------------------------- the hats

static func build(id: String) -> Node3D:
	var h := Node3D.new()
	h.name = "Hat_" + id
	match id:
		"party": _party(h)
		"propeller": _propeller(h)
		"fez": _fez(h)
		"cone": _cone(h)
		"duck": _duck(h)
		"viking": _viking(h)
		"tophat": _tophat(h)
		"sombrero": _sombrero(h)
		"pirate": _pirate(h)
		"crown": _crown(h)
		"halo": _halo(h)
	for n in h.find_children("*", "GeometryInstance3D", true, false):
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return h


static func _mat(key: String, col: Color, rough := 0.7, metal := 0.0, tex: Texture2D = null, glow := 0.0) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if tex:
		m.albedo_texture = tex
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = glow
	_mats[key] = m
	return m


## A soft woven/felt look: fine noise, so cloth hats don't read as plastic.
static func _cloth(key: String, a: Color, b: Color, stripes := 0, stripe_col := Color.WHITE) -> Texture2D:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = key.hash()
	for y in 64:
		for x in 64:
			var c := a.lerp(b, rng.randf() * 0.6 + 0.2 * sin(float(x + y) * 0.9) * 0.5)
			if stripes > 0 and int(floor(float(x + y) / 64.0 * stripes * 2.0)) % 2 == 1:
				c = stripe_col.lerp(c, 0.12)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _cyl(parent: Node3D, r_top: float, r_bot: float, h: float, y: float, mat: Material, segs := 28) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = segs
	c.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = c
	mi.material_override = mat
	mi.position = Vector3(0, y + h * 0.5, 0)
	parent.add_child(mi)
	return mi


static func _ball(parent: Node3D, r: float, at: Vector3, mat: Material, sc := Vector3.ONE) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 20
	s.rings = 10
	var mi := MeshInstance3D.new()
	mi.mesh = s
	mi.material_override = mat
	mi.position = at
	mi.scale = sc
	parent.add_child(mi)
	return mi


static func _dome(parent: Node3D, r: float, y: float, mat: Material, sc := Vector3.ONE) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r
	s.is_hemisphere = true
	s.radial_segments = 24
	s.rings = 8
	var mi := MeshInstance3D.new()
	mi.mesh = s
	mi.material_override = mat
	mi.position = Vector3(0, y, 0)
	mi.scale = sc
	parent.add_child(mi)
	return mi


static func _box(parent: Node3D, size: Vector3, at: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = b
	mi.material_override = mat
	mi.position = at
	mi.rotation = rot
	parent.add_child(mi)
	return mi


static func _torus(parent: Node3D, inner: float, outer: float, y: float, mat: Material) -> MeshInstance3D:
	var t := TorusMesh.new()
	t.inner_radius = inner
	t.outer_radius = outer
	t.rings = 32
	t.ring_segments = 10
	var mi := MeshInstance3D.new()
	mi.mesh = t
	mi.material_override = mat
	mi.position = Vector3(0, y, 0)
	parent.add_child(mi)
	return mi


# Party hat: a striped cone with a pom-pom, worn at a jaunty angle.
static func _party(h: Node3D) -> void:
	var tilt := Node3D.new()
	tilt.rotation = Vector3(0.12, 0, -0.22)
	tilt.position = Vector3(0.02, -0.01, 0)
	h.add_child(tilt)
	var tex := _cloth("party", Color("e8338a"), Color("c81f72"), 4, Color("ffd23a"))
	_cyl(tilt, 0.004, 0.075, 0.24, 0.0, _mat("party", Color.WHITE, 0.55, 0.0, tex), 24)
	_ball(tilt, 0.026, Vector3(0, 0.245, 0), _mat("pom", Color("37d7e8"), 0.95))
	_torus(tilt, 0.068, 0.082, 0.004, _mat("partyrim", Color("ffd23a"), 0.5, 0.2))


# Propeller beanie: four-colour cap, a little button and a propeller that spins.
static func _propeller(h: Node3D) -> void:
	var img := Image.create(64, 8, false, Image.FORMAT_RGBA8)
	var cols := [Color("d8262a"), Color("2a6fd8"), Color("f2c418"), Color("2aa84a")]
	for x in 64:
		for y in 8:
			img.set_pixel(x, y, cols[x / 16])
	img.generate_mipmaps()
	_dome(h, 0.112, -0.035, _mat("beanie", Color.WHITE, 0.85, 0.0, ImageTexture.create_from_image(img)), Vector3(1, 1.05, 1.05))
	_cyl(h, 0.115, 0.115, 0.018, -0.04, _mat("beanieband", Color("1b1b1d"), 0.8))
	_cyl(h, 0.008, 0.008, 0.06, 0.06, _mat("prop_stem", Color("c9c9c9"), 0.3, 0.8))
	var spin := Node3D.new()
	spin.name = "Spinner"
	spin.position = Vector3(0, 0.12, 0)
	spin.set_script(Wobble)
	spin.set("spin", 14.0)
	h.add_child(spin)
	var blade := _mat("prop_blade", Color("e23b3b"), 0.45, 0.1)
	_box(spin, Vector3(0.24, 0.006, 0.035), Vector3(0, 0, 0), blade, Vector3(0, 0, 0.18))
	_box(spin, Vector3(0.035, 0.006, 0.24), Vector3(0, 0, 0), _mat("prop_blade2", Color("3b7fe2"), 0.45, 0.1), Vector3(0.18, 0, 0))
	_ball(spin, 0.016, Vector3.ZERO, _mat("prop_cap", Color("f2c418"), 0.4, 0.3))


# Fez: deep red felt, black tassel hanging off the top.
static func _fez(h: Node3D) -> void:
	var felt := _mat("fez", Color.WHITE, 0.9, 0.0, _cloth("fez", Color("a5161c"), Color("7d0f14")))
	var tilt := Node3D.new()
	tilt.rotation = Vector3(0, 0, -0.1)
	h.add_child(tilt)
	_cyl(tilt, 0.068, 0.088, 0.13, -0.025, felt, 28)
	_cyl(tilt, 0.012, 0.012, 0.012, 0.105, _mat("fezbtn", Color("141414"), 0.6))
	var tassel := _mat("tassel", Color("121212"), 0.95)
	var cord := _box(tilt, Vector3(0.008, 0.006, 0.09), Vector3(0, 0.11, 0.045), tassel)
	cord.rotation.x = 0.1
	var tail := _cyl(tilt, 0.006, 0.02, 0.07, 0.0, tassel, 10)
	tail.position = Vector3(0, 0.07, 0.09)


# Traffic cone: orange with reflective stripes, square rubber base.
static func _cone(h: Node3D) -> void:
	var orange := _mat("cone", Color("f2621b"), 0.55)
	var white := _mat("cone_stripe", Color("f2f2ec"), 0.3, 0.0, null, 0.15)
	_box(h, Vector3(0.24, 0.025, 0.24), Vector3(0, -0.005, 0), _mat("cone_base", Color("1d1d1f"), 0.9))
	_cyl(h, 0.018, 0.1, 0.34, 0.0, orange, 24)
	_cyl(h, 0.048, 0.06, 0.04, 0.15, white, 24)
	_cyl(h, 0.073, 0.083, 0.035, 0.06, white, 24)


# Rubber duck: sitting right on top of the head, looking forward.
static func _duck(h: Node3D) -> void:
	var yellow := _mat("duck", Color("ffd21f"), 0.25, 0.0)
	_ball(h, 0.1, Vector3(0, 0.06, 0.02), yellow, Vector3(1.0, 0.72, 1.3))
	_ball(h, 0.055, Vector3(0, 0.16, -0.075), yellow)
	var tail := _ball(h, 0.04, Vector3(0, 0.1, 0.13), yellow, Vector3(1, 0.6, 1.4))
	tail.rotation.x = -0.6
	_ball(h, 0.03, Vector3(0, 0.15, -0.13), _mat("beak", Color("ff7a1a"), 0.3), Vector3(1.3, 0.55, 1.2))
	var eye := _mat("duck_eye", Color("0d0d0d"), 0.1)
	_ball(h, 0.011, Vector3(0.033, 0.18, -0.11), eye)
	_ball(h, 0.011, Vector3(-0.033, 0.18, -0.11), eye)
	for sx in [-1.0, 1.0]:
		var wing := _ball(h, 0.04, Vector3(0.085 * sx, 0.07, 0.03), yellow, Vector3(0.45, 0.6, 1.1))
		wing.rotation.z = 0.3 * sx


# Viking helmet: hammered iron dome, bronze rim and nose guard, two big horns.
static func _viking(h: Node3D) -> void:
	var iron := _mat("viking", Color.WHITE, 0.45, 0.85, _cloth("viking", Color("7d7f82"), Color("5a5c60")))
	var bronze := _mat("bronze", Color("a8742c"), 0.4, 0.9)
	_dome(h, 0.115, -0.05, iron, Vector3(1, 1.05, 1.08))
	_torus(h, 0.108, 0.125, -0.045, bronze)
	_box(h, Vector3(0.016, 0.07, 0.012), Vector3(0, -0.075, -0.122), bronze)
	var horn := _mat("horn", Color("efe3c4"), 0.6)
	var tip := _mat("horn_tip", Color("6e5a3e"), 0.6)
	for sx in [-1.0, 1.0]:
		var base := Node3D.new()
		base.position = Vector3(0.1 * sx, 0.0, 0.0)
		base.rotation = Vector3(0, 0, -0.95 * sx)
		h.add_child(base)
		var a := _cyl(base, 0.032, 0.04, 0.09, 0.0, horn, 14)
		var bend := Node3D.new()
		bend.position = Vector3(0, 0.085, 0)
		bend.rotation = Vector3(0, 0, 0.75 * sx)
		base.add_child(bend)
		_cyl(bend, 0.018, 0.032, 0.09, 0.0, horn, 14)
		var bend2 := Node3D.new()
		bend2.position = Vector3(0, 0.085, 0)
		bend2.rotation = Vector3(0, 0, 0.45 * sx)
		bend.add_child(bend2)
		_cyl(bend2, 0.002, 0.018, 0.06, 0.0, tip, 12)
		a.name = "Horn"


# The really big top hat: comically tall black silk, red band, gold buckle.
# It sways on top of the head as the wearer runs.
static func _tophat(h: Node3D) -> void:
	var sway := Node3D.new()
	sway.name = "Sway"
	sway.set_script(Wobble)
	sway.set("sway", 1.0)
	h.add_child(sway)
	var silk := _mat("silk", Color.WHITE, 0.32, 0.0, _cloth("silk", Color("1a1a1e"), Color("0b0b0d")))
	silk.rim_enabled = true
	silk.rim = 0.5
	silk.rim_tint = 0.2
	var brim := _cyl(sway, 0.29, 0.29, 0.022, -0.01, silk, 40)
	brim.scale = Vector3(1, 1, 0.9)
	_cyl(sway, 0.3, 0.29, 0.012, 0.0, _mat("brim_edge", Color("101012"), 0.4), 40).scale = Vector3(1, 1, 0.9)
	# Crown flares out a little towards the top, like the real thing.
	var crown := _cyl(sway, 0.19, 0.165, 1.05, 0.0, silk, 36)
	crown.scale = Vector3(1, 1, 0.9)
	_cyl(sway, 0.19, 0.19, 0.012, 1.05, _mat("top_lid", Color("141417"), 0.25), 36).scale = Vector3(1, 1, 0.9)
	var band := _cyl(sway, 0.169, 0.168, 0.13, 0.03, _mat("band", Color("9e1218"), 0.6), 36)
	band.scale = Vector3(1, 1, 0.9)
	var gold := _mat("buckle", Color("e0b040"), 0.25, 1.0)
	_box(sway, Vector3(0.1, 0.1, 0.012), Vector3(0, 0.095, -0.152), gold)
	_box(sway, Vector3(0.06, 0.06, 0.016), Vector3(0, 0.095, -0.154), _mat("band", Color("9e1218"), 0.6))
	# A playing card tucked in the band, because why not.
	var card := _box(sway, Vector3(0.06, 0.085, 0.004), Vector3(0.12, 0.13, -0.1), _mat("card", Color("f4f0e6"), 0.5))
	card.rotation = Vector3(0, -0.8, 0.25)
	var pip := _box(card, Vector3(0.02, 0.02, 0.006), Vector3.ZERO, _mat("pip", Color("c01818"), 0.4))
	pip.rotation.z = PI * 0.25


# Sombrero: huge straw brim, curled-up edge, colourful band.
static func _sombrero(h: Node3D) -> void:
	var straw := _mat("straw", Color.WHITE, 0.95, 0.0, _cloth("straw", Color("d9b46a"), Color("b48a42"), 10, Color("c99a50")))
	var brim := _cyl(h, 0.33, 0.33, 0.012, 0.0, straw, 40)
	_torus(h, 0.315, 0.35, 0.025, straw)
	var crown := _cyl(h, 0.06, 0.105, 0.2, 0.005, straw, 28)
	_dome(h, 0.06, 0.2, straw)
	_cyl(h, 0.096, 0.104, 0.035, 0.02, _mat("sombrero_band", Color.WHITE, 0.8, 0.0,
		_cloth("sbands", Color("d1202c"), Color("b81822"), 6, Color("1f9e4a"))), 28)
	var bob := _mat("bobble", Color("e8338a"), 0.95)
	for i in 10:
		var a := TAU * i / 10.0
		_ball(h, 0.016, Vector3(cos(a) * 0.35, 0.0, sin(a) * 0.35), bob)
	brim.name = "Brim"
	crown.name = "Crown"


# Pirate tricorn: black felt, three cocked-up sides, gold trim, skull badge.
static func _pirate(h: Node3D) -> void:
	var felt := _mat("tricorn", Color.WHITE, 0.85, 0.0, _cloth("tricorn", Color("1d1a1c"), Color("111012")))
	var gold := _mat("trim", Color("d8a83c"), 0.35, 0.9)
	_dome(h, 0.11, -0.03, felt, Vector3(1, 0.9, 1))
	for i in 3:
		var side := Node3D.new()
		side.rotation.y = TAU * i / 3.0 + PI
		h.add_child(side)
		var wall := _box(side, Vector3(0.26, 0.11, 0.015), Vector3(0, 0.03, -0.12), felt)
		wall.rotation.x = -0.35
		var edge := _box(side, Vector3(0.27, 0.012, 0.02), Vector3(0, 0.083, -0.14), gold)
		edge.rotation.x = -0.35
	var badge := _mat("skull", Color("efe9dc"), 0.5)
	_ball(h, 0.026, Vector3(0, 0.05, -0.145), badge, Vector3(1, 1, 0.5))
	_box(h, Vector3(0.07, 0.012, 0.01), Vector3(0, 0.02, -0.142), badge, Vector3(0, 0, 0.6))
	_box(h, Vector3(0.07, 0.012, 0.01), Vector3(0, 0.02, -0.142), badge, Vector3(0, 0, -0.6))
	var eye := _mat("skull_eye", Color("111111"), 0.5)
	_ball(h, 0.007, Vector3(0.009, 0.055, -0.158), eye)
	_ball(h, 0.007, Vector3(-0.009, 0.055, -0.158), eye)


# Crown: gold band, eight points with pearls, red velvet cap and jewels.
static func _crown(h: Node3D) -> void:
	var gold := _mat("crown_gold", Color("f0be3c"), 0.22, 1.0)
	_cyl(h, 0.105, 0.1, 0.05, -0.01, gold, 32)
	_dome(h, 0.096, 0.03, _mat("velvet", Color("8c1020"), 0.9), Vector3(1, 0.85, 1))
	var pearl := _mat("pearl", Color("f4efe6"), 0.2, 0.1)
	var gems := [_mat("ruby", Color("d0102a"), 0.05, 0.3), _mat("sapphire", Color("1a4fd0"), 0.05, 0.3), _mat("emerald", Color("12a04a"), 0.05, 0.3)]
	for i in 8:
		var a := TAU * i / 8.0
		var pt := Node3D.new()
		pt.position = Vector3(sin(a) * 0.098, 0.035, -cos(a) * 0.098)
		pt.rotation.y = -a
		h.add_child(pt)
		var spike := _cyl(pt, 0.002, 0.024, 0.07, 0.0, gold, 4)
		spike.scale = Vector3(1, 1, 0.35)
		_ball(pt, 0.012, Vector3(0, 0.075, 0), pearl)
		_ball(h, 0.012, Vector3(sin(a + 0.39) * 0.104, 0.013, -cos(a + 0.39) * 0.104), gems[i % 3], Vector3(1, 1, 0.6))
	_ball(h, 0.016, Vector3(0, 0.12, 0), gold)


# Halo: a glowing ring floating above the head.
static func _halo(h: Node3D) -> void:
	var glow := _mat("halo", Color("ffe9a0"), 0.2, 0.0, null, 3.5)
	var ring := _torus(h, 0.085, 0.105, 0.09, glow)
	ring.rotation.x = 0.12
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bob := Node3D.new()
	bob.set_script(Wobble)
	bob.set("bob", 1.0)
	h.add_child(bob)
	ring.reparent(bob, false)
	var light := OmniLight3D.new()
	light.light_color = Color("ffe6a0")
	light.light_energy = 0.4
	light.omni_range = 0.6
	light.position = Vector3(0, 0.09, 0)
	light.shadow_enabled = false
	h.add_child(light)
