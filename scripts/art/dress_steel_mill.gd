extends "res://scripts/art/interior_kit.gd"
## Foundry interiors (free map list item 1): steel I-beam columns up the brick walls
## carrying the crane rails, knee braces and edge girders under the catwalks, lattice
## roof trusses, an exhaust duct and big pipe runs high on the walls, cable trays,
## electrical cabinets, wheel valves and control panels, heavy hazard door frames on
## the south doors, hanging lamp shades and drain plates. Looks only (see interior_kit.gd).

const HX := 25.0
const HZ := 15.0
const HH := 12.0
const CW := 5.0
const CH_X := 8.0


func dress() -> void:
	var steel := surf("steel_mill", "plate", 1.6, {"grime": 0.5, "tint": Color(0.72, 0.75, 0.8)})
	var dark := surf("steel_mill", "plate", 2.0, {"grime": 0.5, "tint": Color(0.45, 0.47, 0.5)})
	var galv := surf("trim", "tr_galv", 0.9, {"grime": 0.6, "tint": Color(0.6, 0.63, 0.68)})
	var concrete := surf("steel_mill", "mill_floor", 3.0, {"grime": 0.7, "tint": Color(0.8, 0.8, 0.82)})
	var paint := surf("steel_mill", "plate", 2.0, {"grime": 0.5, "tint": Color(0.86, 1.02, 1.14)})   # painted column steel
	var hazard := surf("steel_mill", "hazard", 1.0, {"grime": 0.3})
	var amber := lit(Color(1.0, 0.6, 0.2), 2.5)
	var red := lit(Color(1.0, 0.15, 0.05), 2.2)
	var green := lit(Color(0.4, 1.0, 0.4), 1.8)
	var bulb := lit(Color(1.0, 0.82, 0.55), 5.0)
	var screen := lit(Color(0.95, 0.65, 0.3), 0.9)
	var rubber := flat(Color(0.05, 0.05, 0.05), 0.75, 0.0)
	var st := {
		"bands": [[0.0, 0.55, 0.1, concrete]],
		"rib": {"every": 5.0, "w": 0.6, "d": 0.5, "mat": paint, "fn": "rib_column", "brace": paint, "cap": dark},
		"cables": {"count": 4, "r": 0.045, "mat": rubber, "clamp": galv, "at": 3.7},
		"frame": {"w": 0.6, "d": 0.36, "mat": hazard, "chamfer": true, "head": 0.6, "sill": steel},
		"items": [
			{"fn": "junction", "chance": 0.55, "w": 0.8, "h": 1.2, "d": 0.32, "y": 0.8, "mat": galv, "dark": dark, "lamp": red, "conduit": 1.6},
			{"fn": "valve", "chance": 0.45, "w": 0.6, "h": 0.5, "d": 0.32, "y": 1.3, "mat": steel, "wheel": hazard, "r": 0.25},
			{"fn": "console", "chance": 0.35, "w": 1.4, "h": 1.0, "d": 0.45, "y": 0.0, "mat": dark, "screen": screen, "buttons": [green, red, amber], "floor": true},
			{"fn": "vent", "chance": 0.3, "w": 1.1, "h": 0.8, "d": 0.08, "y": 2.3, "mat": galv, "dark": rubber},
		],
	}
	room({"rect": Rect2(-HX + 0.3, -HZ + 0.3, HX * 2 - 0.6, HZ * 2 - 0.6), "y": 0.0, "top": HH - 2.3, "ceiling": false}, st)
	_trusses(paint, dark)
	_catwalk_frames(steel, dark)
	_high_runs(steel, galv, dark)
	_lamps(dark, bulb, galv)
	# drain plates and access hatches in the lanes
	for p: Vector3 in [Vector3(-20, 0, -4), Vector3(19, 0, 4.5), Vector3(-3, 0, 10), Vector3(3.5, 0, -12), Vector3(-15, 0, 12), Vector3(14, 0, -12.5)]:
		hatch(p, 1.2, steel, dark)


## Wall column: an I-beam from the floor to the crane rail, a bracket under the rail,
## and a knee brace out to the catwalk edge.
func rib_column(p: Vector3, n: Vector3, u: Vector3, y: float, top: float, rb: Dictionary) -> void:
	var w: float = rb.w
	var d: float = rb.d
	var base := Vector3(p.x, y, p.z)
	icolumn(rb.mat, base, top, n, u, w, d)
	blk(rb.cap, base + Vector3.UP * 0.2 + n * (d / 2.0), w + 0.2, 0.4, d + 0.15, u, n)     # base shoe
	# rail bracket (corbel) at the top
	var cb := Basis(u * (w * 0.9), Vector3.UP * 0.8, n * 0.8).rotated(u, -0.6)
	blk_basis(rb.mat, base + Vector3.UP * (top - y - 0.35) + n * (d + 0.25), cb)
	blk(rb.cap, base + Vector3.UP * (top - y + 0.05) + n * (d * 0.5 + 0.2), w + 0.1, 0.12, d + 0.5, u, n)
	# knee brace up to the underside of the catwalk (2.5 m deep, bottom at CW - 0.3)
	if y < 0.5:
		var a := base + Vector3.UP * (CW - 2.0) + n * d
		var b := base + Vector3.UP * (CW - 0.36) + n * 2.35
		var dir := (b - a)
		var l := dir.length()
		var bs := Basis(u * 0.12, dir.normalized() * l, dir.normalized().cross(u).normalized() * 0.18)
		blk_basis(rb.brace, (a + b) / 2.0, bs)


## Turns the plain roof trusses into lattice trusses: a bottom chord, verticals and diagonals.
func _trusses(steel: Material, dark: Material) -> void:
	var top_y := HH - 1.0
	var bot_y := HH - 2.6
	for x in range(-20, 21, 8):
		var z0 := -HZ + 1.6
		var z1 := HZ - 1.6
		ibeam(steel, Vector3(x, bot_y, z0), Vector3(x, bot_y, z1), 0.3, 0.25)
		var n := 8
		for i in n + 1:
			var z := lerpf(z0, z1, float(i) / n)
			tube(steel, Vector3(x, bot_y, z), Vector3(x, top_y, z), 0.05)
			if i < n:
				var zn := lerpf(z0, z1, float(i + 1) / n)
				if i % 2 == 0:
					tube(steel, Vector3(x, bot_y, z), Vector3(x, top_y, zn), 0.045)
				else:
					tube(steel, Vector3(x, top_y, z), Vector3(x, bot_y, zn), 0.045)
		for z: float in [z0, z1]:   # gusset plates where truss meets wall
			blk(dark, Vector3(x, (top_y + bot_y) / 2.0, z - signf(z) * 0.1), 0.06, top_y - bot_y + 0.4, 0.8)
	# purlins along the hall between trusses
	for z: float in [-10.0, -5.0, 5.0, 10.0]:
		blk(steel, Vector3(0, HH - 0.25, z), HX * 2 - 0.8, 0.22, 0.14)


## Under every catwalk: an edge girder and cross stiffeners.
func _catwalk_frames(steel: Material, dark: Material) -> void:
	var y := CW - 0.3 - 0.2
	# north and south runs (edges 2.6 m off the wall)
	for s: float in [-1.0, 1.0]:
		var ez: float = s * (HZ - 2.6)
		blk(steel, Vector3(0, y, ez), HX * 2 - 0.8, 0.4, 0.14)
		for x in range(-24, 25, 2):
			blk(dark, Vector3(x, y + 0.05, s * (HZ - 1.4)), 0.1, 0.3, 2.4)
	# east and west runs
	for s: float in [-1.0, 1.0]:
		var ex: float = s * (HX - 2.8)
		blk(steel, Vector3(ex, y, 0), 0.14, 0.4, HZ * 2 - 0.8)
		for z in range(-14, 15, 2):
			blk(dark, Vector3(s * (HX - 1.55), y + 0.05, z), 2.4, 0.3, 0.1)
	# the middle bridge to the pulpit
	for s: float in [-1.0, 1.0]:
		blk(steel, Vector3(s * 1.08, y, -4.0), 0.12, 0.4, 17.0)
	for z in range(-12, 4, 2):
		blk(dark, Vector3(0, y + 0.05, z), 2.1, 0.3, 0.1)
	# the pulpit's underside: a frame and a lamp
	blk(steel, Vector3(0, CW - 0.55, 6.0), 4.8, 0.3, 0.15)
	blk(steel, Vector3(0, CW - 0.55, 4.1), 4.8, 0.3, 0.15)


## Big pipes and an exhaust duct high on the north and south walls, over the catwalks.
func _high_runs(steel: Material, galv: Material, dark: Material) -> void:
	# exhaust duct from the furnace stack along the north wall
	var dz := -HZ + 0.9
	var dy := 8.6
	blk(galv, Vector3(-19.0, 10.0, -8.2), 1.2, 1.0, 3.4)                     # take-off from the stack
	blk(galv, Vector3(-19.0, dy + 0.4, dz + 1.9), 1.2, 2.2, 1.0)
	blk(galv, Vector3(2.0, dy, dz), 42.0, 1.0, 1.0)
	for x in range(-18, 23, 4):
		blk(steel, Vector3(x, dy, dz), 0.12, 1.15, 1.12)                         # flanges
		blk(dark, Vector3(x, dy - 0.6, dz + 0.1), 0.1, 0.1, 0.9)                 # hangers
	# a rack of three pipes on the south wall, above the doors
	for k in 3:
		var py := 7.4 + k * 0.42
		var pz := HZ - 0.55 - (k % 2) * 0.1
		tube(steel if k != 1 else galv, Vector3(-HX + 0.6, py, pz), Vector3(HX - 0.6, py, pz), 0.16 - k * 0.02)
	for x in range(-22, 23, 4):
		blk(dark, Vector3(x, 7.8, HZ - 0.5), 0.1, 1.3, 0.5)
	# down-pipes on the east wall into the floor
	for z: float in [-9.0, 9.0]:
		pipe(steel, [Vector3(HX - 0.5, 0.0, z), Vector3(HX - 0.5, 8.0, z), Vector3(HX - 0.5, 8.0, HZ - 0.6)], 0.12, galv)


## Industrial shades on the work lamps, hung from the trusses on chains.
func _lamps(dark: Material, bulb: Material, galv: Material) -> void:
	for x: float in [-16.0, 0.0, 16.0]:
		for z: float in [-6.0, 6.0]:
			var p := Vector3(x, HH - 3.2, z)
			tube(dark, p + Vector3.UP * 0.1, p + Vector3.UP * 2.0, 0.015)
			tube(galv, p, p + Vector3.UP * 0.18, 0.08)
			cone(galv, p - Vector3.UP * 0.4, 0.12, 0.6, 0.55)
			blk(bulb, p - Vector3.UP * 0.45, 0.3, 0.12, 0.3)
