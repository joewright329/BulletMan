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


## The strip of floor inside a doorway: rooms and corridors stop at the faces of
## the wall between them, which leaves a wall-thick gap in the floor under the
## door that grenades and bodies drop through. Same middle and size as the floor
## it belongs to, reaching `reach` further along `along`, a hair lower so the
## two never flicker.
func sill(parent: Node3D, center: Vector3, size: Vector3, along: Vector3, mat: Material, reach := 0.35) -> CSGBox3D:
	return box(parent, center + Vector3.DOWN * 0.02, size + along.abs() * reach * 2.0, mat)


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


## A stair that plays exactly like wedge() (the same hidden slope does the colliding, so
## movement never changes) but looks like real steps, with optional side rails.
## Map upgrade round 2 (2026-12-19): the loading art has proper stairs, not ramps.
func stairs(parent: Node3D, low: Vector3, high: Vector3, width: float, mat: Material, rail_mat: Material = null, step := 0.2) -> CSGPolygon3D:
	var w := wedge(parent, low, high, width, mat)
	w.visible = false
	var flat := Vector3(high.x - low.x, 0, high.z - low.z)
	var length := flat.length()
	var x := flat / length
	var z := x.cross(Vector3.UP)
	var rise := high.y - low.y
	var n := maxi(2, int(round(rise / step)))
	var run := length / n
	var yaw := atan2(-x.z, x.x)
	for i in n:
		# tread top sits on the slope at the middle of the step, so feet look planted
		var top := rise * (i + 0.5) / n
		var c := low + x * (run * (i + 0.5))
		var b := box(parent, Vector3(c.x, low.y + top / 2.0, c.z), Vector3(run + 0.02, top, width), mat, false)
		b.rotation.y = yaw
	if rail_mat != null:
		for side in [-1.0, 1.0]:
			var edge: Vector3 = z * (side * (width / 2.0 - 0.05))
			var k := 0
			while k <= n:
				var f := float(k) / n
				var at: Vector3 = low + x * (length * f) + edge
				box(parent, Vector3(at.x, low.y + rise * f + 0.5, at.z), Vector3(0.05, 1.0, 0.05), rail_mat, false)
				k += 2
			var mid: Vector3 = low + x * (length / 2.0) + edge + Vector3(0, rise / 2.0 + 1.0, 0)
			var r := box(parent, mid, Vector3(sqrt(length * length + rise * rise), 0.06, 0.08), rail_mat, false)
			r.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, atan2(rise, length))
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


## Hitari-san's Line 9 train platform (scripts/art/train_stop.gd), one per map.
## train_stop_at keeps [position, yaw] for tools/look_test.tscn -- --train.
var train_stop_at: Array = []

func train_stop(pos: Vector3, yaw_deg: float) -> Node3D:
	var s: Node3D = preload("res://scripts/art/train_stop.gd").make(pos, yaw_deg)
	add_child(s)
	train_stop_at = [pos, yaw_deg]
	return s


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


# ---------------------------------------------------------------- soft map edges
## An invisible wall: you can see past it but can't walk (or jump) through it.
## Used behind low, natural-looking edges so maps don't need giant walls.
func barrier(center: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	shape.shape = b
	body.add_child(shape)
	body.position = center
	add_child(body)
	return body


## Invisible walls on all four sides of a rectangle (half sizes hx, hz), tall
## enough that nobody can jump over them from the highest point on any map.
func barrier_ring(hx: float, hz: float, height := 40.0, cx := 0.0, cz := 0.0) -> void:
	barrier(Vector3(cx, height / 2.0 - 2.0, cz - hz - 0.5), Vector3(hx * 2 + 2, height, 1))
	barrier(Vector3(cx, height / 2.0 - 2.0, cz + hz + 0.5), Vector3(hx * 2 + 2, height, 1))
	barrier(Vector3(cx - hx - 0.5, height / 2.0 - 2.0, cz), Vector3(1, height, hz * 2 + 2))
	barrier(Vector3(cx + hx + 0.5, height / 2.0 - 2.0, cz), Vector3(1, height, hz * 2 + 2))


## Points spread round the outside of a rectangle, for scattering scenery.
func ring_points(hx: float, hz: float, out_min: float, out_max: float, count: int, seed_ := 1) -> Array[Vector3]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var pts: Array[Vector3] = []
	for i in count:
		var side := i % 4
		var d := rng.randf_range(out_min, out_max)
		var along := rng.randf_range(-1.15, 1.15)
		match side:
			0: pts.append(Vector3(along * hx, 0, -hz - d))
			1: pts.append(Vector3(along * hx, 0, hz + d))
			2: pts.append(Vector3(-hx - d, 0, along * hz))
			3: pts.append(Vector3(hx + d, 0, along * hz))
	return pts


## A low, broken line of blocks (rocks, banks, ruined wall) round a rectangle,
## waist to head height with dips, so the edge reads as natural ground.
## lid: an invisible block on top of each one, so nobody can climb onto the edge rocks
## and stand over the invisible wall (glitch hunter, bot test round 4).
func edge_line(hx: float, hz: float, mat: Material, hmin := 1.0, hmax := 2.6, seed_ := 3, depth := 2.0, cx := 0.0, cz := 0.0, lid := false) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	for side in 4:
		var half := hx if side < 2 else hz
		var along := -half - depth
		while along < half + depth:
			var seg := rng.randf_range(2.5, 6.0)
			var hgt := rng.randf_range(hmin, hmax)
			if rng.randf() < 0.2:
				hgt = hmin * 0.5
			var mid := along + seg / 2.0
			var d := depth * rng.randf_range(0.7, 1.3)
			var c: Vector3
			var size: Vector3
			if side < 2:
				c = Vector3(cx + mid, hgt / 2.0, cz + (-hz - d / 2.0 + 0.4 if side == 0 else hz + d / 2.0 - 0.4))
				size = Vector3(seg, hgt, d)
			else:
				c = Vector3(cx + (-hx - d / 2.0 + 0.4 if side == 2 else hx + d / 2.0 - 0.4), hgt / 2.0, cz + mid)
				size = Vector3(d, hgt, seg)
			var b := box(self, c, size, mat)
			b.rotation.y = rng.randf_range(-0.08, 0.08)
			if lid:
				barrier(Vector3(c.x, (hgt + 40.0) / 2.0, c.z), Vector3(size.x + 0.2, 40.0 - hgt, size.z + 0.2)).rotation.y = b.rotation.y   # up to the wall's top: no lid to stand on
			along += seg * rng.randf_range(0.8, 1.0)


## A far-off hill, peak or tower (looks only): a many-sided cone or column.
func far_shape(pos: Vector3, radius: float, height: float, mat: Material, cone := true, sides := 7) -> CSGCylinder3D:
	var c := CSGCylinder3D.new()
	c.radius = radius
	c.height = height
	c.sides = sides
	c.cone = cone
	c.material = mat
	c.position = pos + Vector3(0, height / 2.0 - 0.5, 0)
	add_child(c)
	return c


## See-through mesh or railings for fences (holes are cut out of the texture).
func wire_mat(col: Color, metres_per_tile := 0.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = PT.grate([col.darkened(0.15), col, col.lightened(0.1)], Color(0, 0, 0, 0), 77)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS   # no sparkle at a distance
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / metres_per_tile
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## For bot_danger_zones(): true if the twist is in one of these states now,
## or the next state is one of them and it starts within `lead` seconds.
func phase_danger(states: Array, lead := 3.0) -> bool:
	if phases.is_empty():
		return false
	if phases[_ph][0] in states:
		return true
	var next: String = phases[(_ph + 1) % phases.size()][0]
	return next in states and phases[_ph][1] - _ph_t <= lead


# ---------------------------------------------------------------- house style grade
## Joe's house look (2026-12-18): brighter, richer colour on every map. Applied
## once the map has built its WorldEnvironment, on top of each map's own mood.
const HOUSE_SATURATION := 1.18
const HOUSE_CONTRAST := 1.06

func _notification(what: int) -> void:
	if what == NOTIFICATION_READY:
		for we in find_children("*", "WorldEnvironment", true, false):
			var env: Environment = we.environment
			if env == null:
				continue
			if not env.adjustment_enabled:
				env.adjustment_enabled = true
				env.adjustment_saturation = 1.0
				env.adjustment_contrast = 1.0
			env.adjustment_saturation *= HOUSE_SATURATION
			env.adjustment_contrast *= HOUSE_CONTRAST


## Map upgrade batch 2: hide a solid CSG block (it still collides) and stand a Meshy
## prop in its place, fitted to the block. The prop is turned 90 degrees when its
## long side doesn't match the block's. opts go to Props.place (tint, metal, sink...);
## "grow" scales the fit (1.0 = exactly the block).
func dress(n: Node3D, kit: String, prop: String, opts := {}) -> Node3D:
	if n == null:
		return null
	var P = load("res://scripts/art/props.gd")
	if P.scene(kit, prop) == null:
		return null
	var size := Vector3.ONE
	var bottom := 0.0
	if n is CSGBox3D:
		size = (n as CSGBox3D).size
		bottom = size.y / 2.0
	elif n is CSGCylinder3D:
		var c := n as CSGCylinder3D
		if absf(c.rotation_degrees.z) > 45.0:
			size = Vector3(c.height, c.radius * 2.0, c.radius * 2.0)
		elif absf(c.rotation_degrees.x) > 45.0:
			size = Vector3(c.radius * 2.0, c.radius * 2.0, c.height)
		else:
			size = Vector3(c.radius * 2.0, c.height, c.radius * 2.0)
		bottom = size.y / 2.0
	var b: AABB = P.bounds(kit, prop)
	var yaw := n.rotation_degrees.y + float(opts.get("yaw", 0.0))
	var fit := size * float(opts.get("grow", 1.04))
	if (size.x > size.z * 1.15 and b.size.z > b.size.x * 1.15) or (size.z > size.x * 1.15 and b.size.x > b.size.z * 1.15):
		fit = Vector3(fit.z, fit.y, fit.x)
		yaw += 90.0
	if opts.has("h"):   # a taller (looks-only) prop over a low block, e.g. a four-poster over a bed
		fit.y = float(opts.h)
	var o := opts.duplicate()
	o.erase("grow")
	o.erase("h")
	o.fit = fit
	o.yaw = yaw
	n.visible = false
	return P.place(n.get_parent(), kit, prop, n.position - Vector3(0, bottom, 0), o)
