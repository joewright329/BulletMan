## Bullet hits on the world, by surface (map upgrade round 4, Joe: "hit effects on surfaces").
## Finds what the shot struck, works out the surface kind from its material, then plays:
##   stone  - a jet of dust, stone chips, a few sparks, a chipped crater
##   metal  - a shower of sparks, a flash and a torn bright hole
##   wood   - splinters, brown dust and a hole torn along the grain
##   sand   - a tall sand puff, no hole
##   cloth  - a little fluff and a small dark hole (carpet, felt, tarps)
##   glass  - glinting shards and a cracked star
## Dust, chips and hole edges take the colour of what was hit (COLOURS). The holes are
## pictures with normal maps (assets/fx/hole_*.png), so they have depth in the light.
## Holes fade after a while and the oldest go first, so long matches stay light.
## Called from player_look.hit_fx on every peer where a shot ends on the world.
extends RefCounted

const Tex := preload("res://scripts/art/fx_tex.gd")

const MAX_HOLES := 80
const HOLE_LIFE := 30.0

const KINDS := {
	"sand": "sand", "gravel": "sand",
	"carpet": "cloth", "carpet2": "cloth", "felt": "cloth", "canvas": "cloth", "tarp_b": "cloth", "tarp_r": "cloth",
	"planks": "wood", "wood": "wood", "desk": "wood", "dark": "wood",
	"gold": "metal", "shutter": "metal", "steel": "metal", "frame": "metal", "tower": "metal",
	# kit/name where a name means different things on different maps
	"underwater/hull": "metal", "underwater/grate": "metal", "underwater/trim": "metal", "underwater/floor": "metal",
	"underwater/sand": "sand", "underwater/deck": "metal", "underwater/bulkhead": "metal",
	"space/hull": "metal", "space/panel": "metal", "space/floor": "metal", "space/dark": "metal",
	"rainforest/bark": "wood", "rainforest/plank": "wood", "rainforest/mud": "sand", "rainforest/leaf": "cloth",
	"antarctica/snow": "sand", "antarctica/hut": "metal", "antarctica/hutdark": "metal", "antarctica/floor": "wood", "antarctica/deck": "metal",
	"steel_mill/dark": "metal", "steel_mill/floor": "metal", "steel_mill/rust": "metal",
	"steel_mill/deck": "metal", "steel_mill/plate": "metal", "steel_mill/corrug": "metal", "steel_mill/hazard": "metal", "steel_mill/rust_dull": "metal",
	"mine/timber": "wood", "mine/plank": "wood", "mine/iron": "metal",
	"office/paintsteel": "metal", "office/container": "metal", "office/veneer": "wood",
	"data_centre/tile": "metal", "data_centre/rack": "metal", "data_centre/dark": "metal", "data_centre/pipe": "metal",
	"data_centre/dc_floor": "metal", "data_centre/dc_deck": "metal", "data_centre/dc_steel": "metal", "data_centre/dc_plate": "metal", "data_centre/dc_ceil": "metal",
	"haunted_house/siding": "wood", "haunted_house/trim": "wood", "haunted_house/floor": "wood", "haunted_house/darkwood": "wood", "haunted_house/dirt": "sand",
	"beach/sand": "sand", "beach/wetsand": "sand", "beach/wood": "wood", "beach/thatch": "cloth", "beach/grass": "sand", "beach/deck": "wood", "beach/paintboard": "wood",
}

## Average colour of each world texture (kit/name), for the dust and chips knocked off it.
const COLOURS := {
	"antarctica/floor": "946843", "antarctica/hut": "89362c", "antarctica/hutdark": "717d88", "antarctica/deck": "696f75", "antarctica/ice": "2e6182", "antarctica/snow": "e5ecf4",
	"beach/grass": "91845c", "beach/rock": "847f76", "beach/sand": "e9c589", "beach/thatch": "ccbca2", "beach/wetsand": "5b5954",
	"beach/wood": "98948f", "beach/boulder": "90806e", "beach/slabs": "887967", "beach/deck": "998167", "beach/paintboard": "cfccc4", "casino/carpet": "53322e", "casino/dark": "2c2b2a", "casino/felt": "3a8051", "casino/gold": "bc9058",
	"casino/floor_deco": "4e2124", "casino/wall_silk": "432144", "casino/brass": "9f855d", "casino/lacquer_red": "693927", "casino/lacquer_black": "4d3b2c",
	"casino/lacquer_rail": "693927", "casino/vault_steel": "6c737d", "casino/stainless": "969b9f", "casino/staff_plaster": "aba79b", "casino/cash": "779264",
	"casino/reel_strip": "ded2b4", "casino/wall": "47373c", "data_centre/dark": "333638", "data_centre/pipe": "5b8497", "data_centre/rack": "272521",
	"data_centre/dc_floor": "858a8c", "data_centre/dc_wall": "868c91", "data_centre/dc_deck": "585e65", "data_centre/dc_steel": "545d67", "data_centre/dc_plate": "545d67", "data_centre/dc_ceil": "3b4147", "data_centre/dc_yard": "5a5c5d", "data_centre/dc_hazard": "6c5a34",
	"data_centre/status_screen": "17262c", "data_centre/tile": "b7b8b2", "data_centre/wall": "aab4b7", "desert/adobe": "be844f", "desert/canvas": "b37a64",
	"desert/gravel": "907e68", "desert/planks": "8f887f", "desert/rock": "986d52", "desert/sand": "bf9365", "desert/sandstone": "b48047",
	"desert/slabs": "b89364", "haunted_house/darkwood": "37251b", "haunted_house/dirt": "5c4d42", "haunted_house/floor": "573720", "haunted_house/roof": "555656",
	"haunted_house/siding": "4c5250", "haunted_house/stone": "5e6056", "haunted_house/trim": "c4beb0", "haunted_house/wallpaper": "64201b", "haunted_house/wallpaper2": "244334",
	"haunted_house/window_view": "524032", "mine/iron": "645143", "mine/plank": "917860", "mine/rock": "5e4f3e", "mine/rockdark": "2a2b2a",
	"mine/timber": "332e27", "office/asphalt": "5b5c5f", "office/brick": "8f7061", "office/container": "929597", "office/paintsteel": "838c94", "office/veneer": "c5ac8c", "office/carpet": "515f6d", "office/carpet2": "686a68", "office/ceiling": "cfcec9", "office/concrete": "908e88",
	"office/desk": "c5ac8c", "office/frame": "868480", "office/partition": "6f7779", "office/tower": "677883", "office/wall": "d6d3cc",
	"rainforest/bark": "3a3625", "rainforest/leaf": "2f4325", "rainforest/moss": "3e4423", "rainforest/mud": "564f49", "rainforest/plank": "4d4133",
	"rainforest/stone": "6b6d50", "space/dark": "45484b", "space/floor": "595b5d", "space/hull": "828486", "space/moon": "8a8985",
	"space/panel": "76797c", "steel_mill/brick": "784e41", "steel_mill/concrete": "7a756b", "steel_mill/dark": "2a2a2a", "steel_mill/floor": "3c3c3c",
	"steel_mill/mill_floor": "747575", "steel_mill/deck": "515458", "steel_mill/plate": "5e6367", "steel_mill/corrug": "656c72",
	"steel_mill/hazard": "72541b", "steel_mill/yard": "5b5a57", "steel_mill/brick_soot": "675953", "steel_mill/rust_dull": "69574c",
	"steel_mill/rust": "9d552b", "trim/tr_alu": "b5b4b1", "trim/tr_brass": "946e3d", "trim/tr_darkwood": "3e322a", "trim/tr_driftwood": "adaba9",
	"trim/tr_galv": "adb2b2", "trim/tr_lacquer": "954a43", "trim/tr_paintwood": "cdcdc7", "trim/tr_ruststeel": "544d3d", "trim/tr_sandstone": "dbbc93",
	"trim/tr_temple": "606449", "underwater/floor": "5c5b5a", "underwater/grate": "443f3c", "underwater/hull": "5f6657", "underwater/rock": "42453b",
	"underwater/deck": "6f7679", "underwater/bulkhead": "98a29e",
	"underwater/sand": "525c4d", "underwater/trim": "675d3a", "wet_market/plaster": "dcceb4", "wet_market/plaster2": "6d9181", "wet_market/shutter": "625d56",
	"wet_market/steel": "8c8a86", "wet_market/tarp_b": "5f87b1", "wet_market/tarp_r": "b25f54", "wet_market/tiles": "8b8b89", "wet_market/wood": "4d453d"
}
const PLAIN := {"stone": Color(0.66, 0.62, 0.56), "metal": Color(0.5, 0.5, 0.5), "wood": Color(0.55, 0.42, 0.28),
	"sand": Color(0.82, 0.7, 0.52), "cloth": Color(0.5, 0.42, 0.38), "glass": Color(0.85, 0.93, 0.95)}

static var _holes: Array = []
static var last_kind := "stone"   # the surface of the latest hit (player._draw_tracer sends it to the sound)
static var last_col := Color(0, 0, 0, 0)   # its colour (alpha 0 = not known: PLAIN is used)
static var _shard: StandardMaterial3D


static func hit(parent: Node, start: Vector3, end: Vector3) -> void:
	var dir := (end - start).normalized()
	var normal := -dir
	var kind := "stone"
	last_col = Color(0, 0, 0, 0)
	var world: World3D = parent.get_viewport().world_3d if parent.get_viewport() else null
	if world:
		var q := PhysicsRayQueryParameters3D.create(end - dir * 0.3, end + dir * 0.3)
		q.collision_mask = 1
		var h := world.direct_space_state.intersect_ray(q)
		if not h.is_empty():
			normal = h.normal
			end = h.position
			kind = kind_of(h.collider)
	last_kind = kind
	play(parent, end, normal, kind, last_col)


## Surface kind of a collider: from its material's texture name, metallic or see-through.
static func kind_of(collider: Object, fallback := "stone") -> String:
	var mat: Material = null
	last_col = Color(0, 0, 0, 0)
	if collider is CSGShape3D:
		var c := collider as CSGShape3D
		if c.material_override:
			mat = c.material_override
		elif "material" in c:
			mat = c.get("material")
	elif collider is Node:
		for k in (collider as Node).get_children():
			if k is MeshInstance3D:
				mat = (k as MeshInstance3D).material_override
				if mat == null and (k as MeshInstance3D).mesh:
					mat = (k as MeshInstance3D).mesh.surface_get_material(0)
				break
	if mat is ShaderMaterial:
		var t = (mat as ShaderMaterial).get_shader_parameter("albedo_tex")
		if t is Texture2D:
			var path := (t as Texture2D).resource_path
			var n := path.get_file().get_basename()
			var kit_n := path.get_base_dir().get_file() + "/" + n
			if COLOURS.has(kit_n):
				last_col = Color(COLOURS[kit_n])
				var tint = (mat as ShaderMaterial).get_shader_parameter("tint")
				if tint is Color:
					last_col = Color(last_col.r * tint.r, last_col.g * tint.g, last_col.b * tint.b)
			return KINDS.get(kit_n, KINDS.get(n, fallback))
	elif mat is BaseMaterial3D:
		var b := mat as BaseMaterial3D
		if b.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and b.albedo_color.a < 0.5:
			return "glass"
		if b.albedo_texture == null:
			last_col = Color(b.albedo_color, 1.0)
		else:
			var from := b.albedo_texture.resource_path
			var key := from.get_base_dir().get_file() + "/" + from.get_file().get_basename()
			if COLOURS.has(key):
				last_col = Color(COLOURS[key]) * Color(b.albedo_color, 1.0)
		if b.metallic > 0.5:
			return "metal"
	return fallback


## What the floor under a foot is made of, as a footstep sound name, or "" when the
## material doesn't say (the map's own floor sound is used then).
static func step_kind(space: PhysicsDirectSpaceState3D, foot: Vector3, map_id: String) -> String:
	var q := PhysicsRayQueryParameters3D.create(foot + Vector3.UP * 0.3, foot + Vector3.DOWN * 0.6)
	q.collision_mask = 1
	var h := space.intersect_ray(q)
	if h.is_empty():
		return ""
	var k := kind_of(h.collider, "")
	match k:
		"sand":
			return "snow" if map_id == "antarctica" else "sand"
		"cloth":
			return "carpet"
		"glass":
			return "stone"
	return k


static func play(parent: Node, pos: Vector3, normal: Vector3, kind: String, col := Color(0, 0, 0, 0)) -> void:
	if col.a <= 0.0:
		col = PLAIN.get(kind, PLAIN["stone"])
	col.a = 1.0
	var pale := col.lerp(Color(0.8, 0.77, 0.72), 0.35)   # fresh dust is paler than the weathered face
	var n := normal.normalized()
	var at := pos + n * 0.03
	match kind:
		"sand":
			var up := (n + Vector3.UP * 1.2).normalized()
			_puff(parent, at, up, Color(col, 0.85), 5, 0.75, 3.4, 26.0, 1.0)
			_puff(parent, at, up, Color(col, 0.6), 3, 1.0, 1.0, 70.0, 1.3)
			_bits(parent, at, up, Tex.chip(1), Tex.bit_mat(col * 0.85), 12, 0.018, 0.04, 4.5, 24.0, 0.7)
		"metal":
			_sparks(parent, at, n, 14, 8.5, 0.32, 52.0)
			_sparks(parent, at, (n + Vector3.UP * 0.6).normalized(), 5, 3.8, 0.75, 60.0)
			_glint(parent, at, 0.34, 1.0)
			_puff(parent, at, n, Color(0.55, 0.54, 0.52, 0.35), 2, 0.4, 0.9, 30.0, 0.7)
			_hole(parent, pos, n, "metal", 0.2, Color.WHITE)
		"wood":
			_bits(parent, at, n, _splinter(), Tex.bit_mat(col.lerp(Color(0.8, 0.6, 0.38), 0.4)), 11, 0.5, 1.4, 4.2, 42.0, 0.7)
			_puff(parent, at, n, Color(pale, 0.7), 4, 0.5, 1.9, 34.0, 0.75)
			_hole(parent, pos, n, "wood", 0.34, Color.WHITE.lerp(col, 0.35))
		"cloth":
			_puff(parent, at, n, Color(pale, 0.55), 4, 0.42, 1.3, 40.0, 0.8)
			_bits(parent, at, n, Tex.chip(2), Tex.bit_mat(col), 5, 0.012, 0.03, 1.8, 50.0, 0.6)
			_hole(parent, pos, n, "cloth", 0.17, Color.WHITE)
		"glass":
			if _shard == null:
				_shard = StandardMaterial3D.new()
				_shard.albedo_color = Color(0.8, 0.92, 0.95, 0.6)
				_shard.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				_shard.metallic = 0.5
				_shard.roughness = 0.05
				_shard.cull_mode = BaseMaterial3D.CULL_DISABLED
			_bits(parent, at, n, _flake(), _shard, 14, 0.4, 1.5, 3.2, 65.0, 0.8)
			_bits(parent, at, -n, _flake(), _shard, 8, 0.4, 1.3, 2.6, 50.0, 0.8)
			_glint(parent, at, 0.22, 0.0)
			_hole(parent, pos, n, "glass", 0.55, Color.WHITE)
		_:
			_puff(parent, at, n, Color(pale, 0.9), 4, 0.5, 4.2, 14.0, 0.65)   # the jet
			_puff(parent, at, (n + Vector3.UP * 0.2).normalized(), Color(pale, 0.7), 3, 0.75, 1.1, 65.0, 1.3)
			_bits(parent, at, n, Tex.chip(0), Tex.bit_mat(col.lerp(pale, 0.5)), 10, 0.025, 0.075, 4.2, 45.0, 0.7)
			_sparks(parent, at, n, 3, 5.0, 0.18, 50.0)
			_hole(parent, pos, n, "stone", 0.32, Color.WHITE.lerp(col.lightened(0.35), 0.75))


## Dust thrown off the surface: quick at first, then it hangs, spreads and thins.
static func _puff(parent: Node, at: Vector3, dir: Vector3, col: Color, count: int, size: float, speed: float, spread: float, life: float) -> void:
	var p := Tex.burst(parent, at, Tex.quad(size), Tex.dust_mat(col), count, life)
	p.lifetime_randomness = 0.3
	p.direction = dir
	p.spread = spread
	p.initial_velocity_min = speed * 0.3
	p.initial_velocity_max = speed
	p.damping_min = speed * 2.0
	p.damping_max = speed * 3.0
	p.gravity = Vector3(0, -0.25, 0)
	p.anim_speed_min = 1.0   # once through the flipbook in a puff's life
	p.anim_speed_max = 1.0
	p.anim_offset_min = 0.12   # already a cloud, not a dot
	p.anim_offset_max = 0.32
	p.angle_max = 360.0
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.3
	p.scale_amount_curve = Tex.curve([[0.0, 0.5], [0.25, 1.0], [1.0, 1.7]])
	p.color_ramp = Tex.ramp([[0.0, Color(1, 1, 1, 1)], [0.3, Color(1, 1, 1, 0.8)], [1.0, Color(1, 1, 1, 0)]])


## Solid bits that fly off and fall.
static func _bits(parent: Node, at: Vector3, dir: Vector3, mesh: Mesh, mat: Material, count: int, small: float, big: float, speed: float, spread: float, life: float) -> void:
	var p := Tex.burst(parent, at, mesh, mat, count, life)
	p.lifetime_randomness = 0.3
	p.direction = dir
	p.spread = spread
	p.initial_velocity_min = speed * 0.35
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -11, 0)
	p.particle_flag_align_y = true   # they tumble along their path
	p.scale_amount_min = small
	p.scale_amount_max = big
	p.scale_amount_curve = Tex.curve([[0.0, 1.0], [0.8, 1.0], [1.0, 0.0]])


static func _sparks(parent: Node, at: Vector3, dir: Vector3, count: int, speed: float, life: float, spread: float) -> void:
	var p := Tex.burst(parent, at, Tex.streak(0.016, 0.2), Tex.glow_mat(), count, life)
	p.lifetime_randomness = 0.5
	p.particle_flag_align_y = true
	p.direction = dir
	p.spread = spread
	p.initial_velocity_min = speed * 0.3
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -10, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.2
	p.scale_amount_curve = Tex.curve([[0.0, 1.0], [1.0, 0.3]])
	p.color_ramp = Tex.ramp([[0.0, Color(3.0, 2.5, 1.5, 1.0)], [0.4, Color(2.4, 1.2, 0.3, 1.0)], [1.0, Color(1.0, 0.25, 0.03, 0.0)]])


## The blink of the strike itself: a small star, and for metal the light it throws.
static func _glint(parent: Node, at: Vector3, size: float, light: float) -> void:
	var m := MeshInstance3D.new()
	m.mesh = Tex.quad(size)
	m.material_override = Tex.flash_mat("flash_front%d" % (randi() % 3), Color(1.5, 1.35, 1.1), true)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	m.global_position = at
	if light > 0.0:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.7, 0.35)
		l.light_energy = 2.2 * light
		l.omni_range = 2.4
		l.shadow_enabled = false
		m.add_child(l)
	m.get_tree().create_timer(0.06).timeout.connect(m.queue_free)


static func _splinter() -> Mesh:
	return Tex.streak(0.028, 0.13)


static func _flake() -> Mesh:
	var pm := PrismMesh.new()
	pm.size = Vector3(0.05, 0.06, 0.003)
	return pm


## A bullet hole decal flat on the surface; fades after HOLE_LIFE, oldest removed past MAX_HOLES.
static func _hole(parent: Node, pos: Vector3, normal: Vector3, style: String, size: float, col: Color) -> void:
	var dc := Decal.new()
	dc.texture_albedo = Tex.img("hole_" + style)
	if style != "glass":
		dc.texture_normal = Tex.img("hole_%s_n" % style)
	dc.modulate = col
	size *= randf_range(0.85, 1.2)
	dc.size = Vector3(size, 0.12, size)
	dc.upper_fade = 0.2
	dc.lower_fade = 0.2
	dc.normal_fade = 0.35   # not smeared down the side of an edge it is close to
	dc.cull_mask = 1
	dc.distance_fade_enabled = true   # too small to see out there: no crawling dots
	dc.distance_fade_begin = 26.0
	dc.distance_fade_length = 10.0
	parent.add_child(dc)
	var up := normal.normalized()
	var side := up.cross(Vector3.UP if absf(up.y) < 0.9 else Vector3.RIGHT).normalized()
	# Walls: the picture's shaded lip stays near the top, and wood tears along its boards.
	var turn := PI + randf_range(-0.6, 0.6)
	if style == "wood":
		turn = PI + randf_range(-0.05, 0.05)
	elif style in ["glass", "cloth"] or absf(up.y) > 0.9:
		turn = randf() * TAU
	dc.global_transform = Transform3D(Basis(side, up, side.cross(up)).rotated(up, turn), pos)
	_holes.append(dc)
	while _holes.size() > MAX_HOLES:
		var old = _holes.pop_front()
		if is_instance_valid(old):
			old.queue_free()
	var tw := dc.create_tween()
	tw.tween_interval(HOLE_LIFE)
	tw.tween_property(dc, "modulate:a", 0.0, 3.0)
	tw.tween_callback(func():
		_holes.erase(dc)
		dc.queue_free())
