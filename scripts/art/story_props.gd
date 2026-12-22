extends Node3D
## Story props (quality plan step 26, 2026-12-21, 0 credits): small scenes on every map
## that hint at what happened here before the fight, built from props the maps already
## have plus code-made decals (tools/story_decals.py). Halo maps do this all the time: a
## crashed Warthog, a trail in the snow, someone's camp.
##   Desert Ruins     jeep tracks across the sand to a burnt-out jeep on its side
##   Polar Outpost    sled tracks over the lake, boot prints to the huts, a fallen mast
##   Sunny Lagoon     footprints from the boat up the beach, a canoe dragged to the water
##   Jungle Temple    an expedition camp by the crashed plane, with a fire and a trail in
##   Sunken Base      a leak in a corner lab: dripping and spreading water
##   Orbital Station  a cargo spill where a cart tipped over by the hangar
##   Foundry          a spilled pour: ingots across the floor, a tipped mould, scorching
##   Server Farm      a repair left half done: a panel off, cables out, a parts cart
##   Deep Shaft       a derailed ore cart, a dropped lamp still burning
##   Lantern Market   a delivery that went over: crates of crabs and fish, wet floor
##   Hollow Manor     drag marks from the front door to a freshly dug grave, candles
##   Head Office      an evacuation: knocked-over chairs, papers down the corridor
##   High Roller      a heist gone wrong: gold bars and chips across the floor
## Every prop checks it is on open floor and at least 2.5 m from spawns, weapons,
## power-ups, flags and launchers, or it is left out. Big props (a jeep on its side,
## an ore cart, a parts cart) are solid, so nobody walks or jumps through them (Joe,
## 2026-12-21); flat or small ones (papers, chips, ingots, chairs) stay looks-only.
## Runs on the server too, so bots and the server see the same solid props.
## --no-story for before shots.

const Props := preload("res://scripts/art/props.gd")
const LifeFx := preload("res://scripts/art/life_fx.gd")
const DECALS := "res://assets/textures/decals/%s.png"
const DECALS_N := "res://assets/textures/decals/%s_n.png"
const KEEP_CLEAR := 2.5

var map_id := ""
var placed := 0
var skipped := 0
var top := 30.0   # where floor rays start: under the roof on indoor maps
var focus: Array[Vector3] = []   # the heart of each scene, for tools/story_shots.gd
var _avoid: Array[Vector3] = []
var _fx: Node3D
var _flames: Array = []   # [light, base energy, phase]
var _t := 0.0


static func attach(map: Node3D, id: String) -> void:
	if "--no-story" in OS.get_cmdline_user_args():
		return
	var n: Node3D = load("res://scripts/art/story_props.gd").new()
	n.name = "StoryProps"
	n.map_id = id
	map.add_child(n)


func _ready() -> void:
	set_process(false)
	# the map's collision and pickups exist after a couple of physics frames
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_inside_tree():
		return
	for g in ["spawn_points", "pickups", "powerups", "equipment_pickups", "launchers", "ctf"]:
		for n in get_tree().get_nodes_in_group(g):
			if n is Node3D:
				_avoid.append((n as Node3D).global_position)
	var fb = get_parent().get("FLAG_BASES")
	if fb is Array:
		for f in fb:
			_avoid.append(f)
	_fx = LifeFx.new()
	add_child(_fx)
	var fn := "_map_" + map_id
	if has_method(fn):
		call(fn)
	set_process(not _flames.is_empty())
	if OS.get_environment("LIGHT_DEBUG") == "1":
		print("STORY %s placed=%d skipped=%d" % [map_id, placed, skipped])


func _process(delta: float) -> void:
	_t += delta
	for f in _flames:
		var l := f[0] as OmniLight3D
		var ph: float = f[2]
		l.light_energy = float(f[1]) * (0.82 + 0.1 * sin(_t * 7.1 + ph) + 0.08 * sin(_t * 13.7 + ph * 2.0))


# ---------------------------------------------------------------- helpers

func _space() -> PhysicsDirectSpaceState3D:
	return get_world_3d().direct_space_state


## The floor under (x, z), searching down from y_top; null if none or too steep.
func _ground(x: float, z: float, y_top := -1.0, y_max := INF) -> Variant:
	if y_top < 0.0:
		y_top = top
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, y_top, z), Vector3(x, -30.0, z), 1)
	var h := _space().intersect_ray(q)
	if h.is_empty() or (h.normal as Vector3).y < 0.85 or float(h.position.y) > y_max:
		return null
	return h.position


func _clear_of_play(p: Vector3, r: float) -> bool:
	for a in _avoid:
		if Vector2(a.x - p.x, a.z - p.z).length() < KEEP_CLEAR + r and absf(a.y - p.y) < 3.0:
			return false
	return true


## A prop on the floor near (x, z). rot tilts it (degrees, about its base) after the yaw.
func _prop(kit: String, name: String, x: float, z: float, opts := {}, rot := Vector3.ZERO, y_top := -1.0, y_max := INF) -> Node3D:
	var g: Variant = _ground(x, z, y_top, y_max)
	if g == null and bool(opts.get("outside", false)):
		g = Vector3(x, float(opts.get("y", 0.0)), z)   # past the edge there is often no floor to hit
	if g == null:
		skipped += 1
		return null
	var p: Vector3 = g
	var r := float(opts.get("height", 1.0)) * 0.5
	if not bool(opts.get("outside", false)) and not _clear_of_play(p, r):
		skipped += 1
		return null
	var o := opts.duplicate()
	o.erase("outside")
	o.erase("y")
	var h := Props.place(self, kit, name, p + Vector3(0, float(o.get("lift", 0.0)), 0), o)
	if h == null:
		skipped += 1
		return null
	h.rotation_degrees += rot
	if not bool(opts.get("outside", false)):
		_solid_if_big(h)
	placed += 1
	if focus.is_empty():
		focus.append(p + Vector3(0, 0.6, 0))
	return h


const SOLID_MIN_SIDE := 0.7    # metres: both sides of the footprint at least this
const SOLID_MIN_HEIGHT := 0.5  # and at least this tall, or it stays looks-only


## Gives a big prop a collision box round its meshes (in its own turned frame), on
## the world layer like the map's blocks.
func _solid_if_big(h: Node3D) -> void:
	var inv := h.global_transform.affine_inverse()
	var bb := AABB()
	var first := true
	for n in h.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var b: AABB = (inv * mi.global_transform) * mi.get_aabb()
		bb = b if first else bb.merge(b)
		first = false
	if first:
		return
	var size := bb.size   # the holder is never scaled (Props.place scales the model inside)
	var flat := [size.x, size.z]
	flat.sort()
	if flat[0] < SOLID_MIN_SIDE or size.y < SOLID_MIN_HEIGHT:
		return
	var body := StaticBody3D.new()
	body.name = "Solid"
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = bb.size
	shape.shape = box
	shape.position = bb.get_center()
	body.add_child(shape)
	h.add_child(body)


## One decal pressed onto the floor; tint sets its colour and strength.
func _decal(name: String, p: Vector3, size: Vector2, yaw: float, tint: Color) -> Decal:
	if not ResourceLoader.exists(DECALS % name):
		return null
	var d := Decal.new()
	d.texture_albedo = load(DECALS % name)
	if ResourceLoader.exists(DECALS_N % name):
		d.texture_normal = load(DECALS_N % name)
	d.size = Vector3(size.x, 1.0, size.y)
	d.modulate = tint
	d.albedo_mix = 1.0
	d.normal_fade = 0.4          # floors and slopes, not the walls beside them
	d.upper_fade = 0.25
	d.lower_fade = 0.25
	d.cull_mask = 1
	d.distance_fade_enabled = true
	d.distance_fade_begin = 55.0
	d.distance_fade_length = 12.0
	add_child(d)
	d.global_position = p
	d.rotation_degrees.y = yaw
	return d


## A trail (tracks, prints, drag marks) along a line of floor points, as a row of short
## decals. Pieces over walls, steps or water (floor not within y_max) are left out.
func _trail(name: String, pts: Array, width: float, piece: float, tint: Color, y_max := 0.9, y_top := -1.0) -> void:
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var length := a.distance_to(b)
		var n := maxi(1, int(ceil(length / piece)))
		var dir := (b - a).normalized()
		for k in n:
			var c := a + dir * ((k + 0.5) * length / n)
			var g: Variant = _ground(c.x, c.y, y_top, y_max)
			if g == null:
				continue
			_decal(name, (g as Vector3) + Vector3(0, 0.1, 0), Vector2(width, length / n + 0.05), rad_to_deg(atan2(dir.x, dir.y)), tint)


## A scatter of one small prop around (x, z): count pieces within radius.
func _spill(kit: String, name: String, x: float, z: float, count: int, radius: float, height: float, seed_: int, opts := {}) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	for i in count:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * radius
		var o := opts.duplicate()
		o["height"] = height * rng.randf_range(0.8, 1.15)
		o["yaw"] = rng.randf() * 360.0
		_prop(kit, name, x + cos(a) * d, z + sin(a) * d, o, Vector3(rng.randf_range(-12, 12), 0, rng.randf_range(-12, 12)))


## A small fire: glowing embers, a flickering warm lamp and a thread of smoke.
func _fire(x: float, z: float, size := 1.0) -> void:
	var g: Variant = _ground(x, z)
	if g == null:
		return
	var p: Vector3 = g
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.1, 0.05, 0.02)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.42, 0.1)
	m.emission_energy_multiplier = 3.0
	var ember := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.35 * size
	cm.bottom_radius = 0.45 * size
	cm.height = 0.12
	cm.radial_segments = 10
	ember.mesh = cm
	ember.material_override = m
	add_child(ember)
	ember.global_position = p + Vector3(0, 0.06, 0)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.55, 0.22)
	l.light_energy = 1.6 * size
	l.omni_range = 7.0 * size
	l.shadow_enabled = false
	l.light_volumetric_fog_energy = 0.3
	add_child(l)
	l.global_position = p + Vector3(0, 0.6, 0)
	_flames.append([l, l.light_energy, float(_flames.size()) * 2.3])
	_fx.steam(p + Vector3(0, 0.3, 0), 0.8 * size, Color(0.35, 0.33, 0.3, 0.25), false)


func _smoke(x: float, z: float, size := 1.0, y_top := -1.0) -> void:
	var g: Variant = _ground(x, z, y_top)
	if g != null:
		_fx.steam((g as Vector3) + Vector3(0, 0.6, 0), size, Color(0.22, 0.21, 0.2, 0.28), false)


func _lamp_glow(at: Vector3, col: Color, energy: float, range_: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = range_
	l.shadow_enabled = false
	l.light_volumetric_fog_energy = 0.2
	add_child(l)
	l.global_position = at
	_flames.append([l, energy, float(_flames.size()) * 1.7])


func _v2(arr: Array) -> Array:
	var out := []
	for i in range(0, arr.size(), 2):
		out.append(Vector2(arr[i], arr[i + 1]))
	return out


# ---------------------------------------------------------------- the maps

## Desert Ruins: a patrol jeep came in from the north-west, swerved across the sand,
## and ended up on its side by the east edge, still smoking. The crew walked off west.
func _map_desert() -> void:
	var sand := Color(0.42, 0.3, 0.2, 0.75)
	_trail("tyre_tracks", _v2([-24, -40, -14, -35, -2, -31, 10, -30, 21, -27, 29, -22, 34, -18, 38, -16.5, 42, -15.5]), 2.2, 4.4, sand)
	_trail("tyre_tracks", _v2([-30, 41, -22, 34, -16, 30, -6, 29.5, 4, 31, 12, 35, 18, 41]), 2.2, 4.4, Color(0.42, 0.3, 0.2, 0.55))
	# nose down in the sand with one side sunk, burnt dark
	_prop("desert", "truck", 44.0, -14.0, {"height": 2.0, "yaw": 15.0, "tint": Color(0.3, 0.27, 0.24), "sink": 0.35, "outside": true}, Vector3(9, 0, -13))
	_decal("soot", Vector3(44, 0.1, -14), Vector2(8, 8), 30.0, Color(0.1, 0.09, 0.08, 0.85))
	_decal("oil_stain", Vector3(42.5, 0.1, -12.5), Vector2(3, 3), 0.0, Color(1, 1, 1, 0.9))
	_smoke(44.0, -14.5, 1.2)
	_prop("desert", "tyres", 40.6, -18.2, {"height": 0.9, "yaw": 70.0, "outside": true}, Vector3(78, 0, 0))
	_prop("desert", "jerrycans", 41.2, -11.2, {"height": 0.6, "yaw": 25.0, "outside": true}, Vector3(0, 0, 85))
	_trail("footprints", _v2([41, -13, 37, -11, 33, -8, 29, -6, 25, -5]), 0.5, 3.2, Color(0.32, 0.22, 0.14, 0.8))


## Polar Outpost: someone hauled a sled in over the lake from the north-west and walked
## to the huts; out past the north edge the old radio mast has come down in a storm.
func _map_antarctica() -> void:
	var snow := Color(0.3, 0.38, 0.52, 0.95)
	_trail("sled_tracks", _v2([-44, 39, -38, 38.5, -33, 37, -28.5, 35, -25.5, 33.5]), 1.4, 4.8, snow, 1.2)
	_trail("footprints", _v2([-23, 31.5, -22, 27, -21, 22, -20.5, 17]), 0.5, 3.2, Color(0.28, 0.35, 0.5, 0.9), 1.2)
	_trail("footprints", _v2([-16, 46, -14, 41, -10, 37, -6, 34.5]), 0.5, 3.2, Color(0.28, 0.35, 0.5, 0.75), 1.2)
	# the fallen mast leans over the edge rocks from outside the north edge
	var mast := _prop("antarctica", "mast", -12.0, -50.0, {"height": 16.0, "yaw": 0.0, "outside": true}, Vector3(-58, 0, 6))
	if mast:
		mast.position.y -= 0.6
	_prop("antarctica", "drums", -8.5, -45.5, {"height": 1.1, "yaw": 40.0, "outside": true}, Vector3(0, 0, 80))
	_prop("antarctica", "crates", -15.5, -45.0, {"height": 1.0, "yaw": -20.0, "outside": true})


## Sunny Lagoon: people came ashore from the boat and walked up the beach to the
## parasols; a canoe was dragged down to the water.
func _map_beach() -> void:
	var sand := Color(0.4, 0.3, 0.2, 0.8)
	_trail("footprints", _v2([29, 6, 25, 8, 20, 10.5, 15, 13, 10, 15, 6, 16.5]), 0.5, 3.2, sand, 2.5)
	_trail("footprints", _v2([28.5, 7.5, 24, 10, 19, 13, 14, 15.5]), 0.5, 3.2, Color(0.4, 0.3, 0.2, 0.6), 2.5)
	_trail("drag_marks", _v2([-36, 14, -34, 11, -32, 8, -30, 5]), 1.0, 4.0, Color(0.45, 0.35, 0.25, 0.5), 2.5)
	_prop("beach", "canoe", -36.5, 15.5, {"height": 0.7, "yaw": 60.0, "metal": false})
	_decal("papers", Vector3(9, 0.5, 15.5), Vector2(1.6, 1.6), 20.0, Color(0.95, 0.92, 0.85, 0.7))


## Jungle Temple: an expedition camped by the crashed plane: a tent, crates, a fire
## still going, and a trail of boot prints into the ruins.
func _map_rainforest() -> void:
	_prop("desert", "tent", -42.0, -22.0, {"height": 2.6, "yaw": 120.0, "tint": Color(0.55, 0.62, 0.42), "metal": false, "outside": true})
	_prop("rainforest", "crates", -39.0, -18.5, {"height": 1.1, "yaw": 15.0, "outside": true})
	_prop("desert", "ammocrates", -44.5, -18.0, {"height": 0.7, "yaw": -30.0, "outside": true})
	_fire(-40.0, -21.5, 1.0)
	_trail("footprints", _v2([-39, -20, -35, -19, -31, -17, -27, -15.5, -23, -14]), 0.45, 3.2, Color(0.2, 0.15, 0.1, 0.6))


## Sunken Base: a seal has gone in a corner lab; water drips from the mezzanine and
## spreads over the floor.
func _map_underwater() -> void:
	top = 3.0
	for c: Vector3 in [Vector3(-31.5, 0, 31.5), Vector3(31.5, 0, -31.5)]:
		var g: Variant = _ground(c.x, c.z, 3.0)
		if g == null:
			continue
		var p: Vector3 = g
		_decal("puddle", p + Vector3(0, 0.1, 0), Vector2(5, 4), 20.0, Color(1, 1, 1, 0.85))
		_decal("puddle", p + Vector3(2.2, 0.1, -1.5), Vector2(3, 2.5), 70.0, Color(1, 1, 1, 0.75))
		_fx.drips(p + Vector3(0.6, 3.3, 0.4), 3.3, true)
		_fx.drips(p + Vector3(-0.8, 3.3, -0.6), 3.3, false)
		_prop("underwater", "barrels", c.x + 2.4, c.z + 1.2 * signf(c.z), {"height": 1.0, "yaw": 30.0}, Vector3(0, 0, 88), 3.0)


## Orbital Station: a cargo cart tipped over in the west hangar and spilled its crates.
func _map_space() -> void:
	top = 3.0
	_prop("space", "cart", -37.5, -8.5, {"height": 1.2, "yaw": 30.0}, Vector3(0, 0, 85), 4.0)
	_spill("space", "crates2", -36.0, -6.0, 3, 2.0, 0.7, 31)
	_decal("oil_stain", Vector3(-36.5, 0.1, -7.5), Vector2(2.2, 2.2), 0.0, Color(1, 1, 1, 0.6))


## Foundry: a pour went wrong: ingots across the floor, a mould on its side, scorch.
func _map_steel_mill() -> void:
	top = 3.0
	_spill("steel_mill", "ingots", -26.0, 26.0, 5, 2.5, 0.35, 41)
	_prop("steel_mill", "mould", -23.5, 27.5, {"height": 1.0, "yaw": 20.0}, Vector3(0, 0, 80))
	_decal("soot", Vector3(-25, 0.1, 26.5), Vector2(6, 6), 10.0, Color(0.1, 0.08, 0.07, 0.8))
	_decal("oil_stain", Vector3(-24, 0.1, 25), Vector2(2.6, 2.6), 0.0, Color(1, 1, 1, 0.7))
	_smoke(-24.5, 26.0, 0.6)


## Server Farm: a repair left half done: a rack's side panel off on the floor, cables
## pulled out, a cart of spare parts beside it.
func _map_data_centre() -> void:
	top = 3.0
	_prop("data_centre", "af_panel", -26.0, 15.0, {"height": 1.6, "yaw": 25.0, "lift": 0.12}, Vector3(-86, 0, 0))
	_prop("data_centre", "af_cart", -24.0, 13.2, {"height": 1.0, "yaw": -40.0})
	_prop("data_centre", "cables", -25.5, 16.8, {"height": 0.3, "yaw": 60.0})
	_decal("papers", Vector3(-25, 0.1, 14.5), Vector2(1.5, 1.5), 40.0, Color(0.9, 0.9, 0.9, 0.6))


## Deep Shaft: an ore cart jumped the rails and spilled; the miner's lamp is on the floor,
## still lit.
func _map_mine() -> void:
	top = 3.0
	_prop("mine", "cart", -24.0, -24.0, {"height": 1.3, "yaw": 35.0, "metal": false}, Vector3(0, 0, 70))
	_spill("mine", "ore", -22.5, -22.5, 4, 1.8, 0.4, 51, {"metal": false})
	var lamp := _prop("mine", "lamp", -21.0, -24.5, {"height": 0.45, "yaw": 0.0}, Vector3(0, 0, 80))
	if lamp:
		_lamp_glow(lamp.global_position + Vector3(0, 0.3, 0), Color(1.0, 0.75, 0.4), 0.9, 5.0)


## Lantern Market: a delivery cart went over: crab and fish crates across a wet floor.
func _map_wet_market() -> void:
	top = 3.0
	_prop("wet_market", "cart", 30.0, 2.0, {"height": 1.2, "yaw": 100.0, "metal": false}, Vector3(0, 0, 75))
	_prop("wet_market", "crabcrates", 28.0, 4.0, {"height": 0.6, "yaw": 20.0, "metal": false}, Vector3(15, 0, 60))
	_prop("wet_market", "fishcrate", 31.5, 4.5, {"height": 0.45, "yaw": -35.0, "metal": false})
	_decal("puddle", Vector3(29.5, 0.1, 3.5), Vector2(4.5, 3.5), 10.0, Color(1, 1, 1, 0.8))


## Hollow Manor: something was dragged from the front door to a freshly dug grave;
## candles burn beside it.
func _map_haunted_house() -> void:
	_trail("drag_marks", _v2([0, 9.5, -3, 12.5, -6.5, 16, -9.5, 19.5, -11.5, 21]), 1.0, 4.0, Color(0.2, 0.15, 0.1, 0.75))
	_prop("mine", "rubble", -13.8, 23.8, {"height": 0.7, "yaw": 30.0, "tint": Color(0.5, 0.4, 0.32), "metal": false})
	_decal("puddle", Vector3(-12.6, 0.1, 23.2), Vector2(2.0, 1.1), 0.0, Color(0.05, 0.04, 0.03, 0.95))
	var c := _prop("haunted_house", "candles", -11.0, 23.6, {"height": 0.35, "yaw": 0.0, "metal": false})
	if c:
		Props.glow(c, Color(1.0, 0.7, 0.35), 1.5)
		_lamp_glow(c.global_position + Vector3(0, 0.4, 0), Color(1.0, 0.68, 0.35), 0.8, 5.0)


## Head Office: everyone left in a hurry: chairs knocked over, papers down the floor.
func _map_office() -> void:
	top = 3.0
	_prop("office", "chair", 4.5, 9.0, {"height": 1.0, "yaw": 40.0}, Vector3(85, 0, 0))
	_prop("office", "chair", -6.0, 8.0, {"height": 1.0, "yaw": -70.0}, Vector3(0, 0, 80))
	_prop("office", "boxes", 1.5, 10.5, {"height": 0.5, "yaw": 15.0}, Vector3(0, 0, 25))
	for p in [Vector3(-2, 0, 9), Vector3(0.5, 0, 8.2), Vector3(3, 0, 9.8), Vector3(6, 0, 8.6), Vector3(-4.5, 0, 10)]:
		var g: Variant = _ground(p.x, p.z, 3.0)
		if g != null:
			_decal("papers", (g as Vector3) + Vector3(0, 0.1, 0), Vector2(1.4, 1.4), p.x * 40.0, Color(0.95, 0.95, 0.92, 0.75))


## High Roller: a heist gone wrong: gold bars and chips dropped across the floor.
func _map_casino() -> void:
	top = 3.0
	_spill("casino", "goldbars", 18.0, -14.0, 3, 1.6, 0.3, 61, {"metal": true})
	for p in [Vector3(16, 0, -13), Vector3(13.5, 0, -11.5), Vector3(11, 0, -10.5)]:
		var g: Variant = _ground(p.x, p.z, 3.0)
		if g != null:
			_decal("chips", (g as Vector3) + Vector3(0, 0.1, 0), Vector2(1.3, 1.3), p.x * 30.0, Color(0.75, 0.42, 0.26, 0.9))
	_prop("casino", "stool", 15.0, -15.5, {"height": 0.8, "yaw": 10.0}, Vector3(80, 0, 0))
