extends Node
## Immersion round (2026-12-21): more than one colour of light on maps that were
## lit all one way (all amber, all orange or all blue).
## - Deep Shaft: every third lantern becomes a cool white work lamp.
## - Foundry: molten orange glow that breathes at the furnaces and ladle, and grey
##   daylight falling from the roof.
## - Server Farm: small amber and green status glows on the racks, so the blue hall
##   has warm points in it.
## - Jungle Temple: soft fill along the river ravine, which was nearly black.
## - Orbital Station: cool fill in the four dark corners.
## Lights have no shadows and short ranges. Looks only. Skipped headless; --no-accents
## for before shots.

const STYLE := {
	"mine": {"recolour": {"every": 3, "color": Color(0.78, 0.9, 1.0), "energy": 1.15}},
	"steel_mill": {
		"props": [["furnace", Color(1.0, 0.42, 0.12), 4.0, 12.0, true], ["lm_foundry_ladle", Color(1.0, 0.45, 0.1), 5.0, 16.0, true],
			["mould", Color(1.0, 0.5, 0.15), 1.2, 5.0, true]],
		# daylight from the end-wall windows and the roof light (graphics swarm: they sat outside the walls)
		"fills": [[Vector3(-22.5, 9.2, 4), Color(0.68, 0.80, 1.0), 2.0, 20.0], [Vector3(22.5, 9.2, -3), Color(0.68, 0.80, 1.0), 2.0, 20.0],
			[Vector3(-8, 10.4, 9), Color(0.72, 0.83, 1.0), 1.3, 18.0], [Vector3(8, 10.4, -9), Color(0.72, 0.83, 1.0), 1.3, 18.0]],
	},
	"data_centre": {   # warm service light in the wings, cool pools at the rack aisle mouths (same 16 lamps as before)
		"fills": [[Vector3(28.6, 3.0, 4.5), Color(1.0, 0.66, 0.32), 1.5, 7.5], [Vector3(28.6, 3.0, 15.6), Color(1.0, 0.66, 0.32), 1.5, 7.5],
			[Vector3(21.2, 3.0, 11.5), Color(1.0, 0.68, 0.36), 1.2, 7.0], [Vector3(24.5, 2.8, -13.0), Color(1.0, 0.66, 0.32), 1.6, 8.0],
			[Vector3(-28.8, 3.2, -9.0), Color(1.0, 0.68, 0.36), 1.3, 7.5], [Vector3(-28.8, 3.2, 11.5), Color(1.0, 0.68, 0.36), 1.3, 7.5],
			[Vector3(-21.2, 3.2, -7.5), Color(1.0, 0.68, 0.36), 1.1, 7.0], [Vector3(-21.2, 3.2, 8.0), Color(1.0, 0.68, 0.36), 1.1, 7.0],
			[Vector3(28.4, 5.6, -13.0), Color(0.35, 0.75, 1.0), 1.3, 7.0],
			[Vector3(-5.25, 1.8, -7.0), Color(0.3, 0.8, 1.0), 0.9, 5.5], [Vector3(5.25, 1.8, -7.0), Color(0.3, 0.8, 1.0), 0.9, 5.5],
			[Vector3(-5.25, 1.8, 7.0), Color(0.3, 0.8, 1.0), 0.9, 5.5], [Vector3(5.25, 1.8, 7.0), Color(0.3, 0.8, 1.0), 0.9, 5.5],
			[Vector3(-12.0, 2.6, 17.5), Color(0.75, 0.88, 1.0), 1.0, 8.0], [Vector3(12.0, 2.6, 17.5), Color(0.75, 0.88, 1.0), 1.0, 8.0],
			[Vector3(0.0, 2.6, -17.5), Color(0.75, 0.88, 1.0), 1.0, 9.0]],
	},
	"rainforest": {
		"fills": [[Vector3(31, 1.6, -18), Color(0.85, 0.95, 0.7), 0.9, 11.0], [Vector3(31, 1.6, 0), Color(0.85, 0.95, 0.7), 0.9, 11.0],
			[Vector3(31, 1.6, 18), Color(0.85, 0.95, 0.7), 0.9, 11.0]],
	},
	"space": {
		"fills": [[Vector3(-36, 3.5, -22), Color(0.6, 0.75, 1.0), 0.9, 12.0], [Vector3(36, 3.5, -22), Color(0.6, 0.75, 1.0), 0.9, 12.0],
			[Vector3(-36, 3.5, 22), Color(0.6, 0.75, 1.0), 0.9, 12.0], [Vector3(36, 3.5, 22), Color(0.6, 0.75, 1.0), 0.9, 12.0]],
	},
}
const MAX_PROP_LIGHTS := 16

var _breathing: Array[OmniLight3D] = []
var _base: Array[float] = []
var _t := 0.0


static func attach(map: Node3D, id: String) -> void:
	if not STYLE.has(id) or DisplayServer.get_name() == "headless" or "--no-accents" in OS.get_cmdline_user_args():
		return
	var n := new()
	n.name = "LightAccents"
	n.set_meta("map_id", id)
	map.add_child(n)


func _ready() -> void:
	set_process(false)
	# Props and lamps are placed while the map builds: wait a moment.
	await get_tree().create_timer(1.0).timeout
	if not is_inside_tree():
		return
	var map := get_parent() as Node3D
	var st: Dictionary = STYLE[str(get_meta("map_id"))]
	var made := 0
	if st.has("recolour"):
		var rc: Dictionary = st.recolour
		var i := 0
		for node in map.find_children("*", "OmniLight3D", true, false):
			var l := node as OmniLight3D
			if l.light_color.r > l.light_color.b * 1.3:   # warm lamps only
				i += 1
				if i % int(rc.every) == 0:
					l.light_color = rc.color
					l.light_energy *= float(rc.energy)
					made += 1
	for f in st.get("fills", []):
		_light(map, f[0], f[1], f[2], f[3], false)
		made += 1
	var count := {}
	for node in map.find_children("*", "Node3D", true, false):
		if made >= MAX_PROP_LIGHTS + st.get("fills", []).size() or not node.has_meta("prop"):
			continue
		var pname := str(node.get_meta("prop"))
		for p in st.get("props", []):
			if not pname.contains(str(p[0])):
				continue
			count[p] = int(count.get(p, 0)) + 1
			var every: int = p[5] if p.size() > 5 else 1
			if int(count[p]) % every != 0:
				continue
			var at: Vector3 = (node as Node3D).global_position + Vector3(0, 1.2, 0)
			_light(map, at, p[1], p[2], p[3], p[4])
			made += 1
			break
	if OS.get_environment("LIGHT_DEBUG") == "1":
		print("ACCENTS %s lights=%d" % [get_meta("map_id"), made])
	set_process(not _breathing.is_empty())


func _light(map: Node3D, at: Vector3, col: Color, energy: float, range_: float, breathe: bool) -> void:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = range_
	l.omni_attenuation = 1.4
	l.shadow_enabled = false
	l.light_specular = 0.1   # colour on what is near it, not a bright dot on the floor
	map.add_child(l)
	l.global_position = at
	if breathe:
		_breathing.append(l)
		_base.append(energy)


## Molten glow rises and falls slowly, each at its own pace.
func _process(delta: float) -> void:
	_t += delta
	for i in _breathing.size():
		var l := _breathing[i]
		if is_instance_valid(l):
			l.light_energy = _base[i] * (0.82 + 0.12 * sin(_t * (0.9 + 0.13 * i) + i * 1.7) + 0.06 * sin(_t * 5.3 + i))
