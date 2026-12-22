extends Node
## Pictures on blank monitors and housings round bare glow strips.
## Looks only: adds no collision, so it is skipped on servers. --no-screens turns it off for "before" shots.

var map_id := ""


static func attach(map: Node3D, id: String) -> void:
	if DisplayServer.get_name() == "headless" or OS.get_cmdline_user_args().has("--no-screens"):
		return
	var n: Node = load("res://scripts/art/screens.gd").new()
	n.name = "Screens"
	n.map_id = id
	map.add_child(n)


func _ready() -> void:
	pass
