extends Node

const Weapons := preload("res://scripts/weapons.gd")
const Nav := preload("res://scripts/bot_nav.gd")
## Playtest bot. Plays the local player like a person would, through the same
## controls (move, jump, aim, fire, swap, reload, melee, grenade, pick up), and
## keeps notes for a report: where it managed to go, where it got stuck, what it hit.
## Start the game with:  -- --bot --bot-time=90   (plus --host or --join=ADDRESS)

## Routes come from the map: its BOT_ROUTES (name -> points to walk through in order)
## and optional BOT_ROOMS (centres of rooms to leave by the front door first).
var ROUTES: Dictionary = {}
var ROOMS: Array = []
const GOAL_TIMEOUT := 30.0
const SIGHT := 70.0

var p: Node            # the player this bot drives
var move := Vector2.ZERO
var _want: Dictionary = {}
var _prev: Dictionary = {}
var _rng := RandomNumberGenerator.new()

var _goal := ""
var _route: Array = []
var _goal_t := 0.0
var _last_pos := Vector3.ZERO
var _stuck_t := 0.0
var _stuck_here := 0
var _unstick_t := 0.0
var _unstick_dir := Vector2.ZERO
var _target: Node3D = null
var _scan_t := 0.0
var _aim_err := Vector2.ZERO
var _aim_err_t := 0.0
var _semi_t := 0.0
var _was_alive := true

var reached: Dictionary = {}
var failed: Dictionary = {}
var launched := 0
var pings_seen := 0
var stuck_events := 0
var max_height := 0.0
var hits := 0
var grenades_thrown := 0
var melees := 0
var sprints := 0
var slides := 0
var slides_done := 0
var duals := 0
var hazard_waits := 0
var crouches := 0
var _crouch_t := 0.0
var _path := PackedVector3Array()
var _path_i := 0
var _path_goal := Vector3(INF, INF, INF)
var _repath_t := 0.0
var _close_in := false
var thrown_kinds: Dictionary = {}
var weapons_used: Dictionary = {}
var powerups: Array[String] = []
var min_stamina := 3.0
var started := 0.0
var medals: Array[String] = []


func _ready() -> void:
	p = get_parent()
	var map: Node = p.get_tree().current_scene.get("world").get_node_or_null("Map")
	if map:
		var r = map.get("BOT_ROUTES")
		ROUTES = r if r is Dictionary else {}
		var rooms = map.get("BOT_ROOMS")
		ROOMS = rooms if rooms is Array else []
	if ROUTES.is_empty():
		ROUTES = {"centre": [Vector3(0, 0, 0)]}
	if map and not OS.has_environment("BOT_NO_NAV"):
		# CSG shapes build their geometry a frame or two later: bake after that.
		p.get_tree().create_timer(0.5).timeout.connect(func() -> void:
			if is_instance_valid(map):
				Nav.ensure(map))
	_rng.randomize()
	Net.hit_confirmed.connect(func() -> void: hits += 1)
	Net.pinged.connect(func(_at: Vector3, _id: int) -> void: pings_seen += 1)
	Net.powerup_picked.connect(func(id: int, kind: String) -> void:
		if id == p.peer_id:
			powerups.append(kind))
	Net.medal_earned.connect(func(m: String) -> void: medals.append(m))
	Net.slide_started.connect(func(id: int) -> void:
		if id == p.peer_id:
			slides_done += 1)
	started = Time.get_ticks_msec() / 1000.0
	_new_goal()


## A jump pad or teleporter moved us: plan the walk again from here.
func on_launched(_kind: String) -> void:
	launched += 1
	_repath_t = 0.0
	_stuck_t = 0.0


func held(action: String) -> bool:
	return _want.has(action)


func just(action: String) -> bool:
	return _want.has(action) and not _prev.has(action)


## Called by the player every physics frame, before it reads its inputs.
func think(delta: float) -> void:
	_prev = _want
	_want = {}
	move = Vector2.ZERO
	if not p.alive:
		_was_alive = false
		return
	if not _was_alive:
		_was_alive = true
		_new_goal()
	max_height = maxf(max_height, p.global_position.y)
	min_stamina = minf(min_stamina, p.stamina)

	_scan_t -= delta
	if _scan_t <= 0.0:
		_scan_t = 0.15
		var had := _target
		_target = _find_target()
		# Spotted someone new in a team game: ping them now and then, like a person might.
		if _target and _target != had and Net.is_team_mode() and _rng.randf() < 0.3:
			_want["ping"] = true

	var walk_dir := _walk(delta)
	_close_in = false
	if _target:
		_fight(delta)
		if _close_in:
			var to: Vector3 = _target.global_position - p.global_position
			walk_dir = Vector3(to.x, 0, to.z).normalized()
	elif walk_dir != Vector3.ZERO:
		_turn_towards(walk_dir, 0.0, delta)
		# Sprint on long walks, like a person would, and let stamina refill.
		if _route.size() > 0 and p.global_position.distance_to(_route[0]) > 12.0 and p.stamina > 0.5:
			_want["sprint"] = true
			sprints += 1
			# Sometimes slide: tap crouch while sprinting.
			if p.sprinting and _rng.randf() < 0.004:
				_want["crouch"] = true
				slides += 1

	# Turn the wanted world direction into the player's local input.
	if walk_dir != Vector3.ZERO:
		var local: Vector3 = p.global_transform.basis.inverse() * walk_dir
		move = Vector2(local.x, local.z).limit_length(1.0)

	weapons_used[p.weapons[p.active]] = true
	var pick: Node3D = p.nearby_pickup()
	if pick and pick.weapon_id not in p.weapons:
		_want["interact"] = true


func _walk(delta: float) -> Vector3:
	_goal_t += delta
	if _goal.begins_with("flag:") and _goal_t > 3.0:
		_new_goal()  # flags move: look again
		return Vector3.ZERO
	if _goal_t > GOAL_TIMEOUT:
		failed[_goal] = int(failed.get(_goal, 0)) + 1
		_new_goal()
		return Vector3.ZERO
	if _route.is_empty():
		reached[_goal] = int(reached.get(_goal, 0)) + 1
		_new_goal()
		return Vector3.ZERO
	var goal_pt: Vector3 = _route[0]
	var pos: Vector3 = p.global_position
	var gflat := Vector3(goal_pt.x - pos.x, 0, goal_pt.z - pos.z)
	if gflat.length() < 1.3 and absf(goal_pt.y - pos.y) < 1.6:
		_route.pop_front()
		_path = PackedVector3Array()
		_stuck_here = 0
		return Vector3.ZERO
	# Follow a navmesh path to the next route point (re-planned now and then).
	_repath_t -= delta
	if _repath_t <= 0.0 or _path_goal.distance_to(goal_pt) > 0.5:
		_repath_t = 1.5
		_path_goal = goal_pt
		_path = Nav.path(pos, goal_pt)
		if OS.has_environment("BOT_DEBUG"):
			print("path [%s] %s -> %s: %d pts, ends %s" % [_goal, pos.snapped(Vector3.ONE * 0.1), goal_pt, _path.size(), _path])
		_path_i = 1
	var next := goal_pt
	while _path_i < _path.size():
		var pt: Vector3 = _path[_path_i]
		if Vector2(pt.x - pos.x, pt.z - pos.z).length() < 0.8 and absf(pt.y - pos.y) < 1.6:
			_path_i += 1
		else:
			next = pt
			break
	var flat := Vector3(next.x - pos.x, 0, next.z - pos.z)
	# Timed hazards (flooding, carts, lasers): keep out while they are active.
	var zones := _danger_zones()
	if not zones.is_empty():
		var here: Variant = _zone_at(zones, pos)
		if here != null:
			var out: Vector3 = pos - (here as AABB).get_center()
			return Vector3(out.x, 0, out.z).normalized()  # get out the shortest way
		if _zone_at(zones, next + flat.normalized() * 1.0) != null:
			hazard_waits += 1
			return Vector3.ZERO  # wait at the edge until it is safe

	# Stuck: barely moved for a while. Jump and sidestep, like a person would.
	if pos.distance_to(_last_pos) < 1.5 * delta:
		_stuck_t += delta
	else:
		_stuck_t = 0.0
	_last_pos = pos
	if _stuck_t > 0.8:
		_stuck_t = 0.0
		stuck_events += 1
		if OS.has_environment("BOT_DEBUG"):
			print("stuck at %s going to %s (%s)" % [pos.snapped(Vector3.ONE * 0.1), next, _goal])
		_unstick_t = 0.6
		_unstick_dir = Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1)).normalized()
		_want["jump"] = true
		_stuck_here += 1
		if _stuck_here >= 2:
			# Something is in the way: walk around it via a point off to one side.
			_stuck_here = 0
			var side := flat.normalized().cross(Vector3.UP) * (6.0 if _rng.randf() < 0.5 else -6.0)
			if _path.size() > 1:
				_repath_t = 0.0  # re-plan rather than guess
			else:
				_route.push_front(Vector3(pos.x, next.y if absf(next.y - pos.y) < 1.0 else pos.y, pos.z) + side - flat.normalized() * 2.0)
	# A ledge just ahead and up: jump and hold it to climb up (mantle).
	if next.y - pos.y > 0.6 and next.y - pos.y < 2.4 and flat.length() < 2.5:
		_want["jump"] = true
	if _unstick_t > 0.0:
		_unstick_t -= delta
		return (flat.normalized() * 0.3 + Vector3(_unstick_dir.x, 0, _unstick_dir.y)).normalized()
	return flat.normalized()


func _danger_zones() -> Array:
	var map: Node = p.get_tree().current_scene.get("world").get_node_or_null("Map")
	if map and map.has_method("bot_danger_zones"):
		return map.bot_danger_zones()
	return []


func _zone_at(zones: Array, at: Vector3) -> Variant:
	for z in zones:
		if (z as AABB).grow(0.6).has_point(at):
			return z
	return null


func _new_goal() -> void:
	_goal_t = 0.0
	_stuck_t = 0.0
	if _ctf_goal():
		return
	# Head for a power weapon when one is free and we do not have it.
	for pick in p.get_tree().get_nodes_in_group("pickups"):
		if pick.available and pick.weapon_id not in p.weapons and _rng.randf() < 0.35:
			_goal = "pick up " + str(pick.name)
			_route = _route_to(pick.global_position)
			_leave_room_first()
			return
	# Or a power-up.
	for pu in p.get_tree().get_nodes_in_group("powerups"):
		if pu.available and pu.allowed() and _rng.randf() < 0.25:
			_goal = "power-up " + str(pu.name)
			_route = _route_to(pu.global_position)
			_route.append(pu.global_position)
			_leave_room_first()
			return
	var names := ROUTES.keys()
	_goal = names[_rng.randi() % names.size()]
	_route = (ROUTES[_goal] as Array).duplicate()
	_leave_room_first()


## Capture the Flag: carry it home, chase the enemy flag, or bring ours back.
func _ctf_goal() -> bool:
	var ctf: Node = null
	for c in p.get_tree().get_nodes_in_group("ctf"):
		ctf = c
	var team := Net.team_of(p.peer_id)
	if ctf == null or team < 0 or not ctf._ready_done:
		return false
	var enemy := 1 - team
	var target := Vector3.INF
	if ctf.state[enemy] == "carried" and ctf.carrier[enemy] == p.peer_id:
		_goal = "flag: carry home"
		target = ctf.bases[team]
	elif ctf.state[team] == "dropped" and _rng.randf() < 0.8:
		_goal = "flag: return ours"
		target = ctf.pos[team]
	elif ctf.state[enemy] != "carried" and _rng.randf() < 0.75:
		_goal = "flag: grab theirs"
		target = ctf.pos[enemy]
	elif ctf.state[team] == "carried" and _rng.randf() < 0.7:
		_goal = "flag: chase carrier"
		target = ctf.pos[team]
	elif ctf.state[enemy] == "carried" and _rng.randf() < 0.5:
		_goal = "flag: escort"
		target = ctf.pos[enemy]
	if target == Vector3.INF:
		return false
	_route = [target]
	return true


## If we are inside a ruined room, walk out of its front door before anything else.
func _leave_room_first() -> void:
	var pos: Vector3 = p.global_position
	for c in ROOMS:
		if absf(pos.x - c.x) < 4.5 and absf(pos.z - c.z) < 4.5:
			if not (_route.size() > 0 and Vector3(_route[-1]).distance_to(c) < 1.0):
				_route.push_front(c + Vector3(0, 0, 7.5))
				_route.push_front(c + Vector3(0, 0, 3.0))
			return


func _route_to(spot: Vector3) -> Array:
	# Up high or inside a room: use the named route that ends there.
	var options: Array = []
	for key in ROUTES.keys():
		var r: Array = ROUTES[key]
		if Vector3(r[-1]).distance_to(spot) < 3.5:
			options.append(r)
	if not options.is_empty():
		return (options.pick_random() as Array).duplicate()
	return [spot]


func _find_target() -> Node3D:
	var best: Node3D = null
	var best_d := SIGHT
	var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
	for other in p.get_tree().get_nodes_in_group("players"):
		if other == p or not other.alive or not other.visible or Net.same_team(other.peer_id, p.peer_id):
			continue
		var chest: Vector3 = other.global_position + Vector3.UP * (other.body_height() - 0.7)
		var d: float = p.head.global_position.distance_to(chest)
		if d > best_d or (other.is_camo() and d > 10.0):  # camo is hard to spot
			continue
		var q := PhysicsRayQueryParameters3D.create(p.head.global_position, chest, 1)
		if space.intersect_ray(q).is_empty():  # nothing solid in the way
			best = other
			best_d = d
	return best


func _fight(delta: float) -> void:
	var chest: Vector3 = _target.global_position + Vector3.UP * (_target.body_height() - 0.7)
	var to: Vector3 = chest - p.head.global_position
	var dist := to.length()
	_aim_err_t -= delta
	if _aim_err_t <= 0.0:
		_aim_err_t = 0.5
		_aim_err = Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * 0.035
	var on_target := _turn_towards(to, _aim_err.y, delta, _aim_err.x)

	var wid: String = p.weapons[p.active]
	var st: Dictionary = p.ammo[wid]
	var other_wid: String = p.weapons[1 - p.active]
	var other_st: Dictionary = p.ammo[other_wid]
	var empty: bool = int(st["mag"]) == 0 and int(st["reserve"]) == 0
	var wrong_range := _wrong_range(wid, dist)
	if (empty or wrong_range) and int(other_st["mag"]) + int(other_st["reserve"]) > 0:
		if not _prev.has("swap_weapon"):
			_want["swap_weapon"] = true
		return

	# Now and then, crouch behind cover mid-fight, or slide in when sprinting.
	if _rng.randf() < 0.01:
		_crouch_t = _rng.randf_range(0.4, 1.2)
		crouches += 1
	if _crouch_t > 0.0:
		_crouch_t -= delta
		_want["crouch"] = true
	var wtype := Weapons.type_of(wid)
	if wtype == "melee":
		_close_in = true  # walk at them (see think)
		if dist < float(Weapons.def(wid)["range"]) + 1.5 and not _prev.has("fire"):
			_want["fire"] = true
			melees += 1
		return
	# Up close, punch: unless holding a close-range gun with a round ready, which hits harder.
	var close_gun := wid in ["shotgun", "twinbarrel", "flamer"] and int(st["mag"]) > 0
	if dist < 4.0 and not close_gun:
		if not _prev.has("melee"):
			_want["melee"] = true
			melees += 1
		return
	# Remote mines: set them off when the target walks near one.
	if p._own_live("remote") and p.grenade_kind == "remote":
		for g in p.get_tree().get_nodes_in_group("grenades"):
			if g.thrower == p.peer_id and g.kind == "remote" and g.global_position.distance_to(_target.global_position) < 3.5:
				if not _prev.has("grenade"):
					_want["grenade"] = true
				break
	elif dist > 9.0 and dist < 22.0 and int(p.grenades.get(p.grenade_kind, 0)) > 0 and _rng.randf() < 0.004:
		_want["grenade"] = true
		grenades_thrown += 1
		thrown_kinds[p.grenade_kind] = int(thrown_kinds.get(p.grenade_kind, 0)) + 1
	if _rng.randf() < 0.003 and not _prev.has("grenade_switch"):
		_want["grenade_switch"] = true
	if (wid == "sniper" and dist > 20.0) or (wid == "rifle" and dist > 30.0):
		_want["zoom"] = true

	if wtype == "rail":
		# Hold to charge, let go once charged.
		if on_target and p.charge < float(Weapons.def(wid)["charge"]) + 0.05:
			_want["fire"] = true
		return
	# Dual-wielding: the zoom button fires the left gun.
	if on_target and p.left_wid != "":
		duals += 1
		if bool(Weapons.def(p.left_wid)["auto"]) or not _prev.has("zoom"):
			_want["zoom"] = true
	if on_target:
		if bool(Weapons.def(wid)["auto"]):
			_want["fire"] = true
		else:
			_semi_t -= delta
			if _semi_t <= 0.0 and not _prev.has("fire"):
				_semi_t = 0.18
				_want["fire"] = true


func _wrong_range(wid: String, dist: float) -> bool:
	match wid:
		"shotgun", "twinbarrel", "flamer":
			return dist > 16.0
		"machete", "pan":
			return dist > 12.0
		"sniper", "longhorn", "railgun":
			return dist < 8.0
		"rocket", "bouncer", "crossbow":
			return dist < 7.0
		"harpoon":
			return dist > 30.0
	return false


## Turns body and head toward a world direction. Returns true when lined up.
func _turn_towards(dir: Vector3, pitch_err: float, delta: float, yaw_err := 0.0) -> bool:
	var want_yaw := atan2(-dir.x, -dir.z) + yaw_err
	var want_pitch := atan2(dir.y, Vector2(dir.x, dir.z).length()) + pitch_err
	if _target == null:
		want_pitch = 0.0
	var t := minf(1.0, 9.0 * delta)
	p.rotation.y = lerp_angle(p.rotation.y, want_yaw, t)
	p.head.rotation.x = lerpf(p.head.rotation.x, clampf(want_pitch, -1.5, 1.5), t)
	return absf(angle_difference(p.rotation.y, want_yaw)) < 0.12 and absf(p.head.rotation.x - want_pitch) < 0.12


func print_report() -> void:
	var secs := Time.get_ticks_msec() / 1000.0 - started
	var id: int = p.peer_id
	var shots: int = p.shots_fired
	var lines: Array[String] = []
	lines.append("BOT REPORT: %s (%s), %.0f s" % [Net.name_of(id), "host" if id == 1 else "guest", secs])
	lines.append("  kills %d, deaths %d, shots %d, hits %d (%.0f%%), melee %d, grenades %d, pickups %d" % [
		int(Net.kills.get(id, 0)), int(Net.deaths.get(id, 0)), shots, hits,
		100.0 * hits / maxf(1.0, shots), melees, grenades_thrown, p.pickups_taken])
	lines.append("  reached: %s" % _fmt(reached))
	lines.append("  gave up on: %s" % _fmt(failed))
	lines.append("  stuck moments: %d, highest point: %.1f m, hazard waits: %d" % [stuck_events, max_height, hazard_waits])
	lines.append("  sprint frames: %d, lowest stamina: %.1f s, slides %d (%d planned), crouches %d" % [sprints, min_stamina, slides_done, slides, crouches])
	lines.append("  power-ups: %s" % (", ".join(powerups) if powerups else "none"))
	lines.append("  weapons held: %s; frames firing two guns: %d" % [", ".join(weapons_used.keys()), duals])
	lines.append("  throwables: %s" % _fmt(thrown_kinds))
	lines.append("  medals: %s" % (", ".join(medals) if medals else "none"))
	lines.append("  mantles: %d, jump pads / teleporters: %d, ping markers seen: %d" % [int(p.mantles), launched, pings_seen])
	lines.append("  rounds taken from dropped guns: %d, dropped guns on the map now: %d" % [int(p.ammo_picked),
		p.get_tree().get_nodes_in_group("drops").size()])
	if Net.is_team_mode():
		lines.append("  team: %s, score Red %d : %d Blue, captures %d, flag returns %d" % [Net.TEAM_NAMES[Net.team_of(p.peer_id)],
			int(Net.team_scores[0]), int(Net.team_scores[1]), Net.stats.get_stat(p.peer_id, "captures"),
			Net.stats.get_stat(p.peer_id, "flag_returns")])
	var st: Dictionary = Net.stats.table.get(id, {})
	lines.append("  host stats: %s" % str(st))
	print("\n".join(lines))


func _fmt(d: Dictionary) -> String:
	if d.is_empty():
		return "nothing"
	var parts: Array[String] = []
	for k in d.keys():
		parts.append("%s x%d" % [k, int(d[k])])
	return ", ".join(parts)
