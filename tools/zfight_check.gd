extends Node
## Dev check: z-fighting (flicker) hunt. On every map, finds pairs of boxes (BoxMesh
## meshes and CSG boxes) whose faces lie in the same plane, face the same way and
## overlap: the graphics card can't tell which is in front, so they flicker as you
## look around. Joe 2026-12-20: "some graphics flicker when i look at them".
##   godot --headless --path . res://tools/zfight_check.tscn [-- --map=ID]
## Prints ZF lines (map, the two nodes, where, overlap m2) and a total per map.

const Maps := preload("res://scripts/maps.gd")
const Fix := preload("res://scripts/art/zfight_fix.gd")
const EPS := 0.004
const MIN_AREA := 0.02


func _ready() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--map="):
			only = a.substr(6)
	var total := 0
	for id in Maps.MAPS.keys():
		if only != "" and id != only:
			continue
		var map: Node3D = Maps.build(id)
		add_child(map)
		for i in 4:
			await get_tree().process_frame
		var fx: Node = map.get_node_or_null("ZfightFix")
		var before: int = fx.fixed if fx else -1
		var left := Fix.find_pairs(Fix.boxes(map), 0.0005, Fix.MIN_AREA)
		for pr in left.slice(0, 10):
			var l: Array = Fix.boxes(map)
			print("ZF LEFT %s %s | %s %s at %s %.2f" % [id, _nm(l[pr[0]][0]), _nm(l[pr[1]][0]), pr[3], pr[4], pr[2]])
		print("ZF MAP %s fixed %d, still fighting %d" % [id, before, left.size()])
		var n: int = left.size()
		total += n
		print("ZF MAP %s %d" % [id, n])
		map.queue_free()
		await get_tree().process_frame
	print("ZF TOTAL %d" % total)
	get_tree().quit()


func _boxes(root: Node, out: Array) -> void:
	for c in root.get_children():
		if c is CanvasItem:
			continue
		var size := Vector3.ZERO
		if c is MeshInstance3D and (c as MeshInstance3D).mesh is BoxMesh and (c as Node3D).is_visible_in_tree():
			size = ((c as MeshInstance3D).mesh as BoxMesh).size
			if (c as GeometryInstance3D).transparency > 0.0 or _transparent(c):
				size = Vector3.ZERO
		elif c is CSGBox3D and (c as Node3D).is_visible_in_tree() and (c as CSGShape3D).operation == CSGShape3D.OPERATION_UNION:
			size = (c as CSGBox3D).size
		if size != Vector3.ZERO:
			var xf: Transform3D = (c as Node3D).global_transform
			var b := xf.basis
			# only boxes turned by whole right angles (others can't share an axis-aligned plane)
			var ok := true
			for v in [b.x, b.y, b.z]:
				var n: Vector3 = v.normalized()
				if maxf(absf(n.x), maxf(absf(n.y), absf(n.z))) < 0.999:
					ok = false
			if ok:
				var aabb := xf * AABB(-size / 2.0, size)
				out.append([c, aabb])
		_boxes(c, out)


func _transparent(m: MeshInstance3D) -> bool:
	var mat := m.material_override
	if mat == null and m.mesh and m.mesh.get_surface_count() > 0:
		mat = m.mesh.surface_get_material(0)
	return mat is BaseMaterial3D and (mat as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED


func _scan(id: String, map: Node3D) -> int:
	var list: Array = []
	_boxes(map, list)
	# grid buckets (4 m) so we only compare neighbours
	var grid := {}
	for i in list.size():
		var bb: AABB = list[i][1]
		for gx in range(floori(bb.position.x / 4.0), floori(bb.end.x / 4.0) + 1):
			for gz in range(floori(bb.position.z / 4.0), floori(bb.end.z / 4.0) + 1):
				var k := Vector2i(gx, gz)
				if not grid.has(k):
					grid[k] = []
				grid[k].append(i)
	var seen := {}
	var found := 0
	for k in grid.keys():
		var cell: Array = grid[k]
		for ai in cell.size():
			for bi in range(ai + 1, cell.size()):
				var i: int = cell[ai]
				var j: int = cell[bi]
				var key := Vector2i(mini(i, j), maxi(i, j))
				if seen.has(key):
					continue
				seen[key] = true
				if _same_csg(list[i][0], list[j][0]):
					continue   # one CSG shape: Godot merges them into one mesh, no flicker
				var r := _coplanar(list[i][1], list[j][1])
				if r[0] > MIN_AREA:
					found += 1
					if found <= 40:
						print("ZF %s %s | %s  axis %s at %s  %.2f m2" % [id, _nm(list[i][0]), _nm(list[j][0]), r[1], r[2], r[0]])
	return found


func _nm(n: Node) -> String:
	return "%s(%s)" % [n.name, n.get_parent().name]


## Largest overlapping same-facing face area between two boxes: [area, axis, centre].
func _coplanar(a: AABB, b: AABB) -> Array:
	var best := [0.0, "", Vector3.ZERO]
	for ax in 3:
		for side in [0, 1]:
			var pa: float = a.position[ax] if side == 0 else a.end[ax]
			var pb: float = b.position[ax] if side == 0 else b.end[ax]
			if absf(pa - pb) > EPS:
				continue
			if ax == 1 and side == 0 and pa < 0.05:
				continue   # undersides on the ground: never seen
			var o1 := (ax + 1) % 3
			var o2 := (ax + 2) % 3
			var w := minf(a.end[o1], b.end[o1]) - maxf(a.position[o1], b.position[o1])
			var h := minf(a.end[o2], b.end[o2]) - maxf(a.position[o2], b.position[o2])
			if w > 0.0 and h > 0.0 and w * h > best[0]:
				var c := Vector3.ZERO
				c[ax] = pa
				c[o1] = (maxf(a.position[o1], b.position[o1]) + minf(a.end[o1], b.end[o1])) / 2.0
				c[o2] = (maxf(a.position[o2], b.position[o2]) + minf(a.end[o2], b.end[o2])) / 2.0
				best = [w * h, "xyz"[ax] + ("-" if side == 0 else "+"), c.snapped(Vector3.ONE * 0.1)]
	return best


func _same_csg(a: Node, b: Node) -> bool:
	if not (a is CSGShape3D and b is CSGShape3D):
		return false
	return (a as CSGShape3D).is_root_shape() == false and (b as CSGShape3D).is_root_shape() == false \
		and _csg_root(a) == _csg_root(b)


func _csg_root(n: Node) -> Node:
	while n.get_parent() is CSGShape3D:
		n = n.get_parent()
	return n
