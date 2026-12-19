extends Node
## Autoload "Voice": built-in voice chat over the game's own connection.
##
## Joe's rules (Dec 2026): no push-to-talk. The mic is simply ON or OFF (open mic
## while on), flipped with a key (Keybinds "voice_mic", default M) or the Voice
## chat screen. In team modes you hear your own team; in free for all and in the
## lobby, everyone hears everyone. You can mute any player (remembered by name).
##
## How it works: the mic plays into a muted "VoiceMic" bus with a capture effect.
## We take that sound, make it mono 16 kHz, run a noise gate over each 20 ms
## (so an open mic sends nothing while you're quiet), pack it with
## voice_codec.gd (ADPCM) and send it to the host. The host passes it on to
## whoever should hear it (teammates, or everyone). Each talker plays through
## their own generator on the "Voice" bus.
##
## The mic only opens when you're online with at least one other person, so
## playing solo never asks for microphone permission.
## Test: VOICE_TEST_TONE=1 replaces the mic with a test tone (headless runs);
## VOICE_RECORD=path.wav saves what this computer hears.

signal talking_changed(id: int, talking: bool)   # someone started or stopped talking (you too)
signal mic_changed(on: bool)                     # you flipped your mic
signal mutes_changed

const Codec := preload("res://scripts/voice_codec.gd")
const FILE := "user://voice.cfg"
const TALK_HOLD := 0.35         # a talker shows as talking this long after their last packet
const GATE_HOLD := 15           # frames (300 ms) the gate stays open after speech
const START_BUFFER := 960       # 60 ms buffered before a talker starts playing
const MAX_BUFFER := 6400        # 400 ms: beyond this, drop the oldest (keeps delay low)
const MAX_PACKET := 2048
## Background noise filter: how loud (dBFS, per 20 ms) you must be to send.
const GATE_LEVELS := {"low": -52.0, "medium": -44.0, "high": -36.0}

var mic_on := true
var voice_volume := 1.0         # how loud other people are (0 to 2)
var mic_gain := 1.0             # boost for a quiet mic (0.5 to 3)
var gate := "medium"
var muted_names: Dictionary = {}  # name -> true
var enabled := true             # false for playtest bots and plain headless runs (see _process)
var _forced := false            # VOICE_TEST / VOICE_TEST_TONE: on even for bots and headless
var _sent := 0
var _heard := 0

var mic_level := -90.0          # dBFS of your mic just now (the Voice screen's meter)
var sending := false            # your gate is open and you're being heard

var _mic_player: AudioStreamPlayer
var _capture: AudioEffectCapture
var _mic_bus := -1
var _voice_bus := -1
var _test_tone := false
var _tone_phase := 0.0
var _resample_pos := 0.0
var _src_prev := 0.0
var _src_prev2 := 0.0
var _hp_x := 0.0
var _hp_y := 0.0
var _pcm := PackedFloat32Array()   # 16 kHz samples waiting to be framed
var _out := PackedFloat32Array()   # gated frames waiting to fill a packet
var _prev_frame := PackedFloat32Array()  # pre-roll: the frame before the gate opened
var _hold := 0
var _floor := -70.0             # running noise floor estimate (dBFS)
var _enc_state := {}
var _talkers: Dictionary = {}   # peer id -> {player, playback, buf, started, heard}
var _talking: Dictionary = {}   # peer id -> bool, as last announced
var _recorder: AudioEffectRecord


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load()
	_test_tone = OS.has_environment("VOICE_TEST_TONE")
	_forced = _test_tone or OS.has_environment("VOICE_TEST")
	_mic_bus = _make_bus("VoiceMic", 0.0, true)
	_capture = AudioEffectCapture.new()
	_capture.buffer_length = 0.5
	AudioServer.add_bus_effect(_mic_bus, _capture)
	_voice_bus = _make_bus("Voice", 0.0, false)
	_apply_volume()
	if OS.has_environment("VOICE_RECORD"):
		_recorder = AudioEffectRecord.new()
		AudioServer.add_bus_effect(_voice_bus, _recorder)
		_recorder.set_recording_active(true)
	_mic_player = AudioStreamPlayer.new()
	_mic_player.bus = "VoiceMic"
	add_child(_mic_player)
	multiplayer.peer_disconnected.connect(_drop_talker)
	multiplayer.server_disconnected.connect(_drop_all)


func _exit_tree() -> void:
	if _forced:
		print("VOICE %s sent=%d heard=%d" % [Net.local_name, _sent, _heard])
	if _recorder and _recorder.is_recording_active():
		var wav := _recorder.get_recording()
		_recorder.set_recording_active(false)
		if wav:
			wav.save_to_wav(OS.get_environment("VOICE_RECORD"))


# ------------------------------------------------------------------ settings

func set_mic(on: bool) -> void:
	if on == mic_on:
		return
	mic_on = on
	_save()
	mic_changed.emit(on)


func toggle_mic() -> void:
	set_mic(not mic_on)


func set_voice_volume(v: float) -> void:
	voice_volume = clampf(v, 0.0, 2.0)
	_apply_volume()
	_save()


func set_mic_gain(v: float) -> void:
	mic_gain = clampf(v, 0.5, 3.0)
	_save()


func set_gate(level: String) -> void:
	if GATE_LEVELS.has(level):
		gate = level
		_save()


func is_muted(id: int) -> bool:
	return muted_names.has(Net.name_of(id))


func set_muted(id: int, on: bool) -> void:
	var n := Net.name_of(id)
	if on:
		muted_names[n] = true
	else:
		muted_names.erase(n)
	if on and _talkers.has(id):
		_talkers[id]["buf"] = PackedVector2Array()
	_save()
	mutes_changed.emit()


## Is this player talking right now (you: your mic is sending)?
func is_talking(id: int) -> bool:
	return bool(_talking.get(id, false))


## Other people in the game you could talk to (not bots).
func others_online() -> Array:
	if not _online():
		return []
	var me := multiplayer.get_unique_id()
	return Net.player_names.keys().filter(func(i) -> bool: return int(i) > 0 and int(i) != me)


## Who hears you now, as a few words for the HUD and the Voice screen.
func audience_text() -> String:
	if _in_match() and Net.is_team_mode():
		return "YOUR TEAM"
	return "EVERYONE"


func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(FILE) != OK:
		return
	mic_on = bool(cfg.get_value("voice", "mic_on", true))
	voice_volume = clampf(float(cfg.get_value("voice", "volume", 1.0)), 0.0, 2.0)
	mic_gain = clampf(float(cfg.get_value("voice", "mic_gain", 1.0)), 0.5, 3.0)
	gate = str(cfg.get_value("voice", "gate", "medium"))
	if not GATE_LEVELS.has(gate):
		gate = "medium"
	for n in cfg.get_value("voice", "muted", []):
		muted_names[str(n)] = true


func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("voice", "mic_on", mic_on)
	cfg.set_value("voice", "volume", voice_volume)
	cfg.set_value("voice", "mic_gain", mic_gain)
	cfg.set_value("voice", "gate", gate)
	cfg.set_value("voice", "muted", muted_names.keys())
	cfg.save(FILE)


func _apply_volume() -> void:
	AudioServer.set_bus_volume_db(_voice_bus, linear_to_db(maxf(voice_volume, 0.0001)) + 3.0)


func _make_bus(bus_name: String, db: float, mute: bool) -> int:
	var i := AudioServer.get_bus_index(bus_name)
	if i == -1:
		AudioServer.add_bus()
		i = AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, bus_name)
	AudioServer.set_bus_volume_db(i, db)
	AudioServer.set_bus_send(i, "Master")
	AudioServer.set_bus_mute(i, mute)
	return i


# ------------------------------------------------------------------ input

func _unhandled_input(event: InputEvent) -> void:
	if enabled and InputMap.has_action("voice_mic") and event.is_action_pressed("voice_mic") and not event.is_echo():
		toggle_mic()
		get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ main loop

func _process(delta: float) -> void:
	enabled = _forced or (not Net.bot and DisplayServer.get_name() != "headless")
	if not enabled:
		return
	var want := mic_on and not others_online().is_empty()
	if want and not _mic_player.playing:
		_start_mic()
	elif not want and _mic_player.playing:
		_stop_mic()
	if _mic_player.playing:
		_read_mic()
	_pump_talkers(delta)
	_update_talking()


func _start_mic() -> void:
	if _test_tone:
		var gen := AudioStreamGenerator.new()
		gen.mix_rate = AudioServer.get_mix_rate()
		gen.buffer_length = 0.2
		_mic_player.stream = gen
	else:
		_mic_player.stream = AudioStreamMicrophone.new()
	_mic_player.play()
	_capture.clear_buffer()
	_pcm.clear()
	_out.clear()
	_hold = 0
	_enc_state = {}


func _stop_mic() -> void:
	_mic_player.stop()
	_mic_player.stream = null  # lets go of the microphone (the Mac's orange dot goes away)
	sending = false
	mic_level = -90.0


## Mic sound -> mono 16 kHz -> 20 ms frames -> noise gate -> packets.
func _read_mic() -> void:
	if _test_tone:
		_feed_test_tone()
	var n := _capture.get_frames_available()
	if n <= 0:
		return
	var buf := _capture.get_buffer(n)
	var step := AudioServer.get_mix_rate() / float(Codec.RATE)
	# Downsample: a short box filter (no aliasing hiss) with linear steps.
	var pos := _resample_pos
	var i := 0
	while i < buf.size():
		var x: float = (buf[i].x + buf[i].y) * 0.5
		# DC / rumble blocker.
		var y := x - _hp_x + 0.995 * _hp_y
		_hp_x = x
		_hp_y = y
		var s := (y + _src_prev + _src_prev2) / 3.0
		_src_prev2 = _src_prev
		_src_prev = y
		pos -= 1.0
		if pos <= 0.0:
			_pcm.append(clampf(s * mic_gain, -1.0, 1.0))
			pos += step
		i += 1
	_resample_pos = pos
	while _pcm.size() >= Codec.FRAME:
		var frame := _pcm.slice(0, Codec.FRAME)
		_pcm = _pcm.slice(Codec.FRAME)
		_gate_frame(frame)


func _gate_frame(frame: PackedFloat32Array) -> void:
	var sum := 0.0
	for s in frame:
		sum += s * s
	var db := linear_to_db(maxf(sqrt(sum / frame.size()), 0.00001))
	mic_level = db
	# Noise floor: falls quickly to quiet levels, creeps up slowly, so a steady
	# fan or hum raises the bar but speech doesn't.
	if db < _floor:
		_floor = lerpf(_floor, db, 0.3)
	else:
		_floor = minf(_floor + 0.04, -20.0)
	var open_at := maxf(float(GATE_LEVELS[gate]), _floor + 10.0)
	if db >= open_at:
		if _hold <= 0 and _prev_frame.size() == Codec.FRAME:
			_out.append_array(_prev_frame)  # pre-roll, so the first syllable isn't clipped
		_hold = GATE_HOLD
	var was := sending
	if _hold > 0:
		_hold -= 1
		_out.append_array(frame)
		sending = true
		while _out.size() >= Codec.FRAME * Codec.PACKET_FRAMES:
			_send(Codec.encode(_out.slice(0, Codec.FRAME * Codec.PACKET_FRAMES), _enc_state))
			_out = _out.slice(Codec.FRAME * Codec.PACKET_FRAMES)
	else:
		if _out.size() > 0:  # finish the last half packet
			_send(Codec.encode(_out, _enc_state))
			_out.clear()
		sending = false
	_prev_frame = frame
	if was != sending:
		_set_talking(multiplayer.get_unique_id(), sending)


func _feed_test_tone() -> void:
	var pb := _mic_player.get_stream_playback() as AudioStreamGeneratorPlayback
	if pb == null:
		return
	var rate := AudioServer.get_mix_rate()
	var n := pb.get_frames_available()
	var frames := PackedVector2Array()
	frames.resize(n)
	for k in n:
		# A 440 Hz tone, on for a second, off for a second (exercises the gate).
		var t := _tone_phase / rate
		var on := fmod(t, 2.0) < 1.0
		var v := sin(TAU * 440.0 * t) * 0.3 if on else 0.0
		frames[k] = Vector2(v, v)
		_tone_phase += 1.0
	pb.push_buffer(frames)


# ------------------------------------------------------------------ network

func _send(packet: PackedByteArray) -> void:
	if not _online():
		return
	_sent += 1
	if multiplayer.is_server():
		_route(1, packet)
	else:
		_voice_up.rpc_id(1, packet)


## Talker -> host. Unreliable on its own channel, so voice never holds up the game.
@rpc("any_peer", "call_remote", "unreliable_ordered", 3)
func _voice_up(packet: PackedByteArray) -> void:
	if not multiplayer.is_server() or packet.size() > MAX_PACKET:
		return
	var from := multiplayer.get_remote_sender_id()
	if Net.player_names.has(from):
		_route(from, packet)


## Host: pass a talker's packet to everyone who should hear it.
func _route(from: int, packet: PackedByteArray) -> void:
	for id in Net.player_names.keys():
		if int(id) <= 0 or id == from or not can_hear(from, id):
			continue
		if id == 1:
			_hear(from, packet)
		else:
			_voice_down.rpc_id(id, from, packet)


## Host -> listener.
@rpc("authority", "call_remote", "unreliable_ordered", 3)
func _voice_down(from: int, packet: PackedByteArray) -> void:
	if packet.size() <= MAX_PACKET:
		_hear(from, packet)


## Team modes during a match: your team only. Otherwise (free for all, lobby): everyone.
func can_hear(talker: int, listener: int) -> bool:
	if _in_match() and Net.is_team_mode():
		return Net.same_team(talker, listener)
	return true


func _in_match() -> bool:
	var main := get_tree().current_scene
	var lobby := main.get_node_or_null("Lobby") if main else null
	if lobby and lobby.get("phase") != null and multiplayer.is_server():
		return str(lobby.phase) == "match"
	return main != null and main.get("world") != null and is_instance_valid(main.world) and main.world.has_node("Map")


func _online() -> bool:
	var p := multiplayer.multiplayer_peer
	return p != null and not p is OfflineMultiplayerPeer \
		and p.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


# ------------------------------------------------------------------ playback

func _hear(from: int, packet: PackedByteArray) -> void:
	if not enabled or is_muted(from):
		return
	_heard += 1
	var t: Dictionary = _talkers.get(from, {})
	if t.is_empty():
		var p := AudioStreamPlayer.new()
		var gen := AudioStreamGenerator.new()
		gen.mix_rate = Codec.RATE
		gen.buffer_length = 0.25
		p.stream = gen
		p.bus = "Voice"
		add_child(p)
		p.play()
		t = {"player": p, "playback": p.get_stream_playback(), "buf": PackedVector2Array(), "started": false, "heard": 0.0}
		_talkers[from] = t
	var buf: PackedVector2Array = t["buf"]
	buf.append_array(Codec.decode(packet))
	if buf.size() > MAX_BUFFER:
		buf = buf.slice(buf.size() - START_BUFFER)
	t["buf"] = buf
	t["heard"] = TALK_HOLD
	if not is_talking(from):
		_set_talking(from, true)


func _pump_talkers(delta: float) -> void:
	for id in _talkers.keys():
		var t: Dictionary = _talkers[id]
		t["heard"] = float(t["heard"]) - delta
		var buf: PackedVector2Array = t["buf"]
		if not t["started"]:
			if buf.size() >= START_BUFFER or (t["heard"] <= TALK_HOLD - 0.15 and buf.size() > 0):
				t["started"] = true
			else:
				continue
		var pb: AudioStreamGeneratorPlayback = t["playback"]
		var n := mini(pb.get_frames_available(), buf.size())
		if n > 0:
			pb.push_buffer(buf.slice(0, n))
			t["buf"] = buf.slice(n)
		if (t["buf"] as PackedVector2Array).is_empty():
			t["started"] = false  # ran dry: build up a little again before playing on


func _update_talking() -> void:
	for id in _talking.keys():
		if id == multiplayer.get_unique_id() or not _talking[id]:
			continue
		var t: Dictionary = _talkers.get(id, {})
		if t.is_empty() or float(t["heard"]) <= 0.0:
			_set_talking(id, false)
	if not _mic_player.playing and is_talking(multiplayer.get_unique_id()):
		_set_talking(multiplayer.get_unique_id(), false)


func _set_talking(id: int, on: bool) -> void:
	if bool(_talking.get(id, false)) == on:
		return
	_talking[id] = on
	talking_changed.emit(id, on)


func _drop_talker(id: int) -> void:
	if _talkers.has(id):
		(_talkers[id]["player"] as Node).queue_free()
		_talkers.erase(id)
	_set_talking(id, false)


func _drop_all() -> void:
	for id in _talkers.keys():
		_drop_talker(id)
	for id in _talking.keys():
		_set_talking(id, false)
