extends RefCounted
## Where King of the Hill hills and the oddball go: spots the bots can already
## walk to (the ends of the map's BOT_ROUTES), near the middle first, spread apart.
## Same answer on every peer, so nothing needs sending.

static func pick(map: Node, count: int, min_gap: float) -> Array:
	var ends: Array = []
	var routes = map.get("BOT_ROUTES") if map else null
	if routes is Dictionary:
		var keys: Array = routes.keys()
		keys.sort()
		for k in keys:
			var r: Array = routes[k]
			if not r.is_empty():
				var e: Vector3 = r[-1]
				var dup := false
				for o in ends:
					if (o as Vector3).distance_to(e) < 2.0:
						dup = true
				if not dup:
					ends.append(e)
	if ends.is_empty():
		return [Vector3.ZERO]
	var mid := Vector3.ZERO
	for e in ends:
		mid += e
	mid /= ends.size()
	ends.sort_custom(func(a, b) -> bool:
		var da: float = Vector2(a.x - mid.x, a.z - mid.z).length()
		var db: float = Vector2(b.x - mid.x, b.z - mid.z).length()
		return da < db if absf(da - db) > 0.01 else a.x < b.x)
	var out: Array = []
	for e in ends:
		var ok := true
		for o in out:
			if Vector2(e.x - o.x, e.z - o.z).length() < min_gap:
				ok = false
				break
		if ok:
			out.append(e)
		if out.size() >= count:
			break
	return out


## The floor under a spot (route points can sit a little above it).
static func floor_below(node: Node3D, at: Vector3) -> Vector3:
	var space := node.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.0, at + Vector3.DOWN * 6.0, 1)
	var hit := space.intersect_ray(q)
	return hit["position"] if not hit.is_empty() else at


## A tall see-through beam that shows where to go from anywhere on the map.
static func beam(c: Color) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	# A card that turns to face you, brightest down its middle and melting at the sides and
	# the top, so it reads as light and not as a flat painted pole.
	var card := QuadMesh.new()
	card.size = Vector2(0.8, 30.0)
	m.mesh = card
	m.position.y = 15.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	mat.albedo_texture = _beam_tex()
	mat.albedo_color = Color(c.r, c.g, c.b, 0.35)
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m


static var _beam_img: ImageTexture


static func _beam_tex() -> Texture2D:
	if _beam_img == null:
		var im := Image.create(32, 64, false, Image.FORMAT_RGBA8)
		for y in 64:
			for x in 32:
				var d := absf((x + 0.5) / 16.0 - 1.0)
				var a := 0.45 * pow(1.0 - d, 2.0) + 0.9 * exp(-pow(d / 0.16, 2.0))
				im.set_pixel(x, y, Color(1, 1, 1, minf(1.0, a) * smoothstep(0.0, 0.5, (y + 0.5) / 64.0)))
		_beam_img = ImageTexture.create_from_image(im)
	return _beam_img


## Colour for a player (their slot colour) or team.
static func colour_of(id: int) -> Color:
	var t := Net.team_of(id)
	if t >= 0:
		return Net.TEAM_COLORS[t]
	var cols: Array = load("res://scripts/player.gd").COLORS
	return cols[Net.slot_of(id) % cols.size()]
