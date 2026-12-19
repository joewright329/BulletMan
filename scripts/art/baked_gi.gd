extends Node
## Baked bounce light (next-round upgrade 1, Joe approved 2026-12-19). Once a map has
## finished building, a VoxelGI volume over the play space is baked from the map's own
## geometry and lights: light bounces off floors and walls, rooms pick up the colour of their
## surfaces, and corners and the undersides of things darken softly. Baked once on load (no
## files, so the download doesn't grow), High graphics only; looks only.

const Gfx := preload("res://scripts/gfx.gd")

var centre := Vector3.ZERO
var size := Vector3(60, 12, 60)
var energy := 1.0
var gi: VoxelGI


static func attach(map: Node3D, centre_: Vector3, size_: Vector3, energy_ := 1.0) -> void:
	var b: Node = load("res://scripts/art/baked_gi.gd").new()
	b.name = "BakedGI"
	b.centre = centre_
	b.size = size_
	b.energy = energy_
	map.add_child(b)


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var forced := OS.get_cmdline_user_args().has("--bake-gi")
	if OS.get_cmdline_user_args().has("--no-bake-gi"):
		return
	if not forced and Gfx.level != "high":
		return
	for i in 8:   # after the map, its props and the trim kit are all down
		await get_tree().physics_frame
	var map := get_parent() as Node3D
	gi = VoxelGI.new()
	gi.name = "BounceLight"
	gi.size = size
	gi.subdiv = VoxelGI.SUBDIV_128
	var data := VoxelGIData.new()
	gi.data = data
	map.add_child(gi)
	gi.global_position = centre
	var t := Time.get_ticks_msec()
	gi.bake(map)
	# the bounce light takes over from the flat ambient fill, so rooms keep their contrast
	for we in map.find_children("*", "WorldEnvironment", true, false):
		var env := (we as WorldEnvironment).environment
		if env:
			env.ambient_light_energy *= 0.45
			env.ssil_intensity *= 0.6
		break
	if gi.data:
		gi.data.energy = energy * 0.75
		gi.data.propagation = 0.7
		gi.data.bias = 1.5
		gi.data.normal_bias = 0.5
	print("BAKED_GI %s ms=%d" % [map.name, Time.get_ticks_msec() - t])
