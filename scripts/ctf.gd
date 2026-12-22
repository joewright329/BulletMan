extends Node3D
## Capture the Flag. Added under the map on every peer when the mode is "ctf".
## Each team has a flag at its base (the two spawn points farthest apart).
## Touch the enemy flag to grab it, bring it to your own base while your flag
## is home to score. A dropped flag goes home when a teammate touches it, or
## after RETURN_TIME. The host decides everything; peers just show it.

const PadKit := preload("res://scripts/art/pad_kit.gd")
const RETURN_TIME := 25.0
const TOUCH := 1.6          # metres, flat distance to grab or return a flag
const TOUCH_UP := 2.4       # metres up or down

var bases: Array = [Vector3.ZERO, Vector3.ZERO]
var state: Array = ["home", "home"]   # home, carried, dropped
var carrier: Array = [0, 0]           # peer id carrying each team's flag
var pos: Array = [Vector3.ZERO, Vector3.ZERO]
var _drop_t: Array = [0.0, 0.0]
var _flags: Array = []
var _ready_done := false
var _shown: Array = ["home", "home"]   # state each flag is drawn in


## Looks only: a flag that is dropped tips over and falls flat; one that is
## grabbed makes the carrier reach for it.
func _state_changed(t: int, from: String, to: String) -> void:
	var f: Node3D = _flags[t]
	if to == "dropped":
		f.rotation = Vector3(0, f.rotation.y, 0)
		var tw := f.create_tween()
		tw.tween_property(f, "rotation:z", deg_to_rad(-78.0), 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_property(f, "rotation:z", deg_to_rad(-72.0), 0.12)
		tw.tween_property(f, "rotation:z", deg_to_rad(-78.0), 0.12)
	elif to == "home":
		f.rotation = Vector3.ZERO
	elif to == "carried":
		var c: Node = Net.player_node(carrier[t])
		var look: Node = c.get_node_or_null("Look") if c else null
		if look and look.has_method("action"):
			look.action("flaggrab")


func _ready() -> void:
	add_to_group("ctf")
	_setup.call_deferred()  # after the map has made its spawn points


func _setup() -> void:
	var main := get_tree().current_scene
	if main.has_method("team_sides"):
		bases = main.team_sides().duplicate()   # may be read-only
	for t in 2:
		bases[t] = _floor_below(bases[t])
		pos[t] = bases[t]
		_build_base(t)
		_flags.append(_build_flag(t))
	_ready_done = true
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		_ask_state.rpc_id(1)


func _floor_below(at: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.5, at + Vector3.DOWN * 6.0, 1)
	var hit := space.intersect_ray(q)
	return hit["position"] if not hit.is_empty() else at


func _mat(c: Color, glow := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	if glow:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 1.5
	return m


func _build_base(t: int) -> void:
	# A low steel plate with the team's light set into it.
	var c: Color = Net.TEAM_COLORS[t]
	var k := preload("res://scripts/art/mesh_kit.gd").new()
	var steel := Color(0.36, 0.38, 0.39)
	var dark := Color(0.12, 0.13, 0.14)
	k.lathe(Transform3D.IDENTITY, [[1.5, 0.0, dark, 0.0, 0.0], [1.5, 0.03, dark, 0.0, 0.0], [1.44, 0.08, steel, 0.0, 0.0],
		[1.26, 0.08, steel, 0.0, 0.0], [1.25, 0.07, dark, 0.3, 0.0], [1.24, 0.065, dark, 1.0, 0.0], [1.14, 0.065, dark, 1.0, 0.0],
		[1.13, 0.07, dark, 0.3, 0.0], [1.12, 0.08, steel, 0.0, 0.0], [0.42, 0.08, steel, 0.0, 0.0], [0.41, 0.07, dark, 0.3, 0.0],
		[0.40, 0.065, dark, 0.9, 0.0], [0.32, 0.065, dark, 0.9, 0.0], [0.31, 0.08, dark, 0.0, 0.0], [0.0, 0.08, steel, 0.0, 0.0]], 48)
	for i in 8:
		k.bolt(Basis(Vector3.UP, TAU * i / 8.0) * Vector3(0.78, 0.08, 0), Vector3.UP, 0.03)
	var pad := MeshInstance3D.new()
	pad.mesh = k.commit()
	pad.material_override = PadKit.metal_mat({"lift": 0.08, "rust": 0.12})
	pad.set_instance_shader_parameter("glow_color", c)
	pad.layers = PadKit.LAYER
	pad.position = bases[t]
	add_child(pad)
	var haze := MeshInstance3D.new()
	haze.mesh = PadKit.energy_mesh(1.19, 1.19, 0.8, [1.19], 2)
	haze.material_override = PadKit.energy_mat({"climb": 0.7, "speed": 0.2, "wrap": 4.0, "far_reach": 1.0, "soft_edge": 0.0})
	haze.set_instance_shader_parameter("tint", c)
	haze.set_instance_shader_parameter("strength", 0.6)
	haze.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	haze.position = bases[t] + Vector3.UP * 0.07
	add_child(haze)
	var label := Label3D.new()
	label.text = "%s BASE" % String(Net.TEAM_NAMES[t]).to_upper()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 40
	label.pixel_size = 0.005
	label.modulate = Net.TEAM_COLORS[t]
	label.position = bases[t] + Vector3.UP * 3.4
	add_child(label)


const FLAG_MODELS := ["res://assets/props/flag_red.glb", "res://assets/props/flag_blue.glb"]
const FLAG_HEIGHT := 2.4


func _build_flag(t: int) -> Node3D:
	var f := Node3D.new()
	f.name = "Flag%d" % t
	if ResourceLoader.exists(FLAG_MODELS[t]):
		# Meshy model: pole bottom at the node's origin, cloth flying to +X.
		var m: Node3D = (load(FLAG_MODELS[t]) as PackedScene).instantiate()
		var ab := AABB()
		var first := true
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			var a: AABB = (mi as MeshInstance3D).get_aabb()
			ab = a if first else ab.merge(a)
			first = false
		var sc := FLAG_HEIGHT / maxf(ab.size.y, 0.1)
		m.scale = Vector3.ONE * sc
		m.position = Vector3(-(ab.position.x + 0.03) * sc, -ab.position.y * sc, -(ab.position.z + ab.size.z * 0.5) * sc)
		f.add_child(m)
		var glow := OmniLight3D.new()
		glow.light_color = Net.TEAM_COLORS[t]
		glow.light_energy = 1.2
		glow.omni_range = 4.0
		glow.position.y = 1.8
		f.add_child(glow)
		add_child(f)
		return f
	var pole := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.04
	pm.bottom_radius = 0.04
	pm.height = 2.2
	pole.mesh = pm
	pole.material_override = _mat(Color(0.85, 0.85, 0.8))
	pole.position.y = 1.1
	f.add_child(pole)
	var cloth := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(0.9, 0.55, 0.04)
	cloth.mesh = cm
	cloth.material_override = _mat(Net.TEAM_COLORS[t], true)
	cloth.position = Vector3(0.47, 1.9, 0)
	f.add_child(cloth)
	var light := OmniLight3D.new()
	light.light_color = Net.TEAM_COLORS[t]
	light.light_energy = 1.2
	light.omni_range = 4.0
	light.position.y = 1.8
	f.add_child(light)
	add_child(f)
	return f


# ---------------------------------------------------------------- host rules

func _physics_process(delta: float) -> void:
	if not _ready_done:
		return
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server() and Net.match_running:
		_server_tick(delta)


func _server_tick(delta: float) -> void:
	for t in 2:
		if state[t] == "carried":
			var c: Node = Net.player_node(carrier[t])
			if c == null or not c.alive:
				var at: Vector3 = c.global_position if c else pos[t]
				if c == null or at.y < -15.0 or _in_avoid(at):
					_set_flag.rpc(t, "home", 0, bases[t])
					Net.server_announce("The %s flag went home" % Net.TEAM_NAMES[t])
				else:
					var who := Net.name_of(carrier[t])
					_drop_t[t] = 0.0
					_set_flag.rpc(t, "dropped", 0, _floor_below(at))
					Net.server_announce("%s dropped the %s flag" % [who, Net.TEAM_NAMES[t]])
		elif state[t] == "dropped":
			_drop_t[t] += delta
			if _drop_t[t] >= RETURN_TIME:
				_set_flag.rpc(t, "home", 0, bases[t])
				Net.server_announce("The %s flag went home" % Net.TEAM_NAMES[t])
	for pl in get_tree().get_nodes_in_group("players"):
		if not pl.alive:
			continue
		var team := Net.team_of(pl.peer_id)
		if team < 0:
			continue
		var p3: Vector3 = pl.global_position
		var enemy := 1 - team
		# Grab the enemy flag.
		if state[enemy] != "carried" and _touching(p3, pos[enemy]):
			_set_flag.rpc(enemy, "carried", pl.peer_id, pos[enemy])
			Net.server_announce("%s took the %s flag!" % [Net.name_of(pl.peer_id), Net.TEAM_NAMES[enemy]])
		# Return your own dropped flag.
		if state[team] == "dropped" and _touching(p3, pos[team]):
			_set_flag.rpc(team, "home", 0, bases[team])
			Net.server_announce("%s returned the %s flag" % [Net.name_of(pl.peer_id), Net.TEAM_NAMES[team]])
			Net.stats.add(pl.peer_id, "flag_returns", 1)
		# Score: carrying their flag, at your base, with your flag at home.
		if state[enemy] == "carried" and carrier[enemy] == pl.peer_id and state[team] == "home" \
				and _touching(p3, bases[team]):
			_set_flag.rpc(enemy, "home", 0, bases[enemy])
			Net.server_announce("%s captured the %s flag!" % [Net.name_of(pl.peer_id), Net.TEAM_NAMES[enemy]])
			Net.stats.add(pl.peer_id, "captures", 1)
			Net.server_team_score(team)


func _touching(a: Vector3, b: Vector3) -> bool:
	return Vector2(a.x - b.x, a.z - b.z).length() < TOUCH and absf(a.y - b.y) < TOUCH_UP


func _in_avoid(at: Vector3) -> bool:
	var map := get_parent()
	var avoid = map.get("BOT_AVOID") if map else null
	if avoid is Array:
		for box in avoid:
			if (box as AABB).has_point(at):
				return true
	return false


## Host: everything back home (a new match).
func server_reset() -> void:
	for t in 2:
		_set_flag.rpc(t, "home", 0, bases[t])


@rpc("authority", "call_local", "reliable")
func _set_flag(t: int, s: String, who: int, at: Vector3) -> void:
	state[t] = s
	carrier[t] = who
	pos[t] = at
	_drop_t[t] = 0.0


@rpc("any_peer", "reliable")
func _ask_state() -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	for t in 2:
		_set_flag.rpc_id(id, t, state[t], carrier[t], pos[t])


# ---------------------------------------------------------------- showing it

func _process(delta: float) -> void:
	if not _ready_done:
		return
	for t in 2:
		var f: Node3D = _flags[t]
		if _shown[t] != state[t]:
			_state_changed(t, _shown[t], state[t])
			_shown[t] = state[t]
		if state[t] == "carried":
			var c: Node3D = Net.player_node(carrier[t])
			var look: Node = c.get_node_or_null("Look") if c else null
			if look and look.has_method("carry_flag") and look.carry_flag(f):
				pos[t] = c.global_position
				continue   # the character holds it (scripts/art/player_look.gd)
			if c:
				pos[t] = c.global_position
				f.global_position = c.global_position + Vector3.UP * 0.6 - c.global_transform.basis.z * -0.35
				f.rotation.y = c.rotation.y
				continue
		if state[t] == "dropped" and multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
			_drop_t[t] += delta
		f.global_position = pos[t]
		if state[t] == "dropped":
			# Lying where it fell, gently rocking so it catches the eye.
			f.rotation.y += delta * 0.4
		else:
			f.rotation = Vector3(0, f.rotation.y, 0)


## For the HUD and bots: where team t's flag is now.
func flag_position(t: int) -> Vector3:
	return pos[t]


## A short line for the HUD, e.g. "Red flag: taken by Ana".
func status_text(t: int) -> String:
	match state[t]:
		"carried":
			return "%s flag: taken by %s" % [Net.TEAM_NAMES[t], Net.name_of(carrier[t])]
		"dropped":
			return "%s flag: dropped (%ds)" % [Net.TEAM_NAMES[t], ceili(RETURN_TIME - _drop_t[t])]
	return "%s flag: home" % Net.TEAM_NAMES[t]
