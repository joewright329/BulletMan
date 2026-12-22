extends Node
## Dresses a player in its character model and gun model, and keeps them in step
## with the gameplay code without that code needing to know about them:
## - body_mesh stays the node gameplay scales (crouch) and fades (camo); its own
##   capsule mesh is removed and the character model mirrors its scale/transparency.
## - gun_mesh keeps its node; the gun model for the current weapon hangs under it.
## - simple walk animation (legs and arms swing with speed, right arm holds the gun).
##
## In player.gd:  const Look := preload("res://scripts/art/player_look.gd")
##                Look.attach(self)                 # end of _ready()
##                Look.hit_fx(self, start, end)     # where a shot lands

const Chars := preload("res://scripts/art/characters.gd")
const Guns := preload("res://scripts/art/weapon_models.gd")
const Fx := preload("res://scripts/art/hit_fx.gd")
const Ragdoll := preload("res://scripts/art/ragdoll.gd")
const SurfaceFx := preload("res://scripts/art/surface_fx.gd")
const Hats := preload("res://scripts/art/hats.gd")
const FpHands := preload("res://scripts/art/fp_hands.gd")
const GunGrip := preload("res://scripts/art/gun_grip.gd")
const FpView := preload("res://scripts/art/fp_view.gd")
const GRIME := preload("res://shaders/battle_grime.gdshader")
const SHIMMER := preload("res://shaders/shield_shimmer.gdshader")
const Profile := preload("res://scripts/profile.gd")

var p: Node3D
var model: Node3D
var gun: Node3D
var _char_id := ""
var _color := Color.WHITE
var _gun_id := ""
var _walk := 0.0
var _last_pos := Vector3.ZERO
var _stains: Array[Node3D] = []   # blood that stays on the character until respawn
var _was_alive := true
var _last_hit_dir := Vector3.ZERO
const MAX_STAINS := 14
var _meshes: Array[GeometryInstance3D] = []
var _gun_meshes: Array[GeometryInstance3D] = []
var _hat_id := ""


static func attach(player: Node3D) -> Node:
	var look := new()
	look.name = "Look"
	look.p = player
	player.add_child(look)
	return look


## Called on every peer where a shot ends: red splatter on players, dust on walls.
static func hit_fx(player: Node3D, start: Vector3, end: Vector3) -> void:
	var dir := (end - start).normalized()
	var root: Node = player.get_tree().current_scene
	for other in player.get_tree().get_nodes_in_group("players"):
		if _on_body(other, end):
			var look: Node = other.get_node_or_null("Look")
			var col: Color = Fx.blood_color(look.get("_char_id")) if look else Fx.RED
			var on_head := false
			if other.has_method("body_height"):
				var zone := 0.7 if look and look.has_method("_big_heads") and look._big_heads() else 0.38
				on_head = end.y - (other as Node3D).global_position.y > float(other.body_height()) - zone
			Fx.blood(root, end, dir, 1.7 if on_head else 1.0, col)
			if on_head:   # a headshot sprays up and out as well
				Fx.blood(root, end, (dir + Vector3.UP * 0.8).normalized(), 0.7, col)
			if look and look.has_method("add_stain"):
				look.add_stain(end, dir)
			return
	SurfaceFx.hit(root, start, end)   # holes, sparks, sand, splinters, glass by surface


static func _on_body(other: Node, at: Vector3) -> bool:
	if not (other is Node3D):
		return false
	var base: Vector3 = (other as Node3D).global_position
	var flat := Vector2(at.x - base.x, at.z - base.z).length()
	return flat < 0.65 and at.y > base.y - 0.1 and at.y < base.y + 2.1


func _ready() -> void:
	_last_pos = p.global_position
	var body: MeshInstance3D = p.get("body_mesh")
	var visor: MeshInstance3D = p.get("visor")
	if body:
		body.mesh = null
	if visor:
		visor.mesh = null
	var gm: MeshInstance3D = p.get("gun_mesh")
	if gm:
		gm.mesh = null


func _wanted_character() -> String:
	if p.has_meta("character"):
		return str(p.get_meta("character"))
	var net := get_node_or_null("/root/Net")
	var pid = p.get("peer_id")
	if net and net.has_method("character_of") and pid != null:
		var c = net.character_of(pid)
		if c is String and c in Chars.IDS:
			return c
	var slot := 0
	if net and pid != null and net.has_method("slot_of"):
		slot = int(net.slot_of(pid))
	return Chars.IDS[(slot * 2) % Chars.IDS.size()]


## The hat this player wears: your own from your profile, other players' from
## the lobby (they sent theirs when they joined), bots get one each.
func _wanted_hat() -> String:
	if p.has_meta("hat"):
		return str(p.get_meta("hat"))
	var pid = p.get("peer_id")
	var net := get_node_or_null("/root/Net")
	if pid == null or net == null or not p.is_inside_tree():
		return "none"
	if net.has_method("is_ai") and net.is_ai(int(pid)):
		return Hats.IDS[1 + absi(int(pid) * 7919) % (Hats.IDS.size() - 1)]
	if multiplayer.has_multiplayer_peer() and int(pid) == multiplayer.get_unique_id():
		return Profile.hat()
	var lobby: Node = get_tree().current_scene.get_node_or_null("Lobby") if get_tree().current_scene else null
	if lobby and lobby.has_method("hat_of"):
		return lobby.hat_of(int(pid))
	return "none"


func _body_color() -> Color:
	var body: MeshInstance3D = p.get("body_mesh")
	if body and body.material_override is StandardMaterial3D:
		return (body.material_override as StandardMaterial3D).albedo_color
	return Color.WHITE


func _rebuild_model() -> void:
	if model:
		model.queue_free()
	var body: MeshInstance3D = p.get("body_mesh")
	model = Chars.build(_char_id, _color)
	# body_mesh sits at the body's centre (0.9 m); the model's origin is its feet.
	body.add_child(model)
	model.position = Vector3(0, -0.9, 0)
	_meshes.clear()
	_collect(model)
	_wear_grime(model)
	_dimmed = false


func _collect(n: Node) -> void:
	if n is GeometryInstance3D:
		_meshes.append(n)
	for c in n.get_children():
		_collect(c)


func _rebuild_gun(wid: String) -> void:
	if gun:
		gun.queue_free()
	gun = Guns.build(wid)
	var gm: MeshInstance3D = p.get("gun_mesh")
	gm.add_child(gun)
	gun.position = Vector3(0, -0.02, 0.0)
	_gun_meshes.clear()
	for c in gun.get_children():
		if c is GeometryInstance3D:
			_gun_meshes.append(c)


func _process(delta: float) -> void:
	var body: MeshInstance3D = p.get("body_mesh")
	if body == null:
		return
	var want := _wanted_character()
	var col := _body_color()
	if want != _char_id or not col.is_equal_approx(_color) or model == null:
		_char_id = want
		_color = col
		_rebuild_model()
		_gun_id = ""
		_hat_id = ""
	var hat := _wanted_hat()
	if hat != _hat_id:
		_hat_id = hat
		Hats.put_on(model, hat)
		_meshes.clear()
		_collect(model)
	var weapons = p.get("weapons")
	var active = p.get("active")
	if weapons is Array and active != null and int(active) < weapons.size():
		var wid := str(weapons[int(active)])
		if wid != _gun_id:
			_gun_id = wid
			_rebuild_gun(wid)
	# Mirror camo fade onto every part.
	var t := body.transparency
	for m in _meshes:
		if is_instance_valid(m):
			m.transparency = t
	var gt: float = (p.get("gun_mesh") as GeometryInstance3D).transparency
	for m in _gun_meshes:
		if is_instance_valid(m):
			m.transparency = gt
	_animate(delta)
	_track_life()
	_update_grime(delta)
	_update_ground(delta, t)
	_update_fp_arms()


func _animate(delta: float) -> void:
	var pos := p.global_position
	var v := (pos - _last_pos) / maxf(delta, 0.001)
	_last_pos = pos
	var speed := Vector2(v.x, v.z).length()
	var grounded: bool = p.looks_grounded() if p.has_method("looks_grounded") else true
	_walk += delta * clampf(speed, 0.0, 9.0) * 1.6
	var swing := sin(_walk) * clampf(speed / 6.0, 0.0, 1.0) * (1.0 if grounded else 0.2)
	if model.has_meta("meshy"):
		_animate_meshy(delta, speed, grounded)
		return
	var hips := model.get_node_or_null("Hips")
	if hips == null:
		return
	var leg_l: Node3D = hips.get_node("LegL")
	var leg_r: Node3D = hips.get_node("LegR")
	var arm_l: Node3D = hips.get_node("Torso/ArmL")
	var arm_r: Node3D = hips.get_node("Torso/ArmR")
	leg_l.rotation.x = swing * 0.7
	leg_r.rotation.x = -swing * 0.7
	if not grounded:  # tuck legs in the air
		leg_l.rotation.x = -0.4
		leg_r.rotation.x = 0.3
	# Both arms up holding the gun; a little bob while walking.
	var aim := 0.0
	var head: Node3D = p.get("head")
	if head:
		aim = head.rotation.x
	arm_r.rotation = Vector3(-1.45 + aim + swing * 0.05, 0, 0)
	arm_l.rotation = Vector3(-1.3 + aim + swing * 0.05, 0, 0.45)
	var torso: Node3D = hips.get_node("Torso")
	torso.rotation.x = aim * 0.25


## Meshy models. Locomotion picks a looping move from how the player moves
## (idle, walk, back, strafe, run, sprint, crouch, airborne); actions play once
## over it (throw, melee, reload, body/head hit). While moving or standing the
## arms are bent onto the gun (two-bone IK) and pitched with the aim.
## Big Heads scales the head bone.
var _skel_ids := {}
var _oneshot := ""          # action move playing now
var _oneshot_left := 0.0
var _air_t := 0.0
var _hooked := false
var _tree: AnimationTree = null
var _blend := Vector2.ZERO
var _land := 0.0
const UPPER := ["Spine01", "Spine02", "neck", "Head", "headfront", "head_end", "LeftShoulder", "LeftArm",
	"LeftForeArm", "LeftHand", "RightShoulder", "RightArm", "RightForeArm", "RightHand"]

const ONESHOT_TIME := {"throw": 0.7, "melee": 0.55, "reload": 1.2, "hit": 0.35, "hit2": 0.35, "headhit": 0.4, "headhit2": 0.4, "jump": 0.6, "flaggrab": 0.5,
	"wave": 3.0, "shrug": 2.0, "bow": 4.0, "fistpump": 1.5}


func _hook_net() -> void:
	_hooked = true
	var net := get_node_or_null("/root/Net")
	if net == null:
		return
	var mine := func(pid: int) -> bool: return pid == p.get("peer_id")
	net.melee_swung.connect(func(pid: int) -> void: if mine.call(pid): action("melee"))
	net.reload_started.connect(func(pid: int, _w: String) -> void: if mine.call(pid): action("reload"))
	net.jumped.connect(func(pid: int) -> void: if mine.call(pid): action("jump"))
	if net.has_signal("emoted"):
		net.emoted.connect(func(pid: int, move: String) -> void: if mine.call(pid): action(move))
	# A grenade appearing with this player as its thrower = a throw.
	get_tree().node_added.connect(func(n: Node) -> void:
		if n is RigidBody3D and n.get("thrower") != null and n.get("kind") != null and n.get("thrower") == p.get("peer_id"):
			action("throw"))


## Plays an action move once over the current locomotion (any peer).
func action(move: String) -> void:
	if model == null or not model.has_meta("meshy"):
		return
	var ap: AnimationPlayer = model.get_meta("anim") if model.has_meta("anim") else null
	if ap == null or not ap.has_animation("m/" + move):
		return
	if move == "jump":
		return   # the air pose comes from the jump layer
	if _oneshot in ["throw", "melee"] and move.begins_with("hit"):
		return   # don't cut a swing short for a flinch
	if _tree == null or not is_instance_valid(_tree):
		return
	var want: float = ONESHOT_TIME.get(move, 0.6)
	var length := ap.get_animation("m/" + move).length
	_oneshot = move
	_oneshot_left = want
	var bt := _tree.tree_root as AnimationNodeBlendTree
	(bt.get_node("act_anim") as AnimationNodeAnimation).animation = "m/" + move
	var rate := clampf(length / want, 0.8, 3.0) if not move.begins_with("hit") and not move.begins_with("head") else 1.3
	_tree.set("parameters/act_rate/scale", rate)
	_tree.set("parameters/act/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


func _animate_meshy(delta: float, speed: float, grounded: bool) -> void:
	var ap: AnimationPlayer = model.get_meta("anim") if model.has_meta("anim") else null
	var sk: Skeleton3D = model.get_meta("skeleton") if model.has_meta("skeleton") else null
	if ap == null or sk == null:
		return
	if not _hooked:
		_hook_net()
	if _tree == null or not is_instance_valid(_tree) or _tree.get_parent() != ap.get_parent():
		_build_tree(ap)
		_skel_ids.clear()
		for b in ["LeftArm", "LeftForeArm", "RightArm", "RightForeArm", "Head", "Spine01", "Spine02", "neck", "Hips"]:
			_skel_ids[b] = sk.find_bone(b)
	# The player squashes body_mesh when crouching; the crouch move already does that.
	var crouching := bool(p.get("crouching"))
	var body: Node3D = p.get("body_mesh")
	model.scale.y = (1.0 / maxf(body.scale.y, 0.2)) if (body and ap.has_animation("m/crouch")) else 1.0
	var was_air := _air_t > 0.25
	_air_t = 0.0 if grounded else _air_t + delta
	if was_air and grounded:
		_land = 1.0   # a short dip on landing
	_land = maxf(_land - delta * 4.0, 0.0)
	model.position.y = -0.9 - 0.09 * sin(_land * PI)
	# Movement relative to where the player faces (-Z), as a point in the
	# 8-way blend: x = sideways (right +), y = forwards (walk 1, run 2, back -1).
	var v := (p.global_position - _last_pos_meshy) / maxf(delta, 0.001)
	_last_pos_meshy = p.global_position
	var f := v.dot(-p.global_basis.z)
	var sd := v.dot(p.global_basis.x)
	var want := Vector2.ZERO
	if speed > 0.4:
		var y := f / 2.8 if f >= 0.0 else f / 3.0
		if y > 1.0:
			y = 1.0 + clampf((f - 2.8) / 3.7, 0.0, 1.0)
		want = Vector2(clampf(sd / 3.0, -1.0, 1.0), clampf(y, -1.0, 2.0))
	_blend = _blend.lerp(want, clampf(delta * 10.0, 0.0, 1.0))
	_tree.set("parameters/move/blend_position", _blend)
	var mag := _blend.length()
	var expect := 2.8 if mag <= 1.0 else 2.8 + (mag - 1.0) * 3.7
	_tree.set("parameters/move_rate/scale", clampf(speed / expect, 0.6, 1.6) if speed > 0.4 else 1.0)
	var sprinting := bool(p.get("sprinting")) and speed > 0.5 and grounded
	_fade("sprint", 1.0 if sprinting else 0.0, delta)
	_tree.set("parameters/sprint_rate/scale", clampf(speed / 8.0, 0.7, 1.4))
	_fade("crouch", 1.0 if crouching else 0.0, delta)
	_tree.set("parameters/crouch_rate/scale", clampf(speed / 2.0, 0.0, 1.5) if speed > 0.3 else 0.0)
	_fade("air", 1.0 if _air_t > 0.15 else 0.0, delta)
	# Crouching at speed = a slide (others only see crouching + speed).
	_fade("sliding", 1.0 if (crouching and speed > 4.5 and grounded) else 0.0, delta * 1.5)
	if ap.has_animation("m/slide"):
		_tree.set("parameters/slideseek/seek_request", ap.get_animation("m/slide").length * 0.4)
	if ap.has_animation("m/jump"):
		_tree.set("parameters/jumpseek/seek_request", ap.get_animation("m/jump").length * 0.45)
	var hold := not sprinting
	if _oneshot != "":
		_oneshot_left -= delta
		hold = false
		if _oneshot_left <= 0.0:
			_oneshot = ""
	_tree.advance(delta)
	_aim_spine(sk)
	var aim := 0.0
	var head: Node3D = p.get("head")
	if head:
		aim = head.rotation.x
	# Hands on the gun: right hand at a grip point in front of the chest, left
	# hand further along the barrel, both pitched with the aim (two-bone IK).
	# Skeleton space: the model faces +Z there and its right is -X.
	var ra: int = _skel_ids.get("RightArm", -1)
	var la: int = _skel_ids.get("LeftArm", -1)
	if hold and ra >= 0 and la >= 0:
		var fwd := Vector3(0, 0, 1).rotated(Vector3.RIGHT, -aim)
		var rs := sk.get_bone_global_pose(ra).origin
		var ls := sk.get_bone_global_pose(la).origin
		var reach := _arm_len(sk, ra) + _arm_len(sk, _skel_ids.get("RightForeArm", -1))
		var width := absf(rs.x - ls.x)
		var grip := rs + Vector3(width * 0.42, -reach * 0.36, 0) + fwd * reach * 0.42
		var support := grip + fwd * reach * 0.55 + Vector3(width * 0.06, reach * 0.08, 0)
		_two_bone(sk, ra, _skel_ids.get("RightForeArm", -1), grip, Vector3(-0.6, -1, -0.2))
		if not _carrying():
			_two_bone(sk, la, _skel_ids.get("LeftForeArm", -1), support, Vector3(0.6, -1, -0.2))
		# Now the gun sits in the right hand; put the left hand on its foregrip and
		# turn both hands so the fingers wrap the gun.
		if _place_gun(sk) and gun:
			var to_sk := sk.global_transform.affine_inverse()
			# The hand bone starts at the wrist: aim the wrist so the palm, not the
			# wrist, ends up cupping the barrel from below and slightly left.
			var gbw := gun.global_basis.orthonormalized()
			var palm_dir := (-gbw.z * 0.5 + gbw.x * 0.8 + gbw.y * 0.2).normalized()
			var fg := to_sk * (_foregrip_world() - palm_dir * 0.06 + gbw.y * 0.015)
			if not _carrying():
				_two_bone(sk, la, _skel_ids.get("LeftForeArm", -1), fg, Vector3(0.6, -1, -0.2))
			_wrap_hands(sk, to_sk.basis * gun.global_basis.orthonormalized())
	if _carrying() and la >= 0:
		# Flag over the left shoulder: hand just in front of the shoulder.
		var ls := sk.get_bone_global_pose(la).origin
		var reach := _arm_len(sk, la) + _arm_len(sk, _skel_ids.get("LeftForeArm", -1))
		var hand_at := ls + Vector3(0.05, -reach * 0.15, reach * 0.42)
		_two_bone(sk, la, _skel_ids.get("LeftForeArm", -1), hand_at, Vector3(0.7, -1, -0.3))
		_place_flag(sk)
	if not (hold and ra >= 0 and la >= 0):
		_place_gun(sk)
	var hb: int = _skel_ids.get("Head", -1)
	if hb >= 0:
		var net := get_node_or_null("/root/Net")
		var big: bool = net != null and net.has_method("has_mod") and net.has_mod("big_head")
		sk.set_bone_pose_scale(hb, Vector3.ONE * (2.4 if big else 1.0))

var _last_pos_meshy := Vector3.ZERO


## Builds the layered animation: legs from an 8-way blend (idle, walk, run,
## back, strafe left/right), crouch and sprint cross-fades, a held jump pose in
## the air, and one-shot actions on the upper body only (the legs keep going).
func _build_tree(ap: AnimationPlayer) -> void:
	if _tree and is_instance_valid(_tree):
		_tree.queue_free()
	var bt := AnimationNodeBlendTree.new()
	var bs := AnimationNodeBlendSpace2D.new()
	bs.min_space = Vector2(-1.0, -1.0)
	bs.max_space = Vector2(1.0, 2.0)
	var pts := {"idle": Vector2(0, 0), "walk": Vector2(0, 1), "run": Vector2(0, 2), "back": Vector2(0, -1),
		"strafe": Vector2(-1, 0), "strafe_r": Vector2(1, 0),
		"runfl": Vector2(-1, 1.6), "runfr": Vector2(1, 1.6), "runbl": Vector2(-1, -1), "runbr": Vector2(1, -1)}
	for k in pts:
		if ap.has_animation("m/" + k):
			bs.add_blend_point(_anim_node("m/" + k), pts[k], -1, StringName(k))
	bt.add_node("move", bs, Vector2(0, 0))
	bt.add_node("move_rate", AnimationNodeTimeScale.new(), Vector2(200, 0))
	bt.connect_node("move_rate", 0, "move")
	var last := "move_rate"
	for layer in ["crouch", "sprint"]:
		if not ap.has_animation("m/" + layer):
			continue
		bt.add_node(layer + "_anim", _anim_node("m/" + layer), Vector2(200, 200))
		bt.add_node(layer + "_rate", AnimationNodeTimeScale.new(), Vector2(400, 200))
		bt.connect_node(layer + "_rate", 0, layer + "_anim")
		bt.add_node(layer, AnimationNodeBlend2.new(), Vector2(600, 0))
		bt.connect_node(layer, 0, last)
		bt.connect_node(layer, 1, layer + "_rate")
		last = layer
	for held in [["slide", "slideseek", "sliding"]]:
		if not ap.has_animation("m/" + held[0]):
			continue
		bt.add_node(held[0] + "_anim", _anim_node("m/" + held[0]), Vector2(600, 300))
		bt.add_node(held[1], AnimationNodeTimeSeek.new(), Vector2(800, 300))
		bt.connect_node(held[1], 0, held[0] + "_anim")
		bt.add_node(held[2], AnimationNodeBlend2.new(), Vector2(900, 0))
		bt.connect_node(held[2], 0, last)
		bt.connect_node(held[2], 1, held[1])
		last = held[2]
	if ap.has_animation("m/jump"):
		bt.add_node("jump_anim", _anim_node("m/jump"), Vector2(600, 200))
		bt.add_node("jumpseek", AnimationNodeTimeSeek.new(), Vector2(800, 200))
		bt.connect_node("jumpseek", 0, "jump_anim")
		bt.add_node("air", AnimationNodeBlend2.new(), Vector2(1000, 0))
		bt.connect_node("air", 0, last)
		bt.connect_node("air", 1, "jumpseek")
		last = "air"
	var act := AnimationNodeOneShot.new()
	act.fadein_time = 0.12
	act.fadeout_time = 0.2
	act.filter_enabled = true
	for b in UPPER:
		act.set_filter_path(NodePath("Armature/Skeleton3D:" + b), true)
	bt.add_node("act_anim", _anim_node("m/idle"), Vector2(800, 400))
	bt.add_node("act_rate", AnimationNodeTimeScale.new(), Vector2(1000, 400))
	bt.connect_node("act_rate", 0, "act_anim")
	bt.add_node("act", act, Vector2(1200, 0))
	bt.connect_node("act", 0, last)
	bt.connect_node("act", 1, "act_rate")
	bt.connect_node("output", 0, "act")
	_tree = AnimationTree.new()
	_tree.name = "LayeredAnim"
	ap.get_parent().add_child(_tree)
	_tree.tree_root = bt
	_tree.anim_player = _tree.get_path_to(ap)
	_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_tree.active = true


static func _anim_node(anim: String) -> AnimationNodeAnimation:
	var n := AnimationNodeAnimation.new()
	n.animation = anim
	return n


## Eases a Blend2 layer towards on (1) or off (0).
func _fade(layer: String, target: float, delta: float) -> void:
	var key := "parameters/%s/blend_amount" % layer
	var cur = _tree.get(key)
	if cur == null:
		return
	_tree.set(key, move_toward(float(cur), target, delta * 6.0))


## Upper back, neck and head lean with the aim, so the whole upper body looks
## where the player looks (the arms then reach for the gun from there).
func _aim_spine(sk: Skeleton3D) -> void:
	var head: Node3D = p.get("head")
	if head == null:
		return
	var aim := head.rotation.x
	for pair in [["Spine01", 0.25], ["Spine02", 0.35], ["neck", 0.25]]:
		var b: int = _skel_ids.get(pair[0], -1)
		if b < 0:
			continue
		var parent := sk.get_bone_parent(b)
		var pg: Basis = sk.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis.IDENTITY
		var g: Basis = pg * Basis(sk.get_bone_pose_rotation(b))
		var want := Basis(Vector3.RIGHT, -aim * float(pair[1])) * g
		sk.set_bone_pose_rotation(b, (pg.inverse() * want).get_rotation_quaternion())


func _arm_len(sk: Skeleton3D, b: int) -> float:
	if b < 0:
		return 0.25
	for c in sk.get_bone_children(b):
		return sk.get_bone_rest(c).origin.length()
	return 0.25


## Bends upper arm u and forearm f so the hand reaches target (skeleton space);
## the elbow bends towards pole.
func _two_bone(sk: Skeleton3D, u: int, f: int, target: Vector3, pole: Vector3) -> void:
	if u < 0 or f < 0:
		return
	var a := _arm_len(sk, u)
	var b := _arm_len(sk, f)
	var sh := sk.get_bone_global_pose(u).origin
	var to := target - sh
	var d := clampf(to.length(), 0.05, (a + b) * 0.999)
	var dir := to.normalized()
	# Elbow: distance x along dir, h off it towards the pole.
	var x := (a * a - b * b + d * d) / (2.0 * d)
	var h := sqrt(maxf(a * a - x * x, 0.0))
	var side := (pole - dir * pole.dot(dir)).normalized()
	var elbow := sh + dir * x + side * h
	_point_bone(sk, u, elbow - sh)
	var el := sk.get_bone_global_pose(f).origin
	_point_bone(sk, f, sh + dir * d - el)


## Where the support hand holds the gun (world space): about halfway from the
## grip to the muzzle, just under the barrel.
func _foregrip_world() -> Vector3:
	var tip := -0.45
	var m := gun.get_node_or_null("Muzzle") as Node3D
	if m:
		tip = minf(m.position.z, -0.15)
	return gun.global_transform * Vector3(0.0, -0.03, tip * 0.55)


## Turns both hand bones so the fingers curl round the gun: the right hand
## grips from the side and below, the left cups the barrel from underneath.
## gb is the gun's basis in skeleton space (-Z forward).
func _wrap_hands(sk: Skeleton3D, gb: Basis) -> void:
	var fwd := -gb.z.normalized()
	var up := gb.y.normalized()
	var right := gb.x.normalized()
	var rh := sk.find_bone("RightHand")
	var lh := sk.find_bone("LeftHand")
	if rh >= 0:
		_point_bone(sk, rh, (fwd * 0.55 - right * 0.65 - up * 0.35).normalized())
	if lh >= 0 and not _carrying():
		_point_bone(sk, lh, (fwd * 0.5 + right * 0.8 + up * 0.2).normalized())


## Third-person view: the gun model sits in the right hand, pointing where the
## player aims. The player's own first-person gun (body hidden) stays as it was.
## Returns true when the gun was put in the hand.
func _place_gun(sk: Skeleton3D) -> bool:
	if gun == null or not is_instance_valid(gun):
		return false
	var body: MeshInstance3D = p.get("body_mesh")
	var rh := sk.find_bone("RightHand")
	if body == null or not body.is_visible_in_tree() or rh < 0:
		gun.transform = _fp_hold() if _fp_wanted() else Transform3D(Basis.IDENTITY, FpView.BASE)
		return false
	var hand := sk.global_transform * sk.get_bone_global_pose(rh)
	var head: Node3D = p.get("head")
	var basis: Basis = head.global_basis if head else p.global_basis
	# Grip in the hand: the gun's back third sits behind the hand, a bit bigger
	# than the first-person model so it reads at a distance.
	var gb := basis.orthonormalized().scaled(Vector3.ONE * 1.35)
	gun.global_transform = Transform3D(gb, hand.origin + basis.orthonormalized() * Vector3(0.0, 0.06, -0.1))
	return true


## Turns bone b so its length (+Y) points along dir (skeleton space).
static func _point_bone(sk: Skeleton3D, b: int, dir: Vector3) -> void:
	if b < 0:
		return
	var parent := sk.get_bone_parent(b)
	var pg: Transform3D = sk.get_bone_global_pose(parent) if parent >= 0 else Transform3D.IDENTITY
	var g: Basis = pg.basis * Basis(sk.get_bone_pose_rotation(b)).scaled(sk.get_bone_pose_scale(b))
	var cur := g.y.normalized()
	if cur.cross(dir).length() < 0.0001 and cur.dot(dir) > 0.0:
		return
	var q := Quaternion(cur, dir.normalized())
	var want := (Basis(q) * g.orthonormalized()).orthonormalized()
	var local := (pg.basis.orthonormalized().inverse() * want).get_rotation_quaternion()
	sk.set_bone_pose_rotation(b, local)


## Blood stuck to the character where a shot landed, on the side facing the shooter.
## col: paint colour in Paintball (default: this character's blood).
func add_stain(at: Vector3, dir: Vector3, col := Color(0, 0, 0, 0)) -> void:
	_last_hit_dir = dir
	if model == null or not is_instance_valid(model):
		return
	# Head or body? Same zone the gameplay uses for headshots.
	var h: float = p.body_height() if p.has_method("body_height") else 1.8
	var zone: float = 0.7 if _big_heads() else 0.38
	_last_hit_head = at.y - p.global_position.y > h - zone
	if model.has_meta("meshy"):
		action(("headhit" if _last_hit_head else "hit") + ("" if randf() < 0.5 else "2"))
	var torso: Node3D = model.find_child("Torso", true, false)
	var local := model.to_local(at)
	var out := model.global_basis.inverse() * -dir
	var flat := Vector2(out.x, out.z)
	if flat.length() < 0.01:
		flat = Vector2(0, -1)
	flat = flat.normalized()
	var y := clampf(local.y, 0.25, 1.75)
	var pos := Vector3(flat.x * 0.25, y, flat.y * 0.17)
	var normal := Vector3(flat.x, 0, flat.y)
	var s := Fx.stain(col if col.a > 0.0 else Fx.blood_color(_char_id))
	var parent: Node3D = torso if torso and y > 0.85 else model
	parent.add_child(s)
	s.global_position = model.to_global(pos)
	s.global_basis = (model.global_basis * Basis.looking_at(-normal, Vector3.UP)).rotated(model.global_basis * normal, randf() * TAU)
	_stains.append(s)
	if _stains.size() > MAX_STAINS:
		var old: Node3D = _stains.pop_front()
		if is_instance_valid(old):
			old.queue_free()


## Death: a gory burst where they fell. Respawn: a clean character again.
func _track_life() -> void:
	var alive_now := bool(p.get("alive")) if p.get("alive") != null else true
	if alive_now == _was_alive:
		return
	_was_alive = alive_now
	if not alive_now:
		Hats.knock_off(p.get_tree().current_scene, model, _last_hit_dir, _last_hit_head)
		Fx.gore_death(p.get_tree().current_scene, p.global_position + Vector3.UP * 0.9, _last_hit_dir, Fx.blood_color(_char_id))
		if model and model.has_meta("meshy"):
			_spawn_corpse(_last_hit_head)
	else:
		for st in _stains:
			if is_instance_valid(st):
				st.queue_free()
		_stains.clear()
		_last_hit_dir = Vector3.ZERO
		_last_hit_head = false
		_oneshot = ""
		_dirt = 0.0   # a fresh life starts clean
		_scorch = 0.0


var _last_hit_head := false

func _big_heads() -> bool:
	var net := get_node_or_null("/root/Net")
	return net != null and net.has_method("has_mod") and net.has_mod("big_head")


## The player node hides the moment it dies, so a copy of the character plays
## a death move where it stood and lies there a while. A headshot kill bursts
## the head: it vanishes in a spray of blood and chunks.
func _spawn_corpse(headshot: bool) -> void:
	var root: Node = p.get_tree().current_scene
	var body := Chars.build(_char_id, _color)
	root.add_child(body)
	body.add_to_group("corpses")   # killcam replays hide the live ones while they play
	var keep: ShaderMaterial = _grime.duplicate() if _grime else null
	if keep:
		keep.next_pass = null   # no shield on the dead
	_wear_grime(body, keep)   # the body keeps its battle damage
	body.global_transform = model.global_transform
	body.scale = Vector3.ONE
	var ap: AnimationPlayer = body.get_meta("anim") if body.has_meta("anim") else null
	var sk: Skeleton3D = body.get_meta("skeleton") if body.has_meta("skeleton") else null
	# Ragdoll from the pose the player died in, knocked along the shot.
	var live: Skeleton3D = model.get_meta("skeleton") if model.has_meta("skeleton") else null
	var ragdoll: PhysicalBoneSimulator3D = null
	if sk and live and sk.get_bone_count() == live.get_bone_count():
		for i in sk.get_bone_count():
			sk.set_bone_pose_position(i, live.get_bone_pose_position(i))
			sk.set_bone_pose_rotation(i, live.get_bone_pose_rotation(i))
		var dir := _last_hit_dir if _last_hit_dir.length() > 0.1 else -p.global_basis.z * -1.0
		var hit_at := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Head" if headshot else "Spine02")).origin
		var vel := (p.global_position - _last_pos_meshy)
		var push := dir.normalized() * 3.2 + Vector3.UP * 0.8 + vel.limit_length(0.4) * 10.0
		var style := _death_style(headshot, hit_at.y - body.global_position.y)
		if style == "ragdoll":
			ragdoll = Ragdoll.make(sk, push, hit_at, ["Head"] if headshot else [], p.global_position + Vector3.UP * 0.9)
		elif ap:
			_death_reaction(body, ap, sk, style, dir.normalized(), push, hit_at)
			ap = null   # the reaction drives the body now, then hands over to physics
	if ragdoll:
		ap = null
	if ap:
		var move := "die%d" % (randi() % 3 + 1)
		if ap.has_animation("m/" + move):
			var a: Animation = ap.get_animation("m/" + move)
			if headshot:   # a copy without the head's scale track, so the head stays gone
				a = a.duplicate()
				for t in range(a.get_track_count() - 1, -1, -1):
					if a.track_get_type(t) == Animation.TYPE_SCALE_3D and str(a.track_get_path(t)).ends_with(":Head"):
						a.remove_track(t)
				var lib := AnimationLibrary.new()
				lib.add_animation("die", a)
				ap.add_animation_library("c", lib)
				ap.play("c/die")
			else:
				ap.play("m/" + move)
	var col := Fx.blood_color(_char_id)
	if headshot and sk:
		var hb := sk.find_bone("Head")
		if hb >= 0:
			var head_pos := sk.global_transform * sk.get_bone_global_pose(hb).origin
			sk.set_bone_pose_scale(hb, Vector3.ONE * 0.001)
			var up := (Vector3.UP + _last_hit_dir * 0.6).normalized()
			Fx.gore_death(root, head_pos, up, col)
			Fx.blood(root, head_pos, up, 3.0, col)
			Fx.blood(root, head_pos, _last_hit_dir if _last_hit_dir.length() > 0.1 else Vector3.FORWARD, 2.0, col)
			Fx.neck_spurt(root, head_pos, col, sk, 5.5)   # Joe: blood spurts out of the neck
	# Lie there, then sink into the ground and go.
	var tw := body.create_tween()
	tw.tween_interval(7.0)
	if ragdoll:
		body.set_meta("ragdoll", ragdoll)
	# Let a ragdoll slowly fall through the floor (or sink an animated body), then go.
	tw.tween_callback(func() -> void:
		var rd = body.get_meta("ragdoll") if body.has_meta("ragdoll") else null
		if rd is Node and is_instance_valid(rd):
			rd.sink()
		else:
			body.create_tween().tween_property(body, "position:y", body.position.y - 1.2, 2.0))
	tw.tween_interval(2.0)
	tw.tween_callback(body.queue_free)


# ---------------------------------------------------------------- battle damage
# Dust and dirt build up from the boots during a life (faster when sliding or
# landing hard) and blasts nearby leave scorch on the side facing them. Drawn by
# shaders/battle_grime.gdshader over the fighter's own textures; a respawn
# starts clean. Every computer works it out for itself, nothing is sent.
const DIRT_FULL_AFTER := 150.0   # seconds alive until fully grimy
var _grime: ShaderMaterial = null
var _dirt := 0.0
var _scorch := 0.0
var _grime_hooked := false
var _blast_t := -100000   # msec of the last blast close by
var _melee_t := -100000   # msec of the last melee swing close by
var death_style := ""     # tests: force "stagger", "spin", "crumple" or "ragdoll"


func _wear_grime(root: Node, mat: ShaderMaterial = null) -> void:
	if root == null or not root.has_meta("meshy"):
		return
	if mat == null:
		if _grime == null:
			_grime = ShaderMaterial.new()
			_grime.shader = GRIME
			_shimmer = ShaderMaterial.new()
			_shimmer.shader = SHIMMER
			_grime.next_pass = _shimmer   # shield hits light up the same surfaces
		mat = _grime
	var sk: Skeleton3D = root.get_meta("skeleton") if root.has_meta("skeleton") else null
	if sk:
		var h := 1.8
		var hb := sk.find_bone("Head")
		if hb >= 0:
			h = maxf((sk.global_transform * sk.get_bone_global_rest(hb)).origin.y - root.global_position.y, 0.8) + 0.25 if root.is_inside_tree() else 1.8
		mat.set_shader_parameter("height", h)
		if mat.next_pass is ShaderMaterial:
			(mat.next_pass as ShaderMaterial).set_shader_parameter("height", h)
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.skin != null or str(mi.skeleton) != "":
			# A second pass on each surface's own material.
			for si in mi.get_surface_override_material_count():
				var base := mi.get_active_material(si)
				if base == null:
					continue
				var own: Material = base.duplicate()
				own.next_pass = mat
				mi.set_surface_override_material(si, own)
	Chars.set_look(root, "air", _air_light())


## The map's ambient light, for the fighters' edge light and fill (shaders/fighter.gdshader):
## kept within limits so dark maps still show an outline and bright ones don't wash out.
func _air_light() -> Vector3:
	var c := Color(0.75, 0.78, 0.85)
	var k := 0.35
	var w := p.get_world_3d() if p.is_inside_tree() else null
	if w and w.environment:
		k = w.environment.ambient_light_energy
		if w.environment.ambient_light_source == Environment.AMBIENT_SOURCE_COLOR:
			c = w.environment.ambient_light_color.lerp(Color.WHITE, 0.25)
		elif w.environment.ambient_light_source == Environment.AMBIENT_SOURCE_SKY:
			c = Color(0.95, 0.88, 0.8)   # outdoors: sunlight bounced up off the ground
			k = maxf(k, 0.85)
	c = c.srgb_to_linear()
	k = clampf(k, 0.3, 0.85)
	return Vector3(c.r, c.g, c.b) * k


# ---------------------------------------------------------------- grounding
# A soft dark patch under each foot and the body, so a fighter stands on the floor instead
# of floating over it (most lamps on Medium cast no shadows). Projected (Decal), so it bends
# over steps and never flickers against the floor. Gone in the air, in camo and first person.
static var _ground_tex: ImageTexture = null
var _ground: Array[Decal] = []
var _ground_k := 0.0
var _dimmed := false


func _update_ground(delta: float, camo: float) -> void:
	var body: Node3D = p.get("body_mesh")
	var sk: Skeleton3D = model.get_meta("skeleton") if model and model.has_meta("skeleton") else null
	if sk == null or body == null:
		return
	if _ground.is_empty():
		for i in 3:
			_ground.append(_ground_patch(1.3 if i == 0 else 0.46))
	var show := body.is_visible_in_tree() and camo < 0.01
	_ground_k = move_toward(_ground_k, 1.0 if _air_t < 0.12 else 0.0, delta * 7.0) if show else 0.0
	var feet := model.global_position
	var at := [feet, feet, feet]
	for i in 2:
		var b := sk.find_bone("LeftFoot" if i == 0 else "RightFoot")
		var toe := sk.find_bone("LeftToeBase" if i == 0 else "RightToeBase")
		if b >= 0:
			var q := (sk.global_transform * sk.get_bone_global_pose(b)).origin
			if toe >= 0:
				q = q.lerp((sk.global_transform * sk.get_bone_global_pose(toe)).origin, 0.35)
			at[i + 1] = q
	at[0] = (at[1] as Vector3).lerp(at[2], 0.5)
	if show == _dimmed:   # camo: no edge light and no armband, so nothing outlines them
		_dimmed = not show
		Chars.set_look(model, "air", Vector3.ZERO if camo >= 0.01 else _air_light())
		Chars.set_look(model, "band_on", 0.0 if camo >= 0.01 else 1.0)
	for i in 3:
		var d := _ground[i]
		var lift := 0.0 if i == 0 else maxf((at[i] as Vector3).y - feet.y - 0.06, 0.0)   # a raised foot leaves its patch
		var a := _ground_k * (0.5 if i == 0 else 0.95 * clampf(1.0 - lift / 0.16, 0.0, 1.0))
		d.visible = a > 0.02
		if d.visible:
			d.modulate.a = a
			d.global_transform = Transform3D(Basis.IDENTITY, Vector3(at[i].x, feet.y, at[i].z))


func _ground_patch(size: float) -> Decal:
	if _ground_tex == null:
		var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		for y in 64:
			for x in 64:
				var r := Vector2(x - 31.5, y - 31.5).length() / 31.5
				var k := clampf((1.0 - r) / 0.75, 0.0, 1.0)
				img.set_pixel(x, y, Color(0, 0, 0, k * k * (3.0 - 2.0 * k)))
		img.generate_mipmaps()
		_ground_tex = ImageTexture.create_from_image(img)
	var d := Decal.new()
	d.texture_albedo = _ground_tex
	d.size = Vector3(size, 0.5, size)
	d.upper_fade = 0.6
	d.lower_fade = 0.6
	d.normal_fade = 0.6   # floors and the tops of feet, not shins or walls
	d.distance_fade_enabled = true
	d.distance_fade_begin = 22.0
	d.distance_fade_length = 8.0
	d.top_level = true
	add_child(d)
	return d


func _update_grime(delta: float) -> void:
	if _grime == null:
		return
	if not _grime_hooked:
		_grime_hooked = true
		var net := get_node_or_null("/root/Net")
		if net:
			var mine := func(pid: int) -> bool: return pid == p.get("peer_id")
			net.landed.connect(func(pid: int) -> void: if mine.call(pid): _dirt += 0.03)
			net.explosion.connect(_on_blast)
			net.melee_swung.connect(func(pid: int) -> void:
				var who = net.player_node(pid) if net.has_method("player_node") else null
				if who is Node3D and pid != p.get("peer_id") and (who as Node3D).global_position.distance_to(p.global_position) < 3.0:
					_melee_t = Time.get_ticks_msec())
	if bool(p.get("alive")) if p.get("alive") != null else true:
		_dirt += delta / DIRT_FULL_AFTER
		var v = p.get("velocity")
		if bool(p.get("crouching")) and v is Vector3 and (v as Vector3).length() > 4.5:
			_dirt += delta * 0.08   # sliding through the dirt
	_dirt = clampf(_dirt, 0.0, 1.0)
	_scorch = clampf(_scorch, 0.0, 1.0)
	_grime.set_shader_parameter("dirt", _dirt)
	if _shimmer:
		if not shield_freeze:
			_sh_hit = maxf(_sh_hit - delta * 4.0, 0.0)
			_sh_pop = maxf(_sh_pop - delta * 2.2, 0.0)
			if _sh_sweep < 1.3:
				_sh_sweep += delta * 1.1
		_shimmer.set_shader_parameter("hit", _sh_hit)
		_shimmer.set_shader_parameter("pop", _sh_pop)
		_shimmer.set_shader_parameter("sweep", _sh_sweep)


## Shots hit this fighter's shield: the energy skin flares round the body, brightest
## where it was hit (at, world space). burst = the shield just popped.
## Returns false if this fighter has no model to draw it on (the caller falls back).
func shield_hit(at: Vector3, burst := false, gold := false) -> bool:
	if _shimmer == null or model == null or not is_instance_valid(model) or not model.has_meta("meshy"):
		return false
	var local := model.global_basis.inverse() * (at - model.global_position)
	_shimmer.set_shader_parameter("hit_at", local)
	_shimmer.set_shader_parameter("tint", Color(1.0, 0.75, 0.3) if gold else Color(0.45, 0.8, 1.0))
	if burst:
		_sh_pop = 1.0
	_sh_hit = 1.0
	return true


## The shield started to refill: a band of light sweeps up from the feet.
func shield_refill() -> void:
	if _shimmer:
		_sh_sweep = -0.1


var _shimmer: ShaderMaterial = null
var _sh_hit := 0.0
var _sh_pop := 0.0
var _sh_sweep := 1.3
var shield_freeze := false   # test renders hold the effect still


func _on_blast(pos: Vector3) -> void:
	if model == null or not is_instance_valid(model):
		return
	var at := model.global_position + Vector3.UP * 0.9
	var d := at.distance_to(pos)
	if d < 6.0:
		_blast_t = Time.get_ticks_msec()   # a death right now was the blast: straight to ragdoll
	if d > 8.0 or not bool(p.get("alive")):
		return
	_scorch += (1.0 - d / 8.0) * 0.7
	var from := model.global_basis.inverse() * (pos - at)
	if from.length() < 0.01:
		from = Vector3.UP
	if _grime:
		_grime.set_shader_parameter("scorch_from", from.normalized())


## How this death plays out: a headshot or a blast throws the body straight
## into the ragdoll; a melee hit spins it; a low hit crumples it at the knees;
## other shots stagger it back a step or two first.
func _death_style(headshot: bool, hit_height: float) -> String:
	if death_style != "":
		return death_style
	var now := Time.get_ticks_msec()
	if headshot or now - _blast_t < 400:
		return "ragdoll"
	if now - _melee_t < 700:
		return "spin"
	if hit_height < 0.9 or randf() < 0.35:
		return "crumple"
	return "stagger"


const DEATH_MOVES := {"stagger": ["hit", "hit2"], "spin": ["hit2", "headhit"], "crumple": ["die1", "die2", "die3"]}
const DEATH_HOLD := {"stagger": 0.5, "spin": 0.42, "crumple": 0.6}


func _death_reaction(body: Node3D, ap: AnimationPlayer, sk: Skeleton3D, style: String, dir: Vector3, push: Vector3, hit_at: Vector3) -> void:
	# Bone offsets as they were at the moment of death: the flinch clips' own
	# offsets are only ever used on the upper body and don't fit a whole body.
	var start_pos := []
	for b in sk.get_bone_count():
		start_pos.append(sk.get_bone_pose_position(b))
	var moves: Array = DEATH_MOVES[style].filter(func(m: String) -> bool: return ap.has_animation("m/" + m))
	if not moves.is_empty():
		ap.play("m/" + str(moves[randi() % moves.size()]), 0.08, 1.3 if style == "crumple" else 1.0)
	var hold: float = DEATH_HOLD[style]
	var flat := Vector3(dir.x, 0, dir.z).normalized() if Vector3(dir.x, 0, dir.z).length() > 0.05 else -body.global_basis.z
	# Stop short of a wall rather than stagger into it.
	var room := 0.7
	var chest := body.global_position + Vector3.UP * 0.9
	var wall := body.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(chest, chest + flat * 1.1, 1))
	if not wall.is_empty():
		room = clampf(chest.distance_to(wall.position) - 0.4, 0.0, 0.7)
	var tw := body.create_tween().set_parallel(true)
	match style:
		"stagger":   # stumbles back along the shot
			tw.tween_property(body, "global_position", body.global_position + flat * room, hold).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		"spin":      # knocked round by the blow
			var turn := (PI * 0.85) * (1.0 if randf() < 0.5 else -1.0)
			tw.tween_property(body, "rotation:y", body.rotation.y + turn, hold).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
			tw.tween_property(body, "global_position", body.global_position + flat * minf(room, 0.3), hold)
		"crumple":   # knees go: sags straight down
			tw.tween_property(body, "global_position", body.global_position + flat * minf(room, 0.15), hold)
	tw.chain().tween_callback(func() -> void:
		if not is_instance_valid(sk):
			return
		# Freeze the pose and drop the player for good (a mixer left in the tree
		# would push its unscaled poses back onto the ragdoll); physics takes over.
		var keep_pos := []
		var keep_rot := []
		for b in sk.get_bone_count():
			keep_pos.append(sk.get_bone_pose_position(b))
			keep_rot.append(sk.get_bone_pose_rotation(b))
		ap.active = false
		if ap.get_parent():
			ap.get_parent().remove_child(ap)
		ap.queue_free()
		for b in sk.get_bone_count():
			sk.set_bone_pose_position(b, keep_pos[b] if style == "crumple" else start_pos[b])
			sk.set_bone_pose_rotation(b, keep_rot[b])
			sk.set_bone_pose_scale(b, Vector3.ONE)   # clips can carry scale keys the ragdoll can't take
		var shove: Vector3 = {"stagger": push * 0.6, "spin": push * 0.35 + flat.cross(Vector3.UP) * 1.5, "crumple": push * 0.12}[style]
		var pos := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Spine02")).origin if sk.find_bone("Spine02") >= 0 else hit_at
		var rd := Ragdoll.make(sk, shove, pos, [], chest)
		if rd:
			body.set_meta("ragdoll", rd))


# ---------------------------------------------------------------- flag carry
# Capture the Flag (scripts/ctf.gd) calls carry_flag() every frame while this
# player has the flag; the character then holds it over the left shoulder.
var _flag: Node3D = null
var _flag_frame := -10


## Returns false when the character can't hold it (own first-person view, or a
## blocky model): the caller then places the flag itself.
func carry_flag(flag: Node3D) -> bool:
	var body: MeshInstance3D = p.get("body_mesh")
	if model == null or not model.has_meta("meshy") or body == null or not body.is_visible_in_tree():
		return false
	_flag = flag
	_flag_frame = Engine.get_process_frames()
	return true


func _carrying() -> bool:
	return _flag != null and is_instance_valid(_flag) and Engine.get_process_frames() - _flag_frame <= 2


## Pole in the left hand, leaning back over the shoulder, cloth trailing behind.
func _place_flag(sk: Skeleton3D) -> void:
	var lh := sk.find_bone("LeftHand")
	if lh < 0:
		return
	var hand := (sk.global_transform * sk.get_bone_global_pose(lh)).origin
	var b := p.global_basis.orthonormalized()
	var up := (b.y * 0.8 + b.z * 0.55 + b.x * -0.15).normalized()   # +Z is behind the player
	var side := b.x
	var fwd := side.cross(up).normalized()
	var basis := Basis(fwd.cross(up).normalized(), up, fwd)
	# Cloth (+X of the flag) should trail behind: turn it to face backwards.
	basis = basis.rotated(up, PI * 0.5)
	_flag.global_transform = Transform3D(basis, hand - up * 0.8)


# ------------------------------------------------------- first-person arms
# The local player sees their own character's arms holding the gun. A copy of
# the character hangs under the camera (player.head) with everything but the
# arms shrunk away; each frame both arms reach for the gun with two-bone IK,
# after the game-feel code has posed gun_mesh (signal viewmodel_posed when the
# player has it, else this frame's _process).

var _fp: Node3D = null
var _fp_id := ""
var _fp_ids := {}
var _fp_hooked := false
const FP_HIDE := ["Head", "neck", "LeftUpLeg", "RightUpLeg"]


func _fp_wanted() -> bool:
	var body: Node3D = p.get("body_mesh")
	var gm: Node3D = p.get("gun_mesh")
	if body == null or gm == null or body.visible:
		return false
	if not (p.has_method("is_local_human") and p.is_local_human()):
		return false
	return bool(p.get("alive")) and gm.is_visible_in_tree() and gun != null and is_instance_valid(gun)


func _update_fp_arms() -> void:
	if not _fp_hooked:
		_fp_hooked = true
		if p.has_signal("viewmodel_posed"):
			p.connect("viewmodel_posed", _pose_fp_arms)
	var want := _fp_wanted() and ResourceLoader.exists(Chars.MESHY_DIR + _char_id + ".glb")
	if not want:
		if _fp:
			_fp.visible = false
		for g in _fp_gloves.values():
			if is_instance_valid(g):
				g.visible = false
		_show_fp_prop("", Transform3D())
		return
	if _fp == null or _fp_id != _char_id:
		_build_fp_arms()
	_fp.visible = true
	if not p.has_signal("viewmodel_posed"):
		_pose_fp_arms()


func _build_fp_arms() -> void:
	if _fp:
		_fp.queue_free()
	for g in _fp_gloves.values():
		if is_instance_valid(g):
			g.queue_free()
	_fp_id = _char_id
	_fp = Chars.build(_char_id, _color)
	_fp.name = "FirstPersonArms"
	_wear_grime(_fp)   # your own sleeves get just as dirty
	FpView.dress_sleeves(_fp, _char_id, p.get_world_3d())
	Chars.set_look(_fp, "band_on", 0.0)   # no team armband in your own view
	var head: Node3D = p.get("head")
	head.add_child(_fp)
	var sk: Skeleton3D = _fp.get_meta("skeleton")
	_fp_ids.clear()
	for b in ["LeftArm", "LeftForeArm", "RightArm", "RightForeArm", "LeftHand", "RightHand", "Head", "Spine02"]:
		_fp_ids[b] = sk.find_bone(b)
	# Gloved hands with finger bones (fp_hands.gd) stand in for the fighter's
	# own hands, which can't close round a grip (the rigs have no finger bones).
	_fp_gloves = {}
	for side in ["r", "l"]:
		var g := FpHands.build(side)
		head.add_child(g)
		_fp_gloves[side] = g
	for b in ["LeftHand", "RightHand"]:   # the copy is scaled up; keep hands gun-sized
		var i := sk.find_bone(b)
		if i >= 0:
			sk.set_bone_pose_scale(i, Vector3.ONE * (0.001 if _fp_gloves.size() == 2 else 0.8))
	# Slimmer sleeves so they don't hide half the gun. Forearms only: a squashed upper
	# arm shears the bent forearm, which left the sleeve ending short of the glove.
	for b in ["LeftForeArm", "RightForeArm"]:
		var i := sk.find_bone(b)
		if i >= 0:
			var k := float(FP_SLEEVE_OF.get(_char_id, FP_SLEEVE))
			sk.set_bone_pose_scale(i, Vector3(k, 1.0, k))
	for b in FP_HIDE:
		var i := sk.find_bone(b)
		if i >= 0:
			sk.set_bone_pose_scale(i, Vector3.ONE * 0.001)
	for n in _fp.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.extra_cull_margin = 2.0
	# Fit the arms to the view, whatever the character's size: scale the copy so
	# an arm is about 0.85 m long, then put the middle of the shoulders just
	# below and level with the camera.
	var ra: int = _fp_ids.get("RightArm", -1)
	var la: int = _fp_ids.get("LeftArm", -1)
	if ra >= 0 and la >= 0:
		var inv := _fp.global_transform.affine_inverse()
		var to_fp := inv * sk.global_transform
		var rs := to_fp * sk.get_bone_global_rest(ra).origin
		var ls := to_fp * sk.get_bone_global_rest(la).origin
		var reach_sk := _arm_len(sk, ra) + _arm_len(sk, _fp_ids.get("RightForeArm", -1))
		var reach := (to_fp.basis * Vector3(0, reach_sk, 0)).length()
		var k := clampf(FP_REACH / maxf(reach, 0.1), 0.6, 2.5)
		_fp.scale = Vector3.ONE * k
		_fp.position = FP_SHOULDERS - (rs + ls) * 0.5 * k


const FP_REACH := 1.12
const FP_SHOULDERS := Vector3(-0.03, -0.56, -0.06)
# Which way each forearm points in the view (from lower left / lower right, behind the eye).
const FP_FROM_L := Vector3(0.36, 0.47, -0.8)
const FP_FROM_R := Vector3(-0.2, 0.34, -0.9)
const FP_SLEEVE_OF := {"chef": 0.29, "ape": 0.28, "chicken": 0.29}   # wide arms, so the gauntlet still goes over them
const FP_SLEEVE := 0.37   # forearm thickness in first person
var _fp_gloves := {}

# Finger-rigged hands (fp_hands.gd): where each wrist sits on the gun, in the
# gun's space, as [rotation in degrees, position]. The left hand's z is added to
# tip * HAND_L_REACH (tip = muzzle z), so it sits further out on longer guns.
# Tuned with tools/hand_fit.gd.
const HAND_R := [Vector3(0, 0, -90), Vector3(0.035, -0.075, 0.075)]
const HAND_L := [Vector3(0, -45, 135), Vector3(-0.012, -0.015, 0.08)]   # fingers cross under the barrel and up its far side
const HAND_L_REACH := 0.65


static func hand_on_gun(side: String, tip: float) -> Transform3D:
	var h: Array = HAND_R if side == "r" else HAND_L
	var at: Vector3 = h[1]
	if side == "l":
		at.z += tip * HAND_L_REACH
	return Transform3D(Basis.from_euler((h[0] as Vector3) * (PI / 180.0)), at)


## Puts a hand on with basis b (world), its wrist at `at`, fingers in pose `fp`.
func _glove_at_wrist(side: String, b: Basis, at: Vector3, fp: Dictionary) -> void:
	var g: Node3D = _fp_gloves.get(side)
	if g == null or not is_instance_valid(g):
		return
	g.global_transform = Transform3D(b, at)
	g.visible = true
	FpHands.pose(g, fp)


## Puts a hand on the gun (world transform of its wrist); returns the wrist.
func _glove_on_gun(side: String, gt: Transform3D, fp: Dictionary) -> Vector3:
	var g: Node3D = _fp_gloves.get(side)
	if g and is_instance_valid(g):
		g.global_transform = gt
		g.visible = true
		FpHands.pose(g, fp)
	return gt.origin


## Lays an arm out along `dir` (world) so its wrist lands exactly on `wrist`: the elbow is
## a little bent and the shoulder goes wherever that needs (it is behind the camera).
## Works the same for every fighter's build. The gauntlet turns to follow the forearm.
func _fp_reach(sk: Skeleton3D, side: String, u: int, f: int, h: int, wrist: Vector3, dir: Vector3, to_sk: Transform3D) -> void:
	if u < 0 or f < 0 or h < 0:
		return
	var w := to_sk * wrist
	var d := (to_sk.basis * dir).normalized()
	var up := (to_sk.basis * (p.get("head") as Node3D).global_basis.y).normalized()
	var elbow := w - d * sk.get_bone_rest(h).origin.length()
	var ud := (d + up * 0.25).normalized()
	var pu := sk.get_bone_parent(u)
	var pg := sk.get_bone_global_pose(pu) if pu >= 0 else Transform3D.IDENTITY
	sk.set_bone_pose_position(u, pg.affine_inverse() * (elbow - ud * sk.get_bone_rest(f).origin.length()))
	_fp_point(sk, u, f, ud)
	_fp_point(sk, f, h, d)
	var g: Node3D = _fp_gloves.get(side)
	var cuff := g.get_node_or_null("Cuff") as Node3D if g and is_instance_valid(g) else null
	if cuff:   # its length runs back along +Z
		var back := (g.global_basis.orthonormalized().inverse() * -dir).normalized()
		cuff.basis = Basis(Quaternion(Vector3(0, 0, 1), back)) * Basis.from_scale(Vector3(1.14, 1.04, 1.0))


## Turns bone b so its child joint really lies along dir (skeleton space). (_point_bone
## uses the bone's Y axis, which on these rigs is a few degrees off the next joint.)
static func _fp_point(sk: Skeleton3D, b: int, child: int, dir: Vector3) -> void:
	var parent := sk.get_bone_parent(b)
	var pb := sk.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis.IDENTITY
	var rot := pb * Basis(sk.get_bone_pose_rotation(b))
	var cur := (rot * (sk.get_bone_pose_scale(b) * sk.get_bone_rest(child).origin)).normalized()
	if cur.dot(dir) > 0.99999:
		return
	sk.set_bone_pose_rotation(b, (pb.inverse() * Basis(Quaternion(cur, dir)) * rot).get_rotation_quaternion())


## The gun inside gun_mesh, as the player sees it (fp_view.gd).
func _fp_hold() -> Transform3D:
	var ads = p.get("ads")
	return FpView.hold(_gun_id, float(ads) if ads != null else 0.0)


func _pose_fp_arms() -> void:
	if _fp == null or not _fp.visible or gun == null or not is_instance_valid(gun):
		return
	var sk: Skeleton3D = _fp.get_meta("skeleton")
	var ra: int = _fp_ids.get("RightArm", -1)
	var la: int = _fp_ids.get("LeftArm", -1)
	if ra < 0 or la < 0:
		return
	gun.transform = _fp_hold()
	# Arms start from their rest pose each frame, then reach for the gun.
	for b in ["RightArm", "RightForeArm", "RightHand", "LeftArm", "LeftForeArm", "LeftHand"]:
		var i: int = _fp_ids.get(b, -1)
		if i >= 0:
			sk.set_bone_pose_rotation(i, sk.get_bone_rest(i).basis.get_rotation_quaternion())
	var to_sk := sk.global_transform.affine_inverse()
	var gbw := gun.global_basis.orthonormalized()
	var grip_dir := (-gbw.z * 0.5 - gbw.x * 0.35 - gbw.y * 0.6).normalized()
	var palm_dir := (-gbw.z * 0.8 + gbw.x * 0.5 - gbw.y * 0.1).normalized()
	var grip := gun.global_position - grip_dir * 0.06 - gbw.y * 0.02 + gbw.z * 0.02
	var fg := _foregrip_world() - palm_dir * 0.06 + gbw.y * 0.015
	var m := gun.get_node_or_null("Muzzle") as Node3D
	var one_hand := (m != null and m.position.z > -0.3) or _gun_id in FpView.ONE_HAND
	if one_hand:
		# Short gun (pistol): held one-handed, the left arm drops out of view.
		var hb: Basis = (p.get("head") as Node3D).global_basis.orthonormalized()
		palm_dir = (-hb.z * 0.3 - hb.y).normalized()
		fg = (p.get("head") as Node3D).global_position - hb.x * 0.3 - hb.y * 0.95 - hb.z * 0.1
	# Reloads and draws (gun_moves.gd): the left hand leaves the gun, maybe
	# carrying a fresh magazine, shell or rocket.
	var lgm: Node3D = p.get("left_gun_mesh")
	var dual := lgm != null and lgm.is_visible_in_tree()
	var mv = p.get("gun_moves")
	var prop_kind := ""
	var prop_xf := Transform3D()
	if mv != null and not dual and float(mv.hand_w) > 0.0:
		var gmw := gun.global_transform * Transform3D(Basis.IDENTITY, -FpView.BASE)
		var at: Vector3 = gmw * (mv.hand_pos as Vector3)
		var w := float(mv.hand_w)
		# Fingers point forward and a little in, the palm just under what it holds.
		var hold_dir := (-gbw.z * 0.8 + gbw.x * 0.45 + gbw.y * 0.12).normalized()
		var palm := at - gbw.y * 0.13   # below the magazine, holding its base
		fg = fg.lerp(palm - hold_dir * 0.07, w)
		palm_dir = palm_dir.slerp(hold_dir, w).normalized()
		prop_kind = str(mv.prop)
		prop_xf = Transform3D(gbw, at)
	_show_fp_prop(prop_kind, prop_xf)
	# Dual-wielding: the left hand holds the second gun by its grip instead.
	if dual:
		var lb := lgm.global_basis.orthonormalized()
		palm_dir = (-lb.z * 0.55 + lb.x * 0.65 - lb.y * 0.35).normalized()
		fg = lgm.global_position - palm_dir * 0.05 - lb.y * 0.03
	if _fp_gloves.size() == 2:
		# Hands sit on the gun; the arms reach for their wrists.
		var gt := gun.global_transform.orthonormalized()
		var tip := -0.45
		if m:
			tip = minf(m.position.z, -0.15)
		# fitted to this gun's own grip and barrel (gun_grip.gd), once per gun
		var fit := GunGrip.fit(gun, _gun_id, _fp_gloves.r, _fp_gloves.l, tip, hand_on_gun("r", tip), hand_on_gun("l", tip))
		grip = _glove_on_gun("r", gt * (fit.r as Transform3D), fit.r_pose)
		var world := gun.get_world_3d()
		FpView.dress(gun, _gun_id, fit, world, not one_hand and not dual)
		if not _fp_gloves.r.has_meta("dressed"):
			for side in ["r", "l"]:
				_fp_gloves[side].set_meta("dressed", true)
				FpView.dress_hand(_fp_gloves[side], side, FpHands.glove_material(), world)
		FpView.hand_shadow("r", fit, tip, 1.0)
		FpView.hand_shadow("l", fit, tip, 0.0 if dual or one_hand else 1.0 - (clampf(float(mv.hand_w), 0.0, 1.0) if mv != null else 0.0))
		var lh_on := gt * (fit.l as Transform3D)
		if dual:
			# the left hand holds the second gun as the right holds the first
			var mir := Basis.from_scale(Vector3(-1, 1, 1))
			var r: Transform3D = fit.r
			var lm := lgm.get_node_or_null("Model") as Node3D
			if lm:
				var hold := gun.transform
				lm.transform = Transform3D(mir * hold.basis * mir, mir * hold.origin)
				FpView.dress(lm, str(p.get("left_wid")), fit, world, false)
			var lt := (lm if lm else lgm).global_transform.orthonormalized()
			fg = _glove_on_gun("l", lt * Transform3D(mir * r.basis * mir, mir * r.origin), fit.r_pose)
		elif prop_kind == "" and not one_hand and (mv == null or float(mv.hand_w) <= 0.0):
			fg = _glove_on_gun("l", lh_on, fit.l_pose)
		else:
			# off the gun: reaching for (or holding) a magazine, shell, rocket...
			var w := 0.0 if mv == null else clampf(float(mv.hand_w), 0.0, 1.0)
			var hold := FpHands.blend(fit.l_pose, FpHands.HOLD, w) if prop_kind != "" else FpHands.blend(fit.l_pose, FpHands.OPEN, w * 0.6)
			# palm turns from under the gun to facing it, thumb up, to take hold
			var reach_b := gt.basis * Basis.from_euler(Vector3(0, deg_to_rad(lerpf(-45.0, 0.0, w)), deg_to_rad(lerpf(135.0, 100.0, w))))
			_glove_at_wrist("l", reach_b, fg, hold)
	var eyes: Basis = (p.get("head") as Node3D).global_basis.orthonormalized()
	_fp_reach(sk, "r", ra, _fp_ids.get("RightForeArm", -1), _fp_ids.get("RightHand", -1), grip, eyes * FP_FROM_R.normalized(), to_sk)
	_fp_reach(sk, "l", la, _fp_ids.get("LeftForeArm", -1), _fp_ids.get("LeftHand", -1), fg, eyes * FP_FROM_L.normalized(), to_sk)
	var gb := (to_sk.basis * gbw).orthonormalized()
	var rh: int = _fp_ids.get("RightHand", -1)
	var lh: int = _fp_ids.get("LeftHand", -1)
	if rh >= 0:
		_point_bone(sk, rh, (to_sk.basis * grip_dir).normalized())
	if lh >= 0:
		_point_bone(sk, lh, (to_sk.basis * palm_dir).normalized())


# ------------------------------------------------- what the reloading hand holds

var _fp_props := {}


func _show_fp_prop(kind: String, xf: Transform3D) -> void:
	for k in _fp_props:
		var n: Node3D = _fp_props[k]
		if is_instance_valid(n):
			n.visible = k == kind
	if kind == "" or _fp == null:
		return
	if not _fp_props.has(kind) or not is_instance_valid(_fp_props[kind]):
		var n := _make_fp_prop(kind)
		(p.get("head") as Node3D).add_child(n)
		_fp_props[kind] = n
	var node: Node3D = _fp_props[kind]
	node.global_transform = xf
	node.visible = true


static func _prop_mat(c: Color, metal := 0.5, glow := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = 0.45
	if glow:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 1.5
	return m


static func _prop_piece(mesh: Mesh, mat: Material, at: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Small stand-in models: a magazine, shells, a rocket and so on, held at the
## hand point (gun space: -Z towards the muzzle, Y up).
static func _make_fp_prop(kind: String) -> Node3D:
	var root := Node3D.new()
	root.name = "FpProp_" + kind
	var gunmetal := _prop_mat(Color(0.16, 0.16, 0.17), 0.7)
	var brass := _prop_mat(Color(0.78, 0.6, 0.28), 0.9)
	var lying := Vector3(PI / 2, 0, 0)   # cylinder axis along the barrel
	match kind:
		"mag":
			var b := BoxMesh.new(); b.size = Vector3(0.036, 0.16, 0.07)
			root.add_child(_prop_piece(b, gunmetal, Vector3(0, -0.05, 0), Vector3(-0.18, 0, 0)))
			var top := BoxMesh.new(); top.size = Vector3(0.02, 0.012, 0.045)
			root.add_child(_prop_piece(top, brass, Vector3(0, 0.03, 0.01)))
		"cell":
			var b := BoxMesh.new(); b.size = Vector3(0.05, 0.1, 0.07)
			root.add_child(_prop_piece(b, gunmetal, Vector3(0, -0.03, 0)))
			var g := BoxMesh.new(); g.size = Vector3(0.052, 0.03, 0.072)
			root.add_child(_prop_piece(g, _prop_mat(Color(0.3, 0.75, 1.0), 0.0, true), Vector3(0, -0.03, 0)))
		"canister":
			var c := CylinderMesh.new(); c.top_radius = 0.04; c.bottom_radius = 0.04; c.height = 0.15
			root.add_child(_prop_piece(c, _prop_mat(Color(0.75, 0.3, 0.1), 0.3), Vector3(0, -0.05, 0)))
		"box":
			var b := BoxMesh.new(); b.size = Vector3(0.09, 0.11, 0.15)
			root.add_child(_prop_piece(b, _prop_mat(Color(0.3, 0.33, 0.22), 0.3), Vector3(-0.02, -0.02, 0)))
		"shell", "shell2":
			var c := CylinderMesh.new(); c.top_radius = 0.011; c.bottom_radius = 0.011; c.height = 0.065
			var red := _prop_mat(Color(0.65, 0.1, 0.08), 0.1)
			var xs := [0.0] if kind == "shell" else [-0.013, 0.013]
			for x in xs:
				root.add_child(_prop_piece(c, red, Vector3(x, 0, 0), lying))
				var base := CylinderMesh.new(); base.top_radius = 0.0115; base.bottom_radius = 0.0115; base.height = 0.014
				root.add_child(_prop_piece(base, brass, Vector3(x, 0, 0.032), lying))
		"loader":
			var c := CylinderMesh.new(); c.top_radius = 0.026; c.bottom_radius = 0.026; c.height = 0.035
			root.add_child(_prop_piece(c, brass, Vector3.ZERO, lying))
		"rocket":
			var c := CylinderMesh.new(); c.top_radius = 0.04; c.bottom_radius = 0.04; c.height = 0.3
			root.add_child(_prop_piece(c, _prop_mat(Color(0.32, 0.36, 0.24), 0.3), Vector3(0, 0, 0.0), lying))
			var nose := CylinderMesh.new(); nose.top_radius = 0.0; nose.bottom_radius = 0.04; nose.height = 0.09
			root.add_child(_prop_piece(nose, _prop_mat(Color(0.7, 0.2, 0.12), 0.3), Vector3(0, 0, -0.195), lying))
		"bolt", "spear":
			var len := 0.38 if kind == "bolt" else 0.6
			var c := CylinderMesh.new(); c.top_radius = 0.006 if kind == "bolt" else 0.009; c.bottom_radius = c.top_radius; c.height = len
			root.add_child(_prop_piece(c, _prop_mat(Color(0.4, 0.3, 0.2) if kind == "bolt" else Color(0.55, 0.57, 0.6), 0.6), Vector3.ZERO, lying))
			var tip := CylinderMesh.new(); tip.top_radius = 0.0; tip.bottom_radius = 0.016; tip.height = 0.05
			root.add_child(_prop_piece(tip, gunmetal, Vector3(0, 0, -len * 0.5 - 0.02), lying))
	return root
