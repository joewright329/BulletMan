extends RefCounted
## Desert look presets (sky, sun, fog and texture palettes) for Joe to pick from.
## Try one with: godot --path . -- --mood=sunset   (midday | sunset | haze)

const MOODS := {
	"midday": {
		# Joe's pick: bright midday with PS1 grit (earthy, slightly muted).
		"sky_top": Color(0.2, 0.36, 0.62), "sky_horizon": Color(0.7, 0.74, 0.76),
		"ground_horizon": Color(0.72, 0.62, 0.48), "ground_bottom": Color(0.4, 0.33, 0.25),
		"sun_rot": Vector3(-58, 30, 0), "sun_color": Color(1.0, 0.93, 0.82), "sun_energy": 1.0,
		"ambient": 0.32, "fog_color": Color(0.72, 0.66, 0.56), "fog_density": 0.0045,
		"saturation": 0.82,
		"sand": [Color("8e6c48"), Color("a07c55"), Color("b28d63"), Color("c09c70")],
		"stone": [Color("6e5440"), Color("84664d"), Color("98795c"), Color("a98a6b")],
		"dark": [Color("4b3d33"), Color("5a493c"), Color("6a5747"), Color("786453")],
		"mortar": Color("4e3d30"), "accent": Color("8e3f2a"), "cloth": Color("5d6e6a"),
		"mesa": Color("8a6148"),
	},
	"bright": {
		# House style (Joe 2026-12-18): bright blue sky, warm sun, richer colour.
		"sky_top": Color("1c66d0"), "sky_horizon": Color("a6d2f5"),
		"ground_horizon": Color(0.85, 0.7, 0.5), "ground_bottom": Color(0.45, 0.36, 0.26),
		"sun_rot": Vector3(-50, -45, 0), "sun_color": Color(1.0, 0.95, 0.86), "sun_energy": 1.3,
		"ambient": 0.55, "ambient_color": Color(0.85, 0.8, 0.75), "exposure": 0.8, "contrast": 1.15,
		"fog_color": Color(0.8, 0.84, 0.9), "fog_density": 0.0015,
		"saturation": 1.18,
		"sand": [Color("a8784c"), Color("bb8a5a"), Color("cb9c6a"), Color("d8ad7c")],
		"stone": [Color("8a5a3c"), Color("a06a46"), Color("b47e56"), Color("c4926a")],
		"dark": [Color("5e4434"), Color("6e523e"), Color("80614a"), Color("8e6e55")],
		"mortar": Color("5a4030"), "accent": Color("b0442a"), "cloth": Color("3f8a86"),
		"mesa": Color("9c5434"),
	},
	"real": {
		# Map upgrade (Joe 2026-12-18, "Halo levels, realistic and gritty"); round 2 (2026-12-19)
		# matches the loading-screen art: a pale dusty sky, a warm hazy horizon, dust in the air.
		"sky_top": Color("5f82a8"), "sky_horizon": Color("d9c5a6"),
		"ground_horizon": Color(0.78, 0.64, 0.5), "ground_bottom": Color(0.42, 0.34, 0.26),
		"sun_rot": Vector3(-40, -35, 0), "sun_color": Color(1.0, 0.87, 0.7), "sun_energy": 1.85,
		"ambient": 0.75, "ambient_color": Color(0.6, 0.66, 0.78), "sky_ambient": 0.75, "exposure": 0.88, "contrast": 1.08,
		"fog_color": Color(0.86, 0.74, 0.6), "fog_density": 0.0024, "fog_sky": 0.2,
		"saturation": 0.86, "aces": true,
		"air": {"density": 0.0032, "albedo": Color(0.92, 0.8, 0.64), "anisotropy": 0.6, "length": 90.0, "sky": 0.0},
		"sand": [Color("a8784c"), Color("bb8a5a"), Color("cb9c6a"), Color("d8ad7c")],
		"stone": [Color("8a5a3c"), Color("a06a46"), Color("b47e56"), Color("c4926a")],
		"dark": [Color("5e4434"), Color("6e523e"), Color("80614a"), Color("8e6e55")],
		"mortar": Color("5a4030"), "accent": Color("b0442a"), "cloth": Color("3f8a86"),
		"mesa": Color("9c5434"),
	},
	"sunset": {
		"sky_top": Color(0.22, 0.16, 0.42), "sky_horizon": Color(1.0, 0.55, 0.3),
		"ground_horizon": Color(0.85, 0.48, 0.3), "ground_bottom": Color(0.3, 0.2, 0.22),
		"sun_rot": Vector3(-14, 60, 0), "sun_color": Color(1.0, 0.68, 0.42), "sun_energy": 1.5,
		"ambient": 0.4, "fog_color": Color(0.95, 0.55, 0.4), "fog_density": 0.005,
		"sand": [Color("b0714a"), Color("cc8a58"), Color("dfa46c"), Color("ecbd84")],
		"stone": [Color("7c4c3c"), Color("97604a"), Color("b27a5a"), Color("c8936c")],
		"dark": [Color("4a2e2e"), Color("5e3b37"), Color("724a42"), Color("86594d")],
		"mortar": Color("5e3a32"), "accent": Color("d9483b"), "cloth": Color("5a3d8a"),
		"mesa": Color("8a4a44"),
	},
	"haze": {
		"sky_top": Color(0.7, 0.62, 0.5), "sky_horizon": Color(0.86, 0.76, 0.6),
		"ground_horizon": Color(0.82, 0.72, 0.56), "ground_bottom": Color(0.5, 0.42, 0.33),
		"sun_rot": Vector3(-45, 20, 0), "sun_color": Color(1.0, 0.88, 0.7), "sun_energy": 0.8,
		"ambient": 0.7, "fog_color": Color(0.84, 0.74, 0.58), "fog_density": 0.016,
		"sand": [Color("a68a66"), Color("b89c76"), Color("c8ad86"), Color("d4bb96")],
		"stone": [Color("8a7660"), Color("9c876f"), Color("ad987e"), Color("bba78d")],
		"dark": [Color("5f5246"), Color("6d6053"), Color("7b6d5f"), Color("897b6c")],
		"mortar": Color("6f6052"), "accent": Color("a5654a"), "cloth": Color("6f7f58"),
		"mesa": Color("97806a"),
	},
}


const DEFAULT := "real"   # map upgrade 2026-12-18 (was "bright")


static func get_mood() -> Dictionary:
	var name := DEFAULT
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mood="):
			name = a.substr(7)
	return MOODS.get(name, MOODS["midday"])
