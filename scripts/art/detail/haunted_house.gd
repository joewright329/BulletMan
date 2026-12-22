extends Node
## Small visual fixes that belong to this map only (haunted_house).
## Looks only: adds no collision, so it is skipped on servers. --no-detail turns it off for "before" shots.


static func attach(map: Node3D) -> void:
	if DisplayServer.get_name() == "headless" or OS.get_cmdline_user_args().has("--no-detail"):
		return
	var n: Node = load("res://scripts/art/detail/haunted_house.gd").new()
	n.name = "MapDetail"
	map.add_child(n)


func _ready() -> void:
	pass
