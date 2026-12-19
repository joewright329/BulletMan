extends SceneTree
## Dev helper: compares code-built guns with Meshy GLB takes.
## godot --path . --rendering-driver opengl3 -s tools/weapon_compare.gd -- --dir=/path/glbs --ids=rifle,shotgun --styles=real,halo,toon --out=/tmp/cmp
## Writes side.png (rows = guns, cols = current + styles) and fp_<id>_<style>.png (first-person views).

const Guns := preload("res://scripts/art/weapon_models.gd")


static func bounds(n: Node3D) -> AABB:
	var bb := AABB()
	var first := true
	for m in n.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = (m as MeshInstance3D).global_transform * (m as MeshInstance3D).get_aabb()
		bb = b if first else bb.merge(b)
		first = false
	return bb


## Loads a Meshy GLB (barrel along X, muzzle at -X) and fits it to the code-built gun's box:
## same length along Z, muzzle along -Z, same centre.
func meshy_gun(path: String, id: String) -> Node3D:
	var ref := Guns.build(id)
	root.add_child(ref)
	var rb := bounds(ref)
	ref.free()
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	doc.append_from_file(path, st)
	var s: Node3D = doc.generate_scene(st)
	var g := Node3D.new()
	var pivot := Node3D.new()
	g.add_child(pivot)
	pivot.add_child(s)
	root.add_child(g)
	pivot.rotation_degrees = Vector3(0, -90, 0)
	var mb := bounds(pivot)
	var k := rb.size.z / mb.size.z * 0.85
	pivot.scale = Vector3.ONE * k
	mb = bounds(pivot)
	pivot.position = rb.get_center() - mb.get_center()
	root.remove_child(g)
	return g


func _initialize() -> void:
	var dir := ""; var out := "/tmp/cmp"
	var ids := ["rifle", "shotgun"]; var styles := ["real", "halo", "toon"]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dir="): dir = a.substr(6)
		elif a.begins_with("--out="): out = a.substr(6)
		elif a.begins_with("--ids="): ids = Array(a.substr(6).split(","))
		elif a.begins_with("--styles="): styles = Array(a.substr(9).split(","))
	DirAccess.make_dir_recursive_absolute(out)
	await process_frame
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new(); var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("5d8fd0"); sm.sky_horizon_color = Color("c8d4dc")
	sm.ground_bottom_color = Color("8a6e4c"); sm.ground_horizon_color = Color("c8b494")
	sky.sky_material = sm; env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new(); we.environment = env; root.add_child(we)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-50, 30, 0); sun.light_energy = 1.5
	sun.shadow_enabled = true; root.add_child(sun)
	var fill := DirectionalLight3D.new(); fill.rotation_degrees = Vector3(-15, 200, 0); fill.light_energy = 0.4; root.add_child(fill)

	# --- first-person views in a real map
	root.size = Vector2i(1280, 720)
	var map: Node3D = preload("res://scripts/maps.gd").build(preload("res://scripts/maps.gd").chosen())
	root.add_child(map)
	we.free(); sun.free(); fill.free()
	for f in 10: await process_frame
	var head := Node3D.new(); root.add_child(head)
	head.look_at_from_position(Vector3(-34, 1.7, 0), Vector3(0, 3, 0))
	var cam := Camera3D.new(); cam.fov = 75; cam.near = 0.05; head.add_child(cam); cam.current = true
	var holder := Node3D.new(); holder.position = Vector3(0.22, -0.2, -0.42); head.add_child(holder)
	for id in ids:
		for st in ["current"] + styles:
			var g: Node3D = Guns.build(id) if st == "current" else meshy_gun("%s/%s_%s.glb" % [dir, id, st], id)
			holder.add_child(g); g.position = Vector3(0, -0.02, 0)
			for f in 4: await process_frame
			root.get_texture().get_image().save_png("%s/fp_%s_%s.png" % [out, id, st])
			g.free()
	head.free(); map.free()
	we = WorldEnvironment.new(); we.environment = env; root.add_child(we)
	sun = DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-50, 30, 0); sun.light_energy = 1.5; root.add_child(sun)
	fill = DirectionalLight3D.new(); fill.rotation_degrees = Vector3(-15, 200, 0); fill.light_energy = 0.4; root.add_child(fill)
	# --- side views
	var cols := 1 + styles.size()
	root.size = Vector2i(600 * cols, 380 * ids.size())
	var cam2 := Camera3D.new(); cam2.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam2.size = 0.42 * ids.size(); cam2.position = Vector3(0, 0, 3); root.add_child(cam2); cam2.current = true
	env.background_mode = Environment.BG_COLOR; env.background_color = Color("5a5248")
	var aspect := float(root.size.x) / root.size.y
	var cw := cam2.size * aspect / cols; var ch := cam2.size / ids.size()
	for r in ids.size():
		for c in cols:
			var st: String = "current" if c == 0 else styles[c - 1]
			var g: Node3D = Guns.build(ids[r]) if c == 0 else meshy_gun("%s/%s_%s.glb" % [dir, ids[r], st], ids[r])
			var w := Node3D.new(); w.add_child(g); root.add_child(w)
			w.rotation_degrees = Vector3(0, -90, 0)
			var bb := bounds(w)
			var sc := minf(cw * 0.85 / bb.size.x, ch * 0.75 / bb.size.y)
			w.scale = Vector3.ONE * sc
			bb = bounds(w)
			w.position = Vector3(-cam2.size * aspect / 2 + cw * (c + 0.5), cam2.size / 2 - ch * (r + 0.5), 0) - bb.get_center()
			var l := Label3D.new(); l.text = st; l.font_size = 48; l.pixel_size = 0.0006; l.outline_size = 10
			l.position = Vector3(-cam2.size * aspect / 2 + cw * (c + 0.5), cam2.size / 2 - ch * (r + 0.12), 1); root.add_child(l)
	for f in 6: await process_frame
	root.get_texture().get_image().save_png(out + "/side.png")
	quit()
