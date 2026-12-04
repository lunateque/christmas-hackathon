"""Crafted low-poly kit for hand-made wooden-toy props (Blender -b scripts).

Parts are chamfered and slightly irregular (chipped corners, jittered vertices) and carry a per-part
"Grain" UV (u runs along the part's length) plus a random per-part tint. Each look (wood, paint, metal,
cloth, candy, snow, glow) is a procedural Cycles shader: grain, brush noise, edge wear from a Bevel-node
curvature mask, dirt from ambient occlusion. bake_model() joins the parts into export nodes, unwraps one
atlas for the whole model, bakes the looks into it (EMIT) and exports art_work/<name>/raw.glb with a
single textured material (+ an emissive one for glowing glass). tools/postprocess.py is still the last step.

Blender is Z-up: Blender +Y becomes Godot -Z. Models keep the axes of the old tools/blender/props.py."""
import math
import os
import random

import bmesh
import bpy
from mathutils import Euler, Matrix, Quaternion, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
WORK = os.path.join(ROOT, "art_work")

R = random.Random(1)


def hexcol(h):
    h = h.lstrip("#")
    return [(int(h[i:i + 2], 16) / 255) ** 2.2 for i in (0, 2, 4)] + [1.0]


def shade(h, k):
    """Scale an sRGB hex colour's brightness by k, returns hex."""
    h = h.lstrip("#")
    c = [min(255, int(int(h[i:i + 2], 16) * k)) for i in (0, 2, 4)]
    return "%02x%02x%02x" % tuple(c)


# ------------------------------------------------------------------ scene state

class _State:
    parts = []        # (obj, group)
    pivots = {}       # group -> (loc Vector, rot Euler)
    mats = {}


S = _State()


def reset(seed=1):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    S.parts, S.pivots, S.mats = [], {}, {}
    R.seed(seed)


def pivot(group, loc, rot=(0, 0, 0)):
    """Export node `group` gets its origin at loc (world) and the object rotation rot (the mesh is built in world space)."""
    S.pivots[group] = (Vector(loc), Euler(rot))


# ------------------------------------------------------------------ looks (procedural bake shaders)

class NB:
    def __init__(self, m):
        self.nt = m.node_tree
        self.nt.nodes.clear()

    def n(self, t, **kw):
        node = self.nt.nodes.new(t)
        for k, v in kw.items():
            if k.startswith("_"):
                setattr(node, k[1:], v)
        return node

    def link(self, a, b):
        self.nt.links.new(a, b)

    def val(self, sock, v):
        if isinstance(v, bpy.types.NodeSocket):
            self.link(v, sock)
        else:
            sock.default_value = v

    def math(self, op, a, b=0.0, clamp=False):
        m = self.n("ShaderNodeMath", _operation=op, _use_clamp=clamp)
        self.val(m.inputs[0], a)
        self.val(m.inputs[1], b)
        return m.outputs[0]

    def mix(self, fac, a, b, blend="MIX"):
        m = self.n("ShaderNodeMix", _data_type="RGBA", _blend_type=blend, _clamp_factor=True)
        ins = [s for s in m.inputs if s.type == "RGBA"]
        self.val(m.inputs[0], fac)
        self.val(ins[0], hexcol(a) if isinstance(a, str) else a)
        self.val(ins[1], hexcol(b) if isinstance(b, str) else b)
        return [s for s in m.outputs if s.type == "RGBA"][0]

    def rng(self, v, a, b, c=0.0, d=1.0):
        m = self.n("ShaderNodeMapRange", _clamp=True)
        self.val(m.inputs["Value"], v)
        m.inputs["From Min"].default_value = a
        m.inputs["From Max"].default_value = b
        m.inputs["To Min"].default_value = c
        m.inputs["To Max"].default_value = d
        return m.outputs["Result"]

    def noise(self, vec, scale, detail=2.0, dist=0.0, rough=0.5):
        m = self.n("ShaderNodeTexNoise")
        if vec is not None:
            self.link(vec, m.inputs["Vector"])
        m.inputs["Scale"].default_value = scale
        m.inputs["Detail"].default_value = detail
        m.inputs["Distortion"].default_value = dist
        m.inputs["Roughness"].default_value = rough
        return m.outputs["Fac"]

    def vscale(self, vec, s):
        m = self.n("ShaderNodeVectorMath", _operation="MULTIPLY")
        self.link(vec, m.inputs[0])
        m.inputs[1].default_value = s
        return m.outputs[0]


def _common(nb, edge_r, ao_d):
    uv = nb.n("ShaderNodeUVMap", _uv_map="Grain").outputs["UV"]
    tint = nb.n("ShaderNodeAttribute", _attribute_name="tint", _attribute_type="GEOMETRY").outputs["Fac"]
    ao = nb.n("ShaderNodeAmbientOcclusion", _samples=12, _only_local=True)
    ao.inputs["Distance"].default_value = ao_d
    aov = ao.outputs["AO"]
    bev = nb.n("ShaderNodeBevel", _samples=8)
    bev.inputs["Radius"].default_value = edge_r
    geo = nb.n("ShaderNodeNewGeometry")
    dot = nb.n("ShaderNodeVectorMath", _operation="DOT_PRODUCT")
    nb.link(bev.outputs["Normal"], dot.inputs[0])
    nb.link(geo.outputs["Normal"], dot.inputs[1])
    edge = nb.rng(dot.outputs["Value"], 0.97, 0.78)            # 0 flat .. 1 on an edge
    convex = nb.math("MULTIPLY", edge, nb.rng(aov, 0.55, 0.9))  # edges that stick out
    cavity = nb.rng(aov, 0.95, 0.35)                            # 0 open .. 1 deep corner
    pos = geo.outputs["Position"]
    return uv, tint, convex, cavity, pos


def _out(nb, col, strength=1.0):
    em = nb.n("ShaderNodeEmission")
    nb.link(col, em.inputs["Color"])
    em.inputs["Strength"].default_value = strength
    o = nb.n("ShaderNodeOutputMaterial")
    nb.link(em.outputs[0], o.inputs["Surface"])


def look(kind, col="8c5a33", col2=None, edge_r=0.012, ao_d=0.12, **kw):
    """kind: wood | paint (col over wood col2) | metal | cloth | candy (col stripes on col2) | snow | glow | flat.
    kw: grain (grain stretch), var (tint strength), wear (0..1), dirt (0..1), stripe (stripe period m)."""
    key = (kind, col, col2, edge_r, ao_d, tuple(sorted(kw.items())))
    if key in S.mats:
        return S.mats[key]
    m = bpy.data.materials.new(f"{kind}_{col}")
    m.use_nodes = True
    m["kind"] = kind
    nb = NB(m)
    uv, tint, convex, cavity, pos = _common(nb, edge_r, ao_d)
    var = kw.get("var", 0.18)
    dirt_c = kw.get("dirt_col", "241c2b")
    tintk = nb.math("ADD", nb.math("MULTIPLY", nb.math("SUBTRACT", tint, 0.5), 2 * var), 1.0)
    if kind == "wood":
        g = kw.get("grain", 1.0)
        streak = nb.noise(nb.vscale(uv, (1.2 * g, 26 * g, 1)), 2.0, 3.0, 0.4)
        fine = nb.noise(nb.vscale(uv, (3 * g, 90 * g, 1)), 3.0, 1.0)
        knots = nb.rng(nb.noise(nb.vscale(uv, (4, 4, 1)), 2.5, 1.0), 0.66, 0.74)
        light = shade(col, 1.28)
        dark = shade(col, 0.74)
        c = nb.mix(nb.rng(streak, 0.35, 0.65), dark, light)
        c = nb.mix(nb.math("MULTIPLY", nb.rng(fine, 0.5, 0.7), 0.25), c, shade(col, 0.62))
        c = nb.mix(nb.math("MULTIPLY", knots, 0.5), c, shade(col, 0.5))
        c = _tint(nb, c, tintk)
        c = nb.mix(nb.math("MULTIPLY", convex, kw.get("wear", 0.7)), c, shade(col, 1.45))
        c = nb.mix(nb.math("MULTIPLY", cavity, kw.get("dirt", 0.75)), c, dirt_c)
    elif kind == "paint":
        under = col2 or "a87444"
        brush = nb.noise(nb.vscale(uv, (1.5, 9, 1)), 3.0, 2.0)
        c = nb.mix(nb.rng(brush, 0.3, 0.7), shade(col, 0.86), shade(col, 1.1))
        c = _tint(nb, c, nb.math("ADD", nb.math("MULTIPLY", nb.math("SUBTRACT", tintk, 1.0), 0.5), 1.0))
        c = nb.mix(nb.math("MULTIPLY", convex, 0.55), c, shade(col, 1.35))   # bright rim before the chips
        chips = nb.noise(pos if kw.get("world", False) else nb.vscale(uv, (1, 1, 1)), kw.get("chip_scale", 14.0), 3.0)
        wear = nb.math("MULTIPLY", convex, nb.rng(chips, 0.35, 0.75, 0.4, 1.6))
        wear = nb.rng(wear, 0.55 - kw.get("wear", 0.5) * 0.25, 0.62 - kw.get("wear", 0.5) * 0.25)
        c = nb.mix(wear, c, under)
        c = nb.mix(nb.math("MULTIPLY", cavity, kw.get("dirt", 0.7)), c, dirt_c)
    elif kind == "metal":
        mott = nb.noise(pos, kw.get("mott_scale", 9.0), 3.0, 0.3)
        c = nb.mix(nb.rng(mott, 0.3, 0.7), shade(col, 0.8), shade(col, 1.08))
        spots = nb.rng(nb.noise(pos, 24.0, 2.0), 0.62, 0.68)
        c = nb.mix(nb.math("MULTIPLY", spots, kw.get("spots", 0.5)), c, shade(col, 0.6))
        c = _tint(nb, c, nb.math("ADD", nb.math("MULTIPLY", nb.math("SUBTRACT", tintk, 1.0), 0.4), 1.0))
        c = nb.mix(nb.math("MULTIPLY", convex, 1.0), c, kw.get("hi", shade(col, 1.6)))
        c = nb.mix(nb.math("MULTIPLY", cavity, kw.get("dirt", 0.85)), c, dirt_c)
    elif kind == "cloth":
        sep = nb.n("ShaderNodeSeparateXYZ")
        nb.link(uv, sep.inputs[0])
        rows = nb.math("SINE", nb.math("MULTIPLY", sep.outputs[1], kw.get("rows", 160.0)))
        cols_ = nb.math("SINE", nb.math("MULTIPLY", sep.outputs[0], kw.get("rows", 160.0) * 0.7))
        knit = nb.math("MULTIPLY", rows, cols_)
        c = nb.mix(nb.rng(knit, -0.6, 0.6), shade(col, 0.82), shade(col, 1.12))
        fuzz = nb.noise(pos, 30.0, 2.0)
        c = nb.mix(nb.math("MULTIPLY", nb.rng(fuzz, 0.4, 0.7), 0.4), c, shade(col, 0.75))
        c = _tint(nb, c, tintk)
        c = nb.mix(nb.math("MULTIPLY", convex, 0.45), c, shade(col, 1.3))
        c = nb.mix(nb.math("MULTIPLY", cavity, kw.get("dirt", 0.7)), c, dirt_c)
    elif kind == "candy":
        sep = nb.n("ShaderNodeSeparateXYZ")
        nb.link(uv, sep.inputs[0])
        per = kw.get("stripe", 0.25)
        t = nb.math("ADD", sep.outputs[0], nb.math("MULTIPLY", sep.outputs[1], kw.get("twist", 1.0)))
        st = nb.math("GREATER_THAN", nb.math("FRACT", nb.math("DIVIDE", t, per)), kw.get("duty", 0.55))
        c = nb.mix(st, col2 or "f6e6cf", col)
        gloss = nb.noise(pos, 6.0, 1.0)
        c = nb.mix(nb.math("MULTIPLY", nb.rng(gloss, 0.5, 0.8), kw.get("gloss", 0.25)), c, "ffffff")
        c = nb.mix(nb.math("MULTIPLY", convex, kw.get("gloss", 0.25) * 1.6), c, "ffffff")
        c = nb.mix(nb.math("MULTIPLY", cavity, 0.6), c, dirt_c)
    elif kind == "brick":
        sep = nb.n("ShaderNodeSeparateXYZ")
        nb.link(uv, sep.inputs[0])
        bh, bw = kw.get("bh", 0.12), kw.get("bw", 0.26)
        rowf = nb.math("DIVIDE", sep.outputs[0], bh)
        row = nb.math("FLOOR", rowf)
        u2 = nb.math("ADD", nb.math("DIVIDE", sep.outputs[1], bw), nb.math("MULTIPLY", nb.math("MODULO", row, 2.0), 0.5))
        col_i = nb.math("FLOOR", u2)
        mort = nb.math("MAXIMUM", nb.math("LESS_THAN", nb.math("FRACT", rowf), 0.14),
                       nb.math("LESS_THAN", nb.math("FRACT", u2), 0.07))
        cmb = nb.n("ShaderNodeCombineXYZ")
        nb.link(row, cmb.inputs[0])
        nb.link(col_i, cmb.inputs[1])
        wn = nb.n("ShaderNodeTexWhiteNoise", _noise_dimensions="3D")
        nb.link(cmb.outputs[0], wn.inputs["Vector"])
        c = nb.mix(wn.outputs["Value"], shade(col, 0.78), shade(col, 1.15))
        n1 = nb.noise(pos, 18.0, 2.0)
        c = nb.mix(nb.math("MULTIPLY", nb.rng(n1, 0.45, 0.75), 0.4), c, shade(col, 0.65))
        c = nb.mix(mort, c, col2 or "46384a")
        c = nb.mix(nb.math("MULTIPLY", convex, 0.5), c, shade(col, 1.35))
        c = nb.mix(nb.math("MULTIPLY", cavity, 0.8), c, dirt_c)
    elif kind == "stone":
        n1 = nb.noise(pos, kw.get("mott_scale", 5.0), 3.0, 0.4)
        c = nb.mix(nb.rng(n1, 0.3, 0.7), shade(col, 0.8), shade(col, 1.12))
        sp = nb.rng(nb.noise(pos, 30.0, 1.0), 0.6, 0.66)
        c = nb.mix(nb.math("MULTIPLY", sp, 0.5), c, shade(col, 0.6))
        c = _tint(nb, c, tintk)
        c = nb.mix(nb.math("MULTIPLY", convex, 0.7), c, shade(col, 1.4))
        c = nb.mix(nb.math("MULTIPLY", cavity, 0.8), c, dirt_c)
    elif kind == "dots":
        vor = nb.n("ShaderNodeTexVoronoi", _voronoi_dimensions="2D")
        nb.link(uv, vor.inputs["Vector"])
        vor.inputs["Scale"].default_value = kw.get("dot_scale", 9.0)
        vor.inputs["Randomness"].default_value = 0.3
        dot = nb.math("LESS_THAN", vor.outputs["Distance"], kw.get("dot_r", 0.2))
        n1 = nb.noise(pos, 8.0, 2.0)
        c = nb.mix(nb.rng(n1, 0.3, 0.7), shade(col, 0.9), shade(col, 1.08))
        c = nb.mix(dot, c, col2 or "f6e6cf")
        c = nb.mix(nb.math("MULTIPLY", convex, 0.5), c, shade(col, 1.4))
        c = nb.mix(nb.math("MULTIPLY", cavity, 0.7), c, dirt_c)
    elif kind == "slate":
        n1 = nb.noise(pos, 3.0, 4.0, 0.5)
        smear = nb.noise(nb.vscale(pos, (1, 4, 1)), 2.0, 3.0)
        c = nb.mix(nb.rng(n1, 0.35, 0.7), shade(col, 0.85), shade(col, 1.15))
        c = nb.mix(nb.math("MULTIPLY", nb.rng(smear, 0.6, 0.85), 0.2), c, "3d4470")
        c = nb.mix(nb.math("MULTIPLY", cavity, 0.6), c, dirt_c)
    elif kind == "swirl":
        sep = nb.n("ShaderNodeSeparateXYZ")
        nb.link(uv, sep.inputs[0])
        x = nb.math("SUBTRACT", sep.outputs[0], kw.get("cx", 0.0))
        y = nb.math("SUBTRACT", sep.outputs[1], kw.get("cy", 0.0))
        ang = nb.math("ARCTAN2", y, x)
        rad = nb.math("SQRT", nb.math("ADD", nb.math("MULTIPLY", x, x), nb.math("MULTIPLY", y, y)))
        t = nb.math("ADD", nb.math("DIVIDE", ang, 6.2832 / kw.get("arms", 4.0)), nb.math("MULTIPLY", rad, kw.get("curl", 6.0)))
        st = nb.math("GREATER_THAN", nb.math("FRACT", t), 0.5)
        c = nb.mix(st, col2 or "f6e6cf", col)
        c = nb.mix(nb.math("MULTIPLY", convex, 0.35), c, "ffffff")
        c = nb.mix(nb.math("MULTIPLY", cavity, 0.6), c, dirt_c)
    elif kind == "snow":
        n1 = nb.noise(pos, 7.0, 2.0)
        c = nb.mix(nb.rng(n1, 0.42, 0.58), "dfe4f6", "eef1fb")
        c = nb.mix(nb.math("MULTIPLY", cavity, 0.9), c, "7f89bd")
    elif kind == "glow":
        n1 = nb.noise(pos, 5.0, 1.0)
        c = nb.mix(nb.rng(n1, 0.2, 0.8), shade(col, 0.95), col2 or "f8e09a")
    else:  # flat colour with dirt
        c = nb.mix(0.0, col, col)
        c = _tint(nb, c, tintk)
        c = nb.mix(nb.math("MULTIPLY", convex, kw.get("wear", 0.4)), c, shade(col, 1.35))
        c = nb.mix(nb.math("MULTIPLY", cavity, kw.get("dirt", 0.7)), c, dirt_c)
    _out(nb, c)
    m.diffuse_color = hexcol(col)
    S.mats[key] = m
    return m


def _tint(nb, c, k):
    m = nb.n("ShaderNodeVectorMath", _operation="SCALE")
    nb.link(c, m.inputs[0])
    nb.val(m.inputs["Scale"], k)
    return m.outputs[0]


# ------------------------------------------------------------------ geometry

def _xf(loc, rot):
    if isinstance(rot, Quaternion):
        q = rot
    elif isinstance(rot, Matrix):
        q = rot.to_quaternion()
    else:
        q = Euler(rot).to_quaternion()
    return Matrix.Translation(Vector(loc)) @ q.to_matrix().to_4x4()


def _grain_uv(bm, long_axis, off):
    uv = bm.loops.layers.uv.get("Grain") or bm.loops.layers.uv.new("Grain")
    for f in bm.faces:
        n = f.normal
        na = max(range(3), key=lambda i: abs(n[i]))
        others = [i for i in range(3) if i != na]
        ua = long_axis if long_axis != na else others[0]
        va = [i for i in others if i != ua][0] if ua in others else others[1]
        for l in f.loops:
            l[uv].uv = (l.vert.co[ua] + off[0], l.vert.co[va] + off[1])


def _cyl_uv(bm, off, r):
    uv = bm.loops.layers.uv.get("Grain") or bm.loops.layers.uv.new("Grain")
    for f in bm.faces:
        cs = [l.vert.co for l in f.loops]
        if abs(f.normal.z) > 0.9:   # caps: planar, centred on the axis (swirl patterns need the centre)
            for l in f.loops:
                l[uv].uv = (l.vert.co.x, l.vert.co.y)
            continue
        ang = [math.atan2(c.y, c.x) for c in cs]
        ref = ang[0]
        for l, a in zip(f.loops, ang):
            while a - ref > math.pi:
                a -= 2 * math.pi
            while a - ref < -math.pi:
                a += 2 * math.pi
            l[uv].uv = (l.vert.co.z + off[0], a * r + off[1])


def _finish(bm, mat, group, xf, name):
    tl = bm.faces.layers.float.get("tint") or bm.faces.layers.float.new("tint")
    t = R.random()
    for f in bm.faces:
        f[tl] = t
    bm.transform(xf)
    bm.normal_update()
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = False
    me.materials.append(mat)
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    S.parts.append((o, group))
    return o


def _jitter(bm, amt):
    if amt <= 0:
        return
    for v in bm.verts:
        v.co += Vector((R.uniform(-amt, amt), R.uniform(-amt, amt), R.uniform(-amt, amt)))


def rbox(size, loc=(0, 0, 0), mat=None, rot=(0, 0, 0), bevel=None, chip=0.4, jit=None, group="Body",
         taper=None, long=None, name="box", shear=None):
    """Chamfered box (size x,y,z centred at loc). chip: chance of a corner being knocked off.
    taper=(sx,sy) scales the top face; shear=(dx,dy) shifts the top face."""
    sx, sy, sz = size
    mn = min(size)
    b = bevel if bevel is not None else max(0.003, min(0.03, mn * 0.14))
    b = min(b, mn * 0.45)
    j = jit if jit is not None else min(0.006, mn * 0.025)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        if v.co.z > 0:
            if taper:
                v.co.x *= taper[0]
                v.co.y *= taper[1]
            if shear:
                v.co.x += shear[0] / sx
                v.co.y += shear[1] / sy
        v.co.x *= sx
        v.co.y *= sy
        v.co.z *= sz
    corners = [Vector(v.co) for v in bm.verts]
    if b > 0:
        bmesh.ops.bevel(bm, geom=bm.edges[:] + bm.verts[:], offset=b, segments=1, affect="EDGES",
                        clamp_overlap=True, profile=0.5)
        cen = Vector((0, 0, 0))
        for c in corners:
            if R.random() < chip:
                k = R.uniform(0.8, 2.2) * b
                for v in bm.verts:
                    if (v.co - c).length < b * 1.8:
                        v.co += (cen - c).normalized() * k * R.uniform(0.6, 1.0)
    _jitter(bm, j)
    bm.normal_update()
    la = long if long is not None else max(range(3), key=lambda i: size[i])
    _grain_uv(bm, la, (R.uniform(0, 5), R.uniform(0, 5)))
    return _finish(bm, mat or look("flat", "8c5a33"), group, _xf(loc, rot), name)


def rcyl(r, h, loc=(0, 0, 0), mat=None, rot=(0, 0, 0), seg=8, r2=None, bevel=None, base=False, caps=True,
         jit=None, group="Body", name="cyl", chip=0.0):
    """Cylinder along local Z with chamfered caps. base=True: origin at the bottom."""
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=caps, cap_tris=False, segments=seg, radius1=r,
                          radius2=r if r2 is None else r2, depth=h)
    if base:
        for v in bm.verts:
            v.co.z += h / 2
    rr = min(r, r2 if r2 is not None else r)
    b = bevel if bevel is not None else max(0.002, min(0.025, rr * 0.18, h * 0.2))
    if b > 0 and caps:
        bm.normal_update()
        edges = [e for e in bm.edges if len(e.link_faces) == 2 and
                 abs(e.link_faces[0].normal.dot(e.link_faces[1].normal)) < 0.5]
        bmesh.ops.bevel(bm, geom=edges, offset=b, segments=1, affect="EDGES", clamp_overlap=True)
    _jitter(bm, jit if jit is not None else min(0.004, rr * 0.03))
    bm.normal_update()
    _cyl_uv(bm, (R.uniform(0, 5), R.uniform(0, 5)), max(r, rr))
    return _finish(bm, mat or look("flat", "8c5a33"), group, _xf(loc, rot), name)


def rod(a, b, r, mat, seg=8, group="Body", name="rod", r2=None, bevel=None, caps=True, spin=0.0):
    a, b = Vector(a), Vector(b)
    d = b - a
    q = Vector((0, 0, 1)).rotation_difference(d.normalized()) @ Quaternion((0, 0, 1), spin)
    return rcyl(r, d.length, a, mat, q, seg=seg, base=True, group=group, name=name, r2=r2, bevel=bevel, caps=caps)


def prism(profile, depth, mat, loc=(0, 0, 0), rot=(0, 0, 0), axis="y", bevel=0.01, group="Body", name="prism",
          jit=0.002):
    """Extrude a 2D profile (counter-clockwise) along an axis, centred. axis y: profile is (x,z); x: (y,z)."""
    bm = bmesh.new()
    vs = []
    for a, b in profile:
        vs.append(bm.verts.new((a, -depth / 2, b) if axis == "y" else (-depth / 2, a, b)))
    f = bm.faces.new(vs)
    bm.normal_update()
    ext = bmesh.ops.extrude_face_region(bm, geom=[f])
    nv = [e for e in ext["geom"] if isinstance(e, bmesh.types.BMVert)]
    for v in nv:
        if axis == "y":
            v.co.y += depth
        else:
            v.co.x += depth
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    if bevel > 0:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=1, affect="EDGES", clamp_overlap=True)
    _jitter(bm, jit)
    bm.normal_update()
    _grain_uv(bm, 0 if axis == "y" else 1, (R.uniform(0, 5), R.uniform(0, 5)))
    return _finish(bm, mat, group, _xf(loc, rot), name)


def lathe(profile, mat, loc=(0, 0, 0), rot=(0, 0, 0), seg=10, group="Body", name="lathe", jit=0.002, cap_top=True,
          cap_bottom=True):
    """Revolve [(r, z), ...] (bottom to top) around Z; faceted."""
    bm = bmesh.new()
    rings = []
    for r, z in profile:
        ring = []
        for i in range(seg):
            a = 2 * math.pi * i / seg
            ring.append(bm.verts.new((r * math.cos(a), r * math.sin(a), z)))
        rings.append(ring)
    for k in range(len(rings) - 1):
        for i in range(seg):
            j = (i + 1) % seg
            bm.faces.new([rings[k][i], rings[k][j], rings[k + 1][j], rings[k + 1][i]])
    if cap_bottom and profile[0][0] > 1e-4:
        bm.faces.new(rings[0][::-1])
    if cap_top and profile[-1][0] > 1e-4:
        bm.faces.new(rings[-1])
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    _jitter(bm, jit)
    bm.normal_update()
    _cyl_uv(bm, (R.uniform(0, 5), R.uniform(0, 5)), max(p[0] for p in profile))
    return _finish(bm, mat, group, _xf(loc, rot), name)


def tube(points, r, mat, seg=8, group="Body", name="tube", caps=True, r_end=None, jit=0.002):
    """Swept tube along a polyline with continuous grain UV (u = length along the path, v = around)."""
    pts = [Vector(p) for p in points]
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new("Grain")
    rings, us = [], []
    acc = 0.0
    prev_side = None
    for i, p in enumerate(pts):
        if i == 0:
            t = (pts[1] - p).normalized()
        elif i == len(pts) - 1:
            t = (p - pts[i - 1]).normalized()
        else:
            t = ((pts[i + 1] - p).normalized() + (p - pts[i - 1]).normalized()).normalized()
        if i:
            acc += (p - pts[i - 1]).length
        ref = prev_side if prev_side is not None else (Vector((0, 0, 1)) if abs(t.z) < 0.9 else Vector((1, 0, 0)))
        side = (ref - ref.dot(t) * t).normalized()
        prev_side = side
        up = t.cross(side)
        rr = r if r_end is None else r + (r_end - r) * i / (len(pts) - 1)
        rings.append([bm.verts.new(p + (side * math.cos(2 * math.pi * k / seg) + up * math.sin(2 * math.pi * k / seg)) * rr)
                      for k in range(seg)])
        us.append(acc)
    for i in range(len(rings) - 1):
        for k in range(seg):
            kk = (k + 1) % seg
            f = bm.faces.new([rings[i][k], rings[i][kk], rings[i + 1][kk], rings[i + 1][k]])
            for l, (a, b) in zip(f.loops, ((i, k), (i, k + 1), (i + 1, k + 1), (i + 1, k))):
                l[uvl].uv = (us[a], 2 * math.pi * r * b / seg)
    if caps:
        for ring in (rings[0][::-1], rings[-1]):
            f = bm.faces.new(ring)
            for l in f.loops:
                l[uvl].uv = (l.vert.co.x, l.vert.co.y)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    _jitter(bm, jit)
    bm.normal_update()
    return _finish(bm, mat, group, Matrix.Identity(4), name)


def from_bm(bm, mat, loc=(0, 0, 0), rot=(0, 0, 0), group="Body", name="mesh", long=0):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.normal_update()
    _grain_uv(bm, long, (R.uniform(0, 5), R.uniform(0, 5)))
    return _finish(bm, mat, group, _xf(loc, rot), name)


def nail(loc, normal=(0, -1, 0), r=0.014, mat=None, group="Body", seg=6):
    n = Vector(normal).normalized()
    q = Vector((0, 0, 1)).rotation_difference(n)
    return rcyl(r, 0.012, Vector(loc), mat or look("metal", "4d4f5c", edge_r=0.004), q, seg=seg, group=group,
                name="nail", r2=r * 0.7, bevel=0.0, jit=0.0)


def plank_panel(w, h, t, loc, mat, axis="x", n=None, gap=0.012, rot=(0, 0, 0), group="Body", nails_mat=None,
                nail_rows=(), plank_w=0.16, vertical=True):
    """Flat panel of planks in its local XZ plane (normal -Y), centred at loc. vertical=True: planks run up (Z)."""
    span = w if vertical else h
    n = n or max(1, round(span / plank_w))
    pw = span / n
    M = _xf(loc, rot)
    objs = []
    for i in range(n):
        c = -span / 2 + pw * (i + 0.5)
        ww = pw - gap
        dl = R.uniform(-0.01, 0.01)
        if vertical:
            size, p = (ww, t * R.uniform(0.85, 1.1), h + dl), Vector((c, R.uniform(-0.004, 0.004), dl / 2))
        else:
            size, p = (w + dl, t * R.uniform(0.85, 1.1), ww), Vector((dl / 2, R.uniform(-0.004, 0.004), c))
        o = rbox(size, (0, 0, 0), mat, rot=(0, R.uniform(-0.012, 0.012), 0), group=group, name="plank",
                 long=2 if vertical else 0)
        o.data.transform(M @ Matrix.Translation(p))
        objs.append(o)
        for rz in nail_rows:
            for s in ((-1, 1) if ww > 0.1 else (0,)):
                q = (c + s * ww * 0.25, -t / 2 - 0.002, rz) if vertical else (rz, -t / 2 - 0.002, c + s * ww * 0.25)
                nl = nail((0, 0, 0), (0, -1, 0), 0.011, nails_mat, group=group)
                nl.data.transform(M @ Matrix.Translation(Vector(q)))
    return objs


# ------------------------------------------------------------------ bake + export

def _gpu():
    try:
        p = bpy.context.preferences.addons["cycles"].preferences
        p.compute_device_type = "METAL"
        p.get_devices()
        for d in p.devices:
            d.use = True
        bpy.context.scene.cycles.device = "GPU"
    except Exception as e:  # noqa
        print("GPU off:", e)


def bake_model(name, size=256, scale=2, samples=24, glow_strength=3.0, post=None):
    """Join parts per group, unwrap one atlas, bake, export art_work/<name>/raw.glb. size = final texture side
    (pass the same --size to postprocess); the bake is done at size*scale."""
    sc = bpy.context.scene
    groups = {}
    for o, g in S.parts:
        groups.setdefault(g, []).append(o)
    objs = []
    for g, lst in groups.items():
        bpy.ops.object.select_all(action="DESELECT")
        for o in lst:
            o.select_set(True)
        bpy.context.view_layer.objects.active = lst[0]
        if len(lst) > 1:
            bpy.ops.object.join()
        o = bpy.context.view_layer.objects.active
        o.name = g
        o.data.name = g
        if g in S.pivots:
            loc, rot = S.pivots[g]
            m = (Matrix.Translation(loc) @ rot.to_matrix().to_4x4()).inverted()
            o.data.transform(m)
            o.location = loc
            o.rotation_euler = rot
        objs.append(o)
    # merge duplicate materials per object
    for o in objs:
        me = o.data
        uniq = []
        remap = []
        for m in me.materials:
            if m not in uniq:
                uniq.append(m)
            remap.append(uniq.index(m))
        idx = [remap[p.material_index] for p in me.polygons]
        me.materials.clear()
        for m in uniq:
            me.materials.append(m)
        for p, i in zip(me.polygons, idx):
            p.material_index = i
    # atlas UV
    for o in objs:
        uvl = o.data.uv_layers.new(name="Atlas")
        o.data.uv_layers.active = uvl
        uvl.active_render = True
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.0, area_weight=0.0,
                             correct_aspect=True, scale_to_bounds=False)
    bpy.ops.uv.pack_islands(rotate=True, margin=2.5 / (size * scale), margin_method="FRACTION", shape_method="AABB")
    bpy.ops.object.mode_set(mode="OBJECT")
    # bake
    res = size * scale
    img = bpy.data.images.new(name + "_atlas", res, res, alpha=False)
    mats = {m for o in objs for m in o.data.materials}
    for m in mats:
        n = m.node_tree.nodes.new("ShaderNodeTexImage")
        n.image = img
        m.node_tree.nodes.active = n
    sc.render.engine = "CYCLES"
    _gpu()
    sc.cycles.samples = samples
    sc.render.bake.margin = 6
    sc.render.bake.use_clear = True
    sc.render.bake.target = "IMAGE_TEXTURES"
    bpy.ops.object.bake(type="EMIT")
    out = os.path.join(WORK, name)
    os.makedirs(out, exist_ok=True)
    img.filepath_raw = os.path.join(out, "atlas.png")
    img.file_format = "PNG"
    img.save()
    # emission atlas: second bake with only the glowing looks lit (one material per model, no extra surface)
    has_glow = any(m.get("kind") == "glow" for m in mats)
    emit = None
    if has_glow:
        emit = bpy.data.images.new(name + "_emit", res, res, alpha=False)
        for m in mats:
            nt = m.node_tree
            nt.nodes.active.image = emit
            if m.get("kind") != "glow":
                for n in nt.nodes:
                    if n.type == "EMISSION":
                        n.inputs["Strength"].default_value = 0.0
        bpy.ops.object.bake(type="EMIT")
        emit.filepath_raw = os.path.join(out, "emit.png")
        emit.file_format = "PNG"
        emit.save()
    base = bpy.data.materials.new(name)
    base.use_nodes = True
    bsdf = base.node_tree.nodes.get("Principled BSDF")
    t = base.node_tree.nodes.new("ShaderNodeTexImage")
    t.image = img
    t.interpolation = "Closest"
    base.node_tree.links.new(t.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 1.0
    if emit:
        e = base.node_tree.nodes.new("ShaderNodeTexImage")
        e.image = emit
        e.interpolation = "Closest"
        base.node_tree.links.new(e.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = glow_strength
    for o in objs:
        me = o.data
        me.materials.clear()
        me.materials.append(base)
        for p in me.polygons:
            p.material_index = 0
        for nm in [u.name for u in me.uv_layers if u.name != "Atlas"]:
            me.uv_layers.remove(me.uv_layers[nm])
        if "tint" in me.attributes:
            me.attributes.remove(me.attributes["tint"])
    if post:
        post()
    path = os.path.join(out, "raw.glb")
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
                              export_yup=True, export_materials="EXPORT", export_image_format="AUTO")
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objs)
    print(f"MODEL {name}: tris {tris}, nodes {[o.name for o in objs]}, atlas {res}px -> {size}")
    return objs
