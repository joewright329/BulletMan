extends Control
## Scope view for guns with a "scope" (weapons.gd): once the gun is raised to
## your eye, the screen goes black around a round lens with that scope's
## reticle. Three looks:
##   sniper    fine crosshair with range dots, heavy black edge (Sniper Rifle)
##   marksman  thick posts and a chevron, warm lens (Longhorn)
##   rail      cyan digital ring that fills as the shot charges (Zapper)

var player: Node
var _sway_t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_sway_t += delta
	visible = player != null and is_instance_valid(player) and player.scope_kind() != "" and player.ads > 0.8
	if visible:
		queue_redraw()


func is_scoped() -> bool:
	return visible


func _draw() -> void:
	var kind: String = player.scope_kind()
	var a: float = clampf((player.ads - 0.8) / 0.2, 0.0, 1.0)  # fades in over the last of the raise
	var vp := size
	# The lens drifts a touch with your breathing; less when crouched.
	var sway := Vector2(sin(_sway_t * 0.9), sin(_sway_t * 1.3) * 0.6) * (1.5 if player.crouching else 3.5)
	var c := vp / 2.0 + sway
	var r := minf(vp.x, vp.y) * (0.47 if kind == "sniper" else 0.44)
	var black := Color(0, 0, 0, a)
	# Black everywhere outside the lens: a very thick ring plus the edges.
	var edge := vp.length()
	draw_arc(c, r + edge / 2.0, 0.0, TAU, 96, black, edge, true)
	# Lens tint and a dark rim.
	var tint: Color = {"sniper": Color(0.55, 0.75, 1.0, 0.05), "marksman": Color(1.0, 0.8, 0.5, 0.06),
		"rail": Color(0.3, 0.9, 1.0, 0.07)}.get(kind, Color(1, 1, 1, 0.04))
	draw_circle(c, r, Color(tint, tint.a * a))
	for i in 6:
		draw_arc(c, r - i * 3.0, 0.0, TAU, 96, Color(0, 0, 0, a * (0.5 - i * 0.08)), 3.0, true)
	match kind:
		"sniper":
			_sniper(c, r, a)
		"marksman":
			_marksman(c, r, a)
		"rail":
			_rail(c, r, a)


func _sniper(c: Vector2, r: float, a: float) -> void:
	var ink := Color(0.02, 0.02, 0.02, 0.9 * a)
	draw_line(c - Vector2(r, 0), c + Vector2(r, 0), ink, 1.5, true)
	draw_line(c - Vector2(0, r), c + Vector2(0, r), ink, 1.5, true)
	# Thick ends towards the rim.
	for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		draw_line(c + d * r * 0.55, c + d * r, ink, 6.0, true)
	# Range dots.
	for i in range(1, 6):
		for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1)]:
			draw_circle(c + d * r * 0.085 * i, 2.6, ink)
	draw_circle(c, 1.8, Color(1, 0.2, 0.15, a))


func _marksman(c: Vector2, r: float, a: float) -> void:
	var ink := Color(0.03, 0.02, 0.01, 0.92 * a)
	for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1)]:
		draw_line(c + d * r * 0.12, c + d * r, ink, 7.0, true)
	draw_line(c - Vector2(r * 0.12, 0), c + Vector2(r * 0.12, 0), ink, 1.2, true)
	# Chevron: the tip is where the shot goes.
	var s := r * 0.05
	draw_polyline(PackedVector2Array([c + Vector2(-s, s), c, c + Vector2(s, s)]), Color(1, 0.35, 0.1, a), 3.0, true)


func _rail(c: Vector2, r: float, a: float) -> void:
	var glow := Color(0.35, 0.95, 1.0, 0.85 * a)
	var dim := Color(0.35, 0.95, 1.0, 0.25 * a)
	draw_arc(c, r * 0.3, 0.0, TAU, 64, dim, 2.0, true)
	# The charge fills the ring; full means the shot is ready.
	var d: Dictionary = preload("res://scripts/weapons.gd").def(player.weapons[player.active])
	var need := float(d.get("charge", 1.0))
	var pct := clampf(float(player.charge) / maxf(need, 0.01), 0.0, 1.0)
	if pct > 0.0:
		draw_arc(c, r * 0.3, -PI / 2.0, -PI / 2.0 + TAU * pct, 64, Color(1, 1, 1, a) if pct >= 1.0 else glow, 5.0, true)
	for i in 4:
		var ang := PI / 4.0 + i * PI / 2.0
		var dir := Vector2(cos(ang), sin(ang))
		draw_line(c + dir * r * 0.36, c + dir * r * 0.5, glow, 2.0, true)
	draw_line(c - Vector2(r * 0.9, 0), c - Vector2(r * 0.34, 0), dim, 1.0, true)
	draw_line(c + Vector2(r * 0.34, 0), c + Vector2(r * 0.9, 0), dim, 1.0, true)
	draw_circle(c, 2.5, glow)
