extends Node
## Testing: how a joiner sees everyone else. On a client in a match, every few seconds a
## camera stands beside another player (drawn from network snapshots) and saves a
## picture, and prints PUPPET lines: name, grounded pose, height of the feet over the floor.
##   godot --path . --rendering-driver opengl3 -- --join=127.0.0.1:24680 --bot --puppet-cam=/tmp/pc

var out := "/tmp/puppet_cam"
var every := 3.0
var _n := 0
var _cam: Camera3D


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	_loop.call_deferred()


func _loop() -> void:
	while is_inside_tree():
		await get_tree().create_timer(every).timeout
		var me := multiplayer.get_unique_id()
		var others := get_tree().get_nodes_in_group("players").filter(
			func(p: Node) -> bool: return p.peer_id != me and p.alive and p.is_inside_tree())
		if others.is_empty():
			continue
		var p: Node3D = others[_n % others.size()]
		_n += 1
		var from := p.global_position + Vector3.UP * 0.3
		var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 20.0, 1, [p.get_rid()])
		var hit := p.get_world_3d().direct_space_state.intersect_ray(q)
		var gap: float = p.global_position.y - (hit["position"] as Vector3).y if hit else -1.0
		var grounded: bool = p.looks_grounded() if p.has_method("looks_grounded") else p.is_on_floor()
		print("PUPPET %s grounded=%s feet_over_floor=%.2f" % [p.name, grounded, gap])
		if DisplayServer.get_name() == "headless":
			continue
		if _cam == null:
			_cam = Camera3D.new()
			get_tree().current_scene.add_child(_cam)
		var side := p.global_basis.x * 3.2 + Vector3.UP * 0.9
		_cam.global_position = p.global_position + side
		_cam.look_at(p.global_position + Vector3.UP * 0.8)
		_cam.current = true
		for i in 3:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("%s/puppet_%02d.jpg" % [out, _n], 0.85)
		_cam.current = false
