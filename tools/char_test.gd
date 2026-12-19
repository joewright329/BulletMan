extends Node
## Dev helper: puts stand-in players dressed by player_look.gd (character + gun +
## walk/run/aim) in a map, moves some of them, and saves screenshots.
## xvfb-run godot --path . --rendering-driver opengl3 res://tools/char_test.tscn -- --out=/tmp/ct [--map=desert]
## --hats=tophat,duck,...: the stand-ins wear these hats (one each, in order)
const Maps := preload("res://scripts/maps.gd")
const Look := preload("res://scripts/art/player_look.gd")
const Chars := preload("res://scripts/art/characters.gd")
const FakeSrc := """
extends Node3D
var body_mesh: MeshInstance3D
var visor: MeshInstance3D
var gun_mesh: MeshInstance3D
var head: Node3D
var weapons := ["assault_rifle"]
var active := 0
var alive := true
var peer_id := 1
var crouching := false
var sprinting := false
var fp := false
func body_height() -> float: return 1.8
func is_local_human() -> bool: return fp
"""

var fakes: Array = []
var speeds: Array = []
var vel: Dictionary = {}
var flags: Dictionary = {}

func _make(id: String, pos: Vector3, speed: float, aim: float, wid: String) -> void:
	var s := GDScript.new()
	s.source_code = FakeSrc
	s.reload()
	var f: Node3D = s.new()
	f.set_meta("character", id)
	for a in OS.get_cmdline_user_args():   # --hats=tophat,duck,...: one per stand-in, in order
		if a.begins_with("--hats="):
			var hs := a.substr(7).split(",")
			f.set_meta("hat", hs[fakes.size() % hs.size()])
	add_child(f)
	f.global_position = pos
	f.rotation.y = -PI / 2   # players face -Z locally; this turns them to +X, towards the camera
	f.body_mesh = MeshInstance3D.new(); f.body_mesh.position.y = 0.9
	var m := StandardMaterial3D.new(); m.albedo_color = Color(0.9, 0.2, 0.2); f.body_mesh.material_override = m
	f.add_child(f.body_mesh)
	f.visor = MeshInstance3D.new(); f.add_child(f.visor)
	f.head = Node3D.new(); f.head.position.y = 1.6; f.head.rotation.x = aim; f.add_child(f.head)
	f.gun_mesh = MeshInstance3D.new(); f.gun_mesh.position = Vector3(0.22, -0.2, -0.42); f.head.add_child(f.gun_mesh)
	f.weapons = [wid]
	Look.attach(f)
	fakes.append(f); speeds.append(speed)

func _physics_process(delta: float) -> void:
	for i in fakes.size():
		fakes[i].global_position.z += speeds[i] * delta * 0.0  # treadmill: see _process

func _ready() -> void:
	var out := "/tmp/ct"
	var close := false
	var moves := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
		elif a == "--close": close = true
		elif a == "--moves": moves = true
	DirAccess.make_dir_recursive_absolute(out)
	add_child(Maps.build(Maps.chosen()))
	for a in OS.get_cmdline_user_args():
		if a == "--fp":   # first-person arms: one camera per character/aim
			await _first_person(out)
			get_tree().quit()
			return
	var guns := ["assault_rifle", "pistol", "shotgun", "sniper", "smg"]
	if moves:   # one character in every state, side by side
		var who := "chef"
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--char="): who = a.substr(7)
		var states := ["idle", "walk", "back", "strafe", "sprint", "crouch", "melee", "throw", "reload", "hit", "headhit", "dead_head", "flag", "flag_walk", "flag_red", "strafe_r", "diagonal", "run_throw", "run_melee", "aim_up", "aim_down"]
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--states="): states = Array(a.substr(9).split(","))
		for i in states.size():
			_make(who, Vector3(-24 + (i / 6) * 3.0, 0, ((i % 6) - 2.5) * 1.6), 0.0, 0.0, "assault_rifle")
			var f: Node = fakes[i]
			match states[i]:
				"walk": vel[i] = Vector3(2.5, 0, 0)
				"back": vel[i] = Vector3(-2.0, 0, 0)
				"strafe": vel[i] = Vector3(0, 0, 2.5)
				"sprint": vel[i] = Vector3(8.0, 0, 0); f.sprinting = true
				"crouch": f.crouching = true; f.body_mesh.scale.y = 0.6; f.body_mesh.position.y = 0.54
				"flag_walk": vel[i] = Vector3(2.5, 0, 0)
				"strafe_r": vel[i] = Vector3(0, 0, -2.5)
				"diagonal": vel[i] = Vector3(2.0, 0, 2.0)
				"run_fl": vel[i] = Vector3(4.6, 0, -4.6)
				"run_fr": vel[i] = Vector3(4.6, 0, 4.6)
				"run_bl": vel[i] = Vector3(-3.0, 0, -3.0)
				"slide": vel[i] = Vector3(7.0, 0, 0); f.crouching = true; f.body_mesh.scale.y = 0.6; f.body_mesh.position.y = 0.54
				"run_throw", "run_melee": vel[i] = Vector3(6.5, 0, 0)
				"aim_up": f.head.rotation.x = 0.6
				"aim_down": f.head.rotation.x = -0.6
			var lbl := Label3D.new(); lbl.text = states[i]; lbl.font_size = 64; lbl.pixel_size = 0.004
			lbl.position = f.position + Vector3(0, 2.2, 0); lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED; add_child(lbl)
		for fr in 20: await get_tree().process_frame
		for i in states.size():
			var lk: Node = fakes[i].get_node("Look")
			match states[i]:
				"melee", "throw", "reload", "wave", "shrug", "bow", "fistpump": lk.action(states[i])
				"grimy": lk._dirt = 0.85
				"shield_hit":
					lk.shield_freeze = true; lk.shield_hit(fakes[i].global_position + Vector3(-0.4, 1.3, 0.2)); lk._sh_hit = 0.8
				"shield_pop":
					lk.shield_freeze = true; lk.shield_hit(fakes[i].global_position + Vector3(-0.4, 1.3, 0.2), true); lk._sh_pop = 0.8; lk._sh_hit = 0.3
				"shield_refill":
					lk.shield_freeze = true; lk._sh_sweep = 0.55
				"shield_gold":
					lk.shield_freeze = true; lk.shield_hit(fakes[i].global_position + Vector3(-0.4, 1.3, 0.2), false, true); lk._sh_hit = 0.8
				"scorched":
					lk._dirt = 0.4; lk._scorch = 0.9
				"run_throw": lk.action("throw")
				"run_melee": lk.action("melee")
				"hit": lk.add_stain(fakes[i].global_position + Vector3(0, 1.1, 0), Vector3(-1, 0, 0))
				"headhit": lk.add_stain(fakes[i].global_position + Vector3(0, 1.7, 0), Vector3(-1, 0, 0))
				"dead_head":
					lk.add_stain(fakes[i].global_position + Vector3(0, 1.7, 0), Vector3(-1, 0, 0))
					fakes[i].alive = false; fakes[i].visible = false
				"dead_body":
					lk.add_stain(fakes[i].global_position + Vector3(0, 1.1, 0), Vector3(0, 0, 1))
					fakes[i].alive = false; fakes[i].visible = false
				"dead_stagger", "dead_spin", "dead_crumple":   # killed later, filmed in steps (--each)
					lk.death_style = str(states[i]).substr(5)
		for i in states.size():
			if str(states[i]).begins_with("flag"):
				var fl: Node3D = (load("res://assets/props/flag_%s.glb" % ("red" if states[i] == "flag_red" else "blue")) as PackedScene).instantiate()
				var holder := Node3D.new(); add_child(holder); holder.add_child(fl)
				fl.scale = Vector3.ONE * 1.26; fl.position = Vector3(0.47, 1.2, 0)
				flags[i] = holder
		var c3 := Camera3D.new(); c3.fov = 55; add_child(c3)
		if "--each" in OS.get_cmdline_user_args():   # one close shot per state, 3/4 front
			for i in states.size():
				var t1 := 0.0
				var hold_for := 0.7
				var st := str(states[i])
				if st.begins_with("dead"):
					hold_for = 1.4
				if st in ["run_throw", "run_melee", "throw", "melee", "reload"]:
					fakes[i].get_node("Look").action(st.replace("run_", ""))
					hold_for = 0.3
				if st in ["dead_stagger", "dead_spin", "dead_crumple"]:
					var lk2: Node = fakes[i].get_node("Look")
					lk2.add_stain(fakes[i].global_position + Vector3(0, 1.1, 0), Vector3(0, 0, 1))
					var fp0: Vector3 = fakes[i].global_position
					fakes[i].alive = false; fakes[i].visible = false
					for k in [0.15, 0.35, 0.6, 1.6]:
						while t1 < k:
							c3.look_at_from_position(fp0 + Vector3(2.8, 1.6, 2.2), fp0 + Vector3(0, 0.7, 0.4))
							await get_tree().process_frame
							t1 += get_process_delta_time()
						get_viewport().get_texture().get_image().save_png("%s/each_%02d_%s_%.2f.png" % [out, i, st, k])
					continue
				if st in ["wave", "shrug", "bow", "fistpump"]:
					fakes[i].get_node("Look").action(st)
					hold_for = {"wave": 1.2, "shrug": 0.9, "bow": 1.8, "fistpump": 0.7}[st]
				while t1 < hold_for:
					var fp3: Vector3 = fakes[i].global_position
					c3.look_at_from_position(fp3 + Vector3(2.6, 1.5, 1.4), fp3 + Vector3(0, 0.95, 0))
					await get_tree().process_frame
					t1 += get_process_delta_time()
				get_viewport().get_texture().get_image().save_png("%s/each_%02d_%s.png" % [out, i, states[i]])
			get_tree().quit()
			return
		for shot in [["moves_a", 0.25, Vector3(-13.5, 2.4, 0.0), Vector3(-22.5, 0.9, 0.0)], ["moves_b", 0.6, Vector3(-13.5, 2.4, 0.0), Vector3(-22.5, 0.9, 0.0)],
				["flag_front", 0.9, Vector3(-14.5, 1.8, -1.5), Vector3(-18, 1.2, -2.4)], ["flag_side", 1.2, Vector3(-18, 1.6, -7.0), Vector3(-18, 1.2, -2.4)]]:
			c3.look_at_from_position(shot[2], shot[3])
			var t0 := 0.0
			while t0 < float(shot[1]):
				await get_tree().process_frame
				t0 += get_process_delta_time()
			get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, shot[0]])
		get_tree().quit()
		return
	if close:   # four standing still, close up, front 3/4 and side
		var ids := ["chef", "sheriff", "chicken", "skeleton"]
		for i in ids.size():
			_make(ids[i], Vector3(-24, 0, (i - 1.5) * 1.6), 0.0, 0.0, "assault_rifle")
		var c2 := Camera3D.new(); c2.fov = 50; add_child(c2)
		for v in [[Vector3(-21.2, 1.45, -3.6), Vector3(-24, 1.15, -2.4), "close_front"], [Vector3(-23.6, 1.4, -5.6), Vector3(-23.6, 1.15, -0.8), "close_side"], [Vector3(-21.6, 1.45, 1.2), Vector3(-24, 1.15, 0.8), "close_chicken"], [Vector3(-21.8, 1.3, -2.4), Vector3(-24, 1.2, -2.4), "front_chef"]]:
			c2.look_at_from_position(v[0], v[1])
			for f in 30:
				await get_tree().process_frame
			get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, v[2]])
		if OS.has_environment("CT_DEBUG"):
			var f0: Node3D = fakes[3]
			var lk: Node = f0.get_node("Look")
			print("head -Z ", -f0.head.global_basis.z, " gun -Z ", -lk.gun.global_basis.z, " gun +X ", lk.gun.global_basis.x, " gun pos ", lk.gun.global_position, " player ", f0.global_position)
			var sk: Skeleton3D = lk.model.get_meta("skeleton")
			print("skel basis ", sk.global_basis, " RH ", sk.global_transform * sk.get_bone_global_pose(sk.find_bone("RightHand")).origin)
			var g: Node3D = lk.gun
			var aabb := AABB()
			for c in g.get_children():
				if c is MeshInstance3D: aabb = aabb.merge((c as MeshInstance3D).get_aabb()) if aabb.size != Vector3.ZERO else (c as MeshInstance3D).get_aabb()
			print("gun local aabb ", aabb)
		get_tree().quit()
		return
	for i in Chars.IDS.size():
		var sp: float = [0.0, 3.0, 7.0][i % 3]
		_make(Chars.IDS[i], Vector3(-24, 0, (i - 4.5) * 1.9), sp, float([0.0, 0.3, -0.3][i % 3]), guns[i % guns.size()])
	var cam := Camera3D.new(); cam.fov = 60; add_child(cam)
	var views := [[Vector3(-14, 1.6, -5.5), Vector3(-24, 1.0, -5.5), "left"], [Vector3(-14, 1.6, 4.0), Vector3(-24, 1.0, 4.0), "right"],
		[Vector3(-20, 1.4, -10), Vector3(-24, 1.0, -7.5), "side"]]
	var t := 0.0
	for v in views:
		cam.look_at_from_position(v[0], v[1])
		for f in 40:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, v[2]])
	get_tree().quit()

var _bob := 0.0
func _process(delta: float) -> void:
	# Move each stand-in back and forth along +X/-X a little so Look sees speed,
	# but keep them in frame: alternate direction each half second.
	_bob += delta
	for i in flags:
		fakes[i].get_node("Look").carry_flag(flags[i])
	for i in fakes.size():
		if vel.has(i):   # treadmill: moves, then pops back so it stays in frame
			fakes[i].global_position += vel[i] * delta
			if fmod(_bob, 1.5) < delta:
				fakes[i].global_position -= vel[i] * 1.5
			continue
		var dir: float = 1.0 if fmod(_bob, 1.0) < 0.5 else -1.0
		fakes[i].global_position.x += speeds[i] * delta * dir


## Looks through each character's own eyes: --fp [--char=a,b] [--gun=id]
func _first_person(out: String) -> void:
	var who := ["chef", "chicken", "alien", "skeleton"]
	var wid := "assault_rifle"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--char="): who = Array(a.substr(7).split(","))
		elif a.begins_with("--gun="): wid = a.substr(6)
	var i := 0
	for id in who:
		for aim in [0.0, -0.45]:
			_make(id, Vector3(-20 + i * 6.0, 0, 0), 0.0, aim, wid)
			var f: Node = fakes[fakes.size() - 1]
			f.fp = true
			f.body_mesh.visible = false
			var cam := Camera3D.new(); cam.near = 0.05; cam.fov = 75
			f.head.add_child(cam); cam.current = true
			if OS.get_environment("FPSIDE") != "":   # look at the arms from outside
				cam.position = Vector3(-1.0, 0.1, -0.4)
				cam.look_at_from_position(cam.global_position, f.head.global_transform * Vector3(0, -0.35, -0.35))
			for fr in 12: await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/fp_%s_%d.png" % [out, id, int(absf(aim) * 100)])
			f.queue_free(); fakes.clear(); speeds.clear()
			i += 1
