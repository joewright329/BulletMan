extends RefCounted
## First-person gun moves on top of player.gd's bob and sway: weight (springs
## that lag behind your movement and settle), recoil you can feel, and keyed
## moves for drawing, reloading and inspecting the gun. Each reload moves the
## left hand: off the gun, down for a fresh magazine, shell or rocket, back to
## push it in, then a slap or rack that jolts the gun.
##
## player.gd calls step() every frame from _update_viewmodel and adds pos/rot
## to the gun's pose. The left-hand outputs (hand_w, hand_pos, prop) are read by
## player_look.gd's first-person arms; hand_pos is in gun_mesh space (origin at
## the grip, -Z towards the muzzle).

# ---- outputs, read after step()
var pos := Vector3.ZERO
var rot := Vector3.ZERO
var hand_w := 0.0            # 0: left hand on the foregrip as usual, 1: at hand_pos
var hand_pos := Vector3.ZERO
var prop := ""               # what the left hand carries: "mag", "shell", "rocket", ...
var view_punch := 0.0        # brief FOV kick from a heavy shot (degrees)

# ---- springs: x pulled towards a target, v its speed
var _sp := Vector3.ZERO
var _sv := Vector3.ZERO
var _rp := Vector3.ZERO
var _rv := Vector3.ZERO
const K_POS := 170.0
const C_POS := 15.0           # a little under critical damping: one soft overshoot
const K_ROT := 150.0
const C_ROT := 14.0

# ---- the move playing now
var _move := ""               # "", "draw", "reload", "inspect"
var _style := ""
var _keys: Array = []
var _u := 0.0                 # 0..1 through the move
var _dur := 1.0
var _fired_events := {}
var _last_pose := [Vector3.ZERO, Vector3.ZERO]
var _L := 0.6                 # gun length, grip to muzzle (m)
var _short := false           # one-handed gun (pistol): left hand rests out of view
var _was_floor := true
var _fall := 0.0


## How each gun reloads.
const STYLES := {
	"rifle": "mag", "burst": "mag", "smg": "mag", "hornet": "mag", "longhorn": "mag",
	"sniper": "mag", "minigun": "box", "flamer": "canister", "railgun": "cell",
	"pistol": "pistol", "shotgun": "shells", "bouncer": "shells", "twinbarrel": "break",
	"revolver": "revolver", "sheriff": "revolver", "rocket": "rocket", "crossbow": "bolt",
	"harpoon": "harpoon",
}


func style_of(wid: String) -> String:
	return STYLES.get(wid, "mag")


## Where the left hand goes, in gun_mesh space, scaled by the gun's length.
func _pt(name: String) -> Vector3:
	var L := _L
	match name:
		"well": return Vector3(0.0, -0.10, -0.24 * L)
		"well_in": return Vector3(0.0, -0.06, -0.24 * L)
		"below": return Vector3(-0.12, -0.42, 0.02)
		"show": return Vector3(-0.13, -0.13, -0.32 * L)
		"low": return Vector3(-0.06, -0.24, -0.12 * L)
		"side": return Vector3(-0.07, 0.03, -0.16 * L)
		"side_back": return Vector3(-0.07, 0.03, -0.04 * L)
		"port": return Vector3(-0.015, -0.07, -0.30 * L)
		"port_in": return Vector3(0.0, -0.045, -0.36 * L)
		"breech": return Vector3(0.0, 0.0, -0.12 * L)
		"breech_in": return Vector3(0.0, -0.02, -0.18 * L)
		"grip": return Vector3(0.0, -0.20, 0.03)
		"grip_in": return Vector3(0.0, -0.13, 0.02)
		"slide": return Vector3(-0.02, 0.05, -0.05)
		"slide_back": return Vector3(-0.02, 0.05, 0.02)
		"cyl": return Vector3(-0.06, -0.01, -0.18 * L)
		"cyl_in": return Vector3(-0.035, 0.0, -0.18 * L)
		"tube_back": return Vector3(0.02, 0.02, 0.22)
		"tube_in": return Vector3(0.02, 0.02, 0.08)
		"top": return Vector3(0.0, 0.07, -0.35 * L)
		"top_in": return Vector3(0.0, 0.035, -0.35 * L)
		"string": return Vector3(0.0, 0.05, -0.12 * L)
		"muzzle": return Vector3(0.0, 0.02, -1.15 * L)
		"muzzle_in": return Vector3(0.0, 0.01, -0.85 * L)
		"boxside": return Vector3(-0.12, -0.06, -0.2 * L)
		"boxside_in": return Vector3(-0.08, -0.05, -0.2 * L)
		"fg": return Vector3(0.0, -0.05, -0.55 * L)
	return Vector3.ZERO


# A key: [u, gun pos, gun rot, hand weight, hand point, prop, event]
# event: "" or a jolt name fired once when u passes the key.
static func _k(u: float, p: Vector3, r: Vector3, w: float, at: String, pr := "", ev := "") -> Array:
	return [u, p, r, w, at, pr, ev]


func _reload_keys(style: String) -> Array:
	var tilt_p := Vector3(-0.05, 0.035, 0.03)   # in towards the middle of the view
	var tilt_r := Vector3(0.22, 0.32, 0.6)      # roll the gun to show the magazine
	match style:
		"mag", "cell", "canister":
			var pr: String = style
			return [
				_k(0.0, Vector3.ZERO, Vector3.ZERO, 0.0, "fg"),
				_k(0.12, tilt_p, tilt_r, 1.0, "well_in"),
				_k(0.17, tilt_p, tilt_r, 1.0, "well_in", pr, "unlatch"),
				_k(0.27, tilt_p + Vector3(0, 0.01, 0), tilt_r, 1.0, "show", pr),
				_k(0.37, tilt_p + Vector3(0, 0.01, 0), tilt_r, 1.0, "below", pr),
				_k(0.45, tilt_p, tilt_r, 1.0, "below", pr),
				_k(0.55, tilt_p, tilt_r, 1.0, "show", pr),
				_k(0.63, tilt_p, tilt_r, 1.0, "well", pr),
				_k(0.68, tilt_p, tilt_r, 1.0, "well_in", pr, "slap"),
				_k(0.71, tilt_p, tilt_r * 0.9, 1.0, "well_in"),
				_k(0.80, tilt_p * 0.5, Vector3(0.05, 0.12, 0.3), 1.0, "side"),
				_k(0.86, tilt_p * 0.5, Vector3(0.05, 0.12, 0.28), 1.0, "side_back", "", "rack"),
				_k(1.0, Vector3.ZERO, Vector3.ZERO, 0.0, "fg"),
			]
		"box":   # minigun: a drum on the left side
			var r := Vector3(0.05, -0.15, -0.35)
			return [
				_k(0.0, Vector3.ZERO, Vector3.ZERO, 0.0, "fg"),
				_k(0.15, Vector3(-0.02, 0.0, 0.0), r, 1.0, "boxside_in", "box", "unlatch"),
				_k(0.35, Vector3(-0.02, 0.0, 0.0), r, 1.0, "below", "box"),
				_k(0.62, Vector3(-0.02, 0.0, 0.0), r, 1.0, "boxside", "box"),
				_k(0.72, Vector3(-0.02, 0.0, 0.0), r, 1.0, "boxside_in", "box", "slap"),
				_k(0.76, Vector3(-0.02, 0.0, 0.0), r, 1.0, "boxside_in"),
				_k(1.0, Vector3.ZERO, Vector3.ZERO, 0.0, "fg"),
			]
		"pistol":
			var r := Vector3(0.32, 0.18, 0.45)
			var p := Vector3(-0.03, 0.035, 0.03)
			return [
				_k(0.0, Vector3.ZERO, Vector3.ZERO, 0.0, "grip"),
				_k(0.14, p, r, 0.0, "grip", "", "unlatch"),
				_k(0.30, p, r, 1.0, "below", "mag"),
				_k(0.52, p, r, 1.0, "grip", "mag"),
				_k(0.60, p, r, 1.0, "grip_in", "mag", "slap"),
				_k(0.64, p, r, 1.0, "grip_in"),
				_k(0.76, p * 0.6, r * 0.6, 1.0, "slide"),
				_k(0.82, p * 0.6, r * 0.6, 1.0, "slide_back", "", "rack"),
				_k(0.92, Vector3.ZERO, Vector3(0.05, 0.0, 0.05), 0.4, "below"),
				_k(1.0, Vector3.ZERO, Vector3.ZERO, 0.0, "below"),
			]
		"shells", "bouncer":
			var keys := [_k(0.0, Vector3.ZERO, Vector3.ZERO, 0.0, "fg")]
			var r := Vector3(0.06, 0.2, 0.62)
			var p := Vector3(0.0, 0.01, 0.0)
			var n := 4 if style == "shells" else 3
			var span := 0.68 / n
			for i in n:
				var u0 := 0.08 + span * i
				keys.append(_k(u0, p, r, 1.0, "low", "shell"))
				keys.append(_k(u0 + span * 0.55, p, r, 1.0, "port", "shell"))
				keys.append(_k(u0 + span * 0.8, p, r, 1.0, "port_in", "shell", "push"))
				keys.append(_k(u0 + span * 0.86, p, r, 1.0, "port_in"))
			keys.append(_k(0.84, p * 0.5, r * 0.4, 0.0, "fg"))
			keys.append(_k(0.88, Vector3(0, 0, 0.05), r * 0.2, 0.0, "fg", "", "pump"))
			keys.append(_k(0.93, Vector3(0, 0, -0.01), Vector3.ZERO, 0.0, "fg"))
			keys.append(_k(1.0, Vector3.ZERO, Vector3.ZERO, 0.0, "fg"))
			return keys
		"break":   # twin barrel: snap open, two shells, snap shut
			var r := Vector3(-0.85, 0.2, 0.25)
			var p := Vector3(-0.02, -0.05, 0.08)
			return [
				_k(0.0, Vector3.ZERO, Vector3.ZERO, 0.0, "fg"),
				_k(0.14, p, r, 0.0, "fg", "", "open"),
				_k(0.32, p, r, 1.0, "below", "shell2"),
				_k(0.52, p, r, 1.0, "breech", "shell2"),
				_k(0.60, p, r, 1.0, "breech_in", "shell2", "push"),
				_k(0.64, p, r, 1.0, "breech_in"),
				_k(0.72, p, r, 0.0, "fg"),
				_k(0.78, Vector3(0, 0.01, 0), Vector3(0.12, 0, 0), 0.0, "fg", "", "close"),
				_k(1.0, Vector3.ZERO, Vector3.ZERO, 0.0, "fg"),
			]
		"revolver":   # swing the cylinder out, speed loader, flick it shut
			var r := Vector3(0.25, 0.25, 0.95)
			var p := Vector3(-0.04, 0.03, 0.02)
			return [
				_k(0.0, Vector3.ZERO, Vector3.ZERO, 0.0, "below"),
				_k(0.14, p, r, 1.0, "cyl_in", "", "open"),
				_k(0.24, p + Vector3(0, 0.03, 0), r + Vector3(0.3, 0, 0), 1.0, "cyl_in", "", "eject"),
				_k(0.40, p, r, 1.0, "below", "loader"),
				_k(0.58, p, r, 1.0, "cyl", "loader"),
				_k(0.66, p, r, 1.0, "cyl_in", "loader", "push"),
				_k(0.70, p, r, 1.0, "cyl_in"),
				_k(0.78, p * 0.3, Vector3(0.05, 0.05, -0.15), 0.6, "below", "", "close"),
				_k(1.0, Vector3.ZERO, Vector3.ZERO, 0.0, "below"),
			]
		"rocket":
			var r := Vector3(-0.12, 0.35, 0.25)
			var p := Vector3(0.04, -0.06, 0.08)
			return [
				_k(0.0, Vector3.ZERO, Vector3.ZERO, 0.0, "fg"),
				_k(0.16, p, r, 1.0, "low"),
				_k(0.34, p, r, 1.0, "below", "rocket"),
				_k(0.56, p, r, 1.0, "tube_back", "rocket"),
				_k(0.70, p, r, 1.0, "tube_in", "rocket", "push"),
				_k(0.74, p, r, 1.0, "tube_in"),
				_k(0.88, p * 0.3, r * 0.3, 0.3, "fg", "", "close"),
				_k(1.0, Vector3.ZERO, Vector3.ZERO, 0.0, "fg"),
			]
		"bolt":   # crossbow: lay a bolt on top, pull the string back
			var r := Vector3(0.2, 0.15, 0.25)
			var p := Vector3(0.0, -0.02, 0.04)
			return [
				_k(0.0, Vector3.ZERO, Vector3.ZERO, 0.0, "fg"),
				_k(0.18, p, r, 1.0, "below", "bolt"),
				_k(0.42, p, r, 1.0, "top", "bolt"),
				_k(0.52, p, r, 1.0, "top_in", "bolt", "push"),
				_k(0.56, p, r, 1.0, "top_in"),
				_k(0.68, p, r, 1.0, "top"),
				_k(0.80, p, r, 1.0, "string", "", "rack"),
				_k(1.0, Vector3.ZERO, Vector3.ZERO, 0.0, "fg"),
			]
		"harpoon":   # a new spear pushed in at the muzzle
			var r := Vector3(0.35, 0.3, 0.15)
			var p := Vector3(-0.03, -0.03, 0.1)
			return [
				_k(0.0, Vector3.ZERO, Vector3.ZERO, 0.0, "fg"),
				_k(0.2, p, r, 1.0, "below", "spear"),
				_k(0.48, p, r, 1.0, "muzzle", "spear"),
				_k(0.66, p, r, 1.0, "muzzle_in", "spear", "push"),
				_k(0.70, p, r, 1.0, "muzzle_in"),
				_k(1.0, Vector3.ZERO, Vector3.ZERO, 0.0, "fg"),
			]
	return []


func _draw_keys() -> Array:
	var rest_hand := "below" if _short else "fg"
	return [
		_k(0.0, Vector3(0.06, -0.32, 0.08), Vector3(-1.1, 0.35, 0.7), 1.0, "below"),
		_k(0.5, Vector3(0.0, 0.012, -0.01), Vector3(0.07, -0.03, -0.06), 0.8, "low"),
		_k(0.72, Vector3(0.0, -0.004, 0.0), Vector3(-0.02, 0.0, 0.01), 0.0, rest_hand, "", "settle"),
		_k(1.0, Vector3.ZERO, Vector3.ZERO, 0.0, rest_hand),
	]


func _inspect_keys() -> Array:
	var hand := "below" if _short else "fg"
	# Turn the left side to you, then tip it up and over to show underneath. The gun
	# pivots at the grip, so small turns already swing the barrel a long way.
	return [
		_k(0.0, Vector3.ZERO, Vector3.ZERO, 0.0, hand),
		_k(0.18, Vector3(-0.07, 0.045, -0.03), Vector3(0.16, 0.42, -0.32), 0.0, hand),
		_k(0.42, Vector3(-0.075, 0.05, -0.03), Vector3(0.12, 0.48, -0.36), 0.0, hand),
		_k(0.62, Vector3(-0.02, 0.06, -0.04), Vector3(0.38, 0.12, -0.6), 0.0, hand, "", "flip"),
		_k(0.84, Vector3(-0.02, 0.065, -0.04), Vector3(0.42, 0.1, -0.64), 0.0, hand),
		_k(1.0, Vector3.ZERO, Vector3.ZERO, 0.0, hand),
	]


# ---------------------------------------------------------------- starting moves

## A new gun in hand (swap or spawn). gun_len: grip to muzzle in metres.
func draw(gun_len: float, short: bool, dur := 0.5) -> void:
	_set_gun(gun_len, short)
	_start("draw", "", _draw_keys(), dur)


func reload(wid: String, gun_len: float, short: bool, dur: float) -> void:
	_set_gun(gun_len, short)
	var st := style_of(wid)
	if short and st == "mag":
		st = "pistol"
	var keys := _reload_keys(st)
	if keys.is_empty():
		return
	_start("reload", st, keys, dur)


func inspect(gun_len: float, short: bool) -> void:
	if _move != "":
		return
	_set_gun(gun_len, short)
	_start("inspect", "", _inspect_keys(), 2.4)


## Stop whatever move is playing; the springs carry the gun home smoothly.
func cancel(which := "") -> void:
	if _move == "" or (which != "" and which != _move):
		return
	_sp += _last_pose[0]
	_rp += _last_pose[1]
	_last_pose = [Vector3.ZERO, Vector3.ZERO]
	_move = ""
	prop = ""
	hand_w = 0.0


func playing() -> String:
	return _move


func _set_gun(gun_len: float, short: bool) -> void:
	_L = clampf(gun_len, 0.2, 1.6)
	_short = short


func _start(move: String, style: String, keys: Array, dur: float) -> void:
	if _move != "":
		cancel()
	_move = move
	_style = style
	_keys = keys
	_dur = maxf(dur, 0.05)
	_u = 0.0
	_fired_events.clear()
	# Begin from where the gun is drawn now: the springs take up the jump.
	var p0: Vector3 = keys[0][1]
	var r0: Vector3 = keys[0][2]
	_sp += _last_pose[0] - p0
	_rp += _last_pose[1] - r0


# ---------------------------------------------------------------- recoil

## A shot: kick the springs. power ~ damage x pellets / 45 (0.15 light .. 1.5 heavy).
func fire(power: float, ads: float, auto: bool) -> void:
	var s := clampf(power, 0.12, 1.6)
	var a := 1.0 - ads * 0.55
	var rnd := 1.0 if auto else 0.5
	_sv += Vector3(randf_range(-0.12, 0.12) * s * rnd, 0.35 * s, 2.2 * s) * a
	_rv += Vector3(5.0 * s, randf_range(-1.2, 1.2) * s * rnd, randf_range(-2.0, 2.0) * s) * a
	if s > 0.6:
		view_punch = maxf(view_punch, (s - 0.5) * 3.0 * a)


# ---------------------------------------------------------------- every frame

## local_vel: the player's velocity in their own space (x right, y up, -z ahead).
func step(delta: float, local_vel: Vector3, on_floor: bool, ads: float, sprint: float) -> void:
	var calm := 1.0 - ads * 0.8
	# Weight: the gun trails your movement a little and leans into strafes.
	var tp := Vector3(
		clampf(-local_vel.x * 0.0045, -0.03, 0.03),
		clampf(-local_vel.y * 0.0045, -0.035, 0.03),
		clampf(-local_vel.z * 0.0022, -0.012, 0.02)) * calm
	var tr := Vector3(
		clampf(local_vel.y * 0.012, -0.08, 0.1),
		clampf(local_vel.x * 0.006, -0.05, 0.05),
		clampf(-local_vel.x * 0.014, -0.09, 0.09)) * calm
	# Landing: a heavy drop, then the springs bring it back up.
	if on_floor and not _was_floor and _fall > 2.5:
		var hit := clampf((_fall - 2.5) / 12.0, 0.0, 1.0)
		_sv += Vector3(0, -1.4, 0.3) * hit * calm
		_rv += Vector3(-4.0, 0, randf_range(-1.0, 1.0)) * hit * calm
	_was_floor = on_floor
	_fall = maxf(-local_vel.y, 0.0) if not on_floor else 0.0
	# Springs, in small steps so they stay steady at low frame rates.
	var n := int(ceil(delta / 0.008))
	var h := delta / maxf(n, 1)
	for i in n:
		_sv += (K_POS * (tp - _sp) - C_POS * _sv) * h
		_sp += _sv * h
		_rv += (K_ROT * (tr - _rp) - C_ROT * _rv) * h
		_rp += _rv * h
	view_punch = move_toward(view_punch, 0.0, delta * 9.0)
	# The keyed move.
	var mp := Vector3.ZERO
	var mr := Vector3.ZERO
	hand_w = 0.0
	prop = ""
	if _move != "":
		_u += delta / _dur
		if _u >= 1.0:
			_move = ""
			_last_pose = [Vector3.ZERO, Vector3.ZERO]
		else:
			var s := _sample(_u)
			mp = s[0]
			mr = s[1]
			hand_w = s[2]
			hand_pos = s[3]
			prop = s[4]
			_last_pose = [mp, mr]
			_events(_u)
		if _move == "inspect" or _move == "draw":
			mp *= 1.0 - sprint * 0.5
	pos = _sp + mp
	rot = _rp + mr


func _sample(u: float) -> Array:
	var a: Array = _keys[0]
	var b: Array = _keys[0]
	for i in range(1, _keys.size()):
		b = _keys[i]
		if u <= float(b[0]):
			break
		a = b
	var span := maxf(float(b[0]) - float(a[0]), 0.0001)
	var t := clampf((u - float(a[0])) / span, 0.0, 1.0)
	t = t * t * (3.0 - 2.0 * t)
	var p: Vector3 = (a[1] as Vector3).lerp(b[1], t)
	var r: Vector3 = (a[2] as Vector3).lerp(b[2], t)
	var w := lerpf(float(a[3]), float(b[3]), t)
	var hp := _pt(str(a[4])).lerp(_pt(str(b[4])), t)
	# The hand holds the prop from the key that has it until the next key that drops it.
	return [p, r, w, hp, str(a[5])]


func _events(u: float) -> void:
	for i in _keys.size():
		var k: Array = _keys[i]
		var ev := str(k[6])
		if ev == "" or u < float(k[0]) or _fired_events.has(i):
			continue
		_fired_events[i] = true
		match ev:
			"slap":    # magazine slapped home: the gun jumps up
				_sv += Vector3(0.0, 0.9, 0.0)
				_rv += Vector3(3.5, 0.0, 1.2)
			"push":
				_sv += Vector3(0.0, 0.25, -0.3)
				_rv += Vector3(1.0, 0.0, 0.4)
			"rack":    # bolt or slide pulled back and let go
				_sv += Vector3(0.0, 0.1, 1.1)
				_rv += Vector3(1.5, -0.6, 0.0)
			"pump":
				_sv += Vector3(0.0, 0.0, 1.3)
				_rv += Vector3(1.8, 0.0, 0.0)
			"unlatch", "eject":
				_sv += Vector3(0.0, 0.25, 0.0)
				_rv += Vector3(0.8, 0.0, -0.6)
			"open":
				_rv += Vector3(-2.5, 0.0, 0.5)
			"close":   # flicked shut
				_rv += Vector3(4.0, 0.0, -1.5)
				_sv += Vector3(0.0, 0.4, 0.0)
			"settle":
				_rv += Vector3(-1.0, 0.0, 0.3)
			"flip":
				_rv += Vector3(0.0, 0.0, 1.0)
