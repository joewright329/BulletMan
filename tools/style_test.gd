extends Node
## Dev helper: the same desert corner, the Sheriff and a rifle in three art
## directions (A retro, B cartoon, C detailed). Materials are swapped at load.
## xvfb-run godot --path . --rendering-driver opengl3 res://tools/style_test.tscn -- --style=b --out=/tmp/style

const Maps := preload("res://scripts/maps.gd")
const Chars := preload("res://scripts/art/characters.gd")
const Guns := preload("res://scripts/art/weapon_models.gd")

var style := "a"
var _cache := {}


func _ready() -> void:
	var out := "/tmp/style"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--style="):
			style = a.substr(8)
	DirAccess.make_dir_recursive_absolute(out)
	var map: Node3D = Maps.build("desert")
	add_child(map)
	var sheriff: Node3D = Chars.build("sheriff", Color("d63a3a"))
	sheriff.position = Vector3(-17.5, 0, 25.5)
	sheriff.rotation_degrees.y = 150
	add_child(sheriff)
	var gun: Node3D = Guns.build("rifle")
	gun.position = Vector3(-17.15, 1.05, 25.0)
	gun.rotation_degrees = Vector3(0, 60, -8)
	add_child(gun)
	if style != "a":
		_restyle(self)
		_environment(map)
	var cam := Camera3D.new()
	cam.fov = 70
	add_child(cam)
	var shots := [[Vector3(-10, 1.7, 32), Vector3(-24, 2, 16)], [Vector3(-15.6, 1.55, 23.2), Vector3(-17.5, 1.1, 25.6)], [Vector3(-34, 1.7, 0), Vector3(0, 3, 0)]]
	for i in shots.size():
		cam.fov = 50 if i == 1 else 70
		cam.look_at_from_position(shots[i][0], shots[i][1])
		for f in 12:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("%s/%s_%d.png" % [out, style, i])
	get_tree().quit()


func _restyle(n: Node) -> void:
	for c in n.get_children():
		if c is GeometryInstance3D:
			var src: Material = c.material_override
			if src == null and c is CSGShape3D:
				src = c.get("material")
			if src == null and c is MeshInstance3D and c.mesh:
				src = c.get_active_material(0)
			if src:
				var m := _convert(src)
				if c is CSGShape3D and c.get("material") != null:
					c.set("material", m)
				else:
					c.material_override = m
		_restyle(c)


func _src_info(src: Material) -> Array:
	# [average colour, texture or null, emissive?]
	var tex: Texture2D = null
	var col := Color.WHITE
	var glow := false
	if src is ShaderMaterial:
		tex = src.get_shader_parameter("albedo_tex")
		var tint = src.get_shader_parameter("tint")
		if tint is Color:
			col = tint
	elif src is StandardMaterial3D:
		tex = src.albedo_texture
		col = src.albedo_color
		glow = src.emission_enabled
	var avg := col
	if tex:
		var img := tex.get_image()
		if img:
			img = img.duplicate()
			if img.is_compressed():
				img.decompress()
			img.resize(1, 1, Image.INTERPOLATE_BILINEAR)
			avg = img.get_pixel(0, 0) * col
	return [avg, tex, glow]


func _convert(src: Material) -> Material:
	if _cache.has(src):
		return _cache[src]
	var info := _src_info(src)
	var avg: Color = info[0]
	var tex: Texture2D = info[1]
	var m: Material = src
	if info[2] or (src is StandardMaterial3D and src.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED):
		_cache[src] = src
		return src
	if style == "b":
		var t := StandardMaterial3D.new()
		var c := Color.from_hsv(avg.h, clampf(avg.s * 1.35 + 0.05, 0, 1), clampf(avg.v * 1.05 + 0.04, 0, 1))
		t.albedo_color = c
		t.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		t.specular_mode = BaseMaterial3D.SPECULAR_TOON
		t.roughness = 0.6
		var line := StandardMaterial3D.new()
		line.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		line.albedo_color = c.darkened(0.75)
		line.cull_mode = BaseMaterial3D.CULL_FRONT
		line.grow = true
		line.grow_amount = 0.04
		t.next_pass = line
		m = t
	elif style == "c" or style == "d":
		var d := StandardMaterial3D.new()
		d.albedo_color = Color.WHITE if tex else avg
		if tex:
			d.albedo_texture = tex
			d.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			d.normal_enabled = true
			d.normal_texture = _normal_from(tex)
			d.normal_scale = 2.5
			if src is ShaderMaterial:
				var mpt = src.get_shader_parameter("metres_per_tile")
				d.uv1_triplanar = true
				d.uv1_world_triplanar = true
				d.uv1_scale = Vector3.ONE / (float(mpt) if mpt else 2.0)
				if src.get_shader_parameter("tint") is Color:
					d.albedo_color = src.get_shader_parameter("tint")
		d.roughness = 0.85 if avg.s < 0.4 else 0.6
		if src is StandardMaterial3D:
			d.metallic = src.metallic
			d.roughness = src.roughness
		m = d
	_cache[src] = m
	return m


func _normal_from(tex: Texture2D) -> Texture2D:
	var img := tex.get_image().duplicate()
	if img.is_compressed():
		img.decompress()
	img.clear_mipmaps()
	img.convert(Image.FORMAT_RGBA8)
	img.resize(img.get_width() * 4, img.get_height() * 4, Image.INTERPOLATE_CUBIC)
	img.bump_map_to_normal_map(3.0)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _environment(map: Node) -> void:
	var we: WorldEnvironment = null
	for n in map.find_children("*", "WorldEnvironment", true, false):
		we = n
	var sun: DirectionalLight3D = null
	for n in map.find_children("*", "DirectionalLight3D", true, false):
		sun = n
	if we == null:
		return
	var env := we.environment
	if style == "b":
		env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		env.ambient_light_energy = 1.1
		env.fog_enabled = false
		env.glow_enabled = false
		if env.sky and env.sky.sky_material is ProceduralSkyMaterial:
			env.sky.sky_material.sky_top_color = Color("3a8ae8")
			env.sky.sky_material.sky_horizon_color = Color("bfe4ff")
		if sun:
			sun.light_energy = 1.25
			sun.light_color = Color(1.0, 0.97, 0.9)
	elif style == "d":
		# B's bright sky and light, C's textures, with colour lifted
		env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		env.tonemap_exposure = 0.82
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.85, 0.8, 0.75)
		env.ambient_light_energy = 0.55
		env.fog_enabled = false
		env.glow_enabled = true
		env.glow_intensity = 0.3
		env.adjustment_enabled = true
		env.adjustment_saturation = 1.3
		env.adjustment_contrast = 1.12
		if env.sky and env.sky.sky_material is ProceduralSkyMaterial:
			env.sky.sky_material.sky_top_color = Color("3a8ae8")
			env.sky.sky_material.sky_horizon_color = Color("bfe4ff")
		if sun:
			sun.rotation_degrees = Vector3(-50, -45, 0)
			sun.light_energy = 1.3
			sun.light_color = Color(1.0, 0.96, 0.88)
	elif style == "c":
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.tonemap_exposure = 0.72
		env.glow_enabled = true
		env.glow_intensity = 0.6
		env.glow_bloom = 0.15
		env.fog_enabled = true
		env.fog_light_color = Color(0.85, 0.72, 0.55)
		env.fog_density = 0.006
		env.ambient_light_energy = env.ambient_light_energy * 0.7
		env.adjustment_enabled = true
		env.adjustment_contrast = 1.25
		env.adjustment_saturation = 1.05
		if sun:
			sun.rotation_degrees = Vector3(-28, -60, 0)
			sun.light_color = Color(1.0, 0.86, 0.68)
			sun.light_energy = 1.4
			sun.shadow_blur = 1.5
