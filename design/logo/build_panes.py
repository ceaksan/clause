import math
import sys
from pathlib import Path

import bpy

OUT = Path(sys.argv[sys.argv.index("--") + 1]).expanduser()
OUT.mkdir(parents=True, exist_ok=True)
S = 0.01


def lin(hex_):
    out = []
    for i in (1, 3, 5):
        c = int(hex_[i : i + 2], 16) / 255
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return (*out, 1.0)


def material(name, hex_, rough=0.45, coat=0.0, glass=0.0, glow=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = lin(hex_)
    p.inputs["Roughness"].default_value = rough
    if "Coat Weight" in p.inputs:
        p.inputs["Coat Weight"].default_value = coat
    if glass:
        p.inputs["Transmission Weight"].default_value = glass
        p.inputs["IOR"].default_value = 1.45
        p.inputs["Specular IOR Level"].default_value = 0.1
    if glow:
        p.inputs["Emission Color"].default_value = lin(hex_)
        p.inputs["Emission Strength"].default_value = glow
    return m


def rounded_rect(name, x, y, w, h, r, z, depth, mat, bevel=0.012):
    seg = 16
    cx = [
        (x + r, y + r, 180),
        (x + w - r, y + r, 270),
        (x + w - r, y + h - r, 0),
        (x + r, y + h - r, 90),
    ]
    pts = []
    for ox, oy, start in cx:
        for i in range(seg + 1):
            a = math.radians(start + 90 * i / seg)
            pts.append(((ox + r * math.cos(a)) * S, -(oy + r * math.sin(a)) * S))
    verts = [(px, py, z) for px, py in pts]
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], [list(range(len(verts)))[::-1]])
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    sol = ob.modifiers.new("solid", "SOLIDIFY")
    sol.thickness = depth
    sol.offset = 1
    bev = ob.modifiers.new("bevel", "BEVEL")
    bev.width = bevel
    bev.segments = 4
    bev.limit_method = "ANGLE"
    ob.data.materials.append(mat)
    for poly in me.polygons:
        poly.use_smooth = True
    return ob


bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

bg = material("bg", "#1A1A1A", 1.0, 0.0)
col = material("col", "#1F1F1F", 0.6)
line = material("line", "#4A4A4A", 0.6)
amber = material("amber", "#FABF24", 0.08, 0.0, glass=1.0, glow=0.15)
inset = material("inset", "#644F19", 0.5)

rounded_rect("bg", 100, 100, 824, 824, 185, 0.0, 0.6, bg, 0.06)
top = 0.6
for x in (240, 544):
    rounded_rect(f"col{x}", x, 250, 240, 524, 36, top, 0.12, col, 0.02)
    for yy, w in ((300, 150), (345, 110), (640, 160), (685, 120)):
        rounded_rect(f"l{x}{yy}", x + 40, yy, w, 18, 9, top + 0.12, 0.03, line, 0.008)
rounded_rect("card", 300, 450, 424, 124, 30, top + 0.45, 0.12, amber, 0.04)
rounded_rect("cardline", 350, 500, 250, 24, 12, top + 0.57, 0.015, inset, 0.005)

world = bpy.data.worlds.new("w")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (
    0.05,
    0.05,
    0.055,
    1,
)
world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.6
scene.world = world

key = bpy.data.lights.new("key", "SUN")
key.energy = 2.0
key.angle = 0.35
kob = bpy.data.objects.new("key", key)
kob.location = (2.5, 4.5, 12)
kob.rotation_euler = (math.radians(-18), math.radians(-6), 0)
bpy.context.collection.objects.link(kob)
rim = bpy.data.lights.new("rim", "AREA")
rim.energy = 250
rim.size = 6
rob = bpy.data.objects.new("rim", rim)
rob.location = (-6, -8, 6)
rob.rotation_euler = (math.radians(55), 0, math.radians(-35))
bpy.context.collection.objects.link(rob)

cam_data = bpy.data.cameras.new("cam")
cam_data.type = "ORTHO"
cam = bpy.data.objects.new("cam", cam_data)
bpy.context.collection.objects.link(cam)
scene.camera = cam

scene.render.engine = "CYCLES"
scene.cycles.samples = 256
scene.cycles.use_denoising = True
try:
    prefs = bpy.context.preferences.addons["cycles"].preferences
    prefs.compute_device_type = "METAL"
    prefs.get_devices()
    for d in prefs.devices:
        d.use = True
    scene.cycles.device = "GPU"
except Exception as e:
    print("GPU unavailable, CPU render:", e)
scene.render.film_transparent = True
scene.render.resolution_x = scene.render.resolution_y = 1024
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGBA"
scene.view_settings.view_transform = "Standard"

center = (5.12, -5.12)
for view, tilt, scale in (("front", 0, 10.6), ("tilt", 28, 11.4)):
    t = math.radians(tilt)
    dist = 20
    cam.location = (center[0], center[1] - dist * math.sin(t), dist * math.cos(t))
    cam.rotation_euler = (t, 0, 0)
    cam_data.ortho_scale = scale
    scene.render.filepath = str(OUT / f"panes-v7-{view}.png")
    bpy.ops.render.render(write_still=True)
    print("wrote", scene.render.filepath)

bpy.ops.wm.save_as_mainfile(filepath=str(OUT / "panes-v7.blend"))
