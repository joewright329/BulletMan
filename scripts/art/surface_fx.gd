## Bullet hits on the world, by surface (map upgrade round 4, Joe: "hit effects on surfaces").
## Finds what the shot struck, works out the surface kind from its material, then plays:
##   stone  - dust puff, stone chips, a chipped bullet hole
##   metal  - sparks and a bright dented hole
##   wood   - splinters and a dark hole
##   sand   - a tall sand puff, no hole
##   cloth  - a little fluff and a small dark hole (carpet, felt, tarps)
##   glass  - glinting shards and a cracked star
## Holes fade after a while and the oldest go first, so long matches stay light.
## Called from player_look.hit_fx on every peer where a shot ends on the world.
extends RefCounted

const Fx := preload("res://scripts/art/hit_fx.gd")

const MAX_HOLES := 80
const HOLE_LIFE := 30.0

const KINDS := {
	"sand": "sand", "gravel": "sand",
	"carpet": "cloth", "carpet2": "cloth", "felt": "cloth", "canvas": "cloth", "tarp_b": "cloth", "tarp_r": "cloth",
	"planks": "wood", "wood": "wood", "desk": "wood", "dark": "wood",
	"gold": "metal", "shutter": "metal", "steel": "metal", "frame": "metal", "tower": "metal",
	# kit/name where a name means different things on different maps
	"underwater/hull": "metal", "underwater/grate": "metal", "underwater/trim": "metal", "underwater/floor": "metal",
	"underwater/sand": "sand",
	"space/hull": "metal", "space/panel": "metal", "space/floor": "metal", "space/dark": "metal",
	"rainforest/bark": "wood", "rainforest/plank": "wood", "rainforest/mud": "sand", "rainforest/leaf": "cloth",
	"antarctica/snow": "sand", "antarctica/hut": "metal", "antarctica/hutdark": "metal", "antarctica/floor": "wood",
	"steel_mill/dark": "metal", "steel_mill/floor": "metal", "steel_mill/rust": "metal",
	"mine/timber": "wood", "mine/plank": "wood", "mine/iron": "metal",
	"data_centre/tile": "metal", "data_centre/rack": "metal", "data_centre/dark": "metal", "data_centre/pipe": "metal",
	"haunted_house/siding": "wood", "haunted_house/trim": "wood", "haunted_house/floor": "wood", "haunted_house/darkwood": "wood", "haunted_house/dirt": "sand",
	"beach/sand": "sand", "beach/wetsand": "sand", "beach/wood": "wood", "beach/thatch": "cloth", "beach/grass": "sand",
}

static var _holes: Array = []
static var last_kind := "stone"   # the surface of the latest hit (player._draw_tracer sends it to the sound)
static var _tex := {}
static var _mats := {}


static func hit(parent: Node, start: Vector3, end: Vector3) -> void:
	var dir := (end - start).normalized()
	var normal := -dir
	var kind := "stone"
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
	play(parent, end, normal, kind)


## Surface kind of a collider: from its material's texture name, metallic or see-through.
static func kind_of(collider: Object, fallback := "stone") -> String:
	var mat: Material = null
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
			return KINDS.get(kit_n, KINDS.get(n, fallback))
	elif mat is BaseMaterial3D:
		var b := mat as BaseMaterial3D
		if b.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and b.albedo_color.a < 0.5:
			return "glass"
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


static func play(parent: Node, pos: Vector3, normal: Vector3, kind: String) -> void:
	var quad := QuadMesh.new()
	match kind:
		"sand":
			quad.size = Vector2(0.55, 0.55)
			Fx._burst(parent, pos, (normal + Vector3.UP * 0.8).normalized(), _mat("sand_puff"), quad, 6, 1.6, 1.2, 0.9, 35.0, 0.8, 1.8)
			var grain := BoxMesh.new()
			grain.size = Vector3.ONE * 0.03
			Fx._burst(parent, pos, (normal + Vector3.UP).normalized(), _mat("sand_grain"), grain, 10, 4.0, 12.0, 0.6, 30.0, 0.6, 1.2)
		"metal":
			var spark := BoxMesh.new()
			spark.size = Vector3(0.012, 0.09, 0.012)   # long in Y: aligned to its flight
			var sp := Fx._burst(parent, pos, normal, _mat("spark"), spark, 12, 7.0, 9.0, 0.35, 55.0, 0.6, 1.3)
			sp.particle_flag_align_y = true
			var flash := OmniLight3D.new()
			flash.light_color = Color(1.0, 0.7, 0.35)
			flash.light_energy = 1.6
			flash.omni_range = 1.6
			parent.add_child(flash)
			flash.global_position = pos + normal * 0.1
			flash.get_tree().create_timer(0.06).timeout.connect(flash.queue_free)
			_hole(parent, pos, normal, "metal", 0.13)
		"wood":
			var splinter := BoxMesh.new()
			splinter.size = Vector3(0.015, 0.015, 0.08)
			Fx._burst(parent, pos, normal, _mat("splinter"), splinter, 8, 3.5, 9.0, 0.6, 45.0, 0.6, 1.3)
			quad.size = Vector2(0.2, 0.2)
			Fx._burst(parent, pos, normal, _mat("wood_dust"), quad, 3, 0.6, 0.2, 0.5, 40.0, 0.7, 1.2)
			_hole(parent, pos, normal, "hole", 0.12)
		"cloth":
			quad.size = Vector2(0.14, 0.14)
			Fx._burst(parent, pos, normal, _mat("fluff"), quad, 5, 1.0, 1.5, 0.7, 50.0, 0.6, 1.1)
			_hole(parent, pos, normal, "hole", 0.09)
		"glass":
			var shard := BoxMesh.new()
			shard.size = Vector3(0.05, 0.004, 0.04)
			Fx._burst(parent, pos, normal, _mat("shard"), shard, 14, 3.0, 12.0, 0.8, 70.0, 0.5, 1.4)
			Fx._burst(parent, pos, -normal, _mat("shard"), shard, 8, 2.5, 12.0, 0.8, 50.0, 0.5, 1.2)
			_hole(parent, pos, normal, "crack", 0.35)
		_:
			quad.size = Vector2(0.32, 0.32)
			Fx._burst(parent, pos, normal, _mat("dust"), quad, 4, 0.8, 0.3, 0.6, 40.0, 0.7, 1.5)
			var chip := BoxMesh.new()
			chip.size = Vector3.ONE * 0.03
			Fx._burst(parent, pos, normal, _mat("chip"), chip, 7, 3.0, 9.0, 0.5, 45.0, 0.6, 1.3)
			_hole(parent, pos, normal, "hole", 0.15)


## A bullet hole decal flat on the surface; fades after HOLE_LIFE, oldest removed past MAX_HOLES.
static func _hole(parent: Node, pos: Vector3, normal: Vector3, style: String, size: float) -> void:
	var dc := Decal.new()
	dc.texture_albedo = _texture(style)
	dc.size = Vector3(size, 0.12, size)
	dc.upper_fade = 0.2
	dc.lower_fade = 0.2
	dc.cull_mask = 1
	parent.add_child(dc)
	var up := normal.normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	dc.global_transform = Transform3D(Basis(side, up, side.cross(up)).rotated(up, randf() * TAU), pos)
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


static func _mat(name: String) -> StandardMaterial3D:
	if _mats.has(name):
		return _mats[name]
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true   # the burst's fade ramp
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if name == "spark" else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	var soft := name in ["sand_puff", "dust", "wood_dust", "fluff"]
	if soft:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.albedo_texture = _texture("puff")
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	match name:
		"sand_puff": m.albedo_color = Color(0.86, 0.74, 0.56, 0.75)
		"sand_grain": m.albedo_color = Color(0.8, 0.66, 0.48)
		"dust": m.albedo_color = Color(0.7, 0.66, 0.6, 0.6)
		"chip": m.albedo_color = Color(0.52, 0.48, 0.43)
		"wood_dust": m.albedo_color = Color(0.6, 0.48, 0.34, 0.5)
		"splinter": m.albedo_color = Color(0.62, 0.47, 0.3)
		"fluff": m.albedo_color = Color(0.5, 0.4, 0.38, 0.6)
		"spark":
			m.albedo_color = Color(1.0, 0.75, 0.35)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.6, 0.2)
			m.emission_energy_multiplier = 6.0
		"shard":
			m.albedo_color = Color(0.8, 0.9, 0.95, 0.5)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.metallic = 0.6
			m.roughness = 0.05
	_mats[name] = m
	return m


## Small textures made in code: soft puff, bullet hole, bright metal dent, glass crack star.
static func _texture(style: String) -> Texture2D:
	if _tex.has(style):
		return _tex[style]
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(style)
	var rays: Array = []
	for i in 9:
		rays.append([rng.randf() * TAU, rng.randf_range(0.5, 1.0)])
	for y in n:
		for x in n:
			var v := Vector2(x + 0.5 - n / 2.0, y + 0.5 - n / 2.0) / (n / 2.0)
			var r := v.length()
			var c := Color(0, 0, 0, 0)
			match style:
				"puff":
					c = Color(1, 1, 1, clampf(1.0 - r, 0.0, 1.0) ** 1.6)
				"hole":
					if r < 0.22:
						c = Color(0.03, 0.03, 0.03, 1.0)
					elif r < 0.75:
						var a := (0.75 - r) / 0.53 * (0.6 + 0.4 * rng.randf())
						c = Color(0.12, 0.11, 0.1, minf(1.0, a * 1.1))
				"metal":
					if r < 0.25:
						c = Color(0.05, 0.05, 0.05, 1.0)
					elif r < 0.55:
						c = Color(0.85, 0.83, 0.8, (0.55 - r) / 0.3)
					elif r < 0.9:
						c = Color(0.1, 0.09, 0.08, (0.9 - r) / 0.35 * 0.5)
				"crack":
					var ang := atan2(v.y, v.x)
					var a := 0.0
					if r < 0.08:
						a = 0.9
					for ray in rays:
						var d := absf(wrapf(ang - float(ray[0]), -PI, PI)) * r * n / 2.0
						if d < 0.9 and r < float(ray[1]):
							a = maxf(a, 0.8 * (1.0 - r))
					if absf(r - 0.25) < 0.02 or absf(r - 0.5) < 0.015:
						a = maxf(a, 0.5)
					c = Color(0.95, 0.97, 1.0, a)
			img.set_pixel(x, y, c)
	var t := ImageTexture.create_from_image(img)
	_tex[style] = t
	return t
