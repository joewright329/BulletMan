extends Node
## Remembers the last few seconds of every player on this computer, for killcam
## replays (killcam_replay.gd): where each one stood, where they aimed, what they
## held, and every shot fired. Nothing is sent over the network: each computer
## records what it already sees. Also kept: melee swings, reloads and throws (so
## the stand-ins move as the players did), grenades and rockets in flight, and
## blasts.

const KEEP := 10.0       # seconds kept (a replay starts up to 4 s back and plays for about 5)
const RATE := 1.0 / 30.0 # snapshot every

var tracks: Dictionary = {}   # peer id -> Array of snapshots (oldest first)
var shots: Array = []         # [t, peer id, weapon id, from, dir]
var events: Array = []        # [t, peer id, move]: "melee", "reload" or "throw"
var blasts: Array = []        # [t, position]
var things: Array = []        # [t, {instance id: [kind, position, basis]}]: grenades, rockets, bolts
var _acc := 0.0


func _ready() -> void:
	add_to_group("replay_recorder")
	Net.weapon_fired.connect(_on_fired)
	Net.melee_swung.connect(func(id: int) -> void: events.append([now(), id, "melee"]))
	Net.reload_started.connect(func(id: int, _w: String) -> void: events.append([now(), id, "reload"]))
	Net.explosion.connect(func(at: Vector3) -> void: blasts.append([now(), at]))
	get_tree().node_added.connect(_on_node_added)


static func now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _physics_process(delta: float) -> void:
	_acc += delta
	if _acc < RATE:
		return
	_acc = 0.0
	var t := now()
	for p in get_tree().get_nodes_in_group("players"):
		var id: int = p.peer_id
		if not tracks.has(id):
			tracks[id] = []
		var tr: Array = tracks[id]
		tr.append({"t": t, "pos": p.global_position, "yaw": p.rotation.y, "pitch": p.head.rotation.x,
			"alive": bool(p.alive), "crouch": bool(p.crouching), "wid": str(p.weapons[p.active]),
			"h": float(p.body_height()), "sprint": bool(p.get("sprinting")), "floor": p.is_on_floor(),
			"camo": float(p.body_mesh.transparency)})
		while tr.size() > 2 and float(tr[0]["t"]) < t - KEEP:
			tr.pop_front()
	var now_things := {}
	for g in get_tree().get_nodes_in_group("grenades"):
		if g is Node3D and g.is_inside_tree():
			now_things[g.get_instance_id()] = ["g:" + str(g.get("kind")), (g as Node3D).global_position, (g as Node3D).global_basis]
	for pr in get_tree().get_nodes_in_group("projectiles"):
		if pr is Node3D and pr.is_inside_tree() and (pr as Node3D).visible:
			now_things[pr.get_instance_id()] = ["p:" + str(pr.get("wid")), (pr as Node3D).global_position, (pr as Node3D).global_basis]
	things.append([t, now_things])
	for list in [shots, events, blasts, things]:
		while not list.is_empty() and float(list[0][0]) < t - KEEP:
			list.pop_front()
	for id in tracks.keys():
		if Net.player_node(int(id)) == null and (tracks[id] as Array).size() > 0 \
				and float(tracks[id][-1]["t"]) < t - KEEP:
			tracks.erase(id)


var _test_t := 0.0


## KILLCAM_TEST=1 (testing only): every 12 s the host's own player is finished off
## by the nearest enemy who has fired lately, so a killcam replay can be checked.
func _process(delta: float) -> void:
	if not OS.has_environment("KILLCAM_TEST") or not multiplayer.has_multiplayer_peer() or not multiplayer.is_server():
		return
	_test_t += delta
	if _test_t < 12.0:
		return
	_test_t = 0.0
	var me: Node3D = Net.player_node(1)
	if me == null or not me.alive:
		return
	var best: Node3D = null
	for p in get_tree().get_nodes_in_group("players"):
		if p != me and p.alive and (best == null or p.global_position.distance_to(me.global_position) < best.global_position.distance_to(me.global_position)):
			best = p
	if best:
		me.server_take_damage(999.0, best.peer_id, {"w": str(best.weapons[best.active]), "from": best.global_position})


## A grenade appearing with a player as its thrower = that player threw.
func _on_node_added(n: Node) -> void:
	if n is RigidBody3D and n.get("thrower") != null and n.get("kind") != null:
		events.append([now(), int(n.get("thrower")), "throw"])


func _on_fired(id: int, wid: String) -> void:
	var p: Node3D = Net.player_node(id)
	if p == null:
		return
	shots.append([now(), id, wid, p.head.global_position, -p.head.global_transform.basis.z])


## The snapshot of player `id` at time t (blended between the two nearest), or {}.
func sample(id: int, t: float) -> Dictionary:
	var tr: Array = tracks.get(id, [])
	if tr.is_empty():
		return {}
	if t <= float(tr[0]["t"]):
		return tr[0]
	for i in range(1, tr.size()):
		var b: Dictionary = tr[i]
		if float(b["t"]) >= t:
			var a: Dictionary = tr[i - 1]
			var k := (t - float(a["t"])) / maxf(float(b["t"]) - float(a["t"]), 0.001)
			var out := b.duplicate()
			out["pos"] = (a["pos"] as Vector3).lerp(b["pos"], k)
			out["yaw"] = lerp_angle(float(a["yaw"]), float(b["yaw"]), k)
			out["pitch"] = lerpf(float(a["pitch"]), float(b["pitch"]), k)
			out["alive"] = bool(a["alive"])   # alive until the snapshot that saw them dead
			if (a["pos"] as Vector3).distance_to(b["pos"]) > 4.0:   # a respawn or teleport: no slide between
				return a if k < 0.5 else b
			return out
	return tr[-1]


## Grenades and rockets in flight at time t: {instance id: [kind, position, basis]}.
func things_at(t: float) -> Dictionary:
	if things.is_empty():
		return {}
	for i in range(1, things.size()):
		if float(things[i][0]) >= t:
			var a: Dictionary = things[i - 1][1]
			var b: Dictionary = things[i][1]
			var k := (t - float(things[i - 1][0])) / maxf(float(things[i][0]) - float(things[i - 1][0]), 0.001)
			var out := {}
			for id in a.keys():
				if b.has(id):
					out[id] = [a[id][0], (a[id][1] as Vector3).lerp(b[id][1], k), b[id][2]]
				elif k < 0.5:
					out[id] = a[id]
			return out
	return things[-1][1]


## A copy of what was recorded from `from` to `to` (a recorder that is not in the
## tree and records nothing more): a replay plays from this, so nothing it needs
## is dropped off the end of the recording while it plays, however long it takes.
func clip(from: float, to: float) -> Node:
	var c: Node = get_script().new()
	for id in tracks.keys():
		c.tracks[id] = (tracks[id] as Array).filter(func(s: Dictionary) -> bool: return float(s["t"]) >= from - 0.2 and float(s["t"]) <= to + 0.5)
	var within := func(e: Array) -> bool: return float(e[0]) >= from - 0.2 and float(e[0]) <= to + 0.5
	c.shots = shots.filter(within)
	c.events = events.filter(within)
	c.blasts = blasts.filter(within)
	c.things = things.filter(within)
	return c


## How far back the recording of `id` goes.
func oldest(id: int) -> float:
	var tr: Array = tracks.get(id, [])
	return float(tr[0]["t"]) if not tr.is_empty() else now()


static func find(tree: SceneTree) -> Node:
	return tree.get_first_node_in_group("replay_recorder")
