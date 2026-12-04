"""Заделать дыры в модели Tripo и сделать материал двусторонним.

    Blender -b -P tools/blender/fill_holes.py -- art_work/<имя>/raw.glb art_work/<имя>/raw_fixed.glb

Tripo иногда оставляет сетку незамкнутой: нет треугольной стены под крышей, щели между стенами.
В игре через такие дыры видно небо. Скрипт склеивает вершины на швах развёртки, закрывает все
дыры гранями, берёт цвет для новых граней из соседних и включает двусторонний материал.
После него, как всегда, последним шагом идёт tools/postprocess.py.
"""
import bmesh
import bpy
import sys

src, dst = sys.argv[sys.argv.index("--") + 1:][:2]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
for o in [o for o in bpy.context.scene.objects if o.type == "MESH"]:
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    old = set(bm.faces)
    holes = sum(1 for e in bm.edges if e.is_boundary)
    new = bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary], sides=0)["faces"]
    new = bmesh.ops.triangulate(bm, faces=new)["faces"] if new else []
    uv = bm.loops.layers.uv.active
    if uv:
        for f in new:
            for loop in f.loops:
                src_loop = next((l for l in loop.vert.link_loops if l.face in old), None)
                if src_loop:
                    loop[uv].uv = src_loop[uv].uv
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.to_mesh(o.data)
    bm.free()
    for m in o.data.materials:
        m.use_backface_culling = False
    print(f"RESULT {o.name}: краевых рёбер было {holes}, закрыто граней {len(new)}")
bpy.ops.export_scene.gltf(filepath=dst, export_format="GLB", export_yup=True)
