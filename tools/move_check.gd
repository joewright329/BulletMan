extends Node
## Does the picture change when the camera moves? (Joe, 2026-12-21: Jungle Temple "greys
## out" while moving.) Holds a camera still at a spawn point, then walks it forward and
## turns it at running speed, one fixed step per drawn frame, and prints each frame's
## brightness and contrast. A view that washes out while moving shows as contrast falling
## and brightness rising against the still frame.
##   godot --path . -- --host --bot --map=rainforest --no-weather --move-check=DIR
## DIR gets the pictures. Environment switches:
##   MOVE_SPIN=1        turn on the spot in 8 directions at two spawn points (mist / haze check)
##   MOVE_FOG=d,a | none  override the volumetric fog density and anisotropy, or turn it off
##   MOVE_REPRO=off | k   volumetric fog temporal reprojection off, or its amount
##   MOVE_SHIMMER=old | bias | new  wall shimmer: Retina Medium (60%), slide 2 cm a frame,
##                      save full-size crops (score with a frame-to-frame second difference);
##                      old = before the 2026-12-21 fix, bias = mip fix only, new = as shipped
##   MOVE_GRAIN=off     film grain off (it changes every frame and muddies the shimmer score)
##   MOVE_FSR_SHARP=x   try another FSR 1 sharpness

var out := ""
const STEP := 1.0 / 60.0
const SPEED := 6.0      # m/s, about a sprint
const TURN := 90.0      # degrees/s


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	while get_tree().current_scene.find_child("LightPass", true, false) == null:
		await get_tree().create_timer(0.5).timeout
	print("MOVE found map")
	await get_tree().create_timer(6.0).timeout
	print("MOVE settled")
	var map: Node = get_tree().current_scene.find_child("LightPass", true, false).get_parent()
	var pts: Array = []
	for n in get_tree().get_nodes_in_group("spawn_points"):
		if n is Node3D:
			pts.append((n as Node3D).global_position)
	pts.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.x * 1000.0 + a.z < b.x * 1000.0 + b.z)
	var repro := OS.get_environment("MOVE_REPRO")   # tests: "off" or an amount (0..1)
	if repro != "":
		for we in map.find_children("*", "WorldEnvironment", true, false):
			var e: Environment = (we as WorldEnvironment).environment
			e.volumetric_fog_temporal_reprojection_enabled = repro != "off"
			if repro != "off":
				e.volumetric_fog_temporal_reprojection_amount = float(repro)
			print("MOVE fog reprojection ", repro)
	var fog := OS.get_environment("MOVE_FOG")   # tests: "density,anisotropy" or "none"
	if fog != "":
		for we in map.find_children("*", "WorldEnvironment", true, false):
			var e: Environment = (we as WorldEnvironment).environment
			if fog == "none":
				e.volumetric_fog_enabled = false
			else:
				e.volumetric_fog_density = float(fog.get_slice(",", 0))
				e.volumetric_fog_anisotropy = float(fog.get_slice(",", 1))
			print("MOVE fog ", fog)
	var cam := Camera3D.new()
	cam.fov = 75.0
	cam.far = 500.0
	map.add_child(cam)
	cam.current = true
	if OS.get_environment("MOVE_SHIMMER") != "":
		# Retina Medium: 60% size. Slide sideways 2 cm a frame, the way a walk creeps past a
		# wall, and count how much the picture changes frame to frame: crawling textures add to it.
		var G := preload("res://scripts/gfx.gd")
		G.render_scale = 0.6
		if OS.get_environment("MOVE_GRAIN") == "off":   # grain changes every frame: leave it out of the count
			G.set_film(get_tree(), false, false)
		G.apply_viewport(get_tree().root)
		var mode := OS.get_environment("MOVE_SHIMMER")   # old | bias | (anything else: as shipped)
		if mode == "old" or mode == "bias":   # Medium as it was: FSR 1, no frame smoothing
			get_tree().root.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
			get_tree().root.use_taa = false
			get_tree().root.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			get_tree().root.texture_mipmap_bias = 0.0 if mode == "old" else 0.737
		if OS.get_environment("MOVE_FSR_SHARP") != "":
			get_tree().root.fsr_sharpness = float(OS.get_environment("MOVE_FSR_SHARP"))
		print("MOVE shimmer bias ", get_tree().root.texture_mipmap_bias, " fsr sharpness ", get_tree().root.fsr_sharpness)
		var tot := 0.0
		var cnt := 0
		for k in [1, pts.size() / 3, 2 * pts.size() / 3]:
			var eye: Vector3 = pts[k] + Vector3(0, 1.6, 0)
			cam.look_at_from_position(eye, Vector3(0, eye.y, 0), Vector3.UP)
			for i in 20:
				await RenderingServer.frame_post_draw
			_measure("shim_%d" % k)
			var prev := _crop()
			var sum := 0.0
			for f in 12:
				cam.global_position += cam.global_basis.x * 0.02
				await RenderingServer.frame_post_draw
				var cur := _crop()
				if out != "":
					cur.save_png("%s/crop_%d_%02d.png" % [out, k, f])
				sum += _diff(prev, cur)
				prev = cur
			print("MOVE shimmer spot %d frame change %.4f" % [k, sum / 12.0])
			tot += sum / 12.0
			cnt += 1
		print("MOVE shimmer mean %.4f" % (tot / cnt))
		get_tree().quit()
		return
	if OS.get_environment("MOVE_SPIN") != "":
		# turn on the spot at two spawn points: 8 directions each, after settling
		for k in [2, pts.size() - 3]:
			var eye: Vector3 = pts[k] + Vector3(0, 1.6, 0)
			for d in 8:
				cam.global_position = eye
				cam.global_rotation = Vector3(0, deg_to_rad(45.0 * d), 0)
				for i in 30:
					await RenderingServer.frame_post_draw
				var m := _measure("spin_%d_%d" % [k, d])
				print("MOVE spin spot %d dir %d lum=%.3f con=%.3f" % [k, d, m[0], m[1]])
		get_tree().quit()
		return
	for k in [0, pts.size() / 2]:
		var eye: Vector3 = pts[k] + Vector3(0, 1.6, 0)
		var look := Vector3(0, eye.y, 0)
		cam.look_at_from_position(eye, look, Vector3.UP)
		print("MOVE spot ", k)
		for i in 40:   # let the fog and the other frame-to-frame effects settle
			await RenderingServer.frame_post_draw
		for leg in 3:
			# run and turn for a quarter second, then stand still at the same spot
			for f in 15:
				cam.global_position += -cam.global_basis.z * SPEED * STEP
				cam.rotate_y(deg_to_rad(TURN) * STEP * (1.0 if leg != 1 else -1.0))
				await RenderingServer.frame_post_draw
			var moving := _measure("%d_%d_moving" % [k, leg])
			for i in 40:
				await RenderingServer.frame_post_draw
			var still := _measure("%d_%d_still" % [k, leg])
			print("MOVE spot %d leg %d  moving lum=%.3f con=%.3f  still lum=%.3f con=%.3f  diff=%.3f" % [k, leg, moving[0], moving[1], still[0], still[1], _diff(moving[2], still[2])])
	get_tree().quit()


## [mean brightness, contrast (standard deviation)], 0..1
func _measure(tag: String) -> Array:
	var img := get_viewport().get_texture().get_image()
	if out != "" and tag != "":
		img.save_jpg("%s/%s.jpg" % [out, tag], 0.85)
	img.resize(160, 90, Image.INTERPOLATE_BILINEAR)
	var s := 0.0
	var s2 := 0.0
	var n := 0
	for y in img.get_height():
		for x in img.get_width():
			var l := img.get_pixel(x, y).get_luminance()
			s += l
			s2 += l * l
			n += 1
	var m := s / n
	return [m, sqrt(maxf(0.0, s2 / n - m * m)), img]


## The middle of the picture at full size (shimmer is too fine to survive shrinking).
func _crop() -> Image:
	var img := get_viewport().get_texture().get_image()
	var w := img.get_width() / 2
	var h := img.get_height() / 2
	return img.get_region(Rect2i(w / 2, h / 2, w, h))


## Mean difference between two small pictures, 0..1.
func _diff(a: Image, b: Image) -> float:
	var t := 0.0
	for y in a.get_height():
		for x in a.get_width():
			var p := a.get_pixel(x, y)
			var q := b.get_pixel(x, y)
			t += (absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b)) / 3.0
	return t / (a.get_width() * a.get_height())
