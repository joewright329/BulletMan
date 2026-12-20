extends Node3D
## Halo 3 style equipment: one-use items found on the map. You carry one at a
## time (walk over it to take it) and press the equipment key (H) to use it.
##
##   bubble   Bubble Shield: a dome nothing can shoot or blast through, either way.
##   regen    Regenerator: shields (then health) of everyone inside refill fast,
##            even under fire.
##   drainer  Power Drainer: tossed a few metres ahead; after a moment it drains
##            the shields (overshields too) of everyone close, thrower included.
##   cover    Deployable Cover: a waist-to-head energy wall in front of you. Stops
##            shots, blasts and people until it is shot down or runs out.
##   flare    Flare: a blinding burst. Enemies looking at it are whited out.
##   jammer   Radar Jammer: fills enemy motion trackers nearby with fake blips.
##
## This node is one used piece of equipment in the world. Every peer makes its own
## copy (player.gd _spawn_equipment, same node name everywhere) and runs its own
## clock; the host decides what it does to people (player.gd _server_tick and
## server_take_damage) and when a cover is shot down.

const KINDS := {
	"bubble": {"name": "Bubble Shield", "color": Color(0.35, 0.8, 1.0), "life": 12.0, "radius": 3.3},
	"regen": {"name": "Regenerator", "color": Color(0.35, 1.0, 0.45), "life": 10.0, "radius": 4.5},
	"drainer": {"name": "Power Drainer", "color": Color(0.8, 0.35, 1.0), "life": 8.0, "radius": 5.5},
	"cover": {"name": "Deployable Cover", "color": Color(1.0, 0.6, 0.2), "life": 20.0, "radius": 1.4},
	"flare": {"name": "Flare", "color": Color(1.0, 0.95, 0.75), "life": 3.0, "radius": 24.0},
	"jammer": {"name": "Radar Jammer", "color": Color(1.0, 0.85, 0.25), "life": 15.0, "radius": 30.0},
}
const ORDER := ["bubble", "regen", "drainer", "cover", "flare", "jammer"]
const Props := preload("res://scripts/art/prop_models.gd")
## Longest side of each Meshy model, in metres.
const MODEL_SIZE := {"bubble": 0.42, "regen": 0.5, "drainer": 0.4, "cover": 0.55, "flare": 0.4, "jammer": 0.5}

const REGEN_SHIELD := 70.0    # shield points a second inside a regenerator
const REGEN_HEALTH := 37.0    # health points a second once the shield is full
const DRAIN_ARM := 1.0        # seconds before a drainer starts
const DRAIN_RATE := 115.0      # shield points a second it takes
const COVER_HP := 260.0       # about two rifle bursts and a bit
const COVER_W := 2.6
const COVER_H := 1.9
const FLARE_BLIND := 2.6      # seconds of white-out when it goes off right in your face
const TOSS := 4.0             # a drainer lands this far ahead of you

var kind := "bubble"
var thrower := 0
var life := 10.0
var age := 0.0
var hp := COVER_HP
var _k: Dictionary
var _shell: MeshInstance3D
var _mat: ShaderMaterial
var _light: OmniLight3D
var _spin: Node3D
var _rings: Array[MeshInstance3D] = []
var _body: StaticBody3D
var _hit_flash := 0.0
var _gone := false


static func display_name(k: String) -> String:
	return str(KINDS[k]["name"]) if KINDS.has(k) else k


## Everyone: make one in the world. `left` is how long it has to go (a late joiner
## gets a shorter one).
static func make(parent: Node, k: String, node_name: String, by: int, at: Vector3, yaw: float, left: float) -> Node3D:
	var e: Node3D = load("res://scripts/equipment.gd").new()
	e.name = node_name
	e.kind = k
	e.thrower = by
	e.life = left
	e.age = maxf(0.0, float(KINDS[k]["life"]) - left)
	e.rotation.y = yaw
	parent.add_child(e)
	e.global_position = at
	return e


func _ready() -> void:
	_k = KINDS[kind]
	add_to_group("equipment_live")
	var c: Color = _k["color"]
	var base := build_model(kind)
	add_child(base)
	_light = OmniLight3D.new()
	_light.light_color = c
	_light.omni_range = 4.0
	_light.light_energy = 1.2
	_light.position.y = 0.8
	add_child(_light)
	match kind:
		"bubble":
			_shell = _dome(float(_k["radius"]), c, 1.0)
		"regen":
			_shell = _dome(float(_k["radius"]), c, 0.45)
			for i in 3:
				var r := MeshInstance3D.new()
				var t := TorusMesh.new()
				t.inner_radius = 0.92
				t.outer_radius = 1.0
				t.rings = 32
				t.ring_segments = 4
				r.mesh = t
				r.material_override = _glow(c, 0.8)
				add_child(r)
				_rings.append(r)
		"drainer":
			_shell = _dome(float(_k["radius"]), c, 0.0)  # grows in once it arms
			_spin = Node3D.new()
			add_child(_spin)
			for i in 6:
				var arc := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = Vector3(0.04, 0.04, 1.2)
				arc.mesh = bm
				arc.material_override = _glow(c, 1.0)
				arc.position = Vector3(0, 0.5, 0)
				arc.rotation = Vector3(randf() * TAU, randf() * TAU, 0)
				_spin.add_child(arc)
		"cover":
			_make_cover(c)
		"flare":
			_light.light_energy = 16.0
			_light.omni_range = 26.0
			_light.position.y = 0.0
			var ball := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.35
			sm.height = 0.7
			ball.mesh = sm
			ball.material_override = _glow(Color(1, 1, 0.92), 6.0)
			add_child(ball)
			_shell = ball
			_blind_viewers()
		"jammer":
			_spin = Node3D.new()
			_spin.position.y = 0.55
			add_child(_spin)
			var dish := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.22
			cm.bottom_radius = 0.05
			cm.height = 0.12
			dish.mesh = cm
			dish.material_override = _metal(Color(0.7, 0.7, 0.72))
			dish.rotation.x = 1.2
			dish.position.z = 0.08
			_spin.add_child(dish)
	_play_sound()


func _play_sound() -> void:
	var key: String = {"bubble": "shield_full", "regen": "shield_recharging", "drainer": "spark_zap",
		"cover": "mine_place", "flare": "explosion_small", "jammer": "spark_zap"}.get(kind, "mine_place")
	Audio.play_at(key, global_position, 2.0)


func _process(delta: float) -> void:
	age += delta
	life -= delta
	_hit_flash = maxf(0.0, _hit_flash - delta * 3.0)
	var lk: float = float(_k["life"])
	var grow := clampf(age / 0.3, 0.0, 1.0)
	var fade := clampf(life / 0.8, 0.0, 1.0)
	var flicker := 1.0 if life > 2.0 or fmod(life, 0.25) > 0.1 else 0.35   # blinks as it runs out
	match kind:
		"bubble":
			_shell.scale = Vector3.ONE * (ease(grow, 0.4))
			_mat.set_shader_parameter("strength", fade * flicker + _hit_flash)
		"regen":
			_shell.scale = Vector3.ONE * ease(grow, 0.4)
			_mat.set_shader_parameter("strength", 0.45 * fade * flicker)
			for i in _rings.size():
				var t := fmod(age * 0.6 + i / 3.0, 1.0)
				var r: float = float(_k["radius"]) * t
				_rings[i].scale = Vector3(r, 1.0, r)
				_rings[i].position.y = 0.05 + t * 0.4
				_rings[i].transparency = t
			_light.light_energy = 1.0 + sin(age * 6.0) * 0.4
		"drainer":
			var on := armed()
			_shell.scale = Vector3.ONE * (1.0 if on else 0.05)
			_mat.set_shader_parameter("strength", (0.55 + sin(age * 30.0) * 0.25) * fade if on else 0.0)
			_spin.rotate_y(delta * 9.0)
			_spin.rotate_x(delta * 5.0)
			_spin.visible = on
			_light.light_energy = (2.0 + randf() * 1.5) if on else 0.6
		"cover":
			_mat.set_shader_parameter("strength", (0.8 + _hit_flash * 1.5) * fade * flicker * minf(1.0, age / 0.25))
			_shell.scale.y = ease(clampf(age / 0.35, 0.0, 1.0), 0.4)
		"flare":
			var k := clampf(life / lk, 0.0, 1.0)
			_light.light_energy = 16.0 * k * (0.85 + randf() * 0.3)
			_shell.scale = Vector3.ONE * (0.6 + k * 0.6)
		"jammer":
			_spin.rotate_y(delta * 4.0)
			_light.light_energy = 1.5 if fmod(age, 0.6) < 0.15 else 0.2
	if life <= 0.0:
		_end()


func armed() -> bool:
	return kind != "drainer" or age >= DRAIN_ARM


func radius() -> float:
	return float(_k["radius"])


func centre() -> Vector3:
	return global_position + Vector3.UP * (0.0 if kind in ["bubble", "regen", "flare"] else 0.5)


func _end() -> void:
	if _gone:
		return
	_gone = true
	remove_from_group("equipment_live")
	queue_free()


# ---------------------------------------------------------------- host: cover hits

## Same calls as breakables.gd, so shots and blasts reach a cover wall.
func server_shot(origin: Vector3, end: Vector3, attacker: int, wid: String, dmg: float) -> void:
	if kind != "cover" or _gone or not multiplayer.is_server():
		return
	var local := global_transform.affine_inverse() * end
	if absf(local.x) > COVER_W * 0.5 + 0.2 or local.y < -0.2 or local.y > COVER_H + 0.3 or absf(local.z) > 0.5:
		return
	_server_hurt(dmg if wid != "flamer" else dmg * 0.5, attacker)


func server_blast(at: Vector3, radius_m: float, attacker: int) -> void:
	if kind != "cover" or _gone or not multiplayer.is_server():
		return
	var d := at.distance_to(global_position + Vector3.UP * 0.9)
	if d < radius_m + 1.0:
		_server_hurt(180.0 * clampf(1.0 - d / (radius_m + 1.0), 0.2, 1.0), attacker)


func server_send_state_to(_id: int) -> void:
	pass  # player.gd sends live equipment to a joiner


func _server_hurt(dmg: float, _attacker: int) -> void:
	hp -= dmg
	_hit.rpc(hp <= 0.0)


@rpc("authority", "call_local", "reliable")
func _hit(broken: bool) -> void:
	_hit_flash = 1.0
	if broken:
		Audio.play_at("glass_shatter", global_position + Vector3.UP, 0.0)
		_end()
	else:
		Audio.play_at("hit_shield", global_position + Vector3.UP, -4.0)


# ---------------------------------------------------------------- flare

## Everyone: whoever this machine runs (you, or the host's bots) and who is looking
## at the flare gets whited out, more the more squarely they look and the closer.
func _blind_viewers() -> void:
	for p in get_tree().get_nodes_in_group("players"):
		if not p.alive or not p.is_multiplayer_authority() or p.peer_id == thrower or Net.same_team(p.peer_id, thrower):
			continue
		var eye: Vector3 = p.head.global_position
		var to := global_position - eye
		var d := to.length()
		if d > radius():
			continue
		var look: Vector3 = -p.head.global_transform.basis.z
		var facing := look.dot(to.normalized())
		if facing < 0.1:
			continue
		var q := PhysicsRayQueryParameters3D.create(eye, global_position, 1)
		if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			continue
		var amt := clampf((facing - 0.1) / 0.7, 0.0, 1.0) * (1.0 - 0.5 * d / radius())
		p.blind_left = maxf(p.blind_left, FLARE_BLIND * amt)
		p.blind_max = maxf(p.blind_left, 0.01)


# ---------------------------------------------------------------- rules (host and HUD)

## True if a straight line from a to b crosses the skin of a live bubble shield
## (one end inside, the other outside). Shots, blasts and melee all go by this.
static func bubble_blocks(tree: SceneTree, a: Vector3, b: Vector3) -> Variant:
	for e in tree.get_nodes_in_group("equipment_live"):
		if e.kind != "bubble" or e.age < 0.15:
			continue
		var c: Vector3 = e.global_position
		var r: float = e.radius()
		if (a.distance_to(c) < r) != (b.distance_to(c) < r):
			return e
	return null


## Where a shot from a to b first meets a bubble's skin, or b if it doesn't.
static func clip_shot(tree: SceneTree, a: Vector3, b: Vector3) -> Vector3:
	var best := b
	var best_t := 1.0
	for e in tree.get_nodes_in_group("equipment_live"):
		if e.kind != "bubble" or e.age < 0.15:
			continue
		var c: Vector3 = e.global_position
		var r: float = e.radius()
		var dvec := b - a
		var f := a - c
		var qa := dvec.dot(dvec)
		var qb := 2.0 * f.dot(dvec)
		var qc := f.dot(f) - r * r
		var disc := qb * qb - 4.0 * qa * qc
		if qa < 0.0001 or disc < 0.0:
			continue
		var s := sqrt(disc)
		for t in [(-qb - s) / (2.0 * qa), (-qb + s) / (2.0 * qa)]:
			if t > 0.001 and t < best_t:
				best_t = t
				best = a + dvec * t
	return best


## Seconds-a-second of shield this spot gets back (regenerators), and shield it loses (drainers).
static func regen_at(tree: SceneTree, at: Vector3) -> bool:
	for e in tree.get_nodes_in_group("equipment_live"):
		if e.kind == "regen" and Vector2(at.x - e.global_position.x, at.z - e.global_position.z).length() < e.radius() \
				and absf(at.y - e.global_position.y) < 3.0:
			return true
	return false


static func drained_at(tree: SceneTree, at: Vector3) -> bool:
	for e in tree.get_nodes_in_group("equipment_live"):
		if e.kind == "drainer" and e.armed() and at.distance_to(e.centre()) < e.radius():
			return true
	return false


## A radar jammer of someone not on our side within range of this spot.
static func jammer_near(tree: SceneTree, at: Vector3, my_id: int) -> Node3D:
	for e in tree.get_nodes_in_group("equipment_live"):
		if e.kind == "jammer" and e.thrower != my_id and not Net.same_team(e.thrower, my_id) \
				and at.distance_to(e.global_position) < e.radius():
			return e
	return null


# ---------------------------------------------------------------- looks

func _dome(r: float, c: Color, strength: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 48
	sm.rings = 24
	if kind == "regen":
		sm.is_hemisphere = true
		sm.height = r
	m.mesh = sm
	_mat = ShaderMaterial.new()
	_mat.shader = _shield_shader()
	_mat.set_shader_parameter("tint", c)
	_mat.set_shader_parameter("strength", strength)
	_mat.set_shader_parameter("bands", 18.0 if kind == "bubble" else 10.0)
	m.material_override = _mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	if kind == "drainer":
		m.position.y = 0.5
	return m


func _make_cover(c: Color) -> void:
	# Two metal posts on a low foot, an energy pane between them.
	for sx in [-1.0, 1.0]:
		var post := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.14, COVER_H + 0.1, 0.22)
		post.mesh = bm
		post.material_override = _metal(Color(0.32, 0.33, 0.36))
		post.position = Vector3(sx * COVER_W * 0.5, (COVER_H + 0.1) * 0.5, 0)
		add_child(post)
		var tip := MeshInstance3D.new()
		var tm := BoxMesh.new()
		tm.size = Vector3(0.16, 0.08, 0.24)
		tip.mesh = tm
		tip.material_override = _glow(c, 2.0)
		tip.position = Vector3(sx * COVER_W * 0.5, COVER_H + 0.12, 0)
		add_child(tip)
	var foot := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(COVER_W + 0.2, 0.12, 0.5)
	foot.mesh = fm
	foot.material_override = _metal(Color(0.28, 0.29, 0.31))
	foot.position.y = 0.06
	add_child(foot)
	_shell = MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(COVER_W, COVER_H, 0.06)
	_shell.mesh = pm
	_mat = ShaderMaterial.new()
	_mat.shader = _shield_shader()
	_mat.set_shader_parameter("tint", c)
	_mat.set_shader_parameter("strength", 0.8)
	_mat.set_shader_parameter("bands", 12.0)
	_mat.set_shader_parameter("flat_pane", true)
	_shell.material_override = _mat
	_shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shell.position.y = COVER_H * 0.5 + 0.05
	add_child(_shell)
	# Solid to shots, blasts and people (world layer, like a wall).
	_body = StaticBody3D.new()
	_body.collision_layer = 1
	_body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(COVER_W, COVER_H, 0.3)
	cs.shape = box
	cs.position.y = COVER_H * 0.5 + 0.05
	_body.add_child(cs)
	add_child(_body)
	add_to_group("breakables")   # explosion.gd and player.gd hand it shots and blasts


const SHIELD_SHADER := preload("res://shaders/equipment_shield.gdshader")
static func _shield_shader() -> Shader:
	return SHIELD_SHADER


static func _glow(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


static func _metal(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = 0.8
	m.roughness = 0.35
	return m


## The item itself, about 0.5 m tall: on its pickup stand and where it was set down.
static func build_model(k: String) -> Node3D:
	# The Meshy model when there is one (assets/props/eq_<kind>.glb), else built here.
	var made: Node3D = Props.fitted("eq_" + k, float(MODEL_SIZE.get(k, 0.45)), true, true)
	if made:
		return made
	var root := Node3D.new()
	var c: Color = KINDS[k]["color"] if KINDS.has(k) else Color.WHITE
	var dark := _metal(Color(0.2, 0.21, 0.23))
	var steel := _metal(Color(0.55, 0.56, 0.6))
	var add := func(mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO) -> void:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.position = pos
		mi.rotation = rot
		root.add_child(mi)
	var cyl := func(r_top: float, r_bot: float, h: float, segs := 16) -> CylinderMesh:
		var cm := CylinderMesh.new()
		cm.top_radius = r_top
		cm.bottom_radius = r_bot
		cm.height = h
		cm.radial_segments = segs
		return cm
	var box := func(size: Vector3) -> BoxMesh:
		var bm := BoxMesh.new()
		bm.size = size
		return bm
	match k:
		"bubble":
			# A squat emitter with a glowing lens on top and three feet.
			add.call(cyl.call(0.16, 0.2, 0.18), dark, Vector3(0, 0.12, 0))
			add.call(cyl.call(0.13, 0.16, 0.06), steel, Vector3(0, 0.24, 0))
			var lens := SphereMesh.new()
			lens.radius = 0.11
			lens.height = 0.11
			lens.is_hemisphere = true
			add.call(lens, _glow(c, 3.0), Vector3(0, 0.27, 0))
			for i in 3:
				var a := i * TAU / 3.0
				add.call(box.call(Vector3(0.05, 0.04, 0.16)), steel, Vector3(cos(a) * 0.2, 0.03, sin(a) * 0.2), Vector3(0, -a, 0))
		"regen":
			# A tall canister with a green band and a cross.
			add.call(cyl.call(0.12, 0.14, 0.42), dark, Vector3(0, 0.23, 0))
			add.call(cyl.call(0.145, 0.145, 0.06), _glow(c, 2.5), Vector3(0, 0.3, 0))
			add.call(cyl.call(0.08, 0.12, 0.06), steel, Vector3(0, 0.47, 0))
			add.call(box.call(Vector3(0.18, 0.05, 0.05)), _glow(c, 3.0), Vector3(0, 0.15, 0.13))
			add.call(box.call(Vector3(0.05, 0.18, 0.05)), _glow(c, 3.0), Vector3(0, 0.15, 0.13))
		"drainer":
			# A spiked ball with a purple core.
			var core := SphereMesh.new()
			core.radius = 0.13
			core.height = 0.26
			add.call(core, _glow(c, 2.5), Vector3(0, 0.22, 0))
			var shell := SphereMesh.new()
			shell.radius = 0.16
			shell.height = 0.32
			shell.radial_segments = 8
			shell.rings = 4
			var cage := _metal(Color(0.25, 0.25, 0.28))
			cage.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			add.call(shell, cage, Vector3(0, 0.22, 0))
			for i in 8:
				var a := i * TAU / 8.0
				var dirv := Vector3(cos(a), 0.35 if i % 2 == 0 else -0.35, sin(a)).normalized()
				var spike: CylinderMesh = cyl.call(0.0, 0.035, 0.14, 6)
				var mi := MeshInstance3D.new()
				mi.mesh = spike
				mi.material_override = steel
				root.add_child(mi)
				mi.position = Vector3(0, 0.22, 0) + dirv * 0.2
				mi.look_at_from_position(mi.position, mi.position + dirv, Vector3.UP if absf(dirv.y) < 0.9 else Vector3.RIGHT)
				mi.rotate_object_local(Vector3.RIGHT, -PI / 2.0)
		"cover":
			# A folded panel pack with orange edges.
			add.call(box.call(Vector3(0.5, 0.3, 0.14)), dark, Vector3(0, 0.17, 0))
			add.call(box.call(Vector3(0.52, 0.04, 0.16)), _glow(c, 2.5), Vector3(0, 0.33, 0))
			add.call(box.call(Vector3(0.52, 0.04, 0.16)), steel, Vector3(0, 0.02, 0))
			for sx in [-0.2, 0.2]:
				add.call(box.call(Vector3(0.04, 0.26, 0.16)), _glow(c, 1.5), Vector3(sx, 0.17, 0))
		"flare":
			# A stubby flare stick with a red cap.
			add.call(cyl.call(0.05, 0.05, 0.34), _metal(Color(0.65, 0.12, 0.1)), Vector3(0, 0.2, 0))
			add.call(cyl.call(0.055, 0.055, 0.06), _glow(c, 3.0), Vector3(0, 0.4, 0))
			add.call(cyl.call(0.06, 0.06, 0.05), steel, Vector3(0, 0.04, 0))
		"jammer":
			# A box with an antenna and a yellow light.
			add.call(box.call(Vector3(0.26, 0.2, 0.2)), dark, Vector3(0, 0.12, 0))
			add.call(box.call(Vector3(0.27, 0.03, 0.21)), _glow(c, 2.0), Vector3(0, 0.2, 0))
			add.call(cyl.call(0.01, 0.015, 0.42), steel, Vector3(0.08, 0.42, 0.05))
			var bulb := SphereMesh.new()
			bulb.radius = 0.03
			bulb.height = 0.06
			add.call(bulb, _glow(Color(1, 0.3, 0.2), 4.0), Vector3(0.08, 0.64, 0.05))
	return root
