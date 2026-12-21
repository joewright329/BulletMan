extends Node
## Dev helper (story props, 2026-12-21): a picture of each map's story scene and its
## moving set piece. Finds an open spot 5 to 9 m from the scene with a clear view,
## prints the camera (eye, target) so the same shot can be taken on an older build
## with tools/look_test.tscn --view=..., and saves the picture.
## xvfb-run -a godot --path . --rendering-driver vulkan --resolution 960x540 res://tools/story_shots.tscn -- --map=desert --out=/tmp/story

const Maps := preload("res://scripts/maps.gd")

## Where to watch each moving set piece from (inside the map) and when (seconds into
## its cycle, so it is in view).
const WATCH := {
	"space": [Vector3(0, 1.7, -19.5), 40.0],
	"underwater": [Vector3(0, 11.2, 0), 18.0],
	"beach": [Vector3(0, 2.4, 14.0), 4.5],
}


func _ready() -> void:
	var out := "/tmp/story"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	var id := Maps.chosen()
	var map: Node3D = Maps.build(id)
	map.set("phases", [])
	add_child(map)
	await get_tree().create_timer(2.5).timeout
	var cam := Camera3D.new()
	cam.fov = 70
	add_child(cam)
	cam.current = true
	var space := map.get_world_3d().direct_space_state
	var sp := map.get_node_or_null("StoryProps")
	var focus: Array = sp.get("focus") if sp else []
	var k := 0
	for f: Vector3 in focus:
		var eye := _view_spot(space, f)
		if eye == Vector3.INF:
			print("SHOT %s %d no view" % [id, k])
			continue
		await _shot(cam, eye, f, "%s/%s_story_%d.png" % [out, id, k])
		print("SHOT %s %d --view=%.1f,%.1f,%.1f,%.1f,%.1f,%.1f" % [id, k, eye.x, eye.y, eye.z, f.x, f.y, f.z])
		k += 1
	var pieces := map.get_node_or_null("SetPieces")
	if pieces and WATCH.has(id):
		pieces.set("_t", WATCH[id][1])
		await get_tree().process_frame
		var target := Vector3.ZERO
		for c in pieces.get_children():
			if c is Node3D and (c as Node3D).visible and c.name != "@Node3D":
				target = (c as Node3D).global_position
				break
		if target != Vector3.ZERO:
			pieces.set_process(false)
			await _shot(cam, WATCH[id][0], target, "%s/%s_setpiece.png" % [out, id])
			# and from close by, outside, to see the piece itself
			await _shot(cam, target + (WATCH[id][0] - target).normalized() * 18.0 + Vector3(0, 3, 0), target, "%s/%s_setpiece_close.png" % [out, id])
			print("SHOT %s setpiece --view=%.1f,%.1f,%.1f,%.1f,%.1f,%.1f" % [id, WATCH[id][0].x, WATCH[id][0].y, WATCH[id][0].z, target.x, target.y, target.z])
	get_tree().quit()


func _shot(cam: Camera3D, eye: Vector3, at: Vector3, path: String) -> void:
	cam.look_at_from_position(eye, at)
	for i in 12:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(path)


## A standing eye 5 to 9 m away, on open floor, that sees the spot.
func _view_spot(space: PhysicsDirectSpaceState3D, p: Vector3) -> Vector3:
	for dist: float in [7.0, 5.5, 9.0, 4.0]:
		for k in 16:
			var d := Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 16.0)
			var probe := p + d * dist + Vector3(0, 3.0, 0)
			var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(probe, probe - Vector3(0, 6.0, 0), 1))
			if down.is_empty() or (down.normal as Vector3).y < 0.8:
				continue
			var eye: Vector3 = down.position + Vector3(0, 1.8, 0)
			var head := space.intersect_ray(PhysicsRayQueryParameters3D.create(down.position + Vector3(0, 0.2, 0), eye + Vector3(0, 0.3, 0), 1))
			if not head.is_empty():
				continue
			var los := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, p, 1))
			if los.is_empty() or (los.position as Vector3).distance_to(p) < 1.0:
				return eye
	return Vector3.INF
