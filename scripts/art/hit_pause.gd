extends RefCounted
## Hit pause (Joe, 2026-12-19): when your melee or headshot finishes someone, everything
## in your view holds still for a split second with a heavy thud, then snaps on, the way
## Halo sells a big hit. Only on the killer's own screen and only looks and sound: the
## game itself never stops (it can't, online), so the gun, the camera and the sound freeze,
## not the match. Hooked to Net.kill_detail by the local player (player._update_viewmodel).

const HOLD := {"melee": 0.09, "head": 0.07}   # seconds the view holds still
const PUNCH := {"melee": 0.05, "head": 0.03}  # camera shove on the hit (projection only)

var offset := Vector2.ZERO    # camera offset added by the viewmodel, eases back
var _hold := 0.0
var _kind := ""
var _hooked := false
var _rng := RandomNumberGenerator.new()
var _player: WeakRef = null


## Called every frame by the local player's viewmodel. True while the view is held still.
func step(delta: float, player: Node) -> bool:
	if not _hooked:
		_hooked = true
		# A method (not a lambda holding the player): the hook goes away with this
		# player, instead of piling up a dead one every match (bot test round 3).
		_player = weakref(player)
		Net.kill_detail.connect(_on_kill_detail)
	offset = offset.move_toward(Vector2.ZERO, delta * 0.6)
	if _hold <= 0.0:
		return false
	_hold -= delta
	var cam: Camera3D = player.get("camera")
	if cam:   # a shudder in place while held
		var s: float = PUNCH.get(_kind, 0.03) * 0.35
		cam.h_offset = offset.x + _rng.randf_range(-s, s)
		cam.v_offset = offset.y + _rng.randf_range(-s, s)
	return true


func _on_kill_detail(_victim: int, how: String) -> void:
	var player: Node = _player.get_ref() if _player else null
	if player and player.is_inside_tree():
		start(how, player)


func start(how: String, player: Node) -> void:
	if not HOLD.has(how) or OS.get_cmdline_user_args().has("--old-feel"):
		return
	_kind = how
	_hold = HOLD[how]
	var p: float = PUNCH[how]
	offset = Vector2(_rng.randf_range(-p, p) * 0.6, -p)
	var audio := player.get_node_or_null("/root/Audio")
	if audio and audio.has_method("play"):
		audio.play("hit_pause_" + how, 0.0)
