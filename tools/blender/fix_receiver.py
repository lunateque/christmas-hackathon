"""Hand fix for the Tripo snow receiver: cut off its built-in conveyor (we use our own scrolling belt).
Blender -b -P tools/blender/fix_receiver.py  -> overwrites art_work/snow_receiver/raw.glb (keeps raw_tripo.glb)."""
import os, shutil, bmesh, bpy
from mathutils import Vector
W = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))), "art_work", "snow_receiver")
src = os.path.join(W, "raw_tripo.glb")
if not os.path.exists(src):
    shutil.copy(os.path.join(W, "raw.glb"), src)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
CUT = 0.0
for o in [o for o in bpy.context.scene.objects if o.type == "MESH"]:
    bm = bmesh.new(); bm.from_mesh(o.data)
    mw = o.matrix_world; inv = mw.inverted()
    # plane in local coords
    co = inv @ Vector((CUT, 0, 0)); no = (inv.to_3x3() @ Vector((1, 0, 0))).normalized()
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=co, plane_no=no, clear_outer=True)
    cut = [mw @ v.co for v in bm.verts if abs((mw @ v.co).x - CUT) < 1e-3 and (mw @ v.co).z < -0.15]
    if cut:
        print("CUT low verts y range", min(c.y for c in cut), max(c.y for c in cut), "z range", min(c.z for c in cut), max(c.z for c in cut))
    bm.to_mesh(o.data); bm.free()
mn = Vector((1e9,)*3); mx = Vector((-1e9,)*3)
for o in bpy.context.scene.objects:
    if o.type == "MESH":
        for v in o.data.vertices:
            w = o.matrix_world @ v.co; mn = Vector(map(min, mn, w)); mx = Vector(map(max, mx, w))
print("BOUNDS", tuple(mn), tuple(mx))
bpy.ops.export_scene.gltf(filepath=os.path.join(W, "raw.glb"), export_format="GLB")
