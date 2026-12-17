extends Node3D
## Shared building helpers for maps (solid boxes, ramps, wedges, walls with doors).
## A map script extends this file: extends "res://scripts/art/map_kit.gd"
## Every helper takes the parent node, so modules can be built in a rotated holder.

const PT := preload("res://scripts/art/pixel_tex.gd")


func box(parent: Node3D, center: Vector3, size: Vector3, mat: Material, solid := true) -> CSGBox3D:
	var b := CSGBox3D.new()
	b.size = size
	b.position = center
	b.material = mat
	if solid:
		b.use_collision = true
		b.collision_layer = 1
		b.collision_mask = 0
	parent.add_child(b)
	return b


## A walkable slab whose top surface runs from a to b.
func slab(parent: Node3D, a: Vector3, b: Vector3, width: float, mat: Material) -> CSGBox3D:
	var d := b - a
	var thick := 0.4
	var r := CSGBox3D.new()
	r.size = Vector3(width, thick, d.length())
	r.material = mat
	r.use_collision = true
	r.collision_layer = 1
	r.collision_mask = 0
	var basis := Basis.looking_at(d.normalized(), Vector3.UP)
	r.transform = Transform3D(basis, (a + b) * 0.5 - basis.y * (thick / 2.0))
	parent.add_child(r)
	return r


## A solid ramp (nothing to get stuck under) from `low` (its base height) up to `high`.
func wedge(parent: Node3D, low: Vector3, high: Vector3, width: float, mat: Material) -> CSGPolygon3D:
	var flat := Vector3(high.x - low.x, 0, high.z - low.z)
	var length := flat.length()
	var x := flat / length
	var z := x.cross(Vector3.UP)
	var w := CSGPolygon3D.new()
	w.polygon = PackedVector2Array([Vector2(0, -0.05), Vector2(length, -0.05), Vector2(length, high.y - low.y)])
	w.depth = width
	w.material = mat
	w.use_collision = true
	w.collision_layer = 1
	w.collision_mask = 0
	w.transform = Transform3D(Basis(x, Vector3.UP, z), low + z * (width / 2.0))
	parent.add_child(w)
	return w


## A straight wall from a to b (axis-aligned, along X or Z) with an optional
## doorway of door_w metres centred at door_at (0..1 along the wall).
func wall(parent: Node3D, a: Vector3, b: Vector3, height: float, thick: float, mat: Material,
		door_w := 0.0, door_h := 3.2, door_at := 0.5) -> void:
	var along := b - a
	var length := along.length()
	var dir := along / length
	if door_w <= 0.0:
		box(parent, (a + b) / 2.0 + Vector3.UP * height / 2.0, _thick(dir, thick) + _len(dir, length) + Vector3(0, height, 0), mat)
		return
	var mid := length * door_at
	var left := mid - door_w / 2.0
	var right := length - (mid + door_w / 2.0)
	if left > 0.01:
		box(parent, a + dir * (left / 2.0) + Vector3.UP * height / 2.0, _thick(dir, thick) + _len(dir, left) + Vector3(0, height, 0), mat)
	if right > 0.01:
		box(parent, b - dir * (right / 2.0) + Vector3.UP * height / 2.0, _thick(dir, thick) + _len(dir, right) + Vector3(0, height, 0), mat)
	if height > door_h:
		box(parent, a + dir * mid + Vector3.UP * (door_h + (height - door_h) / 2.0), _thick(dir, thick) + _len(dir, door_w) + Vector3(0, height - door_h, 0), mat)


func _len(dir: Vector3, l: float) -> Vector3:
	return Vector3(absf(dir.x) * l, 0, absf(dir.z) * l)


func _thick(dir: Vector3, t: float) -> Vector3:
	return Vector3(absf(dir.z) * t, 0, absf(dir.x) * t)


func lamp(parent: Node3D, pos: Vector3, color: Color, energy := 1.0, range_ := 10.0, shadows := false) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = range_
	l.shadow_enabled = shadows
	parent.add_child(l)
	return l


func holder(name_: String, pos: Vector3, yaw_deg := 0.0) -> Node3D:
	var h := Node3D.new()
	h.name = name_
	h.position = pos
	h.rotation_degrees.y = yaw_deg
	add_child(h)
	return h


func spawn(pos: Vector3) -> void:
	var m := Marker3D.new()
	m.position = pos
	m.add_to_group("spawn_points")
	add_child(m)


# ---------------------------------------------------------------- timed map events
## A map with a timed twist sets `phases` (list of [state name, seconds]) and
## overrides _on_phase(state, frac, delta), called every frame on every computer.
## The host decides when phases change and tells everyone, so all players agree;
## anyone who joins late asks the host for the current phase.

var phases: Array = []
var _ph := 0
var _ph_t := 0.0


func start_phases() -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		_kit_ask_phase.rpc_id(1)


func _physics_process(delta: float) -> void:
	if phases.is_empty():
		return
	_ph_t += delta
	var online := multiplayer.has_multiplayer_peer()
	if _ph_t >= phases[_ph][1] and (not online or multiplayer.is_server()):
		if online:
			_kit_set_phase.rpc((_ph + 1) % phases.size(), 0.0)
		else:
			_kit_set_phase((_ph + 1) % phases.size(), 0.0)
	_on_phase(phases[_ph][0], clampf(_ph_t / phases[_ph][1], 0.0, 1.0), delta)


func _on_phase(_state: String, _frac: float, _delta: float) -> void:
	pass


func phase_name() -> String:
	return phases[_ph][0] if not phases.is_empty() else ""


## Dev helper (screenshots): jump to a named phase.
func debug_phase(state: String) -> void:
	for i in phases.size():
		if phases[i][0] == state:
			_kit_set_phase(i, phases[i][1] * 0.5)
			_on_phase(state, 0.5, 0.0)


@rpc("authority", "call_local", "reliable")
func _kit_set_phase(i: int, t: float) -> void:
	_ph = i
	_ph_t = t


@rpc("any_peer", "reliable")
func _kit_ask_phase() -> void:
	if multiplayer.is_server():
		_kit_set_phase.rpc_id(multiplayer.get_remote_sender_id(), _ph, _ph_t)


func glow(col: Color, energy := 2.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	return m


func glass_mat(tint := Color(0.6, 0.8, 0.9, 0.15)) -> StandardMaterial3D:
	var g := StandardMaterial3D.new()
	g.albedo_color = tint
	g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	g.metallic = 0.3
	g.roughness = 0.05
	g.cull_mode = BaseMaterial3D.CULL_DISABLED
	return g
