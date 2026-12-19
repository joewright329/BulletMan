"""Renders BulletMan's explosion and smoke flipbooks with Blender's smoke simulator
(Mantaflow) and Cycles, then packs the frames into one sprite sheet for Godot.

Runs on Blender as a Python module (pip install bpy) or inside Blender:
    python render_flipbook.py --kind fireball --out /tmp/fb_fireball
    python render_flipbook.py --kind smoke --out /tmp/fb_smoke
Then pack.py turns the frames into assets/fx/<kind>.png (6 x 6 frames).

kind:
  fireball - a burst of fuel that burns, rolls up and turns to soot (the blast itself)
  smoke    - a grey puff that billows and spreads (lingering smoke, dust, tinted in game)
"""
import argparse
import math
import os
import sys

import bpy

ap = argparse.ArgumentParser()
ap.add_argument("--kind", default="fireball")
ap.add_argument("--out", default="/tmp/fb")
ap.add_argument("--res", type=int, default=72)        # simulation resolution
ap.add_argument("--size", type=int, default=256)      # pixels per frame
ap.add_argument("--frames", type=int, default=36)     # frames in the sheet
ap.add_argument("--step", type=int, default=2)        # sim frames per sheet frame
ap.add_argument("--samples", type=int, default=24)
ap.add_argument("--seed", type=int, default=1)
args = ap.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:])

os.makedirs(args.out, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
fire = args.kind == "fireball"
end = 2 + args.frames * args.step
scene.frame_start = 1
scene.frame_end = end

# ---------------------------------------------------------------- domain
bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, 1.6))
domain = bpy.context.object
domain.name = "Domain"
domain.scale = (3.2, 3.2, 3.2)
mod = domain.modifiers.new("Fluid", "FLUID")
mod.fluid_type = "DOMAIN"
ds = mod.domain_settings
ds.domain_type = "GAS"
ds.resolution_max = args.res
ds.cache_directory = os.path.join(args.out, "cache")
ds.cache_type = "ALL"
ds.cache_frame_start = 1
ds.cache_frame_end = end
ds.use_adaptive_timesteps = True
ds.vorticity = 0.35 if fire else 0.25
ds.alpha = -0.2 if fire else 0.6        # smoke weight: blast smoke is light and rises
ds.beta = 1.2 if fire else 0.6          # heat lift
ds.use_dissolve_smoke = True
ds.dissolve_speed = 34 if fire else 46
ds.use_dissolve_smoke_log = True
ds.use_collision_border_front = False
ds.use_collision_border_back = False
ds.use_collision_border_right = False
ds.use_collision_border_left = False
ds.use_collision_border_top = False
ds.use_collision_border_bottom = True
if fire:
    ds.burning_rate = 0.55
    ds.flame_smoke = 1.6
    ds.flame_vorticity = 0.9
    ds.flame_max_temp = 3.0
    ds.flame_ignition = 1.3
ds.use_noise = True
ds.noise_scale = 2
ds.noise_strength = 1.4

# ---------------------------------------------------------------- flow
bpy.ops.mesh.primitive_ico_sphere_add(radius=0.38 if fire else 0.45, subdivisions=3, location=(0, 0, 0.55))
flow = bpy.context.object
flow.name = "Flow"
fm = flow.modifiers.new("Fluid", "FLUID")
fm.fluid_type = "FLOW"
fs = fm.flow_settings
fs.flow_type = "BOTH" if fire else "SMOKE"
fs.flow_behavior = "INFLOW"
fs.flow_source = "MESH"
fs.surface_distance = 0.6
fs.use_initial_velocity = True
fs.velocity_normal = 5.5 if fire else 1.6
fs.velocity_coord = (0, 0, 1.2 if fire else 0.6)
fs.temperature = 2.4 if fire else 0.6
fs.density = 1.0
if fire:
    fs.fuel_amount = 1.8
fs.smoke_color = (0.5, 0.5, 0.5)
# Turbulence in the source so the burst is uneven (texture-driven emission).
tex = bpy.data.textures.new("Lumps", "CLOUDS")
tex.noise_scale = 0.35
tex.noise_depth = 3
fs.use_texture = True
fs.noise_texture = tex
fs.texture_map_type = "AUTO"
fs.texture_size = 1.0
fs.texture_offset = args.seed * 0.37
# A short burst: the source shrinks away after a few frames.
burst = 5 if fire else 14
flow.scale = (1, 1, 1)
flow.keyframe_insert("scale", frame=1)
flow.keyframe_insert("scale", frame=burst)
flow.scale = (0.001, 0.001, 0.001)
flow.keyframe_insert("scale", frame=burst + 1)
flow.hide_render = True

# ---------------------------------------------------------------- bake
with bpy.context.temp_override(object=domain, active_object=domain, selected_objects=[domain], scene=scene):
    bpy.ops.fluid.bake_data()
    if ds.use_noise:
        bpy.ops.fluid.bake_noise()
print("baked", flush=True)

# ---------------------------------------------------------------- look
mat = bpy.data.materials.new("Volume")
mat.use_nodes = True
nt = mat.node_tree
for n in list(nt.nodes):
    nt.nodes.remove(n)
outn = nt.nodes.new("ShaderNodeOutputMaterial")
vol = nt.nodes.new("ShaderNodeVolumePrincipled")
nt.links.new(vol.outputs["Volume"], outn.inputs["Volume"])
dens_attr = nt.nodes.new("ShaderNodeAttribute")
dens_attr.attribute_name = "density"
dens_mul = nt.nodes.new("ShaderNodeMath")
dens_mul.operation = "MULTIPLY"
dens_mul.inputs[1].default_value = 9.0 if fire else 7.0
nt.links.new(dens_attr.outputs["Fac"], dens_mul.inputs[0])
nt.links.new(dens_mul.outputs[0], vol.inputs["Density"])
vol.inputs["Color"].default_value = (0.09, 0.08, 0.075, 1) if fire else (0.75, 0.75, 0.75, 1)
vol.inputs["Anisotropy"].default_value = 0.2
if fire:
    fl = nt.nodes.new("ShaderNodeAttribute")
    fl.attribute_name = "flame"
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    cr = ramp.color_ramp
    cr.elements[0].position = 0.0
    cr.elements[0].color = (0, 0, 0, 1)
    cr.elements[1].position = 1.0
    cr.elements[1].color = (1.0, 0.95, 0.75, 1)
    e = cr.elements.new(0.2)
    e.color = (0.55, 0.06, 0.0, 1)
    e = cr.elements.new(0.45)
    e.color = (1.0, 0.32, 0.02, 1)
    e = cr.elements.new(0.75)
    e.color = (1.0, 0.68, 0.18, 1)
    nt.links.new(fl.outputs["Fac"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], vol.inputs["Emission Color"])
    em = nt.nodes.new("ShaderNodeMath")
    em.operation = "MULTIPLY"
    em.inputs[1].default_value = 28.0
    nt.links.new(fl.outputs["Fac"], em.inputs[0])
    nt.links.new(em.outputs[0], vol.inputs["Emission Strength"])
domain.data.materials.append(mat)

# Light: a sun from above and the side (smoke reads as round), plus soft fill.
bpy.ops.object.light_add(type="SUN", rotation=(math.radians(40), math.radians(-35), 0))
bpy.context.object.data.energy = 3.5
world = bpy.data.worlds.new("W")
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.55, 0.6, 0.7, 1)
world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.6

bpy.ops.object.camera_add(location=(0, -12, 1.6), rotation=(math.radians(90), 0, 0))
cam = bpy.context.object
cam.data.type = "ORTHO"
cam.data.ortho_scale = 3.3
scene.camera = cam

scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = args.samples
scene.cycles.use_denoising = True
scene.cycles.volume_bounces = 1
scene.cycles.volume_step_rate = 1.0
scene.render.film_transparent = True
scene.render.resolution_x = args.size
scene.render.resolution_y = args.size
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGBA"
scene.view_settings.view_transform = "Standard"
scene.view_settings.look = "None"

for i in range(args.frames):
    f = 2 + i * args.step
    scene.frame_set(f)
    scene.render.filepath = os.path.join(args.out, "f%03d.png" % i)
    bpy.ops.render.render(write_still=True)
    print("frame", i, flush=True)
print("done", flush=True)
