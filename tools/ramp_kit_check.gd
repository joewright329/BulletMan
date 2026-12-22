extends Node
## Dev check: what the ramp kit (scripts/art/ramp_kit.gd) finds on every map, headless.
##   godot --headless --path . res://tools/ramp_kit_check.tscn -- --ramps [--map=mine]
## Prints one RAMPKIT line per map. A map where it finds nothing is a FAIL.

const Maps := preload("res://scripts/maps.gd")


func _ready() -> void:
	var one := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--map="):
			one = a.substr(6)
	var bad := 0
	for id in Maps.MAPS:
		if one != "" and id != one:
			continue
		var map: Node3D = Maps.build(id)
		add_child(map)
		var kit: Node = map.get_node_or_null("RampKit")
		for i in 60:
			await get_tree().physics_frame
			if kit == null or kit.done:
				break
		if kit == null or not kit.done or kit.found.ramps + kit.found.stairs + kit.found.decks == 0:
			bad += 1
			print("RAMPKIT %s NOTHING FOUND" % id)
		else:
			print("RAMPKIT %s %s tris=%d" % [id, kit.found, kit.tris])
		map.queue_free()
		await get_tree().process_frame
	print("RAMPKIT CHECK %s" % ("PASS" if bad == 0 else "FAIL"))
	get_tree().quit(1 if bad else 0)
