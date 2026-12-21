extends RefCounted
## Start-of-match warm-up (Joe 2026-12-20: "a lot of lag when loading the start").
## The first time Godot draws a material it has to build that shader for the
## graphics card, which stalls a frame or several. Without this, that happened in
## the first seconds of play (and again at the first explosion, blood, muzzle flash).
## So, while the loading screen is still up, we turn the camera all the way round
## (every part of the arena gets drawn once) and set off one of each effect just in
## front of it, out of sight under the loading screen, then clear them away.
## Sound effects are muted meanwhile.

const ExplosionFx := preload("res://scripts/art/explosion_fx.gd")
const HitFx := preload("res://scripts/art/hit_fx.gd")
const GunFx := preload("res://scripts/art/gun_fx.gd")
const Guns := preload("res://scripts/art/weapon_models.gd")
const STEPS := 8   # camera turns in this many steps (45 degrees each)
const FX_GUNS := ["rifle", "shotgun", "sniper", "pistol", "minigun", "rocket", "flamer", "railgun"]


static func run(p: Node3D, world: Node3D) -> void:
	if p == null or not is_instance_valid(p) or DisplayServer.get_name() == "headless":
		return
	var tree := p.get_tree()
	var sfx := AudioServer.get_bus_index("SFX")
	var was_muted := sfx >= 0 and AudioServer.is_bus_mute(sfx)
	var cues := AudioServer.get_bus_index("Cues")   # grenade/shield/hit cues have their own bus
	var cues_muted := cues >= 0 and AudioServer.is_bus_mute(cues)
	if sfx >= 0:
		AudioServer.set_bus_mute(sfx, true)
	if cues >= 0:
		AudioServer.set_bus_mute(cues, true)
	var kit := Node3D.new()
	kit.name = "Warmup"
	world.add_child(kit)
	var yaw0 := p.rotation.y
	var cam: Camera3D = p.get("camera")
	for i in STEPS:
		if not is_instance_valid(p) or not is_instance_valid(kit):
			break
		p.rotation.y = yaw0 + TAU * i / STEPS
		await tree.process_frame
		if i == 1 and cam:
			_effects(kit, cam)
		await tree.process_frame
	if is_instance_valid(p):
		p.rotation.y = yaw0
	await tree.process_frame
	if is_instance_valid(kit):
		kit.queue_free()
	if sfx >= 0 and not was_muted:
		AudioServer.set_bus_mute(sfx, false)
	if cues >= 0 and not cues_muted:
		AudioServer.set_bus_mute(cues, false)


## One of each effect 2.5 m in front of the camera, so their shaders get built now.
static func _effects(kit: Node3D, cam: Camera3D) -> void:
	var fwd := -cam.global_transform.basis.z
	var at := cam.global_position + fwd * 2.5
	ExplosionFx.play(kit, at + fwd * 3.0, 3.0)
	HitFx.blood(kit, at, fwd, 1.5)
	HitFx.impact(kit, at, -fwd)
	for i in FX_GUNS.size():
		var g: Node3D = Guns.build(FX_GUNS[i])
		kit.add_child(g)
		g.global_position = at + cam.global_transform.basis.x * (i - FX_GUNS.size() / 2.0) * 0.4
		var m := g.get_node_or_null("Muzzle") as Node3D
		GunFx.muzzle(m if m else g, Vector3.ZERO, FX_GUNS[i])
		GunFx.eject(g, FX_GUNS[i])
