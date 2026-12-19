extends Node3D
## Small life for hats: a spinning propeller, a tall hat swaying as its wearer
## moves, a halo bobbing. Set spin (turns/s-ish), sway or bob above zero.

@export var spin := 0.0
@export var sway := 0.0
@export var bob := 0.0

var _last := Vector3.ZERO
var _vel := Vector3.ZERO
var _tilt := Vector2.ZERO       # x: forward/back, y: side to side
var _tilt_v := Vector2.ZERO
var _t := 0.0
var _started := false


func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	_t += delta
	if spin != 0.0:
		rotation.y += spin * delta
	if bob != 0.0:
		position.y = sin(_t * 2.2) * 0.012 * bob
	if sway == 0.0 or not is_inside_tree():
		return
	var at := get_parent_node_3d().global_position if get_parent_node_3d() else global_position
	if not _started:
		_started = true
		_last = at
	var v := (at - _last) / delta
	_last = at
	if v.length() > 30.0:   # teleport or respawn: don't fling the hat
		v = _vel
	var acc := (v - _vel)
	_vel = _vel.lerp(v, clampf(delta * 12.0, 0.0, 1.0))
	# Push the top against the way the head accelerates, in the hat's own frame.
	var local := get_parent_node_3d().global_basis.orthonormalized().inverse() * acc if get_parent_node_3d() else acc
	_tilt_v += Vector2(local.z, -local.x) * 0.022 * sway
	# Spring back upright, damped.
	_tilt_v += -_tilt * 60.0 * delta
	_tilt_v *= exp(-6.0 * delta)
	_tilt += _tilt_v * delta
	_tilt = _tilt.limit_length(0.35)
	rotation = Vector3(_tilt.x, rotation.y, _tilt.y)
	# A tall hat mostly stays upright when the head dips to aim (it's balanced, not glued).
	var pb := get_parent_node_3d().global_basis if get_parent_node_3d() else Basis()
	var sc := pb.get_scale().x
	var cur := pb.orthonormalized() * Basis.from_euler(rotation)
	var up := cur.y.lerp(Vector3.UP, 0.65).normalized()
	if cur.y.dot(up) < 0.9999:
		var q := Quaternion(cur.y, up)
		global_basis = (Basis(q) * cur).scaled(Vector3.ONE * sc)
