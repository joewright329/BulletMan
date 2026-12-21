extends Node
## Speed pass (quality plan step 27, 2026-12-21): draws a map's still building blocks
## together. Maps are built from hundreds of separate CSG boxes (about 1,300 on Lantern
## Market), and each one was its own draw call in every pass: the view, each slice of
## the sun's shadow and each shadow lamp near it (3,500 calls a frame on Market). Draw
## calls cost the computer's processor time before the graphics card even starts, and
## Macs feel that most. Here the blocks that never move are copied into one mesh per
## material per 24 m patch; the blocks themselves stay (collision, bots, bullets,
## footstep sounds all use them as before), they just aren't drawn.
##
## Looks the same: the same triangles and materials. Boxes on the real_world shader carry
## their own box size, position and shape on each corner (CUSTOM0-3), so worn edges,
## dirty feet and per-box shades come out exactly as they did per box.
##
## Left alone (drawn as before): anything a script keeps hold of (shutters, doors, blinds,
## molten pools, glass, bot-nav blocks), see-through or unusual materials, and boxes
## added after the merge. If a merged block is moved, resized, re-materialled, hidden
## or freed later anyway, its patch is rebuilt without it within a few frames.
## Skipped headless. --no-batch turns it off (before/after pictures).

const RealShader := preload("res://shaders/real_world.gdshader")
const CELL := 24.0        # metres: one mesh per material per patch this size
const WAIT := 24          # physics frames: after the map, its kits, glass and z-fight fix
const CHECK_SHARE := 20   # merged blocks are re-checked once every this many frames

var map: Node3D
var merged := 0           # blocks merged, once done (tests)
var batches := 0          # meshes made
var _holder: Node3D
var _members := {}        # cell key -> Array of member dicts
var _cell_nodes := {}     # cell key -> Array of MeshInstance3D
var _by_node := {}        # CSGShape3D -> member dict
var _check: Array = []    # members, for the rolling re-check
var _check_at := 0


static func attach(m: Node3D) -> void:
	if DisplayServer.get_name() == "headless" or "--no-batch" in OS.get_cmdline_user_args():
		return
	var n: Node = load("res://scripts/art/static_batch.gd").new()
	n.name = "StaticBatch"
	m.add_child(n)


func _ready() -> void:
	map = get_parent() as Node3D
	set_process(false)
	for i in WAIT:
		await get_tree().physics_frame
	if not is_instance_valid(map):
		return
	var t := Time.get_ticks_msec()
	_build()
	if OS.has_environment("BATCH_DEBUG"):
		print("BATCH %s merged=%d meshes=%d ms=%d" % [map.name, merged, batches, Time.get_ticks_msec() - t])
		var held := 0
		for n in _held_by_scripts():
			if n is CSGShape3D:
				held += 1
				if _by_node.has(n):
					print("BATCH BAD: merged a block a script holds: ", n.get_path())
		print("BATCH held blocks left alone=%d" % held)
	set_process(not _check.is_empty())


# --- choosing ------------------------------------------------------------------

func _build() -> void:
	var held := _held_by_scripts()
	_holder = Node3D.new()
	_holder.name = "StaticBatches"
	map.add_child(_holder)
	for n in map.find_children("*", "CSGShape3D", true, false):
		var c := n as CSGShape3D
		if not _mergeable(c, held):
			continue
		var m := _member(c)
		if m.is_empty():
			continue
		var key: Vector2i = m["cell"]
		if not _members.has(key):
			_members[key] = []
		_members[key].append(m)
		_by_node[c] = m
		_check.append(m)
	for key in _members:
		_make_cell(key)
	for m in _check:
		_hide(m)
	merged = _check.size()


func _mergeable(c: CSGShape3D, held: Dictionary) -> bool:
	if not c.is_root_shape() or not c.is_visible_in_tree() or c.layers == 0:
		return false
	if c.material_override != null or c.visibility_range_end > 0.0 or c.visibility_range_begin > 0.0:
		return false
	if c.transparency > 0.0:
		return false
	var p: Node = c
	while p != null and p != map:   # held by a script itself, or under something that is
		if held.has(p):
			return false
		p = p.get_parent()
	return true


## Every node a script on the map keeps in a variable (directly or in its arrays and
## dictionaries): those are the ones that might move, hide or change later.
func _held_by_scripts() -> Dictionary:
	var held := {}
	var scripted: Array = [map]
	scripted.append_array(map.find_children("*", "", true, false))
	for n in scripted:
		if n == self or n.get_script() == null:
			continue
		for prop in n.get_property_list():
			if int(prop["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
				_collect(n.get(prop["name"]), held, 0)
	held.erase(map)
	return held


func _collect(v: Variant, held: Dictionary, depth: int) -> void:
	if depth > 4:
		return
	if v is Node:
		if is_instance_valid(v):
			held[v] = true
	elif v is Array:
		for x in v:
			_collect(x, held, depth + 1)
	elif v is Dictionary:
		for k in v:
			_collect(k, held, depth + 1)
			_collect(v[k], held, depth + 1)


## What a block brings to the merge: its surfaces in the map's space, or {} if any of
## its materials can't be merged without looking different.
func _member(c: CSGShape3D) -> Dictionary:
	var got: Array = c.get_meshes()
	if got.size() < 2 or not got[1] is Mesh:
		return {}
	var mesh: Mesh = got[1]
	var to_map: Transform3D = map.global_transform.affine_inverse() * c.global_transform
	var surfaces: Array = []
	for i in mesh.get_surface_count():
		var mat: Material = mesh.surface_get_material(i)
		var real := mat is ShaderMaterial and (mat as ShaderMaterial).shader == RealShader
		if not real and not _plain(mat):
			return {}
		surfaces.append([i, mat, real])
	var half: Variant = c.get_instance_shader_parameter("box_half")
	return {
		"node": c, "mesh": mesh, "surfaces": surfaces, "xf": to_map,
		"origin": c.global_transform.origin,
		"half": half if half is Vector3 else Vector3.ZERO,
		"cell": Vector2i(floori(to_map.origin.x / CELL), floori(to_map.origin.z / CELL)),
		"shadow": c.cast_shadow, "gi": c.gi_mode, "layers": c.layers,
		"seen_xf": c.global_transform, "seen_size": c.get("size"), "seen_mat": c.get("material"),
	}


## A standard material that looks the same whichever mesh it sits on.
func _plain(m: Material) -> bool:
	if m == null:
		return true
	if not m is BaseMaterial3D:
		return false
	var b := m as BaseMaterial3D
	if b.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or b.blend_mode != BaseMaterial3D.BLEND_MODE_MIX:
		return false
	if (b.uv1_triplanar and not b.uv1_world_triplanar) or (b.uv2_triplanar and not b.uv2_world_triplanar):
		return false   # textured in the box's own space
	if b.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED or b.grow or b.no_depth_test:
		return false
	return true


# --- building --------------------------------------------------------------------

func _make_cell(key: Vector2i) -> void:
	for mi in _cell_nodes.get(key, []):
		if is_instance_valid(mi):
			mi.queue_free()
	_cell_nodes[key] = []
	# group by material and how it's drawn
	var groups := {}
	for m in _members.get(key, []):
		for s in m["surfaces"]:
			var gk := [s[1], m["shadow"], m["gi"], m["layers"]]
			var hk := hash(gk)
			if not groups.has(hk):
				groups[hk] = {"key": gk, "real": s[2], "parts": []}
			groups[hk]["parts"].append([m, s[0]])
	for hk in groups:
		var g: Dictionary = groups[hk]
		var mesh := _merge(g["parts"], g["real"])
		if mesh == null:
			continue
		mesh.surface_set_material(0, g["key"][0])
		var mi := MeshInstance3D.new()
		mi.name = "Batch_%d_%d" % [key.x, key.y]
		mi.mesh = mesh
		mi.cast_shadow = g["key"][1]
		mi.gi_mode = g["key"][2]
		mi.layers = g["key"][3]
		_holder.add_child(mi)
		_cell_nodes[key].append(mi)
		batches += 1


func _merge(parts: Array, real: bool) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var tans := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var c0 := PackedFloat32Array()   # box-space position, 0
	var c1 := PackedFloat32Array()   # box half size, 1 = merged
	var c2 := PackedFloat32Array()   # box-space normal, 0
	var c3 := PackedFloat32Array()   # box position in the world, 0
	var has_tan := true
	var has_uv := true
	for p in parts:
		var m: Dictionary = p[0]
		var a: Array = (m["mesh"] as Mesh).surface_get_arrays(p[1])
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		if v.is_empty():
			continue
		var nr: PackedVector3Array = a[Mesh.ARRAY_NORMAL] if a[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var tg: PackedFloat32Array = a[Mesh.ARRAY_TANGENT] if a[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV] if a[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		has_tan = has_tan and tg.size() == v.size() * 4
		has_uv = has_uv and uv.size() == v.size()
		var xf: Transform3D = m["xf"]
		var nb := xf.basis.inverse().transposed()
		var base := verts.size()
		for i in v.size():
			verts.append(xf * v[i])
			var n := nr[i] if i < nr.size() else Vector3.UP
			norms.append((nb * n).normalized())
			if has_tan:
				var t := (xf.basis * Vector3(tg[i * 4], tg[i * 4 + 1], tg[i * 4 + 2])).normalized()
				tans.append_array([t.x, t.y, t.z, tg[i * 4 + 3]])
			if has_uv:
				uvs.append(uv[i])
			if real:
				var o: Vector3 = m["origin"]
				var h: Vector3 = m["half"]
				c0.append_array([v[i].x, v[i].y, v[i].z, 0.0])
				c1.append_array([h.x, h.y, h.z, 1.0])
				c2.append_array([n.x, n.y, n.z, 0.0])
				c3.append_array([o.x, o.y, o.z, 0.0])
		var ix: Variant = a[Mesh.ARRAY_INDEX]
		if ix != null and (ix as PackedInt32Array).size() > 0:
			for k in (ix as PackedInt32Array):
				idx.append(base + k)
		else:
			for k in v.size():
				idx.append(base + k)
	if verts.is_empty():
		return null
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	if has_tan:
		arr[Mesh.ARRAY_TANGENT] = tans
	if has_uv:
		arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var flags := 0
	if real:
		arr[Mesh.ARRAY_CUSTOM0] = c0
		arr[Mesh.ARRAY_CUSTOM1] = c1
		arr[Mesh.ARRAY_CUSTOM2] = c2
		arr[Mesh.ARRAY_CUSTOM3] = c3
		for sh in [Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT, Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT,
				Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT, Mesh.ARRAY_FORMAT_CUSTOM3_SHIFT]:
			flags |= Mesh.ARRAY_CUSTOM_RGBA_FLOAT << sh
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)
	return mesh


# --- the blocks themselves ---------------------------------------------------------

## Not drawn any more (the batch draws it), but there for collision and everything else.
func _hide(m: Dictionary) -> void:
	var c: CSGShape3D = m["node"]
	c.layers = 0
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	c.visibility_changed.connect(_let_go.bind(c), CONNECT_ONE_SHOT)


## A merged block changed after all: draw it on its own again and rebuild its patch.
func _let_go(c: CSGShape3D) -> void:
	var m: Dictionary = _by_node.get(c, {})
	if m.is_empty():
		return
	_by_node.erase(c)
	_check.erase(m)
	var key: Vector2i = m["cell"]
	(_members[key] as Array).erase(m)
	if is_instance_valid(c):
		c.layers = m["layers"]
		c.cast_shadow = m["shadow"]
		c.gi_mode = m["gi"]
		if c.visibility_changed.is_connected(_let_go):
			c.visibility_changed.disconnect(_let_go)
	_make_cell(key)
	merged -= 1


## The safety net: a slice of the merged blocks each frame, checked for changes.
func _process(_delta: float) -> void:
	if _check.is_empty():
		set_process(false)
		return
	var n := ceili(_check.size() / float(CHECK_SHARE))
	var changed: Array = []
	for i in n:
		_check_at = (_check_at + 1) % _check.size()
		var m: Dictionary = _check[_check_at]
		var c = m["node"]
		if not is_instance_valid(c) or not (c as Node).is_inside_tree():
			changed.append(m)
		elif not (c as CSGShape3D).global_transform.is_equal_approx(m["seen_xf"]) \
				or c.get("size") != m["seen_size"] or c.get("material") != m["seen_mat"] or (c as CSGShape3D).layers != 0:
			changed.append(m)
	for m in changed:
		_drop(m)


func _drop(m: Dictionary) -> void:
	var c = m["node"]
	if is_instance_valid(c):
		_let_go(c)
		return
	_by_node.erase(c)
	_check.erase(m)
	(_members[m["cell"]] as Array).erase(m)
	_make_cell(m["cell"])
	merged -= 1
