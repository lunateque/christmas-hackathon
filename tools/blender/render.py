"""Check renders of models: Blender -b -P tools/blender/render.py -- out.png a.glb [b.glb ...]
Each model gets a tile with two views (front three-quarter and back three-quarter), Workbench with textures,
nearest texture filtering so the chunky pixels are visible."""
import math
import os
import sys

import bpy
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:]
out, files = args[0], args[1:]
S = 384
tiles = []
for f in files:
    for view in (0, 1):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=f)
        objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
        bpy.context.view_layer.update()
        mn = Vector((1e9,) * 3)
        mx = Vector((-1e9,) * 3)
        for o in objs:
            for c in o.bound_box:
                w = o.matrix_world @ Vector(c)
                mn = Vector(map(min, mn, w))
                mx = Vector(map(max, mx, w))
        ctr = (mn + mx) / 2
        rad = max((mx - mn).length / 2, 0.01)
        sc = bpy.context.scene
        cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
        sc.collection.objects.link(cam)
        cam.data.lens = 50
        az = math.radians(-35 if view == 0 else 145)
        el = math.radians(20)
        dist = rad / math.tan(math.radians(18)) * 1.05
        cam.location = ctr + Vector((math.sin(az) * math.cos(el), -math.cos(az) * math.cos(el), math.sin(el))) * dist
        cam.rotation_euler = (ctr - cam.location).to_track_quat("-Z", "Y").to_euler()
        sc.camera = cam
        sc.render.engine = "BLENDER_WORKBENCH"
        sh = sc.display.shading
        sh.light = "STUDIO"
        sh.color_type = "TEXTURE"
        sh.show_cavity = False
        sh.background_type = "VIEWPORT"
        sh.background_color = (0.12, 0.12, 0.18)
        for m in bpy.data.materials:
            if m.use_nodes:
                for n in m.node_tree.nodes:
                    if n.type == "TEX_IMAGE":
                        n.interpolation = "Closest"
        sc.render.resolution_x = sc.render.resolution_y = S
        p = f"{out}.{len(tiles)}.png"
        sc.render.filepath = p
        bpy.ops.render.render(write_still=True)
        tiles.append(p)
        print("DIM", os.path.basename(f), "size", tuple(round(v, 2) for v in (mx - mn)), "min", tuple(round(v, 2) for v in mn))

# stitch with Blender's image API: one row per model
cols = 2
rows = len(files)
big = bpy.data.images.new("sheet", S * cols, S * rows)
import array
buf = array.array("f", [0.0] * (S * cols * S * rows * 4))
for i, p in enumerate(tiles):
    im = bpy.data.images.load(p)
    px = array.array("f", [0.0] * (S * S * 4))
    im.pixels.foreach_get(px)
    r, c = rows - 1 - i // cols, i % cols
    for y in range(S):
        dst = ((r * S + y) * S * cols + c * S) * 4
        buf[dst:dst + S * 4] = px[y * S * 4:(y + 1) * S * 4]
    os.remove(p)
big.pixels.foreach_set(buf)
big.filepath_raw = out
big.file_format = "PNG"
big.save()
print("SHEET", out)
