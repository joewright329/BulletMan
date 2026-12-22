extends Node
## Lighting pass (quality plan step 25, 2026-12-21, 0 credits): you should never lose an
## enemy in the dark by accident, and no lamp should read as a ball floating in fog.
## - Fills: soft shadowless lamps over the dark pockets that tools/dark_spots.gd found
##   (floor a fighter can reach with no lamp or sun on them), each in the map's own light
##   colour. On Jungle Temple they are shafts of daylight through the canopy instead.
## - Fog halos: lamps glow less in the volumetric fog, so a light reads as a lit room,
##   not a glowing ball, while the sun's shafts keep their strength. On Sunken Base the
##   tunnel lamps also stop leaving a blinding highlight on the glass just above them,
##   the mirror-smooth glass of the tunnels and dome gets a little roughness: it turned
##   each lamp it reflected into a blinding dot that bloomed into a floating ball.
## - Orbital Station: the fills are emergency lamps on their own circuit, so they stay
##   up through the eclipse; amber beacons in the dark corners turn on as it falls.
## Looks only. Skipped headless; --no-light-fix for before shots.

## Per map: fills [[position, energy, range], ...], colour, fog (lamp glow in volumetric
## fog, 1 = Godot's default), shafts (daylight spot lamps from above: position, energy).
## Fill spots from tools/dark_spots.gd + tools/dark_fills.py, checked by eye.
const STYLE := {
	"underwater": {"color": Color(0.85, 0.92, 1.0), "fog": 0.18, "spec": 0.0, "sun_spec": 0.0, "glass_rough": 0.3,
		"fills": [[Vector3(-19.8, 3.4, 19.4), 0.92, 8.0], [Vector3(19.4, 3.4, 19.8), 0.94, 8.0], [Vector3(22.0, 2.8, -32.9), 0.69, 8.0], [Vector3(0.9, -0.8, 0.6), 0.95, 8.0], [Vector3(-24.9, 2.8, -31.7), 0.64, 8.0], [Vector3(-23.4, 2.8, 31.8), 0.79, 8.0], [Vector3(32.7, 2.8, -20.7), 0.58, 8.0], [Vector3(19.7, 3.4, -19.4), 0.94, 8.0],
			[Vector3(32.8, 2.8, 21.7), 0.74, 8.0], [Vector3(-19.4, 3.4, -22.0), 0.97, 8.0], [Vector3(-32.7, 2.8, 21.6), 0.74, 8.0]]},
	"space": {"color": Color(0.66, 0.8, 1.0), "fog": 0.5, "glass_rough": 0.3, "spec": 0.15, "sun_spec": 0.0,
		"fills": [[Vector3(-10.6, 3.1, 18.8), 1.20, 8.0], [Vector3(25.7, 3.4, -7.4), 1.20, 8.0], [Vector3(9.8, 2.9, -20.3), 1.20, 8.0], [Vector3(-26.2, 3.4, 7.7), 1.20, 8.0], [Vector3(7.9, 3.4, -13.1), 1.20, 8.0], [Vector3(7.2, 3.4, 10.8), 1.20, 8.0], [Vector3(-34.5, 3.4, 6.6), 1.20, 8.0], [Vector3(0.1, 3.4, -10.7), 1.20, 8.0],
			[Vector3(-10.6, 3.4, 10.6), 1.20, 8.0], [Vector3(-28.2, 3.4, -6.6), 1.20, 8.0], [Vector3(38.7, 3.4, -3.7), 1.20, 8.0], [Vector3(26.2, 3.4, 7.7), 1.20, 8.0], [Vector3(-3.1, 3.4, 10.9), 1.20, 8.0]], 
		"beacons": [[Vector3(-34.5, 3.6, 6.6), 1.5], [Vector3(25.7, 3.6, -7.4), 1.5], [Vector3(9.8, 3.1, -20.3), 1.5], [Vector3(-10.6, 3.3, 18.8), 1.5]]},
	"rainforest": {"color": Color(1.0, 0.96, 0.76), "fog": 0.6,
		"shafts": [[Vector3(-21.5, 0.0, -24.0), 6.5], [Vector3(15.2, 0.0, -27.2), 6.5], [Vector3(-19.4, 0.2, 21.5), 6.5], [Vector3(19.7, 0.2, -22.4), 6.5], [Vector3(19.3, 0.2, 19.1), 6.5], [Vector3(11.0, 0.0, 9.6), 6.5], [Vector3(-26.9, 0.0, -31.0), 6.5]]},
	"antarctica": {"color": Color(0.8, 0.9, 1.0), "sun_spec": 0.05, "lake_rough": 0.38,
		"fills": [[Vector3(-5.5, 3.2, 6.5), 1.00, 8.0], [Vector3(-13.2, 3.2, 10.8), 1.00, 8.0], [Vector3(-16.0, 3.2, 3.7), 1.00, 8.0], [Vector3(-12.2, 3.2, -27.6), 1.00, 8.0], [Vector3(-6.6, 3.2, 19.4), 1.00, 8.0], [Vector3(-32.6, 3.2, -27.2), 1.00, 8.0], [Vector3(-3.9, 3.2, -24.2), 1.00, 8.0], [Vector3(-5.7, 2.8, -1.5), 1.00, 8.0],
			[Vector3(-24.5, 3.2, 7.5), 1.00, 8.0], [Vector3(-11.2, 3.5, -33.7), 1.00, 8.0], [Vector3(-7.5, 6.7, 1.3), 1.00, 8.0], [Vector3(15.6, 3.2, 4.2), 1.00, 8.0], [Vector3(-5.9, 3.2, 25.0), 1.00, 8.0]]},
	"steel_mill": {"color": Color(0.9, 0.93, 1.0), "fog": 0.6,
		"fills": [[Vector3(-22.1, 3.4, -10.4), 1.20, 8.0], [Vector3(-21.1, 3.4, 11.5), 1.20, 8.0], [Vector3(21.5, 3.4, 12.2), 1.20, 8.0], [Vector3(-11.8, 4.2, 10.7), 1.20, 8.0], [Vector3(3.4, 8.3, 12.5), 1.20, 8.0], [Vector3(12.0, 4.2, 11.6), 1.01, 8.0], [Vector3(-3.6, 3.9, 10.5), 1.20, 8.0], [Vector3(5.3, 3.2, -17.9), 1.20, 8.0],
			[Vector3(23.7, 3.4, -5.8), 1.20, 8.0], [Vector3(-22.4, 8.4, -11.9), 1.20, 8.0], [Vector3(4.4, 3.4, 10.0), 1.20, 8.0], [Vector3(13.8, 8.4, 13.3), 1.09, 8.0], [Vector3(-0.9, 3.4, 0.0), 1.20, 8.0]]},
	"data_centre": {"color": Color(0.7, 0.85, 1.0), "spec": 0.35, "fog": 0.18,
		"fills": [[Vector3(1.8, 2.6, 10.4), 0.90, 8.0], [Vector3(-18.8, 3.4, 13.9), 0.90, 8.0], [Vector3(21.3, 3.4, -9.9), 0.90, 8.0], [Vector3(-8.4, 2.6, -3.4), 0.90, 8.0], [Vector3(-20.8, 3.4, -2.1), 0.90, 8.0], [Vector3(18.2, 3.4, 9.2), 0.90, 8.0]]},
	# the bulbs under the stall canopies (scripts/art/detail/wet_market.gd)
	"wet_market": {"color": Color(1.0, 0.66, 0.34), "fog": 0.6,
		"fills": [[Vector3(9.0, 2.15, -13.5), 1.6, 6.5], [Vector3(2.0, 2.15, -13.5), 1.6, 6.5], [Vector3(-5.0, 2.15, -13.5), 1.6, 6.5], [Vector3(5.5, 2.15, -19.5), 1.6, 6.5], [Vector3(-8.5, 2.15, -19.5), 1.6, 6.5], [Vector3(-9.0, 2.15, 13.5), 1.6, 6.5], [Vector3(-2.0, 2.15, 13.5), 1.6, 6.5], [Vector3(5.0, 2.15, 13.5), 1.6, 6.5],
			[Vector3(-5.5, 2.15, 19.5), 1.6, 6.5], [Vector3(8.5, 2.15, 19.5), 1.6, 6.5], [Vector3(-17.0, 2.15, -7.0), 1.6, 6.5], [Vector3(-17.0, 2.15, 7.0), 1.6, 6.5], [Vector3(-26.5, 2.15, -4.0), 1.6, 6.5], [Vector3(17.0, 2.15, -7.0), 1.6, 6.5], [Vector3(17.0, 2.15, 7.0), 1.6, 6.5], [Vector3(26.5, 2.15, 4.0), 1.6, 6.5]]},
	"haunted_house": {"color": Color(0.5, 0.66, 1.0), "fog": 0.6,
		"fills": [[Vector3(-11.0, 6.4, 3.4), 0.74, 8.0], [Vector3(-4.7, 6.4, 4.2), 0.68, 8.0], [Vector3(-13.3, 3.2, 9.2), 0.80, 8.0], [Vector3(14.3, 3.2, -12.8), 0.80, 8.0], [Vector3(0.2, -0.6, 6.0), 0.80, 8.0], [Vector3(6.9, 3.3, 12.3), 0.80, 8.0], [Vector3(-0.6, 3.1, -3.5), 0.78, 8.0], [Vector3(-21.2, 3.2, 6.1), 0.74, 8.0], [Vector3(-9.0, 4.0, -13.5), 1.1, 11.0], [Vector3(6.5, 4.0, -14.0), 1.0, 11.0]]},
	"office": {"color": Color(0.95, 0.97, 1.0), "spec": 0.2,
		"fills": [[Vector3(-5.1, 4.2, -20.0), 1.3, 13.0], [Vector3(15.9, 3.5, 2.4), 0.70, 8.0], [Vector3(11.2, 7.9, 4.6), 0.70, 8.0], [Vector3(12.5, 4.2, -19.6), 1.3, 13.0]]},
	"casino": {"color": Color(1.0, 0.78, 0.5), "fog": 0.6,
		"fills": [[Vector3(22.8, 3.4, 5.9), 1.13, 8.0], [Vector3(-22.9, 3.8, 9.3), 1.20, 8.0], [Vector3(-22.4, 3.4, -7.8), 1.19, 8.0], [Vector3(22.7, 3.4, -9.0), 0.83, 8.0], [Vector3(-17.7, 4.9, 0.6), 1.20, 8.0], [Vector3(21.9, 3.1, -1.5), 0.89, 8.0], [Vector3(-8.0, 3.4, 18.0), 0.79, 8.0]]},
	"mine": {"fog": 0.6},
}

var _beacons: Array = []     # [light, glow material, base energy, phase]
var _emergency: Array = []   # Orbital fills: [light, base energy]
var _sun: DirectionalLight3D
var _sun_full := 1.6
var _t := 0.0


static func attach(map: Node3D, id: String) -> void:
	if not STYLE.has(id) or DisplayServer.get_name() == "headless" or "--no-light-fix" in OS.get_cmdline_user_args():
		return
	var n: Node = load("res://scripts/art/light_fix.gd").new()
	n.name = "LightFix"
	n.set_meta("map_id", id)
	map.add_child(n)


func _ready() -> void:
	set_process(false)
	await get_tree().process_frame   # the map's own lamps are made in its _ready
	if not is_inside_tree():
		return
	var map := get_parent() as Node3D
	var id := str(get_meta("map_id"))
	var st: Dictionary = STYLE[id]
	_fog_halos(map, float(st.get("fog", 1.0)), float(st.get("spec", 1.0)))
	if st.has("glass_rough"):
		_soften_glass(map, float(st.glass_rough))
	if st.has("lake_rough"):   # the frozen lake was a mirror: the sun burnt a white disc into it
		for node in map.find_children("*", "CSGShape3D", true, false):
			var m := node.get("material") as StandardMaterial3D
			if m != null and m.roughness < float(st.lake_rough):
				m.roughness = float(st.lake_rough)
				m.metallic_specular = minf(m.metallic_specular, 0.6)
	if st.has("sun_spec"):
		for node in map.find_children("*", "DirectionalLight3D", true, false):
			(node as DirectionalLight3D).light_specular = float(st.sun_spec)
	var col: Color = st.get("color", Color.WHITE)
	for f in st.get("fills", []):
		var l := _lamp(map, f[0], col, f[1], f[2])
		if id == "space":
			_emergency.append([l, float(f[1])])
	for s in st.get("shafts", []):
		_shaft(map, s[0], col, s[1])
	for b in st.get("beacons", []):
		_beacon(map, b[0], b[1])
	if id == "space":
		_sun = map.get("sun") as DirectionalLight3D
		if _sun:
			_sun_full = maxf(_sun.light_energy, 0.01)
		set_process(true)
	if OS.get_environment("LIGHT_DEBUG") == "1":
		print("LIGHTFIX %s fills=%d shafts=%d beacons=%d" % [id, st.get("fills", []).size(), st.get("shafts", []).size(), st.get("beacons", []).size()])


## Lamps (not the sun) glow less in the volumetric fog: a bare bulb in thick fog
## becomes a bright floating ball. Big room lights keep a little more. spec: small
## lamps tucked under glass (Sunken Base's tunnels) leave a blinding highlight on it
## that blooms into a ball seen from outside; they keep only a little shine.
func _fog_halos(map: Node3D, k: float, spec: float) -> void:
	for node in map.find_children("*", "Light3D", true, false):
		var l := node as Light3D
		if l is DirectionalLight3D:
			continue
		var r: float = l.omni_range if l is OmniLight3D else (l as SpotLight3D).spot_range
		l.light_volumetric_fog_energy = minf(l.light_volumetric_fog_energy, k * (1.6 if r > 14.0 else 1.0))
		# Only on maps with a "spec": elsewhere steel and wet floors need the shine. A bare point lamp's highlight on a wet floor, glass or ice is a white
		# disc that looks like a ball floating there (2026-12-22). Reflections still show the room.
		l.light_specular = minf(l.light_specular, spec)


## Mirror-smooth glass turns every lamp it reflects into a small blinding dot that
## blooms into a ball. A little roughness keeps it reading as glass, softly lit.
func _soften_glass(map: Node3D, rough: float) -> void:
	var seen := {}
	for node in map.find_children("*", "CSGShape3D", true, false):
		var m = node.get("material")
		if m is StandardMaterial3D and not seen.has(m) and m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and m.roughness < rough:
			seen[m] = true
			m.roughness = rough
			m.metallic_specular = 0.35
			m.metallic = 0.0   # part-metal glass mirrored each lamp as a white disc


func _lamp(map: Node3D, at: Vector3, col: Color, energy: float, range_: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.name = "Fill"
	l.light_color = col
	l.light_energy = energy
	l.omni_range = range_
	l.omni_attenuation = 1.2
	l.shadow_enabled = false
	l.light_specular = 0.15            # no hot spot on shiny floors: it should read as bounce
	l.light_volumetric_fog_energy = 0.0
	map.add_child(l)
	l.global_position = at
	return l


## A shaft of daylight through a gap in the canopy: a narrow spot lamp from high up,
## visible in the haze, landing as a soft pool on the floor.
func _shaft(map: Node3D, at: Vector3, col: Color, energy: float) -> void:
	var s := SpotLight3D.new()
	s.name = "Shaft"
	s.light_color = col.lerp(Color(1.0, 0.95, 0.8), 0.5)
	s.light_energy = energy
	s.spot_range = 22.0
	s.spot_angle = 16.0
	s.spot_angle_attenuation = 0.6
	s.spot_attenuation = 0.4
	s.shadow_enabled = false
	s.light_volumetric_fog_energy = 2.6   # 1.6 before the Jungle mist was thinned (2026-12-21)
	map.add_child(s)
	s.global_position = at + Vector3(2.5, 16.0, 1.0)
	s.look_at(at, Vector3.FORWARD)


## An amber emergency beacon on a wall: dark by day, turning as the eclipse falls.
func _beacon(map: Node3D, at: Vector3, energy: float) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.3, 0.18, 0.05)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.55, 0.12)
	m.emission_energy_multiplier = 0.0
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.12
	cyl.bottom_radius = 0.14
	cyl.height = 0.22
	mi.mesh = cyl
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	map.add_child(mi)
	mi.global_position = at
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.55, 0.15)
	l.light_energy = 0.0
	l.omni_range = 9.0
	l.shadow_enabled = false
	l.light_volumetric_fog_energy = 0.3
	map.add_child(l)
	l.global_position = at + Vector3(0, -0.3, 0)
	_beacons.append([l, m, energy, _beacons.size() * 1.3])


## Orbital Station: beacons come on and the emergency fills hold as the sun goes.
func _process(delta: float) -> void:
	_t += delta
	var dark := 0.0
	if is_instance_valid(_sun):
		dark = clampf(1.0 - _sun.light_energy / _sun_full, 0.0, 1.0)
	for b in _beacons:
		var pulse := 0.55 + 0.45 * sin(_t * 4.2 + float(b[3]))   # a turning beacon sweeps past
		var l := b[0] as OmniLight3D
		l.light_energy = float(b[2]) * dark * pulse
		(b[1] as StandardMaterial3D).emission_energy_multiplier = 6.0 * dark * pulse
	for e in _emergency:
		(e[0] as OmniLight3D).light_energy = float(e[1]) * (1.0 + 0.4 * dark)
