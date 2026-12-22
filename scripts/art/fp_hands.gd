extends RefCounted
## First-person gloved hands with real finger bones.
##
## The hand models are the WebXR "generic-hand" meshes (MIT licence, Amazon,
## from the @webxr-input-profiles/assets npm package; see
## assets/characters/fp/HANDS-MIT.txt). Their 25 joints have no parents, so
## pose() works each finger out joint by joint from the rest pose, curling the
## knuckles towards the palm, and sets every joint directly.
##
##   var hand := FpHands.build("r")          # Node3D; origin = wrist
##   FpHands.pose(hand, FpHands.GRIP)        # or blend(a, b, t)
##
## Hand space after build(): origin at the wrist, fingers along -Z, the back of
## the hand facing +Y, the thumb towards -X on the right hand (+X on the left).

const PATHS := {
	"r": "res://assets/characters/fp/hand_right.glb",
	"l": "res://assets/characters/fp/hand_left.glb",
}
const FINGERS := ["thumb", "index", "middle", "ring", "pinky"]

## Finger poses. Each finger: [knuckle curl, middle joint curl, tip curl,
## spread], in degrees; the thumb's entries are [base swing in towards the
## palm, middle bend, tip bend, swing towards the fingers in the palm's plane].
const OPEN := {
	"thumb": [0, 5, 5, 0], "index": [5, 5, 5, 0], "middle": [5, 5, 5, 0],
	"ring": [5, 5, 5, 0], "pinky": [5, 5, 5, 0],
}
## Right hand round a pistol grip, trigger finger along the guard.
const GRIP := {
	"thumb": [38, 25, 20, 0], "index": [38, 22, 12, -2], "middle": [78, 92, 45, 0],
	"ring": [80, 95, 48, 2], "pinky": [82, 92, 48, 5],
}
## Left hand cupped under a handguard: fingers half round, thumb along the side.
const SUPPORT := {
	"thumb": [10, 10, 5, 65], "index": [50, 55, 28, 0], "middle": [50, 55, 30, 0],
	"ring": [54, 58, 30, 2], "pinky": [58, 60, 30, 5],
}
## Left hand holding a magazine, shell or rocket.
const HOLD := {
	"thumb": [45, 25, 20, 0], "index": [60, 65, 35, 0], "middle": [65, 70, 40, 0],
	"ring": [68, 72, 40, 2], "pinky": [70, 72, 40, 4],
}


static func build(side: String) -> Node3D:
	var root := Node3D.new()
	root.name = "Hand_" + side
	var src: Node3D = (load(PATHS[side]) as PackedScene).instantiate()
	root.add_child(src)
	var sk: Skeleton3D = src.find_children("*", "Skeleton3D", true, false)[0]
	_chain(sk)
	# Turn the model so fingers run along -Z and the back of the hand faces +Y.
	# In the source, fingers run along -Y and the palm faces +X (right hand) or
	# -X (left hand).
	var wrist := sk.get_bone_rest(sk.find_bone("wrist")).origin
	var sb := _src_basis(side)
	src.transform = Transform3D(sb, -(sb * wrist))
	root.set_meta("skeleton", sk)
	root.set_meta("side", side)
	# skeleton space -> hand space, for fitting fingers before it's in the tree
	var up := Transform3D()
	var walk: Node = sk
	while walk != root:
		if walk is Node3D:
			up = (walk as Node3D).transform * up
		walk = walk.get_parent()
	root.set_meta("hand_from_sk", up)
	for n in src.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 1.0
		mi.material_override = glove_material()
	# A gauntlet cuff over the wrist: the sleeve runs into its wide end, so the hand
	# model's open end and the sleeve's narrow tip never show.
	var cuff := MeshInstance3D.new()
	cuff.name = "Cuff"
	cuff.mesh = _gauntlet()
	cuff.material_override = cuff_material()
	cuff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cuff.scale = Vector3(1.0, 0.84, 1.0)    # a little flat, like a wrist
	root.add_child(cuff)
	# No pose() here: a skeleton posed before it is in the tree never updates
	# (its update is queued while outside the tree, then lost).
	return root


## Source axes: fingers -Y, palm +X (right) / -X (left), thumb -Z.
## Wanted: fingers -Z, back of hand +Y, so palm -Y.
static func _src_basis(side: String) -> Basis:
	# columns are where the source X, Y, Z axes go
	if side == "r":
		return Basis(Vector3(0, -1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0))
	return Basis(Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0))


## Which Meshy-painted glove the hands wear: "tactical" (stitched leather,
## knuckle pads) or "armoured" (hard plates). Both are textures made by Meshy's
## retexture on our own hand model, so they fit its UVs exactly.
static var glove_look := "armoured"
static var _glove_mat := {}


static func glove_material(look := "") -> StandardMaterial3D:
	if look == "":
		look = glove_look
	if _glove_mat.has(look):
		return _glove_mat[look]
	var dir := "res://assets/characters/fp/glove_%s_" % look
	var m := StandardMaterial3D.new()
	if ResourceLoader.exists(dir + "color.jpg"):
		m.albedo_texture = load(dir + "color.jpg")
		m.roughness_texture = load(dir + "orm.jpg")   # glTF packing: G roughness, B metal
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		m.roughness = 1.0
		m.metallic_texture = m.roughness_texture
		m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
		m.metallic = 1.0
		m.normal_enabled = true
		m.normal_texture = load(dir + "normal.jpg")
	else:
		m.albedo_color = Color(0.085, 0.08, 0.075)
		m.roughness = 0.62
	m.rim_enabled = true
	m.rim = 0.2
	m.rim_tint = 0.4
	_glove_mat[look] = m
	return m


## Colours are painted on the gauntlet's own points (alpha = metal).
static func cuff_material() -> Material:
	if _glove_mat.has("cuff"):
		return _glove_mat["cuff"]
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/viewmodel.gdshader")
	m.set_shader_parameter("point_paint", true)
	_glove_mat["cuff"] = m
	return m


static var _gauntlet_mesh: ArrayMesh = null


## A round profile along the forearm (+Z): [z, radius, colour]. Leather with a rolled
## hem at each end and a buckled steel strap.
static func _gauntlet() -> ArrayMesh:
	if _gauntlet_mesh:
		return _gauntlet_mesh
	var hide := Color(0.05, 0.043, 0.036, 0.0)
	var hem := Color(0.095, 0.078, 0.06, 0.0)
	var strap := Color(0.035, 0.035, 0.037, 1.0)
	var rows := [
		[-0.012, 0.020, hide], [-0.012, 0.031, hem], [-0.008, 0.035, hem], [-0.003, 0.034, hem], [-0.001, 0.0315, hide],
		[0.018, 0.0335, hide], [0.020, 0.0375, strap], [0.022, 0.0385, strap], [0.034, 0.0395, strap], [0.036, 0.0385, strap], [0.038, 0.036, hide],
		[0.075, 0.0445, hide], [0.077, 0.048, hem], [0.082, 0.0505, hem], [0.088, 0.0505, hem], [0.092, 0.048, hem], [0.090, 0.043, hide], [0.060, 0.036, hide],
	]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 28
	for i in rows.size() - 1:
		for k in sides:
			var q := []
			for c in [[i, k], [i, k + 1], [i + 1, k + 1], [i + 1, k]]:
				var a := TAU * float(c[1]) / sides
				var row: Array = rows[c[0]]
				q.append([Vector3(sin(a) * float(row[1]), cos(a) * float(row[1]), float(row[0])), rows[i + 1][2] if i > 0 else row[2], Vector2(float(c[1]) / sides * 4.0, float(row[0]) * 16.0)])
			var fn := (q[2][0] - q[0][0] as Vector3).cross(q[1][0] - q[0][0] as Vector3).normalized()
			for t in [0, 1, 2, 0, 2, 3]:
				st.set_color(q[t][1])
				st.set_uv(q[t][2])
				st.set_normal(fn)
				st.add_vertex(q[t][0])
	st.generate_tangents()
	_gauntlet_mesh = st.commit()
	return _gauntlet_mesh


# Bone chains, joint names without the "-finger" part.
static func _joints(f: String) -> Array:
	if f == "thumb":
		return ["thumb-metacarpal", "thumb-phalanx-proximal", "thumb-phalanx-distal", "thumb-tip"]
	var p := f + "-finger-"
	return [p + "metacarpal", p + "phalanx-proximal", p + "phalanx-intermediate", p + "phalanx-distal", p + "tip"]


## The source joints all hang off the root (no parents), so a bone's pose is
## its place in the hand. pose() works the fingers out joint by joint (each
## curl carries the rest of the finger with it) and sets them directly.
static func _chain(sk: Skeleton3D) -> void:
	var glob := {}
	for i in sk.get_bone_count():
		glob[i] = sk.get_bone_rest(i)   # no parents: rest = place in the hand
	sk.set_meta("glob_rest", glob)


static func blend(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var out := {}
	for f in FINGERS:
		var r := []
		for k in 4:
			r.append(lerpf(float(a[f][k]), float(b[f][k]), t))
		out[f] = r
	return out


## Bends the fingers into `p` (see OPEN/GRIP/...).
static func pose(hand: Node3D, p: Dictionary) -> void:
	var sk: Skeleton3D = hand.get_meta("skeleton")
	var xfs := _solve(hand, p)
	for i in xfs:
		# (set_bone_pose() doesn't mark the skeleton for an update in 4.8)
		var xf: Transform3D = xfs[i]
		sk.set_bone_pose_position(i, xf.origin)
		sk.set_bone_pose_rotation(i, xf.basis.get_rotation_quaternion())


## Where each joint of finger f ends up in hand space with pose p (wrist end first).
static func finger_points(hand: Node3D, p: Dictionary, f: String) -> PackedVector3Array:
	var sk: Skeleton3D = hand.get_meta("skeleton")
	var up: Transform3D = hand.get_meta("hand_from_sk")
	var xfs := _solve(hand, p, f)
	var out := PackedVector3Array()
	for j in _joints(f):
		out.append(up * (xfs[sk.find_bone(j)] as Transform3D).origin)
	return out


## Bone poses (skeleton space) for pose p; only finger `only` if given.
static func _solve(hand: Node3D, p: Dictionary, only := "") -> Dictionary:
	var sk: Skeleton3D = hand.get_meta("skeleton")
	var glob: Dictionary = sk.get_meta("glob_rest")
	var side: String = hand.get_meta("side")
	# Source space: fingers -Y, thumb -Z, palm +X (right) / -X (left).
	var palm := Vector3(1, 0, 0) if side == "r" else Vector3(-1, 0, 0)
	var out := {}
	for f in FINGERS:
		if only != "" and f != only:
			continue
		var ids := []
		for j in _joints(f):
			ids.append(sk.find_bone(j))
		var a: Array = p[f]
		# turns[k]: [axis, degrees] at joint k (rest space), applied before the
		# turns of the joints nearer the wrist.
		var turns := {}
		if f == "thumb":
			turns[0] = [[palm, a[3]], [Vector3(0, -1, 0) if side == "r" else Vector3(0, 1, 0), a[0]]]
			turns[1] = [[_curl_axis(glob, ids[1], ids[2], palm), a[1]]]
			turns[2] = [[_curl_axis(glob, ids[2], ids[3], palm), a[2]]]
		else:
			turns[1] = [[palm, a[3]], [_curl_axis(glob, ids[1], ids[2], palm), a[0]]]
			turns[2] = [[_curl_axis(glob, ids[2], ids[3], palm), a[1]]]
			turns[3] = [[_curl_axis(glob, ids[3], ids[4], palm), a[2]]]
		var acc := Transform3D()
		for k in ids.size():
			var g: Transform3D = glob[ids[k]]
			for t in turns.get(k, []):
				var ax: Vector3 = t[0]
				if absf(float(t[1])) > 0.01 and ax.length() > 0.5:
					var r := Basis(ax.normalized(), deg_to_rad(float(t[1])))
					var pivot := g.origin
					acc = acc * Transform3D(r, pivot - r * pivot)
			out[ids[k]] = acc * g
	return out


## The axis that curls the bone from joint i towards `child` in towards the palm.
static func _curl_axis(glob: Dictionary, i: int, child: int, palm_src: Vector3) -> Vector3:
	var along := ((glob[child] as Transform3D).origin - (glob[i] as Transform3D).origin).normalized()
	return along.cross(palm_src).normalized()
