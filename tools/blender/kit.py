"""Small modelling kit for Blender -b scripts: textured boxes/cylinders with world-scaled box UVs,
materials from art_work textures or palette colours, glTF export, quick renders.
Blender is Z-up; Godot/glTF is Y-up: Blender +Y becomes Godot -Z (forward)."""
import math
import os

import bmesh
import bpy
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
WORK = os.path.join(ROOT, "art_work")

PAL = {}
for line in open(os.path.join(ROOT, "tools", "palette.hex"), encoding="utf-8"):
    if line.startswith("#"):
        PAL[len(PAL)] = line[1:7]


def hexcol(h, a=1.0):
    h = h.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return [x ** 2.2 for x in c] + [a]  # sRGB -> linear


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


_mats = {}


def mat(name, tex=None, color="ffffff", emit=None, emit_strength=1.0):
    """tex: texture name in art_work (tex_wood_planks) or an absolute png path."""
    key = (name, tex, color, emit)
    if key in _mats:
        return _mats[key]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes.get("Principled BSDF")
    b.inputs["Roughness"].default_value = 1.0
    b.inputs["Metallic"].default_value = 0.0
    if tex:
        path = tex if os.path.isabs(tex) else os.path.join(WORK, tex, "tex.png")
        if not os.path.exists(path):
            path = os.path.join(WORK, tex, "image.png")
        img = bpy.data.images.load(path, check_existing=True)
        n = nt.nodes.new("ShaderNodeTexImage")
        n.image = img
        n.interpolation = "Closest"
        nt.links.new(n.outputs["Color"], b.inputs["Base Color"])
        if emit:
            nt.links.new(n.outputs["Color"], b.inputs["Emission Color"])
            b.inputs["Emission Strength"].default_value = emit_strength
    else:
        b.inputs["Base Color"].default_value = hexcol(color)
        if emit:
            b.inputs["Emission Color"].default_value = hexcol(emit)
            b.inputs["Emission Strength"].default_value = emit_strength
    m.diffuse_color = hexcol(color)
    _mats[key] = m
    return m


def _link(obj, parent=None):
    bpy.context.scene.collection.objects.link(obj)
    if parent:
        obj.parent = parent
    return obj


def box_uv(bm, tile, offset=(0, 0, 0)):
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        n = f.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        for l in f.loops:
            co = l.vert.co + Vector(offset)
            if ax == 0:
                u, v = co.y * (1 if n.x > 0 else -1), co.z
            elif ax == 1:
                u, v = co.x * (-1 if n.y > 0 else 1), co.z
            else:
                u, v = co.x, co.y * (1 if n.z > 0 else -1)
            l[uv].uv = (u / tile, v / tile)


def cyl_uv(bm, tile_u, tile_v):
    """Wrap UV around the local Z axis (for stripes on poles)."""
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        cs = [l.vert.co for l in f.loops]
        ang = [math.atan2(c.y, c.x) for c in cs]
        ref = ang[0]
        for l, a in zip(f.loops, ang):
            while a - ref > math.pi:
                a -= 2 * math.pi
            while a - ref < -math.pi:
                a += 2 * math.pi
            l[uv].uv = (a / (2 * math.pi) * tile_u, l.vert.co.z / tile_v)


def mesh_obj(name, bm, material, parent=None, uv="box", tile=1.0, tile_v=1.0):
    if uv == "box":
        box_uv(bm, tile)
    elif uv == "cyl":
        cyl_uv(bm, tile, tile_v)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = False
    me.materials.append(material)
    return _link(bpy.data.objects.new(name, me), parent)


def box(name, size, loc=(0, 0, 0), material=None, parent=None, rot=(0, 0, 0), tile=1.0, taper=None, bevel=0.0):
    """Box of size (x,y,z) whose centre is at loc. taper=(sx,sy) scales the top face."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        if taper and v.co.z > 0:
            v.co.x *= taper[0]
            v.co.y *= taper[1]
        v.co.x *= size[0]
        v.co.y *= size[1]
        v.co.z *= size[2]
    if bevel > 0:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=1, affect="EDGES")
    bm.normal_update()
    o = mesh_obj(name, bm, material or mat("grey"), parent, tile=tile)
    o.location = loc
    o.rotation_euler = rot
    return o


def cyl(name, r, h, loc=(0, 0, 0), material=None, parent=None, rot=(0, 0, 0), seg=8, r2=None,
        uv="box", tile=1.0, tile_v=1.0, base=False, cap=True):
    """Cylinder along local Z. base=True puts the origin at the bottom instead of the middle."""
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=cap, cap_tris=False, segments=seg, radius1=r,
                          radius2=r if r2 is None else r2, depth=h)
    if base:
        for v in bm.verts:
            v.co.z += h / 2
    bm.normal_update()
    o = mesh_obj(name, bm, material or mat("grey"), parent, uv=uv, tile=tile, tile_v=tile_v)
    o.location = loc
    o.rotation_euler = rot
    return o


def from_pydata(name, verts, faces, material, parent=None, tile=1.0, loc=(0, 0, 0)):
    bm = bmesh.new()
    vs = [bm.verts.new(v) for v in verts]
    for f in faces:
        bm.faces.new([vs[i] for i in f])
    bm.normal_update()
    o = mesh_obj(name, bm, material, parent, tile=tile)
    o.location = loc
    return o


def prism(name, profile, depth, material, parent=None, loc=(0, 0, 0), tile=1.0, axis="y"):
    """Extrude a 2D profile [(a,b)...] (counter-clockwise) along an axis, centred.
    axis y: profile is (x,z); axis x: profile is (y,z)."""
    n = len(profile)
    verts = []
    for s in (-depth / 2, depth / 2):
        for a, b in profile:
            verts.append((a, s, b) if axis == "y" else (s, a, b))
    faces = [list(range(n))[::-1] if axis == "y" else list(range(n)), [n + i for i in range(n)] if axis == "y" else [n + i for i in range(n)][::-1]]
    for i in range(n):
        j = (i + 1) % n
        faces.append([i, j, n + j, n + i] if axis == "y" else [i, n + i, n + j, j])
    o = from_pydata(name, verts, faces, material, parent, tile, loc)
    # make sure normals point outwards
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    box_uv(bm, tile)
    bm.to_mesh(o.data)
    bm.free()
    return o


def empty(name, loc=(0, 0, 0), parent=None, rot=(0, 0, 0)):
    o = bpy.data.objects.new(name, None)
    o.location = loc
    o.rotation_euler = rot
    return _link(o, parent)


def join(name, objs, keep_origin_of=None):
    """Join meshes into one object named name (origin = first object's origin)."""
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = keep_origin_of or objs[0]
    bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = name
    o.data.name = name
    return o


def apply_all():
    """Apply rotation/scale (not location) so exported meshes have clean transforms."""
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)


def export(name, objs=None):
    """Export to art_work/<name>/raw.glb (then tools/postprocess.py <name>)."""
    out = os.path.join(WORK, name)
    os.makedirs(out, exist_ok=True)
    path = os.path.join(out, "raw.glb")
    bpy.ops.object.select_all(action="DESELECT")
    for o in (objs or bpy.context.scene.objects):
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                              export_apply=True, export_yup=True, export_materials="EXPORT",
                              export_image_format="AUTO")
    print("EXPORTED", path)
    return path


def count_tris():
    t = 0
    for o in bpy.context.scene.objects:
        if o.type == "MESH":
            t += sum(len(p.vertices) - 2 for p in o.data.polygons)
    return t
