## Sound by area (map upgrade round 4, Joe: "sound by area"). A map lists zones; each zone:
##   echo:   reverb on every 3D sound made inside it ("hall", "room", "tunnel", "stair", "" = none)
##   wet:    how much of that sound goes to the echo (0..1)
##   music:  dB added to the music (and the map's ambience bed) while YOU stand in the zone
##   muffle: low-pass cutoff in Hz for music and ambience while you're in the zone (0 = off)
## So walking into the tunnel, a vault or a back room makes gunfire ring and the map's
## music fall away and go dull, then come back as you step out. The first zone that holds
## a point wins, so list small zones before the big ones around them.
##
## Usage (in a map's _ready): SoundZones.add(self, [
##     {"at": Vector3(0, 1.2, 0), "size": Vector3(12, 2.4, 3.5), "echo": "tunnel", "wet": 0.6, "music": -7.0, "muffle": 1400.0}, ...])
extends Node3D

const ECHO := {
	# bus name: [room_size, damping, wet, predelay ms, hipass]
	"hall": [0.85, 0.35, 1.0, 40.0, 0.1],
	"room": [0.45, 0.6, 1.0, 15.0, 0.15],
	"tunnel": [0.7, 0.2, 1.0, 25.0, 0.05],
	"stair": [0.6, 0.3, 1.0, 20.0, 0.1],
}

var zones: Array = []
var _music_db := 0.0
var _cut := 20000.0
var _fx_ready := false


static func add(map: Node3D, list: Array) -> Node3D:
	var z: Node3D = load("res://scripts/art/sound_zones.gd").new()
	z.name = "SoundZones"
	z.zones = list
	map.add_child(z)
	return z


func _ready() -> void:
	_make_buses()
	for zd in zones:
		var echo: String = zd.get("echo", "")
		if echo == "":
			continue
		var a := Area3D.new()
		a.monitoring = false
		a.monitorable = true
		a.collision_layer = 1   # AudioStreamPlayer3D looks for reverb areas on its area_mask (1)
		a.collision_mask = 0
		a.reverb_bus_enabled = true
		a.reverb_bus_name = "Echo_" + echo
		a.reverb_bus_amount = float(zd.get("wet", 0.4))
		a.reverb_bus_uniformity = 0.3
		a.priority = 100 - zones.find(zd)   # earlier (smaller) zones win
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = zd["size"]
		cs.shape = box
		a.add_child(cs)
		add_child(a)
		a.global_position = zd["at"]


func _make_buses() -> void:
	for echo: String in ECHO:
		var bus := "Echo_" + echo
		if AudioServer.get_bus_index(bus) != -1:
			continue
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, bus)
		AudioServer.set_bus_send(i, "SFX" if AudioServer.get_bus_index("SFX") != -1 else "Master")
		var r := AudioEffectReverb.new()
		var p: Array = ECHO[echo]
		r.room_size = p[0]
		r.damping = p[1]
		r.wet = p[2]
		r.dry = 0.0
		r.predelay_msec = p[3]
		r.hipass = p[4]
		AudioServer.add_bus_effect(i, r)
	# Music and ambience get a level and a low-pass we can move (added once, at the end of
	# their chains, so the audio code's own volume and ducking stay untouched).
	for bus: String in ["Music", "Ambience"]:
		var i := AudioServer.get_bus_index(bus)
		if i == -1:
			continue
		var has := false
		for k in AudioServer.get_bus_effect_count(i):
			if AudioServer.get_bus_effect(i, k).resource_name == "zone_lp":
				has = true
		if has:
			continue
		var lp := AudioEffectLowPassFilter.new()
		lp.resource_name = "zone_lp"
		lp.cutoff_hz = 20000.0
		AudioServer.add_bus_effect(i, lp)
		var amp := AudioEffectAmplify.new()
		amp.resource_name = "zone_amp"
		AudioServer.add_bus_effect(i, amp)
	_fx_ready = true


func _process(delta: float) -> void:
	if not _fx_ready:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var p := cam.global_position
	var want_db := 0.0
	var want_cut := 20000.0
	for zd in zones:
		var half: Vector3 = zd["size"] * 0.5
		var d: Vector3 = (p - zd["at"]).abs()
		if d.x <= half.x and d.y <= half.y and d.z <= half.z:
			want_db = float(zd.get("music", 0.0))
			var m := float(zd.get("muffle", 0.0))
			want_cut = m if m > 0.0 else 20000.0
			break
	var k := clampf(delta * 2.5, 0.0, 1.0)   # about half a second to settle
	_music_db = lerpf(_music_db, want_db, k)
	_cut = exp(lerpf(log(_cut), log(want_cut), k))
	for bus: String in ["Music", "Ambience"]:
		var i := AudioServer.get_bus_index(bus)
		if i == -1:
			continue
		for e in AudioServer.get_bus_effect_count(i):
			var fx := AudioServer.get_bus_effect(i, e)
			if fx.resource_name == "zone_lp":
				(fx as AudioEffectLowPassFilter).cutoff_hz = _cut
			elif fx.resource_name == "zone_amp":
				(fx as AudioEffectAmplify).volume_db = _music_db


func _exit_tree() -> void:
	# leave the buses clean for the next map / the menu
	for bus: String in ["Music", "Ambience"]:
		var i := AudioServer.get_bus_index(bus)
		if i == -1:
			continue
		for e in AudioServer.get_bus_effect_count(i):
			var fx := AudioServer.get_bus_effect(i, e)
			if fx.resource_name == "zone_lp":
				(fx as AudioEffectLowPassFilter).cutoff_hz = 20000.0
			elif fx.resource_name == "zone_amp":
				(fx as AudioEffectAmplify).volume_db = 0.0
