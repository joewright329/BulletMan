extends "res://scripts/art/clutter.gd"
## Set dressing (quality plan steps 20 and 23, 2026-12-21): a second layer of Meshy props
## on the weakest maps, so their rooms read as working places like Halo's do (a hangar
## with a docked shuttle and a loader mech, grow racks in the hydroponics pods ...).
## Each zone is one Clutter scatter (same rules: physics checks against the map's own
## collision, wall / corner / floor placement, tall props get a slightly smaller solid
## body) over one rectangle of the map, kept clear of spawns, weapons, power-ups,
## equipment, launchers and flags. A few hero pieces outside the play space are placed
## by hand in _fixed_<map>(). Runs on clients and the server alike, so the solid
## bodies match everywhere; --no-dressing leaves it all out for before shots.
## Props: assets/models/<kit>/<name>.glb (Meshy text-to-3d, PBR refine).

const KEEP := 2.2   # metres from spawns and pickups (Clutter's default is 1.6)
const AVOID := ["equipment_pickups", "launchers"]

## map id -> zones: [seed, Rect2 area, levels, props, mirror]. Props as in Clutter:
## [kit, name, count, opts, rule]. Rules: "floor", "wall", "corner".
## mirror (symmetric maps, so neither side gets extra cover): "point" copies every prop
## to (-x, -z) turned 180 degrees, "x" to (-x, z), "z" to (x, -z). A prop whose copy
## has no room is taken out, so both sides always match. A sixth entry "indoor" keeps
## the zone to floors under a roof (Sunken Base's glass tunnel tops are not floors).
const ZONES := {
	"space": [   # point-symmetric: mirror the north half and the north pod
		# hangars, east and west (each on its own: the east one also holds the train stop
		# and the cargo-spill story scene, so a mirror copy never fits): a parked loader
		# a cargo container and a fuel cart against the walls (the loader mechs work the
		# docking pads outside, _fixed_space: every hangar corner already has lockers)
		[611, Rect2(-39.7, -9.5, 7.4, 19.0), [0.0], [
			["space", "sp_container", 1, {"height": 1.3}, "wall"],
			["space", "sp_fuelcart", 1, {"height": 1.5}, "wall"],
		]],
		[612, Rect2(32.3, -9.5, 7.4, 19.0), [0.0], [
			["space", "sp_container", 1, {"height": 1.3}, "wall"],
			["space", "sp_fuelcart", 1, {"height": 1.5}, "wall"],
		]],
		# atrium, wings and corridors: suit racks, gas banks, workbenches against walls
		[613, Rect2(-32.0, -12.5, 64.0, 12.4), [0.0, 5.0], [
			["space", "sp_evarack", 2, {"height": 2.2}, "wall"],
			["space", "sp_gasrack", 1, {"height": 2.0}, "wall"],
			["space", "sp_bench", 2, {"height": 1.5}, "wall"],
		], "point"],
		# hydroponics pod and service corridor: grow racks, a med bay
		[614, Rect2(-40.0, -33.0, 80.0, 20.3), [0.0, 5.0], [
			["space", "sp_planter", 8, {"height": 1.3}, "wall"],
			["space", "sp_medbed", 1, {"height": 1.5}, "wall"],
			["space", "sp_gasrack", 1, {"height": 2.0}, "corner"],
			["space", "sp_bench", 1, {"height": 1.5}, "wall"],
			["space", "sp_container", 1, {"height": 1.3}, "wall"],
		], "point"],
	],
	"data_centre": [   # not symmetric (cooling plant west, NOC east): one pass each
		# cooling yard: a transformer, condensers, a skip, a forklift, cable drum, stock
		[621, Rect2(-45.5, -19.5, 14.0, 39.0), [0.0, 3.2], [
			["data_centre", "df_transformer", 1, {"height": 2.6}, "corner"],
			["data_centre", "df_condenser", 2, {"height": 1.6}, "wall"],
			["data_centre", "df_dumpster", 1, {"height": 1.5}, "wall"],
			["data_centre", "df_forklift", 1, {"height": 2.1}, "wall"],
			["data_centre", "df_spool", 1, {"height": 1.6}, "wall"],
			["data_centre", "df_boxes", 1, {"height": 1.6}, "wall"],
		]],
		# the hall's outer aisles and the wings only (the rack aisles are where the fights
		# are, so nothing new there): a rack opened for repair, rolling steps, boxed kit
		[622, Rect2(-29.0, -19.5, 58.0, 5.6), [0.0, 4.0], [
			["data_centre", "df_rackopen", 1, {"height": 2.3}, "wall"],
			["data_centre", "df_ladder", 1, {"height": 1.8}, "wall"],
			["data_centre", "df_boxes", 1, {"height": 1.5}, "wall"],
		]],
		[623, Rect2(-29.0, 13.9, 58.0, 5.6), [0.0, 4.0], [
			["data_centre", "df_rackopen", 1, {"height": 2.3}, "wall"],
			["data_centre", "df_ladder", 1, {"height": 1.8}, "wall"],
			["data_centre", "df_boxes", 1, {"height": 1.5}, "wall"],
		]],
	],
	"antarctica": [   # huts mirror east-west; the lab and the ice are one-offs
		# the huts: a bunk, a wood stove, a supply shelf, a ski rack
		[631, Rect2(-27.0, -4.0, 10.0, 8.0), [0.0], [
			["antarctica", "pl_stove", 1, {"height": 2.4}, "wall"],
			["antarctica", "pl_bunk", 2, {"height": 1.7}, "wall"],
			["antarctica", "pl_shelf", 2, {"height": 2.0}, "wall"],
			["antarctica", "pl_skirack", 1, {"height": 1.8}, "wall"],
		], "x"],
		# the lab: the radio desk, an ice-core bench, a shelf, both floors
		[632, Rect2(-6.8, -4.8, 13.6, 9.6), [0.0, 3.5], [
			["antarctica", "pl_radio", 2, {"height": 1.5}, "wall"],
			["antarctica", "pl_corebench", 2, {"height": 1.5}, "wall"],
			["antarctica", "pl_shelf", 2, {"height": 2.0}, "wall"],
		]],
		# out on the ice, against the station walls: ski racks (snowmobiles park outside
		# the play space, _fixed_antarctica: in here one nosed into the west roof ramp)
		[633, Rect2(-40.0, -40.0, 80.0, 80.0), [0.0], [
			["antarctica", "pl_skirack", 2, {"height": 1.8}, "wall"],
		]],
	],
	"underwater": [   # point-symmetric: dress the north half
		# labs, pods and the ring: a diving suit on its stand, a decompression chamber,
		# sonar, specimens, scuba racks, pumps, a tool cart
		[641, Rect2(-31.0, -37.0, 62.0, 36.9), [0.0, 3.5], [
			["underwater", "uw_divesuit", 2, {"height": 2.1}, "wall"],
			["underwater", "uw_chamber", 1, {"height": 2.0}, "wall"],
			["underwater", "uw_sonar", 2, {"height": 1.5}, "wall"],
			["underwater", "uw_specimen", 2, {"height": 2.0}, "wall"],
			["underwater", "uw_scuba", 2, {"height": 1.9}, "wall"],
			["underwater", "uw_pump", 1, {"height": 1.4}, "wall"],
			["underwater", "uw_toolcart", 2, {"height": 1.2}, "wall"],
			["underwater", "uw_winch", 1, {"height": 1.3}, "wall"],
		], "point", "indoor"],
	],
	"steel_mill": [   # Foundry (not symmetric): hall, catwalks and the yard
		# beam stock, a welding bay, a slag pot, control cabinets, a gas cage, and the
		# Server Farm's forklift and cable drum doing yard work
		[651, Rect2(-27.0, -19.0, 54.0, 52.0), [0.0, 5.0], [
			["steel_mill", "fm_cabinet", 2, {"height": 2.2}, "wall"],
			["steel_mill", "fm_welder", 1, {"height": 1.8}, "wall"],
			["steel_mill", "fm_slagpot", 1, {"height": 2.0, "metal": false}, "corner"],
			["steel_mill", "fm_gascage", 1, {"height": 2.2}, "corner"],
			["steel_mill", "fm_beams", 2, {"height": 0.9}, "wall"],
			["data_centre", "df_forklift", 1, {"height": 2.1}, "wall"],
			["data_centre", "df_spool", 1, {"height": 1.5}, "wall"],
		]],
	],
	"rainforest": [   # Jungle Temple (not symmetric)
		# a jaguar statue guarding the ruins, a fallen carved pillar, an offering altar,
		# stone braziers (the expedition's second tent goes in its camp, _fixed_rainforest)
		[661, Rect2(-40.0, -36.0, 80.0, 72.0), [0.0], [
			["rainforest", "jt_statue", 2, {"height": 2.0, "metal": false}, "wall"],
			["rainforest", "jt_statue", 1, {"height": 2.0, "metal": false}, "floor"],
			["rainforest", "jt_altar", 1, {"height": 1.6, "metal": false}, "wall"],
			["rainforest", "jt_brazier", 2, {"height": 1.1, "metal": false, "tint": Color(1.6, 1.55, 1.45)}, "wall"],
			["rainforest", "jt_pillar", 2, {"height": 0.9, "metal": false}, "floor"],
		]],
	],
}

var map_id := ""
var mirror := ""
var indoor := false   # only floors with a roof within 8 m (not the tops of glass tunnels)


static func attach(map: Node3D, id: String) -> void:
	if "--no-dressing" in OS.get_cmdline_user_args():
		return
	var zones: Array = ZONES.get(id, [])
	var k := 0
	for z in zones:
		var c: Node3D = load("res://scripts/art/set_dressing.gd").new()
		c.name = "SetDressing%d" % k
		c.map_id = id
		c.seed_ = int(z[0])
		c.area = z[1]
		c.levels = z[2]
		c.props = z[3]
		c.keep_clear = KEEP
		c.extra_groups = AVOID
		c.mirror = z[4] if z.size() > 4 else ""
		c.indoor = z.size() > 5 and z[5] == "indoor"
		map.add_child(c)
		k += 1
	var fixed := "_fixed_" + id
	var d: Node3D = load("res://scripts/art/set_dressing.gd").new()
	if d.has_method(fixed):
		d.name = "SetDressingFixed"
		map.add_child(d)
		d.call(fixed, map)
	else:
		d.free()


func _ready() -> void:
	if props.is_empty():
		return
	# after the map's own clutter has its solid bodies in the physics space
	for i in 3:
		await get_tree().physics_frame
	if not is_inside_tree():
		return
	# launchers have no group: keep clear of the map's pad and teleporter ends, and of
	# the story scenes and explosive barrels
	var map := get_parent()
	for key in ["JUMP_PADS", "TELEPORTERS"]:
		var arr = map.get(key)
		if arr is Array:
			for pair in arr:
				for p in pair:
					if p is Vector3:
						_avoid.append(p)
	for g in ["breakables"]:
		for n in get_tree().get_nodes_in_group(g):
			if n is Node3D:
				_avoid.append((n as Node3D).global_position)
	# every prop already in the map (looks-only ones too: story scenes, hero machines,
	# landmarks) counts as taken, so new props never sink into old ones
	for n in map.find_children("*", "Node3D", true, false):
		if n.has_meta("prop") and not is_ancestor_of(n):
			_taken.append([(n as Node3D).global_position, 0.9])
	var story := map.get_node_or_null("StoryProps")
	if story != null:
		for n in story.get_children():
			if n is Node3D:
				_avoid.append((n as Node3D).global_position)
	await super._ready()
	_drop_unbacked()
	if mirror != "":
		await get_tree().physics_frame
		_mirror_all()


## Clutter can slide a wall prop into a doorway when its wall ray hit a door jamb at an
## angle. A wall or corner prop must have wall right behind its middle and both ends,
## or it is taken out (a doorway or a gap in a railing is never blocked).
const PERCH_FLOOR := 2.0   # props standing this high up (catwalks, decks) ...
const PERCH_MIN_H := 1.0   # ... and at least this tall get a no-standing lid


## As Clutter's, plus: a tall prop up on a catwalk or deck is a step to a perch near
## the roof (the glitch hunter stood on Foundry catwalk props at 7.2 m), so the body
## carries on 2.5 m above its top: nobody can stand there. Low on the floor, props stay
## climbable like any crate.
func _make_solid(h: Node3D, half: Vector3) -> void:
	super(h, half)
	if h.global_position.y < PERCH_FLOOR or half.y * 2.0 < PERCH_MIN_H:
		return
	var body := h.get_node_or_null("Solid") as StaticBody3D
	if body == null:
		return
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(half.x * 2.0, 2.5, half.z * 2.0)
	cs.shape = bx
	cs.position.y = half.y * 2.0 + 1.25
	body.add_child(cs)


func _floor_at(x: float, z: float, lvl: float) -> Variant:
	var f: Variant = super._floor_at(x, z, lvl)
	if f == null or not indoor:
		return f
	var p: Vector3 = f
	if _ray(p + Vector3(0, 0.05, 0), p + Vector3(0, 8.0, 0)).is_empty():
		return null
	return f


func _drop_unbacked() -> void:
	var rules := {}
	for p in props:
		rules[p[1]] = p[4] if p.size() > 4 else "floor"
	for h in get_children():
		if not (h is Node3D and h.has_meta("prop")):
			continue
		var n := h as Node3D
		if rules.get(n.get_meta("prop"), "floor") == "floor":
			continue
		var box := Props._aabb(n, Transform3D.IDENTITY)
		var back := -n.basis.z.normalized()
		var side := n.basis.x.normalized()
		var w := maxf(box.size.x, box.size.z) * 0.5   # half width along the wall (long side)
		var depth := minf(box.size.x, box.size.z)
		var ok := true
		for k in [-0.8, 0.0, 0.8]:
			var o: Vector3 = n.position + Vector3(0, 0.5, 0) + side * w * float(k)
			if _ray(o, o + back * (depth + 0.6)).is_empty():
				ok = false
				break
		if not ok:
			if n.get_node_or_null("Solid") != null:
				n.get_node("Solid").queue_free()
			n.queue_free()


func _mirror_all() -> void:
	var kept := 0
	var dropped := 0
	for h in get_children():
		if not (h is Node3D and h.has_meta("prop")):
			continue
		var src := h as Node3D
		var box := Props._aabb(src, Transform3D.IDENTITY)   # in this node's space (it sits at the origin)
		var p := src.position
		var mp := Vector3(-p.x if mirror != "z" else p.x, p.y, -p.z if mirror != "x" else p.z)
		var c := box.get_center()
		var mc := Vector3(-c.x if mirror != "z" else c.x, c.y, -c.z if mirror != "x" else c.z)
		var half := box.size * 0.5 - Vector3(0.12, 0.08, 0.12)
		var ok := not _near_avoid(mp, maxf(half.x, half.z) * 0.6) \
				and _box_clear(mc + Vector3(0, 0.04, 0), Vector3(maxf(half.x, 0.05), maxf(half.y, 0.05), maxf(half.z, 0.05)))
		if ok:   # and there must be floor under the copy
			var f: Variant = _floor_at(mp.x, mp.z, mp.y)
			ok = f != null and absf((f as Vector3).y - mp.y) < 0.06
		if not ok:
			src.queue_free()
			dropped += 1
			continue
		var d := src.duplicate() as Node3D
		d.position = mp
		match mirror:
			"point": d.rotation_degrees.y = src.rotation_degrees.y + 180.0
			"x": d.rotation_degrees.y = -src.rotation_degrees.y
			"z": d.rotation_degrees.y = 180.0 - src.rotation_degrees.y
		add_child(d)
		kept += 1
	if OS.is_debug_build() and "--dress-log" in OS.get_cmdline_user_args():
		print("set dressing %s mirror: %d kept, %d dropped" % [name, kept, dropped])


func _near_avoid_point(p: Vector3, r: float) -> bool:
	for a in _avoid:
		if Vector2(a.x - p.x, a.z - p.z).length() < keep_clear + r and absf(a.y - p.y) < 2.5:
			return true
	return false


# ------------------------------------------------------------ hand-placed hero pieces

## A box that only shows (no collision).
func _slab(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	m.mesh = bm
	m.material_override = mat
	m.position = pos
	parent.add_child(m)
	return m


## Orbital Station: a docking pad outside each hangar window with a cargo shuttle on
## it, a loader mech and stacked containers, lit by pad lamps, so the hangar looks
## out on a working dock. Out of reach.
func _fixed_space(map: Node3D) -> void:
	for s: float in [1.0, -1.0]:
		var x0 := 40.4 * s
		_slab(self, Vector3(s * 46.0, -0.35, 0), Vector3(11.0, 0.7, 13.0), map.get("floor_m"))   # pad deck
		_slab(self, Vector3(s * 46.0, 0.02, -6.3), Vector3(11.0, 0.05, 0.25), map.get("stripe"))
		_slab(self, Vector3(s * 46.0, 0.02, 6.3), Vector3(11.0, 0.05, 0.25), map.get("stripe"))
		var sh := Props.place(self, "space", "sp_shuttle", Vector3(s * 46.5, 0.0, -2.2 * s), {"height": 5.0, "yaw": 90.0 + 90.0 * s})
		if sh != null:
			sh.rotation_degrees.y += 12.0 * s
		Props.place(self, "space", "sp_loader", Vector3(s * 43.6, 0.0, 4.6 * s), {"height": 3.0, "yaw": 90.0 - 90.0 * s - 30.0})
		Props.place(self, "space", "sp_container", Vector3(s * 49.5, 0.0, 4.8 * s), {"height": 1.3, "yaw": 90.0})
		Props.place(self, "space", "sp_container", Vector3(s * 49.5, 1.3, 4.8 * s), {"height": 1.3, "yaw": 84.0})
		for zz: float in [-5.8, 5.8]:
			var l := OmniLight3D.new()
			l.position = Vector3(x0 + s * 2.0, 3.2, zz)
			l.light_color = Color(1.0, 0.82, 0.6)
			l.light_energy = 1.6
			l.omni_range = 9.0
			add_child(l)


## Server Farm: security fence with razor wire along the top of the cooling yard walls
## (the walls are 3.4 m; an invisible barrier already stops anyone up there).
func _fixed_data_centre(_map: Node3D) -> void:
	const TOP := 3.4
	const SEC := 3.0
	var runs := [[Vector3(-46.0, TOP, -20.0), Vector3(-46.0, TOP, 20.0)],
		[Vector3(-46.0, TOP, -20.0), Vector3(-30.5, TOP, -20.0)],
		[Vector3(-46.0, TOP, 20.0), Vector3(-30.5, TOP, 20.0)]]
	for r in runs:
		var a: Vector3 = r[0]
		var b: Vector3 = r[1]
		var n := int(round(a.distance_to(b) / SEC))
		var d := (b - a) / float(n)
		var yaw := rad_to_deg(atan2(d.x, d.z)) + 90.0
		for k in n:
			Props.place(self, "data_centre", "df_fence", a + d * (k + 0.5), {"fit": Vector3(d.length() + 0.05, 1.7, 0.35), "yaw": yaw, "shadow": false})


## Polar Outpost: out past the edge of play, a supply dump of snowed-over containers,
## parked snowmobiles and three small wind turbines out on the ice.
func _fixed_antarctica(_map: Node3D) -> void:
	for spot in [[Vector3(-47.0, 0, 14.0), 95.0], [Vector3(-48.5, 0, 20.5), 80.0], [Vector3(47.5, 0, -6.0), -85.0], [Vector3(22.0, 0, 48.0), 175.0]]:
		Props.place(self, "antarctica", "pl_container", spot[0], {"height": 2.6, "yaw": spot[1], "sink": 0.15})
	for spot in [[Vector3(-44.0, 0, 9.0), 30.0], [Vector3(45.0, 0, -12.0), 200.0], [Vector3(26.5, 0, 45.5), 120.0]]:
		Props.place(self, "antarctica", "pl_snowmobile", spot[0], {"height": 1.3, "yaw": spot[1]})
	for spot in [[Vector3(-36.0, 0, -52.0), 20.0], [Vector3(52.0, 0, 40.0), 200.0], [Vector3(-55.0, 0, 30.0), 75.0]]:
		Props.place(self, "antarctica", "pl_turbine", spot[0], {"height": 13.0, "yaw": spot[1]})


## Jungle Temple: a second, better-kept tent at the expedition camp by the crashed plane.
func _fixed_rainforest(_map: Node3D) -> void:
	Props.place(self, "rainforest", "jt_tent", Vector3(-40.5, 0, -25.5), {"height": 2.2, "yaw": 150.0, "metal": false})
