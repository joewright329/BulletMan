extends RefCounted
## Finished models (Meshy GLBs in assets/props/) for pickups, power-ups and launchers.
##   var Props = preload("res://scripts/art/prop_models.gd")
##   var n: Node3D = Props.fitted("pad_jump", 2.4)   # 2.4 m across, sitting on y = 0
## Returns null when the model is missing, so callers keep their code-built look.

static var _scenes := {}


static func _meshes_in(n: Node, xf: Transform3D, out: Array) -> void:
	for c in n.get_children():
		var cx := xf
		if c is Node3D:
			cx = xf * (c as Node3D).transform
		if c is MeshInstance3D:
			out.append([c, cx])
		_meshes_in(c, cx, out)


## The model scaled so its widest flat side (x or z) is `across` metres,
## or, with by_longest, so its longest side is `across`. Centred on x/z.
## base_on_floor: bottom at y = 0; otherwise centred on y = 0 too.
## max_height > 0 squashes a model that comes out taller than that (pads players walk on).
static func fitted(id: String, across: float, by_longest := false, base_on_floor := true, max_height := 0.0) -> Node3D:
	var path := "res://assets/props/%s.glb" % id
	if not ResourceLoader.exists(path):
		return null
	if not _scenes.has(path):
		_scenes[path] = load(path)
	var scene: Node = (_scenes[path] as PackedScene).instantiate()
	var found: Array = []
	_meshes_in(scene, Transform3D.IDENTITY, found)
	var bb := AABB()
	for i in found.size():
		var b: AABB = (found[i][1] as Transform3D) * (found[i][0] as MeshInstance3D).get_aabb()
		bb = b if i == 0 else bb.merge(b)
	var size := bb.get_longest_axis_size() if by_longest else maxf(bb.size.x, bb.size.z)
	var k := across / maxf(size, 0.001)
	var c := bb.get_center()
	var ky := k
	if max_height > 0.0 and bb.size.y * k > max_height:
		ky = max_height / bb.size.y
	var off := Vector3(-c.x * k, (-bb.position.y if base_on_floor else -c.y) * ky, -c.z * k)
	var root := Node3D.new()
	root.name = id
	for f in found:
		var mi := MeshInstance3D.new()
		mi.mesh = (f[0] as MeshInstance3D).mesh
		mi.transform = Transform3D(Basis.IDENTITY.scaled(Vector3(k, ky, k)), off) * (f[1] as Transform3D)
		root.add_child(mi)
	scene.free()
	return root


## Height of a fitted model (after fitting), for stacking things on top.
static func height(n: Node3D) -> float:
	var top := 0.0
	for c in n.get_children():
		if c is MeshInstance3D:
			var b: AABB = (c as MeshInstance3D).transform * (c as MeshInstance3D).get_aabb()
			top = maxf(top, b.end.y)
	return top
