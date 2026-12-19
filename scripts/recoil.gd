extends RefCounted
## Per-gun recoil (Joe, 2026-12-19: "a recoil pattern for each gun").
## Two parts, both only for the person holding the gun:
##  - Climb: each shot nudges your aim up and to the side by a FIXED pattern for that
##    gun, so it can be learned (the rifle climbs, leans right, then swings back left;
##    the SMG zig-zags; the minigun creeps right). Let go of the trigger and your aim
##    settles most of the way back. Pulling down against it while firing cancels it,
##    and what you pulled back is not given back twice.
##  - Kick: the camera jolts (view only, your aim doesn't move): a little on light guns,
##    a hard shove on power weapons. Read by player._update_viewmodel.
## Numbers are degrees. Weapon balance pass (bot test round 3): a fast gun that never
## gets a gap long enough to settle (SMG, Hornet, Minigun) used to climb 3-4 degrees over
## one kill, which pulls the aim over a head at 20 m; now about 1-1.5 degrees, like the rifle.

# up: climb per shot. side: sideways steps, played in order and repeated (+ = right).
# settle: how much of the climb comes back when you stop (0..1). back: settle speed (deg/s).
# kick: camera jolt 0..1. roll: camera roll on the jolt (deg). reset: seconds without a
# shot before the pattern starts again from the top.
const PATTERNS := {
	"rifle": {"up": 0.32, "side": [0.0, 0.06, 0.1, 0.12, 0.08, 0.0, -0.1, -0.16, -0.16, -0.1, 0.0, 0.1], "settle": 0.8, "back": 9.0, "kick": 0.12, "roll": 0.4},
	"smg": {"up": 0.07, "side": [0.14, -0.12, 0.16, -0.14, 0.12, -0.16], "settle": 0.85, "back": 10.0, "kick": 0.08, "roll": 0.3},
	"hornet": {"up": 0.13, "side": [-0.12, 0.16, -0.1, 0.18], "settle": 0.85, "back": 10.0, "kick": 0.08, "roll": 0.3},
	"burst": {"up": 0.42, "side": [0.04, 0.08, 0.1], "settle": 0.9, "back": 12.0, "kick": 0.16, "roll": 0.5, "reset": 0.2},
	"minigun": {"up": 0.03, "side": [0.025], "settle": 0.7, "back": 6.0, "kick": 0.06, "roll": 0.2},
	"flamer": {"up": 0.02, "side": [0.0], "settle": 1.0, "back": 6.0, "kick": 0.03, "roll": 0.0},
	"pistol": {"up": 0.9, "side": [0.15, -0.1], "settle": 0.95, "back": 14.0, "kick": 0.22, "roll": 0.8},
	"revolver": {"up": 2.4, "side": [0.35], "settle": 0.95, "back": 12.0, "kick": 0.5, "roll": 1.6},
	"longhorn": {"up": 1.6, "side": [-0.2], "settle": 0.95, "back": 11.0, "kick": 0.4, "roll": 1.0},
	"crossbow": {"up": 1.1, "side": [0.0], "settle": 1.0, "back": 10.0, "kick": 0.3, "roll": 0.6},
	"harpoon": {"up": 1.4, "side": [0.25], "settle": 1.0, "back": 9.0, "kick": 0.45, "roll": 1.2},
	"shotgun": {"up": 3.2, "side": [0.4, -0.3], "settle": 0.95, "back": 12.0, "kick": 0.75, "roll": 2.0},
	"twinbarrel": {"up": 4.2, "side": [-0.5, 0.5], "settle": 0.95, "back": 11.0, "kick": 0.9, "roll": 2.6},
	"sniper": {"up": 4.0, "side": [0.3], "settle": 0.98, "back": 10.0, "kick": 0.85, "roll": 1.8},
	"railgun": {"up": 3.0, "side": [0.0], "settle": 1.0, "back": 9.0, "kick": 0.9, "roll": 1.0},
	"rocket": {"up": 2.6, "side": [-0.3], "settle": 1.0, "back": 8.0, "kick": 1.0, "roll": 1.4},
	"bouncer": {"up": 2.0, "side": [0.3, -0.3], "settle": 1.0, "back": 9.0, "kick": 0.7, "roll": 1.4},
	"sheriff": {"up": 5.0, "side": [0.8], "settle": 0.98, "back": 9.0, "kick": 1.0, "roll": 3.0},
}
const ADS_MULT := 0.65     # aiming down the sights tames the climb
const DUAL_MULT := 1.25    # one gun in each hand climbs more

var _debt := Vector2.ZERO   # climb not yet settled back (x = up, y = right), degrees
var _shot_i := 0
var _since := 9.0
var _back := 9.0
var _reset := 0.35

# Camera jolt, read every frame by the viewmodel.
var jolt := 0.0             # 0..1, eases back
var jolt_roll := 0.0        # degrees, signed
var _jolt_v := 0.0
var _off := OS.get_cmdline_user_args().has("--old-feel")   # before/after films: the old gun feel


## Your gun fired: returns how far to move your aim (x = degrees up, y = degrees right).
func shot(wid: String, ads: float, dual: bool) -> Vector2:
	var p: Dictionary = PATTERNS.get(wid, {})
	if p.is_empty() or _off:
		return Vector2.ZERO
	_reset = float(p.get("reset", 0.35))
	if _since > _reset:
		_shot_i = 0
	_since = 0.0
	var side: Array = p["side"]
	var m := lerpf(1.0, ADS_MULT, clampf(ads, 0.0, 1.0)) * (DUAL_MULT if dual else 1.0)
	var step := Vector2(float(p["up"]), float(side[_shot_i % side.size()])) * m
	_shot_i += 1
	var settle := float(p.get("settle", 0.8))
	_debt += step * settle
	_back = float(p.get("back", 9.0))
	var k := float(p.get("kick", 0.1))
	jolt = minf(jolt + k, 1.0)
	_jolt_v = 0.0
	jolt_roll = float(p.get("roll", 0.0)) * (1.0 if _shot_i % 2 == 1 else -0.6) * (0.5 + k * 0.5)
	return step


## Flinch (Joe, 2026-12-19): getting shot nudges your view a little, Halo-style. Same for
## everyone: bigger with more damage, much smaller while your shield holds, never more
## than a degree and a half, and most of it eases back. Returns the nudge (up, right).
const FLINCH_MAX := 1.5
const FLINCH_SHIELD := 0.35   # how much of it you feel while shielded
func flinch(damage: float, shielded: bool) -> Vector2:
	if _off or damage <= 0.0:
		return Vector2.ZERO
	var k := clampf(damage / 40.0, 0.15, 1.0) * (FLINCH_SHIELD if shielded else 1.0)
	var step := Vector2(randf_range(0.5, 1.0), randf_range(-0.6, 0.6)) * FLINCH_MAX * k
	_debt += step * 0.75
	_since = 0.0
	jolt = minf(jolt + 0.25 * k, 1.0)
	jolt_roll = randf_range(-1.5, 1.5) * k
	return step


## You moved your aim yourself (degrees, + = up). Pulling down against the climb pays it
## off, so letting go afterwards doesn't drag your aim down past where you put it.
func absorb(up_deg: float) -> void:
	if up_deg < 0.0 and _debt.x > 0.0:
		_debt.x = maxf(_debt.x + up_deg, 0.0)


## Every frame: how far to settle your aim back (x = degrees down, y = degrees left).
func step(delta: float) -> Vector2:
	_since += delta
	# camera jolt: snaps in, eases out
	jolt = move_toward(jolt, 0.0, delta * (3.0 + jolt * 6.0))
	jolt_roll = move_toward(jolt_roll, 0.0, delta * (6.0 + absf(jolt_roll) * 8.0))
	if _since < 0.09 or _debt == Vector2.ZERO:
		return Vector2.ZERO
	var amt := minf(_back * delta, _debt.length())
	var back := _debt.normalized() * amt if _debt.length() > 0.0 else Vector2.ZERO
	_debt -= back
	if _debt.length() < 0.001:
		_debt = Vector2.ZERO
	return back


func clear() -> void:
	_debt = Vector2.ZERO
	_shot_i = 0
	jolt = 0.0
	jolt_roll = 0.0
