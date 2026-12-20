## Film-style finish (shaders/film_finish.gdshader) on whichever camera is active:
## sharpening, subtle grain, a soft vignette and optional camera motion blur.
## Added to each map by Gfx.apply_map; the graphics setting decides how much (off on Low).
##
## Sharpen, grain and vignette are a 2D screen shader on a CanvasLayer under the HUD
## (film_finish_2d.gdshader), so they see the whole finished 3D view. They used to be on the
## 3D screen quad, whose screen copy is taken before see-through things are drawn, so on
## Medium and High it painted over every see-through effect (smoke, blasts, dust puffs,
## splashes, the lagoon water). The 3D quad now only does the optional motion blur (it needs
## depth) and is hidden while that is off, which is the default.
extends Node

const FilmShader := preload("res://shaders/film_finish.gdshader")
const Film2DShader := preload("res://shaders/film_finish_2d.gdshader")
const LAYER := -100   # under every HUD and menu layer, over the 3D view

var _quad: MeshInstance3D
var _mat: ShaderMaterial
var _cam_id := 0
var _prev_view := Transform3D.IDENTITY
var _prev_pos := Vector3.ZERO
var _blur := 0.0   # shutter share at 60 fps
var _layer: CanvasLayer
var _mat2d: ShaderMaterial


func _ready() -> void:
	process_priority = 1000   # after the player has moved the camera this frame
	_mat = ShaderMaterial.new()
	_mat.shader = FilmShader
	_mat.render_priority = 127   # drawn after every other see-through thing
	for k in ["sharpen", "grain", "vignette"]:
		_mat.set_shader_parameter(k, 0.0)   # the 2D pass does these
	_make_quad()
	_mat2d = ShaderMaterial.new()
	_mat2d.shader = Film2DShader
	_layer = CanvasLayer.new()
	_layer.name = "FilmFinish2D"
	_layer.layer = LAYER
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.material = _mat2d
	_layer.add_child(rect)
	add_child(_layer)


## The screen quad rides on the active camera, so it is freed with a killcam or
## replay camera when that ends (bot test round 3: the finish then vanished for the
## rest of the match and every frame logged an error). Then a new one is made.
func _make_quad() -> void:
	_quad = MeshInstance3D.new()
	_quad.name = "FilmFinish"
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	_quad.mesh = q
	_quad.material_override = _mat
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_quad.extra_cull_margin = 16384.0   # never culled: the shader places it on the screen
	_quad.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_quad.visible = _blur > 0.0   # only the motion blur is left on the 3D quad


## p: sharpen, grain, vignette, blur (0 = off), samples. Empty = off.
func configure(p: Dictionary) -> void:
	if _mat == null:
		return
	set_process(not p.is_empty())
	_blur = float(p.get("blur", 0.0))
	if is_instance_valid(_quad):
		_quad.visible = _blur > 0.0
	if _layer:
		_layer.visible = not p.is_empty()
	if p.is_empty():
		return
	for k in ["sharpen", "grain", "vignette"]:
		_mat2d.set_shader_parameter(k, float(p.get(k, 0.0)))
	_mat.set_shader_parameter("blur_samples", int(p.get("samples", 8)))


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	if not is_instance_valid(_quad):
		_make_quad()
	if _quad.get_parent() != cam:
		if _quad.get_parent():
			_quad.get_parent().remove_child(_quad)
		cam.add_child(_quad)
	var view := cam.global_transform.affine_inverse()
	# A new camera, a respawn or a teleport: no smear from the jump.
	if cam.get_instance_id() != _cam_id or cam.global_position.distance_to(_prev_pos) > 3.0:
		_cam_id = cam.get_instance_id()
		_prev_view = view
	_mat.set_shader_parameter("prev_view", Projection(_prev_view))
	# The same smear at any frame rate: a slow frame covers more movement, so it gets
	# a shorter shutter (otherwise a struggling computer would turn to mush).
	_mat.set_shader_parameter("blur", _blur * minf(1.0, (1.0 / 60.0) / maxf(delta, 0.001)))
	_mat.set_shader_parameter("seed", float(Engine.get_frames_drawn() % 1000) * 0.137)
	_mat2d.set_shader_parameter("seed", float(Engine.get_frames_drawn() % 1000) * 0.137)
	_prev_view = view
	_prev_pos = cam.global_position


func _exit_tree() -> void:
	if _quad and is_instance_valid(_quad):
		_quad.queue_free()
