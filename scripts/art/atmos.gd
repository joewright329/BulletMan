## Light and air for the upgraded maps (map upgrade, round 2: match the loading-screen art).
## Volumetric fog gives the dusty, smoky air and light shafts the loading art has; it only
## shows in the Forward+ renderer (the game's default, Mac and Windows), and is ignored by
## the compatibility renderer. A soft grade pulls colours down toward the art's muted look.
extends RefCounted


## opts: density, albedo (Color), emission (Color), emission_energy, anisotropy, length,
## sky (sky_affect), ambient (ambient_inject), detail (detail_spread)
static func air(env: Environment, opts: Dictionary) -> void:
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = opts.get("density", 0.01)
	env.volumetric_fog_albedo = opts.get("albedo", Color(0.9, 0.85, 0.78))
	env.volumetric_fog_emission = opts.get("emission", Color(0, 0, 0))
	env.volumetric_fog_emission_energy = opts.get("emission_energy", 1.0)
	env.volumetric_fog_anisotropy = opts.get("anisotropy", 0.5)
	env.volumetric_fog_length = opts.get("length", 64.0)
	env.volumetric_fog_detail_spread = opts.get("detail", 2.0)
	env.volumetric_fog_sky_affect = opts.get("sky", 0.6)
	env.volumetric_fog_ambient_inject = opts.get("ambient", 0.3)


## Muted, filmic grade: saturation, contrast, brightness.
static func grade(env: Environment, saturation: float, contrast := 1.05, brightness := 1.0) -> void:
	env.adjustment_enabled = true
	env.adjustment_saturation = saturation
	env.adjustment_contrast = contrast
	env.adjustment_brightness = brightness


## Round 4 (Joe: "better lighting"): small-scale bounce light (SSIL) and contact
## shadows (SSAO detail) so corners, props and floors sit together instead of floating,
## plus softer shadow filtering. SDFGI was tried and replaced the maps' ambient light
## (rooms went near black), so the bounce stays screen-space. The graphics setting
## (scripts/gfx.gd) turns it down on Low and Medium.
static func gi(env: Environment, opts := {}) -> void:
	env.ssil_enabled = true
	env.ssil_intensity = opts.get("ssil", 1.4)
	env.ssil_radius = opts.get("ssil_radius", 4.0)
	env.ssil_sharpness = 0.9
	env.ssao_enabled = true
	env.ssao_radius = opts.get("ao_radius", 1.4)
	env.ssao_intensity = max(env.ssao_intensity, opts.get("ao", 2.2))
	env.ssao_detail = 0.8
	env.ssao_light_affect = opts.get("ao_light", 0.2)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)
	RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)


## Soft shadow edges on every light under root: a wider sun disc, lamp bulbs with size.
## Also turns shadows on for up to max_shadows lamps, spread out across the map, so each
## area gets a lamp that throws real shadows (rooms read as solid). Call deferred, once the
## map has built its lights. Each chosen lamp is ranked (meta "gfx_rank"), so the Medium
## graphics setting keeps the first, most spread-out few.
static func soften(root: Node, max_shadows := 10, sun_deg := 1.2, bulb := 0.12) -> void:
	var lamps: Array = []
	for n in root.find_children("*", "Light3D", true, false):
		var l := n as Light3D
		if l is DirectionalLight3D:
			l.light_angular_distance = sun_deg
			l.shadow_blur = 1.5
			continue
		l.light_size = bulb
		l.shadow_blur = 1.2
		if l.shadow_enabled:
			max_shadows -= 1
		elif l.light_energy >= 0.6 and l.visible:
			lamps.append(l)
	# farthest-point pick: each new shadow lamp is the one furthest from those already chosen
	var chosen: Array = []
	while max_shadows > 0 and not lamps.is_empty():
		var best: Light3D = null
		var best_d := -1.0
		for c in lamps:
			var lc := c as Light3D
			var d := 1e9
			for k in chosen:
				d = min(d, lc.global_position.distance_to((k as Light3D).global_position))
			if d > best_d:
				best_d = d
				best = lc
		lamps.erase(best)
		chosen.append(best)
		best.set_meta("gfx_rank", chosen.size())
		best.shadow_enabled = true
		best.shadow_bias = 0.06
		max_shadows -= 1
