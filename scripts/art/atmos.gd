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
