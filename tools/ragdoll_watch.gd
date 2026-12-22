extends Node
## Testing: watches every dead body in a real match (add --ragdoll-watch to a bot
## match) and prints one RAGLOG line per body: how far any limb was pulled off its
## joint, for how long, and how far the body travelled. "BAD" = a stretched or
## flying body a player would notice.
##   --headless --fixed-fps 60 -- --host --bot --bot-fill --fill-to=4 --lobby-wait=1
##   --kills=0 --bot-time=150 --map=steel_mill --mode=koth --ragdoll-watch
const STRETCH := 0.15     # metres off the joint
const SLIDE := 8.0        # metres sideways
const RISE := 2.5         # metres up

var _seen := {}   # body instance id -> record
var _bodies := 0
var _bad := 0


func _ready() -> void:
	process_physics_priority = 100   # after the bodies' own guard


func _physics_process(delta: float) -> void:
	for body in get_tree().get_nodes_in_group("corpses"):
		var rd = body.get_meta("ragdoll") if body.has_meta("ragdoll") else null
		if not (rd is Node) or not is_instance_valid(rd) or rd.get_node_or_null("PB_Hips") == null:
			continue
		var id: int = body.get_instance_id()
		if not _seen.has(id):
			_seen[id] = {"from": rd.get_node("PB_Hips").global_position, "off": 0.0, "bone": "", "long": 0.0, "slide": 0.0, "rise": 0.0, "drop": 0.0, "speed": 0.0, "t": 0.0, "done": false}
		var r: Dictionary = _seen[id]
		if r.done:
			continue
		if (rd.get_node("PB_Hips") as PhysicalBone3D).collision_mask == 0:   # sinking away on purpose
			_report(r)
			continue
		r.t += delta
		var worst := 0.0
		var sk := rd.get_parent() as Skeleton3D
		var where := {}   # bone id -> where physics has it (the skeleton's own pose doesn't show it)
		for pb in rd.get_children():
			if pb is PhysicalBone3D:
				where[sk.find_bone(pb.bone_name)] = pb.global_transform * pb.body_offset.affine_inverse()
				r.speed = maxf(r.speed, pb.linear_velocity.length())
		for b in where:
			var here: Vector3 = where[b].origin
			var to: Vector3 = here - r.from
			if not to.is_finite():
				worst = 999.0
				continue
			r.slide = maxf(r.slide, Vector2(to.x, to.z).length())
			r.rise = maxf(r.rise, to.y)
			r.drop = maxf(r.drop, -to.y)
			# Where the nearest physics bone above says this one hangs.
			var up := sk.get_bone_parent(b)
			var rel := sk.get_bone_pose(b)
			while up >= 0 and not where.has(up):
				rel = sk.get_bone_pose(up) * rel
				up = sk.get_bone_parent(up)
			if up < 0:
				continue
			var off: float = (where[up] * rel).origin.distance_to(here)
			if off > worst:
				worst = off
				if off > r.off:
					r.bone = sk.get_bone_name(b)
		r.off = maxf(r.off, worst)
		if worst > STRETCH:
			r.long += delta


func _report(r: Dictionary) -> void:
	r.done = true
	_bodies += 1
	var bad: bool = r.off > STRETCH or r.slide > SLIDE or r.rise > RISE
	_bad += int(bad)
	print("RAGLOG %s off %.2f %s for %.2f s slide %.1f rise %.1f drop %.1f speed %.1f at %s after %.1f s" % ["BAD" if bad else "ok", r.off, r.bone, r.long, r.slide, r.rise, r.drop, r.speed, (r.from as Vector3).snapped(Vector3.ONE * 0.1), r.t])


func _exit_tree() -> void:
	for id in _seen:   # bodies still lying there when the match ends
		if not _seen[id].done and _seen[id].t > 1.0:
			_report(_seen[id])
	print("RAGTOTAL %d bodies %d bad" % [_bodies, _bad])
