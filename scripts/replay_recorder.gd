extends Node
## Remembers the last few seconds of every player on this computer, for killcam
## replays (killcam_replay.gd): where each one stood, where they aimed, what they
## held, and every shot fired. Nothing is sent over the network: each computer
## records what it already sees.

const KEEP := 6.0        # seconds kept
const RATE := 1.0 / 30.0 # snapshot every

var tracks: Dictionary = {}   # peer id -> Array of snapshots (oldest first)
var shots: Array = []         # [t, peer id, weapon id, from, dir]
var _acc := 0.0


func _ready() -> void:
	add_to_group("replay_recorder")
	Net.weapon_fired.connect(_on_fired)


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
			"h": float(p.body_height())})
		while tr.size() > 2 and float(tr[0]["t"]) < t - KEEP:
			tr.pop_front()
	while not shots.is_empty() and float(shots[0][0]) < t - KEEP:
		shots.pop_front()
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
			out["alive"] = bool(a["alive"]) and bool(b["alive"])
			return out
	return tr[-1]


## How far back the recording of `id` goes.
func oldest(id: int) -> float:
	var tr: Array = tracks.get(id, [])
	return float(tr[0]["t"]) if not tr.is_empty() else now()


static func find(tree: SceneTree) -> Node:
	return tree.get_first_node_in_group("replay_recorder")
