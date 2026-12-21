extends Node3D
## Killcam replay: after you die, watch the last few seconds again from just
## behind your killer. Everyone who was close by is played back from this
## computer's recording (replay_recorder.gd) as a stand-in fighter wearing the
## match's own look (killcam_puppet.gd + player_look.gd: same fighter, colour,
## hat, gun in their hands, same moves), with their shots, melee swings, throws,
## grenades, rockets and blasts, and the last moment in slow motion; then you
## fall. The live players, bodies and grenades are hidden while it plays, so
## nothing from "now" mixes in. Fire skips it. Made by player.gd when the local
## player dies; freed when they respawn.

const Recorder := preload("res://scripts/replay_recorder.gd")
const Puppet := preload("res://scripts/killcam_puppet.gd")
const Guns := preload("res://scripts/art/weapon_models.gd")
const GunFx := preload("res://scripts/art/gun_fx.gd")
const HitFx := preload("res://scripts/art/hit_fx.gd")
const ExplosionFx := preload("res://scripts/art/explosion_fx.gd")
const MenuLook := preload("res://scripts/ui/menu_look.gd")
const LENGTH := 4.0        # seconds replayed at most
const SLOW_LAST := 0.7     # the last this many seconds play at half speed
const SLOW_SPEED := 0.5
const HOLD := 0.8          # after the kill: watch the fall
const MARGIN := 0.25       # finish this long before the respawn
const MIN_LENGTH := 1.0
const NEARBY := 30.0       # others this close to the fight are played back too
const MAX_PUPPETS := 6

var me: Node3D             # the local player who died
var killer_id := 0
var rec: Node
var t_start := 0.0         # recording time the replay starts at
var t_end := 0.0           # ...and ends at (the moment of death)
var t := 0.0               # where the replay is now
var done := false
var cam: Camera3D
var puppets := {}          # peer id -> killcam_puppet.gd
var _tracers: Array = []
var _played_to := 0.0     # shots, moves and blasts up to this recording time are played
var _things := {}          # instance id -> stand-in grenade or rocket
var _hidden := {}          # live node -> was visible (put back at the end)
var _made: Array = []      # nodes the stand-ins left in the scene (a body, blood): freed at the end
var _collecting := false
var _banner: Label
var _hold := 0.0
var _film := ""            # KILLCAM_FILM=dir (testing): pictures of the replay + a KILLCAMLOG line
var _film_at: Array = []
var _seen := {"killer": 0, "victim": 0, "frames": 0, "victim_end": false, "killer_end": false}


## Starts a replay if there is enough recorded to show. Returns null if not.
## wait: seconds from now until the respawn. The replay is cut to fit, so the
## kill and the fall are always seen before it.
static func try_start(player: Node3D, killer: int, died_at: float, wait: float) -> Node3D:
	var r: Node = Recorder.find(player.get_tree())
	if r == null or killer == 0 or killer == player.peer_id or not r.tracks.has(killer):
		return null
	var room: float = wait - MARGIN - HOLD - SLOW_LAST * (1.0 / SLOW_SPEED - 1.0)
	var length := minf(LENGTH, room)
	var begin: float = maxf(died_at - length, maxf(r.oldest(killer), r.oldest(player.peer_id)))
	if died_at - begin < MIN_LENGTH:
		return null
	var kc: Node3D = load("res://scripts/killcam_replay.gd").new()
	kc.name = "KillcamReplay"
	kc.me = player
	kc.killer_id = killer
	kc.rec = r.clip(begin, died_at)
	kc.t_start = begin
	kc.t_end = died_at
	kc.t = begin
	player.get_tree().current_scene.add_child(kc)
	return kc


func _ready() -> void:
	process_priority = 100   # after the players, so what they show each frame is hidden again
	cam = Camera3D.new()
	cam.fov = 70.0
	cam.near = 0.05
	add_child(cam)
	cam.current = true
	get_tree().node_added.connect(_on_node_added)
	for id in _who_to_show():
		_make_puppet(id)
	_played_to = t_start
	_hide_live()
	# The HUD steps aside for the replay (it has its own caption).
	for c in me.get_children():
		if c is CanvasLayer and (c as CanvasLayer).visible:
			_hide(c)
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_banner = MenuLook.heading("KILLCAM", 34)  # the menus' gold Cinzel title
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_banner.position = Vector2(28, 58)
	layer.add_child(_banner)
	var how := MenuLook.caption("", 20, 3, Color(0.92, 0.9, 0.85), MenuLook.sans(600))
	how.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var wid := str(me.get("killed_with"))
	var wname := str(load("res://scripts/weapons.gd").def(wid).get("name", "")) if Weapons_has(wid) else ""
	how.text = (Net.name_of(killer_id) + ("  ·  " + wname if wname != "" else "")).to_upper()
	how.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	how.add_theme_constant_override("outline_size", 5)
	how.position = Vector2(30, 106)
	layer.add_child(how)
	var skip := MenuLook.caption("FIRE TO SKIP", 14, 3, Color(1, 1, 1), MenuLook.sans(500))
	skip.modulate = Color(1, 1, 1, 0.85)
	skip.anchor_left = 1.0
	skip.anchor_right = 1.0
	skip.anchor_top = 1.0
	skip.anchor_bottom = 1.0
	skip.offset_left = -150
	skip.offset_top = -36
	layer.add_child(skip)
	for top in [true, false]:   # letterbox, so it reads as a replay
		var r := ColorRect.new()
		r.color = Color(0, 0, 0, 0.85)
		r.anchor_right = 1.0
		if top:
			r.offset_bottom = 46
		else:
			r.anchor_top = 1.0
			r.anchor_bottom = 1.0
			r.offset_top = -46
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(r)
	if OS.has_environment("KILLCAM_FILM"):
		_film = OS.get_environment("KILLCAM_FILM")
		DirAccess.make_dir_recursive_absolute(_film)
		for k in [0.05, 0.4, 0.75]:
			_film_at.append(lerpf(t_start, t_end, k))
		_film_at.append(t_end - 0.05)


## The killer, you, and anyone else who was close to either of you in the replay.
func _who_to_show() -> Array:
	var ids: Array = [killer_id, me.peer_id]
	var near := {}
	for id in rec.tracks.keys():
		if int(id) in ids:
			continue
		var best := INF
		var k := 0.0
		while k <= 1.0:
			var at: float = lerpf(t_start, t_end, k)
			var s: Dictionary = rec.sample(int(id), at)
			if not s.is_empty() and bool(s["alive"]):
				for other in [killer_id, me.peer_id]:
					var o: Dictionary = rec.sample(other, at)
					if not o.is_empty():
						best = minf(best, (s["pos"] as Vector3).distance_to(o["pos"]))
			k += 0.25
		if best < NEARBY:
			near[int(id)] = best
	var others: Array = near.keys()
	others.sort_custom(func(a, b) -> bool: return near[a] < near[b])
	return ids + others.slice(0, MAX_PUPPETS - 2)


func _make_puppet(id: int) -> void:
	# Dress as the live player does (player_look.gd), so it is the same fighter.
	var pn: Node = Net.player_node(id)
	var live: Node = pn.get_node_or_null("Look") if pn else null
	var ch := str(live.get("_char_id")) if live and str(live.get("_char_id")) != "" else ""
	if ch == "":
		var c = Net.character_of(id)
		ch = str(c) if c is String and c != "" else "chef"
	var col: Color = live.get("_color") if live else Color.WHITE
	if live == null or col == Color.WHITE:
		var cols: Array = load("res://scripts/player.gd").COLORS
		col = Net.team_color(id) if Net.team_of(id) >= 0 else cols[Net.slot_of(id) % cols.size()]
	var hat := str(live.get("_hat_id")) if live else "none"
	var dirt := float(live.get("_dirt")) if live and live.get("_dirt") != null else 0.0
	var pup: Node3D = Puppet.new()
	pup.name = "Replay%d" % id
	add_child(pup)
	pup.setup(id, ch, col, hat, dirt)
	if OS.has_environment("BOT_DEBUG"):
		print("killcam stand-in %d: %s" % [id, ch])
	var s: Dictionary = rec.sample(id, t_start)
	if not s.is_empty():
		pup.pose(s, 0.0)
		pup.alive = bool(s["alive"])
	pup.look.set("_was_alive", pup.alive)   # dead at the start: no second death burst
	pup.visible = pup.alive
	puppets[id] = pup


# ---------------------------------------------------------------- hiding "now"

func _hide(n: Node) -> void:
	if n == null or not is_instance_valid(n):
		return
	if not _hidden.has(n):
		_hidden[n] = bool(n.get("visible"))
	n.set("visible", false)


## The live game goes on underneath: hide its players (their look, gun and name),
## bodies on the floor and grenades or rockets in flight. Done every frame, as
## new ones appear (and player.gd shows name tags again each frame).
func _hide_live() -> void:
	for p in get_tree().get_nodes_in_group("players"):
		for part in ["body_mesh", "gun_mesh", "left_gun_mesh", "visor"]:
			var n = p.get(part)
			if n is Node3D:
				_hide(n)
		var tag = p.get("name_tag")
		if tag is Node3D:
			(tag as Node3D).visible = false   # player.gd sets it again each frame
	for group in ["corpses", "grenades", "projectiles", "equipment_live"]:
		for n in get_tree().get_nodes_in_group(group):
			if n is Node3D and not _made.has(n) and not is_ancestor_of(n):
				_hide(n)


func _on_node_added(n: Node) -> void:
	if _collecting and n.get_parent() == get_tree().current_scene:
		_made.append(n)


func _process(delta: float) -> void:
	if done:
		return
	if not is_instance_valid(me):   # the match ended and its players went mid-replay
		finish()
		return
	if me.has_method("_held") and me.is_local_human() and Input.is_action_just_pressed("fire"):
		finish()  # skip
		return
	var speed := SLOW_SPEED if t > t_end - SLOW_LAST else 1.0
	var before := t
	t = minf(t + delta * speed, t_end)
	var dt := t - before
	if t >= t_end:
		dt = delta * SLOW_SPEED   # the fall plays on in slow motion
	_hide_live()
	_play_events()
	for id in puppets.keys():
		_pose_puppet(int(id), dt)
	_play_shots()
	_played_to = t
	_play_things()
	_update_tracers(delta)
	_place_camera(delta)
	_banner.modulate.a = 0.55 + 0.45 * sin(Time.get_ticks_msec() * 0.006)
	_check_view()
	if t >= t_end:
		_hold += delta
		if _hold > HOLD:
			finish()


func _pose_puppet(id: int, dt: float) -> void:
	var pup: Node3D = puppets[id]
	var s: Dictionary = rec.sample(id, t)
	var alive := not s.is_empty() and bool(s["alive"])
	if t >= t_end and id == me.peer_id:
		alive = false   # the moment of death: you fall
	if not s.is_empty() and alive:
		pup.pose(s, dt)
	if alive and not pup.alive:
		pup.look.set("_last_pos", pup.global_position)
		pup.look.set("_last_pos_meshy", pup.global_position)
	pup.alive = alive
	_collecting = true
	pup.step(dt)   # a death leaves a body and blood in the scene: those go at the end
	_collecting = false
	pup.visible = alive


func _play_events() -> void:
	# By time, not by place in the list: the recorder drops old entries off the front.
	for e in rec.events:
		if float(e[0]) <= _played_to or float(e[0]) > t:
			continue
		var pup: Node3D = puppets.get(int(e[1]))
		if pup and pup.alive:
			pup.look.action(str(e[2]))
	for b in rec.blasts:
		if float(b[0]) <= _played_to or float(b[0]) > t:
			continue
		ExplosionFx.play(self, b[1], 5.0)


static func Weapons_has(wid: String) -> bool:
	return load("res://scripts/weapons.gd").has(wid)


func _play_shots() -> void:
	for s in rec.shots:
		if float(s[0]) <= _played_to or float(s[0]) > t:
			continue
		var shooter: Node3D = puppets.get(int(s[1]))
		if shooter == null or not shooter.alive:
			continue
		var from: Vector3 = s[3]
		var dir: Vector3 = (s[4] as Vector3).normalized()
		# The stand-in's gun fires: flash, smoke and a spent casing (gun_fx.gd).
		var gun: Node3D = shooter.look.get("gun")
		var muzzle: Node3D = null
		if gun and is_instance_valid(gun) and gun.is_visible_in_tree():
			muzzle = gun.find_child("Muzzle", true, false)
			GunFx.muzzle(muzzle if muzzle else gun, Vector3(0, 0, -0.02), str(s[2]))
			GunFx.eject(gun, str(s[2]))
		var space := get_world_3d().direct_space_state
		var q := PhysicsRayQueryParameters3D.create(from + dir * 0.5, from + dir * 120.0, 1)
		var hit := space.intersect_ray(q)
		var to: Vector3 = hit["position"] if not hit.is_empty() else from + dir * 120.0
		# Stand-ins aren't on the physics layers: a shot that passes through one's
		# body stops there, with blood (and a flinch) on them.
		var hit_pup: Node3D = null
		for other in puppets.values():
			if other == shooter or not other.alive:
				continue
			var at := _ray_body(from, dir, other)
			if at != Vector3.INF and from.distance_to(at) < from.distance_to(to):
				to = at
				hit_pup = other
		if hit_pup:
			var ch := str(hit_pup.get_meta("character", ""))
			HitFx.blood(self, to, dir, 0.6, HitFx.blood_color(ch))
			_collecting = true
			hit_pup.look.add_stain(to, dir)
			_collecting = false
		var start := from + dir * 0.6
		if gun and is_instance_valid(gun):
			start = (muzzle if muzzle else gun).global_position
		_tracer(start, to)


## Where a shot from `from` along `dir` first touches a stand-in's body (a
## standing capsule), or Vector3.INF if it misses.
func _ray_body(from: Vector3, dir: Vector3, pup: Node3D) -> Vector3:
	var base: Vector3 = pup.global_position
	var top: float = pup.body_height()
	var flat_from := Vector2(from.x - base.x, from.z - base.z)
	var flat_dir := Vector2(dir.x, dir.z)
	var along := -flat_from.dot(flat_dir) / maxf(flat_dir.length_squared(), 0.0001)
	if along <= 0.0:
		return Vector3.INF
	var p := from + dir * along
	if Vector2(p.x - base.x, p.z - base.z).length() > 0.45 or p.y < base.y - 0.05 or p.y > base.y + top + 0.1:
		return Vector3.INF
	return p


## Grenades and rockets in flight, as they were.
func _play_things() -> void:
	var now_things: Dictionary = rec.things_at(t) if t < t_end else {}
	for id in _things.keys():
		if not now_things.has(id):
			(_things[id] as Node).queue_free()
			_things.erase(id)
	for id in now_things.keys():
		var d: Array = now_things[id]
		if not _things.has(id):
			var kind := str(d[0])
			var n: Node3D
			if kind.begins_with("g:"):
				var g := kind.substr(2)
				n = Guns.build_grenade(g if g != "bouncer" else "frag")
			else:
				n = _rocket(kind.substr(2))
			add_child(n)
			_things[id] = n
		var node: Node3D = _things[id]
		node.global_transform = Transform3D(d[2], d[1])


func _rocket(wid: String) -> Node3D:
	var root := Node3D.new()
	var mesh := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	var bolt: bool = load("res://scripts/weapons.gd").type_of(wid) == "bolt" if Weapons_has(wid) else false
	cm.top_radius = 0.02 if bolt else 0.05
	cm.bottom_radius = 0.03 if bolt else 0.09
	cm.height = 0.6 if bolt else 0.5
	cm.radial_segments = 6
	mesh.mesh = cm
	mesh.rotation_degrees.x = -90
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.5, 0.35, 0.2) if bolt else Color(0.9, 0.5, 0.2)
	m.emission_enabled = not bolt
	m.emission = Color(1.0, 0.6, 0.2)
	mesh.material_override = m
	root.add_child(mesh)
	return root


## A tracer like the live game's (player.gd _draw_tracer): a thin glowing streak.
func _tracer(a: Vector3, b: Vector3) -> void:
	var length := a.distance_to(b)
	if length < 0.1:
		return
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.025, 0.025, length)
	m.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.85, 0.4, 0.9)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.85, 0.4)
	mat.emission_energy_multiplier = 3.0
	m.material_override = mat
	add_child(m)
	m.global_transform = Transform3D(Basis.looking_at((b - a).normalized(), Vector3.UP), (a + b) * 0.5)
	_tracers.append([m, 0.12])


func _update_tracers(delta: float) -> void:
	for tr in _tracers:
		tr[1] -= delta
		var m: MeshInstance3D = tr[0]
		(m.material_override as StandardMaterial3D).albedo_color.a = clampf(float(tr[1]) / 0.12, 0.0, 1.0) * 0.9
		if float(tr[1]) <= 0.0:
			m.queue_free()
	_tracers = _tracers.filter(func(tr) -> bool: return float(tr[1]) > 0.0)


## Just behind and above the killer's shoulder, turned so that both the killer
## and you are in the picture: it looks between where they aimed and where you
## were, more towards you as the kill comes.
func _place_camera(delta: float) -> void:
	var s: Dictionary = rec.sample(killer_id, minf(t, t_end))
	if s.is_empty():
		return
	var yaw := float(s["yaw"])
	var pitch := float(s["pitch"])
	var eye: Vector3 = (s["pos"] as Vector3) + Vector3.UP * (float(s["h"]) - 0.2)
	var fwd := Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
	var look_pt := eye + fwd * 20.0
	var mine: Dictionary = rec.sample(me.peer_id, minf(t, t_end))
	var fov := 70.0
	if not mine.is_empty():
		var you: Vector3 = (mine["pos"] as Vector3) + Vector3.UP * 1.1
		var dist := maxf(eye.distance_to(you), 1.0)
		# From halfway between their aim and you, to right at you for the kill.
		var near_end := clampf((t - (t_end - 1.5)) / 1.2, 0.0, 1.0)
		look_pt = (eye + fwd * dist).lerp(you, 0.5 + 0.5 * near_end)
		# A long shot zooms in, so you aren't a speck when it lands.
		fov = lerpf(70.0, clampf(70.0 * 9.0 / dist, 24.0, 70.0), near_end)
	cam.fov = lerpf(cam.fov, fov, clampf(delta * 4.0, 0.0, 1.0))
	var view := (look_pt - eye)
	view = view.normalized() if view.length() > 0.05 else fwd
	var right := view.cross(Vector3.UP)
	right = right.normalized() if right.length() > 0.05 else Vector3(cos(yaw), 0, -sin(yaw))
	# Zoomed in for a long shot, the camera comes in close over the shoulder so
	# the killer's back doesn't fill the narrow picture.
	var back := lerpf(2.6, 1.3, clampf((70.0 - fov) / 35.0, 0.0, 1.0))
	var want := eye - view * back + right * 0.7 + Vector3.UP * 0.35
	# Keep the camera out of walls; pressed right up to the killer, go over their head instead.
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(eye, want, 1)
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		want = (hit["position"] as Vector3) + (eye - want).normalized() * 0.3
		if want.distance_to(eye) < 1.0:
			var over := eye + Vector3.UP * 1.1 - view * 0.9
			var q2 := PhysicsRayQueryParameters3D.create(eye, over, 1)
			var hit2 := space.intersect_ray(q2)
			want = over if hit2.is_empty() else (hit2["position"] as Vector3) + (eye - over).normalized() * 0.3
	var first := cam.global_position == Vector3.ZERO
	var follow := clampf(delta * 10.0, 0.0, 1.0)
	cam.global_position = want if first else cam.global_position.lerp(want, follow)
	if cam.global_position.distance_to(look_pt) > 0.1:
		var face := Transform3D().looking_at(look_pt - cam.global_position, Vector3.UP).basis
		cam.global_basis = face if first else Basis(cam.global_basis.get_rotation_quaternion().slerp(face.get_rotation_quaternion(), follow))


## Testing (KILLCAM_FILM): how often the killer and you are in the picture, and
## pictures at a few moments.
func _check_view() -> void:
	if _film == "":
		return
	_seen["frames"] += 1
	var k := _in_view(killer_id)
	var v := _in_view(me.peer_id)
	_seen["killer"] += 1 if k else 0
	_seen["victim"] += 1 if v else 0
	if t >= t_end - 0.1 and t < t_end:
		_seen["victim_end"] = v or bool(_seen["victim_end"])
		_seen["killer_end"] = k or bool(_seen["killer_end"])
		if puppets.has(killer_id) and puppets.has(me.peer_id):
			_seen["dist"] = (puppets[killer_id] as Node3D).global_position.distance_to((puppets[me.peer_id] as Node3D).global_position)
	if not _film_at.is_empty() and t >= float(_film_at[0]):
		_film_at.pop_front()
		_snap("%.2f" % (t - t_end))
	if t >= t_end and _hold > 0.5 and _hold - get_process_delta_time() <= 0.5:
		_snap("fall")


func _in_view(id: int) -> bool:
	var pup: Node3D = puppets.get(id)
	if pup == null or not pup.visible:
		return false
	var at: Vector3 = pup.global_position + Vector3.UP * 1.1
	if cam.is_position_behind(at):
		return false
	var sp := cam.unproject_position(at)
	var vp := get_viewport().get_visible_rect().size
	if sp.x < 0 or sp.y < 46 or sp.x > vp.x or sp.y > vp.y - 46:
		return false
	var q := PhysicsRayQueryParameters3D.create(cam.global_position, at, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _snap(label: String) -> void:
	var f := "%s/kc_%d_%s.png" % [_film, int(t_end * 1000.0), label]
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(f)


func finish() -> void:
	if done:
		return
	done = true
	if _film != "" and _seen["frames"] > 0:
		var n := float(_seen["frames"])
		var pk := Net.player_node(killer_id)
		print("KILLCAMLOG dist=%.1f killer=%d with=%s length=%.2f shown=%d killer_seen=%.2f victim_seen=%.2f victim_at_kill=%s killer_at_kill=%s chars=%s/%s live=%s/%s" % [
			float(_seen.get("dist", -1.0)), killer_id, str(me.get("killed_with")), t_end - t_start, puppets.size(), _seen["killer"] / n, _seen["victim"] / n,
			_seen["victim_end"], _seen["killer_end"],
			str(puppets[killer_id].get_meta("character")), str(puppets[me.peer_id].get_meta("character")),
			str(pk.get_node("Look").get("_char_id")) if pk and pk.has_node("Look") else "?", str(me.get_node("Look").get("_char_id")) if me.has_node("Look") else "?"])
	_show_hidden()
	if is_instance_valid(me) and me.has_method("on_replay_finished"):
		me.on_replay_finished()
	queue_free()


func _exit_tree() -> void:
	_show_hidden()
	if rec and is_instance_valid(rec) and not rec.is_inside_tree():
		rec.free()   # this replay's own copy of the recording
	for n in _made:
		if is_instance_valid(n):
			n.queue_free()
	_made.clear()


func _show_hidden() -> void:
	for n in _hidden.keys():
		if is_instance_valid(n):
			n.set("visible", _hidden[n])
	_hidden.clear()
