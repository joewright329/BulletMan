extends Node
## Dev helper: staged gameplay screenshots in a real hosted match with bots.
## Runs the real game (main.tscn) as host, then takes over every player with a puppet
## and stages moments: a sniper headshot, a frag grenade, a machete swing, paintball.
## xvfb-run godot --path . --rendering-driver opengl3 res://tools/showcase.tscn -- \
##   --host --bot --bot-fill --fill-to=4 --lobby-wait=1 --kills=0 --time=0 --map=desert \
##   --scene=headshot --out=/tmp/showcase
## Scenes: headshot, grenade, machete, paintball (add --mods=paintball), postmatch (add --kills=3),
## guns (muzzle flashes and shell casings, several guns firing at a wall).

const MainScene := preload("res://scenes/main.tscn")
const Weapons := preload("res://scripts/weapons.gd")


## Stands in for a player's bot: does only what the showcase tells it.
class Puppet extends Node:
	var p: Node
	var move := Vector2.ZERO
	var launched := 0
	var _want: Dictionary = {}
	var _prev: Dictionary = {}
	var hold: Dictionary = {}    # actions held until cleared
	var tap: Dictionary = {}     # actions pressed for one frame

	func _ready() -> void:
		p = get_parent()

	func held(action: String) -> bool:
		return _want.has(action)

	func just(action: String) -> bool:
		return _want.has(action) and not _prev.has(action)

	func think(_delta: float) -> void:
		_prev = _want
		_want = hold.duplicate()
		for a in tap:
			_want[a] = true
		tap = {}

	func on_launched(_kind: String) -> void:
		launched += 1

	func print_report() -> void:
		pass


var out := "/tmp/showcase"
var scene := "headshot"
var main: Node
var _shot_no := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--scene="):
			scene = a.substr(8)
	DirAccess.make_dir_recursive_absolute(out)
	get_tree().create_timer(600.0).timeout.connect(get_tree().quit)  # never hang
	main = MainScene.instantiate()
	get_tree().root.add_child.call_deferred(main)  # bots look for current_scene.world
	await get_tree().process_frame
	get_tree().current_scene = main
	if scene == "postmatch":
		var full := get_window().size
		get_window().size = Vector2i(384, 216)   # play the match fast, full size for the result
		Net.match_over.connect(func(_w: String) -> void:
			get_window().size = full
			for i in 3:
				await get_tree().create_timer(1.5).timeout
				shot("postmatch")
			get_tree().quit())
		return
	# Wait for the match: 4 players in, countdown over.
	while true:
		await get_tree().create_timer(0.5).timeout
		if main.players and main.players.get_child_count() >= 4 and not Net.is_frozen() and Net.match_running:
			break
	await get_tree().create_timer(1.0).timeout
	match scene:
		"headshot": await headshot()
		"grenade": await grenade()
		"machete": await machete()
		"paintball": await paintball()
		"guns": await guns()
	get_tree().quit()


func shot(tag: String) -> void:
	_shot_no += 1
	get_viewport().get_texture().get_image().save_png("%s/%s_%02d.png" % [out, tag, _shot_no])


func me() -> Node:
	return main.players.get_node(str(multiplayer.get_unique_id()))


func others() -> Array:
	var a := []
	for p in main.players.get_children():
		if p != me():
			a.append(p)
	return a


func take_over(p: Node) -> Puppet:
	if p.bot is Puppet:
		return p.bot
	if p.bot:
		p.bot.queue_free()
	var pup := Puppet.new()
	pup.name = "Puppet"
	p.add_child(pup)
	p.bot = pup
	return pup


func take_all() -> void:
	for p in main.players.get_children():
		take_over(p)


func give(p: Node, wid: String) -> void:
	p.weapons[p.active] = wid
	var d := Weapons.def(wid)
	p.ammo[wid] = {"mag": int(d["mag"]), "reserve": int(d["reserve"])}
	p._reload_left = 0.0
	p._update_gun_look()
	p._show_gun.rpc(wid)


func ray(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.collision_mask = 1
	for p in main.players.get_children():
		q.exclude += [p.get_rid()]
	return get_viewport().world_3d.direct_space_state.intersect_ray(q)


## A spot where you can stand and see `dist` metres ahead, clear, with floor under the far end.
## Returns [stand_pos, yaw, far_pos].
func find_lane(dist: float, tries := 60) -> Array:
	var best := []
	var points: Array = []
	for i in tries:
		points.append(main.pick_spawn_point())
	for pos in points:
		for k in 16:
			var yaw := TAU * k / 16.0
			var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
			var eye: Vector3 = pos + Vector3(0, 1.5, 0)
			var open := true
			for off in [0.0, 0.3, -0.3, 0.6, -0.6]:   # a wide clear view, not a corridor
				var f2 := fwd.rotated(Vector3.UP, off)
				if not ray(eye, eye + f2 * (dist + 3.0)).is_empty():
					open = false
				var low: Vector3 = pos + Vector3(0, 0.5, 0)   # crates and stalls below eye height
				if not ray(low, low + f2 * (dist + 1.0)).is_empty():
					open = false
			if not open:
				continue
			var far: Vector3 = pos + fwd * dist
			var down := ray(far + Vector3(0, 1.5, 0), far + Vector3(0, -2.0, 0))
			if down.is_empty() or absf(down["position"].y - pos.y) > 0.6:
				continue
			# Also the sides of the far spot (room for a second target).
			var side := fwd.cross(Vector3.UP)
			if not ray(far + Vector3(0, 1.0, 0), far + Vector3(0, 1.0, 0) + side * 2.0).is_empty():
				continue
			return [pos, yaw, down["position"]]
	return best


func place(p: Node, at: Vector3, face: Vector3) -> void:
	p.global_position = at + Vector3(0, 0.05, 0)
	p.velocity = Vector3.ZERO
	var d := face - at
	p.rotation.y = atan2(-d.x, -d.z)


func aim(p: Node, at: Vector3) -> void:
	var eye: Vector3 = p.camera.global_position
	var d := at - eye
	p.rotation.y = atan2(-d.x, -d.z)
	p.head.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())


func settle(t := 1.2) -> void:
	await get_tree().create_timer(t).timeout


func head_of(p: Node) -> Vector3:
	return p.global_position + Vector3(0, p.body_height() - 0.17, 0)


## The others stand far away so they don't wander in front of the camera.
func park(keep: Array) -> void:
	var i := 0
	for p in others():
		if p in keep:
			continue
		p.global_position = Vector3(500 + i * 5, -50, 500)
		p.visible = false
		p.set_physics_process(false)   # no falling (and no "fell to their death")
		i += 1


func headshot() -> void:
	take_all()
	var lane := find_lane(7.5)
	var m := me()
	var t: Node = others()[0]
	park([t])
	place(m, lane[0], lane[2])
	place(t, lane[2], lane[0])
	give(m, "sniper")
	await settle()
	aim(m, head_of(t))
	shot("headshot_aim")
	m.bot.tap["fire"] = true
	for w in [0.03, 0.12, 0.3, 0.6, 1.2]:
		await get_tree().create_timer(w).timeout
		shot("headshot")
	# Walk up for a closer look at the body (the neck keeps pumping a few seconds).
	var side: Vector3 = (lane[0] - lane[2]).normalized().cross(Vector3.UP)
	var near: Vector3 = lane[2] + (lane[0] - lane[2]).normalized() * 2.2 + side * 1.2
	place(m, near, lane[2])
	await get_tree().create_timer(0.1).timeout
	aim(m, lane[2] + Vector3(0, 0.3, 0))
	for i in 4:
		await get_tree().create_timer(0.35).timeout
		shot("headshot_close")


func grenade() -> void:
	take_all()
	var lane := find_lane(6.5)
	var m := me()
	var a: Node = others()[0]
	var b: Node = others()[1]
	park([a, b])
	var fwd: Vector3 = (lane[2] - lane[0]).normalized()
	var side := fwd.cross(Vector3.UP)
	place(m, lane[0], lane[2])
	place(a, lane[2] + side * 0.9, lane[0])
	place(b, lane[2] - side * 0.9 + fwd * 0.6, lane[0])
	m.grenades["frag"] = 4
	a.shield = 0.0   # shields already down: the blast finishes them both
	b.shield = 0.0
	m.grenade_kind = "frag"
	await settle()
	aim(m, lane[2] + Vector3(0, 1.8, 0))
	m.bot.tap["grenade"] = true
	await get_tree().create_timer(0.25).timeout
	# Land it between the two of them (a real throw bounces all over the place).
	for g in get_tree().root.find_children("*", "RigidBody3D", true, false):
		if g.get("kind") == "frag":
			g.global_position = lane[2] + Vector3(0, 0.3, 0) - fwd * 0.4
			g.linear_velocity = Vector3(0, -1, 0)
	aim(m, lane[2] + Vector3(0, 1.0, 0))
	shot("grenade_throw")
	await get_tree().create_timer(1.35).timeout
	for i in 24:
		await get_tree().create_timer(0.05).timeout
		shot("grenade")
	await settle(0.8)
	shot("grenade_after")
	await settle(1.5)
	shot("grenade_smoke")


func machete() -> void:
	take_all()
	var lane := find_lane(6.0)
	var m := me()
	var t: Node = others()[0]
	var t2: Node = others()[1]
	park([t, t2])
	var fwd: Vector3 = (lane[2] - lane[0]).normalized()
	var side := fwd.cross(Vector3.UP)
	place(m, lane[0], lane[2])
	# Facing away, a few steps ahead: the lunge closes in and the swing lands from behind.
	var at: Vector3 = lane[0] + fwd * 4.0
	place(t, at, at + fwd)
	place(t2, at + fwd * 2.5 + side * 1.5, lane[0])   # a witness facing you
	give(m, "machete")
	await settle()
	aim(m, t.global_position + Vector3(0, 1.0, 0))
	shot("machete_ready")
	m.bot.tap["fire"] = true
	for i in 16:
		await get_tree().create_timer(0.03).timeout
		shot("machete")
	await settle(0.5)
	shot("machete_after")


func paintball() -> void:
	# Let the bots play a while so the arena fills with everyone's colours.
	var full := get_window().size
	get_window().size = Vector2i(384, 216)   # software rendering: warm up at a tiny size
	await settle(30.0)
	get_window().size = full
	await settle(0.5)
	for i in 2:
		shot("paintball_play")
		await settle(2.0)
	take_all()
	var lane := find_lane(8.0)
	var m := me()
	park([])
	place(m, lane[0], lane[2])
	give(m, "smg")
	await settle(0.5)
	# Spray across the far wall.
	m.bot.hold["fire"] = true
	for i in 40:
		var a := sin(i * 0.35) * 0.5
		m.rotation.y = lane[1] + a
		m.head.rotation.x = cos(i * 0.5) * 0.12 - 0.05
		await get_tree().create_timer(0.05).timeout
	m.bot.hold.erase("fire")
	m.rotation.y = lane[1]
	m.head.rotation.x = -0.05
	await settle(0.4)
	shot("paintball_wall")


## Several guns fire down a lane: muzzle flashes, smoke and casings flying out.
func guns() -> void:
	var GunFx = load("res://scripts/art/gun_fx.gd")
	if GunFx and "flash_time" in GunFx:
		GunFx.flash_time = 0.5   # software rendering is slow: keep each flash up long enough to catch
	take_all()
	var lane := find_lane(6.0)
	var m := me()
	park([])
	place(m, lane[0], lane[2])
	for wid in ["rifle", "smg", "shotgun", "sniper", "pistol"]:
		give(m, wid)
		await settle(0.8)
		aim(m, lane[2] + Vector3(0, 1.0, 0))
		for k in 3:
			m.bot.tap["fire"] = true
			await get_tree().process_frame
			await get_tree().process_frame
			if k == 1:
				shot("guns_" + wid)
			await settle(0.12 if wid in ["rifle", "smg"] else 0.6)
		await settle(0.25)
		shot("guns_" + wid + "_after")
		m.head.rotation.x = -0.75   # look down at the casings
		await settle(0.6)
		shot("guns_" + wid + "_floor")
