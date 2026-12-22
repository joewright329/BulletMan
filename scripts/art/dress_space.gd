extends "res://scripts/art/interior_kit.gd"
## Orbital Station interiors (free map list item 1): structural ribs with lit seams,
## dark lower hull panels, sci-fi door frames with amber edge lights, ceiling beams
## with light panels, cable bundles, wall consoles, vents and junction boxes, girders
## under the balconies, dressed atrium consoles and a holo emitter ring.
## Looks only (see interior_kit.gd). Ceiling lights dim with the eclipse.

const A := 12.0
const AH := 12.0
const BAL := 5.0
const WING_X := 32.0
const POD_Z := 26.0   # hydroponics pods, as in space_station.gd
const POD_X := 10.0
const POD_H := 9.0

var lamp_mats: Array[StandardMaterial3D] = []


## Section colours (as space_station.gd section()): lit seams, ribs and painted wall bands.
const SECTION := {
	"mid": [Color(0.55, 0.88, 1.0), Color(0.42, 0.50, 0.56)],
	"east": [Color(1.0, 0.56, 0.16), Color(0.80, 0.50, 0.17)],
	"west": [Color(0.26, 0.56, 1.0), Color(0.24, 0.38, 0.58)],
	"pod": [Color(0.25, 1.0, 0.55), Color(0.20, 0.48, 0.31)],
}


func _plain(m: ShaderMaterial) -> ShaderMaterial:
	m.set_shader_parameter("detail", 0.0)
	return m


## A style in one section's colours: glow on seams, ribs and door frames, and a painted band
## over the lower hull panels with a thin light line under the head of the wall.
func _section(st: Dictionary, sec: String, head := 0.0) -> Dictionary:
	var g := lit(SECTION[sec][0], 1.6)
	var paint := flat(SECTION[sec][1], 0.45, 0.0)
	var o := st.duplicate()
	if o.has("bands"):
		o.bands = (o.bands as Array) + [[1.02, 1.2, 0.05, paint]]
	if o.has("seams"):
		o.seams = [[0.95, 0.035, g]] + ([[head, 0.05, g]] if head > 0.0 else [])
	if o.has("rib"):
		o.rib = (o.rib as Dictionary).duplicate()
		o.rib.glow = g
	if o.has("frame"):
		o.frame = (o.frame as Dictionary).duplicate()
		o.frame.glow = g
	return o


func dress() -> void:
	var dark := _plain(surf("space", "dark", 2.0, {"grime": 0.15, "tint": Color(1.25, 1.26, 1.3), "roughness": 0.42, "metal": 0.35}))
	var plate := _plain(surf("space", "dark", 2.5, {"grime": 0.15, "tint": Color(1.15, 1.17, 1.22), "roughness": 0.4, "metal": 0.35}))
	var alu := surf("trim", "tr_alu", 0.6, {"grime": 0.35, "tint": Color(0.6, 0.62, 0.66)})
	var cyan := lit(Color(0.35, 0.85, 1.0), 1.2)
	var amber := lit(Color(1.0, 0.62, 0.2), 2.2)
	var white := lit(Color(0.92, 0.96, 1.0), 2.4)
	lamp_mats.append(white)
	var screen := lit(Color(0.25, 0.75, 0.95), 1.3)
	var green := lit(Color(0.3, 1.0, 0.5), 2.0)
	var red := lit(Color(1.0, 0.2, 0.15), 2.0)
	var rubber := flat(Color(0.07, 0.07, 0.08), 0.7, 0.0)
	var st := {
		"bands": [[0.0, 0.95, 0.07, plate]],
		"seams": [[0.95, 0.035, cyan]],
		"rib": {"every": 3.0, "w": 0.34, "d": 0.24, "mat": dark, "glow": cyan},
		"cables": {"count": 3, "r": 0.045, "mat": rubber, "clamp": alu, "below": 0.32},
		"frame": {"w": 0.42, "d": 0.26, "mat": dark, "glow": amber, "chamfer": true, "head": 0.4, "sign": screen, "sill": alu},
		"items": [
			{"fn": "console", "chance": 0.35, "w": 1.5, "h": 1.0, "d": 0.42, "y": 0.0, "mat": dark, "screen": screen, "buttons": [green, red, amber], "floor": true},
			{"fn": "vent", "chance": 0.4, "w": 0.9, "h": 0.6, "d": 0.08, "y": 2.2, "mat": alu, "dark": rubber},
			{"fn": "junction", "chance": 0.35, "w": 0.55, "h": 0.7, "d": 0.18, "y": 1.3, "mat": alu, "dark": dark, "lamp": green, "conduit": 1.1},
		],
		"beam": {"every": 2.6, "d": 0.38, "w": 0.34, "mat": dark},
		"lights": {"len": 2.4, "w": 0.45, "mat": white, "frame": alu},
		"ceil_pipes": {"count": 2, "r": 0.07, "mat": alu},
	}
	var low := st.duplicate()
	low.erase("ceil_pipes")
	# Atrium: the solid east and west walls, ground floor and balcony level.
	var atr := _section(st, "mid", 3.56)
	atr.rib = {"every": 3.0, "w": 0.5, "d": 0.32, "mat": dark, "glow": cyan}
	room({"rect": Rect2(-A + 0.3, -A + 3.0, A * 2 - 0.6, A * 2 - 6.0), "y": 0.0, "top": BAL - 0.42, "sides": "ew", "ceiling": false}, atr)
	var up := atr.duplicate()
	up.erase("items")
	up.erase("bands")
	up.seams = [[1.0, 0.035, cyan], [AH - BAL - 2.0, 0.05, cyan]]
	room({"rect": Rect2(-A + 0.3, -A + 0.5, A * 2 - 0.6, A * 2 - 1.0), "y": BAL, "top": AH - 1.0, "sides": "ew", "ceiling": false, "scan_top": 2.8}, up)
	_atrium_extras(dark, alu, cyan, screen, green, amber, plate)
	for s: float in [1.0, -1.0]:
		var wx := WING_X * s
		var sec := "east" if s > 0 else "west"
		# wing ground floor under the upper floor
		room({"rect": _r(s, 24.3, -9.7, 32.0, 9.7), "y": 0.0, "top": BAL - 0.42, "sides": "nsw" if s > 0 else "nse"}, _section(low, sec, 3.56))
		# wing upper floor
		room({"rect": _r(s, 24.3, -9.7, 32.0, 9.7), "y": BAL, "top": 9.75, "sides": "nsw" if s > 0 else "nse"}, _section(st, sec, 3.56))
		# hangar half, double height: side walls only, gantry beams overhead
		var hang := _section(st, sec, 3.56)
		hang.erase("items")
		hang.erase("lights")
		hang.beam = {"every": 3.2, "d": 0.6, "w": 0.4, "mat": dark, "ibeam": true}
		room({"rect": _r(s, 32.0, -9.7, 39.7, 9.7), "y": 0.0, "top": 9.75, "sides": "ns", "scan_top": 3.0}, hang)
		_hangar_lights(wx, s, alu, white)
		# ground corridor between the atrium and the wing
		var cor := _section(st, sec)
		cor.beam = {"every": 2.2, "d": 0.3, "w": 0.3, "mat": dark}
		cor.lights = {"len": 1.6, "w": 0.4, "mat": white, "frame": alu}
		cor.erase("ceil_pipes")
		room({"rect": _r(s, 12.3, -2.0, 23.7, 2.0), "y": 0.0, "top": 3.4, "sides": "ns", "ceil": 3.4}, cor)
		# service corridor from the pod round to the wing (bare walls until wave 2)
		var svc := cor.duplicate()
		svc.beam = {"every": 3.2, "d": 0.3, "w": 0.3, "mat": dark}
		room({"rect": _r(s, 10.3, -22.0, 32.0, -18.0), "y": 0.0, "top": 3.4, "sides": "ns", "ceil": 3.4}, svc)
		room({"rect": _r(s, 28.0, -18.0, 32.0, -10.3), "y": 0.0, "top": 3.4, "sides": "ew", "ceil": 3.4}, svc)
	# hydroponics pods (map expansion 2026-12-20), north and south of the atrium: side
	# walls only (glass roof and glass end), frames to the mezzanine, then up to the roof
	var pod := _section(st, "pod", 3.56)
	pod.erase("beam")
	pod.erase("lights")
	pod.erase("ceil_pipes")
	for s: float in [1.0, -1.0]:
		var z0 := A + 0.6 if s > 0 else -POD_Z + 0.3
		room({"rect": Rect2(-POD_X + 0.3, z0, POD_X * 2 - 0.6, POD_Z - A - 0.9), "y": 0.0, "top": BAL - 0.42, "sides": "ew", "ceiling": false}, pod)
		var pod_up := pod.duplicate()
		pod_up.erase("items")
		pod_up.erase("bands")
		room({"rect": Rect2(-POD_X + 0.3, z0, POD_X * 2 - 0.6, POD_Z - A - 0.9), "y": BAL, "top": POD_H - 0.1, "sides": "ew", "ceiling": false, "scan_top": 2.8}, pod_up)
	# hatches in the floor plates of the wings and corridors
	for p: Vector3 in [Vector3(27, 0, -8.6), Vector3(-27, 0, 8.6), Vector3(36.5, 0, -8.5), Vector3(-36.5, 0, 8.5), Vector3(17.0, 0, 0.9), Vector3(-17.0, 0, -0.9)]:
		hatch(p, 1.1, alu, plate)


## Rect for the east wing (s = 1) or its 180-degree copy in the west (s = -1).
func _r(s: float, x0: float, z0: float, x1: float, z1: float) -> Rect2:
	if s > 0:
		return Rect2(x0, z0, x1 - x0, z1 - z0)
	return Rect2(-x1, -z1, x1 - x0, z1 - z0)


func _atrium_extras(dark: Material, alu: Material, cyan: Material, screen: Material, green: Material, amber: Material, plate: Material) -> void:
	# girders under the inner edges of the north and south balconies, with hangers
	for z: float in [-A + 3.0, A - 3.0]:
		ibeam(dark, Vector3(-A + 0.4, BAL - 0.72, z), Vector3(A - 0.4, BAL - 0.72, z), 0.6, 0.32)
		for x in range(-10, 11, 4):
			blk(alu, Vector3(x, BAL - 0.25, z), 0.3, 0.3, 0.42)
	# east and west balcony edges get a fascia with a lit strip
	for x: float in [-A + 3.0, A - 3.0]:
		blk(dark, Vector3(x, BAL - 0.55, 0), 0.14, 0.5, A * 2 - 6.4, Vector3(0, 0, 1), Vector3(1, 0, 0))
		blk(cyan, Vector3(x + signf(-x) * 0.08, BAL - 0.55, 0), 0.02, 0.04, A * 2 - 6.6, Vector3(0, 0, 1), Vector3(1, 0, 0))
	# railings: posts and a lower rail under the existing top rail
	for z: float in [-A + 3.0, A - 3.0]:
		for x in range(-8, 9, 2):
			blk(alu, Vector3(x, BAL + 0.5, z), 0.06, 0.95, 0.06)
		blk(alu, Vector3(0, BAL + 0.5, z), A * 2 - 6, 0.05, 0.05)
	# a heavy ring frame round the glass roof and corner pylons up the window walls
	for z: float in [-A + 0.45, A - 0.45]:
		blk(dark, Vector3(0, AH - 1.25, z), A * 2 - 0.6, 0.5, 0.5)
	for x: float in [-A + 0.45, A - 0.45]:
		blk(dark, Vector3(x, AH - 1.25, 0), 0.5, 0.5, A * 2 - 1.6)
	for cx: float in [-1.0, 1.0]:
		for cz: float in [-1.0, 1.0]:
			blk(dark, Vector3(cx * (A - 0.55), (AH - 1.0) / 2.0 + 0.5, cz * (A - 0.55)), 0.7, AH - 1.0, 0.7)
	# the four atrium consoles: bevelled shells with lit desks (wrap the solid blocks)
	for p: Vector3 in [Vector3(-6, 0.55, 4), Vector3(6, 0.55, -4), Vector3(-5, 0.55, -2), Vector3(5, 0.55, 2)]:
		blk(plate, p + Vector3(0, -0.5, 0), 2.32, 0.1, 1.02)                      # kick plinth
		blk(alu, p + Vector3(0, 0.53, 0), 2.28, 0.06, 0.98)                       # top lip
		for sx: float in [-1.0, 1.0]:
			blk(dark, p + Vector3(sx * 1.13, 0.0, 0), 0.06, 1.0, 0.96)             # end cheeks
			blk(cyan, p + Vector3(sx * 1.165, 0.1, 0), 0.01, 0.04, 0.7)
		for sz: float in [-1.0, 1.0]:
			blk(screen, p + Vector3(0, 0.12, sz * 0.465), 1.4, 0.32, 0.01)          # side readouts
			for k in 5:
				blk([green, amber][k % 2], p + Vector3((k - 2) * 0.22, -0.18, sz * 0.466), 0.08, 0.05, 0.01)
	# holo emitter ring on the plinth and a ring of lit studs round its foot
	for k in 16:
		var a0 := k * TAU / 16.0
		var a1 := (k + 1) * TAU / 16.0
		tube(alu, Vector3(cos(a0) * 1.55, 1.24, sin(a0) * 1.55), Vector3(cos(a1) * 1.55, 1.24, sin(a1) * 1.55), 0.07)
		if k % 2 == 0:
			blk(cyan, Vector3(cos(a0) * 2.02, 0.35, sin(a0) * 2.02), 0.12, 0.12, 0.04, Vector3(-sin(a0), 0, cos(a0)), Vector3(cos(a0), 0, sin(a0)))
	tube(dark, Vector3(0, 1.2, 0), Vector3(0, 1.32, 0), 0.6)


## Hangar: hanging lamp bars under the gantry.
func _hangar_lights(wx: float, s: float, alu: Material, white: Material) -> void:
	for z: float in [-5.0, 0.0, 5.0]:
		var p := Vector3(wx + s * 4.0, 9.0, z)
		blk(alu, p, 0.3, 0.12, 2.6)
		blk(white, p - Vector3(0, 0.07, 0), 0.22, 0.03, 2.4)


func _process(_delta: float) -> void:
	# the eclipse twist: ceiling panels dim with the main lights
	var sun = map.get("sun") if map != null else null
	if sun == null:
		return
	var k := clampf((sun as DirectionalLight3D).light_energy / 1.15, 0.0, 1.0)
	for m in lamp_mats:
		m.emission_energy_multiplier = lerpf(0.25, 2.4, k)
