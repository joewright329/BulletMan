extends Node3D
## Map upgrade round 2 (2026-12-19): scatters looks-only clutter and decals over a
## finished map so it reads as lived-in and abandoned, like the loading-screen art.
## Taller props are solid (2026-12-20, _make_solid); low bits stay walk-through. Spots are found with physics queries
## against the map's own collision, so clutter never pokes through walls or cover,
## and stays clear of spawn points, pickups and power-ups.
##
## Usage (end of a map's _ready):
##   var c := Clutter.new(); c.seed_ = 7; c.levels = [0.0, 4.5]
##   c.area = Rect2(-20, -15, 40, 30)
##   c.props = [["office", "chair", 18, {"height": 1.0}, "wall"], ...]   # kit, name, count, opts, rule
##   c.decals = [["papers", 40, 1.4, 2.4, {}], ...]                       # name, count, min size, max size, opts
##   add_child(c)
## Rules: "floor" anywhere open; "wall" backed onto a wall, facing out; "corner" in a corner.

const Props := preload("res://scripts/art/props.gd")
const DECAL_DIR := "res://assets/textures/decals/%s.png"

var seed_ := 1
var area := Rect2(-20, -20, 40, 40)
var levels: Array = [0.0]
var props: Array = []
var decals: Array = []
var keep_clear := 1.6      # metres from spawns and pickups
var wall_decals: Array = []   # name, count, min size, max size, opts: on walls at head height
var extra_groups: Array = []  # more node groups to keep clear of (set_dressing.gd: equipment, launchers)

signal done   # emitted once everything is down; decal_spots then holds where each decal went
var decal_spots := {}   # decal name -> Array[Vector3] floor points

var _rng := RandomNumberGenerator.new()
var _avoid: Array[Vector3] = []
var _taken: Array = []        # [pos, radius] of clutter already placed


func _ready() -> void:
	# wait for the map's CSG collision to exist
	await get_tree().physics_frame
	await get_tree().physics_frame
	_rng.seed = seed_
	for g in ["spawn_points", "pickups", "powerups", "ctf"] + extra_groups:
		for n in get_tree().get_nodes_in_group(g):
			if n is Node3D:
				_avoid.append((n as Node3D).global_position)
	for p in props:
		_scatter_prop(p[0], p[1], int(p[2]), p[3], p[4] if p.size() > 4 else "floor")
	for d in decals:
		_scatter_decal(d[0], int(d[1]), float(d[2]), float(d[3]), d[4] if d.size() > 4 else {})
	for d in wall_decals:
		_scatter_wall_decal(d[0], int(d[1]), float(d[2]), float(d[3]), d[4] if d.size() > 4 else {})
	done.emit()


func _space() -> PhysicsDirectSpaceState3D:
	return get_world_3d().direct_space_state


func _ray(a: Vector3, b: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	q.hit_back_faces = false
	return _space().intersect_ray(q)


## A floor point under (x, z) on one of the levels, or null.
func _floor_at(x: float, z: float, lvl: float) -> Variant:
	var hit := _ray(Vector3(x, lvl + 1.6, z), Vector3(x, lvl - 0.6, z))
	if hit.is_empty() or (hit.normal as Vector3).y < 0.9:
		return null
	var p: Vector3 = hit.position
	# open sky or ceiling above, but at least head room
	var up := _ray(p + Vector3(0, 0.05, 0), p + Vector3(0, 2.0, 0))
	if not up.is_empty():
		return null
	return p


func _box_clear(centre: Vector3, half: Vector3, yaw := 0.0) -> bool:
	var sh := BoxShape3D.new()
	sh.size = half * 2.0
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sh
	q.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), centre)
	q.collision_mask = 1
	return _space().intersect_shape(q, 1).is_empty()


func _near_avoid(p: Vector3, r: float) -> bool:
	for a in _avoid:
		if Vector2(a.x - p.x, a.z - p.z).length() < keep_clear + r and absf(a.y - p.y) < 2.5:
			return true
	for t in _taken:
		var tp: Vector3 = t[0]
		if Vector2(tp.x - p.x, tp.z - p.z).length() < float(t[1]) + r and absf(tp.y - p.y) < 1.5:
			return true
	return false


func _random_floor() -> Variant:
	var lvl: float = levels[_rng.randi() % levels.size()]
	var x := _rng.randf_range(area.position.x, area.end.x)
	var z := _rng.randf_range(area.position.y, area.end.y)
	var f: Variant = _floor_at(x, z, lvl)
	if f == null or absf((f as Vector3).y - lvl) > 0.2:   # the level's floor, not the top of cover
		return null
	return f


## Distance and direction to the nearest wall around p (at knee height), or {}.
func _wall_near(p: Vector3, reach: float) -> Dictionary:
	var best := {}
	for k in 8:
		var d := Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 8.0)
		var hit := _ray(p + Vector3(0, 0.5, 0), p + Vector3(0, 0.5, 0) + d * reach)
		if hit.is_empty() or absf((hit.normal as Vector3).y) > 0.3:
			continue
		var dist := (hit.position as Vector3 - (p + Vector3(0, 0.5, 0))).length()
		if best.is_empty() or dist < float(best.dist):
			best = {"dist": dist, "normal": hit.normal, "dir": d}
	return best


func _scatter_prop(kit: String, name: String, count: int, opts: Dictionary, rule: String) -> void:
	if Props.scene(kit, name) == null:
		return
	var b := Props.bounds(kit, name)
	var s := 1.0
	if opts.has("height"):
		s = float(opts.height) / b.size.y
	elif opts.has("scale"):
		s = float(opts.scale)
	var half := Vector3(b.size.x, b.size.y, b.size.z) * s * 0.5
	var r := maxf(half.x, half.z)
	var placed := 0
	for attempt in count * 40:
		if placed >= count:
			break
		var pv: Variant = _random_floor()
		if pv == null:
			continue
		var p: Vector3 = pv
		var yaw := _rng.randf_range(0.0, 360.0)
		if rule == "wall" or rule == "corner":
			var w := _wall_near(p, 2.5)
			if w.is_empty():
				continue
			var n: Vector3 = w.normal
			n.y = 0.0
			n = n.normalized()
			# slide back against the wall, facing out of it
			p += -n * (float(w.dist) - half.z - 0.05)
			yaw = rad_to_deg(atan2(n.x, n.z)) + _rng.randf_range(-12.0, 12.0)
			if rule == "corner":
				var side := _ray(p + Vector3(0, 0.5, 0), p + Vector3(0, 0.5, 0) + n.cross(Vector3.UP) * (half.x + 0.6))
				var side2 := _ray(p + Vector3(0, 0.5, 0), p + Vector3(0, 0.5, 0) - n.cross(Vector3.UP) * (half.x + 0.6))
				if side.is_empty() and side2.is_empty():
					continue
			var fv: Variant = _floor_at(p.x, p.z, p.y)
			if fv == null or absf((fv as Vector3).y - p.y) > 0.05:
				continue
		if _near_avoid(p, r):
			continue
		# the prop's own space must be empty (a little shrunk so it can touch walls)
		if not _box_clear(p + Vector3(0, half.y + 0.06, 0), Vector3(maxf(half.x - 0.08, 0.05), maxf(half.y - 0.05, 0.05), maxf(half.z - 0.08, 0.05)), yaw):
			continue
		var o := opts.duplicate()
		o.yaw = yaw
		o.erase("tilt")
		var h := Props.place(self, kit, name, p, o)
		if h != null and opts.has("tilt"):
			h.rotation_degrees.x = _rng.randf_range(-float(opts.tilt), float(opts.tilt))
		# Solid now (Joe 2026-12-20: "when you go really close to props ... feels like
		# you've gone inside them"): lockers, consoles, tanks and the like against walls
		# and in corners, and anything tall out on the floor, get a body a little smaller
		# than what you see. Low bits (cables, rubble, papers) stay walk-through.
		if h != null and half.y * 2.0 >= SOLID_MIN_H and (rule != "floor" or half.y * 2.0 >= SOLID_MIN_H_FLOOR) \
				and not opts.get("no_solid", false):
			_make_solid(h, half)
		_taken.append([p, r])
		placed += 1


const SOLID_MIN_H := 0.6         # wall and corner props at least this tall are solid
const SOLID_MIN_H_FLOOR := 1.2   # props out on the open floor only if this tall


func _make_solid(h: Node3D, half: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = "Solid"
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(half.x * 2.0 * 0.85, half.y * 2.0, half.z * 2.0 * 0.85)
	cs.shape = bx
	cs.position.y = half.y
	body.add_child(cs)
	h.add_child(body)


static var _tex := {}


static func decal_tex(name: String) -> Texture2D:
	if not _tex.has(name):
		var path := DECAL_DIR % name
		_tex[name] = load(path) if ResourceLoader.exists(path) else null
	return _tex[name]


## One decal pressed down onto whatever is under pos (floors, ramps, tops of cover).
static func put(parent: Node3D, name: String, pos: Vector3, size: float, yaw := 0.0, opts := {}) -> Decal:
	var t := decal_tex(name)
	if t == null:
		return null
	var d := Decal.new()
	d.texture_albedo = t
	d.size = Vector3(size, float(opts.get("depth", 0.8)), size * float(opts.get("aspect", 1.0)))
	d.position = pos
	d.rotation_degrees.y = yaw
	d.modulate = opts.get("modulate", Color(1, 1, 1, float(opts.get("alpha", 0.9))))
	d.albedo_mix = 1.0
	d.upper_fade = 0.3
	d.lower_fade = 0.3
	d.cull_mask = 1   # world only (players and guns sit on other layers in practice)
	d.distance_fade_enabled = true
	d.distance_fade_begin = float(opts.get("fade", 45.0))
	d.distance_fade_length = 10.0
	parent.add_child(d)
	return d


func _scatter_decal(name: String, count: int, smin: float, smax: float, opts: Dictionary) -> void:
	var placed := 0
	for attempt in count * 20:
		if placed >= count:
			break
		var pv: Variant = _random_floor()
		if pv == null:
			continue
		var p: Vector3 = pv
		put(self, name, p, _rng.randf_range(smin, smax), _rng.randf_range(0.0, 360.0), opts)
		if not decal_spots.has(name):
			decal_spots[name] = []
		decal_spots[name].append(p)
		placed += 1


## Decals on walls (stains, soot, mould): find a wall from a floor spot and stick it on.
func _scatter_wall_decal(name: String, count: int, smin: float, smax: float, opts: Dictionary) -> void:
	var placed := 0
	for attempt in count * 30:
		if placed >= count:
			break
		var pv: Variant = _random_floor()
		if pv == null:
			continue
		var p: Vector3 = pv
		var w := _wall_near(p, 3.0)
		if w.is_empty():
			continue
		var n: Vector3 = w.normal
		var hit_p: Vector3 = p + Vector3(0, 0.5, 0) + (w.dir as Vector3) * float(w.dist)
		var size := _rng.randf_range(smin, smax)
		var y := float(opts.get("height", 1.2)) + _rng.randf_range(-0.3, 0.6)
		var d := put(self, name, Vector3(hit_p.x, p.y + y, hit_p.z), size, 0.0, opts)
		if d == null:
			continue
		# decal projects along its -Y: point it into the wall
		d.basis = Basis.looking_at(-n, Vector3.UP) * Basis(Vector3.RIGHT, deg_to_rad(90))
		d.size = Vector3(size, 0.6, size * float(opts.get("aspect", 1.0)))
		placed += 1
