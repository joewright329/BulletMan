extends Node3D
## Dust puffs and water splashes under players' feet (2026-12-20, Joe). Looks only: every
## peer plays them for every player it can see, from events every peer already gets
## (Net.footstep, Net.landed, Net.jumped, Net.slide_started) and from where players are.
##
##   running    a small puff kicked up at each footstep, tinted to the floor underfoot
##   sprinting  bigger puffs thrown back behind the heels
##   landing    a ring of dust rolling out from the feet, bigger for longer falls
##   sliding    a skid of dust
##   water      splashes and a ripple ring at each step, a big splash when you drop or
##              jump in, a wake while you wade and slow rings while you stand still
##
## Floors: sand, snow, dirt/mud, concrete/stone, metal (faint grit), wood (faint), carpet
## (almost nothing). The tint also follows the map (pale lagoon sand, warm desert sand, jungle
## mud, mine dust, foundry soot). Water is found by itself: anything drawn with the water
## shader (Sunny Lagoon, Sunken Base pit) and thin see-through blue-green sheets with no
## collision (Jungle Temple river, Deep Shaft sump).
##
## Graphics: Low skips the walk/run puffs (sprint, landings, slides and water stay) and has
## half the bits; Medium three quarters; High all (Gfx.count). Nothing further than
## CULL_DIST from the camera, never more than MAX_LIVE effects at once, and nothing for
## players under camo, so dust never gives a camo player away.
## Off on headless servers. --no-step-fx turns it off. STEP_DEBUG=1 prints how many of each
## played every 20 s (bot tests).

const Gfx := preload("res://scripts/gfx.gd")
const SurfaceFx := preload("res://scripts/art/surface_fx.gd")
const WaterShader := preload("res://shaders/water.gdshader")
const FxTex := preload("res://scripts/art/fx_tex.gd")

const CULL_DIST := 55.0
const CULL_DIST_LOW := 32.0
const MAX_LIVE := 48            # effect nodes alive at once (particles + ripples)
const SPRINT_SPEED := 8.8       # m/s: faster than a walk (7) means sprinting (10.5)
const WADE_DEPTH := 2.6         # feet this far under a water sheet still count as wading

## What each map's floor is when the material doesn't say (same as Audio.SURFACES).
const MAP_FLOOR := {
	"desert": "sand", "beach": "sand", "antarctica": "snow", "underwater": "metal", "space": "metal",
	"steel_mill": "metal", "data_centre": "metal", "haunted_house": "wood", "office": "carpet",
	"rainforest": "stone", "mine": "stone", "wet_market": "stone", "casino": "carpet",
}

## Floor kind -> [colour (alpha = how dense), strength (how much kicks up)].
const KIND := {
	"sand": [Color(0.84, 0.72, 0.54, 0.7), 1.0],
	"snow": [Color(0.8, 0.86, 0.95, 0.9), 1.15],
	"dirt": [Color(0.42, 0.33, 0.24, 0.65), 0.75],
	"stone": [Color(0.64, 0.62, 0.58, 0.5), 0.55],
	"metal": [Color(0.5, 0.5, 0.52, 0.35), 0.3],
	"wood": [Color(0.58, 0.47, 0.34, 0.35), 0.35],
	"carpet": [Color(0.55, 0.5, 0.47, 0.25), 0.15],
}
## Per map: floor kind -> another kind and/or another colour.
const MAP_TINT := {
	"beach": {"sand": Color(0.93, 0.87, 0.72, 0.7)},
	"desert": {"sand": Color(0.86, 0.68, 0.47, 0.75), "stone": Color(0.78, 0.68, 0.55, 0.55)},
	"rainforest": {"sand": "dirt", "stone": Color(0.5, 0.48, 0.38, 0.5)},
	"haunted_house": {"sand": "dirt"},
	"mine": {"stone": Color(0.58, 0.5, 0.41, 0.6), "sand": "dirt"},
	"steel_mill": {"metal": Color(0.3, 0.29, 0.28, 0.45), "stone": Color(0.4, 0.38, 0.36, 0.55)},
	"underwater": {"sand": Color(0.72, 0.7, 0.6, 0.6)},
	"space": {"metal": Color(0.7, 0.74, 0.8, 0.2)},
	"antarctica": {"sand": "snow", "stone": Color(0.85, 0.88, 0.92, 0.6)},
}

var map_id := ""
var _on := true
var _waters: Array = []           # water sheets (GeometryInstance3D)
var _scanned := false
var _state := {}                  # player instance id -> tracking (see _track)
var _live := 0
var _mats := {}
var _quad_s: QuadMesh
var _quad_m: QuadMesh
var _quad_l: QuadMesh
var _drop: BoxMesh
var _grain: BoxMesh
var _ring: QuadMesh
var _ring_mat: StandardMaterial3D
var _foam_mat: StandardMaterial3D
var _drop_mat: StandardMaterial3D
var _grow: Curve
var _debug := false
var _counts := {}
var _debug_t := 0.0


static func attach(map: Node3D, id: String) -> void:
	var s: Node3D = load("res://scripts/art/step_fx.gd").new()
	s.name = "StepFx"
	s.map_id = id
	map.add_child(s)


func _ready() -> void:
	_on = DisplayServer.get_name() != "headless" and not ("--no-step-fx" in OS.get_cmdline_user_args())
	set_process(_on)
	if not _on:
		return
	_make_shared()
	Net.footstep.connect(_on_step)
	Net.landed.connect(_on_land)
	Net.jumped.connect(_on_jump)
	Net.slide_started.connect(_on_slide)
	get_tree().create_timer(1.0).timeout.connect(_scan_water)
	_debug = OS.get_environment("STEP_DEBUG") == "1"


func _count(what: String) -> void:
	if _debug:
		_counts[what] = int(_counts.get(what, 0)) + 1


# ------------------------------------------------------------------ events from players

func _on_step(peer_id: int, surface: String) -> void:
	var p := _player(peer_id)
	if p == null:
		return
	var st := _track(p)
	var foot: Vector3 = p.global_position
	var top := water_top(foot)
	if not is_nan(top):
		splash(Vector3(foot.x, top, foot.z), 0.5 + 0.5 * clampf(st.speed / 10.0, 0.0, 1.0), st.vel)
		return
	var sprint: bool = st.speed > SPRINT_SPEED
	if not sprint and Gfx.level == "low":
		return
	var kind := surface if surface != "default" else str(MAP_FLOOR.get(map_id, "stone"))
	puff(foot, kind, 1.0 if sprint else 0.55, st.vel)


func _on_land(peer_id: int) -> void:
	var p := _player(peer_id)
	if p == null:
		return
	var st := _track(p)
	var foot: Vector3 = p.global_position
	var power := clampf((float(st.fall) - 3.0) / 11.0, 0.3, 1.0)
	var top := water_top(foot)
	if not is_nan(top):
		if not st.wet:   # landing in water from above: splash_in already played on the way down
			splash(Vector3(foot.x, top, foot.z), 1.0 + power, st.vel)
		return
	land(foot, _floor_kind(foot), power)


func _on_jump(peer_id: int) -> void:
	var p := _player(peer_id)
	if p == null:
		return
	var foot: Vector3 = p.global_position
	var top := water_top(foot + Vector3.DOWN * 0.15)
	if not is_nan(top):
		splash(Vector3(foot.x, top, foot.z), 1.0, _track(p).vel)


func _on_slide(peer_id: int) -> void:
	var p := _player(peer_id)
	if p == null:
		return
	var st := _track(p)
	var foot: Vector3 = p.global_position
	var top := water_top(foot)
	if not is_nan(top):
		splash(Vector3(foot.x, top, foot.z), 1.3, st.vel)
		return
	skid(foot, _floor_kind(foot), st.vel)


## Players near the camera that aren't dead or hidden by camo.
func _player(peer_id: int) -> Node3D:
	var p := Net.player_node(peer_id) as Node3D
	if p == null or not p.is_inside_tree() or not p.get("alive"):
		return null
	if p.has_method("is_camo") and p.call("is_camo"):
		return null
	if not _near(p.global_position):
		return null
	return p


func _near(pos: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return false
	var d := CULL_DIST_LOW if Gfx.level == "low" else CULL_DIST
	return cam.global_position.distance_squared_to(pos) < d * d


# ------------------------------------------------------------------ every frame: wading

func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	if _debug:
		_debug_t += delta
		if _debug_t > 20.0:
			_debug_t = 0.0
			print("STEPFX %s water=%d live=%d %s" % [map_id, _waters.size(), _live, _counts])
	var seen := {}
	for n in get_tree().get_nodes_in_group("players"):
		var p := n as Node3D
		if p == null or not p.is_inside_tree():
			continue
		var st := _track(p)
		seen[p.get_instance_id()] = true
		var pos := p.global_position
		var v: Vector3 = (pos - st.pos) / delta
		st.pos = pos
		if v.length() > 40.0:   # a respawn or teleport, not movement
			st.vel = Vector3.ZERO
			st.fall = 0.0
			st.wet = false
			continue
		st.vel = st.vel.lerp(v, 1.0 - exp(-12.0 * delta))
		st.speed = Vector2(st.vel.x, st.vel.z).length()
		st.fall = maxf(-v.y, float(st.fall) - 20.0 * delta)
		if _waters.is_empty() or not p.get("alive"):
			st.wet = false
			continue
		var top := water_top(pos)
		var was_wet: bool = st.wet
		st.wet = not is_nan(top) and pos.y + 1.6 > top   # head above water: wading, not diving
		if not st.wet or (p.has_method("is_camo") and p.call("is_camo")) or not _near(pos):
			continue
		var at := Vector3(pos.x, top, pos.z)
		if not was_wet and float(st.fall) > 3.0:
			splash(at, clampf(float(st.fall) / 6.0, 1.0, 2.2), st.vel)   # dropped in
		st.ripple_t -= delta
		if st.ripple_t <= 0.0:
			var moving: bool = st.speed > 1.0
			st.ripple_t = 0.28 if moving else 1.3
			ripple(at, 1.6 if moving else 1.1, 0.9 if moving else 1.6)
			if moving and Gfx.level != "low":
				wake(at, st.vel)
	for k in _state.keys():
		if not seen.has(k):
			_state.erase(k)


func _track(p: Node3D) -> Dictionary:
	var k := p.get_instance_id()
	if not _state.has(k):
		_state[k] = {"pos": p.global_position, "vel": Vector3.ZERO, "speed": 0.0, "fall": 0.0, "wet": false, "ripple_t": 0.0}
	return _state[k]


# ------------------------------------------------------------------ water sheets

## The top of the water at this spot, or NAN when the spot isn't in (or just above) water.
func water_top(pos: Vector3) -> float:
	if not _scanned:
		_scan_water()
	for w in _waters:
		if not is_instance_valid(w) or not (w as Node3D).is_inside_tree():
			_scanned = false
			continue
		if not (w as Node3D).is_visible_in_tree():
			continue
		var box := _box(w)
		if pos.x < box.position.x or pos.x > box.end.x or pos.z < box.position.z or pos.z > box.end.z:
			continue
		var top := box.end.y
		if pos.y <= top + 0.08 and pos.y > top - WADE_DEPTH:
			return top
	return NAN


func _box(w: GeometryInstance3D) -> AABB:
	if w is CSGBox3D:
		var s: Vector3 = (w as CSGBox3D).size
		return w.global_transform * AABB(-s / 2.0, s)
	return w.global_transform * (w as VisualInstance3D).get_aabb()


func _scan_water() -> void:
	_scanned = true
	_waters.clear()
	var map := get_parent()
	if map == null:
		return
	for n in map.find_children("*", "GeometryInstance3D", true, false):
		if is_water(n):
			_waters.append(n)


static func is_water(n: Node) -> bool:
	var mat: Material = null
	if n is GeometryInstance3D and (n as GeometryInstance3D).material_override:
		mat = (n as GeometryInstance3D).material_override
	elif n is CSGShape3D and "material" in n:
		mat = n.get("material")
	elif n is MeshInstance3D and (n as MeshInstance3D).mesh and (n as MeshInstance3D).mesh.get_surface_count() > 0:
		mat = (n as MeshInstance3D).mesh.surface_get_material(0)
	if mat is ShaderMaterial:
		return (mat as ShaderMaterial).shader == WaterShader
	if not (mat is StandardMaterial3D) or not (n is CSGBox3D):
		return false
	var b := n as CSGBox3D
	var m := mat as StandardMaterial3D
	var c := m.albedo_color
	return not b.use_collision and b.size.y <= 0.15 and b.size.x * b.size.z >= 4.0 \
			and m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and c.a >= 0.4 and c.a < 0.97 \
			and c.b >= c.r and c.g >= c.r * 0.9


# ------------------------------------------------------------------ the looks

func _floor_kind(foot: Vector3) -> String:
	var k := SurfaceFx.step_kind(get_world_3d().direct_space_state, foot, map_id)
	return k if k != "" else str(MAP_FLOOR.get(map_id, "stone"))


## [colour, strength] of the dust off this kind of floor on this map.
func _look(kind: String) -> Array:
	var t = MAP_TINT.get(map_id, {}).get(kind, null)
	if t is String:
		kind = t
		t = MAP_TINT.get(map_id, {}).get(kind, null)
	var base: Array = KIND.get(kind, KIND["stone"])
	return [t if t is Color else base[0], base[1], kind]


## A footstep puff. power 0.55 = running, 1 = sprinting.
func puff(foot: Vector3, kind: String, power := 1.0, vel := Vector3.ZERO) -> void:
	_count("puff")
	var look := _look(kind)
	var s: float = look[1] * power
	var back := -Vector3(vel.x, 0, vel.z).normalized() if Vector2(vel.x, vel.z).length() > 0.5 else Vector3.ZERO
	var p := _emit(foot + back * 0.15 + Vector3.UP * 0.08, (Vector3.UP + back * 0.9).normalized(), _dust_mat(look[0]),
			_quad_m if power > 0.8 else _quad_s, roundi(2 + 5 * s), 0.6 + 1.2 * power, -0.15, 0.8 + 0.6 * power, 55.0, 0.7, 1.3)
	if p:
		p.damping_min = 2.0
		p.damping_max = 3.5
	if look[2] in ["sand", "snow"] and power > 0.8:
		_grains(foot + back * 0.1, back, look[0], 4)


## Landing: a low ring of dust rolling out from the feet. power 0.3..1.
func land(foot: Vector3, kind: String, power := 1.0) -> void:
	_count("land")
	var look := _look(kind)
	var s: float = look[1] * (0.5 + power)
	var p := _emit(foot + Vector3.UP * 0.1, Vector3.UP, _dust_mat(look[0]), _quad_l, roundi(4 + 10 * s),
			3.0 + 4.0 * power, -0.1, 1.1 + 0.8 * power, 88.0, 0.7, 1.6)
	if p:
		p.damping_min = 3.0
		p.damping_max = 5.0
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		p.emission_ring_axis = Vector3.UP
		p.emission_ring_radius = 0.35
		p.emission_ring_inner_radius = 0.2
		p.emission_ring_height = 0.05
	if look[2] in ["sand", "snow", "dirt"]:
		_grains(foot, Vector3.ZERO, look[0], roundi(6 + 10 * power))


## Slide: dust sprayed forward and up off the heels.
func skid(foot: Vector3, kind: String, vel: Vector3) -> void:
	_count("skid")
	var look := _look(kind)
	var fwd := Vector3(vel.x, 0, vel.z).normalized() if Vector2(vel.x, vel.z).length() > 0.5 else Vector3.FORWARD
	var p := _emit(foot + fwd * 0.4 + Vector3.UP * 0.1, (fwd + Vector3.UP * 0.6).normalized(), _dust_mat(look[0]), _quad_l,
			roundi(4 + 8 * float(look[1])), 3.5, -0.1, 1.3, 40.0, 0.6, 1.4)
	if p:
		p.damping_min = 3.0
		p.damping_max = 4.5
	if look[2] in ["sand", "snow", "dirt"]:
		_grains(foot, fwd, look[0], 10)


## A splash where a foot or body meets the water. power 0.5 (a wading step) .. 2.2 (a big drop).
func splash(at: Vector3, power := 1.0, vel := Vector3.ZERO) -> void:
	_count("splash")
	var flat := Vector3(vel.x, 0, vel.z) * 0.12
	var p := _emit(at + Vector3.UP * 0.02, (Vector3.UP + flat).normalized(), _drop_mat, _drop, roundi(8 + 14 * power),
			1.8 + 2.2 * power, 9.8, 0.45 + 0.25 * power, 30.0 + 10.0 * power, 0.6, 1.4)
	if p:
		p.particle_flag_align_y = true
	_emit(at + Vector3.UP * 0.05, Vector3.UP, _foam_mat, _quad_m if power < 1.2 else _quad_l, roundi(2 + 3 * power),
			0.4 + 0.5 * power, 0.0, 0.5 + 0.3 * power, 90.0, 0.6, 1.2 + 0.3 * power)
	ripple(at, 1.5 + power, 0.9 + 0.3 * power)
	if power >= 1.4:   # a big drop: a white column of spray as well
		_emit(at + Vector3.UP * 0.1, Vector3.UP, _foam_mat, _quad_m, roundi(4 + 3 * power), 2.5 + power, 4.0, 0.7, 15.0, 0.5, 1.0)
	if power >= 1.0:
		get_tree().create_timer(0.18).timeout.connect(ripple.bind(at, 1.0 + power * 1.4, 1.2))


## The low foam trail behind someone wading.
func wake(at: Vector3, vel: Vector3) -> void:
	_count("wake")
	var back := -Vector3(vel.x, 0, vel.z).normalized()
	_emit(at + back * 0.3 + Vector3.UP * 0.03, (back + Vector3.UP * 0.2).normalized(), _foam_mat, _quad_s, 2,
			0.5, 0.0, 0.7, 60.0, 0.7, 1.2)


## A ring that spreads over the water and fades.
func ripple(at: Vector3, size := 1.6, life := 1.0) -> void:
	_count("ripple")
	if _live >= MAX_LIVE or not is_inside_tree():
		return
	var r := MeshInstance3D.new()
	r.mesh = _ring
	r.material_override = _ring_mat
	r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(r)
	r.global_position = at + Vector3.UP * 0.015
	r.scale = Vector3.ONE * size * 0.2
	r.transparency = 0.25
	_live += 1
	var tw := r.create_tween().set_parallel(true)
	tw.tween_property(r, "scale", Vector3.ONE * size, life).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(r, "transparency", 1.0, life).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(_done.bind(r))


func _grains(at: Vector3, dir: Vector3, col: Color, n: int) -> void:
	var m := _grain_mat(col)
	_emit(at + Vector3.UP * 0.05, (Vector3.UP + dir).normalized(), m, _grain, n, 2.2, 9.0, 0.55, 50.0, 0.6, 1.3)


## One burst of particles; counts go through the graphics level. Returns null when over budget.
func _emit(pos: Vector3, dir: Vector3, mat: Material, mesh: Mesh, count: int, speed: float, gravity: float,
		life: float, spread: float, scale_min: float, scale_max: float) -> CPUParticles3D:
	if _live >= MAX_LIVE or not is_inside_tree():
		return null
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.explosiveness = 0.95
	p.amount = Gfx.count(maxi(count, 1))
	p.lifetime = life
	p.lifetime_randomness = 0.3
	p.mesh = mesh
	p.material_override = mat
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.direction = dir
	p.spread = spread
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -gravity, 0)
	p.scale_amount_min = scale_min
	p.scale_amount_max = scale_max
	p.angle_min = 0.0
	p.angle_max = 360.0
	if mesh is QuadMesh:
		p.scale_amount_curve = _grow
	if mat is StandardMaterial3D and (mat as StandardMaterial3D).particles_anim_h_frames > 1:
		p.anim_speed_min = 1.0   # one pass through the flipbook over the puff's life
		p.anim_speed_max = 1.0
		p.anim_offset_max = 0.25
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.15, Color(1, 1, 1, 1))
	p.color_ramp = fade
	add_child(p)
	p.global_position = pos
	p.emitting = true
	_live += 1
	get_tree().create_timer(life * 1.3 + 0.2).timeout.connect(_done.bind(p))
	return p


func _done(n: Node) -> void:
	_live = maxi(_live - 1, 0)
	if is_instance_valid(n):
		n.queue_free()


# ------------------------------------------------------------------ materials and meshes

func _make_shared() -> void:
	_quad_s = QuadMesh.new()
	_quad_s.size = Vector2(0.35, 0.35)
	_quad_m = QuadMesh.new()
	_quad_m.size = Vector2(0.55, 0.55)
	_quad_l = QuadMesh.new()
	_quad_l.size = Vector2(0.9, 0.9)
	_drop = BoxMesh.new()
	_drop.size = Vector3(0.035, 0.13, 0.035)   # long in Y: lined up with its flight
	_grain = BoxMesh.new()
	_grain.size = Vector3.ONE * 0.025
	_ring = QuadMesh.new()
	_ring.size = Vector2(1, 1)
	_ring.orientation = PlaneMesh.FACE_Y
	_grow = Curve.new()
	_grow.add_point(Vector2(0, 0.45))
	_grow.add_point(Vector2(1, 1.6))
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.albedo_color = Color(0.9, 0.97, 1.0, 0.55)
	_ring_mat.albedo_texture = _ring_tex()
	_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_foam_mat = _soft(Color(0.94, 0.98, 1.0, 0.85))
	_drop_mat = StandardMaterial3D.new()
	_drop_mat.vertex_color_use_as_albedo = true
	_drop_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_drop_mat.albedo_color = Color(0.85, 0.95, 1.0, 0.75)
	_drop_mat.roughness = 0.05
	_drop_mat.metallic_specular = 1.0


## Dust: the rendered smoke flipbook (assets/fx/smoke.png), lit, tinted to the floor.
func _dust_mat(col: Color) -> StandardMaterial3D:
	var k := "d" + col.to_html()
	if not _mats.has(k):
		var m: StandardMaterial3D = FxTex.flipbook_mat("smoke", true).duplicate()
		m.albedo_color = col
		m.proximity_fade_distance = 0.25
		m.backlight = Color(col.r, col.g, col.b) * 0.3
		# a fill so dust is the colour of the floor it came off, never a dark smoke ball
		m.emission_enabled = true
		m.emission = Color(col.r, col.g, col.b) * 0.55
		_mats[k] = m
	return _mats[k]


func _grain_mat(col: Color) -> StandardMaterial3D:
	var k := "g" + col.to_html()
	if not _mats.has(k):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(col.r * 0.9, col.g * 0.9, col.b * 0.9, 1.0)
		_mats[k] = m
	return _mats[k]


## A soft, lit, see-through puff that faces the camera (the burst's fade ramp drives its alpha).
func _soft(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = FxTex.puff(5)
	m.albedo_color = col
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 1.0
	return m


## A thin bright ring with a soft inner edge, for ripples.
static func _ring_tex() -> Texture2D:
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var r := Vector2(x + 0.5 - n / 2.0, y + 0.5 - n / 2.0).length() / (n / 2.0)
			var a := clampf(1.0 - absf(r - 0.86) / 0.08, 0.0, 1.0) ** 1.5
			a = maxf(a, clampf(1.0 - absf(r - 0.68) / 0.06, 0.0, 1.0) ** 2.0 * 0.35)   # a fainter second ring inside
			img.set_pixel(x, y, Color(1, 1, 1, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
