extends RefCounted
## Meshy-made props for the map upgrade (2026-12-18): assets/models/<kit>/<name>.glb.
## Props are looks only (no collision). Where a prop dresses a gameplay block,
## the block keeps its collision and is hidden (hidden CSG still collides), so
## layouts and lines of fire never change.
## Usage: const Props := preload("res://scripts/art/props.gd")
##   Props.place(self, "desert", "pillar", Vector3(4, 0, 2), {"fit": Vector3(1.6, 4.4, 1.6), "yaw": 30})

static var _scenes := {}
static var _bounds := {}


static func scene(kit: String, name: String) -> PackedScene:
	var path := "res://assets/models/%s/%s.glb" % [kit, name]
	if not _scenes.has(path):
		_scenes[path] = load(path) if ResourceLoader.exists(path) else null
		if _scenes[path] == null:
			push_warning("missing prop " + path)
	return _scenes[path]


## Local bounding box of a prop at scale 1 (cached).
static func bounds(kit: String, name: String) -> AABB:
	var key := kit + "/" + name
	if _bounds.has(key):
		return _bounds[key]
	var inst: Node3D = scene(kit, name).instantiate()
	var box := _aabb(inst, Transform3D.IDENTITY)
	inst.free()
	_bounds[key] = box
	return box


static func _aabb(n: Node, xf: Transform3D) -> AABB:
	var out := AABB()
	var first := true
	var here := xf
	if n is Node3D:
		here = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		out = here * (n as MeshInstance3D).mesh.get_aabb()
		first = false
	for c in n.get_children():
		var b := _aabb(c, here)
		if b.size == Vector3.ZERO:
			continue
		out = b if first else out.merge(b)
		first = false
	return out


## Puts a prop with its base on pos. opts:
##   fit: Vector3 size to stretch it to (before yaw), or
##   height: uniform scale to this height, or scale: float (default 1)
##   yaw: degrees; sink: metres pushed into the ground; shadow: bool (default true)
##   tint: Color multiply; metal: false strips metalness (wood, stone, bone)
static func place(parent: Node3D, kit: String, name: String, pos: Vector3, opts := {}) -> Node3D:
	if scene(kit, name) == null:
		return null
	var b := bounds(kit, name)
	var s := Vector3.ONE * float(opts.get("scale", 1.0))
	if opts.has("fit"):
		var f: Vector3 = opts.fit
		s = Vector3(f.x / b.size.x, f.y / b.size.y, f.z / b.size.z)
	elif opts.has("height"):
		s = Vector3.ONE * (float(opts.height) / b.size.y)
	var holder := Node3D.new()
	holder.set_meta("prop", name)   # sound_life.gd puts machine sounds on props by name
	holder.position = pos
	holder.rotation_degrees.y = float(opts.get("yaw", 0.0))
	parent.add_child(holder)
	var inst: Node3D = scene(kit, name).instantiate()
	inst.scale = s
	var centre := b.get_center()
	inst.position = Vector3(-centre.x * s.x, -b.position.y * s.y - float(opts.get("sink", 0.0)), -centre.z * s.z)
	holder.add_child(inst)
	for m in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if not opts.get("shadow", true):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if opts.has("tint") or opts.has("metal"):
			_retint(mi, opts.get("tint", Color.WHITE), opts.get("metal", true))
	return holder


## Copies the prop's materials with a colour multiply and, for wood/stone/bone
## (metal = false), no metalness: Meshy sometimes marks those as metal.
static func _retint(mi: MeshInstance3D, tint: Color, metal: bool) -> void:
	for i in mi.mesh.get_surface_count():
		var src := mi.get_active_material(i)
		if not (src is BaseMaterial3D):
			continue
		var mat: BaseMaterial3D = src.duplicate()
		mat.albedo_color = mat.albedo_color * tint
		if not metal:
			mat.metallic = 0.0
			mat.metallic_texture = null
			mat.metallic_specular = 0.3
		mi.set_surface_override_material(i, mat)


## Makes a placed prop glow (lanterns, chandeliers): emission on all its materials.
static func glow(holder: Node3D, col: Color, energy := 1.0) -> Array:
	var mats := []
	if holder == null:
		return mats
	for m in holder.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var src := mi.get_active_material(i)
			if not (src is BaseMaterial3D):
				continue
			var mat: BaseMaterial3D = src.duplicate()
			mat.emission_enabled = true
			mat.emission = col
			mat.emission_energy_multiplier = energy
			mi.set_surface_override_material(i, mat)
			mats.append(mat)
	return mats
