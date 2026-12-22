extends RefCounted
## A small open fire (graphics swarm, 2026-12-22): a ring of broken, sooty stones, charred
## logs with glowing cracks on a bed of coals, a flame, sparks and a ground scorch.
## Looks only. Four draw calls plus the sparks. The caller adds its own lamp and smoke.
##   add_child(preload("res://scripts/art/campfire.gd").make(pos))

const FxTex := preload("res://scripts/art/fx_tex.gd")
const NOISE := "res://assets/fx/wear_noise.png"


static func make(at: Vector3, seed_ := 5) -> Node3D:
	var root := Node3D.new()
	root.name = "Campfire"
	root.position = at
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	_put(root, _stones(rng), _stone_mat())
	var ember := ShaderMaterial.new()
	ember.shader = preload("res://shaders/ember.gdshader")
	ember.set_shader_parameter("wood", load("res://assets/textures/trim/tr_driftwood.jpg"))
	ember.set_shader_parameter("wear_noise", load(NOISE))
	_put(root, _logs(rng), ember).position.y = 0.06   # sand is banked up a little inside the ring
	var burnt := Decal.new()   # blackened ground
	burnt.texture_albedo = load("res://assets/textures/decals/soot.png")
	burnt.size = Vector3(2.6, 0.6, 2.6)
	burnt.modulate = Color(0.10, 0.08, 0.07, 0.8)
	burnt.cull_mask = 1
	burnt.distance_fade_enabled = true
	burnt.distance_fade_begin = 35.0
	root.add_child(burnt)
	var fire := ShaderMaterial.new()
	fire.shader = preload("res://shaders/fire.gdshader")
	fire.set_shader_parameter("wear_noise", load(NOISE))
	var q := QuadMesh.new()
	q.size = Vector2(0.85, 0.95)
	q.center_offset = Vector3(0, 0.475, 0)
	var flame := _put(root, q, fire)
	flame.position.y = 0.13
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame.extra_cull_margin = 0.6
	_sparks(root)
	return root


static func _put(p: Node3D, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.layers = 2   # decals only draw on layer 1
	p.add_child(mi)
	return mi


static func _stone_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/textures/desert/rock.jpg")
	m.normal_enabled = true
	m.normal_texture = load("res://assets/textures/desert/rock_n.png")
	m.normal_scale = 1.2
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * 1.7
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.95
	return m


## Eleven stones of different sizes, chopped flat in a few places like broken rock,
## black with soot on the side that faces the fire.
static func _stones(rng: RandomNumberGenerator) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sph := SphereMesh.new()
	sph.radius = 1.0
	sph.height = 2.0
	sph.radial_segments = 14
	sph.rings = 8
	var arr := sph.get_mesh_arrays()
	var pts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var count := 11
	for i in count:
		var a := TAU * i / count + rng.randf_range(-0.12, 0.12)
		var size := Vector3(rng.randf_range(0.15, 0.24), rng.randf_range(0.11, 0.20), rng.randf_range(0.13, 0.19))
		var c := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.67, 0.76) + Vector3.UP * size.y * 0.55
		var turn := Basis.from_euler(Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3)))
		var chops := []
		for j in 9:
			chops.append([Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.4, 1), rng.randf_range(-1, 1)).normalized(), rng.randf_range(0.42, 0.74)])
		var tone := rng.randf_range(0.75, 1.1)
		var out := []
		var col := []
		for p in pts:
			var v := p
			for ch in chops:   # cut off whatever sticks out past each plane
				var over: float = v.dot(ch[0]) - ch[1]
				if over > 0.0:
					v -= ch[0] * over
			var w := c + turn * (v * size)
			out.append(w)
			var inward := clampf((0.74 - Vector2(w.x, w.z).length()) / 0.22, 0.0, 1.0)
			var g := tone * lerpf(1.0, 0.16, inward) * lerpf(0.6, 1.0, clampf(w.y / 0.12, 0.0, 1.0))
			col.append(Color(g * 0.95, g * 1.0, g * 1.05))
		for t in idx:
			st.set_color(col[t])
			st.set_smooth_group(i)
			st.add_vertex(out[t])
	st.index()
	st.generate_normals()
	return st.commit()


## Logs leaning together over a mound of coals. COLOR: r = heat, g = ash, a = shade.
static func _logs(rng: RandomNumberGenerator) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# coals
	var rings := [[0.0, 0.10, 1.0], [0.18, 0.095, 1.0], [0.34, 0.06, 0.9], [0.48, 0.025, 0.45], [0.60, 0.012, 0.15]]
	for r in rings.size() - 1:
		for s in 20:
			for q in [[0, 0], [0, 1], [1, 1], [0, 0], [1, 1], [1, 0]]:
				var ring: Array = rings[r + q[0]]
				var ang: float = TAU * ((s + q[1]) % 20) / 20.0
				var bump := 0.02 * sin(ang * 5.0 + ring[0] * 20.0) * float(ring[2])
				var p := Vector3(cos(ang) * ring[0], ring[1] + bump, sin(ang) * ring[0])
				st.set_normal(Vector3(cos(ang) * 0.2, 1, sin(ang) * 0.2).normalized())
				st.set_color(Color(ring[2], 1.0, 0.0, 1.0))
				st.set_uv(Vector2(p.x, p.z) * 1.4)
				st.add_vertex(p)
	var logs := 6
	for i in logs:
		var a := TAU * i / logs + rng.randf_range(-0.25, 0.25)
		var out := Vector3(cos(a), 0, sin(a))
		var foot := out * rng.randf_range(0.50, 0.60) + Vector3.UP * 0.05
		var tip := -out * rng.randf_range(0.02, 0.12) + Vector3.UP * rng.randf_range(0.22, 0.34)
		_log(st, foot, tip, rng.randf_range(0.045, 0.065), rng)
	return st.commit()


static func _log(st: SurfaceTool, a: Vector3, b: Vector3, r: float, rng: RandomNumberGenerator) -> void:
	var up := (b - a).normalized()
	var side := up.cross(Vector3.UP).normalized()
	var fwd := side.cross(up)
	var l := a.distance_to(b)
	var sides := 9
	var steps := 6
	var knob := []
	for s in sides:
		knob.append(rng.randf_range(0.82, 1.12))
	var bend := side * rng.randf_range(-0.03, 0.03)
	var seed_ := rng.randf() * 4.0
	var point := func(i: int, s: int) -> Array:
		var t := float(i) / steps
		var ang := TAU * s / sides
		var o := side * cos(ang) + fwd * sin(ang)
		var k: float = knob[s % sides] * r * lerpf(1.0, 0.72, t)
		return [a + up * l * t + bend * sin(t * PI) + o * k, o, t, Vector2(float(s) / sides * 0.4 + seed_, t * l)]
	for i in steps:
		for s in sides:
			for q in [[0, 0], [1, 1], [1, 0], [0, 0], [0, 1], [1, 1]]:
				var p: Array = point.call(i + q[0], s + q[1])
				st.set_normal(p[1])
				st.set_color(Color(smoothstep(0.12, 0.75, p[2]), smoothstep(0.3, 0.9, p[2]), 0.0, 1.0))
				st.set_uv(p[3])
				st.add_vertex(p[0])
	for s in sides:   # the sawn foot
		for q in [-1, s, s + 1]:
			var p: Array = point.call(0, maxi(q, 0))
			st.set_normal(-up)
			st.set_color(Color(0.0, 0.0, 0.0, 1.0))
			st.set_uv(p[3])
			st.add_vertex(a if q < 0 else p[0])


static func _sparks(root: Node3D) -> void:
	var ps := CPUParticles3D.new()
	ps.amount = 9
	ps.lifetime = 1.6
	ps.position.y = 0.3
	ps.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	ps.emission_sphere_radius = 0.2
	ps.direction = Vector3(0.15, 1, 0)
	ps.spread = 18.0
	ps.gravity = Vector3(0.15, 0.3, 0.05)
	ps.initial_velocity_min = 0.5
	ps.initial_velocity_max = 1.2
	ps.scale_amount_min = 0.5
	ps.scale_amount_max = 1.0
	ps.color_ramp = FxTex.ramp([[0.0, Color(1.0, 0.7, 0.3, 1.0)], [0.5, Color(1.0, 0.35, 0.08, 0.9)], [1.0, Color(0.6, 0.1, 0.02, 0.0)]])
	ps.mesh = FxTex.quad(0.03)
	ps.mesh.surface_set_material(0, FxTex.particle_mat(FxTex.puff(), false, true))
	ps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ps)
