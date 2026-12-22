extends Control
## Scope view for guns with a "scope" (weapons.gd): once the gun is raised to
## your eye, the screen goes black around a round lens with that scope's
## reticle. Three looks:
##   sniper    fine crosshair with range marks, heavy black edge (Sniper Rifle)
##   marksman  thick posts and a chevron, warm lens (Longhorn)
##   rail      cyan digital ring that fills as the shot charges (Zapper)

const Style := preload("res://scripts/hud_style.gd")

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
	# The lens darkens smoothly towards its edge, with a thin lit rim like coated glass.
	_shade(c, r, a)
	var rim: Color = {"sniper": Color(0.45, 0.62, 0.9), "marksman": Color(0.95, 0.62, 0.3), "rail": Color(0.3, 0.9, 1.0)}.get(kind, Color.WHITE)
	Style.arc(self, c, r - 1.0, 0.0, TAU, 1.4, Color(rim, 0.22 * a))
	Style.arc(self, c, r - 2.0, -2.5, -0.65, 3.4, Color(rim, 0.6 * a), true)
	Style.arc(self, c, r - 2.0, 0.95, 2.2, 2.6, Color(rim, 0.3 * a), true)
	match kind:
		"sniper":
			_sniper(c, r, a)
		"marksman":
			_marksman(c, r, a)
		"rail":
			_rail(c, r, a)


## Rings that go from clear to black over the outer part of the lens.
func _shade(c: Vector2, r: float, a: float) -> void:
	var steps := [[0.70, 0.0], [0.82, 0.07], [0.90, 0.22], [0.955, 0.5], [0.985, 0.8], [1.004, 1.0]]
	var n := 96
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for k in steps.size():
		for i in n:
			pts.append(c + Vector2.from_angle(i * TAU / n) * r * float(steps[k][0]))
			cols.append(Color(0, 0, 0, float(steps[k][1]) * a))
			if k > 0:
				var p := (k - 1) * n + i
				var q := (k - 1) * n + (i + 1) % n
				idx.append_array([p, q, p + n, q, q + n, p + n])
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), idx, pts, cols)


## A dark stroke with a faint pale edge, so it shows on snow and in dark rooms alike.
func _ink(p: Vector2, q: Vector2, w: float, a: float) -> void:
	Style.bar(self, p, q, w + 1.6, Color(0.85, 0.9, 1.0, 0.16 * a))
	Style.bar(self, p, q, w, Color(0.015, 0.015, 0.02, 0.95 * a))


func _sniper(c: Vector2, r: float, a: float) -> void:
	var u := r * 0.085
	for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
		# A hairline from just off the middle, then a post that steps up in weight.
		_ink(c + d * 5.0, c + d * r * 0.56, 1.1, a)
		_ink(c + d * r * 0.56, c + d * r * 0.97, 5.0, a)
		var s: Vector2 = d.orthogonal()
		var tip := PackedVector2Array([c + d * r * 0.53, c + d * r * 0.565 + s * 2.5, c + d * r * 0.565 - s * 2.5])
		Style.fill(self, tip, Color(0.015, 0.015, 0.02, 0.95 * a))
		if d == Vector2.UP:
			continue
		for i in range(1, 6):   # range marks: every other one longer
			var at: Vector2 = c + d * u * i
			_ink(at - s * (6.0 if i % 2 == 0 else 3.5), at + s * (6.0 if i % 2 == 0 else 3.5), 1.2, a)
	Style.disc(self, c, 2.9, Color(0, 0, 0, 0.55 * a))
	Style.disc(self, c, 1.8, Color(1, 0.22, 0.15, a))


func _marksman(c: Vector2, r: float, a: float) -> void:
	for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN]:
		_ink(c + d * r * 0.17, c + d * r * 0.97, 6.0, a)
		var s: Vector2 = d.orthogonal() * 3.0
		Style.fill(self, PackedVector2Array([c + d * r * 0.115, c + d * r * 0.172 + s, c + d * r * 0.172 - s]), Color(0.015, 0.015, 0.02, 0.95 * a))
	# Chevron: the tip is where the shot goes.
	var k := r * 0.055
	for pass_ in [[5.0, Color(0, 0, 0, 0.5 * a)], [2.6, Color(1, 0.4, 0.12, a)]]:
		for x in [-1.0, 1.0]:
			Style.bar(self, c + Vector2(k * x, k * 1.1), c, pass_[0], pass_[1])
	for i in range(1, 4):   # drop marks under it
		_ink(c + Vector2(-5 + i, k * 1.1 + i * r * 0.028), c + Vector2(5 - i, k * 1.1 + i * r * 0.028), 1.3, a)


func _rail(c: Vector2, r: float, a: float) -> void:
	var glow := Color(0.4, 0.95, 1.0, 0.95 * a)
	var dim := Color(0.4, 0.95, 1.0, 0.34 * a)
	var ink := Color(0, 0.05, 0.08, 0.45 * a)
	var ring := r * 0.3
	Style.arc(self, c, ring, 0.0, TAU, 7.0, ink)
	Style.arc(self, c, ring + 5.0, 0.0, TAU, 1.0, dim)
	# The charge fills the ring; full means the shot is ready.
	var d: Dictionary = preload("res://scripts/weapons.gd").def(player.weapons[player.active])
	var need := float(d.get("charge", 1.0))
	var pct := clampf(float(player.charge) / maxf(need, 0.01), 0.0, 1.0)
	var full := pct >= 1.0
	for i in 40:   # forty little cells, lit one by one
		var a0 := -PI / 2.0 + i * TAU / 40.0
		var lit := (i + 0.5) / 40.0 <= pct
		Style.arc(self, c, ring, a0 + 0.02, a0 + TAU / 40.0 - 0.02, 4.4, (Color(1, 1, 1, a) if full else glow) if lit else dim)
	if full:
		Style.arc(self, c, ring, 0.0, TAU, 14.0, Color(glow, 0.22 * a))
	for i in 4:
		var dir := Vector2.from_angle(PI / 4.0 + i * PI / 2.0)
		Style.bar(self, c + dir * r * 0.36, c + dir * r * 0.5, 4.2, ink)
		Style.bar(self, c + dir * r * 0.36, c + dir * r * 0.5, 2.0, glow)
	for x in [-1.0, 1.0]:
		Style.bar(self, c + Vector2(r * 0.36 * x, 0), c + Vector2(r * 0.88 * x, 0), 1.2, dim)
		for i in 5:
			var at := c + Vector2(r * (0.42 + i * 0.09) * x, 0)
			Style.bar(self, at - Vector2(0, 4), at + Vector2(0, 4), 1.2, dim)
	Style.disc(self, c, 3.6, ink)
	Style.disc(self, c, 2.2, glow)
