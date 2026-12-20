extends Node3D
## Explosive barrels and breakable glass (Joe, 2026-12-19).
##  - Barrels: a few fuel drums and gas bottles stand against walls on some maps. Shoot
##    one enough (or blast it) and it catches, hisses for a moment, then blows up like a
##    grenade. The kill goes to whoever set it off, and one barrel can set off the next.
##    A destroyed barrel comes back after a while, when nobody is standing in its spot.
##  - Glass: see-through panes a map already has (the Server Farm's control-room window,
##    Head Office's meeting rooms) now stop bullets until shot, then shatter and stay open
##    for a while. The casino's revolving doors are left alone (people walk through them).
## The host decides everything: where barrels go, every hit, every blast. Everyone else is
## told the layout when they join (main.gd sends state to a joiner) and each break as it
## happens. Lives at Map/Breakables on every peer.

const Explosion := preload("res://scripts/explosion.gd")
const Props := preload("res://scripts/art/props.gd")

const BARREL_HP := 30.0          # about five rifle rounds, two pistol shots, one shotgun blast
const BARREL_FUSE := 0.7         # seconds burning before it goes off
const BARREL_DAMAGE := 110.0     # a frag's old punch (frags went to 125 in bot test round 4)
const BARREL_RADIUS := 5.0
const BARREL_BACK := 45.0        # seconds before a destroyed barrel is replaced
const GLASS_BACK := 90.0

# Which maps get barrels: how many, what they look like. Glass: true = make the map's own
# see-through panes breakable. Keep barrels off maps where a blast would be unfair indoors.
const PLAN := {
	"desert": {"barrels": 6, "look": "fuel"},
	"steel_mill": {"barrels": 7, "look": "rust"},
	"mine": {"barrels": 6, "look": "keg"},
	"antarctica": {"barrels": 5, "look": "fuel"},
	"wet_market": {"barrels": 5, "look": "gas"},
	"space": {"barrels": 4, "look": "coolant"},
	"data_centre": {"glass": true},
	"office": {"glass": true},
}
const LOOKS := {
	# body colour, band colour, radius, height
	"fuel": [Color(0.62, 0.1, 0.07), Color(0.85, 0.75, 0.2), 0.32, 0.95],
	"rust": [Color(0.45, 0.22, 0.1), Color(0.2, 0.2, 0.2), 0.32, 0.95],
	"keg": [Color(0.55, 0.35, 0.2), Color(0.2, 0.2, 0.2), 0.3, 0.8],   # powder keg: the Deep Shaft's own barrel model
	"gas": [Color(0.75, 0.12, 0.1), Color(0.85, 0.85, 0.8), 0.17, 1.0],
	"coolant": [Color(0.15, 0.35, 0.75), Color(0.9, 0.9, 0.9), 0.28, 1.1],
}

var map_id := "desert"
var items: Array = []        # each: {kind, pos (barrel) / node (glass), hp, body, alive, look}
var _built := false
var _glass_done := false
var _rng := RandomNumberGenerator.new()


static func attach(map: Node3D, id: String) -> void:
	if not PLAN.has(id) or OS.get_cmdline_user_args().has("--no-breakables"):
		return
	var b: Node3D = load("res://scripts/breakables.gd").new()
	b.name = "Breakables"
	b.map_id = id
	map.add_child(b)


func _ready() -> void:
	add_to_group("breakables")
	_rng.seed = hash(map_id) + 77
	for i in 4:
		await get_tree().physics_frame
	var plan: Dictionary = PLAN[map_id]
	# Glass panes come from the map itself, so every peer finds the same ones.
	if plan.get("glass", false):
		_find_glass()
	_glass_done = true
	# Barrel spots are picked by the host and sent to everyone else.
	if multiplayer.is_server() or not multiplayer.has_multiplayer_peer():
		var spots := _pick_barrel_spots(int(plan.get("barrels", 0)))
		_make_barrels(spots, str(plan.get("look", "fuel")))
		_built = true
	if OS.get_cmdline_user_args().has("--barrel-test") and multiplayer.is_server():
		_barrel_test.call_deferred()
	if OS.get_cmdline_user_args().has("--breakables"):
		print("BREAKABLES %s: %d barrels, %d panes" % [map_id, items.filter(func(it): return it["kind"] == "barrel").size(),
			items.filter(func(it): return it["kind"] == "glass").size()])


# ---------------------------------------------------------------- layout

func _ray(a: Vector3, b: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	return get_world_3d().direct_space_state.intersect_ray(q)


func _static(h: Dictionary) -> bool:
	return not h.is_empty() and (h.collider is CSGShape3D or h.collider is StaticBody3D)


func _map_bounds() -> AABB:
	var box := AABB()
	var first := true
	for n in get_parent().find_children("*", "CSGShape3D", true, false):
		var c := n as CSGShape3D
		if not c.use_collision:
			continue
		var b := c.global_transform * c.get_aabb()
		if b.size.length() > 600.0:
			continue
		box = b if first else box.merge(b)
		first = false
	return box


## Floor spots tight against a wall, away from spawns, weapons, flags and other barrels,
## with plenty of room in front so a barrel never blocks a way through.
func _pick_barrel_spots(n: int) -> Array:
	if n <= 0:
		return []
	var bounds := _map_bounds()
	var keep_clear: Array = []
	for g in ["spawn_points", "pickups", "powerups", "equipment_pickups", "launchers"]:
		for k in get_tree().get_nodes_in_group(g):
			if k is Node3D:
				keep_clear.append((k as Node3D).global_position)
	for key in ["FLAG_BASES", "JUMP_PADS", "TELEPORTERS"]:
		var v = get_parent().get(key)
		if v is Array:
			for e in v:
				if e is Vector3:
					keep_clear.append(e)
				elif e is Array and not e.is_empty() and e[0] is Vector3:
					keep_clear.append(e[0])
				elif e is Dictionary:
					for vv in e.values():
						if vv is Vector3:
							keep_clear.append(vv)
	var spots: Array = []
	var tries := 0
	while spots.size() < n and tries < n * 80:
		tries += 1
		var x := _rng.randf_range(bounds.position.x + 2.0, bounds.end.x - 2.0)
		var z := _rng.randf_range(bounds.position.z + 2.0, bounds.end.z - 2.0)
		var h := _ray(Vector3(x, bounds.end.y + 2.0, z), Vector3(x, bounds.position.y - 1.0, z))
		# also try indoor floors: from just under a roof
		if _static(h) and (h.normal as Vector3).y > 0.95 and _rng.randf() < 0.5:
			var under := _ray(h.position + Vector3.DOWN * 0.3, Vector3(x, bounds.position.y - 1.0, z))
			if _static(under) and (under.normal as Vector3).y > 0.95:
				h = under
		if not _static(h) or (h.normal as Vector3).y < 0.95:
			continue
		var g: Vector3 = h.position
		if g.y > bounds.position.y + 12.0 and _rng.randf() < 0.7:
			continue   # mostly on the main floors, not up on roofs
		# nearest wall within 2 m
		var wall := {}
		for k in 12:
			var d := Vector3(cos(k * TAU / 12.0), 0, sin(k * TAU / 12.0))
			var w := _ray(g + Vector3.UP * 0.5, g + Vector3.UP * 0.5 + d * 2.0)
			if _static(w) and absf((w.normal as Vector3).y) < 0.3 and (wall.is_empty() or g.distance_to(w.position) < g.distance_to(wall.position)):
				wall = w
		if wall.is_empty():
			continue
		var nrm: Vector3 = (wall.normal as Vector3) * Vector3(1, 0, 1)
		nrm = nrm.normalized()
		var at: Vector3 = Vector3(wall.position.x, g.y, wall.position.z) + nrm * 0.42
		# room in front: at least 3.5 m open away from the wall, and 1.2 m to both sides
		var open := _ray(at + Vector3.UP * 0.6, at + Vector3.UP * 0.6 + nrm * 3.5)
		if not open.is_empty():
			continue
		var side := nrm.cross(Vector3.UP)
		if not _ray(at + Vector3.UP * 0.6 + nrm * 0.9, at + Vector3.UP * 0.6 + nrm * 0.9 + side * 1.2).is_empty() \
				and not _ray(at + Vector3.UP * 0.6 + nrm * 0.9, at + Vector3.UP * 0.6 + nrm * 0.9 - side * 1.2).is_empty():
			continue   # a narrow passage: leave it clear
		# standing on solid floor, nothing above for 2 m
		var floor_h := _ray(at + Vector3.UP * 0.5, at + Vector3.DOWN * 0.4)
		if not _static(floor_h) or not _ray(at + Vector3.UP * 0.2, at + Vector3.UP * 2.0).is_empty():
			continue
		at.y = floor_h.position.y
		var ok := true
		for c: Vector3 in keep_clear:
			if c.distance_to(at) < 4.0:
				ok = false
				break
		for s in spots:
			if (s as Vector3).distance_to(at) < 7.0:
				ok = false
				break
		if ok:
			spots.append(at)
			# a second barrel beside it now and then
			if spots.size() < n and _rng.randf() < 0.5:
				var buddy := at + side * 0.75
				var fh := _ray(buddy + Vector3.UP * 0.5, buddy + Vector3.DOWN * 0.4)
				if _static(fh) and _ray(at + Vector3.UP * 0.5, buddy + Vector3.UP * 0.5 + side * 0.4).is_empty():
					buddy.y = fh.position.y
					spots.append(buddy)
	return spots


func _make_barrels(spots: Array, look: String) -> void:
	for p: Vector3 in spots:
		var i := items.size()
		var body := _barrel_body(look, i)
		add_child(body)
		body.global_position = p
		body.rotation.y = _rng.randf() * TAU
		items.append({"kind": "barrel", "pos": p, "hp": BARREL_HP, "body": body, "alive": true, "look": look,
			"lit": false, "back_t": 0.0})


func _barrel_body(look: String, i: int) -> StaticBody3D:
	var l: Array = LOOKS.get(look, LOOKS["fuel"])
	var r: float = l[2]
	var h: float = l[3]
	var body := StaticBody3D.new()
	body.name = "Barrel%d" % i
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = r
	shape.height = h
	cs.shape = shape
	cs.position.y = h / 2.0
	body.add_child(cs)
	# the first mesh child's material tells surface_fx this is metal (sparks, clang)
	if look == "keg":
		var model := _drum_model(look, r, h)
		if model:
			var probe := MeshInstance3D.new()   # hidden: tells bullets what it's made of
			var pm := StandardMaterial3D.new()
			pm.metallic = 0.0
			probe.material_override = pm
			probe.visible = false
			body.add_child(probe)
			body.add_child(model)
			return body
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = 16
	mi.mesh = cm
	mi.position.y = h / 2.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = l[0]
	mat.metallic = 0.6
	mat.roughness = 0.55
	if look in ["fuel", "rust"] and ResourceLoader.exists("res://assets/textures/steel_mill/rust.jpg"):
		# weathered: the foundry's rust photo under the paint
		mat.albedo_texture = load("res://assets/textures/steel_mill/rust.jpg")
		mat.normal_enabled = true
		mat.normal_texture = load("res://assets/textures/steel_mill/rust_n.png")
		mat.uv1_triplanar = true
		mat.uv1_scale = Vector3.ONE * 1.4
		mat.albedo_color = Color(1.0, 0.42, 0.36) if look == "fuel" else Color(0.95, 0.9, 0.85)
		mat.roughness = 0.75
		mat.metallic = 0.45
	mi.material_override = mat
	body.add_child(mi)
	var band := mat.duplicate() as StandardMaterial3D if mat.albedo_texture else StandardMaterial3D.new()
	band.albedo_color = l[1]
	band.metallic = 0.6
	band.roughness = 0.5
	if look == "gas":   # a gas bottle: domed top and a valve
		var top := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = r
		sm.height = r * 2.0
		top.mesh = sm
		top.position.y = h
		top.material_override = mat
		body.add_child(top)
		var valve := MeshInstance3D.new()
		var vm := CylinderMesh.new()
		vm.top_radius = 0.04
		vm.bottom_radius = 0.05
		vm.height = 0.14
		valve.mesh = vm
		valve.position.y = h + r + 0.05
		valve.material_override = band
		body.add_child(valve)
	else:   # a drum: two rolled hoops and a hazard band
		for y in [0.22, 0.5, 0.78]:
			var hoop := MeshInstance3D.new()
			var tm := CylinderMesh.new()
			tm.top_radius = r + 0.012
			tm.bottom_radius = r + 0.012
			tm.height = 0.05 if y != 0.5 else 0.14
			tm.radial_segments = 16
			hoop.mesh = tm
			hoop.position.y = h * y
			hoop.material_override = band if y == 0.5 else mat
			body.add_child(hoop)
		var cap := MeshInstance3D.new()
		var cpm := CylinderMesh.new()
		cpm.top_radius = 0.05
		cpm.bottom_radius = 0.05
		cpm.height = 0.04
		cap.mesh = cpm
		cap.position = Vector3(r * 0.5, h + 0.02, 0)
		cap.material_override = band
		body.add_child(cap)
	return body


## The Deep Shaft's Meshy barrel (a wooden powder keg), sized to fit. null if it's missing.
func _drum_model(look: String, r: float, h: float) -> Node3D:
	var ps := Props.scene("mine", "barrel")
	if ps == null:
		return null
	var inst: Node3D = ps.instantiate()
	var box := Props.bounds("mine", "barrel")
	var k := h / maxf(box.size.y, 0.01)
	var holder := Node3D.new()
	holder.add_child(inst)
	inst.scale = Vector3.ONE * k
	inst.position = -Vector3(box.get_center().x, box.position.y, box.get_center().z) * k
	return holder


## Thin, upright, see-through panes the map already has become breakable glass.
func _find_glass() -> void:
	var found: Array = []
	for n in get_parent().find_children("*", "CSGBox3D", true, false):
		var b := n as CSGBox3D
		if b.use_collision or not b.is_visible_in_tree():
			continue
		var m := b.material as BaseMaterial3D
		if m == null or m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED or m.albedo_color.a > 0.5:
			continue
		var s := b.size
		var thin := minf(s.x, s.z)
		var wide := maxf(s.x, s.z)
		if thin > 0.2 or s.y < 0.8 or s.y > 4.0 or wide < 0.8:
			continue
		found.append(b)
	found.sort_custom(func(a, b): return str(a.get_path()) < str(b.get_path()))
	var shine: Dictionary = {}
	for b: CSGBox3D in found:
		# intact panes catch the light a little more, so you can tell there's glass there
		var src := b.material as BaseMaterial3D
		if not shine.has(src):
			var m2 := src.duplicate() as BaseMaterial3D
			m2.albedo_color = Color(0.75, 0.88, 0.95, maxf(src.albedo_color.a, 0.32))
			m2.roughness = 0.04
			m2.metallic = 0.5
			m2.metallic_specular = 0.9
			m2.albedo_texture = _glint_tex()   # soft diagonal glints, so it reads as glass
			m2.uv1_triplanar = true
			m2.uv1_scale = Vector3.ONE * 0.35
			shine[src] = m2
		b.material = shine[src]
		var i := items.size()
		var body := StaticBody3D.new()
		body.name = "Glass%d" % i
		body.collision_layer = 1
		body.collision_mask = 0
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = b.size
		cs.shape = shape
		body.add_child(cs)
		# a stand-in mesh so bullets read as glass (surface_fx looks at the first mesh child)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = b.size
		mi.mesh = bm
		mi.material_override = b.material
		mi.visible = false
		body.add_child(mi)
		add_child(body)
		body.global_transform = b.global_transform
		items.append({"kind": "glass", "node": b, "body": body, "hp": 1.0, "alive": true, "back_t": 0.0})


## Dev check (host, --barrel-test): 30 s in, put fill bot -1 beside the first barrel, set it
## off as player 1 and break the first pane, so a joiner's log shows the breaks arriving.
func _barrel_test() -> void:
	await get_tree().create_timer(30.0).timeout
	for i in items.size():
		if items[i]["kind"] == "barrel":
			var victim := Net.player_node(-1)
			if victim and victim.alive:
				victim.global_position = (items[i]["body"] as Node3D).global_position + Vector3(0.9, 0.2, 0)
				victim.shield = 0.0
				victim.health = 30.0
			print("BREAK test: lighting barrel %d" % i)
			_server_damage(i, 999.0, 1, (items[i]["body"] as Node3D).global_position)
			break
	for i in items.size():
		if items[i]["kind"] == "glass":
			print("BREAK test: shooting pane %d" % i)
			server_shot((items[i]["body"] as Node3D).global_position + Vector3(3, 0, 3), (items[i]["body"] as Node3D).global_position, 1, "rifle", 7.0)
			_server_damage(i, 7.0, 1, (items[i]["body"] as Node3D).global_position)
			break


# ---------------------------------------------------------------- host: damage

## A bullet landed at `end` (host). Finds the barrel or pane it struck, if any.
func server_shot(origin: Vector3, end: Vector3, attacker: int, wid: String, dmg: float) -> void:
	if not multiplayer.is_server():
		return
	var dir := (end - origin).normalized()
	var h := _ray(end - dir * 0.4, end + dir * 0.4)
	if h.is_empty():
		return
	for i in items.size():
		var it: Dictionary = items[i]
		if it["alive"] and h.collider == it["body"]:
			_server_damage(i, dmg if wid != "flamer" else BARREL_HP, attacker, h.position)
			return


## A blast went off (host): barrels in range catch, panes in range shatter.
func server_blast(at: Vector3, radius: float, attacker: int) -> void:
	if not multiplayer.is_server():
		return
	for i in items.size():
		var it: Dictionary = items[i]
		if not it["alive"]:
			continue
		var c: Vector3 = (it["body"] as Node3D).global_position
		if it["kind"] == "barrel":
			c += Vector3.UP * 0.5
		if c.distance_to(at) < radius + 0.4:
			_server_damage(i, 999.0, attacker, c)


func _server_damage(i: int, dmg: float, attacker: int, at: Vector3) -> void:
	var it: Dictionary = items[i]
	if it["kind"] == "glass":
		it["alive"] = false
		it["back_t"] = GLASS_BACK
		_shatter.rpc(i, at)
		return
	if it["lit"]:
		return
	it["hp"] = float(it["hp"]) - dmg
	it["by"] = attacker
	if float(it["hp"]) <= 0.0:
		it["lit"] = true
		_fuse.rpc(i)
		get_tree().create_timer(BARREL_FUSE).timeout.connect(func() -> void: _server_explode(i))
	else:
		_clang.rpc(i)


func _server_explode(i: int) -> void:
	var it: Dictionary = items[i]
	if not it["alive"]:
		return
	it["alive"] = false
	it["lit"] = false
	it["back_t"] = BARREL_BACK
	var at: Vector3 = (it["body"] as Node3D).global_position + Vector3.UP * 0.5
	_burst.rpc(i)   # hides it everywhere (and turns off its collision) before the blast
	var attacker := int(it.get("by", 0))
	if not Net.player_names.has(attacker):
		server_blast(at, BARREL_RADIUS, 0)   # whoever lit it has left: it still sets off its neighbours
		return
	Explosion.server_blast(get_tree(), get_world_3d().direct_space_state, at, BARREL_RADIUS, BARREL_DAMAGE,
		attacker, "barrel", at)


func _process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	for i in items.size():
		var it: Dictionary = items[i]
		if it["alive"] or float(it["back_t"]) <= 0.0:
			continue
		it["back_t"] = float(it["back_t"]) - delta
		if float(it["back_t"]) > 0.0:
			continue
		if _someone_near(i):
			it["back_t"] = 3.0   # wait for the spot to clear
			continue
		it["alive"] = true
		it["hp"] = BARREL_HP if it["kind"] == "barrel" else 1.0
		_restore.rpc(i)


func _someone_near(i: int) -> bool:
	var c: Vector3 = (items[i]["body"] as Node3D).global_position
	for p in get_tree().get_nodes_in_group("players"):
		if p.alive and (p as Node3D).global_position.distance_to(c) < 1.6:
			return true
	return false


# ---------------------------------------------------------------- everyone: show it

## Host to a joiner: where the barrels are and what is broken right now.
func server_send_state_to(id: int) -> void:
	var spots: Array = []
	var looks: Array = []
	var alive: Array = []
	for it in items:
		if it["kind"] == "barrel":
			spots.append(it["pos"])
			looks.append(it["look"])
		alive.append(it["alive"])
	_sync.rpc_id(id, spots, looks, alive)


@rpc("authority", "call_remote", "reliable")
func _sync(spots: Array, looks: Array, alive: Array) -> void:
	while not _glass_done:   # glass comes from the map first, barrels follow in the host's order
		await get_tree().physics_frame
	if not _built:
		_built = true
		for k in spots.size():
			_make_barrels([spots[k]], str(looks[k]))
	for i in mini(alive.size(), items.size()):
		_set_alive(i, bool(alive[i]))
	if OS.has_environment("BREAK_DEBUG"):
		print("BREAK sync: %d barrels, %d items, alive %s" % [spots.size(), items.size(), alive])


@rpc("authority", "call_local", "reliable")
func _clang(i: int) -> void:
	if i >= items.size():
		return
	var b: Node3D = items[i]["body"]
	if has_node("/root/Audio"):
		get_node("/root/Audio").play_at("barrel_clang", b.global_position + Vector3.UP * 0.5, -4.0)
	var tw := create_tween()   # a knock: it rocks on its base
	var base_rot := b.rotation
	tw.tween_property(b, "rotation", base_rot + Vector3(0.08, 0, 0.05), 0.05)
	tw.tween_property(b, "rotation", base_rot, 0.2)


@rpc("authority", "call_local", "reliable")
func _fuse(i: int) -> void:
	if i >= items.size():
		return
	var b: Node3D = items[i]["body"]
	var f := CPUParticles3D.new()
	f.name = "Fuse"
	f.amount = 30
	f.lifetime = 0.5
	f.direction = Vector3.UP
	f.spread = 25.0
	f.gravity = Vector3(0, 3.0, 0)
	f.initial_velocity_min = 1.0
	f.initial_velocity_max = 2.5
	f.scale_amount_min = 0.15
	f.scale_amount_max = 0.35
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(2.0, 0.9, 0.3)
	q.material = m
	f.mesh = q
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 0.3, 0.1, 0))
	f.color_ramp = g
	f.position = Vector3(0, float(LOOKS.get(items[i].get("look", "fuel"), LOOKS["fuel"])[3]) + 0.05, 0)
	b.add_child(f)
	var light := OmniLight3D.new()
	light.name = "FuseLight"
	light.light_color = Color(1.0, 0.55, 0.2)
	light.light_energy = 2.0
	light.omni_range = 3.5
	light.position = f.position
	b.add_child(light)
	if has_node("/root/Audio"):
		get_node("/root/Audio").play_at("barrel_fuse", b.global_position + Vector3.UP * 0.8, 0.0)


@rpc("authority", "call_local", "reliable")
func _burst(i: int) -> void:
	if i >= items.size():
		return
	var at: Vector3 = (items[i]["body"] as Node3D).global_position + Vector3.UP * 0.5
	_set_alive(i, false)
	if OS.has_environment("BREAK_DEBUG"):
		print("BREAK burst %d at %s" % [i, at])
	Explosion.flash(get_parent(), at, BARREL_RADIUS)
	# a scorch on the floor where it stood
	var dc := Decal.new()
	dc.size = Vector3(2.6, 1.0, 2.6)
	dc.texture_albedo = _scorch_tex()
	dc.modulate = Color(1, 1, 1, 0.85)
	add_child(dc)
	dc.global_position = at - Vector3.UP * 0.5
	get_tree().create_timer(BARREL_BACK - 1.0).timeout.connect(dc.queue_free)


@rpc("authority", "call_local", "reliable")
func _shatter(i: int, at: Vector3) -> void:
	if i >= items.size():
		return
	var b: CSGBox3D = items[i]["node"]
	_set_alive(i, false)
	if OS.has_environment("BREAK_DEBUG"):
		print("BREAK shatter %d" % i)
	# shards: a burst of glinting bits, both ways out of the frame, falling
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = true
	p.amount = 70
	p.lifetime = 1.6
	p.explosiveness = 0.95
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = b.size * 0.5
	p.spread = 180.0
	p.gravity = Vector3(0, -9.8, 0)
	p.initial_velocity_min = 0.5
	p.initial_velocity_max = 3.0
	p.angular_velocity_min = -400.0
	p.angular_velocity_max = 400.0
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.6
	var bm := BoxMesh.new()
	bm.size = Vector3(0.07, 0.005, 0.05)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.8, 0.95, 1.0, 0.7)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.metallic = 0.4
	m.roughness = 0.05
	m.emission_enabled = true
	m.emission = Color(0.4, 0.5, 0.55)
	bm.material = m
	p.mesh = bm
	p.local_coords = false
	add_child(p)
	p.global_transform = b.global_transform
	get_tree().create_timer(2.5).timeout.connect(p.queue_free)
	if has_node("/root/Audio"):
		get_node("/root/Audio").play_at("glass_shatter", at, 2.0)


@rpc("authority", "call_local", "reliable")
func _restore(i: int) -> void:
	_set_alive(i, true)
	if OS.has_environment("BREAK_DEBUG"):
		print("BREAK restore %d" % i)


func _set_alive(i: int, on: bool) -> void:
	if i >= items.size():
		return
	var it: Dictionary = items[i]
	it["alive"] = on
	var body: StaticBody3D = it["body"]
	body.collision_layer = 1 if on else 0
	if it["kind"] == "glass":
		(it["node"] as CSGBox3D).visible = on
	else:
		body.visible = on
		if on:
			it["lit"] = false
			it["hp"] = BARREL_HP
		for k in ["Fuse", "FuseLight"]:
			var n := body.get_node_or_null(k)
			if n:
				n.queue_free()


static var _glint: Texture2D
static func _glint_tex() -> Texture2D:
	if _glint:
		return _glint
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.55))
	g.add_point(0.12, Color(1, 1, 1, 1.0))
	g.add_point(0.22, Color(1, 1, 1, 0.5))
	g.add_point(0.55, Color(1, 1, 1, 0.45))
	g.add_point(0.62, Color(1, 1, 1, 0.85))
	g.set_color(g.get_point_count() - 1, Color(1, 1, 1, 0.55))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 128
	gt.height = 128
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(1, 1)
	_glint = gt
	return gt


static var _scorch: Texture2D
static func _scorch_tex() -> Texture2D:
	if _scorch:
		return _scorch
	var g := Gradient.new()
	g.set_color(0, Color(0.02, 0.02, 0.02, 0.95))
	g.add_point(0.55, Color(0.05, 0.04, 0.03, 0.6))
	g.set_color(g.get_point_count() - 1, Color(0, 0, 0, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 128
	gt.height = 128
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	_scorch = gt
	return gt
