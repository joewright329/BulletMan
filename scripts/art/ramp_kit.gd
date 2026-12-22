extends Node
## Side beams, lips and treads for ramps, ledges and walkway edges.
## Looks only: adds no collision, so it is skipped on servers. --no-ramp-kit turns it off for "before" shots.

var map_id := ""


static func attach(map: Node3D, id: String) -> void:
	if DisplayServer.get_name() == "headless" or OS.get_cmdline_user_args().has("--no-ramp-kit"):
		return
	var n: Node = load("res://scripts/art/ramp_kit.gd").new()
	n.name = "RampKit"
	n.map_id = id
	map.add_child(n)


func _ready() -> void:
	pass
