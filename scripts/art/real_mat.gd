extends RefCounted
## Photographic surfaces for the map upgrade (2026-12-18): tiling textures made
## in Meshy (assets/textures/<set>/<name>.jpg + <name>_n.png), drawn with
## shaders/real_world.gdshader. Usage:
##   const RM := preload("res://scripts/art/real_mat.gd")
##   var wall := RM.surface("desert", "sandstone", 2.5, {"cover": 0.6})

const RealShader := preload("res://shaders/real_world.gdshader")
static var _tex := {}

## How each texture answers light (graphics swarm, 2026-12-22):
## [roughness, metal, how much gloss follows the texture (+ bright parts shine, - dark wet
## parts shine), the texture's average brightness]. opts.roughness still wins.
const GLOSS := {
	"antarctica/floor": [0.50, 0.00, 0.20, 0.171],
	"antarctica/hut": [0.55, 0.10, 0.30, 0.106],
	"antarctica/deck": [0.50, 0.30, 0.30, 0.171],
	"antarctica/liner": [0.60, 0.00, 0.20, 0.377],
	"antarctica/hutdark": [0.52, 0.12, 0.30, 0.207],
	"antarctica/ice": [0.34, 0.00, -0.05, 0.133],
	"antarctica/snow": [0.75, 0.00, 0.20, 0.838],
	"beach/grass": [0.90, 0.00, 0.00, 0.261],
	"beach/rock": [0.75, 0.00, -0.30, 0.252],
	"beach/sand": [0.85, 0.00, 0.20, 0.584],
	"beach/thatch": [0.90, 0.00, 0.00, 0.550],
	"beach/wetsand": [0.42, 0.00, -0.30, 0.110],
	"beach/wood": [0.80, 0.00, 0.20, 0.334],
	"beach/boulder": [0.85, 0.00, 0.10, 0.237],
	"beach/slabs": [0.82, 0.00, 0.20, 0.220],
	"beach/deck": [0.80, 0.00, 0.20, 0.249],
	"beach/paintboard": [0.62, 0.00, 0.20, 0.635],
	"casino/brass": [0.38, 0.30, 0.15, 0.270],
	"casino/carpet": [0.95, 0.00, 0.00, 0.054],
	"casino/dark": [0.38, 0.00, 0.30, 0.030],
	"casino/felt": [0.95, 0.00, 0.00, 0.143],
	"casino/gold": [0.42, 0.50, 0.50, 0.321],
	"casino/wall": [0.70, 0.00, 0.30, 0.045],
	"data_centre/dark": [0.48, 0.20, 0.40, 0.032],
	"data_centre/pipe": [0.45, 0.20, 0.50, 0.227],
	"data_centre/rack": [0.45, 0.40, 0.40, 0.019],
	"data_centre/tile": [0.34, 0.00, 0.40, 0.491],
	"data_centre/dc_floor": [0.36, 0.00, 0.45, 0.217],
	"data_centre/dc_wall": [0.50, 0.10, 0.30, 0.211],
	"data_centre/dc_deck": [0.46, 0.35, 0.45, 0.088],
	"data_centre/dc_steel": [0.48, 0.15, 0.40, 0.087],
	"data_centre/dc_plate": [0.48, 0.15, 0.40, 0.090],
	"data_centre/dc_ceil": [0.75, 0.00, 0.20, 0.040],
	"data_centre/dc_yard": [0.55, 0.00, -0.45, 0.100],
	"data_centre/dc_hazard": [0.62, 0.00, 0.20, 0.146],
	"data_centre/wall": [0.60, 0.00, 0.30, 0.454],
	"desert/adobe": [0.90, 0.00, 0.15, 0.305],
	"desert/canvas": [0.90, 0.00, 0.00, 0.267],
	"desert/gravel": [0.92, 0.00, 0.00, 0.224],
	"desert/planks": [0.80, 0.00, 0.20, 0.265],
	"desert/rock": [0.85, 0.00, 0.20, 0.204],
	"desert/sand": [0.88, 0.00, 0.20, 0.339],
	"desert/sandstone": [0.85, 0.00, 0.20, 0.282],
	"desert/slabs": [0.75, 0.00, 0.30, 0.333],
	"haunted_house/darkwood": [0.52, 0.00, 0.20, 0.024],
	"haunted_house/moulding": [0.42, 0.00, 0.20, 0.042],
	"haunted_house/paint": [0.62, 0.00, 0.20, 0.300],
	"haunted_house/dirt": [0.85, 0.00, -0.30, 0.110],
	"haunted_house/floor": [0.46, 0.00, 0.30, 0.052],
	"haunted_house/roof": [0.60, 0.00, 0.20, 0.105],
	"haunted_house/siding": [0.72, 0.00, 0.15, 0.086],
	"haunted_house/stone": [0.75, 0.00, 0.20, 0.133],
	"haunted_house/trim": [0.65, 0.00, 0.30, 0.536],
	"haunted_house/wallpaper": [0.66, 0.00, 0.25, 0.053],
	"haunted_house/wallpaper2": [0.66, 0.00, 0.25, 0.045],
	"mine/iron": [0.60, 0.20, -0.30, 0.104],
	"mine/plank": [0.80, 0.00, 0.20, 0.215],
	"mine/rock": [0.85, 0.00, -0.20, 0.108],
	"mine/rockdark": [0.72, 0.00, -0.35, 0.040],
	"mine/timber": [0.75, 0.00, 0.20, 0.030],
	"office/asphalt": [0.80, 0.00, 0.20, 0.110],
	"office/brick": [0.85, 0.00, 0.20, 0.202],
	"office/carpet": [0.95, 0.00, 0.00, 0.116],
	"office/carpet2": [0.95, 0.00, 0.00, 0.147],
	"office/ceiling": [0.85, 0.00, 0.10, 0.640],
	"office/concrete": [0.75, 0.00, 0.30, 0.284],
	"office/container": [0.62, 0.15, 0.20, 0.309],
	"office/desk": [0.45, 0.00, 0.30, 0.437],
	"office/frame": [0.42, 0.40, 0.40, 0.234],
	"office/paintsteel": [0.55, 0.15, 0.20, 0.267],
	"office/partition": [0.90, 0.00, 0.00, 0.185],
	"office/tower": [0.35, 0.10, -0.30, 0.212],
	"office/veneer": [0.45, 0.00, 0.20, 0.440],
	"office/wall": [0.65, 0.00, 0.00, 0.740],
	"rainforest/bark": [0.85, 0.00, 0.20, 0.044],
	"rainforest/leaf": [0.60, 0.00, 0.20, 0.046],
	"rainforest/moss": [0.85, 0.00, 0.20, 0.055],
	"rainforest/mud": [0.55, 0.00, -0.40, 0.098],
	"rainforest/plank": [0.70, 0.00, 0.20, 0.062],
	"rainforest/stone": [0.68, 0.00, -0.20, 0.171],
	"space/ceil": [0.70, 0.00, 0.30, 0.115],
	"space/dark": [0.45, 0.30, 0.40, 0.060],
	"space/floor": [0.42, 0.25, 0.40, 0.100],
	"space/hull": [0.55, 0.10, 0.30, 0.240],
	"space/moon": [0.95, 0.00, 0.00, 0.261],
	"space/panel": [0.50, 0.15, 0.30, 0.180],
	"steel_mill/brick": [0.80, 0.00, 0.30, 0.135],
	"steel_mill/concrete": [0.50, 0.00, -0.20, 0.208],
	"steel_mill/dark": [0.50, 0.40, 0.40, 0.024],
	"steel_mill/floor": [0.42, 0.50, 0.40, 0.077],
	"steel_mill/rust": [0.70, 0.20, -0.40, 0.184],
	"underwater/bulkhead": [0.52, 0.00, 0.30, 0.350],
	"underwater/deck": [0.50, 0.12, 0.30, 0.181],
	"steel_mill/mill_floor": [0.46, 0.00, -0.35, 0.181],
	"steel_mill/deck": [0.50, 0.35, 0.40, 0.089],
	"steel_mill/plate": [0.50, 0.25, 0.35, 0.125],
	"steel_mill/corrug": [0.58, 0.20, 0.30, 0.152],
	"steel_mill/hazard": [0.60, 0.00, 0.10, 0.159],
	"steel_mill/yard": [0.72, 0.00, -0.35, 0.102],
	"steel_mill/brick_soot": [0.80, 0.00, 0.30, 0.119],
	"steel_mill/rust_dull": [0.75, 0.10, -0.30, 0.112],
	"underwater/floor": [0.36, 0.30, 0.40, 0.129],
	"underwater/grate": [0.52, 0.20, 0.40, 0.089],
	"underwater/hull": [0.50, 0.12, 0.50, 0.131],
	"underwater/rock": [0.70, 0.00, -0.30, 0.073],
	"underwater/sand": [0.80, 0.00, -0.20, 0.119],
	"underwater/trim": [0.45, 0.25, 0.50, 0.115],
	"wet_market/plaster": [0.70, 0.00, 0.30, 0.632],
	"wet_market/plaster2": [0.60, 0.00, 0.30, 0.246],
	"wet_market/shutter": [0.62, 0.25, 0.40, 0.120],
	"wet_market/steel": [0.52, 0.40, 0.50, 0.264],
	"wet_market/tarp_b": [0.75, 0.00, 0.30, 0.251],
	"wet_market/tarp_r": [0.80, 0.00, 0.30, 0.213],
	"wet_market/tiles": [0.35, 0.00, 0.30, 0.282],
	"wet_market/wood": [0.60, 0.00, 0.30, 0.067],
	"trim/tr_alu": [0.36, 0.55, 0.40, 0.471],
	"trim/tr_brass": [0.36, 0.60, 0.40, 0.181],
	"trim/tr_darkwood": [0.50, 0.00, 0.30, 0.052],
	"trim/tr_driftwood": [0.85, 0.00, 0.20, 0.437],
	"trim/tr_galv": [0.42, 0.55, 0.40, 0.451],
	"trim/tr_lacquer": [0.35, 0.00, 0.30, 0.154],
	"trim/tr_paintwood": [0.60, 0.00, 0.30, 0.615],
	"trim/tr_ruststeel": [0.60, 0.35, -0.30, 0.078],
	"trim/tr_sandstone": [0.88, 0.00, 0.20, 0.542],
	"trim/tr_temple": [0.75, 0.00, 0.20, 0.139],
}
## Textures that jump by this much (in tiles) in patches so long walls don't repeat: chosen
## so brick courses still line up. Panels and planks with set joints are left out.
const SHIFT := {
	"steel_mill/brick_soot": Vector2(0.328, 0.938), "steel_mill/brick": Vector2(0.328, 0.938), "steel_mill/concrete": Vector2(0.31, 0.23), "steel_mill/rust": Vector2(0.3, 0.6),
	"desert/adobe": Vector2(0.184, 0.266), "desert/sandstone": Vector2(0.234, 0.766), "desert/rock": Vector2(0.27, 0.0),
	"haunted_house/stone": Vector2(0.264, 0.828), "rainforest/stone": Vector2(0.24, 0.24), "rainforest/moss": Vector2(0.234, 0.129),
	"underwater/hull": Vector2(0.268, 0.803), "mine/rock": Vector2(0.375, 0.156), "mine/iron": Vector2(0.152, 0.23),
	"beach/rock": Vector2(0.23, 0.31), "wet_market/plaster": Vector2(0.23, 0.31), "wet_market/plaster2": Vector2(0.27, 0.16),
	"office/wall": Vector2(0.217, 0.373), "office/asphalt": Vector2(0.31, 0.23),
}


static func tex(kit: String, name: String) -> Texture2D:
	var path := "res://assets/textures/%s/%s" % [kit, name]
	if not _tex.has(path):
		_tex[path] = load(path)
	return _tex[path]


## metres: how many metres one copy of the texture covers.
## opts: tint (Color), grime, macro, cover (0..1 sand on top faces),
## cover_set/cover_name (what settles), two_scale (0..1, big floors), bump, roughness, metal,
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
	var g: Array = GLOSS.get(kit + "/" + name, [0.9, 0.0, 0.2, 0.2])
	m.set_shader_parameter("roughness_value", opts.get("roughness", g[0]))
	m.set_shader_parameter("metal", opts.get("metal", g[1]))
	m.set_shader_parameter("rough_var", opts.get("rough_var", g[2]))
	m.set_shader_parameter("tex_mean", g[3])
	m.set_shader_parameter("tile_shift", SHIFT.get(kit + "/" + name, Vector2.ZERO))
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
