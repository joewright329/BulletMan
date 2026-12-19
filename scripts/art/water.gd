extends RefCounted
## Water material (next round, 2026-12-19): shaders/water.gdshader with ripple and foam
## noise made in code. Usage: node.material_override = Water.material("lagoon")

const Shader_ := preload("res://shaders/water.gdshader")

const LOOKS := {
	"lagoon": {"shallow": Color(0.3, 0.72, 0.66), "deep": Color(0.02, 0.2, 0.28), "depth_scale": 3.0, "clarity": 1.6},
	"pit": {"shallow": Color(0.16, 0.42, 0.42), "deep": Color(0.01, 0.08, 0.1), "depth_scale": 2.0, "clarity": 0.7, "foam_width": 0.3},
}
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
