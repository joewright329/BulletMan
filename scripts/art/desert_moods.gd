extends RefCounted
## Desert look presets (sky, sun, fog and texture palettes) for Joe to pick from.
## Try one with: godot --path . -- --mood=sunset   (midday | sunset | haze)

const MOODS := {
	"midday": {
		"sky_top": Color(0.16, 0.38, 0.78), "sky_horizon": Color(0.72, 0.84, 0.95),
		"ground_horizon": Color(0.92, 0.82, 0.62), "ground_bottom": Color(0.55, 0.44, 0.3),
		"sun_rot": Vector3(-62, 30, 0), "sun_color": Color(1.0, 0.96, 0.88), "sun_energy": 1.25,
		"ambient": 0.55, "fog_color": Color(0.9, 0.84, 0.72), "fog_density": 0.0035,
		"sand": [Color("a87a48"), Color("bf945e"), Color("d0aa76"), Color("dcbc8c")],
		"stone": [Color("8f6a48"), Color("aa8260"), Color("c29a74"), Color("d6b18a")],
		"dark": [Color("5e4634"), Color("735843"), Color("876a52"), Color("9a7c62")],
		"mortar": Color("7a5a40"), "accent": Color("c2502c"), "cloth": Color("2f7fa8"),
		"mesa": Color("b0714a"),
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


static func get_mood() -> Dictionary:
	var name := "midday"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mood="):
			name = a.substr(7)
	return MOODS.get(name, MOODS["midday"])
