extends "res://scripts/art/interior_kit.gd"
## Sunken Base interiors (free map list item 1): riveted hull frames, bulkhead door
## frames with warning edges, I-beam ceilings with caged work lights, pipe bundles,
## wheel valves, junction boxes and vents, a girder ring and roof trusses in the hub,
## and ribbed pit walls. Looks only (see interior_kit.gd).

const POD_DIST := 26.0
const CORNER := 23.5
const CORNER_GROW := 3.0   # must match underwater_base.gd
const PIT := 6.0
const PIT_FLOOR := -3.0


func dress() -> void:
	var steel := surf("trim", "tr_ruststeel", 0.7, {"grime": 0.35, "tint": Color(0.85, 0.88, 0.92)})
	var trim := surf("underwater", "trim", 1.5, {"grime": 0.45, "tint": Color(0.98, 0.93, 1.1)})
	var plate := surf("underwater", "floor", 1.2, {"grime": 0.3})
	var paint := surf("underwater", "bulkhead", 3.5, {"grime": 0.3, "tint": Color(0.25, 0.34, 0.39)})   # dark blue dado
	var line := surf("underwater", "bulkhead", 3.5, {"grime": 0.0, "tint": Color(0.9, 0.44, 0.17)})     # under an orange line
	var warm := lit(Color(1.0, 0.78, 0.45), 2.2)
	var teal := lit(Color(0.3, 0.9, 0.85), 1.4)
	var red := lit(Color(1.0, 0.18, 0.1), 2.0)
	var amber := lit(Color(1.0, 0.6, 0.24), 2.2)
	var green := lit(Color(0.35, 1.0, 0.45), 1.8)
	var screen := lit(Color(0.3, 0.85, 0.75), 1.1)
	var rubber := flat(Color(0.06, 0.07, 0.07), 0.7, 0.0)
	var hazard := surf("trim", "tr_ruststeel", 0.5, {"grime": 0.2, "tint": Color(1.6, 1.25, 0.35)})
	var st := {
		"bands": [[0.0, 1.05, 0.06, paint], [1.05, 1.17, 0.066, line]],
		"rib": {"every": 2.5, "w": 0.34, "d": 0.28, "mat": trim, "fn": "rib_hull", "rivet": steel, "lamp": warm},
		"cables": {"count": 3, "r": 0.07, "mat": trim, "clamp": steel, "below": 0.5},
		"frame": {"w": 0.5, "d": 0.32, "mat": trim, "glow": amber, "chamfer": true, "head": 0.5, "sill": hazard},
		"items": [
			{"fn": "valve", "chance": 0.45, "w": 0.6, "h": 0.5, "d": 0.32, "y": 1.35, "mat": trim, "wheel": hazard, "r": 0.22},
			{"fn": "junction", "chance": 0.4, "w": 0.6, "h": 0.8, "d": 0.22, "y": 1.2, "mat": steel, "dark": rubber, "lamp": green, "conduit": 1.3},
			{"fn": "console", "chance": 0.25, "w": 1.3, "h": 0.95, "d": 0.4, "y": 0.0, "mat": steel, "screen": screen, "buttons": [green, red, warm], "floor": true},
			{"fn": "vent", "chance": 0.3, "w": 0.7, "h": 0.5, "d": 0.08, "y": 2.4, "mat": trim, "dark": rubber},
		],
		"beam": {"every": 2.2, "d": 0.42, "w": 0.3, "mat": steel, "ibeam": true},
		"lights": {"len": 1.3, "w": 0.32, "mat": warm, "frame": trim},
		"ceil_pipes": {"count": 3, "r": 0.08, "mat": trim},
	}
	# Hub: walls to the glass band, a girder ring at its foot, trusses up to the roof.
	var hub := st.duplicate()
	hub.rib = {"every": 2.5, "w": 0.4, "d": 0.32, "mat": trim, "fn": "rib_hull", "rivet": steel, "lamp": teal}
	room({"rect": Rect2(-9.7, -9.7, 19.4, 19.4), "y": 0.0, "top": 5.0, "ceiling": false}, hub)
	_hub_extras(steel, trim, teal, warm)
	# Pit walls: frames and a lower band only (the water covers them half the time).
	var pit := {"bands": [[0.0, 0.6, 0.05, paint]], "rib": {"every": 2.0, "w": 0.3, "d": 0.18, "mat": trim, "fn": "rib_hull", "rivet": steel}}
	room({"rect": Rect2(-PIT, -PIT, PIT * 2, PIT * 2), "y": PIT_FLOOR, "top": 0.0, "ceiling": false, "scan_top": 2.6}, pit)
	# Pods: 12 x 12, 7 m high.
	for d: Vector3 in [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0)]:
		var c: Vector3 = d * POD_DIST
		room({"rect": Rect2(c.x - 5.7, c.z - 5.7, 11.4, 11.4), "y": 0.0, "top": 6.95, "ceil": 7.0}, st)
		# under the mezzanine: a row of caged lamps on its edge
		var side := d.cross(Vector3.UP)
		for k: float in [-3.5, 0.0, 3.5]:
			var p: Vector3 = c + d * 2.3 + side * k + Vector3(0, 2.98, 0)
			_cage_lamp(p, warm, steel)
	# Corner labs (map expansion 2026-12-20): grown outward by CORNER_GROW to 16 x 16 and
	# 7.5 m high, with a mezzanine at 3.5 m; frames run full height, beams under the roof.
	for cn: Vector3 in [Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1), Vector3(-1, 0, -1)]:
		var c: Vector3 = cn * CORNER
		var cc: Vector3 = cn * (CORNER + CORNER_GROW)
		var low := st.duplicate()
		low.beam = {"every": 2.2, "d": 0.4, "w": 0.3, "mat": steel, "ibeam": true}
		room({"rect": Rect2(cc.x - 7.7, cc.z - 7.7, 15.4, 15.4), "y": 0.0, "top": 7.45, "ceil": 7.5}, low)
		hatch(c + Vector3(-cn.x * 0.5, 0, cn.z * 2.6), 1.0, steel, plate)
	for d: Vector3 in [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0)]:
		hatch(d * (POD_DIST + 1.5) + d.cross(Vector3.UP) * 3.5, 1.1, steel, plate)


## A hull frame: deep web with a flange, rivets and (sometimes) a caged lamp.
func rib_hull(p: Vector3, n: Vector3, u: Vector3, y: float, top: float, rb: Dictionary) -> void:
	var w: float = rb.w
	var d: float = rb.d
	var h := top - y
	var b := Vector3(p.x, y, p.z)
	blk(rb.mat, b + Vector3.UP * (h / 2.0) + n * (d * 0.45), w * 0.35, h, d * 0.9, u, n)       # web
	blk(rb.mat, b + Vector3.UP * (h / 2.0) + n * (d * 0.95), w, h, d * 0.12, u, n)            # flange
	blk(rb.mat, b + Vector3.UP * (h / 2.0) + n * 0.02, w * 1.4, h, 0.04, u, n)                # base plate
	# a knee bracket at the top, where the frame meets the ceiling
	var kb := Basis(u * (w * 0.3), Vector3.UP * 0.6, n * 0.6).rotated(u, 0.785)
	blk_basis(rb.mat, b + Vector3.UP * (h - 0.25) + n * (d + 0.05), kb)
	var k := int(h / 0.45)
	for i in k:
		for sgn: float in [-1.0, 1.0]:
			var rp := b + Vector3.UP * (0.25 + i * 0.45) + n * (d * 1.02) + u * sgn * (w * 0.32)
			blk(rb.rivet, rp, 0.05, 0.05, 0.03, u, n)
	if rb.has("lamp") and rng.randf() < 0.3 and h > 3.0:
		_cage_lamp(b + Vector3.UP * 2.6 + n * (d + 0.12), rb.lamp, rb.mat)


## A small caged bulkhead lamp.
func _cage_lamp(p: Vector3, glow: Material, cage: Material) -> void:
	blk(glow, p, 0.16, 0.12, 0.16)
	for k in 4:
		var a := k * TAU / 4.0
		var o := Vector3(cos(a), 0, sin(a)) * 0.1
		tube(cage, p + o - Vector3.UP * 0.08, p + o + Vector3.UP * 0.08, 0.012)
	blk(cage, p + Vector3.UP * 0.09, 0.24, 0.03, 0.24)


func _hub_extras(steel: Material, trim: Material, teal: Material, warm: Material) -> void:
	# girder ring along the top of the walls, under the glass band
	for s: float in [-1.0, 1.0]:
		ibeam(steel, Vector3(-9.6, 5.1, s * 9.45), Vector3(9.6, 5.1, s * 9.45), 0.45, 0.4)
		ibeam(steel, Vector3(s * 9.45, 5.1, -9.2), Vector3(s * 9.45, 5.1, 9.2), 0.45, 0.4)
	# mullions in the glass band
	for s: float in [-1.0, 1.0]:
		for t in range(-8, 9, 4):
			blk(steel, Vector3(t, 6.25, s * 9.85), 0.25, 2.5, 0.3)
			blk(steel, Vector3(s * 9.85, 6.25, t), 0.3, 2.5, 0.25)
	# roof trusses from the corners and mid-walls up to a ring round the dome
	var ring := 4.4
	for k in 8:
		var a := k * TAU / 8.0
		var outer := Vector3(cos(a), 0, sin(a))
		var o: Vector3 = outer * (9.3 / maxf(absf(outer.x), absf(outer.z)))
		ibeam(steel, Vector3(o.x, 8.45, o.z), Vector3(outer.x * ring, 8.75, outer.z * ring), 0.35, 0.25)
		tube(trim, Vector3(o.x, 7.6, o.z) * 1.0, Vector3(outer.x * (ring + 2.0), 8.55, outer.z * (ring + 2.0)), 0.05)
	for k in 16:
		var a0 := k * TAU / 16.0
		var a1 := (k + 1) * TAU / 16.0
		tube(steel, Vector3(cos(a0) * ring, 8.8, sin(a0) * ring), Vector3(cos(a1) * ring, 8.8, sin(a1) * ring), 0.12)
		if k % 2 == 0:
			blk(teal, Vector3(cos(a0) * (ring - 0.05), 8.62, sin(a0) * (ring - 0.05)), 0.3, 0.05, 0.12, Vector3(-sin(a0), 0, cos(a0)), Vector3(cos(a0), 0, sin(a0)))
	# the bridge gets a lit strip under its edges
	for z: float in [-1.02, 1.02]:
		blk(warm, Vector3(0, -0.42, z), PIT * 2 - 0.2, 0.03, 0.03)
	# catwalk undersides: stiffeners every 2 m
	for s: float in [-1.0, 1.0]:
		for x in range(-8, 9, 2):
			blk(steel, Vector3(x, 3.18, s * 8.8), 0.12, 0.24, 1.7)
