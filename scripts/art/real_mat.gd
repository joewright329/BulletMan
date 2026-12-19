extends RefCounted
## Photographic surfaces for the map upgrade (2026-12-18): tiling textures made
## in Meshy (assets/textures/<set>/<name>.jpg + <name>_n.png), drawn with
## shaders/real_world.gdshader. Usage:
##   const RM := preload("res://scripts/art/real_mat.gd")
##   var wall := RM.surface("desert", "sandstone", 2.5, {"cover": 0.6})

const RealShader := preload("res://shaders/real_world.gdshader")
static var _tex := {}


static func tex(kit: String, name: String) -> Texture2D:
	var path := "res://assets/textures/%s/%s" % [kit, name]
	if not _tex.has(path):
		_tex[path] = load(path)
	return _tex[path]


## metres: how many metres one copy of the texture covers.
## opts: tint (Color), grime, macro, cover (0..1 sand on top faces),
## cover_set/cover_name (what settles), two_scale (0..1, big floors), bump, roughness,
## patch (second texture name blended in patches), patch_amount, patch_tile,
## under (texture name for downward faces, i.e. ceilings), under_tile.
static func surface(kit: String, name: String, metres := 2.0, opts := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = RealShader
	m.set_shader_parameter("albedo_tex", tex(kit, name + ".jpg"))
	m.set_shader_parameter("normal_tex", tex(kit, name + "_n.png"))
	var cover_set: String = opts.get("cover_set", kit)
	var cover_file: String = opts.get("cover_name", "sand") + ".jpg"
	if not ResourceLoader.exists("res://assets/textures/%s/%s" % [cover_set, cover_file]):
		cover_set = "desert"  # sets without their own sand (casino, office, market) borrow the desert's
	m.set_shader_parameter("cover_tex", tex(cover_set, cover_file))
	m.set_shader_parameter("metres_per_tile", metres)
	m.set_shader_parameter("tint", opts.get("tint", Color.WHITE))
	m.set_shader_parameter("grime", opts.get("grime", 0.6))
	m.set_shader_parameter("macro", opts.get("macro", 0.35))
	m.set_shader_parameter("cover", opts.get("cover", 0.0))
	m.set_shader_parameter("two_scale", opts.get("two_scale", 0.0))
	m.set_shader_parameter("bump", opts.get("bump", 1.0))
	m.set_shader_parameter("roughness_value", opts.get("roughness", 0.9))
	if opts.has("under"):   # texture for downward faces (ceilings)
		m.set_shader_parameter("has_under", true)
		m.set_shader_parameter("under_tex", tex(kit, opts.under + ".jpg"))
		m.set_shader_parameter("under_normal", tex(kit, opts.under + "_n.png"))
		m.set_shader_parameter("under_tile", opts.get("under_tile", 2.4))
	if opts.has("patch"):
		m.set_shader_parameter("patch_tex", tex(kit, opts.patch + ".jpg"))
		m.set_shader_parameter("patch_normal", tex(kit, opts.patch + "_n.png"))
		m.set_shader_parameter("patch_amount", opts.get("patch_amount", 0.5))
		m.set_shader_parameter("patch_tile", opts.get("patch_tile", 4.0))
	return m
