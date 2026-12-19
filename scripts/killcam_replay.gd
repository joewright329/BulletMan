extends Node3D
## Killcam replay: after you die, watch the last few seconds again from just
## behind your killer: stand-in models of them and you move as they did (from
## this computer's recording, replay_recorder.gd), with their shots drawn as
## tracers, and the last moment in slow motion. Fire skips it. Made by player.gd
## when the local player dies; freed when they respawn.

const Recorder := preload("res://scripts/replay_recorder.gd")
const Chars := preload("res://scripts/art/characters.gd")
const Guns := preload("res://scripts/art/weapon_models.gd")
const GunFx := preload("res://scripts/art/gun_fx.gd")
const HitFx := preload("res://scripts/art/hit_fx.gd")
const MenuLook := preload("res://scripts/ui/menu_look.gd")
const LENGTH := 4.0        # seconds replayed at most
const SLOW_LAST := 0.8     # the last this many seconds play at half speed
const MIN_LENGTH := 1.0

var me: Node3D             # the local player who died
var killer_id := 0
var rec: Node
var t_start := 0.0         # recording time the replay starts at
var t_end := 0.0           # ...and ends at (the moment of death)
var t := 0.0               # where the replay is now
var done := false
var cam: Camera3D
var ghosts := {}           # peer id -> {"root", "model", "gun", "wid", "anim"}
var _tracers: Array = []
var _shot_i := 0
var _hidden: Array = []    # live models hidden while the replay runs
var _banner: Label
var _hold := 0.0


## Starts a replay if there is enough recorded to show. Returns null if not.
static func try_start(player: Node3D, killer: int, died_at: float, wait: float) -> Node3D:
	var r: Node = Recorder.find(player.get_tree())
	if r == null or killer == 0 or killer == player.peer_id or not r.tracks.has(killer):
		return null
	var room: float = wait - 0.9   # leave a moment before respawning
	var length := minf(LENGTH, room)
	var begin: float = maxf(died_at - length, maxf(r.oldest(killer), r.oldest(player.peer_id)))
	if died_at - begin < MIN_LENGTH:
		return null
	var kc: Node3D = load("res://scripts/killcam_replay.gd").new()
	kc.name = "KillcamReplay"
	kc.me = player
	kc.killer_id = killer
	kc.rec = r
	kc.t_start = begin
	kc.t_end = died_at
	kc.t = begin
	player.get_tree().current_scene.add_child(kc)
	return kc


func _ready() -> void:
	cam = Camera3D.new()
	cam.fov = 70.0
	add_child(cam)
	cam.current = true
	for id in [killer_id, me.peer_id]:
		_make_ghost(id)
	# Hide the live models of the two players, so only the replay ones show.
	for id in [killer_id, me.peer_id]:
		var p: Node3D = Net.player_node(id)
		if p:
			for n in [p.get_node_or_null("Look"), p.get("name_tag")]:
				if n is Node3D and (n as Node3D).visible:
					(n as Node3D).visible = false
					_hidden.append(n)
	_skip_shots_before(t_start)
	# The HUD steps aside for the replay (it has its own caption).
	for c in me.get_children():
		if c is CanvasLayer and (c as CanvasLayer).visible:
			(c as CanvasLayer).visible = false
			_hidden.append(c)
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
	var bars := ColorRect.new()  # letterbox, so it reads as a replay
	bars.color = Color(0, 0, 0, 0.0)
	layer.add_child(bars)
	for top in [true, false]:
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


func _make_ghost(id: int) -> void:
	var root := Node3D.new()
	add_child(root)
	var ch = Net.character_of(id)
	if OS.has_environment("BOT_DEBUG"):
		print("killcam ghost %d: %s" % [id, str(ch)])
	var cols: Array = load("res://scripts/player.gd").COLORS
	var col: Color = Net.team_color(id) if Net.team_of(id) >= 0 else cols[Net.slot_of(id) % cols.size()]
	var model: Node3D = Chars.build(str(ch) if ch is String and ch != "" else "chef", col)
	root.add_child(model)
	var pn: Node = Net.player_node(id)   # wear the same hat as in the match
	var look: Node = pn.get_node_or_null("Look") if pn else null
	if look and str(look.get("_hat_id")) != "":
		preload("res://scripts/art/hats.gd").put_on(model, str(look.get("_hat_id")))
	var ap: AnimationPlayer = model.get_meta("anim") if model.has_meta("anim") else null
	ghosts[id] = {"root": root, "model": model, "gun": null, "wid": "", "anim": ap, "playing": ""}


func _skip_shots_before(at: float) -> void:
	_shot_i = 0
	while _shot_i < rec.shots.size() and float(rec.shots[_shot_i][0]) < at:
		_shot_i += 1


func _process(delta: float) -> void:
	if done:
		return
	if not is_instance_valid(me):   # the match ended and its players went mid-replay
		finish()
		return
	if me.has_method("_held") and me.is_local_human() and Input.is_action_just_pressed("fire"):
		finish()  # skip
		return
	var speed := 0.5 if t > t_end - SLOW_LAST else 1.0
	t = minf(t + delta * speed, t_end)
	for id in ghosts.keys():
		_pose_ghost(int(id), delta)
	_play_shots()
	_update_tracers(delta)
	_place_camera(delta)
	_banner.modulate.a = 0.55 + 0.45 * sin(Time.get_ticks_msec() * 0.006)
	if t >= t_end:
		# Hold on the moment of death for a beat, then back to the normal killcam.
		_hold += delta
		if _hold > 0.6:
			finish()


func _pose_ghost(id: int, delta: float) -> void:
	var g: Dictionary = ghosts[id]
	var s: Dictionary = rec.sample(id, t)
	var root: Node3D = g["root"]
	if s.is_empty() or not bool(s["alive"]):
		root.visible = false
		return
	root.visible = true
	var before: Vector3 = root.global_position
	root.global_position = s["pos"]
	root.rotation.y = float(s["yaw"])
	# The gun they held.
	var wid := str(s["wid"])
	if wid != g["wid"]:
		g["wid"] = wid
		if g["gun"]:
			(g["gun"] as Node).queue_free()
		var gun: Node3D = Guns.build(wid) if Weapons_has(wid) else null
		if gun:
			root.add_child(gun)
			gun.position = Vector3(0.22, float(s["h"]) - 0.55, -0.35)
		g["gun"] = gun
	if g["gun"]:
		(g["gun"] as Node3D).rotation.x = float(s["pitch"])
	# Walk or stand, from how fast the recording moves.
	var ap: AnimationPlayer = g["anim"]
	if ap and delta > 0.0:
		var v := Vector2(root.global_position.x - before.x, root.global_position.z - before.z).length() / maxf(delta, 0.001)
		var want := "m/crouch" if bool(s["crouch"]) else ("m/run" if v > 5.0 else ("m/walk" if v > 0.6 else "m/idle"))
		if not ap.has_animation(want):
			want = "m/walk" if v > 0.6 and ap.has_animation("m/walk") else ""
		if want != "" and want != g["playing"]:
			ap.play(want, 0.15)
			g["playing"] = want


static func Weapons_has(wid: String) -> bool:
	return load("res://scripts/weapons.gd").has(wid)


func _play_shots() -> void:
	while _shot_i < rec.shots.size() and float(rec.shots[_shot_i][0]) <= t:
		var s: Array = rec.shots[_shot_i]
		_shot_i += 1
		if int(s[1]) != killer_id and int(s[1]) != me.peer_id:
			continue
		var from: Vector3 = s[3]
		var dir: Vector3 = s[4]
		# The stand-in's gun fires: flash, smoke and a spent casing (gun_fx.gd).
		var g: Dictionary = ghosts.get(int(s[1]), {})
		var gun: Node3D = g.get("gun")
		if gun and is_instance_valid(gun) and gun.is_visible_in_tree():
			var muzzle: Node3D = gun.find_child("Muzzle", true, false)
			GunFx.muzzle(muzzle if muzzle else gun, Vector3(0, 0, -0.02), str(s[2]))
			GunFx.eject(gun, str(s[2]))
		var space := get_world_3d().direct_space_state
		var q := PhysicsRayQueryParameters3D.create(from + dir * 0.5, from + dir * 120.0, 1)
		var hit := space.intersect_ray(q)
		var to: Vector3 = hit["position"] if not hit.is_empty() else from + dir * 120.0
		# Hits on the stand-in (players aren't on layer 1): stop at it if close to the line.
		var mine: Dictionary = rec.sample(me.peer_id, t)
		if not mine.is_empty() and int(s[1]) == killer_id:
			var body: Vector3 = (mine["pos"] as Vector3) + Vector3.UP * 1.2
			var along := (body - from).dot(dir)
			if along > 0.0 and along < from.distance_to(to) and (from + dir * along).distance_to(body) < 0.8:
				to = from + dir * along
				# A puff of the right colour on the stand-in (alien blue, fish yellow...).
				var ch = Net.character_of(me.peer_id)
				HitFx.blood(self, to, dir, 0.6, HitFx.blood_color(str(ch) if ch != null else ""))
		var start := from + dir * 0.6
		if gun and is_instance_valid(gun):
			var muzzle2: Node3D = gun.find_child("Muzzle", true, false)
			start = (muzzle2 if muzzle2 else gun).global_position
		_tracer(start, to)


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


## Just behind and above the killer's shoulder, looking where they aimed.
func _place_camera(delta: float) -> void:
	var s: Dictionary = rec.sample(killer_id, t)
	if s.is_empty():
		return
	var yaw := float(s["yaw"])
	var pitch := float(s["pitch"])
	var eye: Vector3 = (s["pos"] as Vector3) + Vector3.UP * (float(s["h"]) - 0.2)
	var fwd := Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var want := eye - fwd * 2.6 + right * 0.7 + Vector3.UP * 0.35
	# Keep the camera out of walls.
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(eye, want, 1)
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		want = (hit["position"] as Vector3) + (eye - want).normalized() * 0.3
	var first := cam.global_position == Vector3.ZERO
	cam.global_position = want if first else cam.global_position.lerp(want, clampf(delta * 10.0, 0.0, 1.0))
	var look := eye + fwd * 20.0
	if cam.global_position.distance_to(look) > 0.1:
		cam.look_at(look)


func finish() -> void:
	if done:
		return
	done = true
	_show_hidden()
	if is_instance_valid(me) and me.has_method("on_replay_finished"):
		me.on_replay_finished()
	queue_free()


func _exit_tree() -> void:
	_show_hidden()


func _show_hidden() -> void:
	for n in _hidden:
		if is_instance_valid(n):
			n.visible = true
	_hidden.clear()
