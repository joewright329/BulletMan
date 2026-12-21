extends Node
## Speed check: once a match is running, counts what the map asks the computer to do
## each frame and where the frame time goes, then quits.
##   godot --path . -- --host --bot --map=office --gfx=medium --perf-probe
## Prints one "PERF ..." line per measure plus a census of the map:
##   draw calls, objects, primitives drawn, frame / process / physics ms, CPU and GPU
##   render ms (the GPU number is the software renderer's on the cloud: compare maps and
##   changes with each other, never read it as real Mac speed), node counts, meshes,
##   shadow casters, shadow lamps, particles, scripts that run every frame.

const Gfx := preload("res://scripts/gfx.gd")
const Maps := preload("res://scripts/maps.gd")

var settle := 8.0
var measure := 12.0
var deep := false   # --perf-probe=deep: also what each part of the map costs, from one fixed view
var views := ""     # --perf-probe=views:DIR : fixed cameras at every spawn point, same every run; pictures to DIR


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	while get_tree().current_scene.find_child("LightPass", true, false) == null:
		await get_tree().create_timer(0.5).timeout
	await get_tree().create_timer(settle).timeout
	if views != "":
		print(_csg_census(get_tree().current_scene))
		await _views()
		get_tree().quit()
		return
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var n := 0
	var sums := {}
	var worst := 0.0
	var t0 := Time.get_ticks_usec()
	var last := t0
	while (Time.get_ticks_usec() - t0) / 1e6 < measure:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		worst = maxf(worst, (now - last) / 1000.0)
		last = now
		n += 1
		var s := {
			"draw": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			"objects": Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
			"prims": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
			"process_ms": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			"physics_ms": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
			"cpu_render_ms": RenderingServer.viewport_get_measured_render_time_cpu(vp)
				+ RenderingServer.get_frame_setup_time_cpu(),
			"gpu_ms": RenderingServer.viewport_get_measured_render_time_gpu(vp),
		}
		for k in s:
			sums[k] = float(sums.get(k, 0.0)) + float(s[k])
	var secs := (Time.get_ticks_usec() - t0) / 1e6
	var line := "PERF fps=%.2f worst_ms=%d" % [n / secs, roundi(worst)]
	for k in sums:
		line += " %s=%.1f" % [k, float(sums[k]) / n]
	print(line)
	print(_census(get_tree().current_scene))
	_static_parts()
	if deep:
		await _deep()
	get_tree().quit()


## From the player's view of the moment, held still: hide one part of the map at a time
## and see how many draw calls and triangles it was costing; then the shadow passes.
func _deep() -> void:
	var map: Node = get_tree().current_scene.find_child("LightPass", true, false).get_parent()
	if DisplayServer.get_name() == "headless":
		await _deep_cpu(map)
		return
	var live := get_viewport().get_camera_3d()
	var cam := Camera3D.new()
	cam.fov = live.fov
	cam.far = live.far
	map.add_child(cam)
	cam.global_transform = live.global_transform
	cam.current = true
	var base := await _sample()
	print("DEEP base draw=%d prims=%d" % [base[0], base[1]])
	await _movers(map)
	await _ab_particles()
	if OS.get_environment("PERF_GPU") == "1":
		await _deep_gpu(map)
	if OS.get_environment("PERF_PARTS") != "1":
		return
	var parts := []
	for c in map.get_children():
		if c is Node3D and c != cam and (c as Node3D).visible:
			var st := _tris(c)
			if st[0] > 0:
				parts.append([c, st])
	for p in parts:
		var c: Node3D = p[0]
		c.visible = false
		var s := await _sample()
		c.visible = true
		print("DEEP part %s meshes=%d tris=%d casters=%d -> saves draw=%d prims=%d" % [
			c.name, p[1][0], p[1][1], p[1][2], base[0] - s[0], base[1] - s[1]])
	await _deep_cpu(map)
	# shadow passes
	var casters := []
	for n in map.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			casters.append([g, g.cast_shadow])
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var s2 := await _sample()
	print("DEEP all shadows off -> saves draw=%d prims=%d" % [base[0] - s2[0], base[1] - s2[1]])
	for c in casters:
		(c[0] as GeometryInstance3D).cast_shadow = c[1]


## The map's building blocks (CSG shapes): each visible one is its own draw call in
## every pass (view, each sun shadow slice, each shadow lamp near it).
func _csg_census(root: Node) -> String:
	var roots := 0
	var by := {}
	for n in root.find_children("*", "CSGShape3D", true, false):
		var c := n as CSGShape3D
		if not c.is_root_shape() or not c.is_visible_in_tree():
			continue
		roots += 1
		var kind := "other"
		var m: Material = c.material_override
		if m == null and "material" in c:
			m = c.get("material")
		if m is ShaderMaterial:
			kind = "shader:" + (m as ShaderMaterial).shader.resource_path.get_file()
		elif m is StandardMaterial3D:
			var sm := m as StandardMaterial3D
			kind = "standard" + ("-objtriplanar" if sm.uv1_triplanar and not sm.uv1_world_triplanar else "")
		elif m == null:
			kind = "nomat"
		kind += "/" + c.get_class()
		by[kind] = int(by.get(kind, 0)) + 1
	return "CSG roots=%d %s" % [roots, str(by)]


## The same views every run: a camera at each spawn point, eye height, looking at the
## middle of the map. Prints draw calls and triangles for each and the average, and
## saves a picture of each, so before/after compare like for like.
func _views() -> void:
	var map: Node = get_tree().current_scene.find_child("LightPass", true, false).get_parent()
	var pts: Array = []
	for n in get_tree().get_nodes_in_group("spawn_points"):
		if n is Node3D:
			pts.append((n as Node3D).global_position)
	pts.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.x * 1000.0 + a.z < b.x * 1000.0 + b.z)
	pts = pts.slice(0, 8)
	var mid := Vector3.ZERO
	for p in pts:
		mid += p
	mid /= maxf(pts.size(), 1)
	var cam := Camera3D.new()
	cam.fov = 75.0
	cam.far = 500.0
	map.add_child(cam)
	cam.current = true
	var tot := [0.0, 0.0]
	var mapname := Maps.chosen()
	for i in pts.size():
		var eye: Vector3 = pts[i] + Vector3(0, 1.6, 0)
		var look := Vector3(mid.x, eye.y, mid.z)
		if eye.distance_to(look) < 2.0:
			look = eye + Vector3(0, 0, -5)
		cam.look_at_from_position(eye, look, Vector3.UP)
		var s := await _sample(4)
		tot[0] += s[0]
		tot[1] += s[1]
		print("VIEW %s %d draw=%d prims=%d" % [mapname, i, s[0], s[1]])
		if views != "." and views != "":
			get_viewport().get_texture().get_image().save_jpg("%s/%s_%d.jpg" % [views, mapname, i], 0.9)
	print("VIEWS %s avg draw=%d prims=%d" % [mapname, roundi(tot[0] / maxf(pts.size(), 1)), roundi(tot[1] / maxf(pts.size(), 1))])


## The map's biggest parts by triangles (all of it, not just what's in view).
func _static_parts() -> void:
	var lp := get_tree().current_scene.find_child("LightPass", true, false)
	var map: Node = lp.get_parent()
	var parts := []
	var total := [0, 0, 0]
	for c in map.get_children():
		var st := _tris(c)
		if st[0] == 0:
			continue
		var nm := str(c.name)
		if nm.begins_with("@"):
			nm = c.get_class() + ("(" + (c.get_script() as Script).resource_path.get_file() + ")" if c.get_script() else "")
		parts.append([nm, st])
		for i in 3:
			total[i] += st[i]
	# merge same-named
	var merged := {}
	for p in parts:
		if not merged.has(p[0]):
			merged[p[0]] = [0, 0, 0, 0]
		for i in 3:
			merged[p[0]][i] += p[1][i]
		merged[p[0]][3] += 1
	var keys := merged.keys()
	keys.sort_custom(func(a, b): return merged[a][1] > merged[b][1])
	print("STATIC total meshes=%d tris=%d casters=%d" % total)
	for k in keys.slice(0, 14):
		var v: Array = merged[k]
		print("STATIC %s x%d meshes=%d tris=%d casters=%d" % [k, v[3], v[0], v[1], v[2]])


## Shadow casters that move: each one makes every shadow lamp it is near draw its
## shadows again, that frame. Grouped by what they are; "see-through" ones draw no
## shadow at all, so they force the redraw for nothing.
func _movers(map: Node) -> void:
	var all := get_tree().current_scene.find_children("*", "GeometryInstance3D", true, false)
	var before := {}
	for n in all:
		var g := n as GeometryInstance3D
		if g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and g.is_visible_in_tree():
			before[g] = g.global_transform
	for i in 20:
		await get_tree().process_frame
	var groups := {}
	for g in before:
		if not is_instance_valid(g):
			continue
		var moved: bool = not (g as GeometryInstance3D).global_transform.is_equal_approx(before[g])
		var parts := g is GPUParticles3D or g is CPUParticles3D
		if not moved and not parts:
			continue
		var owner_name := _owner_name(g)
		var key := "%s/%s%s" % [owner_name, g.get_class(), " see-through" if _see_through(g) else ""]
		groups[key] = int(groups.get(key, 0)) + 1
	var keys := groups.keys()
	keys.sort_custom(func(a, b): return groups[a] > groups[b])
	for k in keys:
		print("MOVER %s x%d" % [k, groups[k]])


func _owner_name(n: Node) -> String:
	var p := n
	while p:
		if p.get_script():
			return (p.get_script() as Script).resource_path.get_file()
		p = p.get_parent()
	return "?"


func _see_through(g: GeometryInstance3D) -> bool:
	var m: Material = g.material_override
	if m == null and g is MeshInstance3D and (g as MeshInstance3D).mesh and (g as MeshInstance3D).mesh.get_surface_count() > 0:
		m = (g as MeshInstance3D).get_active_material(0)
	if m == null and g is CPUParticles3D and (g as CPUParticles3D).mesh and (g as CPUParticles3D).mesh.get_surface_count() > 0:
		m = (g as CPUParticles3D).mesh.surface_get_material(0)
	if m is BaseMaterial3D:
		var bm := m as BaseMaterial3D
		return bm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and bm.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR \
			or bm.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED
	return false


## Before/after for the particle fix (Gfx._on_node_added): particles casting again vs
## not, alternating, from the same fixed view.
func _ab_particles() -> void:
	var ps := []
	for n in get_tree().current_scene.find_children("*", "GeometryInstance3D", true, false):
		if (n is CPUParticles3D or n is GPUParticles3D) and not bool((Gfx as Script).call("casts_shadow", n)):
			ps.append(n)
	var res := {"cast": [0, 0], "off": [0, 0]}
	for round in 2:
		for mode in ["cast", "off"]:
			for p in ps:
				if is_instance_valid(p):
					p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if mode == "cast" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var s := await _sample(10)
			res[mode][0] += s[0] / 2
			res[mode][1] += s[1] / 2
	print("AB particles n=%d  casting: draw=%d prims=%d   off: draw=%d prims=%d" % [ps.size(),
		res["cast"][0], res["cast"][1], res["off"][0], res["off"][1]])


## What each screen effect costs the graphics card, from the same fixed view: switch it
## off, time a few frames, switch it back. (Software renderer here: compare, don't quote.)
func _deep_gpu(map: Node) -> void:
	var env: Environment = (map.find_children("*", "WorldEnvironment", true, false)[0] as WorldEnvironment).environment
	var vp := get_viewport()
	var sun: DirectionalLight3D = null
	for n in map.find_children("*", "DirectionalLight3D", true, false):
		if (n as Light3D).shadow_enabled and (n as Node3D).is_visible_in_tree():
			sun = n
			break
	var film: Node = map.get_node_or_null("FilmFx")
	var probes := map.find_children("*", "ReflectionProbe", true, false)
	var gis := map.find_children("*", "VoxelGI", true, false)
	var lamps := []
	for n in map.find_children("*", "Light3D", true, false):
		if not n is DirectionalLight3D and (n as Light3D).shadow_enabled:
			lamps.append(n)
	var tests := [
		["ssao", func(on): env.ssao_enabled = on, env.ssao_enabled],
		["ssil", func(on): env.ssil_enabled = on, env.ssil_enabled],
		["ssr", func(on): env.ssr_enabled = on, env.ssr_enabled],
		["sdfgi", func(on): env.sdfgi_enabled = on, env.sdfgi_enabled],
		["volfog", func(on): env.volumetric_fog_enabled = on, env.volumetric_fog_enabled],
		["glow", func(on): env.glow_enabled = on, env.glow_enabled],
		["msaa", func(on): vp.msaa_3d = Viewport.MSAA_2X if on else Viewport.MSAA_DISABLED, vp.msaa_3d != Viewport.MSAA_DISABLED],
		["taa", func(on): vp.use_taa = on, vp.use_taa],
		["fxaa", func(on): vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if on else Viewport.SCREEN_SPACE_AA_DISABLED, vp.screen_space_aa != Viewport.SCREEN_SPACE_AA_DISABLED],
		["film", func(on): film.configure(Gfx.film_params() if on else {}), film != null and not Gfx.film_params().is_empty()],
		["probe", func(on): for p in probes: p.visible = on, not probes.is_empty() and probes[0].visible],
		["voxelgi", func(on): for g in gis: g.visible = on, not gis.is_empty() and gis[0].visible],
		["sun_shadow", func(on): sun.shadow_enabled = on, sun != null],
		["sun_4to2_splits", func(on): sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if on else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, sun != null and sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS],
		["lamp_shadows", func(on): for l in lamps: l.shadow_enabled = on, not lamps.is_empty()],
	]
	var b := await _gpu()
	print("DEEP gpu base gpu_ms=%.1f draw=%d prims=%d" % [b[0], b[1], b[2]])
	for t in tests:
		if not t[2]:
			print("DEEP gpu %s (off already)" % t[0])
			continue
		(t[1] as Callable).call(false)
		var g := await _gpu()
		(t[1] as Callable).call(true)
		print("DEEP gpu %s -> saves gpu_ms=%.1f (%d%%) draw=%d prims=%d" % [t[0], b[0] - g[0],
			roundi(100.0 * (b[0] - g[0]) / maxf(b[0], 0.01)), b[1] - g[1], b[2] - g[2]])
	var b2 := await _gpu()
	print("DEEP gpu base again gpu_ms=%.1f" % b2[0])


func _gpu() -> Array:
	var vp := get_viewport().get_viewport_rid()
	for i in 3:
		await get_tree().process_frame
	var a := [0.0, 0.0, 0.0]
	for i in 4:
		await get_tree().process_frame
		a[0] += RenderingServer.viewport_get_measured_render_time_gpu(vp) / 4.0
		a[1] += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME) / 4.0
		a[2] += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 4.0
	return a


## Frame time spent in scripts and engine updates: switch each kind off in turn.
func _deep_cpu(map: Node) -> void:
	var root := get_tree().root
	var base := await _proc_ms()
	print("DEEP cpu base process_ms=%.1f physics_ms=%.1f" % [base.x, base.y])
	var kinds := {}
	for n in root.find_children("*", "", true, false):
		if n == self:
			continue
		var key := ""
		if n.get_script() and (n.is_processing() or n.is_physics_processing()):
			key = (n.get_script() as Script).resource_path.get_file()
		elif n is CPUParticles3D or n is AnimationMixer or n is Skeleton3D or n is GPUParticles3D:
			key = n.get_class()
		if key != "":
			if not kinds.has(key):
				kinds[key] = []
			kinds[key].append(n)
	for key in kinds:
		var was := []
		for n in kinds[key]:
			was.append(n.process_mode if is_instance_valid(n) else 0)
			if is_instance_valid(n):
				n.process_mode = Node.PROCESS_MODE_DISABLED
		var ms := await _proc_ms()
		for i in kinds[key].size():
			var n = kinds[key][i]
			if is_instance_valid(n):
				n.process_mode = was[i]
		print("DEEP cpu %s x%d -> saves process_ms=%.1f physics_ms=%.1f" % [key, kinds[key].size(), base.x - ms.x, base.y - ms.y])


func _proc_ms() -> Vector2:
	for i in 3:
		await get_tree().process_frame
	var t := Vector2.ZERO
	var n := 30 if DisplayServer.get_name() == "headless" else 6
	for i in n:
		await get_tree().process_frame
		t += Vector2(Performance.get_monitor(Performance.TIME_PROCESS),
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0
	return t / n


func _sample(frames := 3) -> Array:
	for i in 3:
		await get_tree().process_frame
	var d := 0.0
	var p := 0.0
	for i in frames:
		await get_tree().process_frame
		d += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		p += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	return [roundi(d / frames), roundi(p / frames)]


## [meshes, triangles at full detail, shadow casters] under a node.
func _tris(root: Node) -> Array:
	var meshes := 0
	var tris := 0
	var casters := 0
	for n in root.find_children("*", "GeometryInstance3D", true, false) + [root]:
		var mesh: Mesh = null
		var count := 1
		if n is MeshInstance3D:
			mesh = (n as MeshInstance3D).mesh
		elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh:
			mesh = (n as MultiMeshInstance3D).multimesh.mesh
			count = (n as MultiMeshInstance3D).multimesh.instance_count
		if mesh == null:
			continue
		meshes += 1
		if (n as GeometryInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			casters += 1
		var t := 0
		if mesh is ArrayMesh:
			for i in mesh.get_surface_count():
				var il := (mesh as ArrayMesh).surface_get_array_index_len(i)
				t += (il if il > 0 else (mesh as ArrayMesh).surface_get_array_len(i)) / 3
		elif mesh is PrimitiveMesh:
			t += (mesh as PrimitiveMesh).get_mesh_arrays()[Mesh.ARRAY_INDEX].size() / 3
		tris += t * count
	return [meshes, tris, casters]


func _census(root: Node) -> String:
	var meshes := 0
	var casters := 0
	var multimesh := 0
	var mm_instances := 0
	var lamps := 0
	var shadow_lamps := 0
	var particles := 0
	var areas := 0
	var bodies := 0
	var processing := {}
	var nodes := 0
	var mats := {}
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		nodes += 1
		for c in nd.get_children():
			stack.append(c)
		if nd is MeshInstance3D:
			meshes += 1
			var gi := nd as GeometryInstance3D
			if gi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and gi.is_visible_in_tree():
				casters += 1
			var mi := nd as MeshInstance3D
			if mi.material_override:
				mats[mi.material_override.get_rid()] = true
			elif mi.mesh:
				for i in mi.mesh.get_surface_count():
					var m := mi.get_active_material(i)
					if m:
						mats[m.get_rid()] = true
		elif nd is MultiMeshInstance3D:
			multimesh += 1
			var mmi := nd as MultiMeshInstance3D
			if mmi.multimesh:
				mm_instances += mmi.multimesh.instance_count
		elif nd is Light3D and not nd is DirectionalLight3D:
			lamps += 1
			if (nd as Light3D).shadow_enabled and (nd as Light3D).is_visible_in_tree():
				shadow_lamps += 1
		elif nd is CPUParticles3D or nd is GPUParticles3D:
			particles += 1
		elif nd is Area3D:
			areas += 1
		elif nd is PhysicsBody3D:
			bodies += 1
		if nd.is_processing() or nd.is_physics_processing():
			var sc: Script = nd.get_script()
			var key: String = sc.resource_path.get_file() if sc else nd.get_class()
			processing[key] = int(processing.get(key, 0)) + 1
	var top := processing.keys()
	top.sort_custom(func(a, b): return processing[a] > processing[b])
	var tops := []
	for k in top.slice(0, 12):
		tops.append("%s:%d" % [k, processing[k]])
	return "CENSUS nodes=%d meshes=%d casters=%d multimesh=%d mm_inst=%d materials=%d lamps=%d shadow_lamps=%d particles=%d areas=%d bodies=%d\nPROCESSING %s" % [
		nodes, meshes, casters, multimesh, mm_instances, mats.size(), lamps, shadow_lamps,
		particles, areas, bodies, " ".join(tops)]
