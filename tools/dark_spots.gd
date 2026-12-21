extends Node
## Dev helper (lighting pass, 2026-12-21): finds where a fighter would stand in the dark.
## Samples the walkable floor (the bot navmesh, only parts a player can reach from a
## spawn) every ~1.5 m and estimates the light falling on a standing fighter's chest:
## every lamp and spot (range falloff, cone, and a ray to see if a wall blocks it), the
## sun (blocked or not) and the flat ambient. Prints the darkest clusters and writes JSON
## for tools/dark_spots.py to draw a map.
## xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 64x64 res://tools/dark_spots.tscn -- --map=rainforest --out=/tmp/dark_rainforest.json
## Each point: x, y, z, lamp light, sun light, head room. --no-light-fix gives the
## numbers before scripts/art/light_fix.gd.

const Maps := preload("res://scripts/maps.gd")
const Nav := preload("res://scripts/bot_nav.gd")
const CHEST := 1.25
const SPACING := 1.5


func _ready() -> void:
	var out := "/tmp/dark.json"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	var id: String = Maps.chosen()
	var map: Node3D = Maps.build(id)
	add_child(map)
	# lamps from LightAccents / LightFix arrive a second or two after the build
	await get_tree().create_timer(3.0).timeout
	for i in 4:
		await get_tree().physics_frame
	var space := map.get_world_3d().direct_space_state
	var env: Environment = null
	for we in map.find_children("*", "WorldEnvironment", true, false):
		env = (we as WorldEnvironment).environment
		break
	var exposure := env.tonemap_exposure if env else 1.0
	var ambient := 0.0
	if env:
		ambient = env.ambient_light_energy * _lum(env.ambient_light_color)
		if env.ambient_light_source != Environment.AMBIENT_SOURCE_COLOR:
			ambient = env.ambient_light_energy * 0.6   # sky ambient: rough
	var lights: Array = []
	for n in map.find_children("*", "Light3D", true, false):
		var l := n as Light3D
		if not l.visible or l.light_energy <= 0.0 or not l.is_inside_tree():
			continue
		lights.append(l)
	var starts: Array = []
	for m in get_tree().get_nodes_in_group("spawn_points"):
		starts.append(m.global_position)
	Nav.ensure(map)
	var waited := 0
	while not Nav._ready_now() and waited < 3000:
		await get_tree().physics_frame
		waited += 1
	for i in 10:
		await get_tree().physics_frame
	var pts: Array[Vector3] = []
	print("DARKDBG spawns=%d nav=%s" % [starts.size(), Nav._ready_now()])
	if Nav._ready_now():
		var nm: NavigationMesh = Nav._region.navigation_mesh
		var verts := nm.get_vertices()
		var snapped_starts: Array = []
		for s in starts:
			snapped_starts.append(Nav.snap(s))
		var seen := {}
		for pi in nm.get_polygon_count():
			var idx := nm.get_polygon(pi)
			var c := Vector3.ZERO
			for k in idx:
				c += verts[k]
			c /= float(idx.size())
			var ok := false
			for st in snapped_starts:
				var pth := Nav.path(st, c)
				if pth.size() > 0 and pth[pth.size() - 1].distance_to(c) < 0.6:
					ok = true
					break
			if not ok:
				continue
			# fan out over the polygon: centre plus points towards each corner
			var cand: Array[Vector3] = [c]
			for k in idx:
				cand.append(c.lerp(verts[k], 0.66))
			for p in cand:
				var key := Vector3i(int(floor(p.x / SPACING)), int(floor(p.y / 2.0)), int(floor(p.z / SPACING)))
				if seen.has(key):
					continue
				seen[key] = true
				pts.append(p)
	var rows: Array = []
	for p in pts:
		var at := p + Vector3(0, CHEST, 0)
		var direct := 0.0
		var sun := 0.0
		for l in lights:
			var e := _light_at(l, at, space)
			if l is DirectionalLight3D:
				sun += e
			else:
				direct += e
		var up := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.3, 0), p + Vector3(0, 14, 0), 1))
		var ceil_h := float((up.position as Vector3).y - p.y) if not up.is_empty() else 99.0
		rows.append([snappedf(p.x, 0.1), snappedf(p.y, 0.1), snappedf(p.z, 0.1), snappedf(direct, 0.001), snappedf(sun, 0.001), snappedf(ceil_h, 0.1)])
	var data := {"map": id, "exposure": exposure, "ambient": ambient, "lights": lights.size(), "pts": rows,
		"spawns": starts.map(func(v): return [v.x, v.y, v.z])}
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	print("DARK %s pts=%d lights=%d ambient=%.2f exposure=%.2f -> %s" % [id, rows.size(), lights.size(), ambient, exposure, out])
	get_tree().quit()


func _lum(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b


## Light reaching a point from one light (Godot 4's falloff and cone), 0 if a wall is in the way.
func _light_at(l: Light3D, at: Vector3, space: PhysicsDirectSpaceState3D) -> float:
	var e := l.light_energy * _lum(l.light_color)
	if l is DirectionalLight3D:
		if l.sky_mode == DirectionalLight3D.SKY_MODE_SKY_ONLY:
			return 0.0
		var to_sun := l.global_transform.basis.z.normalized()
		if _blocked(space, at, at + to_sun * 150.0):
			return 0.0
		return e * 0.6
	var lp := l.global_position
	var d := at.distance_to(lp)
	var r: float = l.omni_range if l is OmniLight3D else (l as SpotLight3D).spot_range
	if d >= r:
		return 0.0
	var decay: float = l.omni_attenuation if l is OmniLight3D else (l as SpotLight3D).spot_attenuation
	var nd := pow(d / r, 4.0)
	var att := pow(maxf(1.0 - nd, 0.0), 2.0) * pow(maxf(d, 0.5), -decay)
	if l is SpotLight3D:
		var sl := l as SpotLight3D
		var ang := rad_to_deg((-sl.global_transform.basis.z).angle_to((at - lp).normalized()))
		if ang > sl.spot_angle:
			return 0.0
		att *= 1.0 - pow(ang / sl.spot_angle, 1.0 / maxf(sl.spot_angle_attenuation, 0.01))
	# stop short of the lamp itself, which is often tucked into a ceiling or fixture
	var dir := (lp - at).normalized()
	if _blocked(space, at, lp - dir * minf(0.4, d * 0.5)):
		return 0.0
	return e * att


func _blocked(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> bool:
	# Invisible walls and lids (bodies with no mesh) don't shade; everything else does.
	var skip: Array[RID] = []
	for i in 8:
		var q := PhysicsRayQueryParameters3D.create(a, b, 1, skip)
		var h := space.intersect_ray(q)
		if h.is_empty():
			return false
		var c: Object = h.collider
		if c is CSGShape3D:   # hidden ones sit under a prop, which does shade
			return true
		if c is StaticBody3D and not (c as Node).find_children("*", "MeshInstance3D", true, false).is_empty():
			return true
		skip.append(h.rid)
	return false
