extends RefCounted
## Graphics settings: Low, Medium and High, plus render resolution and the frame counter.
## Saved on this computer in user://graphics.cfg, so each player picks what their own
## computer can run. Changes apply straight away, mid-match too.
##
##   Low     no reflections, bounce light, contact shadows, volumetric fog or bloom; only
##           the sun throws shadows; no MSAA; renders at 60% and upscales; half the effects
##   Medium  contact shadows (cheap), volumetric fog (coarser), reflection probe, bloom,
##           up to 4 shadow lamps; MSAA 2x; renders at 80% (60% on Retina screens, see
##           default_scale); three quarters of the effects
##   High    everything: screen-space reflections, bounce light, all shadow lamps,
##           temporal AA + MSAA 2x, full resolution, all effects (the look the maps were made for)
## Medium and High add a film-style finish (sharpening, grain, vignette; motion blur if picked).
##
## First run: Medium on Apple Silicon Macs and on PCs, Low on Intel Macs.
## Command line: --gfx=low|medium|high for one run; --low-light (older flag) = Low;
## --fps (counter on), --motion-blur.
##
## Maps: LightPass (scripts/art/light_pass.gd) builds the High version of each map's
## lighting, then calls apply_map(). The High values are remembered on the map's nodes
## (meta "gfx_full"), so switching back up mid-match restores them.

const FILE := "user://graphics.cfg"
const LEVELS := ["low", "medium", "high"]
const NAMES := {"low": "LOW", "medium": "MEDIUM", "high": "HIGH"}
## Film-style finish (scripts/art/film_fx.gd): sharpening, grain, vignette, motion blur.
## Low has none. Grain and motion blur can be switched off / on on the Graphics screen.
const FILM := {
	"low": {},
	"medium": {"sharpen": 0.15, "grain": 0.02, "vignette": 0.15, "blur": 0.5, "samples": 6},
	"high": {"sharpen": 0.3, "grain": 0.02, "vignette": 0.15, "blur": 0.5, "samples": 10},
}
const FilmFx := preload("res://scripts/art/film_fx.gd")

## Per level: render scale, MSAA, temporal AA (High; FSR 2 when below full resolution), screen-space AA, effects amount, lamp shadows (-1 = all),
## soft shadow quality, shadow atlas sizes.
const PRESETS := {
	"low": {"scale": 0.6, "msaa": Viewport.MSAA_DISABLED, "ssaa": Viewport.SCREEN_SPACE_AA_FXAA,
		"fx": 0.5, "lamps": 0, "soft": RenderingServer.SHADOW_QUALITY_HARD,
		"sun_atlas": 2048, "lamp_atlas": 1024},
	"medium": {"scale": 0.8, "msaa": Viewport.MSAA_2X, "ssaa": Viewport.SCREEN_SPACE_AA_FXAA,
		"fx": 0.75, "lamps": 4, "soft": RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		"sun_atlas": 4096, "lamp_atlas": 2048},
	"high": {"scale": 1.0, "msaa": Viewport.MSAA_2X, "ssaa": Viewport.SCREEN_SPACE_AA_DISABLED, "taa": true,
		"fx": 1.0, "lamps": -1, "soft": RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM,
		"sun_atlas": 4096, "lamp_atlas": 4096},
}

static var level := "medium"
static var render_scale := 0.8     # 0.5 to 1.0, set by the level, can be fine-tuned
static var show_fps := false
static var film_grain := true      # film finish: grain on Medium and High
static var motion_blur := false    # film finish: camera motion blur, off unless picked
static var _loaded := false
static var _map_ref: WeakRef = null   # the map on screen now, for live changes
static var _counter: CanvasLayer = null


## At start-up: read this computer's choice (or pick one for it) and apply it.
static func load_and_apply(tree: SceneTree) -> void:
	_load()
	apply_viewport(tree.root)
	_ensure_counter(tree)
	if not tree.node_added.is_connected(_on_node_added):
		tree.node_added.connect(_on_node_added)


# --- speed: casters that can't cast ----------------------------------------------

## Particles (dust, smoke, sparks, blood, steam) are see-through or glow, so they never
## draw into a shadow; but while they count as shadow casters, every frame they move
## makes each shadow lamp near them draw all of its shadows again. Switching casting
## off on them changes nothing on screen and stops those redraws.
static func _on_node_added(n: Node) -> void:
	if n is CPUParticles3D or n is GPUParticles3D:
		_drop_shadow_if_see_through.call_deferred(n)   # once its material is set up


static func _drop_shadow_if_see_through(g: GeometryInstance3D) -> void:
	if is_instance_valid(g) and g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF \
			and g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and not casts_shadow(g):
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Whether anything of this would show up in a shadow map. Blended (see-through or
## glowing add) materials only draw in the see-through pass, never into shadows.
static func casts_shadow(g: GeometryInstance3D) -> bool:
	var mats: Array = []
	if g.material_override:
		mats.append(g.material_override)
	else:
		var mesh: Mesh = null
		if g is MeshInstance3D:
			mesh = (g as MeshInstance3D).mesh
		elif g is CPUParticles3D:
			mesh = (g as CPUParticles3D).mesh
		elif g is GPUParticles3D and (g as GPUParticles3D).draw_passes > 0:
			for i in (g as GPUParticles3D).draw_passes:
				var dp: Mesh = (g as GPUParticles3D).get_draw_pass_mesh(i)
				if dp:
					for j in dp.get_surface_count():
						mats.append(dp.surface_get_material(j))
		if mesh:
			for i in mesh.get_surface_count():
				var m: Material = (g as MeshInstance3D).get_active_material(i) if g is MeshInstance3D else mesh.surface_get_material(i)
				mats.append(m)
	if mats.is_empty():
		return true
	for m in mats:
		if not _blended(m):
			return true
	return false


static func _blended(m: Material) -> bool:
	if not m is BaseMaterial3D:
		return false   # default material or a shader: assume it casts
	var b := m as BaseMaterial3D
	return b.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA or b.blend_mode != BaseMaterial3D.BLEND_MODE_MIX \
		or b.no_depth_test or b.depth_draw_mode == BaseMaterial3D.DEPTH_DRAW_DISABLED


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	level = default_level()
	render_scale = default_scale(level)
	var cfg := ConfigFile.new()
	if cfg.load(FILE) == OK:
		var l := str(cfg.get_value("graphics", "level", level))
		if l in LEVELS:
			level = l
		render_scale = clampf(float(cfg.get_value("graphics", "render_scale", default_scale(level))), 0.5, 1.0)
		show_fps = bool(cfg.get_value("graphics", "show_fps", false))
		film_grain = bool(cfg.get_value("graphics", "film_grain", true))
		motion_blur = bool(cfg.get_value("graphics", "motion_blur", false))
	var args := OS.get_cmdline_user_args()
	if "--low-light" in args:
		level = "low"
		render_scale = default_scale(level)
	for a in args:
		if a.begins_with("--gfx=") and a.substr(6) in LEVELS:
			level = a.substr(6)
			render_scale = default_scale(level)
		elif a == "--fps":
			show_fps = true
		elif a == "--motion-blur":
			motion_blur = true


## A sensible first pick for this computer.
static func default_level() -> String:
	if OS.get_name() == "macOS" and not Engine.get_architecture_name().begins_with("arm"):
		return "low"   # Intel Macs: built-in graphics
	return "medium"


## A level's starting render resolution for this screen. Retina screens (Macs) have
## twice the pixels each way, so the same share of them is four times the work for every
## screen effect: on Low and Medium they start lower, which still leaves more 3D pixels
## per inch than those levels give on an ordinary screen. High stays at full resolution.
## The slider can still go to 100%.
static func default_scale(l: String) -> float:
	var s: float = PRESETS[l]["scale"]
	if l == "high" or DisplayServer.get_name() == "headless":
		return s
	var dpi_scale := DisplayServer.screen_get_scale()
	if dpi_scale >= 1.5:
		s = maxf(0.5, snappedf(s * 1.5 / dpi_scale, 0.05))   # Retina 2x: Medium 80% -> 60%, Low 60% -> 50%
	return s


## The 3D picture's size in pixels now (render resolution applied).
static func render_size() -> Vector2i:
	return Vector2i(Vector2(DisplayServer.window_get_size()) * render_scale)


static func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("graphics", "level", level)
	cfg.set_value("graphics", "render_scale", render_scale)
	cfg.set_value("graphics", "show_fps", show_fps)
	cfg.set_value("graphics", "film_grain", film_grain)
	cfg.set_value("graphics", "motion_blur", motion_blur)
	cfg.save(FILE)


## Pick a level (resets render resolution to that level's) and apply it everywhere.
static func set_level(tree: SceneTree, l: String) -> void:
	if not l in LEVELS:
		return
	level = l
	render_scale = default_scale(l)
	save()
	refresh(tree)


static func set_render_scale(tree: SceneTree, s: float) -> void:
	render_scale = clampf(s, 0.5, 1.0)
	save()
	apply_viewport(tree.root)


static func set_film(tree: SceneTree, grain_on: bool, blur_on: bool) -> void:
	film_grain = grain_on
	motion_blur = blur_on
	save()
	refresh(tree)


## The film finish's shader settings for the current level and choices ({} = off).
static func film_params() -> Dictionary:
	_load()
	var f: Dictionary = FILM[level].duplicate()
	if f.is_empty():
		return f
	if not film_grain:
		f["grain"] = 0.0
	if not motion_blur:
		f["blur"] = 0.0
	return f


static func set_show_fps(tree: SceneTree, on: bool) -> void:
	show_fps = on
	save()
	_ensure_counter(tree)


static func refresh(tree: SceneTree) -> void:
	apply_viewport(tree.root)
	var m = _map_ref.get_ref() if _map_ref else null
	if m and (m as Node).is_inside_tree():
		apply_map(m)


## How many particles or bits to make, out of the High count n.
static func count(n: int) -> int:
	_load()
	return maxi(1, roundi(n * float(PRESETS[level]["fx"])))


static func fx_scale() -> float:
	_load()
	return float(PRESETS[level]["fx"])


# --- the screen ------------------------------------------------------------------

static func apply_viewport(vp: Viewport) -> void:
	_load()
	var p: Dictionary = PRESETS[level]
	vp.msaa_3d = p["msaa"]
	vp.screen_space_aa = p["ssaa"]
	vp.scaling_3d_scale = render_scale
	# FSR 1 upscales with sharpening; plain bilinear at full size costs nothing.
	var taa: bool = p.get("taa", false)
	if render_scale >= 0.99:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.use_taa = taa
	elif taa:   # FSR 2 upscales and does its own temporal smoothing
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
		vp.use_taa = false
	else:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
		vp.use_taa = false
	# Below full size Godot sharpens textures by log2(scale) mip levels (-0.3 at 80%, -0.7 at
	# 60%). That only pays off with a temporal upscaler that averages frames; without one
	# (Low, Medium) detailed walls and floors shimmer and crawl as you move (Joe on Medium:
	# Foundry, Deep Shaft, Lantern Market, 2026-12-21). Cancelling it: 15% less flicker on
	# Foundry (tools/move_check.gd, MOVE_SHIMMER). FSR 1's own sharpening pass also makes the
	# crawl worse: 0.8 instead of Godot's 0.2 (0 = sharpest) takes it to 35% less in all.
	# FSR 2 on Medium measured no better than this and costs more, so Medium stays on FSR 1.
	var temporal := vp.use_taa or vp.scaling_3d_mode == Viewport.SCALING_3D_MODE_FSR2
	vp.texture_mipmap_bias = 0.0 if temporal else -log(minf(render_scale, 1.0)) / log(2.0)
	vp.fsr_sharpness = 0.2 if temporal else 0.8
	vp.positional_shadow_atlas_size = p["lamp_atlas"]
	RenderingServer.directional_shadow_atlas_set_size(p["sun_atlas"], true)
	RenderingServer.directional_soft_shadow_filter_set_quality(p["soft"])
	RenderingServer.positional_soft_shadow_filter_set_quality(p["soft"])
	if level == "high":
		RenderingServer.environment_set_volumetric_fog_volume_size(64, 64)
		RenderingServer.environment_set_volumetric_fog_filter_active(true)
	else:
		RenderingServer.environment_set_volumetric_fog_volume_size(48, 32)
		RenderingServer.environment_set_volumetric_fog_filter_active(false)
	var low_ao := level != "high"
	RenderingServer.environment_set_ssao_quality(
		RenderingServer.ENV_SSAO_QUALITY_LOW if low_ao else RenderingServer.ENV_SSAO_QUALITY_MEDIUM,
		true, 0.5, 1 if low_ao else 2, 50.0, 300.0)


# --- the map -------------------------------------------------------------------

## Scale a map's lighting to the chosen level. Safe to call again (live changes).
static func apply_map(map: Node) -> void:
	_load()
	_map_ref = weakref(map)
	if map.is_inside_tree():
		apply_viewport(map.get_tree().root)   # maps set shadow filtering as they build
	var env: Environment = null
	for we in map.find_children("*", "WorldEnvironment", true, false):
		env = (we as WorldEnvironment).environment
		break
	if env:
		_apply_env(env)
	_apply_lights(map)
	_apply_particles(map)
	for probe in map.find_children("*", "ReflectionProbe", true, false):
		(probe as ReflectionProbe).visible = level != "low"
	var film: Node = map.get_node_or_null("FilmFx")
	if film == null:
		film = FilmFx.new()
		film.name = "FilmFx"
		map.add_child(film)
	film.configure(film_params())


static func _apply_env(env: Environment) -> void:
	if not env.has_meta("gfx_full"):
		env.set_meta("gfx_full", {
			"ssr": env.ssr_enabled, "ssil": env.ssil_enabled, "ssao": env.ssao_enabled,
			"vfog": env.volumetric_fog_enabled, "glow": env.glow_enabled,
			"fog": env.fog_enabled, "fog_density": env.fog_density, "fog_color": env.fog_light_color,
			"sdfgi": env.sdfgi_enabled,
		})
	var f: Dictionary = env.get_meta("gfx_full")
	var hi := level == "high"
	var lo := level == "low"
	env.ssr_enabled = f["ssr"] and hi
	env.ssil_enabled = f["ssil"] and hi
	env.sdfgi_enabled = f["sdfgi"] and hi
	env.ssao_enabled = f["ssao"] and not lo
	env.glow_enabled = f["glow"] and not lo
	env.volumetric_fog_enabled = f["vfog"] and not lo
	# Low keeps the map's haze with plain distance fog, which costs next to nothing.
	if lo and f["vfog"] and not f["fog"]:
		env.fog_enabled = true
		env.fog_light_color = env.volumetric_fog_albedo
		env.fog_density = clampf(env.volumetric_fog_density * 0.6, 0.002, 0.03)
	else:
		env.fog_enabled = f["fog"]
		env.fog_density = f["fog_density"]
		env.fog_light_color = f["fog_color"]


## Shadow lamps: all on High, the first few on Medium, none on Low (the sun keeps its
## shadows on every level).
static func _apply_lights(map: Node) -> void:
	var limit: int = PRESETS[level]["lamps"]
	var lamps: Array = []
	for n in map.find_children("*", "Light3D", true, false):
		var l := n as Light3D
		if l is DirectionalLight3D:
			continue
		if not l.has_meta("gfx_full"):
			l.set_meta("gfx_full", l.shadow_enabled)
		if bool(l.get_meta("gfx_full")):
			lamps.append(l)
	# the map's own shadow lamps first, then the ones Atmos.soften spread out, in its order
	lamps.sort_custom(func(a: Light3D, b: Light3D) -> bool:
		return int(a.get_meta("gfx_rank", 0)) < int(b.get_meta("gfx_rank", 0)))
	for i in lamps.size():
		(lamps[i] as Light3D).shadow_enabled = limit < 0 or i < limit


## Ambient particles a map runs all match (snow, steam, confetti, dust).
static func _apply_particles(map: Node) -> void:
	for n in map.find_children("*", "CPUParticles3D", true, false):
		var p := n as CPUParticles3D
		if p.one_shot:
			continue
		if not p.has_meta("gfx_full"):
			p.set_meta("gfx_full", p.amount)
		var want := count(int(p.get_meta("gfx_full")))
		if p.amount != want:
			p.amount = want
	for n in map.find_children("*", "GPUParticles3D", true, false):
		var g := n as GPUParticles3D
		if g.one_shot:
			continue
		if not g.has_meta("gfx_full"):
			g.set_meta("gfx_full", g.amount_ratio)
		g.amount_ratio = float(g.get_meta("gfx_full")) * fx_scale()


# --- frame counter ---------------------------------------------------------------

static func _ensure_counter(tree: SceneTree) -> void:
	if _counter == null or not is_instance_valid(_counter):
		_counter = FrameCounter.new()
		_counter.name = "FrameCounter"
		tree.root.add_child.call_deferred(_counter)
	_counter.visible = show_fps


## F3 turns the frame counter on and off anywhere in the game.
static func toggle_fps(tree: SceneTree) -> void:
	set_show_fps(tree, not show_fps)


## Top-left: frames per second (average over half a second), the slowest frame in the
## last two seconds, and the graphics level.
class FrameCounter extends CanvasLayer:
	var _gfx: GDScript   # this file, for the settings (static vars)
	var _label: Label
	var _acc := 0.0
	var _frames := 0
	var _fps := 0.0
	var _worst := 0.0
	var _worst_window: Array = []   # [time, ms]

	func _ready() -> void:
		_gfx = load("res://scripts/gfx.gd")
		layer = 120
		process_mode = Node.PROCESS_MODE_ALWAYS
		_label = Label.new()
		_label.position = Vector2(8, 4)
		_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_label.add_theme_font_size_override("font_size", 15)
		_label.add_theme_color_override("font_outline_color", Color.BLACK)
		_label.add_theme_constant_override("outline_size", 5)
		add_child(_label)

	var _last_us := 0

	# Real clock time: the engine's frame delta is capped on very slow frames, so it
	# would hide the worst stutters.
	func _process(_delta: float) -> void:
		var us := Time.get_ticks_usec()
		var dt := (us - _last_us) / 1e6 if _last_us > 0 else 0.016
		_last_us = us
		var now := us / 1e6
		_acc += dt
		_frames += 1
		_worst_window.append([now, dt * 1000.0])
		while not _worst_window.is_empty() and now - float(_worst_window[0][0]) > 2.0:
			_worst_window.pop_front()
		if _acc >= 0.5:
			_fps = _frames / _acc
			_acc = 0.0
			_frames = 0
			_worst = 0.0
			for w in _worst_window:
				_worst = maxf(_worst, float(w[1]))
			var col := Color(0.5, 1.0, 0.55) if _fps >= 55.0 else (Color(1.0, 0.85, 0.35) if _fps >= 30.0 else Color(1.0, 0.4, 0.35))
			_label.add_theme_color_override("font_color", col)
			var px: Vector2i = _gfx.render_size()
			_label.text = "%d FPS   ·   SLOWEST %d MS   ·   %s %d%% (%dx%d)" % [roundi(_fps), roundi(_worst),
				str(_gfx.NAMES.get(_gfx.level, "")), roundi(float(_gfx.render_scale) * 100.0), px.x, px.y]

	func _unhandled_key_input(event: InputEvent) -> void:
		if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F3:
			get_viewport().set_input_as_handled()
			_gfx.toggle_fps(get_tree())
