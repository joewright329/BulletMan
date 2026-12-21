extends Node
## Music and sound effects (autoload "Audio").
## Music: the menu loop while in menus, the map's own loop during a match,
## with a quiet ambient bed for the map underneath. A female announcer calls out
## medals, the countdown, time warnings, flags and the result.
## Sound effects: hooked to the gameplay signals on Net, so no gameplay code calls this.
## Other players' sounds play in 3D at their position; your own play in your ears.
## F8 mutes or unmutes the music. The Sound screen (scripts/ui/sound_panel.gd) has a
## music switch and volumes for music, effects and the announcer, saved in
## user://sound.cfg. None of this touches voice chat: it has its own "Voice" and
## "VoiceMic" buses (scripts/voice.gd). Command line: --no-music, --no-sound.
## Every synthesised sound here is made by tools/music (original, free to use); the recorded
## ones come from the free Sonniss bundle (see SONNISS_DIR).

const GunFx := preload("res://scripts/art/gun_fx.gd")  # its casing materials tell brass from shells
const MUSIC_DIR := "res://assets/audio/music/"
const SFX_DIR := "res://assets/audio/sfx/"
const ANN_DIR := "res://assets/audio/announcer/"
const AMB_DIR := "res://assets/audio/ambience/"
## Recorded sounds from the free Sonniss GDC bundle (tools/music/sonniss.py): amb_<map>.ogg
## beds and impact_<surface>_<n>.wav hits. Only in builds made with the SONNISS_KEY secret
## (the licence forbids sharing the files, and the repo is public); without them the
## synthesised sounds play, as before.
const SONNISS_DIR := "res://assets/audio/sonniss/"
const AMB_DB := -16.0
## Music is off unless the player turns it on (Joe, 2026-12-21), so the map itself has to carry
## the sound: with no music the ambience bus (bed, distant events, machine and water loops)
## comes up this much. With music on it sits back down under the track as before.
const AMB_LIFT_NO_MUSIC := 5.0
## The synthesised beds (tools/music/ambience.py) came out between -11.7 and -17.9 LUFS, so
## Sunny Lagoon was 6 dB quieter than the Jungle. Each is trimmed to about -16 LUFS here.
## (The recorded Sonniss beds are all levelled to -17 LUFS by tools/music/sonniss.py.)
const AMB_SYNTH_LUFS := {
	"antarctica": -16.2, "beach": -17.9, "casino": -15.5, "data_centre": -12.2, "desert": -16.1,
	"haunted_house": -16.3, "mine": -16.8, "office": -13.3, "rainforest": -11.7, "space": -12.8,
	"steel_mill": -13.2, "underwater": -15.3, "wet_market": -12.0,
}
const AMB_TARGET_LUFS := -16.5
## What each map's floor sounds like (footsteps).
const SURFACES := {
	"desert": "sand", "beach": "sand", "antarctica": "snow", "underwater": "metal", "space": "metal",
	"steel_mill": "metal", "data_centre": "metal", "haunted_house": "wood", "office": "carpet",
	"rainforest": "stone", "mine": "stone", "wet_market": "stone", "casino": "carpet",
}
## Which reload sound each weapon uses.
const RELOADS := {
	"rifle": "reload_rifle", "burst": "reload_rifle", "smg": "reload_smg", "hornet": "reload_smg",
	"pistol": "reload_pistol", "revolver": "reload_revolver", "sheriff": "reload_revolver",
	"shotgun": "reload_shotgun", "longhorn": "reload_shotgun", "twinbarrel": "reload_twinbarrel",
	"sniper": "reload_sniper", "rocket": "reload_heavy", "harpoon": "reload_heavy", "bouncer": "reload_heavy",
	"crossbow": "reload_crossbow", "minigun": "reload_motor", "flamer": "reload_motor", "railgun": "reload_energy",
}
const MODE_LINES := {"deathmatch": "free_for_all", "team_deathmatch": "team_deathmatch", "ctf": "capture_the_flag",
	"koth": "king_of_the_hill", "team_koth": "team_king_of_the_hill", "oddball": "oddball", "team_oddball": "team_oddball",
	"gungame": "gun_game"}
const MODE_LINE_GAP := 45.0   # seconds before the same mode's name may be said again
const MUSIC_DB := -9.0
const FADE := 1.2
const POOL := 24
## The mix (quality plan step 28). Sounds you must never miss play on their own
## "Cues" bus with their own voices, so a minigun can't steal them, and the effects
## bus dips a little under them. Music and the ambience bed dip under loud gunfire
## and blasts (sidechain compressors listening to the effects bus), and a limiter
## on the master keeps a 4-player firefight from clipping.
const CUES := ["grenade_throw", "grenade_clink", "mine_place", "shield_broken", "shield_recharging",
	"shield_full", "hit_marker", "hit_shield", "hit_flesh", "hit_head", "kill_confirm", "damage_taken",
	"powerup", "medal", "dry_fire"]
const CUE_POOL := 8
const CUES_DB := 1.0
## Every bullet hit plays at this level; the files are levelled to the same loudness
## (tools/music/sonniss_impacts.py), so stone, metal and glass sit evenly.
const IMPACT_DB := -8.0

const SETTINGS_FILE := "user://sound.cfg"
signal settings_changed
signal music_toggled(on: bool)   # by key in a match: the HUD says so

var music_on := false        # off until the player turns it on (Sound screen, F8 or N)
var music_volume := 1.0       # 0 to 1, the Sound screen's sliders
var effects_volume := 1.0     # gunfire, footsteps, ambience...
var announcer_volume := 1.0
var _ducked := false          # music dipped under the announcer
var _mode_said := ""          # the last mode the announcer named, and when
var _mode_said_at := -1000.0
var sound_on := true
var _music: Array[AudioStreamPlayer] = []  # two players for crossfades
var _current := ""
var _sfx: Dictionary = {}
var _pool3d: Array[AudioStreamPlayer3D] = []
var _pool2d: Array[AudioStreamPlayer] = []
var _next3d := 0
var _next2d := 0
var _cue3d: Array[AudioStreamPlayer3D] = []
var _cue2d: Array[AudioStreamPlayer] = []
var _nextc3 := 0
var _nextc2 := 0
var _variants := {}   # "impact_metal" -> 4 when impact_metal_0..3 exist
var _check := 0.0
var _step_i := 0
var _last_fire := {}  # peer -> msec, thins out very fast weapons
var _ann: AudioStreamPlayer
var _ann_queue: Array[String] = []
var _amb: AudioStreamPlayer
var _amb_track := ""
var _last_time_left := 0.0
var _has_countdown := false
var _has_hit_landed := false
var _held := {}        # peer id -> weapon id in hand (for swap sounds)
var _picked_t := {}    # peer id -> msec of their last weapon pickup
var _spawn_t := {}     # peer id -> msec of their last spawn
var _my_launches := 0
var _was_sprinting := false
var _breath_t := 0.0
var _breath_i := 0
var _bits_nodes: Array = []    # Bits nodes (casings, blast debris) to listen to
var _bit_vy := {}              # mesh instance id -> last vertical speed
var _bit_hits := {}            # mesh instance id -> bounces heard
var _ragdolls: Array = []      # [PhysicalBoneSimulator3D, msec started]
var _bone_v := {}              # physical bone id -> last speed
var _thud_t := {}              # simulator id -> msec of its last thud
var _moves_keys: Array = []    # the local gun move being listened to
var _moves_heard := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or "--no-sound" in args:
		sound_on = false
		music_on = false
		return
	_load_settings()
	if "--no-music" in args:
		music_on = false
	_make_bus("Music", MUSIC_DB)
	_make_bus("SFX", 0.0)
	_make_bus("Ambience", AMB_DB)
	_make_bus("Announcer", 2.0)
	_make_bus("Cues", CUES_DB)
	_mix_fx()
	_ann = AudioStreamPlayer.new()
	_ann.bus = "Announcer"
	add_child(_ann)
	_ann.finished.connect(_next_line)
	_amb = AudioStreamPlayer.new()
	_amb.bus = "Ambience"
	add_child(_amb)
	_apply_volumes()
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = "Music"
		p.volume_db = -80.0
		add_child(p)
		_music.append(p)
	for i in POOL:
		var p3 := AudioStreamPlayer3D.new()
		p3.bus = "SFX"
		p3.unit_size = 8.0
		p3.max_distance = 90.0
		p3.attenuation_filter_cutoff_hz = 6000.0
		add_child(p3)
		_pool3d.append(p3)
		var p2 := AudioStreamPlayer.new()
		p2.bus = "SFX"
		add_child(p2)
		_pool2d.append(p2)
	for i in CUE_POOL:
		var c3 := AudioStreamPlayer3D.new()
		c3.bus = "Cues"
		c3.unit_size = 10.0       # a grenade landing near you is heard a bit further out
		c3.max_distance = 60.0
		c3.attenuation_filter_cutoff_hz = 9000.0
		add_child(c3)
		_cue3d.append(c3)
		var c2 := AudioStreamPlayer.new()
		c2.bus = "Cues"
		add_child(c2)
		_cue2d.append(c2)
	_load_sfx()
	_hook_net()
	get_tree().node_added.connect(_on_node_added)


func _make_bus(bus_name: String, db: float) -> void:
	if AudioServer.get_bus_index(bus_name) != -1:
		return
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, bus_name)
	AudioServer.set_bus_volume_db(i, db)
	AudioServer.set_bus_send(i, "Master")


## Bus effects for the mix. Added once; a second Audio (tests) finds them there.
func _mix_fx() -> void:
	var add := func(bus: String, fx: AudioEffect, tag: String) -> void:
		var i := AudioServer.get_bus_index(bus)
		if i == -1:
			return
		for k in AudioServer.get_bus_effect_count(i):
			if AudioServer.get_bus_effect(i, k).resource_name == tag:
				return
		fx.resource_name = tag
		AudioServer.add_bus_effect(i, fx, 0)   # first in the chain, before the map's zone filters
	# Music: about 5 dB down under your own rifle, more under a rocket, back in ~0.6 s.
	var duck := AudioEffectCompressor.new()
	duck.sidechain = &"SFX"
	duck.threshold = -16.0
	duck.ratio = 3.0
	duck.attack_us = 8000.0
	duck.release_ms = 600.0
	duck.gain = 0.0
	add.call("Music", duck, "mix_duck")
	# The ambience bed: a lighter dip, so the room doesn't vanish between shots.
	var amb := AudioEffectCompressor.new()
	amb.sidechain = &"SFX"
	amb.threshold = -14.0
	amb.ratio = 2.0
	amb.attack_us = 10000.0
	amb.release_ms = 800.0
	amb.gain = 0.0
	add.call("Ambience", amb, "mix_duck")
	# Effects: a short 2-4 dB dip whenever a cue (grenade, shield, hit marker) sounds.
	var cue := AudioEffectCompressor.new()
	cue.sidechain = &"Cues"
	cue.threshold = -22.0
	cue.ratio = 2.5
	cue.attack_us = 2000.0
	cue.release_ms = 220.0
	cue.gain = 0.0
	add.call("SFX", cue, "mix_cue_duck")
	# Master: no clipping however many guns go off at once.
	var lim := AudioEffectHardLimiter.new()
	lim.ceiling_db = -0.5
	lim.pre_gain_db = 0.0
	lim.release = 0.08
	add.call("Master", lim, "mix_limiter")


static func _is_cue(key: String) -> bool:
	for c: String in CUES:
		if key.begins_with(c):
			return true
	return false


func _load_sfx() -> void:
	_load_dir(SFX_DIR, "")
	_load_dir(ANN_DIR, "ann_")
	_load_dir(SONNISS_DIR, "")
	_variants.clear()
	for key: String in _sfx:
		var cut := key.rfind("_")
		if cut > 0 and key.substr(cut + 1).is_valid_int():
			var base := key.substr(0, cut)
			_variants[base] = maxi(int(_variants.get(base, 0)), int(key.substr(cut + 1)) + 1)


## "impact_metal" -> one of impact_metal_0..N at random when there are takes,
## else impact_metal itself, else "".
func _pick(key: String) -> String:
	var n := int(_variants.get(key, 0))
	if n > 0:
		var k := "%s_%d" % [key, randi() % n]
		if _sfx.has(k):
			return k
	return key if _sfx.has(key) else ""


func _load_dir(path: String, prefix: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for f in dir.get_files():
		# exported games list "x.wav.import"; the editor lists "x.wav"
		var file := f.trim_suffix(".import").trim_suffix(".remap")
		var key := prefix + file.get_basename()
		if file.ends_with(".wav") and not _sfx.has(key):
			var s := load(path + file)
			if s:
				_sfx[key] = s


func _hook_net() -> void:
	Net.weapon_fired.connect(func(id: int, w: String) -> void: _on_fire(id, w))
	Net.reload_started.connect(func(id: int, w: String) -> void:
		if _is_me(id) and _has_gun_moves(id):
			return  # your own reload is voiced step by step from the hand moves
		var key: String = RELOADS.get(w, "reload")
		play_at_player(key if _sfx.has(key) else "reload", id, -4.0))
	Net.footstep.connect(func(id: int, surface: String) -> void: _on_step(id, surface))
	Net.jumped.connect(func(id: int) -> void: play_at_player("jump", id, -8.0))
	Net.landed.connect(func(id: int) -> void: play_at_player("land", id, -4.0))
	Net.slide_started.connect(func(id: int) -> void: play_at_player("slide", id, -4.0))
	Net.melee_swung.connect(func(id: int) -> void: play_at_player("melee", id, -2.0))
	Net.explosion.connect(func(pos: Vector3) -> void: play_at("explosion", pos, 4.0))
	Net.player_died.connect(func(id: int) -> void: play_at_player("death", id, -4.0))
	Net.player_spawned.connect(func(id: int) -> void:
		_spawn_t[id] = Time.get_ticks_msec()
		play_at_player("spawn", id, -8.0))
	Net.weapon_picked.connect(func(id: int, _w: String) -> void:
		_picked_t[id] = Time.get_ticks_msec()
		play_at_player("weapon_pickup", id, -4.0))
	Net.powerup_picked.connect(func(id: int, _k: String) -> void: play_at_player("powerup", id, -4.0))
	Net.match_started.connect(_on_match_started)
	Net.match_over.connect(_on_match_over)
	Net.kill_feed.connect(_on_feed)
	# local-player only
	Net.kill_confirmed.connect(func() -> void: play("kill_confirm", -4.0))
	Net.medal_earned.connect(_on_medal)
	Net.damage_taken.connect(func(_from: Vector3) -> void: play("damage_taken", -4.0))
	# Signals from the game-feel work; hooked only where this build has them.
	_has_countdown = _hook("countdown_tick", _on_countdown)
	_has_hit_landed = _hook("hit_landed", func(kind: String) -> void:
		var key: String = {"shield": "hit_shield", "shield_break": "shield_broken", "flesh": "hit_flesh",
			"head": "hit_head", "kill": "kill_confirm"}.get(kind, "hit_marker")
		if kind != "kill":
			play(key, -6.0))
	if not _has_hit_landed:
		Net.hit_confirmed.connect(func() -> void: play("hit_marker", -8.0))
	_hook("gun_game_changed", _on_gun_game)
	Net.kill_detail.connect(func(victim: int, how: String) -> void:
		if how == "melee":
			_beat_down[victim] = Time.get_ticks_msec())
	_hook("dry_fired", func(id: int) -> void: play_at_player("dry_fire", id, -6.0))
	_hook("shield_broken", func(id: int) -> void: play_at_player("shield_broken", id, -2.0))
	_hook("shield_recharging", func(id: int) -> void: play_at_player("shield_recharging", id, -10.0 if _is_me(id) else -14.0))
	_hook("shield_full", func(id: int) -> void:
		if _is_me(id):
			play("shield_full", -10.0))
	_hook("bullet_impact", func(pos: Vector3, surface: String) -> void:
		if surface == "sand" and _current == "antarctica":
			surface = "snow"
		var key := _pick("impact_" + surface)
		if key == "":
			key = _pick("impact_default")
		play_at(key, pos, IMPACT_DB)
		if surface == "metal" and randf() < 0.3 and _sfx.has("ricochet_0"):   # now and then a round whines off
			play_at("ricochet_%d" % (randi() % 2), pos, -12.0))


func _has_gun_moves(id: int) -> bool:
	var p := Net.player_node(id)
	return p != null and p.get("gun_moves") != null


func _hook(sig: String, f: Callable) -> bool:
	if Net.has_signal(sig):
		Net.connect(sig, f)
		return true
	return false


func _on_step(id: int, surface: String) -> void:
	_step_i = (_step_i + 1) % 4
	if surface == "default" or surface.is_empty():
		surface = str(SURFACES.get(_current, "stone"))
	var key := "step_%s_%d" % [surface, _step_i]
	if not _sfx.has(key):
		key = "footstep_%d" % _step_i
	play_at_player(key, id, -10.0 if _is_me(id) else -3.0)


# ---------------- gun game ----------------

var _gg_last := {}       # peer -> ladder step at the last sync
var _beat_down := {}     # peer you just beat down -> when (msec)


## Gun Game ladder moved (every peer). Your own step up, the last weapon, being
## knocked back, knocking someone else back, and a warning when anyone else
## reaches the last weapon.
func _on_gun_game() -> void:
	var levels: Dictionary = Net.get("gg_level") if Net.get("gg_level") != null else {}
	var last := _gg_last_step()
	var me := multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	var now := Time.get_ticks_msec()
	for id in levels:
		var lvl := int(levels[id])
		var was := int(_gg_last.get(id, 0))
		if lvl == was:
			continue
		if id == me:
			if lvl < was:
				announce("knocked_back")
			elif last > 0 and lvl == last:
				announce("final_weapon")
			else:
				announce("level_up")
		elif lvl < was and now - int(_beat_down.get(id, -100000)) < 3000:
			announce("humiliation")
			_beat_down.erase(id)
		elif last > 0 and lvl == last and lvl > was:
			announce("pan_warning")
	_gg_last = levels.duplicate()


func _gg_last_step() -> int:
	const PATH := "res://scripts/gun_game.gd"
	if not ResourceLoader.exists(PATH):
		return -1
	var gg = load(PATH)
	return int(gg.steps()) - 1 if gg and gg.has_method("steps") else -1


# ---------------- announcer ----------------

## Queues an announcer line (file name in assets/audio/announcer, no extension).
func announce(line: String) -> void:
	if not sound_on or not _sfx.has("ann_" + line):
		return
	if _ann_queue.size() >= 4:
		_ann_queue.pop_front()  # stay current: drop the oldest waiting line
	_ann_queue.append(line)
	if not _ann.playing:
		_next_line()


func _next_line() -> void:
	if _ann_queue.is_empty():
		_ducked = false
		_apply_volumes()
		return
	_ann.stream = _sfx["ann_" + _ann_queue.pop_front()]
	_ducked = true  # dip the music under the voice
	_apply_volumes()
	_ann.play()


## "Sheriff's Justice" -> "sheriffs_justice", "Bonk!" -> "bonk".
func _on_medal(medal: String) -> void:
	play("medal", -10.0)
	var key := medal.to_lower().replace("'", "").replace("!", "").strip_edges().replace(" ", "_")
	announce(key)


func _on_match_started(mode: String) -> void:
	_ann_queue.clear()
	_gg_last.clear()
	_beat_down.clear()
	# The mode's name once per match: a joiner who builds the arena and then hears the
	# match (re)start, or a dropped connection that rejoins, mustn't hear "Free for All"
	# again and again (Joe 2026-12-21).
	var now := Time.get_ticks_msec() / 1000.0
	if MODE_LINES.has(mode) and (mode != _mode_said or now - _mode_said_at > MODE_LINE_GAP):
		announce(str(MODE_LINES[mode]))
		_mode_said = mode
		_mode_said_at = now
	if not _has_countdown:
		announce("go")


func _on_countdown(n: int) -> void:
	announce(["go", "one", "two", "three"][clampi(n, 0, 3)])


func _on_match_over(winner: String) -> void:
	play("match_over", -8.0)
	_ann_queue.clear()
	announce("game_over")
	var me := multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	var my_team := Net.team_of(me)
	if winner.begins_with("It's a draw"):
		announce("draw")
	elif winner == Net.local_name or (my_team >= 0 and winner == "%s team" % Net.TEAM_NAMES[my_team]):
		announce("victory")
	elif winner != "Nobody":
		announce("defeat")


## Capture the Flag, King of the Hill and Oddball lines come through the kill feed
## ("Ana took the Red flag!", "The hill has moved!", "Ana has the ball!").
func _on_feed(text: String) -> void:
	if "hill has moved" in text:
		announce("hill_moved")
		return
	if " has the ball" in text:
		announce("ball_taken")
		return
	if "dropped the ball" in text:
		announce("ball_dropped")
		return
	if "ball has reset" in text:
		announce("ball_reset")
		return
	if not "flag" in text:
		return
	var me := multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	var my_team := Net.team_of(me)
	var flag_team := 0 if "Red flag" in text else (1 if "Blue flag" in text else -1)
	if " took the " in text:
		announce("flag_ours_taken" if flag_team == my_team else "flag_theirs_taken")
	elif " captured the " in text:
		# the capturing team is the other one
		announce("blue_scores" if flag_team == 0 else "red_scores")
	elif " dropped the " in text:
		announce("flag_dropped")
	elif " returned the " in text or "went home" in text:
		announce("flag_returned")


func _on_fire(id: int, weapon: String) -> void:
	var now := Time.get_ticks_msec()
	if now - int(_last_fire.get(id, 0)) < 45:  # minigun/flamer: cap at ~22 sounds a second
		return
	_last_fire[id] = now
	var key := "fire_" + weapon
	if not _sfx.has(key):
		key = "fire_rifle"
	play_at_player(key, id, -3.0 if _is_me(id) else 0.0)


## Menu buttons click.
func _on_node_added(n: Node) -> void:
	if n is BaseButton:
		(n as BaseButton).pressed.connect(func() -> void: play("ui_click", -10.0))
	elif n is Node3D and n.get_script() and str(n.get_script().resource_path).ends_with("/grenade.gd"):
		_on_grenade.call_deferred(n)
	elif n is Node3D and n.get_script() and str(n.get_script().resource_path).ends_with("/bits.gd"):
		_bits_nodes.append(n)
	elif n is PhysicalBoneSimulator3D and n.name == "Ragdoll":  # scripts/art/ragdoll.gd
		_ragdolls.append([n, Time.get_ticks_msec()])
	elif n is CPUParticles3D and "dur" in n and "sk" in n and "col" in n:
		_on_spurt.call_deferred(n)


## A headshot kill: the head pops and the neck spurts (scripts/art/hit_fx.gd).
func _on_spurt(p: Node3D) -> void:
	if is_instance_valid(p) and p.is_inside_tree():
		play_at("gore_pop", p.global_position, 0.0)
		play_at("neck_spurt", p.global_position, -4.0)


## Casings and blast debris: a clink, thock or clack on each of the first bounces.
func _watch_bits() -> void:
	var played := 0
	for i in range(_bits_nodes.size() - 1, -1, -1):
		var node = _bits_nodes[i]
		if not is_instance_valid(node):
			_bits_nodes.remove_at(i)
			continue
		for b in node._bits:
			var m = b[0]
			if not is_instance_valid(m) or not m.visible or b[7]:
				continue
			var id: int = m.get_instance_id()
			var vy: float = (b[1] as Vector3).y
			var last: float = _bit_vy.get(id, vy)
			_bit_vy[id] = vy
			if last < -0.5 and vy > 0.0 and played < 4:  # just bounced off the floor
				var n: int = _bit_hits.get(id, 0) + 1
				_bit_hits[id] = n
				if n > 3:
					continue
				var kind := _bit_kind(m)
				var base := -9.0 if kind == "brass" else -6.0   # brass: a few dB under (rifles drop a lot of it)
				play_at("%s_%d" % [kind, randi() % 4], m.global_position, base - 5.0 * (n - 1) + clampf(-last - 3.0, -6.0, 3.0))
				played += 1
	if _bit_vy.size() > 400:
		_bit_vy.clear()
		_bit_hits.clear()


func _bit_kind(m: MeshInstance3D) -> String:
	if m.material_override != null and m.material_override == GunFx._brass:
		return "brass"
	if m.material_override != null and m.material_override == GunFx._hull:
		return "shell"
	return "debris"


## Ragdolls: a thud when a limb or the body hits the floor hard.
func _watch_ragdolls() -> void:
	var now := Time.get_ticks_msec()
	for i in range(_ragdolls.size() - 1, -1, -1):
		var sim = _ragdolls[i][0]
		if not is_instance_valid(sim) or now - int(_ragdolls[i][1]) > 4000:
			_ragdolls.remove_at(i)
			continue
		var sid: int = sim.get_instance_id()
		for pb in sim.get_children():
			if not pb is PhysicalBone3D:
				continue
			var id: int = pb.get_instance_id()
			var v: Vector3 = pb.linear_velocity
			var last: Vector3 = _bone_v.get(id, v)
			_bone_v[id] = v
			# a sudden stop while falling = it hit something
			if last.y < -2.0 and (last - v).length() > 2.5 and now - int(_thud_t.get(sid, 0)) > 140:
				_thud_t[sid] = now
				play_at("body_thud_%d" % (randi() % 3), pb.global_position, clampf(-14.0 + last.length() * 1.5, -14.0, -2.0))
	if _ragdolls.is_empty() and not _bone_v.is_empty():
		_bone_v.clear()
		_thud_t.clear()


## Your own reload, draw and inspect moves: a sound on each keyed step
## (unlatch, slap, push, rack, pump...) as the hand does it (scripts/art/gun_moves.gd).
func _watch_gun_moves(p: Node) -> void:
	var gm = p.get("gun_moves")
	if gm == null or not ("_keys" in gm):
		return
	var keys: Array = gm._keys
	if not is_same(keys, _moves_keys):
		_moves_keys = keys
		_moves_heard = {}
	for i in gm._fired_events:
		if _moves_heard.has(i) or i >= keys.size():
			continue
		_moves_heard[i] = true
		var ev := str(keys[i][6])
		var key := "ev_%s_%s" % [ev, gm._style]
		if not _sfx.has(key):
			key = "ev_" + ev
		play(key, -4.0)


## A grenade or mine left someone's hand.
func _on_grenade(g: Node3D) -> void:
	if not is_instance_valid(g) or not g.is_inside_tree():
		return
	var kind := str(g.get("kind"))
	if kind in ["frag", "sticky"]:
		play_at_player("grenade_throw", int(g.get("thrower")), -4.0)
	elif kind in ["prox", "remote"]:
		play_at("mine_place", g.global_position, -4.0)


## Every frame: weapon swaps (everyone), and for you: sprint, breathing, jump pads, teleporters.
func _watch_players(delta: float) -> void:
	var now := Time.get_ticks_msec()
	for p in get_tree().get_nodes_in_group("players"):
		if not ("weapons" in p and "active" in p and "peer_id" in p):
			continue
		var id: int = p.peer_id
		var list: Array = p.weapons
		var w := str(list[p.active]) if p.active < list.size() else ""
		if _held.has(id) and _held[id] != w and p.alive \
				and now - int(_picked_t.get(id, 0)) > 400 and now - int(_spawn_t.get(id, 0)) > 400:
			play_at_player("weapon_swap", id, -6.0)
		_held[id] = w
		if not _is_me(id):
			continue
		_watch_gun_moves(p)
		if "launches" in p and p.launches != _my_launches:
			if p.launches > _my_launches:
				play("jump_pad" if float(p.get("_launch_t")) > 0.5 else "teleport", -4.0)
			_my_launches = p.launches
		if "sprinting" in p:
			if p.sprinting and not _was_sprinting:
				play("sprint_start", -12.0)
			_was_sprinting = p.sprinting
		if "stamina" in p:
			_breath_t -= delta
			if p.alive and float(p.stamina) < 0.6 and _breath_t <= 0.0:
				_breath_i = (_breath_i + 1) % 3
				play("breath_%d" % _breath_i, -16.0)
				_breath_t = 0.9


func _is_me(id: int) -> bool:
	return multiplayer.has_multiplayer_peer() and id == multiplayer.get_unique_id()


## Plays a sound in your ears (no position).
func play(key: String, db := 0.0) -> void:
	if not sound_on or not _sfx.has(key):
		return
	var p: AudioStreamPlayer
	if _is_cue(key):
		p = _cue2d[_nextc2]
		_nextc2 = (_nextc2 + 1) % CUE_POOL
	else:
		p = _pool2d[_next2d]
		_next2d = (_next2d + 1) % POOL
	p.stream = _sfx[key]
	p.volume_db = db
	p.pitch_scale = randf_range(0.96, 1.04)
	p.play()


## Plays a sound at a spot in the world.
func play_at(key: String, pos: Vector3, db := 0.0) -> void:
	if not sound_on or not _sfx.has(key):
		return
	var p: AudioStreamPlayer3D
	if _is_cue(key):
		p = _cue3d[_nextc3]
		_nextc3 = (_nextc3 + 1) % CUE_POOL
	else:
		p = _pool3d[_next3d]
		_next3d = (_next3d + 1) % POOL
	p.stream = _sfx[key]
	p.volume_db = db
	p.pitch_scale = randf_range(0.95, 1.05)
	p.global_position = pos
	p.play()


## Your own player's sounds play in your ears; other players' at their position.
func play_at_player(key: String, id: int, db := 0.0) -> void:
	if _is_me(id):
		play(key, db)
		return
	var n := Net.player_node(id)
	if n is Node3D:
		play_at(key, (n as Node3D).global_position, db)


# ---------------- settings (Sound screen) ----------------

func set_music_on(on: bool) -> void:
	music_on = on
	if not music_on:
		_fade_out_all()
	else:
		_current = ""  # pick the track up again
	_apply_volumes()   # the ambience comes up when the music goes, and back down with it
	_save_settings()
	settings_changed.emit()


func set_volume(which: String, v: float) -> void:
	v = clampf(v, 0.0, 1.0)
	match which:
		"music": music_volume = v
		"effects": effects_volume = v
		"announcer": announcer_volume = v
	_apply_volumes()
	_save_settings()
	settings_changed.emit()


static func _db(v: float) -> float:
	return linear_to_db(maxf(v, 0.0001))


func _apply_volumes() -> void:
	if not sound_on:
		return
	var set_db := func(bus: String, db: float) -> void:
		var i := AudioServer.get_bus_index(bus)
		if i >= 0:
			AudioServer.set_bus_volume_db(i, db)
	set_db.call("Music", MUSIC_DB + _db(music_volume) - (5.0 if _ducked else 0.0))
	set_db.call("SFX", _db(effects_volume))
	set_db.call("Ambience", AMB_DB + _db(effects_volume) + (0.0 if music_on else AMB_LIFT_NO_MUSIC))
	set_db.call("Announcer", 2.0 + _db(announcer_volume))
	set_db.call("Cues", CUES_DB + _db(effects_volume))


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_FILE) != OK:
		return
	# Music went default-off on 2026-12-21: a settings file from before then (no "music_v2"
	# key) gets the new default once; after that the player's own choice is kept.
	if cfg.has_section_key("sound", "music_v2"):
		music_on = bool(cfg.get_value("sound", "music_on", false))
	music_volume = clampf(float(cfg.get_value("sound", "music", 1.0)), 0.0, 1.0)
	effects_volume = clampf(float(cfg.get_value("sound", "effects", 1.0)), 0.0, 1.0)
	announcer_volume = clampf(float(cfg.get_value("sound", "announcer", 1.0)), 0.0, 1.0)


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("sound", "music_on", music_on)
	cfg.set_value("sound", "music_v2", true)
	cfg.set_value("sound", "music", music_volume)
	cfg.set_value("sound", "effects", effects_volume)
	cfg.set_value("sound", "announcer", announcer_volume)
	cfg.save(SETTINGS_FILE)


# ---------------- music ----------------

func _unhandled_input(event: InputEvent) -> void:
	# F8 (fixed), or the Controls screen's "Music on / off" key (N to start with).
	# On a Mac laptop F8 is the play/pause key unless fn is held, hence the second key.
	var f8: bool = event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F8
	var key: bool = InputMap.has_action("music_toggle") and event.is_action_pressed("music_toggle") and not event.is_echo()
	if f8 or key:
		set_music_on(not music_on)
		music_toggled.emit(music_on)


func _process(delta: float) -> void:
	if not sound_on:
		return
	var tl: float = Net.time_left
	if _last_time_left > 60.0 and tl <= 60.0 and tl > 0.0:
		announce("one_minute")
	elif _last_time_left > 30.0 and tl <= 30.0 and tl > 0.0:
		announce("thirty_seconds")
	_last_time_left = tl
	_watch_players(delta)
	_watch_bits()
	_watch_ragdolls()
	_check -= delta
	if _check > 0.0:
		return
	_check = 0.5
	var want := _wanted_track()
	_update_ambience(want)
	if not music_on:
		_current = want  # still track the map (footsteps, ambience)
		return
	if want != _current:
		play_music(want)


func _update_ambience(track: String) -> void:
	var amb := "" if track == "menu" else track
	if amb == _amb_track:
		return
	_amb_track = amb
	_amb.stop()
	var path := SONNISS_DIR + "amb_" + amb + ".ogg"   # the recorded bed when this build has it
	_amb.volume_db = 0.0
	if not ResourceLoader.exists(path):
		path = AMB_DIR + amb + ".ogg"
		_amb.volume_db = AMB_TARGET_LUFS - float(AMB_SYNTH_LUFS.get(amb, AMB_TARGET_LUFS))
	if amb.is_empty() or not ResourceLoader.exists(path):
		return
	var stream := load(path)
	if "loop" in stream:
		stream.loop = true
	_amb.stream = stream
	_amb.play()


## "menu" in menus, otherwise the map's id.
func _wanted_track() -> String:
	var main := get_tree().current_scene
	if main == null or not ("world" in main) or main.world == null:
		return "menu"
	if not main.world.has_node("Map"):
		return "menu"  # joiner still loading
	return str(main.map_id)


func play_music(track: String) -> void:
	_current = track
	var path := MUSIC_DIR + track + ".ogg"
	if not ResourceLoader.exists(path):
		path = MUSIC_DIR + "menu.ogg"
	var stream := load(path)
	if stream == null:
		return
	if "loop" in stream:
		stream.loop = true
	var old := _music[0] if _music[0].playing else _music[1]
	var new := _music[1] if old == _music[0] else _music[0]
	new.stream = stream
	new.volume_db = -40.0
	new.play()
	var tw := create_tween().set_parallel()
	tw.tween_property(new, "volume_db", 0.0, FADE)
	if old.playing:
		tw.tween_property(old, "volume_db", -60.0, FADE)
		tw.chain().tween_callback(old.stop)


func _fade_out_all() -> void:
	for p in _music:
		if p.playing:
			var tw := create_tween()
			tw.tween_property(p, "volume_db", -60.0, 0.5)
			tw.tween_callback(p.stop)


func _exit_tree() -> void:
	if _ann == null:
		return
	for p in [_ann, _amb] + _music + _pool2d + _cue2d:
		p.stop()
		p.stream = null
	for p in _pool3d + _cue3d:
		p.stop()
		p.stream = null
	_sfx.clear()
