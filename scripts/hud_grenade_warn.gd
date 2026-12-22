extends Control
## Grenade warning: a live frag, sticky or launcher round close enough to hurt you
## gets a red marker. On screen it is a ring round the grenade with the distance;
## off screen (or behind you) a red arrow on a circle round the crosshair points
## at it. It pulses faster as the fuse runs out. Mines (prox, remote) have their
## own blinking lights and are left out. Your own grenades count too.

const WARN_KINDS := ["frag", "sticky", "bouncer"]
const RANGE_MULT := 1.5      # warn out to 1.5x the blast radius
const ARROW_RING := 120.0    # px from screen centre
const Style := preload("res://scripts/hud_style.gd")
const RED := Color(1.0, 0.22, 0.15)

var player: Node


func _ready() -> void:
	anchor_right = 1.0
	anchor_bottom = 1.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if player == null or not is_instance_valid(player) or not player.is_inside_tree() or not player.alive:
		return
	var cam: Camera3D = player.camera
	if cam == null:
		return
	var me: Vector3 = player.global_position + Vector3.UP * 0.9
	for g in get_tree().get_nodes_in_group("grenades"):
		if not (g is Node3D) or not g.is_inside_tree() or bool(g.get("_done")):
			continue
		var kind := str(g.get("kind"))
		if not kind in WARN_KINDS:
			continue
		var k: Dictionary = g.get("_k")
		if k.is_empty():
			continue
		var at: Vector3 = (g as Node3D).global_position
		var d := at.distance_to(me)
		var reach := float(k["radius"]) * RANGE_MULT
		if d > reach:
			continue
		var left := maxf(float(k["fuse"]) - float(g.get("_t")), 0.0)
		var rate := lerpf(10.0, 3.0, clampf(left / 2.2, 0.0, 1.0))   # faster pulse near the end
		var pulse := 0.6 + 0.4 * sin(Time.get_ticks_msec() * 0.001 * rate * TAU)
		var near := clampf(1.0 - d / reach, 0.0, 1.0)
		var col := Color(RED, 0.55 + 0.45 * near) * Color(1, 1, 1, pulse)
		_draw_one(cam, at, d, col, near)


func _draw_one(cam: Camera3D, at: Vector3, d: float, col: Color, near: float) -> void:
	var centre := size / 2.0
	var p := cam.unproject_position(at)
	var on_screen := not cam.is_position_behind(at) and Rect2(Vector2(40, 40), size - Vector2(80, 80)).has_point(p)
	var txt := "%dM" % roundi(d)
	var ink := Color(0, 0, 0, 0.5 * col.a)
	if on_screen:
		var r := lerpf(14.0, 26.0, near)
		for pass_ in [[2.0, ink], [0.0, col]]:
			Style.arc(self, p, r, 0.0, TAU, 2.6 + pass_[0], pass_[1])
			for a in [0.0, PI]:
				Style.arc(self, p, r + 6.0, a - 0.65, a + 0.65, 2.0 + pass_[0], pass_[1])
		_glyph(p + Vector2(0, -r - 18.0), col)
		Style.text(self, p + Vector2(0, r + 21.0), txt, 16, col, HORIZONTAL_ALIGNMENT_CENTER)
		return
	# Off screen: arrow on a ring round the crosshair, pointing the way to turn.
	var rel: Vector3 = cam.global_transform.basis.inverse() * (at - cam.global_position)
	var dir := Vector2(rel.x, -rel.y)
	if rel.z > 0.0:
		dir = Vector2(rel.x, 0.0)          # behind: point left or right
	if dir.length() < 0.001:
		dir = Vector2(0, 1)
	dir = dir.normalized()
	var tip := centre + dir * (ARROW_RING + 24.0)
	var base := centre + dir * ARROW_RING
	var side := Vector2(-dir.y, dir.x) * 14.0
	Style.fill(self, PackedVector2Array([tip, base + side, base - side]), ink, ink, 3.0)
	Style.fill(self, PackedVector2Array([tip, base + side, base - side]), col)
	_glyph(centre + dir * (ARROW_RING - 22.0), col)
	Style.text(self, centre + dir * (ARROW_RING + 44.0) + Vector2(0, 6), txt, 16, col, HORIZONTAL_ALIGNMENT_CENTER)


func _glyph(c: Vector2, col: Color) -> void:
	Style.disc(self, c, 7.0, Color(0, 0, 0, 0.4 * col.a), 4.0)
	Style.grenade(self, c, "frag", col, 1.1)
