extends RefCounted
## Water material (next round, 2026-12-19): shaders/water.gdshader with ripple and foam
## noise made in code. Usage: node.material_override = Water.material("lagoon")

const Shader_ := preload("res://shaders/water.gdshader")

const LOOKS := {
	"lagoon": {"shallow": Color(0.3, 0.72, 0.66), "deep": Color(0.02, 0.2, 0.28), "depth_scale": 3.0, "clarity": 1.6},
	"pit": {"shallow": Color(0.16, 0.42, 0.42), "deep": Color(0.01, 0.08, 0.1), "depth_scale": 2.0, "clarity": 0.7, "foam_width": 0.3},
	# flat sheets a few centimetres over the ground (see dress_flat): depth is made up from the banks
	"river": {"sheet": true, "shallow": Color(0.2, 0.3, 0.17), "deep": Color(0.03, 0.075, 0.055), "depth_scale": 0.9, "clarity": 0.45,
		"bank_slope": 0.4, "ripple_speed": 0.045, "flow": Vector2(0.0, 0.12), "foam_col": Color(0.5, 0.54, 0.44)},
	"sump": {"sheet": true, "shallow": Color(0.16, 0.2, 0.13), "deep": Color(0.02, 0.04, 0.035), "depth_scale": 0.8, "clarity": 0.5,
		"bank_slope": 0.45, "ripple_speed": 0.012, "ripple_strength": 0.35, "foam_col": Color(0.4, 0.42, 0.36)},
}
# map: water kind, and which of its sides are banks (the others run into walls)
const FLAT := {"rainforest": ["river", true, false], "mine": ["sump", true, true]}
static var _cache := {}


static func _noise_tex(seed_: int, freq: float, normal: bool) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.seed = seed_
	n.frequency = freq
	n.fractal_octaves = 4
	var t := NoiseTexture2D.new()
	t.width = 512
	t.height = 512
	t.seamless = true
	t.noise = n
	t.as_normal_map = normal
	t.bump_strength = 6.0
	t.generate_mipmaps = true
	return t


static func material(kind: String) -> ShaderMaterial:
	if _cache.has(kind):
		return _cache[kind]
	var m := ShaderMaterial.new()
	m.shader = Shader_
	m.set_shader_parameter("ripple_a", _noise_tex(11, 0.012, true))
	m.set_shader_parameter("ripple_b", _noise_tex(23, 0.02, true))
	m.set_shader_parameter("foam_noise", _noise_tex(5, 0.03, false))
	for k in LOOKS.get(kind, {}):
		m.set_shader_parameter(k, LOOKS[kind][k])
	_cache[kind] = m
	return m


## Turns a map's flat see-through sheet (jungle river, mine sump) into real water: irregular
## wet banks, a bed that drops away, foam round stones and logs. Looks only.
static func dress_flat(map: Node, id: String) -> void:
	if not FLAT.has(id):
		return
	var f: Array = FLAT[id]
	for n in map.find_children("*", "CSGBox3D", true, false):
		var b := n as CSGBox3D
		var sm := b.material as StandardMaterial3D
		if sm == null or b.use_collision or b.size.y > 0.1 or b.size.x * b.size.z < 20.0 or not b.is_visible_in_tree():
			continue
		if sm.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA or sm.roughness > 0.15 or sm.emission_enabled:
			continue
		var box := b.global_transform * AABB(-b.size * 0.5, b.size)
		var c := box.get_center()
		var m: ShaderMaterial = material(f[0]).duplicate()
		m.set_shader_parameter("sheet_rect", Vector4(c.x, c.z, box.size.x * 0.5 if f[1] else 1000.0, box.size.z * 0.5 if f[2] else 1000.0))
		b.material = m
