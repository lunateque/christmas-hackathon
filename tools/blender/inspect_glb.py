"""Print bbox and node tree of glb files as JSON lines:
    Blender -b -P tools/blender/inspect_glb.py -- out.json a.glb [b.glb ...]"""
import bpy, sys, json, os
from mathutils import Vector
a = sys.argv[sys.argv.index("--") + 1:]
res = {}
for f in a[1:]:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=f)
    bpy.context.view_layer.update()
    mn = Vector((1e9,) * 3); mx = Vector((-1e9,) * 3)
    nodes = {}
    tris = 0
    for o in bpy.context.scene.objects:
        nodes[o.name] = dict(parent=o.parent.name if o.parent else None, type=o.type,
                             loc=[round(v, 4) for v in o.matrix_world.translation])
        if o.type == "MESH":
            tris += sum(len(p.vertices) - 2 for p in o.data.polygons)
            for v in o.data.vertices:
                w = o.matrix_world @ v.co
                mn = Vector(map(min, mn, w)); mx = Vector(map(max, mx, w))
    res[os.path.basename(f)[:-4]] = dict(min=[round(v, 3) for v in mn], max=[round(v, 3) for v in mx], tris=tris, nodes=nodes)
json.dump(res, open(a[0], "w"), indent=1)
print("WROTE", a[0])
