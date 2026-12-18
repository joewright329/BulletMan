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
			Fx.blood(root, end, dir, 1.0, col)
			if look and look.has_method("add_stain"):
				look.add_stain(end, dir)
			return
	Fx.impact(root, end, -dir)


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


func _animate(delta: float) -> void:
	var pos := p.global_position
	var v := (pos - _last_pos) / maxf(delta, 0.001)
	_last_pos = pos
	var speed := Vector2(v.x, v.z).length()
	var grounded: bool = p.is_on_floor() if p.has_method("is_on_floor") else true
	_walk += delta * clampf(speed, 0.0, 9.0) * 1.6
	var swing := sin(_walk) * clampf(speed / 6.0, 0.0, 1.0) * (1.0 if grounded else 0.2)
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


## Blood stuck to the character where a shot landed, on the side facing the shooter.
func add_stain(at: Vector3, dir: Vector3) -> void:
	_last_hit_dir = dir
	if model == null or not is_instance_valid(model):
		return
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
	var s := Fx.stain(Fx.blood_color(_char_id))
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
		Fx.gore_death(p.get_tree().current_scene, p.global_position + Vector3.UP * 0.9, _last_hit_dir, Fx.blood_color(_char_id))
	else:
		for st in _stains:
			if is_instance_valid(st):
				st.queue_free()
		_stains.clear()
		_last_hit_dir = Vector3.ZERO
