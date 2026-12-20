extends Node
## Action camera for playtest matches: films a real bot match and saves screenshots of
## the action as it happens (kills, melees, headshots, explosions, barrels, shield breaks).
## Two kinds of shot, swapped as the fights move:
##   first person   the --bot host's own view with the real HUD, when it is fighting
##   over the shoulder   a camera just behind a fill bot that is fighting, looking at its target
## xvfb-run -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 -- \
##   --host --bot --bot-fill --fill-to=4 --lobby-wait=1 --kills=0 --bot-time=200 --map=desert \
##   --action-cam=/tmp/action
## Env: ACTION_MAX=shots per match (24), ACTION_GAP=seconds between shots (3).
## ACTION_LAZY=1 draws frames only when a shot is taken (run with --fixed-fps 60): with
## software rendering the match then plays at full speed between shots.

var out := ""
var main: Node
var cam := Camera3D.new()
var subject: Node3D = null      # the fighter we are watching
var mode := "fp"                # "fp" = the host's own eyes, "ots" = over a fill bot's shoulder
var shots := 0
var max_shots := 24
var gap := 3.0
var _last_shot := -99.0
var _switch_t := 0.0
var _pending: Array = []        # [time_left, label]
var _melee_at: Dictionary = {}  # peer -> time of their last swing
var _now := 0.0
var map_id := ""
var lazy := false
var _shield_shots := 0


func _ready() -> void:
	main = get_parent()
	max_shots = int(OS.get_environment("ACTION_MAX")) if OS.has_environment("ACTION_MAX") else 24
	gap = float(OS.get_environment("ACTION_GAP")) if OS.has_environment("ACTION_GAP") else 3.0
	DirAccess.make_dir_recursive_absolute(out)
	lazy = OS.get_environment("ACTION_LAZY") == "1"
	if lazy:
		RenderingServer.render_loop_enabled = false
	cam.fov = 70.0
	cam.near = 0.05
	add_child(cam)
	Net.player_died.connect(_on_died)
	Net.explosion.connect(_on_boom)
	Net.melee_swung.connect(func(id: int) -> void: _melee_at[id] = _now)
	Net.kill_detail.connect(func(_victim: int, how: String) -> void:
		if mode == "fp":
			_shoot_soon(0.05, "fp-" + (how if how != "" else "kill")))
	Net.shield_broken.connect(func(id: int) -> void:
		if subject and is_instance_valid(subject) and _target_of(subject) and _target_of(subject).get("peer_id") == id:
			_shoot_soon(0.0, "shield-break"))


var _equip_seen := {}
func _process(delta: float) -> void:
	_now += delta
	# Equipment set down where the camera can see it (bubble shields, drainers, flares...).
	for e in get_tree().get_nodes_in_group("equipment_live"):
		if _equip_seen.has(e.name):
			continue
		_equip_seen[e.name] = true
		var c := get_viewport().get_camera_3d()
		if c and e.global_position.distance_to(c.global_position) < 30.0 \
				and (e.global_position - c.global_position).normalized().dot(-c.global_transform.basis.z) > 0.4:
			_shoot_soon(0.15 if e.kind == "flare" else 0.6, "equip-" + str(e.kind))
			_shoot_soon(1.6, "equip-" + str(e.kind) + "-after")
	if OS.get_environment("ACTION_NO_FILM") == "1":   # the film finish hid see-through things (fix pending)
		for f in get_tree().root.find_children("FilmFx", "", true, false):
			f.configure({})
	if map_id == "":
		map_id = str(Net.settings.get("map", ""))
	_switch_t -= delta
	if _switch_t <= 0.0 or subject == null or not is_instance_valid(subject) or not subject.alive:
		_pick_subject()
	_place_camera(delta)
	for i in range(_pending.size() - 1, -1, -1):
		_pending[i][0] -= delta
		if _pending[i][0] <= 0.0:
			var label: String = _pending[i][1]
			_pending.remove_at(i)
			_save(label)


func _players() -> Array:
	return get_tree().get_nodes_in_group("players")


func _host() -> Node:
	for p in _players():
		if p.peer_id == multiplayer.get_unique_id():
			return p
	return null


func _target_of(p: Node) -> Node3D:
	var b: Node = p.get("bot")
	if b == null:
		return null
	var t = b.get("_target")
	return t if t is Node3D and is_instance_valid(t) and t.alive else null


## Prefer whoever is fighting right now; the host's own view a third of the time.
func _pick_subject() -> void:
	_switch_t = 2.5
	var fighting: Array = []
	for p in _players():
		if p.alive and _target_of(p):
			fighting.append(p)
	var host := _host()
	if host and host in fighting and (randf() < 0.4 or fighting.size() == 1):
		_set_mode("fp", host)
		return
	fighting.erase(host)
	if not fighting.is_empty():
		_set_mode("ots", fighting.pick_random())
	elif host and host.alive:
		_set_mode("fp", host)


func _set_mode(m: String, who: Node3D) -> void:
	subject = who
	mode = m
	var host := _host()
	if m == "fp":
		if host and host.camera:
			host.camera.current = true
		if host and host.hud:
			host.hud.visible = true
	else:
		cam.current = true
		if host and host.hud:
			host.hud.visible = false


func _place_camera(delta: float) -> void:
	if mode != "ots" or subject == null or not is_instance_valid(subject):
		return
	var t := _target_of(subject)
	var head: Vector3 = subject.head.global_position
	var look_at_pos: Vector3 = (t.global_position + Vector3.UP * 1.2) if t else head - subject.global_transform.basis.z * 10.0
	var fwd := (look_at_pos - head)
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.01 else -subject.global_transform.basis.z
	var right := fwd.cross(Vector3.UP).normalized()
	var want := head - fwd * 2.4 + right * 0.8 + Vector3.UP * 0.35
	# Don't put the camera inside a wall.
	var space := subject.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(head, want, 1)
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		want = head.lerp(hit["position"], 0.8)
	cam.global_position = cam.global_position.lerp(want, minf(1.0, delta * 8.0)) if cam.global_position.distance_to(want) < 6.0 else want
	if cam.global_position.distance_to(look_at_pos) > 0.5:
		cam.look_at(look_at_pos, Vector3.UP)


func _on_died(id: int) -> void:
	if subject == null or not is_instance_valid(subject):
		return
	var t := _target_of(subject)
	var victim: Node = Net.player_node(id)
	if mode == "ots" and victim and (t == victim or victim.global_position.distance_to(cam.global_position) < 25.0):
		var how := "melee-kill" if _now - float(_melee_at.get(subject.peer_id, -9.0)) < 0.6 else "kill"
		_shoot_soon(0.06, how)
		_shoot_soon(0.35, how + "-after")


func _on_boom(at: Vector3) -> void:
	var c := get_viewport().get_camera_3d()
	if c == null:
		return
	var to := at - c.global_position
	if to.length() < 28.0 and to.normalized().dot(-c.global_transform.basis.z) > 0.6:
		_shoot_soon(0.08, "explosion")


func _shoot_soon(after: float, label: String) -> void:
	if label == "shield-break":
		# Filler only: never crowd out kills, melees and blasts.
		if shots >= max_shots or _now - _last_shot < gap * 3.0 or _shield_shots >= max_shots / 4:
			return
		_shield_shots += 1
		_pending.append([after, label])
		return
	if shots >= max_shots or _now - _last_shot < gap and not label.ends_with("-after"):
		return
	if not label.ends_with("-after"):
		_last_shot = _now
	_pending.append([after, label])


func _save(label: String) -> void:
	if shots >= max_shots:
		return
	shots += 1
	if lazy:
		RenderingServer.render_loop_enabled = true
		for i in 5:
			await RenderingServer.frame_post_draw
	else:
		await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var who := Net.name_of(subject.peer_id) if subject and is_instance_valid(subject) else "?"
	var wid := ""
	if subject and is_instance_valid(subject):
		wid = str(subject.weapons[subject.active])
	var f := "%s/%s_%02d_%s_%s_%s.png" % [out, map_id, shots, label, mode, wid]
	img.save_png(f)
	if lazy and _pending.is_empty():
		RenderingServer.render_loop_enabled = false
	print("ACTION %s (%s, %s)" % [f, who, wid])
