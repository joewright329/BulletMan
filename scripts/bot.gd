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
## How well bots play: the host picks one for every bot in the lobby (Net.settings.bot_skill).
##   react     seconds before a bot fires at someone it has just spotted
##   aim_err   how far off its aim wanders (radians)
##   turn      how fast it turns to aim
##   head      chance it aims for the head (always, on hard, once the shield is down)
##   strafe    chance it strafes side to side in a fight, rather than walking on
##   jump      chance per frame of a jump while strafing
##   nade      chance per frame of a grenade at someone in range
##   lob_lost  chance of a grenade where someone just ducked out of sight
##   cover     backs off to cover when the shield breaks, and peeks out when it is back
##   finish    rushes in to melee someone whose shield is down
##   fire_gap  seconds between shots with a single-shot gun
const SKILLS := {
	# Easy made gentler too (2026-12-20, Joe is new to PC shooters): was react 0.75,
	# aim_err 0.075, turn 5, head 0.1, nade 0.0015, fire_gap 0.35.
	"easy": {"react": 0.95, "aim_err": 0.095, "turn": 4.0, "head": 0.04, "strafe": 0.2, "jump": 0.0,
		"nade": 0.0008, "lob_lost": 0.05, "cover": false, "finish": false, "fire_gap": 0.45},
	# Normal eased on 2026-12-20 (Joe found it "quite challenging"): slower to react and
	# turn, wider aim, fewer headshots and grenades, a touch slower on the trigger.
	# Was react 0.4, aim_err 0.035, turn 9, head 0.45, nade 0.004, fire_gap 0.2.
	"normal": {"react": 0.55, "aim_err": 0.05, "turn": 7.5, "head": 0.25, "strafe": 0.7, "jump": 0.003,
		"nade": 0.003, "lob_lost": 0.25, "cover": true, "finish": true, "fire_gap": 0.25},
	"hard": {"react": 0.18, "aim_err": 0.016, "turn": 14.0, "head": 0.8, "strafe": 1.0, "jump": 0.007,
		"nade": 0.007, "lob_lost": 0.5, "cover": true, "finish": true, "fire_gap": 0.13},
}
const SKILL_NAMES := {"easy": "Easy", "normal": "Normal", "hard": "Hard"}

var p: Node            # the player this bot drives
var move := Vector2.ZERO
var _want: Dictionary = {}
var _prev: Dictionary = {}
var _rng := RandomNumberGenerator.new()

var _goal := ""
var _route: Array = []
var _goal_t := 0.0
var _flag_at := Vector3.INF  # Capture the Flag: where this bot's flag goal is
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
var sk: Dictionary = SKILLS["normal"]
var skill_name := "normal"
var _react_t := 0.0          # waits this long before firing at a new target
var _go_head := false        # aiming at the head right now
var _head_t := 0.0
var _strafing := false       # this fight: strafe, or keep walking
var _strafe_dir := 1.0
var _strafe_t := 0.0
var _fight_move := Vector3.ZERO  # set by _fight: where to move instead of the route
var _seen_at := Vector3.ZERO     # where the target was last seen
var _seen_t := 99.0              # seconds since then
var _seen_who: Node3D = null
var _cover := Vector3(INF, INF, INF)  # cover spot we are heading to or hiding at
var _cover_t := 0.0
var _cover_cd := 0.0
var _cpath := PackedVector3Array()
var _cpath_i := 0
var _lob := Vector3(INF, INF, INF)    # lobbing a grenade here once lined up
var _lob_t := 0.0
var _lost_checked := false
var _rushing := false
var strafes := 0
var head_aims := 0
var covers := 0
var lobs := 0
var finishes := 0

var reached: Dictionary = {}
var failed: Dictionary = {}
var launched := 0
var pings_seen := 0
var stuck_events := 0
var max_height := 0.0
var hits := 0
var hits_seen := 0  # joiner: shots that looked like hits on our own screen
var grenades_thrown := 0
var melees := 0
var sprints := 0
var slides := 0
var slides_done := 0
var duals := 0
var hazard_waits := 0
var _escape_path := PackedVector3Array()
var _escape_t := 0.0
var crouches := 0
var _crouch_t := 0.0
var _path := PackedVector3Array()
var _path_i := 0
var _path_goal := Vector3(INF, INF, INF)
var _repath_t := 0.0
var _nav_v := ""
var _close_in := false
var thrown_kinds: Dictionary = {}
var weapons_used: Dictionary = {}
var powerups: Array[String] = []
var equipment_used: Array[String] = []
var min_stamina := 3.0
var started := 0.0
var medals: Array[String] = []
const CHAOS_ACTIONS := ["fire", "swap_weapon", "reload", "melee", "grenade", "grenade_switch", "equipment", "zoom", "crouch", "jump", "inspect", "emote", "ping", "sprint"]
var _chaos := OS.has_environment("BOT_CHAOS")
var chaos: Dictionary = {}
## Testing: BOT_QUIT_ON=flag|killcam|ball|time:SECONDS makes this bot leave mid-match;
## BOT_QUIT_HOW=quit (says goodbye) or crash (the process just dies, like a lost connection).
var _quit_on := OS.get_environment("BOT_QUIT_ON") if OS.has_environment("BOT_QUIT_ON") else ""
var _quit_t := 0.0
var _quit_hooked := false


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
	var skill := str(Net.settings.get("bot_skill", "normal"))
	if OS.has_environment("BOT_SKILL") and p.peer_id > 0:
		skill = OS.get_environment("BOT_SKILL")  # testing: the --bot player at another skill
	sk = SKILLS.get(skill, SKILLS["normal"])
	skill_name = skill
	# Methods, not lambdas: Godot drops these when the bot is freed (a dedicated server
	# makes and frees bots all day, and dead lambda connections pile up and print errors).
	Net.hit_confirmed.connect(_on_hit_confirmed)
	Net.hit_predicted.connect(_on_hit_predicted)
	Net.pinged.connect(_on_pinged)
	Net.powerup_picked.connect(_on_powerup_picked)
	Net.medal_earned.connect(_on_medal_earned)
	Net.slide_started.connect(_on_slide_started)
	started = Time.get_ticks_msec() / 1000.0
	_new_goal()


func _on_hit_confirmed() -> void:
	hits += 1


func _on_hit_predicted() -> void:
	hits_seen += 1


func _on_pinged(_at: Vector3, _id: int) -> void:
	pings_seen += 1


func _on_powerup_picked(id: int, kind: String) -> void:
	if id == p.peer_id:
		powerups.append(kind)


func _on_medal_earned(m: String) -> void:
	medals.append(m)


func _on_slide_started(id: int) -> void:
	if id == p.peer_id:
		slides_done += 1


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
	if _quit_on != "":
		_check_quit(delta)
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
		var had: Node3D = _target if is_instance_valid(_target) else null
		_target = _find_target()
		if _target and _target != had and not (_target == _seen_who and _seen_t < 1.5):
			_on_spotted(had)  # (someone we only just lost sight of doesn't count as new)
	_seen_t += delta
	if _target:
		_seen_at = _target.global_position
		_seen_t = 0.0
		_seen_who = _target
		_lost_checked = false
	_cover_cd -= delta

	var walk_dir := _walk(delta)
	_close_in = false
	_fight_move = Vector3.ZERO
	var hiding := _take_cover(delta) if not _objective_first() else Vector3.ZERO
	if _lob.x != INF:
		_lob_grenade(delta)
	elif _target:
		_fight(delta)
		if _close_in:
			var to: Vector3 = _target.global_position - p.global_position
			walk_dir = Vector3(to.x, 0, to.z).normalized()
			if to.length() > 3.5 and p.stamina > 0.3:
				_want["sprint"] = true  # rush in for the finishing hit
		elif _fight_move != Vector3.ZERO and not _objective_first():
			walk_dir = _fight_move
	elif _seen_t < 2.5 and is_instance_valid(_seen_who) and _seen_who.alive:
		# Just lost sight of them: keep looking where they went, ready to shoot.
		var at: Vector3 = _seen_at + Vector3.UP * 1.3 - p.head.global_position
		_turn_towards(at, 0.0, delta)
		_maybe_lob_at_lost()
	elif walk_dir != Vector3.ZERO and hiding == Vector3.ZERO:
		_turn_towards(walk_dir, 0.0, delta)
		# Sprint on long walks, like a person would, and let stamina refill.
		if _route.size() > 0 and p.global_position.distance_to(_route[0]) > 12.0 and p.stamina > 0.5:
			_want["sprint"] = true
			sprints += 1
			# Sometimes slide: tap crouch while sprinting.
			if p.sprinting and _rng.randf() < 0.004:
				_want["crouch"] = true
				slides += 1

	if hiding != Vector3.ZERO:
		walk_dir = hiding if hiding.length() > 0.5 else Vector3.ZERO
	# Turn the wanted world direction into the player's local input.
	if walk_dir != Vector3.ZERO:
		var local: Vector3 = p.global_transform.basis.inverse() * walk_dir
		move = Vector2(local.x, local.z).limit_length(1.0)

	if p.equipment != "":
		_maybe_use_equipment()
	weapons_used[p.weapons[p.active]] = true
	var pick: Node3D = p.nearby_pickup()
	if pick and pick.weapon_id not in p.weapons:
		_want["interact"] = true
	if _chaos:
		_mash()


func _check_quit(delta: float) -> void:
	if p.peer_id <= 0:
		return  # fill bots never quit
	_quit_t += delta
	var go := false
	var why := _quit_on
	if _quit_on == "flag":
		for c in p.get_tree().get_nodes_in_group("ctf"):
			if p.peer_id in c.carrier:
				go = true
	elif _quit_on == "ball":
		for o in p.get_tree().get_nodes_in_group("oddball"):
			if o.get("carrier") == p.peer_id:
				go = true
	elif _quit_on == "killcam":
		# think() doesn't run while dead: leave from a timer once the killcam is up.
		if _quit_t > 5.0 and not _quit_hooked:
			_quit_hooked = true
			Net.player_died.connect(func(id: int) -> void:
				if id == p.peer_id and _quit_on == "killcam":
					p.get_tree().create_timer(1.2).timeout.connect(func() -> void:
						if p.get("_killcam") != null:
							_quit_on = "killcam-done"
							_leave("killcam")))
		return
	elif _quit_on.begins_with("time:"):
		go = _quit_t > float(_quit_on.get_slice(":", 1))
	if not go:
		return
	_quit_on = ""
	_leave(why)


func _leave(why: String) -> void:
	var how := OS.get_environment("BOT_QUIT_HOW") if OS.has_environment("BOT_QUIT_HOW") else "quit"
	print("BOT QUIT: %s leaves (%s) on %s at %.1f s" % [Net.name_of(p.peer_id), how, why, _quit_t])
	if how == "crash":
		OS.kill(OS.get_process_id())
	else:
		p.get_tree().current_scene.quit_game()


## Testing (BOT_CHAOS=1): a glitch hunter that mashes every button at once on top of
## playing: swap, reload, melee, grenades, pick up, dual-wield, zoom, crouch, emote.
func _mash() -> void:
	for a in CHAOS_ACTIONS:
		if _rng.randf() < 0.12:
			_want[a] = true
			chaos[a] = int(chaos.get(a, 0)) + 1
	if _rng.randf() < 0.3:
		_want["interact"] = true   # held E: pick up / dual-wield whatever is near


func _walk(delta: float) -> Vector3:
	_goal_t += delta
	if (_goal.begins_with("flag:") or _goal.begins_with("ball:") or _goal in ["hill", "hunt"]) and _goal_t > 3.0:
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
	if Nav.live_variant() != _nav_v:
		_nav_v = Nav.live_variant()  # doors changed (shutters): plan again now
		_repath_t = 0.0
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
			var way := _escape_dir(zones, pos, delta)
			if way != Vector3.ZERO:
				return way
			var out: Vector3 = pos - (here as AABB).get_center()
			return Vector3(out.x, 0, out.z).normalized()  # no walkable way found: straight out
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
	return _feel_sides(pos, flat)


## The navmesh keeps paths about 0.3 m from walls (less after rounding to its
## 0.3 m cells) but a player is 0.4 m wide, so a path that hugs a door jamb can
## snag the body on it for good (bot test 2026-12-20: Foundry's middle door, the
## most common stuck spot). Two feelers down the sides of the body: when only one
## touches something, lean away from it.
func _feel_sides(pos: Vector3, flat: Vector3) -> Vector3:
	var dir := flat.normalized()
	if dir == Vector3.ZERO:
		return dir
	var side := dir.cross(Vector3.UP)
	var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
	var reach := dir * minf(flat.length() + 0.2, 0.9)
	var hit: Array[bool] = []
	for s: float in [1.0, -1.0]:
		var from: Vector3 = pos + Vector3.UP * 0.6 + side * s * 0.4
		var q := PhysicsRayQueryParameters3D.create(from, from + reach, 1)
		q.exclude = [p.get_rid()]
		hit.append(not space.intersect_ray(q).is_empty())
	if hit[0] == hit[1]:
		return dir
	return (dir - side * (1.0 if hit[0] else -1.0) * 0.7).normalized()


## Inside a timed hazard: walk the shortest navmesh route to a safe spot. Running
## "away from the middle" fails in long or walled zones: in Deep Shaft's rail tunnel
## it ran bots along the rails into the cart, and in Sunken Base's pit it ran them
## at the sheer pit wall instead of up a ramp (bot test 2026-12-20: 23 cart deaths
## and 18 drownings in 8 matches).
func _escape_dir(zones: Array, pos: Vector3, delta: float) -> Vector3:
	_escape_t -= delta
	if _escape_t <= 0.0 or _escape_path.is_empty():
		_escape_t = 0.5
		_escape_path = PackedVector3Array()
		var best := INF
		for r: float in [2.5, 4.0, 6.0, 9.0, 13.0]:
			for k in 12:
				var a := TAU * k / 12.0
				var s := Nav.snap(pos + Vector3(cos(a), 0.0, sin(a)) * r)
				if _zone_at(zones, s) != null or absf(s.y - pos.y) > 4.0:
					continue
				var pth := Nav.path(pos, s)
				if pth.size() < 2 or pth[pth.size() - 1].distance_to(s) > 0.8:
					continue
				var length := 0.0
				for i in pth.size() - 1:
					length += pth[i].distance_to(pth[i + 1])
				if length < best:
					best = length
					_escape_path = pth
			if best < INF:
				break
	while _escape_path.size() > 0:
		var pt: Vector3 = _escape_path[0]
		var flat := Vector3(pt.x - pos.x, 0, pt.z - pos.z)
		if flat.length() < 0.6:
			_escape_path.remove_at(0)
			continue
		return flat.normalized()
	return Vector3.ZERO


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
	if _ctf_goal() or _objective_goal():
		return
	# Free-for-all with only one or two others: go and find them, or it is a long, empty match.
	if Net.team_of(p.peer_id) < 0 and p.get_tree().get_nodes_in_group("players").size() <= 3 \
			and _rng.randf() < 0.5:
		var foe := _nearest_enemy_pos()
		if foe.x != INF:
			_goal = "hunt"
			_route = _route_to(foe)
			_route.append(foe)
			return
	# Head for a power weapon when one is free and we do not have it.
	for pick in p.get_tree().get_nodes_in_group("pickups"):
		if not Net.is_gun_game() and pick.available and pick.weapon_id not in p.weapons and _rng.randf() < 0.35:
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
	# Or equipment, with empty hands.
	if p.equipment == "":
		for eq in p.get_tree().get_nodes_in_group("equipment_pickups"):
			if eq.available and eq.allowed() and _rng.randf() < 0.3:
				_goal = "equipment " + str(eq.name)
				_route = _route_to(eq.global_position)
				_route.append(eq.global_position)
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
	_flag_at = target
	_route = [target]
	return true


## King of the Hill: get on the hill and keep moving about on it.
## Oddball: grab the ball, run with it, or hunt whoever has it.
func _objective_goal() -> bool:
	for h in p.get_tree().get_nodes_in_group("koth"):
		if not h._ready_done or _rng.randf() > 0.85:
			return false
		var c: Vector3 = h.centre()
		_goal = "hill"
		if h.on_hill(p):
			var a := _rng.randf() * TAU
			_route = [Nav.snap(c + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(0.5, 2.8))]
		else:
			_route = [c]
		return true
	for o in p.get_tree().get_nodes_in_group("oddball"):
		if not o._ready_done:
			return false
		if o.state == "carried" and int(o.carrier) == p.peer_id:
			# Got it: keep moving, away from whoever is nearest.
			var away := _nearest_enemy_pos()
			var best: Array = []
			var best_d := -1.0
			for k in ROUTES.keys():
				var r: Array = ROUTES[k]
				var d: float = Vector3(r[-1]).distance_to(away) if away.x != INF else _rng.randf() * 50.0
				d += _rng.randf() * 8.0
				if d > best_d:
					best_d = d
					best = r
			_goal = "ball:run"
			_route = [best[-1]] if not best.is_empty() else [o.home]
		elif o.state == "carried":
			_goal = "ball:escort" if Net.same_team(int(o.carrier), p.peer_id) else "ball:hunt"
			_route = [o.pos]
		else:
			_goal = "ball:get"
			_route = [o.pos]
		return true
	return false


## Heading for the hill or the ball: keep going there while fighting, rather than
## strafing about or ducking into cover (on the hill itself, strafing is fine).
func _objective_first() -> bool:
	if _goal == "hill":
		for h in p.get_tree().get_nodes_in_group("koth"):
			return not h.on_hill(p)
	# Capture the Flag: a carrier runs for home, shooting on the move, instead of stopping to
	# strafe or hide; so does a bot about to grab their flag or bring ours back.
	if _goal == "flag: carry home":
		return true
	if _goal in ["flag: grab theirs", "flag: return ours"] and _flag_at != Vector3.INF:
		return p.global_position.distance_to(_flag_at) < 14.0
	return _goal in ["ball:get", "ball:run", "ball:hunt"]


func _nearest_enemy_pos() -> Vector3:
	var best := Vector3(INF, INF, INF)
	var best_d := INF
	for other in p.get_tree().get_nodes_in_group("players"):
		if other == p or not other.alive or Net.same_team(other.peer_id, p.peer_id):
			continue
		var d: float = other.global_position.distance_to(p.global_position)
		if d < best_d:
			best_d = d
			best = other.global_position
	return best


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
		if Net.holds_ball(other.peer_id):
			d *= 0.5  # whoever has the oddball comes first
		if d > best_d or (other.is_camo() and d > 10.0):  # camo is hard to spot
			continue
		var q := PhysicsRayQueryParameters3D.create(p.head.global_position, chest, 1)
		if space.intersect_ray(q).is_empty():  # nothing solid in the way
			best = other
			best_d = d
	return best


func _fight(delta: float) -> void:
	# Chest or head? Decided now and then; once the shield is down a good bot goes for the head.
	_head_t -= delta
	if _head_t <= 0.0:
		_head_t = _rng.randf_range(1.0, 2.0)
		var chance: float = sk["head"]
		if float(_target.shield) <= 0.0:
			chance = minf(1.0, chance * 1.6)
		_go_head = _rng.randf() < chance
		if _go_head:
			head_aims += 1
	var top: float = _target.body_height()
	var aim_pt: Vector3 = _target.global_position + Vector3.UP * (top - (0.18 if _go_head else 0.7))
	var to: Vector3 = aim_pt - p.head.global_position
	var dist := to.length()
	_aim_err_t -= delta
	if _aim_err_t <= 0.0:
		_aim_err_t = 0.5
		# Further away, a small wobble misses by more: so aim error shrinks a little with range.
		_aim_err = Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * float(sk["aim_err"]) * clampf(12.0 / maxf(dist, 1.0), 0.5, 1.5)
		if p.blind_left > 0.0:   # whited out by a flare: spraying blind
			_aim_err *= 6.0
			_aim_err_t = 0.15
	var on_target := _turn_towards(to, _aim_err.y, delta, _aim_err.x)
	_react_t -= delta
	var wtype0 := Weapons.type_of(p.weapons[p.active])
	if wtype0 != "melee":
		_fight_move = _strafe(delta, dist)
	if _react_t > 0.0:
		return  # still reacting: aim, but don't shoot yet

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
	var reach: float = float(Weapons.def(wid)["range"]) if wtype == "melee" else float(p.MELEE_RANGE)
	if (Net.guns_off() or Net.holds_ball(p.peer_id)) and wtype != "melee":
		wtype = "melee"  # the trigger swings the gun (or the ball)
	if wtype == "melee":
		_close_in = true  # walk at them (see think)
		if dist < reach + 1.5 and not _prev.has("fire"):
			_want["fire"] = true
			melees += 1
		return
	# Up close, punch: unless holding a close-range gun with a round ready, which hits harder.
	var close_gun := wid in ["shotgun", "twinbarrel", "flamer"] and int(st["mag"]) > 0
	# Their shield is down and they're near: rush in and finish them with a melee hit.
	if bool(sk["finish"]) and not close_gun and dist < 8.0 and float(_target.shield) <= 0.0 and _cover.x == INF:
		_close_in = true
		if not _rushing:
			finishes += 1
	_rushing = _close_in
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
	elif dist > 9.0 and dist < 22.0 and int(p.grenades.get(p.grenade_kind, 0)) > 0 \
			and p.grenade_kind in ["frag", "sticky"] and _rng.randf() < float(sk["nade"]):
		_start_lob(_target.global_position)
		return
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
				_semi_t = float(sk["fire_gap"]) * _rng.randf_range(0.8, 1.3)
				_want["fire"] = true


## A new target: wait a moment before shooting (quicker on harder skills),
## decide whether to strafe this fight, and maybe ping them for the team.
func _on_spotted(had: Node3D) -> void:
	var react: float = sk["react"]
	if had != null:
		react *= 0.5  # already fighting: switching targets is quicker
	_react_t = react * _rng.randf_range(0.8, 1.25)
	_head_t = 0.0
	_strafing = _rng.randf() < float(sk["strafe"])
	if _strafing:
		strafes += 1
	if Net.is_team_mode() and _rng.randf() < 0.3:
		_want["ping"] = true


## Fighting with a gun: strafe side to side, and keep to a range that suits the gun.
## Returns a world direction to move, or ZERO to keep walking the route.
func _strafe(delta: float, dist: float) -> Vector3:
	if not _strafing or _cover.x != INF:
		return Vector3.ZERO
	_strafe_t -= delta
	if _strafe_t <= 0.0:
		_strafe_t = _rng.randf_range(0.5, 1.3)
		_strafe_dir = -_strafe_dir if _rng.randf() < 0.75 else _strafe_dir
	var to: Vector3 = _target.global_position - p.global_position
	to.y = 0.0
	var fwd := to.normalized()
	var side := fwd.cross(Vector3.UP) * _strafe_dir
	var wid: String = p.weapons[p.active]
	var want_near := 6.0
	var want_far := 25.0
	match wid:
		"shotgun", "twinbarrel", "flamer", "smg", "hornet":
			want_near = 2.0
			want_far = 9.0
		"sniper", "longhorn", "railgun":
			want_near = 18.0
			want_far = 60.0
		"rocket", "bouncer":
			want_near = 9.0
			want_far = 30.0
	var dir := side
	if dist > want_far:
		dir += fwd * 0.8
	elif dist < want_near:
		dir -= fwd * 0.8
	# A wall or a drop to that side: go the other way next time.
	var probe: Vector3 = p.global_position + dir.normalized() * 1.2
	var snapped: Vector3 = Nav.snap(probe)
	if snapped.distance_to(probe) > 1.0 and snapped != probe:
		_strafe_dir = -_strafe_dir
		_strafe_t = 0.6
	if p.is_on_floor() and _rng.randf() < float(sk["jump"]):
		_want["jump"] = true
	return dir.normalized()


## Shield broken mid-fight: back off to a spot the enemy can't see, crouch there
## until the shield is back, then come out fighting. Returns a direction to move,
## a tiny vector to stand still, or ZERO when not hiding.
func _take_cover(delta: float) -> Vector3:
	if not bool(sk["cover"]):
		return Vector3.ZERO
	if _cover.x == INF:
		var hurt: bool = float(p.shield) <= 0.0 and float(p.health) < p.MAX_HEALTH * 0.9
		if not hurt or _target == null or _cover_cd > 0.0 or _close_in:
			return Vector3.ZERO
		var spot := _find_cover(_target)
		_cover_cd = 3.0
		if spot.x == INF:
			return Vector3.ZERO
		_cover = spot
		_cover_t = 0.0
		_cpath = Nav.path(p.global_position, spot)
		_cpath_i = 1
		covers += 1
		# Leave a proximity mine behind on the way, if we have one.
		# Remote mines too (set off later when the enemy walks near one): bot test
		# 2026-12-20 found bots never threw a remote mine on the four remote-mine maps.
		var mine_kind := str(p.grenade_kind)
		if mine_kind in ["prox", "remote"] and int(p.grenades.get(mine_kind, 0)) > 0 and not _prev.has("grenade") \
				and not (mine_kind == "remote" and p._own_live("remote")):
			_want["grenade"] = true
			grenades_thrown += 1
			thrown_kinds[mine_kind] = int(thrown_kinds.get(mine_kind, 0)) + 1
	_cover_t += delta
	var pos: Vector3 = p.global_position
	var shield_back: bool = float(p.shield) >= p.MAX_SHIELD * 0.7
	if shield_back or _cover_t > 9.0 or not p.alive:
		_cover = Vector3(INF, INF, INF)
		_cover_cd = 4.0
		return Vector3.ZERO
	var flat := Vector3(_cover.x - pos.x, 0, _cover.z - pos.z)
	if flat.length() < 0.9:
		_want["crouch"] = true  # hidden: wait for the shield to come back
		return Vector3(0, 0.01, 0)  # stand still
	if _cover_t > 4.0:
		_cover = Vector3(INF, INF, INF)  # took too long to get there: fight on
		_cover_cd = 4.0
		return Vector3.ZERO
	var next := _cover
	while _cpath_i < _cpath.size():
		var pt: Vector3 = _cpath[_cpath_i]
		if Vector2(pt.x - pos.x, pt.z - pos.z).length() < 0.7:
			_cpath_i += 1
		else:
			next = pt
			break
	if p.stamina > 0.5 and _target == null:
		_want["sprint"] = true
	return Vector3(next.x - pos.x, 0, next.z - pos.z).normalized()


## Somewhere close by, reachable, that the enemy can't see. INF if none.
func _find_cover(enemy: Node3D) -> Vector3:
	var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
	var pos: Vector3 = p.global_position
	var eye: Vector3 = enemy.global_position + Vector3.UP * (float(enemy.body_height()) - 0.2)
	var away: Vector3 = pos - enemy.global_position
	away.y = 0.0
	var best := Vector3(INF, INF, INF)
	var best_score := INF
	for ring in [4.0, 7.0, 10.0]:
		for i in 10:
			var ang := TAU * i / 10.0 + _rng.randf() * 0.3
			var cand: Vector3 = Nav.snap(pos + Vector3(cos(ang), 0, sin(ang)) * ring)
			if absf(cand.y - pos.y) > 3.0 or cand.distance_to(pos) < 2.0:
				continue
			var q := PhysicsRayQueryParameters3D.create(eye, cand + Vector3.UP * 1.0, 1)
			if space.intersect_ray(q).is_empty():
				continue  # they could still see us there
			var path := Nav.path(pos, cand)
			if path.size() < 2:
				continue
			var length := 0.0
			for k in range(1, path.size()):
				length += path[k - 1].distance_to(path[k])
			if length > ring * 1.8 + 2.0:
				continue  # the only way there is a long way round
			var to_c: Vector3 = cand - pos
			to_c.y = 0.0
			var score := length - to_c.normalized().dot(away.normalized()) * 2.0  # prefer backing away
			if score < best_score:
				best_score = score
				best = cand
		if best.x != INF:
			break
	return best


## Lost sight of someone who just ducked behind cover: lob a grenade where they went.
func _maybe_lob_at_lost() -> void:
	if _seen_t < 0.6 or _seen_t > 1.5 or _lob.x != INF or _lost_checked:
		return
	_lost_checked = true  # one go per time they slip away
	if p.grenade_kind not in ["frag", "sticky"] or int(p.grenades.get(p.grenade_kind, 0)) <= 0:
		return
	var d: float = p.global_position.distance_to(_seen_at)
	if d < 8.0 or d > 22.0 or _rng.randf() > float(sk["lob_lost"]):
		return
	_start_lob(_seen_at)


func _start_lob(at: Vector3) -> void:
	_lob = at
	_lob_t = 0.0


## Turn to the arc that lands the grenade at _lob, then throw.
func _lob_grenade(delta: float) -> void:
	_lob_t += delta
	if _lob_t > 1.2 or int(p.grenades.get(p.grenade_kind, 0)) <= 0:
		_lob = Vector3(INF, INF, INF)
		return
	var from: Vector3 = p.camera.global_position
	var flat := Vector3(_lob.x - from.x, 0, _lob.z - from.z)
	var pitch := lob_pitch(flat.length(), _lob.y - from.y, 15.0)
	var dir := flat.normalized()
	dir.y = tan(pitch)
	if _turn_towards(dir, 0.0, delta, 0.0, true) and not _prev.has("grenade"):
		_want["grenade"] = true
		grenades_thrown += 1
		lobs += 1
		thrown_kinds[p.grenade_kind] = int(thrown_kinds.get(p.grenade_kind, 0)) + 1
		_lob = Vector3(INF, INF, INF)


## The low-arc pitch (radians) that lands a throw `dist` metres away and `rise` metres up.
## Matches player.gd server_throw: dir * speed + 3 m/s up, normal gravity.
static func lob_pitch(dist: float, rise: float, speed: float) -> float:
	var g: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
	var best := 0.3
	var best_err := INF
	var a := -0.5
	while a <= 0.85:
		var vx := speed * cos(a)
		var vy := speed * sin(a) + 3.0
		var t := dist / maxf(vx, 0.1)
		var err := absf(vy * t - 0.5 * g * t * t - rise)
		if err < best_err:
			best_err = err
			best = a
		a += 0.02
	return best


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
func _turn_towards(dir: Vector3, pitch_err: float, delta: float, yaw_err := 0.0, keep_pitch := false) -> bool:
	var want_yaw := atan2(-dir.x, -dir.z) + yaw_err
	var want_pitch := atan2(dir.y, Vector2(dir.x, dir.z).length()) + pitch_err
	if _target == null and not keep_pitch and _seen_t > 2.5:
		want_pitch = 0.0
	var t := minf(1.0, float(sk["turn"]) * delta)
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
	if hits_seen > 0:
		lines.append("  shots that hit on my screen: %d" % hits_seen)
	lines.append("  reached: %s" % _fmt(reached))
	lines.append("  gave up on: %s" % _fmt(failed))
	lines.append("  stuck moments: %d, highest point: %.1f m, hazard waits: %d" % [stuck_events, max_height, hazard_waits])
	lines.append("  sprint frames: %d, lowest stamina: %.1f s, slides %d (%d planned), crouches %d" % [sprints, min_stamina, slides_done, slides, crouches])
	lines.append("  power-ups: %s" % (", ".join(powerups) if powerups else "none"))
	lines.append("  equipment used: %s" % (", ".join(equipment_used) if equipment_used else "none"))
	lines.append("  weapons held: %s; frames firing two guns: %d" % [", ".join(weapons_used.keys()), duals])
	lines.append("  throwables: %s" % _fmt(thrown_kinds))
	lines.append("  skill %s: strafing fights %d, head aims %d, took cover %d, aimed lobs %d, rushed for melee %d" % [
		skill_name, strafes, head_aims, covers, lobs, finishes])
	lines.append("  medals: %s" % (", ".join(medals) if medals else "none"))
	if _chaos:
		lines.append("  chaos presses: %s" % _fmt(chaos))
	lines.append("  mantles: %d, jump pads / teleporters: %d, ping markers seen: %d" % [int(p.mantles), launched, pings_seen])
	lines.append("  rounds taken from dropped guns: %d, dropped guns on the map now: %d" % [int(p.ammo_picked),
		p.get_tree().get_nodes_in_group("drops").size()])
	if Net.is_points_mode():
		var pts: Array[String] = []
		for k in Net.points.keys():
			pts.append("%s %d" % [Net.name_of(k), int(Net.points[k])])
		lines.append("  points: %s" % (", ".join(pts) if pts else "none (team scores below)"))
	if Net.is_team_mode():
		lines.append("  team: %s, score Red %d : %d Blue, captures %d, flag returns %d" % [Net.TEAM_NAMES[Net.team_of(p.peer_id)],
			int(Net.team_scores[0]), int(Net.team_scores[1]), Net.stats.get_stat(p.peer_id, "captures"),
			Net.stats.get_stat(p.peer_id, "flag_returns")])
	var looks: Array[String] = []
	for other in p.get_tree().get_nodes_in_group("players"):
		var shown := "?"
		for c in other.get_children():
			if c.get("_char_id") != null:
				shown = str(c.get("_char_id"))
		looks.append("%s picked %s, shown as %s" % [Net.name_of(other.peer_id), str(Net.character_of(other.peer_id)), shown])
	lines.append("  fighters here: %s" % "; ".join(looks))
	var st: Dictionary = Net.stats.table.get(id, {})
	lines.append("  host stats: %s" % str(st))
	if id == 1 and not Net.audit.is_empty():
		lines.append("  net audit: %s" % str(Net.audit))
	print("\n".join(lines))


func _fmt(d: Dictionary) -> String:
	if d.is_empty():
		return "nothing"
	var parts: Array[String] = []
	for k in d.keys():
		parts.append("%s x%d" % [k, int(d[k])])
	return ", ".join(parts)


## Equipment (scripts/equipment.gd): use it the way a person would.
var _equip_think := 0.0
func _maybe_use_equipment() -> void:
	_equip_think -= p.get_physics_process_delta_time()
	if _equip_think > 0.0:
		return
	_equip_think = 0.25
	var foe: Node3D = _target if is_instance_valid(_target) else null
	var dist: float = p.global_position.distance_to(foe.global_position) if foe else INF
	var low: bool = float(p.shield) < p.MAX_SHIELD * 0.35
	var use := false
	match str(p.equipment):
		"bubble":
			use = foe != null and low and dist < 25.0
		"regen":
			use = low and (foe == null or dist > 12.0 or float(p.shield) <= 0.0)
		"drainer":
			use = foe != null and dist > 2.5 and dist < 9.0 and float(foe.shield) > 20.0
		"cover":
			use = foe != null and dist > 10.0 and float(p.shield) < p.MAX_SHIELD * 0.8
		"flare":
			if foe and dist < 16.0:
				var look: Vector3 = -foe.head.global_transform.basis.z
				use = look.dot((p.global_position - foe.global_position).normalized()) > 0.6
		"jammer":
			use = foe != null or _rng.randf() < 0.01
	if use:
		_want["equipment"] = true
		equipment_used.append(str(p.equipment))
