extends Node3D
## Small loose bits that fly, fall and bounce on the floor: blast debris, shell casings.
## Light: no physics bodies. Each bit finds the floor under it once, with one ray,
## then bounces on that height and rests until it fades.
##
##   var b := Bits.spawn(parent)
##   b.add(mesh, material, position, velocity, spin, life, bounce)

const GRAVITY := 13.0
const MAX_LIVE := 90          # oldest bits go first past this, so long fights stay light
const Gfx := preload("res://scripts/gfx.gd")   # effects amount (graphics setting)

static var _live: Array = []  # every bit alive, oldest first: [node, MeshInstance3D]

var _bits: Array = []         # [mesh_instance, velocity, spin(Vector3), life, age, floor_y, bounce, resting]


static func spawn(parent: Node) -> Node3D:
	var b: Node3D = new()
	b.name = "Bits"
	parent.add_child(b)
	return b


func add(mesh: Mesh, mat: Material, pos: Vector3, vel: Vector3, spin: Vector3, life: float, bounce := 0.35) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	m.global_position = pos
	m.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
	var floor_y := pos.y - 30.0
	var world := get_world_3d()
	if world:
		var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.1, pos + Vector3.DOWN * 30.0)
		q.collision_mask = 1
		var hit := world.direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			floor_y = hit.position.y
	var size := mesh.get_aabb().size
	floor_y += minf(size.x, minf(size.y, size.z)) * 0.5
	_bits.append([m, vel, spin, life, 0.0, floor_y, bounce, false])
	_live.append(m)
	while _live.size() > int(MAX_LIVE * Gfx.fx_scale()):
		var old = _live.pop_front()
		if is_instance_valid(old):
			old.visible = false
	return m


func _process(delta: float) -> void:
	var keep := false
	for b in _bits:
		var m: MeshInstance3D = b[0]
		if not is_instance_valid(m) or not m.visible:
			continue
		b[4] += delta
		var life: float = b[3]
		if b[4] >= life:
			m.visible = false
			_live.erase(m)
			continue
		keep = true
		if life - b[4] < 0.6:
			m.scale = Vector3.ONE * maxf((life - b[4]) / 0.6, 0.01)
		if b[7]:
			continue
		var v: Vector3 = b[1]
		v.y -= GRAVITY * delta
		var pos := m.global_position + v * delta
		m.rotation += b[2] * delta
		if pos.y <= b[5] and v.y < 0.0:
			pos.y = b[5]
			v.y = -v.y * float(b[6])
			v.x *= 0.45
			v.z *= 0.45
			b[2] = b[2] * 0.5
			if v.y < 0.6:
				b[7] = true   # resting: lie flat-ish where it landed
				m.rotation.x = snappedf(m.rotation.x, PI * 0.5)
				m.rotation.z = snappedf(m.rotation.z, PI * 0.5)
		b[1] = v
		m.global_position = pos
	if not keep and _bits.size() > 0:
		queue_free()
