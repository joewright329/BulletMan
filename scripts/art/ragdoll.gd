extends PhysicalBoneSimulator3D
## Physics ragdolls for the Meshy characters (24-bone rig). make() adds a
## PhysicalBoneSimulator3D with capsule bones under the skeleton, starts it from
## the pose the skeleton is in now, and pushes the bone nearest `at` along
## `push`. Ragdolls collide with the world (layer 1) only, never players.

# Bone, the bone its capsule reaches towards, capsule radius (metres). The Meshy
# rig counts its spine from the top down: Hips > Spine02 > Spine01 > Spine > neck.
# Every bone points along its own +Y at the next one.
const BONES := [
	["Hips", "Spine02", 0.14], ["Spine02", "Spine", 0.14], ["Spine", "neck", 0.15],
	["Head", "head_end", 0.11],
	["LeftArm", "LeftForeArm", 0.055], ["LeftForeArm", "LeftHand", 0.05],
	["RightArm", "RightForeArm", 0.055], ["RightForeArm", "RightHand", 0.05],
	["LeftUpLeg", "LeftLeg", 0.08], ["LeftLeg", "LeftFoot", 0.065],
	["RightUpLeg", "RightLeg", 0.08], ["RightLeg", "RightFoot", 0.065],
]
const BACK_BEND := 35.0   # degrees each spine joint and the neck can bend
const FOLD_MOST := 135.0  # degrees an elbow or knee can close
const HIP_ROOM := 0.2   # metres kept between the middle of the hips and a wall
const RAGDOLL_LAYER := 1 << 8


# The guard: what keeps a body in one piece when a limb starts inside a wall or
# gets wedged. The speed limit on limbs is measured against the hips, so a body
# falling off a ledge falls as one piece.
const TOP_SPEED := 9.0      # metres a second, a limb against the hips
const TOP_FALL := 25.0      # metres a second, the hips themselves
const TOP_SPIN := 14.0      # radians a second
const PULLED := 0.12        # metres off its joint before a limb lets go of the world
const BACK := 0.05
const TORN := 0.25          # further off than this and it is put straight back

var sinking := false        # set when the body goes through the floor on purpose
var _links: Array = []      # [body, body it hangs from, where it hangs (in that body's space)]
var _hips: PhysicalBone3D = null


## Every physics step: cap runaway speeds, and let a limb that is being pulled off
## the body pass through the world until it is back where it belongs.
func _physics_process(_delta: float) -> void:
	_hips.linear_velocity = _hips.linear_velocity.limit_length(TOP_FALL)
	var fall := _hips.linear_velocity
	for link in _links:
		var pb: PhysicalBone3D = link[0]
		if (pb.linear_velocity - fall).length() > TOP_SPEED:
			pb.linear_velocity = fall + (pb.linear_velocity - fall).limit_length(TOP_SPEED)
		if pb.angular_velocity.length() > TOP_SPIN:
			pb.angular_velocity = pb.angular_velocity.limit_length(TOP_SPIN)
		if sinking or link[1] == null:
			continue
		var off := pulled(link)
		if off > TORN or not is_finite(off):
			_put_back(link)
			continue
		if pb.collision_mask != 0 and off > PULLED:
			pb.collision_mask = 0
		elif pb.collision_mask == 0 and off < BACK and _clear(pb):
			pb.collision_mask = 1


## Hang a limb back on its joint, the way it is turned now, moving with the body.
func _put_back(link: Array) -> void:
	var pb: PhysicalBone3D = link[0]
	var on: PhysicalBone3D = link[1]
	var turned := pb.global_basis if pb.global_basis.is_finite() else on.global_basis
	var at := Transform3D(turned, on.global_transform * (link[2] as Vector3) - turned * pb.joint_offset.origin)
	pb.collision_mask = 0
	pb.global_transform = at
	PhysicsServer3D.body_set_state(pb.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, at)
	pb.linear_velocity = on.linear_velocity
	pb.angular_velocity = Vector3.ZERO


## How far (metres) a limb is from the joint it hangs from.
func pulled(link: Array) -> float:
	var pb: PhysicalBone3D = link[0]
	return (pb.global_transform * pb.joint_offset.origin).distance_to((link[1] as Node3D).global_transform * (link[2] as Vector3))


## Nothing solid between the hips and both ends of this limb.
func _clear(pb: PhysicalBone3D) -> bool:
	var space := get_world_3d().direct_space_state
	for end in [pb.joint_offset.origin, -pb.joint_offset.origin]:
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(_hips.global_position, pb.global_transform * (end as Vector3), 1)).is_empty():
			return false
	return true


## Down through the floor, out of sight.
func sink() -> void:
	sinking = true
	for link in _links:
		var pb: PhysicalBone3D = link[0]
		pb.collision_mask = 0
		pb.linear_damp = 12.0
		pb.gravity_scale = 0.6


## Physics bodies misbehave under a scaled parent, and Meshy skeletons sit
## under a 0.01-scaled Armature. This bakes that scale into the skeleton (bone
## rests and poses in metres) and the skins' bind poses, so nothing is scaled.
static func unscale(sk: Skeleton3D) -> void:
	var arm := sk.get_parent() as Node3D
	if arm == null:
		return
	var k := arm.scale.x
	if is_equal_approx(k, 1.0):
		return
	var sb := Basis.from_scale(Vector3.ONE * k)
	for i in sk.get_bone_count():
		var r := sk.get_bone_rest(i)
		sk.set_bone_rest(i, Transform3D(r.basis, r.origin * k))
		sk.set_bone_pose_position(i, sk.get_bone_pose_position(i) * k)
	for mi in sk.get_parent().find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.skin == null:
			continue
		var skin := m.skin.duplicate() as Skin
		for b in skin.get_bind_count():
			var bp := skin.get_bind_pose(b)
			skin.set_bind_pose(b, Transform3D(sb, Vector3.ZERO) * bp)
		m.skin = skin
	arm.scale = Vector3.ONE


## A death move can carry the hips into a wall, and physics would fire the body
## back out. Slide the whole body back to the near side first. safe = a point
## known to be in the open (the middle of the player as they died).
static func _out_of_walls(sk: Skeleton3D, safe: Vector3) -> void:
	var hips := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Hips")).origin
	var way := (hips - safe) * Vector3(1, 0, 1)
	if way.length() < 0.01:
		return
	var room := way.normalized() * HIP_ROOM
	var from := Vector3(safe.x, hips.y, safe.z)
	var hit := sk.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, hips + room, 1))
	if not hit.is_empty():
		var body := sk.get_parent_node_3d()
		body.global_position += hit.position - room - hips


## Neck and spine bend a little any way, shoulders and hips swing freely,
## elbows and knees fold one way only. No cone joints: on a hard landing a cone's
## limit shakes itself apart and fires the body across the map.
static func _joint(sk: Skeleton3D, pb: PhysicalBone3D, b: int) -> void:
	match str(pb.bone_name):
		"Spine02", "Spine", "Head":
			pb.joint_type = PhysicalBone3D.JOINT_TYPE_6DOF
			for ax in ["x", "y", "z"]:
				pb.set("joint_constraints/%s/angular_limit_enabled" % ax, true)
				pb.set("joint_constraints/%s/angular_limit_lower" % ax, -BACK_BEND)
				pb.set("joint_constraints/%s/angular_limit_upper" % ax, BACK_BEND)
		"LeftForeArm", "RightForeArm", "LeftLeg", "RightLeg":
			var up := sk.get_bone_parent(b)
			var fold := _fold(sk.get_bone_global_pose(up).basis, sk.get_bone_global_pose(b).basis)
			var axis: Vector3 = fold[0]
			if fold[1] < 0.35:   # nearly straight: the rest pose knows which way it folds
				axis = _fold(sk.get_bone_global_rest(up).basis, sk.get_bone_global_rest(b).basis)[0]
			pb.joint_offset.basis = Basis(Vector3.UP, axis.cross(Vector3.UP), axis)   # a hinge turns about its Z
			pb.joint_type = PhysicalBone3D.JOINT_TYPE_HINGE
			# Limits count from the pose it starts in, with folding shut as minus:
			# from nearly folded shut to straight.
			var bent := rad_to_deg(fold[1])
			pb.set("joint_constraints/angular_limit_enabled", true)
			pb.set("joint_constraints/angular_limit_lower", minf(bent - FOLD_MOST, 0.0))
			pb.set("joint_constraints/angular_limit_upper", bent)
		_:
			pb.joint_type = PhysicalBone3D.JOINT_TYPE_PIN


## How a limb is folded: [axis in the lower bone's space, angle in radians].
static func _fold(upper: Basis, lower: Basis) -> Array:
	var l := lower.orthonormalized()
	var axis := l.inverse() * upper.y.normalized().cross(l.y)
	axis.y = 0.0
	return [axis.normalized() if axis.length() > 0.001 else Vector3.RIGHT, upper.y.angle_to(l.y)]


static func make(sk: Skeleton3D, push: Vector3, at: Vector3, skip: Array = [], safe := Vector3.INF) -> PhysicalBoneSimulator3D:
	unscale(sk)
	if safe.is_finite():
		_out_of_walls(sk, safe)
	var sim: PhysicalBoneSimulator3D = (load("res://scripts/art/ragdoll.gd") as GDScript).new()
	sim.name = "Ragdoll"
	sk.add_child(sim)
	# World size of one skeleton unit (Meshy skeletons sit under a 0.01 scale).
	var unit := sk.global_basis.get_scale().x
	var made: Array[PhysicalBone3D] = []
	for row in BONES:
		var b := sk.find_bone(row[0])
		var c := sk.find_bone(row[1])
		if b < 0 or row[0] in skip:
			continue
		var from := sk.get_bone_global_pose(b).origin
		var to := sk.get_bone_global_pose(c).origin if c >= 0 else from + Vector3(0, 10.0 / unit * 0.01, 0)
		var length := maxf((to - from).length(), 0.01)
		var pb := PhysicalBone3D.new()
		pb.name = "PB_" + str(row[0])
		pb.bone_name = row[0]
		pb.collision_layer = RAGDOLL_LAYER
		pb.collision_mask = 1
		pb.mass = 4.0 if str(row[0]).begins_with("Spine") or row[0] == "Hips" else 1.5
		pb.friction = 0.9
		pb.linear_damp = 0.15
		pb.angular_damp = 2.0
		# Capsule along the bone (+Y), centred halfway; sizes in skeleton units.
		var radius: float = float(row[2]) / unit
		var cap := CapsuleShape3D.new()
		cap.radius = radius
		cap.height = maxf(length, radius * 2.05)
		var shape := CollisionShape3D.new()
		shape.shape = cap
		pb.add_child(shape)
		# The body sits halfway along the bone; its joint sits back at the bone's own
		# start, where it hangs from its parent. A joint left in the middle of the
		# body tears limbs off their parents and flings them about.
		pb.body_offset = Transform3D(Basis.IDENTITY, Vector3(0, length * 0.5, 0))
		pb.joint_offset = Transform3D(Basis.IDENTITY, Vector3(0, -length * 0.5, 0))
		pb.joint_type = PhysicalBone3D.JOINT_TYPE_NONE   # joints are made in _link, in the death pose
		sim.add_child(pb)
		made.append(pb)
	if made.is_empty():
		sim.queue_free()
		return null
	sim._link(sk, made)
	sim.physical_bones_start_simulation()
	# Push the bone nearest the hit hardest, the rest a little.
	var best: PhysicalBone3D = made[0]
	var best_d := INF
	for pb in made:
		var d := pb.global_position.distance_to(at)
		if d < best_d:
			best_d = d
			best = pb
	for pb in made:
		pb.apply_central_impulse(push * (0.35 if pb != best else 1.0) * pb.mass)
	return sim


## Remember where each limb hangs, and let limbs that begin inside a wall (a gun
## arm held through it, say) start loose instead of being shot out of it.
func _link(sk: Skeleton3D, made: Array[PhysicalBone3D]) -> void:
	var by_bone := {}
	for pb in made:
		by_bone[sk.find_bone(pb.bone_name)] = pb
	_hips = made[0]
	for b in by_bone:
		var pb: PhysicalBone3D = by_bone[b]
		# The bodies wait at the rest pose until physics starts: put them on the bones.
		pb.global_transform = sk.global_transform * sk.get_bone_global_pose(b) * pb.body_offset
	for b in by_bone:
		var pb: PhysicalBone3D = by_bone[b]
		var up: int = sk.get_bone_parent(b)
		while up >= 0 and not by_bone.has(up):
			up = sk.get_bone_parent(up)
		var on: PhysicalBone3D = by_bone.get(up)
		var hang := Vector3.ZERO
		if on:
			hang = on.global_transform.affine_inverse() * (pb.global_transform * pb.joint_offset.origin)
			if not _clear(pb):
				pb.collision_mask = 0
			_joint(sk, pb, b)
		_links.append([pb, on, hang])
