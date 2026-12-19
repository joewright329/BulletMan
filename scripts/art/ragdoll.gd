extends RefCounted
## Physics ragdolls for the Meshy characters (24-bone rig). make() adds a
## PhysicalBoneSimulator3D with capsule bones under the skeleton, starts it from
## the pose the skeleton is in now, and pushes the bone nearest `at` along
## `push`. Ragdolls collide with the world (layer 1) only, never players.

# Bone, the bone its capsule reaches towards, capsule radius (metres).
const BONES := [
	["Hips", "Spine01", 0.14], ["Spine01", "Spine02", 0.14], ["Spine02", "neck", 0.15],
	["Head", "head_end", 0.11],
	["LeftArm", "LeftForeArm", 0.055], ["LeftForeArm", "LeftHand", 0.05],
	["RightArm", "RightForeArm", 0.055], ["RightForeArm", "RightHand", 0.05],
	["LeftUpLeg", "LeftLeg", 0.08], ["LeftLeg", "LeftFoot", 0.065],
	["RightUpLeg", "RightLeg", 0.08], ["RightLeg", "RightFoot", 0.065],
]
const RAGDOLL_LAYER := 1 << 8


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


static func make(sk: Skeleton3D, push: Vector3, at: Vector3, skip: Array = []) -> PhysicalBoneSimulator3D:
	unscale(sk)
	var sim := PhysicalBoneSimulator3D.new()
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
		pb.joint_type = PhysicalBone3D.JOINT_TYPE_CONE if row[0] != "Hips" else PhysicalBone3D.JOINT_TYPE_NONE
		# Capsule along the bone (+Y), centred halfway; sizes in skeleton units.
		var radius: float = float(row[2]) / unit
		var cap := CapsuleShape3D.new()
		cap.radius = radius
		cap.height = maxf(length, radius * 2.05)
		var shape := CollisionShape3D.new()
		shape.shape = cap
		pb.add_child(shape)
		pb.body_offset = Transform3D(Basis.IDENTITY, Vector3(0, -length * 0.5, 0))
		sim.add_child(pb)
		made.append(pb)
	if made.is_empty():
		sim.queue_free()
		return null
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
