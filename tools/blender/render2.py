"""Look-dev renders of models: Blender -b -P tools/blender/render2.py -- out.png [--fp] a.glb [b.glb ...]
Per model one row: close-up 3/4 front, 3/4 back, and a 'game distance' tile (rendered small, scaled up nearest).
EEVEE, warm lantern key + cold moon fill like the concept arts. --fp: first-person camera at the origin (viewmodels)."""
import math, os, sys, array
import bpy
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:]
out = args[0]
fp = "--fp" in args
cull = "--cull" in args
args = [a for a in args if a != "--cull"]
shots = None
if "--shots" in args:
    i = args.index("--shots")
    shots = [[float(v) for v in t.split(",")] for t in args[i + 1].split(";")]
    del args[i:i + 2]
files = [a for a in args[1:] if a != "--fp"]
S = 400


def scene_for(f):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=f)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.view_settings.view_transform = "Standard"
    w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
    bg = w.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.05, 0.05, 0.1, 1); bg.inputs["Strength"].default_value = 1.0
    for nm, col, en, rot in (("key", (1.0, 0.78, 0.5), 3.0, (50, 0, -40)), ("fill", (0.45, 0.5, 1.0), 1.0, (60, 0, 140))):
        l = bpy.data.objects.new(nm, bpy.data.lights.new(nm, "SUN"))
        l.data.energy = en; l.data.color = col; l.data.angle = math.radians(3)
        l.rotation_euler = tuple(math.radians(v) for v in rot)
        sc.collection.objects.link(l)
    for m in bpy.data.materials:
        m.use_backface_culling = cull
        if m.use_nodes:
            for n in m.node_tree.nodes:
                if n.type == "TEX_IMAGE":
                    n.interpolation = "Closest"
    objs = [o for o in sc.objects if o.type == "MESH"]
    mn = Vector((1e9,) * 3); mx = Vector((-1e9,) * 3)
    for o in objs:
        for v in o.data.vertices:
            p = o.matrix_world @ v.co
            mn = Vector(map(min, mn, p)); mx = Vector(map(max, mx, p))
    return sc, (mn + mx) / 2, max((mx - mn).length / 2, 0.01)


def shot(sc, path, ctr, rad, az, el, res, zoom=1.0, fpcam=False):
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam)
    cam.data.clip_start = 0.01
    if fpcam:
        cam.data.sensor_fit = "VERTICAL"; cam.data.angle_y = math.radians(75)
        cam.rotation_euler = (math.pi / 2, 0, 0)
        sc.render.resolution_x, sc.render.resolution_y = int(res * 16 / 9), res
    else:
        cam.data.lens = 50
        dist = rad / math.tan(math.radians(18)) * 1.05 / zoom
        a, e = math.radians(az), math.radians(el)
        cam.location = ctr + Vector((math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e))) * dist
        cam.rotation_euler = (ctr - cam.location).to_track_quat("-Z", "Y").to_euler()
        sc.render.resolution_x = sc.render.resolution_y = res
    sc.camera = cam
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam)


tiles = []
for f in files:
    sc, ctr, rad = scene_for(f)
    base = f"{out}.{len(tiles)}"
    if shots:
        row = []
        for k, sh in enumerate(shots):
            cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam)
            cam.data.lens = 24; cam.data.clip_start = 0.02
            cam.location = Vector(sh[:3])
            cam.rotation_euler = (Vector(sh[3:6]) - cam.location).to_track_quat("-Z", "Y").to_euler()
            sc.camera = cam; sc.render.resolution_x, sc.render.resolution_y = 640, 400
            sc.render.filepath = f"{base}s{k}.png"; bpy.ops.render.render(write_still=True)
            bpy.data.objects.remove(cam)
            row.append((f"{base}s{k}.png", 1))
            if len(row) == 2:
                tiles.append(row); row = []
        if row:
            tiles.append(row)
        continue
    if fp:
        shot(sc, base + "a.png", ctr, rad, 0, 0, 360, fpcam=True)
        tiles.append([(base + "a.png", 1)])
        continue
    shot(sc, base + "a.png", ctr, rad, -35, 22, S)
    shot(sc, base + "b.png", ctr, rad, 145, 22, S)
    shot(sc, base + "c.png", ctr, rad, -20, 12, S // 4)
    tiles.append([(base + "a.png", 1), (base + "b.png", 1), (base + "c.png", 4)])

# stitch rows
rows = []
for row in tiles:
    ims = []
    for p, up in row:
        im = bpy.data.images.load(p)
        ims.append((im, up))
    rows.append(ims)
W = max(sum(im.size[0] * up for im, up in r) for r in rows)
H = sum(max(im.size[1] * up for im, up in r) for r in rows)
buf = array.array("f", [0.0] * (W * H * 4))
y0 = H
for r in rows:
    rh = max(im.size[1] * up for im, up in r)
    y0 -= rh
    x0 = 0
    for im, up in r:
        w, h = im.size
        px = array.array("f", [0.0] * (w * h * 4)); im.pixels.foreach_get(px)
        for y in range(h * up):
            sy = y // up
            line = px[sy * w * 4:(sy + 1) * w * 4]
            if up > 1:
                line2 = array.array("f")
                for x in range(w):
                    line2.extend(line[x * 4:x * 4 + 4] * up)
                line = line2
            d = ((y0 + y) * W + x0) * 4
            buf[d:d + len(line)] = line
        x0 += w * up
big = bpy.data.images.new("sheet", W, H)
big.pixels.foreach_set(buf)
big.filepath_raw = out; big.file_format = "PNG"; big.save()
for r in tiles:
    for p, _ in r:
        os.remove(p)
print("SHEET", out)
