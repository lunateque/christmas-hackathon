"""Crafted props, second pass (replaces the box versions of tools/blender/props.py for the names listed in BUILDERS).

    Blender -b -P tools/blender/props2.py -- <name> [<name> ...]      (or: all)

Each model: art_work/<name>/raw.glb with one baked atlas; then
    tools/.venv/bin/python tools/postprocess.py <name> --size <SIZE[name]>
Sizes and pivots match the old models, so tools/build_scenes.gd picks them up unchanged."""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Quaternion, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import craft  # noqa: E402
from craft import R, lathe, look, nail, pivot, plank_panel, prism, rbox, rcyl, rod, tube  # noqa: E402

# ---------------------------------------------------------------- looks used everywhere
def WOOD(c="8c5a33", **kw):
    return look("wood", c, **kw)


def PAINT(c, under="a87444", **kw):
    return look("paint", c, under, **kw)


def BRASS(**kw):
    kw.setdefault("spots", 0.3)
    return look("metal", "c08a26", hi="f8e09a", dirt_col="3b2418", **kw)


def IRON(**kw):
    return look("metal", "46384a", hi="9a9db0", dirt_col="17131c", **kw)


def STEEL(**kw):
    kw.setdefault("spots", 0.25)
    return look("metal", "b4b7c6", hi="eef1fb", dirt_col="4d4f5c", **kw)


CRIMSON = "b02a31"
GOLD = "dca93a"
CREAM = "f6e6cf"
GREEN = "2f6b3a"
PLUM = "33283a"

SIZE = {}


POST = {}


def build(name, size, post=None):
    def deco(fn):
        BUILDERS[name] = (fn, size)
        if post:
            POST[name] = post
        return fn
    return deco


BUILDERS = {}


# ================================================================= interior props

@build("crate", 256)
def crate():
    """1.0 m crate, origin at the bottom centre."""
    w = WOOD("a87444")
    d = WOOD("8c5a33")
    iron = IRON()
    # four side panels of planks + lid
    for s in (-1, 1):
        plank_panel(0.84, 0.84, 0.05, (0, s * 0.46, 0.5), w, rot=(0, 0, 0 if s < 0 else math.pi), n=5, vertical=False)
        plank_panel(0.84, 0.84, 0.05, (s * 0.46, 0, 0.5), w, rot=(0, 0, -s * math.pi / 2), n=5, vertical=False)
    plank_panel(0.84, 0.84, 0.05, (0, 0, 0.96), w, rot=(-math.pi / 2, 0, 0), n=5, vertical=True)
    rbox((0.9, 0.9, 0.04), (0, 0, 0.03), d)
    # frame: corner posts and rails
    for x in (-1, 1):
        for y in (-1, 1):
            rbox((0.12, 0.12, 1.0), (x * 0.45, y * 0.45, 0.5), d, chip=0.8)
    for z in (0.06, 0.94):
        for y in (-1, 1):
            rbox((0.78, 0.1, 0.12), (0, y * 0.46, z), d)
        for x in (-1, 1):
            rbox((0.1, 0.78, 0.12), (x * 0.46, 0, z), d)
    for y in (-1, 1):  # diagonal braces
        ang = math.atan2(0.76, 0.78) * (1 if y < 0 else -1)
        rbox((1.0, 0.05, 0.11), (0, y * 0.495, 0.5), d, rot=(0, ang, 0))
    for x in (-1, 1):
        rbox((0.05, 1.0, 0.11), (x * 0.495, 0, 0.5), d, rot=(math.atan2(0.76, 0.78) * x, 0, 0))
    # iron corner brackets with nails
    for x in (-1, 1):
        for y in (-1, 1):
            for z in (0.06, 0.94):
                rbox((0.14, 0.012, 0.14), (x * 0.43, y * 0.515, z), iron, bevel=0.003)
                rbox((0.012, 0.14, 0.14), (x * 0.515, y * 0.43, z), iron, bevel=0.003)
                nail((x * 0.43, y * 0.523, z), (0, y, 0), 0.012, iron)
                nail((x * 0.523, y * 0.43, z), (x, 0, 0), 0.012, iron)


@build("barrel", 256)
def barrel():
    w = WOOD("8c5a33")
    iron = IRON()
    n = 14
    for i in range(n):  # staves: bulged lathe slices
        a0, a1 = 2 * math.pi * i / n + 0.012, 2 * math.pi * (i + 1) / n - 0.012
        prof = [(0.36, 0.0), (0.405, 0.2), (0.42, 0.45), (0.405, 0.7), (0.36, 0.9)]
        bm = bmesh.new()
        rows = []
        for r, z in prof:
            r *= R.uniform(0.99, 1.01)
            rows.append([(r * math.cos(a), r * math.sin(a), z) for a in (a0, a1)] +
                        [((r - 0.035) * math.cos(a), (r - 0.035) * math.sin(a), z) for a in (a1, a0)])
        vs = [[bm.verts.new(p) for p in row] for row in rows]
        for k in range(len(vs) - 1):
            for j in range(4):
                jj = (j + 1) % 4
                bm.faces.new([vs[k][j], vs[k][jj], vs[k + 1][jj], vs[k + 1][j]])
        bm.faces.new(vs[0][::-1])
        bm.faces.new(vs[-1])
        craft.from_bm(bm, w, long=2, name="stave")
    lathe([(0.0, 0.84), (0.36, 0.84)], WOOD("6f4528"), cap_bottom=False)
    lathe([(0.0, 0.05), (0.36, 0.05)], WOOD("6f4528"), cap_bottom=False)
    for z, r in ((0.08, 0.385), (0.3, 0.418), (0.6, 0.418), (0.83, 0.385)):
        lathe([(r, z - 0.03), (r + 0.012, z - 0.025), (r + 0.012, z + 0.025), (r, z + 0.03)], iron, seg=n,
              cap_top=False, cap_bottom=False)
        for i in range(0, n, 2):
            a = 2 * math.pi * (i + 0.5) / n
            nail(((r + 0.012) * math.cos(a), (r + 0.012) * math.sin(a), z), (math.cos(a), math.sin(a), 0), 0.008, iron)
    # lid planks on top
    for i in range(4):
        rbox((0.68, 0.16, 0.03), (0, -0.25 + i * 0.165, 0.865), WOOD("a87444"), chip=0.6)
    rbox((0.08, 0.6, 0.03), (0.0, 0, 0.895), WOOD("6f4528"))



# ================================================================= bucket, tools, hands

def lump_lathe(prof, mat, loc, seg=12, amp=0.012, group="Body"):
    o = lathe(prof, mat, loc, seg=seg, group=group, name="lump", jit=0)
    for v in o.data.vertices:
        if v.co.z > loc[2] + prof[1][1] * 0.8:
            v.co += Vector((R.uniform(-amp, amp), R.uniform(-amp, amp), R.uniform(-amp, amp) * 1.5))
    return o


# The three buckets of the game, one per upgrade level: (style, scale across, scale up).
BUCKET_LOOKS = {"": ("plain", 1.0, 1.0), "_big": ("red", 1.25, 1.12), "_huge": ("green", 1.5, 1.3)}


def bucket_parts(loc=(0, 0, 0), big=False, style=None):
    """Wooden bucket, height 0.42, origin at the bottom centre; group SnowFill = snow (pivot at its bottom).
    style: plain (bare wood, iron bands) | red (crimson paint, brass) | green (green paint, gold, a third band)."""
    style = style or ("red" if big else "plain")
    o = Vector(loc)
    n = 12
    wood = {"plain": WOOD("a87444"), "red": PAINT("8f1f29", "a87444", wear=0.6),
            "green": PAINT(GREEN, "a87444", wear=0.55)}[style]
    inner = WOOD("6f4528", dirt=0.9)
    band = {"plain": IRON(), "red": BRASS(), "green": look("metal", GOLD, hi="f8e09a", dirt_col="3b2418", spots=0.2)}[style]
    r0, r1, H, th = 0.17, 0.22, 0.42, 0.024
    for i in range(n):
        a0, a1 = 2 * math.pi * i / n + 0.01, 2 * math.pi * (i + 1) / n - 0.01
        hh = H + R.uniform(-0.012, 0.008)
        bm = bmesh.new()
        rows = []
        for r, z in ((r0, 0.0), (r1, hh)):
            rows.append([bm.verts.new((r * math.cos(a), r * math.sin(a), z)) for a in (a0, a1)] +
                        [bm.verts.new(((r - th) * math.cos(a), (r - th) * math.sin(a), z)) for a in (a1, a0)])
        for j in range(4):
            jj = (j + 1) % 4
            bm.faces.new([rows[0][j], rows[0][jj], rows[1][jj], rows[1][j]])
        bm.faces.new(rows[0][::-1])
        bm.faces.new(rows[1])
        st = craft.from_bm(bm, wood, o, long=2, name="stave")
        # inner face gets the darker wood: second material on faces facing the axis
        st.data.materials.append(inner)
        for p in st.data.polygons:
            c = p.center - o
            if Vector((p.normal.x, p.normal.y, 0)).dot(Vector((c.x, c.y, 0))) < -0.01:
                p.material_index = 1
    lathe([(0.0, 0.03), (r0 - 0.01, 0.03)], inner, o, seg=n, cap_bottom=False)
    lathe([(r0 - 0.005, 0.0), (r0 - 0.005, 0.03)], inner, o, seg=n, cap_top=False)
    for z in ((0.07, 0.21, 0.34) if style == "green" else (0.07, 0.34)):
        r = r0 + (r1 - r0) * z / H
        lathe([(r + 0.002, z - 0.028), (r + 0.012, z - 0.022), (r + 0.012, z + 0.022), (r + 0.002, z + 0.028)], band,
              o, seg=n, cap_top=False, cap_bottom=False)
        for i in range(0, n, 3):
            a = 2 * math.pi * (i + 0.5) / n
            nail(o + Vector(((r + 0.012) * math.cos(a), (r + 0.012) * math.sin(a), z)), (math.cos(a), math.sin(a), 0),
                 0.007, band)
    # ears and handle (iron wire, wooden grip in the middle)
    for s in (-1, 1):
        rbox((0.03, 0.06, 0.07), o + Vector((s * (r1 + 0.005), 0, 0.37)), band, bevel=0.006)
        rcyl(0.012, 0.04, o + Vector((s * (r1 + 0.022), 0, 0.385)), band, rot=(0, math.pi / 2, 0), seg=6)
    pts = [Vector((0.245 * math.cos(a), 0, 0.385 + 0.22 * math.sin(a))) for a in [i * math.pi / 8 for i in range(9)]]
    for i in range(8):
        if i in (3, 4):
            continue
        rod(o + pts[i], o + pts[i + 1], 0.009, band, seg=5)
    rod(o + pts[3] + (pts[3] - pts[4]) * 0.15, o + pts[5] + (pts[5] - pts[4]) * 0.15, 0.022, WOOD("6f4528"), seg=8)
    # snow fill: lumpy mound, origin at its bottom (z=0.03) so scale Y 0..1 works
    snow = look("snow", "eef1fb", ao_d=0.08)
    f = o + Vector((0, 0, 0.03))
    pivot("SnowFill", f)
    lump_lathe([(0.15, 0.0), (0.196, 0.36), (0.17, 0.41), (0.12, 0.45), (0.05, 0.47), (0.0, 0.475)], snow, f,
               seg=12, group="SnowFill")
    for k in range(4):
        a = R.uniform(0, 6.28)
        rbox((0.07, 0.07, 0.06), f + Vector((0.09 * math.cos(a), 0.09 * math.sin(a), 0.42)), snow, chip=1.0,
             rot=(R.uniform(0, 1), R.uniform(0, 1), R.uniform(0, 1)), group="SnowFill")


@build("bucket", 256)
def bucket():
    bucket_parts()


def bucket_look(look_id, loc=(0, 0, 0)):
    """One of BUCKET_LOOKS, scaled about its bottom centre `loc` (only the parts made so far are scaled)."""
    style, sxy, sz = BUCKET_LOOKS[look_id]
    first = len(craft.S.parts)
    bucket_parts(loc, style=style)
    L = Vector(loc)
    M = Matrix.Translation(L) @ Matrix.Diagonal((sxy, sxy, sz, 1)) @ Matrix.Translation(-L)
    for o, g in craft.S.parts[first:]:
        o.data.transform(M)
    craft.S.pivots["SnowFill"] = (L + Vector((0, 0, 0.03 * sz)), Euler())
    return sxy, sz


@build("bucket_big", 256)
def bucket_big():
    """Bigger bucket (first upgrade): painted crimson with brass bands."""
    bucket_look("_big")


@build("bucket_huge", 256)
def bucket_huge():
    """Huge bucket (second upgrade): a green painted tub with three gold bands."""
    bucket_look("_huge")


SKIN = "cf9a6a"
HAND_SCALE = 1.3


def hand_mesh(frame, kind="fist", sx=1):
    """Carved, painted wooden hand. frame: 4x4 (local X = grip axis through the fist, local Y = from wrist towards
    the fingers, local Z = back of the hand). kind: fist (around a rod of r 0.025 at the origin) | flat."""
    frame = frame @ Matrix.Scale(HAND_SCALE, 4)
    paint = PAINT(SKIN, "a87444", wear=0.45, edge_r=0.006, ao_d=0.05)
    dark = PAINT("b07a50", "6f4528", wear=0.5, edge_r=0.005, ao_d=0.05)
    objs = []

    def part(size, loc, mat=paint, rot=(0, 0, 0)):
        o = rbox(size, (0, 0, 0), mat, rot=rot, bevel=min(size) * 0.22, chip=0.5)
        o.data.transform(frame @ Matrix.Translation(Vector(loc)))
        objs.append(o)

    if kind == "fist":
        part((0.102, 0.08, 0.078), (0, -0.068, 0.0))                     # back of the hand + palm
        part((0.082, 0.05, 0.066), (0, -0.125, -0.003), dark)             # wrist
        for i, fx in enumerate((-0.0375, -0.0125, 0.0125, 0.0375)):
            L = (0.92, 1.0, 0.97, 0.86)[i]
            part((0.0235, 0.056 * L, 0.078 * (0.94 + 0.06 * L)), (fx, -0.006 + 0.012 * L, -0.002))   # curled finger
            part((0.02, 0.018, 0.02), (fx, -0.03, 0.04), dark)                                       # knuckle
        part((0.03, 0.07, 0.032), (sx * 0.058, -0.025, -0.03), rot=(0.25, 0, -sx * 0.25))           # thumb
        part((0.026, 0.03, 0.028), (sx * 0.04, 0.02, -0.042), dark)
    else:
        part((0.104, 0.1, 0.042), (0, -0.07, 0.0))
        part((0.082, 0.05, 0.05), (0, -0.135, 0.0), dark)
        for i, fx in enumerate((-0.0375, -0.0125, 0.0125, 0.0375)):
            L = (0.85, 1.0, 0.96, 0.8)[i]
            part((0.0235, 0.07 * L, 0.036), (fx, 0.0 + 0.035 * L, -0.002))
            part((0.022, 0.03, 0.034), (fx, 0.035 + 0.07 * L, -0.014), dark, rot=(0.45, 0, 0))
        part((0.032, 0.065, 0.034), (sx * 0.062, -0.05, -0.012), rot=(0, 0, -sx * 0.35))
    return objs


def frame_from(origin, axis_x, towards):
    x = Vector(axis_x).normalized()
    y = Vector(towards) - Vector(towards).dot(x) * x
    y.normalize()
    z = x.cross(y)
    m = Matrix((x, y, z)).transposed().to_4x4()
    m.translation = Vector(origin)
    return m


def arm(shoulder, wrist, roll=0.0):
    """Nutcracker forearm: faceted crimson sleeve, plum band, gold cuff with mouldings and two buttons."""
    a, b = Vector(shoulder), Vector(wrist)
    d = (b - a)
    L = d.length
    q = Vector((0, 0, 1)).rotation_difference(d.normalized()) @ Quaternion((0, 0, 1), roll)
    red = PAINT(CRIMSON, "6f4528", wear=0.55, edge_r=0.01)
    gold = BRASS(edge_r=0.006)
    plum = PAINT("33283a", "6f4528", wear=0.4)
    lathe([(0.1, 0.0), (0.104, L * 0.5), (0.096, L - 0.1), (0.093, L - 0.09)], red, a, q, seg=8)
    lathe([(0.095, L - 0.092), (0.099, L - 0.087), (0.099, L - 0.07), (0.095, L - 0.066)], plum, a, q, seg=8,
          cap_top=False, cap_bottom=False)
    lathe([(0.092, L - 0.068), (0.106, L - 0.064), (0.108, L - 0.052), (0.1, L - 0.048), (0.1, L - 0.026),
           (0.108, L - 0.02), (0.106, L - 0.008), (0.07, L - 0.004)], gold, a, q, seg=8)
    rot = q.to_matrix()
    for k, z in enumerate((L - 0.14, L - 0.22)):
        for side in (0.0,):
            ang = math.radians(22.5)
            p = a + rot @ Vector((0.104 * math.cos(ang), 0.104 * math.sin(ang), z))
            nrm = rot @ Vector((math.cos(ang), math.sin(ang), 0))
            rcyl(0.018, 0.012, p, gold, Vector((0, 0, 1)).rotation_difference(nrm), seg=8, r2=0.011)
    # a seam line of gold piping along the sleeve
    rod(a + rot @ Vector((-0.103, 0, 0.0)), a + rot @ Vector((-0.098, 0, L - 0.125)), 0.007, gold, seg=4)


def shovel_build(a, b, wide=False):
    """Tool from a (grip end) to b (blade socket). Same frames as the old models."""
    a, b = Vector(a), Vector(b)
    d = (b - a).normalized()
    wood = WOOD("8c5a33", grain=1.6, edge_r=0.006, ao_d=0.05)
    wd = WOOD("6f4528", grain=1.6, edge_r=0.006, ao_d=0.05)
    steel = STEEL(edge_r=0.006, ao_d=0.06)
    iron = IRON(edge_r=0.004)
    rod(a, b - d * 0.05, 0.022, wood, seg=8, name="shaft")
    side = d.cross(Vector((0, 0, 1))).normalized()
    g0 = a - d * 0.015
    # D grip: two cheeks, a crossbar, iron ferrule with rivets
    rod(g0, g0 - d * 0.13 + side * 0.065, 0.016, wd, seg=6)
    rod(g0, g0 - d * 0.13 - side * 0.065, 0.016, wd, seg=6)
    rod(g0 - d * 0.13 + side * 0.08, g0 - d * 0.13 - side * 0.08, 0.021, wood, seg=8)
    rod(a - d * 0.03, a + d * 0.06, 0.027, iron, seg=8)
    db = (d + Vector((0, 0, -1.3))).normalized()
    up = db.cross(side).normalized()
    # socket with straps and rivets
    rod(b - d * 0.1, b + d * 0.02, 0.03, steel, seg=8, r2=0.034)
    if wide:
        w, l = 0.62, 0.22
        basis = Matrix((side, -db, up)).transposed()
        centre = b + db * 0.01 - up * 0.08
        M = basis.to_4x4()
        M.translation = centre
        # curved pusher plate (cross-section in local yz, extruded along x)
        prof = [(0.0, -l / 2), (0.03, -l / 6), (0.035, l / 6), (0.02, l / 2), (0.008, l / 2), (0.022, l / 6),
                (0.017, -l / 6), (-0.012, -l / 2)]
        p = prism(prof, w, steel, axis="x", bevel=0.003)
        p.data.transform(M)
        e = rbox((w + 0.02, 0.03, 0.035), (0, 0, 0), iron, bevel=0.006)
        e.data.transform(M @ Matrix.Translation((0, -0.0, -l / 2)))
        rib = rbox((w * 0.92, 0.04, 0.05), (0, 0, 0), wd, bevel=0.01)
        rib.data.transform(M @ Matrix.Translation((0, 0.045, 0.03)))
        for x in (-0.27, -0.13, 0.0, 0.13, 0.27):
            nl = nail((0, 0, 0), (0, 1, 0), 0.01, iron)
            nl.data.transform(M @ Matrix.Translation((x, 0.067, 0.03)))
        for s in (-1, 1):
            rod(b - d * 0.04, centre + side * s * 0.16 + up * 0.02, 0.011, iron, seg=5)
    else:
        w, l = 0.4, 0.45
        basis = Matrix((side, up, db)).transposed()
        M = basis.to_4x4()
        M.translation = b
        t, lip = 0.014, 0.05
        bm = bmesh.new()
        sec = [(-w / 2, lip), (-w / 2 + 0.02, 0.006), (w / 2 - 0.02, 0.006), (w / 2, lip),
               (w / 2 - t, lip), (w / 2 - 0.02 - t * 0.4, 0.006 + t), (-w / 2 + 0.02 + t * 0.4, 0.006 + t), (-w / 2 + t, lip)]
        rings = []
        for k, z in enumerate((0.0, l * 0.5, l)):
            sc = (0.86, 0.97, 0.94)[k]
            sag = (0.0, -0.02, 0.0)[k]
            rings.append([bm.verts.new((x * sc, y + sag - (lip * 0.7 if k == 2 and abs(x) > w * 0.3 else 0), z))
                          for x, y in sec])
        for k in range(2):
            for i in range(8):
                j = (i + 1) % 8
                bm.faces.new([rings[k][i], rings[k][j], rings[k + 1][j], rings[k + 1][i]])
        bm.faces.new(rings[0][::-1])
        bm.faces.new(rings[2])
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=0.003, segments=1, affect="EDGES", clamp_overlap=True)
        pl = craft.from_bm(bm, steel, long=2, name="blade")
        pl.data.transform(M)
        e = rbox((w * 0.95, 0.02, 0.03), (0, 0, 0), iron, bevel=0.005)
        e.data.transform(M @ Matrix.Translation((0, 0.0, l - 0.01)))
        strap = rbox((0.07, 0.016, 0.2), (0, 0, 0), steel, bevel=0.004)
        strap.data.transform(M @ Matrix.Translation((0, 0.022, 0.08)))
        rib = rbox((0.03, 0.02, l * 0.75), (0, 0, 0), steel, bevel=0.005)
        rib.data.transform(M @ Matrix.Translation((0, 0.016, l * 0.45)))
        for z in (0.03, 0.13):
            nl = nail((0, 0, 0), (0, 1, 0), 0.011, iron)
            nl.data.transform(M @ Matrix.Translation((0, 0.032, z)))
    return d


def hands_tool(wide):
    a = (0.27, 0.45, -0.17)
    b = (0.08, 0.95, -0.3) if not wide else (0.08, 1.0, -0.36)
    d = shovel_build(a, b, wide)
    # Both fists sit ON the shaft: the fist's grip axis (local X) is exactly the shaft direction d, so the shaft
    # runs through the curled fingers. Only roll about d is allowed — any other rotation pushes the shaft out
    # through the back of the hand.
    A = Vector(a)
    rh = A + d * 0.1                                   # right hand just below the D grip
    shoulder_r = Vector((0.82, 0.4, -0.44))
    hand_mesh(frame_from(rh, d, rh - shoulder_r), "fist", sx=-1)
    arm(shoulder_r, rh + (shoulder_r - rh).normalized() * 0.15, 0.2)
    lh = A + d * 0.4                                   # left hand further down the shaft
    shoulder_l = Vector((-0.55, 0.38, -0.6))
    hand_mesh(frame_from(lh, -d, lh - shoulder_l), "fist", sx=1)
    arm(shoulder_l, lh + (shoulder_l - lh).normalized() * 0.15, -0.2)


@build("hands_shovel", 256)
def hands_shovel():
    hands_tool(False)


@build("hands_scraper", 256)
def hands_scraper():
    hands_tool(True)


def hands_bucket_any(look_id):
    """Both hands flat on the sides of the carried bucket. Bigger buckets sit lower and further out so the
    view over them stays open."""
    style, sxy, sz = BUCKET_LOOKS[look_id]
    loc = Vector((0, 0.62 + 0.2 * (sxy - 1), -0.56 - 0.42 * (sz - 1) * 0.9))
    bucket_look(look_id, loc)
    for s in (1, -1):
        h = loc + Vector((s * (0.245 * sxy), -0.02, 0.27 * sz))
        sh = Vector((s * 0.8, 0.5, -0.62))
        # palm against the bucket side, fingers pointing up and forward
        fr = frame_from(h, Vector((0, 1, 0)).cross(Vector((s, 0, 0))), (0, 0.25, 1.0))
        hand_mesh(fr, "flat", sx=-s)
        arm(sh, h + (sh - h).normalized() * 0.17, 0.0)


@build("hands_bucket", 256)
def hands_bucket():
    hands_bucket_any("")


@build("hands_bucket_big", 256)
def hands_bucket_big():
    hands_bucket_any("_big")


@build("hands_bucket_huge", 256)
def hands_bucket_huge():
    hands_bucket_any("_huge")


@build("hands_empty", 256)
def hands_empty():
    for s in (1, -1):
        h = Vector((s * 0.3, 0.5, -0.26))
        sh = Vector((s * 0.82, 0.42, -0.5))
        hand_mesh(frame_from(h, (1.0, 0.0, s * 0.35), h - sh) @ Matrix.Rotation(s * 0.25, 4, "Y") @ Matrix.Rotation(0.7, 4, "X"), "fist", sx=-s)
        arm(sh, h + (sh - h).normalized() * 0.15, 0.0)


@build("shovel", 256)
def shovel():
    shovel_build((0, -0.2, 0.8), (0, 0.0, 0.0), False)


@build("scraper", 256)
def scraper():
    shovel_build((0, -0.2, 0.8), (0, 0.0, 0.0), True)



# ================================================================= shared ornaments

def snowflake(M, r, mat, t=0.03, group="Body", w=None):
    """Carved six-armed snowflake lying in the local XY plane (thickness along local Z), centre at M."""
    w = w or r * 0.16
    for i in range(6):
        a = i * math.pi / 3
        ca, sa = math.cos(a), math.sin(a)
        o = rbox((r, w, t), (0, 0, 0), mat, rot=(0, 0, a), chip=0.3, group=group, long=0)
        o.data.transform(M @ Matrix.Translation((ca * r / 2, sa * r / 2, 0)))
        for k, f in enumerate((0.55, 0.8)):
            for sgn in (-1, 1):
                b = a + sgn * math.radians(50)
                L = r * (0.34 if k == 0 else 0.22)
                cx, cy = ca * r * f + math.cos(b) * L / 2, sa * r * f + math.sin(b) * L / 2
                o = rbox((L, w * 0.8, t * 0.9), (0, 0, 0), mat, rot=(0, 0, b), chip=0.3, group=group, long=0)
                o.data.transform(M @ Matrix.Translation((cx, cy, 0)))
    o = rcyl(w * 1.3, t * 1.15, (0, 0, 0), mat, seg=6, group=group)
    o.data.transform(M)


# ================================================================= workshop building

WS_W, WS_D, WS_H, WS_T = 14.0, 12.0, 5.0, 0.35
DOOR_W, DOOR_H = 3.0, 3.4
HW, HD = WS_W / 2, WS_D / 2
OX, OY = HW + WS_T, HD + WS_T
RISE = 3.6


def wall_frame(origin, u, n):
    u, n = Vector(u), Vector(n)
    m = Matrix((u, n, Vector((0, 0, 1)))).transposed().to_4x4()
    m.translation = Vector(origin)
    return m


def _segments(a, b, cuts):
    segs = [(a, b)]
    for c0, c1 in cuts:
        out = []
        for s0, s1 in segs:
            if c1 <= s0 or c0 >= s1:
                out.append((s0, s1))
            else:
                if c0 > s0:
                    out.append((s0, c0))
                if c1 < s1:
                    out.append((c1, s1))
        segs = out
    return [(s0, s1) for s0, s1 in segs if s1 - s0 > 0.05]


def clapboard(M, u0, u1, z0, z1, openings, mat, row_h=0.3, t=0.05, nails=None):
    """Horizontal lap siding in wall-local coords (x along the wall, y outwards, z up)."""
    z = z0
    while z < z1 - 0.05:
        h = min(row_h, z1 - z)
        zc = z + h / 2
        cuts = [(o[0], o[1]) for o in openings if o[2] < z + h and o[3] > z]
        for s0, s1 in _segments(u0, u1, cuts):
            x = s0
            while x < s1 - 0.05:
                L = min(R.uniform(1.6, 3.4), s1 - x)
                if s1 - (x + L) < 0.4:
                    L = s1 - x
                o = rbox((L - 0.012, t, h + 0.04), (0, 0, 0), mat, rot=(-0.09, 0, 0), chip=0.5, long=0)
                o.data.transform(M @ Matrix.Translation((x + L / 2, t / 2 + 0.01, zc)))
                if nails is not None:
                    for xx in (x + 0.08, x + L - 0.08):
                        nl = nail((0, 0, 0), (0, 1, 0), 0.012, nails)
                        nl.data.transform(M @ Matrix.Translation((xx, t + 0.02, zc - h * 0.25)))
                x += L
        z += row_h


def boards(M, u0, u1, ztop, z0, openings, mat, w=0.26, t=0.04, batten=None):
    """Vertical boards in wall-local coords; ztop(u) gives the top height at u."""
    x = u0
    while x < u1 - 0.03:
        ww = min(w * R.uniform(0.85, 1.15), u1 - x)
        xc = x + ww / 2
        top = ztop(xc)
        if top - z0 > 0.1:
            cuts = [(o[2], o[3]) for o in openings if o[0] < x + ww and o[1] > x]
            for s0, s1 in _segments(z0, top, cuts):
                o = rbox((ww - 0.014, t, s1 - s0), (0, 0, 0), mat, chip=0.5, long=2)
                o.data.transform(M @ Matrix.Translation((xc, t / 2, (s0 + s1) / 2)))
        if batten is not None and top - z0 > 0.3:
            o = rbox((0.06, 0.03, top - z0 - 0.05), (0, 0, 0), batten, long=2)
            o.data.transform(M @ Matrix.Translation((x + ww, t + 0.015, z0 + (top - z0 - 0.05) / 2)))
        x += ww


def window_ext(M, u, zc, wide=1.4, tall=1.5):
    """Exterior window in wall-local coords at (u, zc): glow panes, mullions, frame, sill, shutters, little roof."""
    fr = PAINT("55331f", "8c5a33", wear=0.6)
    glow = look("glow", "ffb84d", "f8e09a")
    red = PAINT(CRIMSON, "8c5a33", wear=0.6)
    green = PAINT(GREEN, "8c5a33", wear=0.6)
    gold = BRASS()

    def put(o, x, y, z):
        o.data.transform(M @ Matrix.Translation((u + x, y, zc + z)))

    put(rbox((wide, 0.06, tall), (0, 0, 0), glow, bevel=0.0, jit=0.0), 0, 0.02, 0)
    for x in (-wide / 2 - 0.08, wide / 2 + 0.08):
        put(rbox((0.16, 0.16, tall + 0.32), (0, 0, 0), fr), x, 0.1, 0)
    for z in (-tall / 2 - 0.08, tall / 2 + 0.08):
        put(rbox((wide + 0.32, 0.16, 0.16), (0, 0, 0), fr), 0, 0.1, z)
    put(rbox((0.07, 0.1, tall), (0, 0, 0), fr), 0, 0.08, 0)
    for z in (-tall / 6, tall / 6):
        put(rbox((wide, 0.1, 0.06), (0, 0, 0), fr), 0, 0.08, z)
    put(rbox((wide + 0.55, 0.32, 0.12), (0, 0, 0), red), 0, 0.2, -tall / 2 - 0.2)
    for x in (-wide / 3, 0, wide / 3):
        put(rbox((0.08, 0.14, 0.12), (0, 0, 0), red), x, 0.24, -tall / 2 - 0.3)
    # shutters (open) with a cut diamond and iron hinges
    for s in (-1, 1):
        sh_w = wide / 2 + 0.05
        for k in range(3):
            put(rbox((sh_w / 3 - 0.01, 0.05, tall + 0.1), (0, 0, 0), green, long=2), s * (wide / 2 + 0.2 + sh_w * (k + 0.5) / 3), 0.06, 0)
        for z in (-tall / 3, tall / 3):
            put(rbox((sh_w, 0.065, 0.1), (0, 0, 0), look("paint", "1d4a2c", "8c5a33")), s * (wide / 2 + 0.2 + sh_w / 2), 0.08, z)
            put(rbox((0.3, 0.02, 0.05), (0, 0, 0), IRON()), s * (wide / 2 + 0.25), 0.12, z)
        put(rbox((0.12, 0.08, 0.12), (0, 0, 0), look("glow", "ef8a2b")), s * (wide / 2 + 0.2 + sh_w / 2), 0.06, 0.1)
    # little roof
    put(rbox((wide + 0.7, 0.4, 0.08), (0, 0, 0), WOOD("6f4528"), rot=(0.35, 0, 0)), 0, 0.22, tall / 2 + 0.3)
    put(rbox((wide + 0.75, 0.06, 0.12), (0, 0, 0), red), 0, 0.4, tall / 2 + 0.21)


def door_leaf(s, hinge, ang):
    """Door leaf hinged at `hinge`, closed it spans x from 0 to -s*DOOR_W/2. Group DoorL/DoorR."""
    nm = "DoorL" if s < 0 else "DoorR"
    pivot(nm, hinge, (0, 0, ang))
    M = Matrix.Translation(Vector(hinge)) @ Matrix.Rotation(ang, 4, "Z")
    red = PAINT(CRIMSON, "8c5a33", wear=0.7)
    gold = BRASS()
    iron = IRON()
    lw, lh = DOOR_W / 2 - 0.05, DOOR_H - 0.1
    n = 4
    for i in range(n):
        x = -s * (lw * (i + 0.5) / n)
        o = rbox((lw / n - 0.015, 0.1, lh - R.uniform(0, 0.03)), (0, 0, 0), red, long=2, group=nm)
        o.data.transform(M @ Matrix.Translation((x, 0, lh / 2)))
    for z in (0.5, lh / 2, lh - 0.5):
        o = rbox((lw - 0.1, 0.05, 0.16), (0, 0, 0), look("paint", "8f1f29", "6f4528", wear=0.7), long=0, group=nm)
        o.data.transform(M @ Matrix.Translation((-s * lw / 2, -0.07, z)))
    br = rbox((math.hypot(lw - 0.2, lh / 2 - 0.5), 0.045, 0.14), (0, 0, 0), look("paint", "8f1f29", "6f4528"),
              rot=(0, -s * math.atan2(lh / 2 - 0.5, lw - 0.2), 0), group=nm, long=0)
    br.data.transform(M @ Matrix.Translation((-s * lw / 2, -0.07, lh * 0.375)))
    for z in (0.5, lh - 0.5):  # strap hinges
        o = rbox((lw * 0.75, 0.02, 0.1), (0, 0, 0), iron, bevel=0.01, group=nm, taper=(1, 1))
        o.data.transform(M @ Matrix.Translation((-s * lw * 0.375, -0.105, z)))
        for k in range(4):
            nl = nail((0, 0, 0), (0, -1, 0), 0.018, gold, group=nm)
            nl.data.transform(M @ Matrix.Translation((-s * (0.1 + k * lw * 0.2), -0.117, z)))
        o = rcyl(0.04, 0.2, (0, 0, 0), iron, group=nm, seg=6)
        o.data.transform(M @ Matrix.Translation((0, 0, z)))
    # ring handle
    o = rcyl(0.06, 0.03, (0, 0, 0), gold, rot=(math.pi / 2, 0, 0), group=nm, seg=8)
    o.data.transform(M @ Matrix.Translation((-s * (lw - 0.18), -0.06, 1.2)))
    for k in range(8):
        a0, a1 = 2 * math.pi * k / 8, 2 * math.pi * (k + 1) / 8
        r = 0.08
        o = rod((-s * (lw - 0.18) + r * math.sin(a0), -0.09, 1.1 + r * math.cos(a0)),
                (-s * (lw - 0.18) + r * math.sin(a1), -0.09, 1.1 + r * math.cos(a1)), 0.014, gold, seg=5, group=nm)
        o.data.transform(M)


@build("workshop_shell", 2048)
def workshop_shell():
    plank = WOOD("a87444", var=0.22)
    inner = WOOD("8c5a33", var=0.22)
    red = PAINT(CRIMSON, "8c5a33", wear=0.6)
    reddark = PAINT("6e1620", "55331f", wear=0.6)
    gold = BRASS()
    iron = IRON()
    stone = look("stone", "72758a", dirt_col="241c2b")
    glow = look("glow", "ffb84d", "f8e09a")
    # ---- stone plinth: one row of chunky stones around the outside (door gap left free)
    def stones(p0, p1, y_out):
        d = (Vector(p1) - Vector(p0))
        L = d.length
        u = d.normalized()
        x = 0.0
        while x < L - 0.05:
            sl = min(R.uniform(0.35, 0.7), L - x)
            c = Vector(p0) + u * (x + sl / 2)
            rot = math.atan2(u.y, u.x)
            rbox((sl - 0.03, 0.5 + R.uniform(-0.04, 0.04), 0.42 + R.uniform(-0.05, 0.03)), (c.x, c.y, 0.2), stone,
                 rot=(0, 0, rot), chip=0.9, bevel=0.05, jit=0.015)
            x += sl
    stones((-OX - 0.25, -OY - 0.25), (-DOOR_W / 2 - 0.2, -OY - 0.25), 0)
    stones((DOOR_W / 2 + 0.2, -OY - 0.25), (OX + 0.25, -OY - 0.25), 0)
    stones((OX + 0.25, -OY), (OX + 0.25, OY + 0.5), 0)
    stones((OX, OY + 0.25), (-OX - 0.5, OY + 0.25), 0)
    stones((-OX - 0.25, OY), (-OX - 0.25, -OY), 0)
    # ---- exterior walls: lap siding between corner posts
    walls = {
        "front": (wall_frame((0, -OY, 0), (1, 0, 0), (0, -1, 0)),
                  [(-DOOR_W / 2 - 0.25, DOOR_W / 2 + 0.25, -1, DOOR_H + 0.3), (-4.4 - 0.95, -4.4 + 0.95, 1.4, 3.4),
                   (4.4 - 0.95, 4.4 + 0.95, 1.4, 3.4)]),
        "back": (wall_frame((0, OY, 0), (-1, 0, 0), (0, 1, 0)), [(3.5 - 0.95, 3.5 + 0.95, 1.6, 3.6)]),
        "west": (wall_frame((-OX, 0, 0), (0, -1, 0), (-1, 0, 0)), [(2.0 - 0.95, 2.0 + 0.95, 1.6, 3.6)]),
        "east": (wall_frame((OX, 0, 0), (0, 1, 0), (1, 0, 0)), [(2.0 - 1.0, 2.0 + 1.0, 0.35, 2.1)]),
    }
    for k, (M, op) in walls.items():
        half = OX if k in ("front", "back") else OY
        clapboard(M, -half + 0.2, half - 0.2, 0.42, WS_H - 0.15, op, plank, nails=iron if k == "front" else None)
        # sill beam and top plate
        for z, hgt in ((0.47, 0.14), (WS_H - 0.05, 0.3)):
            cuts = [(o[0], o[1]) for o in op if o[2] < z + hgt / 2 and o[3] > z - hgt / 2]
            for s0, s1 in _segments(-half, half, cuts):
                o = rbox((s1 - s0, 0.2, hgt), (0, 0, 0), red if z > 1 else reddark, long=0)
                o.data.transform(M @ Matrix.Translation(((s0 + s1) / 2, 0.06, z)))
        # gold trim line under the top plate
        o = rbox((2 * half, 0.06, 0.06), (0, 0, 0), gold, long=0)
        o.data.transform(M @ Matrix.Translation((0, 0.16, WS_H - 0.24)))
        # dentils under the eave
        x = -half + 0.3
        while x < half - 0.3:
            o = rbox((0.1, 0.12, 0.12), (0, 0, 0), red, bevel=0.0, jit=0.008)
            o.data.transform(M @ Matrix.Translation((x, 0.2, WS_H - 0.36)))
            x += 0.32
    # corner and middle posts
    for x in (-1, 1):
        for y in (-1, 1):
            rbox((0.5, 0.5, WS_H + 0.1), (x * OX, y * OY, (WS_H + 0.1) / 2), red, chip=0.9, bevel=0.06)
            rbox((0.58, 0.58, 0.14), (x * OX, y * OY, 0.55), gold, bevel=0.03)
            rbox((0.58, 0.58, 0.14), (x * OX, y * OY, WS_H - 0.55), gold, bevel=0.03)
    for x in (-2.35, 2.35):
        rbox((0.34, 0.3, WS_H - 0.5), (x, -OY - 0.08, WS_H / 2 + 0.2), red, chip=0.8)
    for x, y in ((-1.2, OY + 0.08), (1.2, OY + 0.08)):
        rbox((0.3, 0.3, WS_H - 0.5), (x, y, WS_H / 2 + 0.2), red, chip=0.8)
    for x, y in ((-OX - 0.08, -0.6), (-OX - 0.08, 3.6), (OX + 0.08, -2.0), (OX + 0.08, 4.0)):
        rbox((0.3, 0.3, WS_H - 0.5), (x, y, WS_H / 2 + 0.2), red, chip=0.8)
    # windows
    window_ext(walls["front"][0], -4.4, 2.4)
    window_ext(walls["front"][0], 4.4, 2.4)
    window_ext(walls["back"][0], 3.5, 2.6)
    window_ext(walls["west"][0], 2.0, 2.6)
    # ---- interior: vertical boards on the inner faces, posts, tie beams, rafters
    inner_walls = [
        (wall_frame((0, -HD, 0), (-1, 0, 0), (0, 1, 0)), HW, [(-DOOR_W / 2, DOOR_W / 2, -1, DOOR_H)]),
        (wall_frame((0, HD, 0), (1, 0, 0), (0, -1, 0)), HW, []),
        (wall_frame((-HW, 0, 0), (0, 1, 0), (1, 0, 0)), HD, []),
        (wall_frame((HW, 0, 0), (0, -1, 0), (-1, 0, 0)), HD, [(-2.0 - 0.75, -2.0 + 0.75, 0.35, 2.0)]),
    ]
    for M, half, op in inner_walls:
        boards(M, -half, half, lambda x: WS_H, 0.0, op, inner, w=0.3)
        for z, hgt in ((0.12, 0.24), (WS_H - 0.12, 0.24)):
            cuts = [(o[0], o[1]) for o in op if o[2] < z + hgt / 2 and o[3] > z - hgt / 2]
            for s0, s1 in _segments(-half, half, cuts):
                o = rbox((s1 - s0, 0.08, hgt), (0, 0, 0), WOOD("55331f"), long=0)
                o.data.transform(M @ Matrix.Translation(((s0 + s1) / 2, 0.06, z)))
    for x in (-1, 1):
        for y in (-1, 1):
            rbox((0.3, 0.3, WS_H), (x * (HW - 0.12), y * (HD - 0.12), WS_H / 2), WOOD("55331f"), chip=0.8, bevel=0.04)
    ang = math.atan2(RISE, OX)
    for y in (-3.6, -0.2, 3.4):
        rbox((2 * HW, 0.26, 0.3), (0, y, WS_H - 0.1), WOOD("6f4528"), chip=0.9, bevel=0.04)
        rbox((0.22, 0.24, RISE - 0.3), (0, y, WS_H + (RISE - 0.3) / 2), WOOD("6f4528"), chip=0.9)
        for s in (-1, 1):
            L = math.hypot(OX, RISE)
            rbox((L, 0.22, 0.24), (s * OX / 2, y, WS_H + RISE / 2 - 0.2), WOOD("6f4528"), rot=(0, s * ang, 0), chip=0.8)
            sl = math.hypot(OX / 2, RISE / 2) * 0.6
            rbox((sl, 0.16, 0.16), (s * OX * 0.25, y, WS_H + RISE * 0.3), WOOD("55331f"),
                 rot=(0, -s * math.atan2(RISE * 0.55, OX * 0.4), 0))
            for k in range(3):  # iron plates on the joints
                pass
        for s in (-1, 1):
            rbox((0.3, 0.02, 0.3), (0, y + s * 0.13, WS_H - 0.1), iron, bevel=0.01)
            for dx in (-0.1, 0.1):
                nail((dx, y + s * 0.14, WS_H - 0.1), (0, s, 0), 0.02, gold)
    rbox((0.24, 2 * HD, 0.3), (0, 0, WS_H + RISE - 0.35), WOOD("6f4528"), chip=0.8)
    # ---- gables: vertical boards with battens, round attic window, bargeboards with dentils
    for k, (y, u, n) in enumerate(((-OY, (1, 0, 0), (0, -1, 0)), (OY, (-1, 0, 0), (0, 1, 0)))):
        M = wall_frame((0, y, 0), u, n)
        boards(M, -OX, OX, lambda x: WS_H + RISE * (1 - abs(x) / OX) - 0.05, WS_H + 0.08,
               [(-0.75, 0.75, WS_H + 1.0, WS_H + 2.5)] if True else [], WOOD("a87444", var=0.3), w=0.3, t=0.06,
               batten=WOOD("6f4528"))
        Mi = wall_frame((0, y - (-0.36 if y < 0 else 0.36) , 0), (-u[0], 0, 0), (-n[0], -n[1], 0))
        boards(Mi, -HW, HW, lambda x: WS_H + RISE * (1 - abs(x) / OX) - 0.1, WS_H, [], inner, w=0.3)
        # round window
        c = Vector((0, y + (-0.05 if y < 0 else 0.05), WS_H + 1.75))
        rcyl(0.58, 0.08, c, glow, rot=(math.pi / 2, 0, 0), seg=12, bevel=0.0)
        for i in range(12):
            a0, a1 = 2 * math.pi * i / 12, 2 * math.pi * (i + 1) / 12
            sgn = -1 if y < 0 else 1
            rod(c + Vector((0.66 * math.cos(a0), sgn * 0.06, 0.66 * math.sin(a0))),
                c + Vector((0.66 * math.cos(a1), sgn * 0.06, 0.66 * math.sin(a1))), 0.08, red, seg=6)
        for a in (0, math.pi / 4, math.pi / 2, 3 * math.pi / 4):
            rbox((1.2, 0.08, 0.06), c + Vector((0, (-0.06 if y < 0 else 0.06), 0)), PAINT("55331f"), rot=(0, a, 0))
        # bargeboards along both slopes + scallops
        sgn = -1 if y < 0 else 1
        for s in (-1, 1):
            L = math.hypot(OX + 0.8, RISE + 0.55)
            mid = Vector((s * (OX + 0.8) / 2, y + sgn * 0.62, WS_H + RISE / 2 - 0.12))
            rbox((L, 0.1, 0.32), mid, red, rot=(0, s * math.atan2(RISE + 0.55, OX + 0.8), 0), chip=0.7)
            rbox((L, 0.12, 0.06), mid + Vector((0, sgn * 0.02, 0.17)), gold, rot=(0, s * math.atan2(RISE + 0.55, OX + 0.8), 0))
            for i in range(14):
                t = (i + 0.5) / 14
                p = Vector((s * (OX + 0.8) * (1 - t), y + sgn * 0.62, WS_H - 0.55 + (RISE + 0.55) * t - 0.25))
                rbox((0.16, 0.08, 0.2), p, red, rot=(0, s * math.atan2(RISE + 0.55, OX + 0.8), 0), chip=1.0, taper=(1.6, 1))
        # finial
        top = Vector((0, y + sgn * 0.62, WS_H + RISE + 0.45))
        rcyl(0.12, 0.5, top, gold, seg=8, base=True)
        lathe([(0.0, 0.5), (0.16, 0.6), (0.18, 0.72), (0.1, 0.85), (0.02, 1.1)], gold, top, seg=8)
    # ---- roof: sarking slab + overlapping shingle rows + ridge tiles + fascia
    L = math.hypot(OX + 0.8, RISE + 0.55)
    for s in (-1, 1):
        rot = (0, s * ang, 0)
        q = Euler(rot).to_matrix().to_4x4()
        top = Vector((0, 0, WS_H + RISE + 0.15))
        M = Matrix.Translation(top) @ q  # local x runs down the slope towards s*X when multiplied by s
        rbox((L, 2 * OY + 1.2, 0.16), (s * (OX + 0.8) / 2 - s * 0.05, 0, WS_H + RISE / 2 + 0.05), WOOD("6f4528"),
             rot=rot, chip=0.3)
        # shingles: rows from the eave up
        row = 0.48
        nrows = int(L / (row * 0.9))
        dirv = Vector((s * math.cos(ang), 0, -math.sin(ang)))
        nrm = Vector((s * math.sin(ang), 0, math.cos(ang)))
        for r in range(nrows):
            dist = L - 0.25 - r * row * 0.9
            if dist < 0.2:
                break
            base = top + dirv * dist + nrm * 0.16
            yy = -(OY + 0.6)
            off = R.uniform(0, 0.4) if r % 2 else 0.0
            yy += off
            while yy < OY + 0.6:
                w = min(R.uniform(0.5, 0.95), OY + 0.6 - yy)
                if w < 0.15:
                    break
                c = base + Vector((0, yy + w / 2, 0))
                shade_k = R.random()
                col = "6e1620" if shade_k < 0.45 else ("8f1f29" if shade_k < 0.8 else "4a1018")
                rbox((row + 0.12, w - 0.03, 0.06), c, look("paint", col, "55331f", wear=0.8, var=0.25),
                     rot=(0, s * (ang + 0.07), 0), chip=0.0, bevel=0.0, jit=0.012)
                yy += w
        # fascia along the eave
        e = top + dirv * (L - 0.05) + nrm * 0.0
        rbox((0.12, 2 * OY + 1.3, 0.3), e + Vector((s * 0.02, 0, -0.08)), red, chip=0.5)
        rbox((0.06, 2 * OY + 1.3, 0.06), e + Vector((s * 0.08, 0, 0.06)), gold)
    yy = -(OY + 0.6)
    while yy < OY + 0.6:
        w = min(0.62, OY + 0.65 - yy)
        prism([(-0.32, -0.05), (0.32, -0.05), (0.0, 0.2)], w - 0.02, reddark,
              loc=(0, yy + w / 2, WS_H + RISE + 0.3), axis="y", bevel=0.02)
        yy += w
    # ---- chimney: brick stack, stone cap, two pots
    brick = look("brick", "8f1f29", "46384a", bh=0.13, bw=0.28)
    rbox((1.0, 1.0, 3.4), (-3.2, 2.5, WS_H + 2.45), brick, long=2, chip=0.4, bevel=0.03)
    rbox((1.25, 1.25, 0.18), (-3.2, 2.5, WS_H + 4.12), stone, bevel=0.04)
    rbox((1.12, 1.12, 0.14), (-3.2, 2.5, WS_H + 4.28), stone, bevel=0.03)
    for dx in (-0.22, 0.22):
        lathe([(0.15, 0), (0.15, 0.32), (0.18, 0.36), (0.18, 0.42), (0.12, 0.42)], look("paint", "c85a1e", "6f4528"),
              (-3.2 + dx, 2.5, WS_H + 4.35), seg=8)
    # ---- door: brass frame with rivets, keystone lintel, wall lanterns
    for s in (-1, 1):
        rbox((0.24, WS_T + 0.16, DOOR_H), (s * (DOOR_W / 2 + 0.12), -(HD + WS_T / 2), DOOR_H / 2), gold, chip=0.6)
        for z in (0.3, 1.2, 2.1, 3.0):
            nail((s * (DOOR_W / 2 + 0.12), -(OY + 0.085), z), (0, -1, 0), 0.025, iron)
    rbox((DOOR_W + 0.5, WS_T + 0.2, 0.3), (0, -(HD + WS_T / 2), DOOR_H + 0.15), gold, chip=0.6)
    rbox((0.36, 0.3, 0.46), (0, -(OY + 0.05), DOOR_H + 0.2), red, taper=(1.4, 1), chip=0.6)
    for x in (-DOOR_W / 2 + 0.2, DOOR_W / 2 - 0.2):
        nail((x, -(OY + 0.1), DOOR_H + 0.15), (0, -1, 0), 0.03, iron)
    for s in (-1, 1):
        door_leaf(s, (s * DOOR_W / 2, -(OY + 0.05), 0), s * math.radians(-105))
        # wall lantern on a bracket
        lx = s * 2.05
        rbox((0.06, 0.4, 0.06), (lx, -OY - 0.25, 3.75), iron)
        rbox((0.06, 0.06, 0.3), (lx, -OY - 0.04, 3.62), iron)
        rbox((0.26, 0.26, 0.05), (lx, -OY - 0.42, 3.62), gold)
        rbox((0.2, 0.2, 0.3), (lx, -OY - 0.42, 3.44), glow, bevel=0.0)
        for dx in (-0.1, 0.1):
            for dy in (-0.1, 0.1):
                rbox((0.03, 0.03, 0.32), (lx + dx, -OY - 0.42 + dy, 3.44), gold, bevel=0.005)
        rbox((0.26, 0.26, 0.04), (lx, -OY - 0.42, 3.27), gold)
        rbox((0.28, 0.28, 0.14), (lx, -OY - 0.42, 3.7), gold, taper=(0.3, 0.3))
    # ---- sign above the door: arched board, carved frame, gear emblem, iron brackets
    sy = -(OY + 0.16)
    prof = [(-2.1, -0.5), (2.1, -0.5), (2.1, 0.3), (1.4, 0.48), (0.0, 0.58), (-1.4, 0.48), (-2.1, 0.3)]
    prism([(x * 1.07, z * 1.07 + 0.0) for x, z in prof][::-1], 0.08, red, loc=(0, sy + 0.08, WS_H + 0.8), axis="y")
    prism(prof[::-1], 0.1, WOOD("8c5a33"), loc=(0, sy, WS_H + 0.8), axis="y")
    for x, z in prof:
        nail((x * 0.93, sy - 0.06, WS_H + 0.8 + z * 0.85), (0, -1, 0), 0.03, gold)
    gc = Vector((0, sy - 0.08, WS_H + 0.85))
    rcyl(0.3, 0.08, gc, gold, rot=(math.pi / 2, 0, 0), seg=10)
    rcyl(0.1, 0.12, gc, iron, rot=(math.pi / 2, 0, 0), seg=6)
    for i in range(10):
        a = i * 2 * math.pi / 10
        rbox((0.12, 0.08, 0.1), gc + Vector((0.34 * math.cos(a), 0, 0.34 * math.sin(a))), gold, rot=(0, -a, 0))
    for x in (-1.15, 1.15):  # carved snowflakes either side of the gear
        snowflake(Matrix.Translation((x, sy - 0.07, WS_H + 0.8)) @ Matrix.Rotation(math.pi / 2, 4, "X"), 0.36,
                  look("paint", CREAM, "8c5a33", wear=0.5), t=0.05)
    # ---- intake hatch (east wall): riveted iron frame, dark mouth, chute, gauge, lid (HatchLid)
    hx = OX + 0.3
    # the frame overlaps the wall cut (y 1..3, z 0.35..2.1) on every side: no slit into the room
    for z in (0.42, 2.03):
        rbox((0.6, 2.2, 0.26), (hx, 2.0, z), iron, chip=0.6)
    for y in (1.08, 2.92):
        rbox((0.6, 0.3, 1.9), (hx, y, 1.22), iron, chip=0.6)
    for y in (1.08, 2.92):
        for z in (0.6, 1.0, 1.4, 1.8):
            nail((hx + 0.31, y, z), (1, 0, 0), 0.025, gold)
    # open mouth: a dark shaft running through the wall, the furnace glow deep at its back
    shaft = look("flat", "17131c")
    sx0, sx1 = OX - WS_T + 0.03, hx + 0.3          # shaft from the inner wall face out to the frame face
    for y in (1.27, 2.73):
        rbox((sx1 - sx0, 0.06, 1.28), ((sx0 + sx1) / 2, y, 1.22), shaft, bevel=0.0)
    for z in (0.57, 1.87):
        rbox((sx1 - sx0, 1.5, 0.06), ((sx0 + sx1) / 2, 2.0, z), shaft, bevel=0.0)
    rbox((0.04, 1.44, 1.24), (sx0, 2.0, 1.22), look("flat", "0d0a10"), bevel=0.0)
    rbox((0.03, 1.3, 0.22), (sx0 + 0.03, 2.0, 0.72), glow, bevel=0.0)
    cm = Matrix.Translation((hx + 0.65, 2.0, 0.6)) @ Matrix.Rotation(math.radians(-20), 4, "Y")
    for o in (rbox((1.0, 1.6, 0.06), (0, 0, 0), STEEL(), chip=0.4),
              rbox((1.0, 0.08, 0.2), (0, -0.82, 0.08), iron), rbox((1.0, 0.08, 0.2), (0, 0.82, 0.08), iron)):
        o.data.transform(cm)
    for y in (-0.5, 0.0, 0.5):
        o = rbox((0.08, 1.6, 0.03), (0, 0, 0), iron)
        o.data.transform(cm @ Matrix.Translation((0.3 * y * 2, 0, 0.04)))
    gpos = Vector((hx + 0.32, 3.4, 2.2))
    rcyl(0.25, 0.08, gpos, gold, rot=(0, math.pi / 2, 0), seg=10)
    rcyl(0.2, 0.1, gpos, look("paint", CREAM, "c4935e"), rot=(0, math.pi / 2, 0), seg=10, bevel=0.0)
    rbox((0.04, 0.03, 0.18), gpos + Vector((0.06, 0.04, 0.03)), look("flat", "17131c"), rot=(0.7, 0, 0))
    rod(gpos + Vector((0, 0, -0.25)), gpos + Vector((0, 0, -0.75)), 0.04, iron, seg=6)
    lid_p = Vector((hx + 0.32, 2.0, 2.17))
    lid_r = (0, math.radians(-115), 0)          # propped up over the mouth like an awning
    pivot("HatchLid", lid_p, lid_r)
    LM = Matrix.Translation(lid_p) @ Euler(lid_r).to_matrix().to_4x4()
    for i in range(4):
        o = rbox((0.08, 0.37, 1.1), (0, 0, 0), red, group="HatchLid", long=2)
        o.data.transform(LM @ Matrix.Translation((0.05, -0.56 + i * 0.375, -0.55)))
    for z in (-0.25, -0.85):
        o = rbox((0.03, 1.5, 0.1), (0, 0, 0), iron, group="HatchLid")
        o.data.transform(LM @ Matrix.Translation((0.105, 0, z)))
    o = rcyl(0.05, 1.6, (0, 0, 0), iron, rot=(math.pi / 2, 0, 0), group="HatchLid", seg=6)
    o.data.transform(LM)
    o = rcyl(0.07, 0.04, (0, 0, 0), gold, rot=(0, math.pi / 2, 0), group="HatchLid", seg=8)
    o.data.transform(LM @ Matrix.Translation((0.12, 0, -0.95)))



# ================================================================= presents, books

def bow(M, size, rib, group="Body"):
    """Ribbon bow on top of a present: two teardrop loops, a knot and two cut tails. size ~ loop length."""
    L = size
    t = L * 0.28
    prof = [(0.0, 0.0), (0.45 * L, 0.12 * L), (0.88 * L, 0.42 * L), (0.82 * L, 0.78 * L), (0.55 * L, 0.88 * L),
            (0.28 * L, 0.6 * L), (0.08 * L, 0.2 * L)]
    for s in (-1, 1):
        pts = [(s * x, z) for x, z in prof]
        if s < 0:
            pts = pts[::-1]
        o = prism(pts, t, rib, axis="y", bevel=min(0.01, t * 0.15), group=group)
        o.data.transform(M @ Matrix.Rotation(s * 0.25, 4, "Z"))
        tail = rbox((t * 0.9, 0.02 * L / 0.2, L * 0.75), (0, 0, 0), rib, rot=(0, s * 0.7, 0), group=group)
        tail.data.transform(M @ Matrix.Rotation(s * 0.5 + 1.2, 4, "Z") @ Matrix.Translation((s * L * 0.3, 0, L * 0.02)))
    k = rbox((t * 1.3, t * 1.3, t * 1.1), (0, 0, t * 0.3), rib, group=group, chip=0.6)
    k.data.transform(M)


def present_geo(size, paper, rib, M=None, group="Body", lid=True):
    M = M or Matrix.Identity(4)
    sx, sy, sz = size
    rw = 0.16 * min(sx, sy)
    parts = [rbox((sx, sy, sz * (0.84 if lid else 1.0)), (0, 0, sz * (0.42 if lid else 0.5)), paper, group=group,
                  bevel=min(sx, sy, sz) * 0.05)]
    if lid:
        parts.append(rbox((sx + 0.025, sy + 0.025, sz * 0.2), (0, 0, sz * 0.9), paper, group=group,
                          bevel=min(sx, sy, sz) * 0.04))
    parts.append(rbox((sx + 0.04, rw, sz + 0.03), (0, 0, sz / 2), rib, group=group, bevel=0.006))
    parts.append(rbox((rw, sy + 0.04, sz + 0.03), (0, 0, sz / 2), rib, group=group, bevel=0.006))
    for o in parts:
        o.data.transform(M)
    bow(M @ Matrix.Translation((0, 0, sz + 0.012)) @ Matrix.Rotation(R.uniform(-0.4, 0.4), 4, "Z"),
        min(sx, sy) * 0.42, rib, group=group)


def paper(kind, col, col2):
    if kind == "stripes":
        return look("candy", col, col2, stripe=0.12, twist=1.0, duty=0.7, edge_r=0.008, gloss=0.06)
    if kind == "dots":
        return look("dots", col, col2, dot_scale=10.0, dot_r=0.16, edge_r=0.008)
    return look("paint", col, shade_hex(col, 0.7), wear=0.3, edge_r=0.008)


def shade_hex(h, k):
    return craft.shade(h, k)


def RIB(col):
    return look("paint", col, shade_hex(col, 0.6), wear=0.25, edge_r=0.006, ao_d=0.06)


@build("present_red", 256)
def present_red():
    present_geo((0.6, 0.6, 0.5), paper("dots", CRIMSON, CREAM), RIB(GOLD))


@build("present_green", 256)
def present_green():
    present_geo((0.8, 0.7, 0.6), paper("stripes", GREEN, "1d4a2c"), RIB(CRIMSON))


@build("present_cream", 256)
def present_cream():
    present_geo((0.45, 0.45, 0.65), paper("stripes", CREAM, "cf4a44"), RIB(CRIMSON))


def book(M, h, t, d, col, group="Body"):
    cover = look("paint", col, "55331f", wear=0.6, edge_r=0.004, ao_d=0.04)
    pages = look("flat", "edcfb0", edge_r=0.003, ao_d=0.03)
    gold = BRASS(edge_r=0.003)
    parts = [rbox((t - 0.012, d - 0.012, h - 0.016), (0, 0.006, 0), pages, bevel=0.002, group=group),
             rbox((0.006, d, h), (-t / 2 + 0.003, 0, 0), cover, bevel=0.002, group=group),
             rbox((0.006, d, h), (t / 2 - 0.003, 0, 0), cover, bevel=0.002, group=group),
             rbox((t, 0.012, h), (0, -d / 2 + 0.002, 0), cover, bevel=0.004, group=group)]
    for z in (-h * 0.32, h * 0.32):
        parts.append(rbox((t + 0.004, 0.014, 0.012), (0, -d / 2 - 0.001, z), gold, bevel=0.002, group=group))
    parts.append(rbox((t * 0.6, 0.012, h * 0.16), (0, -d / 2 - 0.002, h * 0.05), look("paint", CREAM, "55331f"),
                      bevel=0.002, group=group))
    for o in parts:
        o.data.transform(M)


# ================================================================= interior props

@build("shelf", 512)
def shelf():
    """Wall shelf 2.4 x 0.5 x 2.2, front -Y: carved frame, back boards, presents, books, jars, a toy drum."""
    w = WOOD("8c5a33")
    wd = WOOD("6f4528")
    red = PAINT(CRIMSON, "8c5a33", wear=0.6)
    gold = BRASS()
    for x in (-1.12, 1.12):
        rbox((0.08, 0.46, 2.12), (x, 0.0, 1.06), w, long=2, chip=0.7)
        rbox((0.12, 0.5, 0.12), (x, -0.0, 0.06), wd)
    rbox((2.4, 0.5, 0.08), (0, 0, 2.16), wd, long=0, chip=0.8)
    rbox((2.34, 0.06, 0.12), (0, -0.23, 2.07), red, long=0)
    for i in range(12):
        rbox((0.08, 0.05, 0.06), (-1.05 + i * 0.19, -0.255, 1.98), red, bevel=0.0, jit=0.004)
    plank_panel(2.16, 2.1, 0.03, (0, 0.215, 1.08), wd, rot=(0, 0, math.pi), n=9)
    for z in (0.1, 0.8, 1.5):
        rbox((2.16, 0.42, 0.05), (0, 0.0, z), w, long=0, chip=0.6)
        rbox((2.16, 0.04, 0.08), (0, -0.21, z + 0.015), red, long=0)
        for x in (-0.7, 0.7):
            rbox((0.04, 0.05, 0.12), (x, 0.17, z - 0.08), wd)
    for x in (-1.12, 1.12):  # brass corner caps
        rbox((0.1, 0.1, 0.06), (x, -0.22, 2.12), gold)
    # contents
    tops = (0.125, 0.825, 1.525)
    palette = [(CRIMSON, GOLD, "dots"), (GREEN, CRIMSON, "stripes"), (CREAM, CRIMSON, "stripes"), ("1d4a2c", GOLD, "plain"),
               (GOLD, CRIMSON, "plain"), ("8f1f29", CREAM, "dots"), (PLUM, GOLD, "dots")]
    layouts = [["p", "p", "b", "p"], ["b", "p", "j", "p"], ["p", "d", "b", "p"]]
    for zi, z in enumerate(tops):
        x = -1.02
        for item in layouts[zi]:
            if x > 0.9:
                break
            if item == "p":
                sw = R.uniform(0.32, 0.46)
                sh = R.uniform(0.26, 0.42) if zi < 2 else R.uniform(0.24, 0.36)
                c, r, k = R.choice(palette)
                present_geo((sw, R.uniform(0.28, 0.34), sh), paper(k, c, CREAM if k != "plain" else c), RIB(r),
                            Matrix.Translation((x + sw / 2, -0.02, z)) @ Matrix.Rotation(R.uniform(-0.15, 0.15), 4, "Z"))
                x += sw + 0.05
            elif item == "b":
                n = R.randint(5, 7)
                for k in range(n):
                    t = R.uniform(0.04, 0.07)
                    h = R.uniform(0.26, 0.36) if zi < 2 else R.uniform(0.24, 0.3)
                    lean = 0.0 if k < n - 1 else 0.3
                    col = R.choice([CRIMSON, "1d4a2c", "33283a", "6e1620", "96691c", "2c3763"])
                    book(Matrix.Translation((x + t / 2 + (h * 0.15 if lean else 0), -0.02, z + h / 2 - (0.01 if lean else 0)))
                         @ Matrix.Rotation(-lean, 4, "Y"), h, t, 0.24, col)
                    x += t + 0.004
                x += 0.08
            elif item == "j":  # jar of acorns / sweets
                for k in range(2):
                    lathe([(0.08, 0), (0.09, 0.02), (0.09, 0.18), (0.06, 0.21), (0.06, 0.24)],
                          look("flat", "a9b3dc", wear=0.8), (x + 0.1 + k * 0.2, 0.0, z), seg=8)
                    rcyl(0.07, 0.04, (x + 0.1 + k * 0.2, 0.0, z + 0.25), red, seg=8, base=True)
                    lathe([(0.075, 0.03), (0.075, 0.12), (0.0, 0.14)], look("paint", "c08a26", "6f4528"),
                          (x + 0.1 + k * 0.2, 0.0, z), seg=8, cap_bottom=True)
                x += 0.45
            elif item == "d":  # toy drum
                rcyl(0.15, 0.2, (x + 0.16, 0, z), look("candy", CRIMSON, CREAM, stripe=0.1, twist=3.0), seg=10, base=True)
                for zz in (0.0, 0.2):
                    rcyl(0.158, 0.03, (x + 0.16, 0, z + zz), gold, seg=10, base=True)
                rod((x + 0.05, -0.1, z + 0.24), (x + 0.3, -0.05, z + 0.28), 0.01, wd, seg=5)
                x += 0.38


@build("counter", 512)
def counter():
    """Shop counter 3.6 x 1.06 x 1.05 (front -Y): plank top with a moulded lip, panelled front with crimson
    pilasters, crimson runner with a carved snowflake and gold fringe, bell, open ledger, snow globe."""
    w = WOOD("8c5a33")
    wl = WOOD("a87444")
    wd = WOOD("6f4528")
    red = PAINT(CRIMSON, "8c5a33", wear=0.65)
    gold = BRASS()
    # top: three planks + front lip
    for i, y in enumerate((-0.33, 0.0, 0.33)):
        rbox((3.6 - R.uniform(0, 0.03), 0.33, 0.07), (0, y, 1.0), wl, long=0, chip=0.8)
    rbox((3.6, 0.08, 0.09), (0, -0.5, 0.985), wd, long=0, chip=0.8)
    rbox((3.5, 0.05, 0.06), (0, -0.43, 0.92), wd, long=0)
    # carcass: back, sides, kick plinth
    plank_panel(3.4, 0.86, 0.04, (0, 0.38, 0.5), wd, n=12)
    for x in (-1.72, 1.72):
        plank_panel(0.8, 0.86, 0.05, (x, 0, 0.5), w, rot=(0, 0, math.pi / 2), n=3)
    rbox((3.44, 0.82, 0.1), (0, 0.0, 0.05), WOOD("55331f"), long=0)
    # front: four bays with raised panels between pilasters
    xs = [-1.7, -0.85, 0.0, 0.85, 1.7]
    for i in range(4):
        x0, x1 = xs[i] + 0.09, xs[i + 1] - 0.09
        cx, bw = (x0 + x1) / 2, x1 - x0
        rbox((bw, 0.04, 0.78), (cx, -0.38, 0.52), w, long=2)
        rbox((bw - 0.16, 0.05, 0.56), (cx, -0.4, 0.52), wl, long=2, chip=0.6)
        for z in (0.2, 0.84):
            rbox((bw, 0.06, 0.06), (cx, -0.41, z), wd, long=0)
        for x in (x0 + 0.03, x1 - 0.03):
            rbox((0.06, 0.06, 0.64), (x, -0.41, 0.52), wd, long=2)
    for x in xs:
        rbox((0.18, 0.12, 0.88), (x, -0.4, 0.5), red, long=2, chip=0.8)
        rbox((0.24, 0.16, 0.08), (x, -0.41, 0.9), gold, chip=0.5)
        rbox((0.24, 0.16, 0.1), (x, -0.41, 0.1), gold, chip=0.5)
        nail((x, -0.47, 0.75), (0, -1, 0), 0.025, gold)
    # runner: over the top and down the front, swallowtail end, gold border and fringe, carved snowflake
    cloth = look("cloth", "8f1f29", rows=140.0)
    gtrim = look("cloth", "dca93a", rows=200.0)
    rx = 0.55
    rbox((0.9, 1.04, 0.015), (rx, -0.01, 1.043), cloth, bevel=0.004)
    prof = [(-0.45, 0.0), (0.45, 0.0), (0.45, -0.62), (0.0, -0.78), (-0.45, -0.62)]
    prism([(x + rx, z + 1.04) for x, z in prof], 0.018, cloth, loc=(0, -0.535, 0), axis="y", bevel=0.004)
    for s in (-1, 1):
        rbox((0.05, 0.022, 0.62), (rx + s * 0.39, -0.548, 0.73), gtrim, bevel=0.003)
        rbox((0.05, 1.04, 0.02), (rx + s * 0.39, -0.01, 1.052), gtrim, bevel=0.003)
        rbox((math.hypot(0.45, 0.16), 0.022, 0.05), (rx + s * 0.225, -0.548, 0.36), gtrim,
             rot=(0, -s * math.atan2(0.16, 0.45), 0), bevel=0.003)
    for i in range(10):  # fringe tassels along the V
        t = i / 9
        x = -0.43 + 0.86 * t
        z = 1.04 - 0.62 - 0.16 * (1 - abs(x) / 0.45)
        rbox((0.03, 0.02, 0.07), (rx + x, -0.548, z - 0.04), gold, bevel=0.004)
    snowflake(Matrix.Translation((rx, -0.555, 0.66)) @ Matrix.Rotation(math.pi / 2, 4, "X"), 0.2,
              look("paint", CREAM, "b98a70", wear=0.3, edge_r=0.004), t=0.02)
    # brass bell
    bx = -0.75
    rcyl(0.07, 0.02, (bx, -0.15, 1.04), wd, seg=8, base=True)
    lathe([(0.075, 1.06), (0.07, 1.075), (0.05, 1.12), (0.02, 1.14), (0.0, 1.145)], gold, (bx, -0.15, 0), seg=8)
    rcyl(0.012, 0.04, (bx, -0.15, 1.14), gold, seg=6, base=True)
    # open ledger with a ribbon
    lm = Matrix.Translation((-0.25, -0.05, 1.043)) @ Matrix.Rotation(0.2, 4, "Z")
    for s in (-1, 1):
        for o in (rbox((0.26, 0.34, 0.012), (s * 0.13, 0, 0.006), look("paint", "6e1620", "55331f")),
                  rbox((0.24, 0.32, 0.03), (s * 0.125, 0, 0.026), look("flat", "edcfb0", wear=0.2), rot=(0, s * 0.06, 0))):
            o.data.transform(lm)
    o = rbox((0.02, 0.2, 0.004), (0.0, -0.22, 0.04), RIB(CRIMSON))
    o.data.transform(lm)
    # snow globe: wooden base, brass ring, glass dome with a tiny house
    gx = 0.95
    lathe([(0.11, 1.04), (0.12, 1.06), (0.1, 1.11), (0.085, 1.12)], wd, (gx, -0.1, 0), seg=10)
    rcyl(0.09, 0.02, (gx, -0.1, 1.12), gold, seg=10, base=True)
    prof = [(0.07, 1.135)] + [(0.13 * math.sin(a), 1.25 - 0.13 * math.cos(a)) for a in
                              [math.radians(v) for v in (40, 70, 100, 130, 160, 180)]]
    lathe([(max(r, 0.0), z) for r, z in prof], look("flat", "a9b3dc", wear=0.9), (gx, -0.1, 0), seg=10)
    rbox((0.06, 0.06, 0.05), (gx, -0.1, 1.17), look("paint", "c4935e", "8c5a33"))
    rbox((0.07, 0.07, 0.03), (gx, -0.1, 1.205), red, taper=(0.1, 1.0))


@build("chalkboard", 256)
def chalkboard():
    """2.44 x 1.54 board, front -Y, origin at the board centre (RateLabel sits 6 cm in front)."""
    rbox((2.2, 0.04, 1.3), (0, 0.0, 0), look("slate", "12301f", dirt_col="17131c"), bevel=0.004)
    fr = WOOD("8c5a33")
    for s in (-1, 1):
        rbox((0.13, 0.1, 1.54), (s * 1.155, 0.01, 0), fr, long=2, chip=0.8)
        rbox((2.44, 0.1, 0.13), (0, 0.01, s * 0.705), fr, long=0, chip=0.8)
        for z in (-0.705, 0.705):
            nail((s * 1.155, -0.045, z), (0, -1, 0), 0.02, BRASS())
    rbox((2.2, 0.17, 0.045), (0, -0.07, -0.69), WOOD("6f4528"), long=0)
    rbox((0.13, 0.025, 0.025), (0.55, -0.1, -0.655), look("flat", CREAM), rot=(0, 0, 0.3))
    rbox((0.08, 0.025, 0.025), (0.75, -0.11, -0.655), look("flat", "cf4a44"), rot=(0, 0, -0.5))
    rbox((0.16, 0.06, 0.05), (-0.7, -0.09, -0.64), look("cloth", "edcfb0"))
    rbox((0.12, 0.05, 0.025), (-0.7, -0.09, -0.6), WOOD("6f4528"))
    rod((-0.7, 0.03, 0.78), (0.0, 0.03, 1.0), 0.008, look("cloth", "c4935e"), seg=4)
    rod((0.7, 0.03, 0.78), (0.0, 0.03, 1.0), 0.008, look("cloth", "c4935e"), seg=4)
    nail((0, 0.0, 1.0), (0, -1, 0), 0.02, IRON())


@build("table_lantern", 256)
def table_lantern():
    """Lantern 0.59 tall, glass centre z 0.21-0.26: brass frame, glowing panes, candle, vented cap, ring."""
    gold = BRASS(edge_r=0.006, ao_d=0.05)
    dark = IRON(edge_r=0.005, ao_d=0.05)
    rbox((0.3, 0.3, 0.04), (0, 0, 0.02), gold)
    for sx in (-1, 1):
        for sy in (-1, 1):
            rbox((0.05, 0.05, 0.03), (sx * 0.12, sy * 0.12, 0.005), dark)
            rbox((0.035, 0.035, 0.34), (sx * 0.115, sy * 0.115, 0.21), gold, bevel=0.006)
    rbox((0.26, 0.26, 0.03), (0, 0, 0.055), gold)
    rbox((0.2, 0.2, 0.3), (0, 0, 0.215), look("glow", "ffb84d", "f0c85a"), bevel=0.0, jit=0.0)
    rcyl(0.035, 0.12, (0, 0, 0.07), look("flat", "f6e6cf"), seg=6, base=True)
    for s in (-1, 1):  # cross bars on the panes
        rbox((0.21, 0.01, 0.015), (0, s * 0.105, 0.215), dark, bevel=0.002)
        rbox((0.01, 0.21, 0.015), (s * 0.105, 0, 0.215), dark, bevel=0.002)
    rbox((0.28, 0.28, 0.035), (0, 0, 0.385), gold)
    rbox((0.26, 0.26, 0.1), (0, 0, 0.45), gold, taper=(0.35, 0.35))
    for i in range(4):
        a = i * math.pi / 2
        rbox((0.06, 0.02, 0.03), (0.09 * math.cos(a), 0.09 * math.sin(a), 0.44), dark, rot=(0, 0, a + math.pi / 2), bevel=0.004)
    rcyl(0.04, 0.03, (0, 0, 0.5), gold, seg=8, base=True)
    for k in range(8):
        a0, a1 = 2 * math.pi * k / 8, 2 * math.pi * (k + 1) / 8
        rod((0.045 * math.cos(a0), 0, 0.56 + 0.03 * math.sin(a0)), (0.045 * math.cos(a1), 0, 0.56 + 0.03 * math.sin(a1)),
            0.009, gold, seg=4)


@build("banner", 256)
def banner():
    """Hanging crimson banner 1.2 x 2.4, swallowtail, gold border + fringe, carved snowflake; rod 1.6 wide."""
    red = look("cloth", "8f1f29", rows=110.0)
    gtrim = look("cloth", "dca93a", rows=200.0)
    gold = BRASS()
    prof = [(-0.6, 0), (-0.6, -2.0), (-0.6, -2.4), (0, -1.95), (0.6, -2.4), (0.6, -2.0), (0.6, 0)]
    o = prism(prof[::-1], 0.035, red, axis="y", bevel=0.006)
    for v in o.data.vertices:   # gentle cloth sway
        v.co.y += 0.025 * math.sin(v.co.z * 2.6 + v.co.x * 3.0)
    for s in (-1, 1):
        rbox((0.07, 0.05, 2.0), (s * 0.53, -0.03, -1.06), gtrim, bevel=0.004, long=2)
        L = math.hypot(0.6, 0.45)
        rbox((L, 0.05, 0.07), (s * 0.3, -0.03, -2.17), gtrim, rot=(0, s * math.atan2(0.45, 0.6), 0), bevel=0.004)
    rbox((1.2, 0.06, 0.12), (0, -0.03, -0.12), gtrim, bevel=0.004)
    for i in range(7):
        for s in (-1, 1):
            t = (i + 0.5) / 7
            rbox((0.035, 0.03, 0.09), (s * 0.6 * t, -0.004, -1.95 - 0.45 * t - 0.06), gold, bevel=0.005)
    snowflake(Matrix.Translation((0, -0.05, -1.0)) @ Matrix.Rotation(math.pi / 2, 4, "X"), 0.4,
              look("paint", CREAM, "b98a70", wear=0.3), t=0.03)
    rod((-0.74, 0, 0.05), (0.74, 0, 0.05), 0.035, WOOD("6f4528"), seg=8)
    for s in (-1, 1):
        lathe([(0.035, 0), (0.05, 0.02), (0.05, 0.04), (0.0, 0.06)], gold, (s * 0.74, 0, 0.05),
              rot=(0, s * math.pi / 2, 0), seg=8)
        rod((s * 0.45, 0, 0.05), (s * 0.45, 0, -0.1), 0.012, gold, seg=5)
        # tassel cord
        rod((s * 0.66, 0, 0.03), (s * 0.66, 0, -0.35), 0.008, gtrim, seg=4)
        lathe([(0.0, -0.5), (0.03, -0.47), (0.035, -0.4), (0.015, -0.35)], gold, (s * 0.66, 0, 0), seg=6)


@build("gear", 256)
def gear(r=0.8, teeth=12):
    """Brass gear (in the XZ plane, axle along Y), radius ~0.96 incl. teeth."""
    gold = BRASS(edge_r=0.01)
    dark = look("metal", "96691c", hi="dca93a", dirt_col="3b2418")
    prof = []
    n = teeth
    for i in range(n):
        a = 2 * math.pi * i / n
        for da, rr in ((-0.32, r), (-0.2, r + 0.16), (0.2, r + 0.16), (0.32, r)):
            aa = a + da * 2 * math.pi / n
            prof.append((rr * math.cos(aa), rr * math.sin(aa)))
    ring_o = prism(prof, 0.16, gold, axis="y", bevel=0.015)
    # hollow: inner rim as a separate ring of boxes, spokes, hub, bolts
    inner = r * 0.72
    for i in range(16):
        a0 = 2 * math.pi * i / 16
        rbox((2 * math.pi * inner / 16 + 0.02, 0.2, 0.1), (inner * math.cos(a0 + math.pi / 16), 0, inner * math.sin(a0 + math.pi / 16)),
             dark, rot=(0, -(a0 + math.pi / 16) + math.pi / 2, 0))
    for i in range(5):
        a = 2 * math.pi * i / 5
        rbox((inner, 0.12, 0.12), (inner / 2 * math.cos(a), 0, inner / 2 * math.sin(a)), gold, rot=(0, -a, 0))
    rcyl(r * 0.24, 0.24, (0, 0, 0), dark, rot=(math.pi / 2, 0, 0), seg=10)
    rcyl(r * 0.1, 0.3, (0, 0, 0), IRON(), rot=(math.pi / 2, 0, 0), seg=6)
    for i in range(5):
        a = 2 * math.pi * (i + 0.5) / 5
        nail((r * 0.16 * math.cos(a), -0.12, r * 0.16 * math.sin(a)), (0, -1, 0), 0.025, IRON())
    # face plate cut: darken the disc between rim and hub by a thin recessed disc
    prof2 = [(inner * math.cos(2 * math.pi * k / 20), inner * math.sin(2 * math.pi * k / 20)) for k in range(20)]
    prism(prof2, 0.06, look("metal", "6b4a14", hi="c08a26", dirt_col="241c2b"), axis="y", bevel=0.0)


def _ccw(profile):
    """prism() wants the profile counter-clockwise."""
    s = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(profile, profile[1:] + profile[:1]))
    return profile if s > 0 else profile[::-1]


@build("clock_face", 256)
def clock_face():
    """Clock dial for the town tower, radius 1.04, front -Y, centre at the origin. Three nodes: Dial (still),
    Hour and Minute (hands, origin on the axle, pointing up at 12; Godot turns them about the dial normal).
    The cream face glows a little, like a lit clock at night (GLOW below)."""
    up = (math.pi / 2, 0, 0)   # lathe/cylinder axis Z -> -Y (towards the viewer)
    rcyl(1.04, 0.06, (0, 0.04, 0), look("paint", PLUM, "241c2b", wear=0.3), up, seg=24, group="Dial")
    rcyl(0.92, 0.05, (0, 0, 0), look("glow", "edcfb0", CREAM), up, seg=24, bevel=0.0, group="Dial")
    lathe([(0.9, -0.01), (1.0, -0.01), (1.03, 0.04), (1.0, 0.075), (0.9, 0.06), (0.9, -0.01)],
          BRASS(edge_r=0.01), rot=up, seg=24, cap_top=False, cap_bottom=False, group="Dial")
    ink = look("paint", "3b2418", "17131c", wear=0.2, edge_r=0.004)
    red = look("paint", CRIMSON, "6e1620", wear=0.3, edge_r=0.004)
    for k in range(12):
        a = k * math.pi / 6
        big = k % 3 == 0
        r = 0.74 if big else 0.77
        rbox((0.1 if big else 0.055, 0.025, 0.24 if big else 0.15), (math.sin(a) * r, -0.035, math.cos(a) * r),
             red if big else ink, rot=(0, a, 0), bevel=0.006, chip=0.0, group="Dial")
    for k in range(60):   # minute dots between the hour marks
        if k % 5:
            a = k * math.pi / 30
            rbox((0.025, 0.02, 0.025), (math.sin(a) * 0.84, -0.033, math.cos(a) * 0.84), ink, bevel=0.0, chip=0.0,
                 group="Dial")
    hand = look("metal", "241c2b", hi="6b5a70", dirt_col="17131c", edge_r=0.006)
    hour = [(-0.05, -0.14), (0.05, -0.14), (0.045, 0.3), (0.11, 0.37), (0.0, 0.52), (-0.11, 0.37), (-0.045, 0.3)]
    prism(_ccw(hour), 0.03, hand, loc=(0, -0.065, 0), axis="y", bevel=0.006, group="Hour")
    minute = [(-0.035, -0.18), (0.035, -0.18), (0.03, 0.64), (0.075, 0.69), (0.0, 0.82), (-0.075, 0.69), (-0.03, 0.64)]
    prism(_ccw(minute), 0.03, hand, loc=(0, -0.1, 0), axis="y", bevel=0.006, group="Minute")
    rcyl(0.075, 0.05, (0, -0.13, 0), BRASS(edge_r=0.008), up, seg=8, group="Minute")
    for g in ("Dial", "Hour", "Minute"):
        pivot(g, (0, 0, 0))


GLOW = {"clock_face": 0.8}


@build("workbench", 512)
def workbench():
    w = WOOD("a87444")
    wd = WOOD("6f4528")
    iron = IRON()
    for i, y in enumerate((-0.3, 0.0, 0.3)):
        rbox((2.4 - R.uniform(0, 0.04), 0.3, 0.1), (0, y, 0.9), w, long=0, chip=0.9)
    for x in (-1.08, 1.08):
        for y in (-0.36, 0.36):
            rbox((0.13, 0.13, 0.85), (x, y, 0.425), wd, long=2, chip=0.8)
        rbox((0.1, 0.72, 0.1), (x, 0, 0.2), wd, long=1)
        rbox((0.1, 0.72, 0.12), (x, 0, 0.78), wd, long=1)
    for y in (-0.36, 0.36):
        rbox((2.1, 0.08, 0.12), (0, y, 0.78), wd, long=0)
    plank_panel(2.1, 0.7, 0.04, (0, 0, 0.26), w, rot=(math.pi / 2, 0, 0), n=4, vertical=False)
    # drawer with brass pull
    rbox((0.6, 0.05, 0.14), (0.5, -0.43, 0.77), w, long=0)
    rbox((0.14, 0.04, 0.03), (0.5, -0.47, 0.77), BRASS())
    # vice at the left end
    rbox((0.1, 0.3, 0.14), (-1.17, -0.3, 0.88), iron)
    rbox((0.22, 0.12, 0.2), (-1.0, -0.47, 0.88), wd)
    rod((-1.0, -0.6, 0.86), (-1.0, -0.3, 0.86), 0.02, iron, seg=6)
    rod((-1.1, -0.6, 0.86), (-0.9, -0.6, 0.86), 0.015, iron, seg=5)
    # tools and toy parts
    rod((-0.2, -0.25, 0.97), (0.15, -0.15, 0.97), 0.022, wd, seg=6)
    rbox((0.06, 0.18, 0.07), (0.17, -0.15, 0.97), iron)
    saw = rbox((0.5, 0.11, 0.008), (-0.55, 0.12, 0.955), STEEL(), taper=(1, 0.6))
    rbox((0.12, 0.05, 0.09), (-0.83, 0.12, 0.98), WOOD("8f1f29"))
    for i, (x, y, r, c) in enumerate(((0.45, -0.05, 0.12, CRIMSON), (0.72, 0.2, 0.09, GOLD), (0.5, 0.25, 0.09, GOLD))):
        rcyl(r, 0.05, (x, y, 0.95), look("paint", c, "a87444"), seg=10, base=True)
        rcyl(r * 0.3, 0.07, (x, y, 0.95), wd, seg=6, base=True)
    # half-carved toy soldier lying down
    rbox((0.1, 0.32, 0.1), (0.95, -0.15, 1.0), WOOD("c4935e"), rot=(0, 0, 0.3), chip=1.0)
    rbox((0.12, 0.1, 0.12), (0.89, -0.3, 1.0), look("paint", CRIMSON, "c4935e"), rot=(0, 0, 0.3))
    for k in range(10):  # shavings
        rbox((0.06, 0.02, 0.008), (R.uniform(0.6, 1.1), R.uniform(-0.35, 0.0), 0.952), WOOD("c4935e"),
             rot=(0, 0, R.uniform(0, 3)), bevel=0.0)


@build("pipe_set", 256)
def pipe_set():
    """Copper pipe 4 m up from the furnace with flanged joints and a valve wheel facing -Y (x extent +-0.22)."""
    cu = look("metal", "c85a1e", hi="f0c85a", dirt_col="3b2418", spots=0.6)
    gold = BRASS()
    rod((0, 0, 0), (0, 0, 4.0), 0.14, cu, seg=10)
    for z in (0.05, 1.0, 2.5, 3.8):
        rcyl(0.22, 0.12, (0, 0, z), gold, seg=10, base=True)
        for i in range(6):
            a = 2 * math.pi * (i + 0.5) / 6
            nail((0.18 * math.cos(a), 0.18 * math.sin(a), z + 0.125), (0, 0, 1), 0.02, IRON())
    # valve
    rod((0, -0.12, 1.6), (0, -0.32, 1.6), 0.05, gold, seg=8)
    vc = Vector((0, -0.34, 1.6))
    for k in range(10):
        a0, a1 = 2 * math.pi * k / 10, 2 * math.pi * (k + 1) / 10
        rod(vc + Vector((0.2 * math.cos(a0), 0, 0.2 * math.sin(a0))) * 0.98,
            vc + Vector((0.2 * math.cos(a1), 0, 0.2 * math.sin(a1))) * 0.98, 0.025, look("paint", CRIMSON, "6f4528"), seg=5)
    for k in range(3):
        a = 2 * math.pi * k / 3
        rod(vc, vc + Vector((0.19 * math.cos(a), 0, 0.19 * math.sin(a))), 0.018, look("paint", CRIMSON, "6f4528"), seg=5)
    # pressure gauge
    rod((0, 0.1, 2.9), (0, 0.0, 2.9), 0.03, gold, seg=6)


@build("window_interior", 256)
def window_interior():
    """Night window seen from inside, 1.6 x 2.0: arched frame, 3x4 panes of dark blue glass, sill."""
    night = look("glow", "1e2749", "2c3763")
    fr = WOOD("6f4528")
    rbox((1.4, 0.04, 1.86), (0, 0.0, -0.02), night, bevel=0.0, jit=0.0)
    for x in (-0.75, 0.75):
        rbox((0.12, 0.12, 1.86), (x, -0.03, -0.08), fr, long=2, chip=0.8)
    # arched head: segments
    for k in range(7):
        a0, a1 = math.pi * k / 7, math.pi * (k + 1) / 7
        p0 = Vector((0.75 * math.cos(a0), -0.03, 0.82 + 0.17 * math.sin(a0)))
        p1 = Vector((0.75 * math.cos(a1), -0.03, 0.82 + 0.17 * math.sin(a1)))
        rbox(((p1 - p0).length + 0.04, 0.12, 0.12), (p0 + p1) / 2, fr, rot=(0, -math.atan2(p1.z - p0.z, p1.x - p0.x), 0))
    for x in (-0.25, 0.25):
        rbox((0.05, 0.08, 1.8), (x, -0.03, -0.05), fr, long=2)
    for z in (-0.5, 0.0, 0.5):
        rbox((1.4, 0.08, 0.05), (0, -0.03, z), fr, long=0)
    rbox((1.62, 0.12, 0.1), (0, -0.03, -0.96), fr, long=0)
    rbox((1.62, 0.2, 0.06), (0, -0.07, -0.92), WOOD("8c5a33"), long=0, chip=0.8)
    for x in (-0.6, 0.6):
        for z in (-0.95, 0.85):
            nail((x, -0.09, z), (0, -1, 0), 0.015, IRON())


def conveyor_belt():
    """Belt quad, not baked: UV v runs along the length (1 tile = 2.2 m); material tex_belt (Godot overrides it)."""
    L, W, top = 5.0, 1.1, 0.92
    bm = bmesh.new()
    uv = bm.loops.layers.uv.verify()
    v = [bm.verts.new(p) for p in [(-W / 2, 0, top), (W / 2, 0, top), (W / 2, L, top), (-W / 2, L, top)]]
    f = bm.faces.new(v)
    for l, (a, b) in zip(f.loops, [(0, 0), (1, 0), (1, L / 2.2), (0, L / 2.2)]):
        l[uv].uv = (a, b)
    bm.normal_update()
    me = bpy.data.meshes.new("Belt")
    bm.to_mesh(me)
    m = bpy.data.materials.new("belt")
    m.use_nodes = True
    t = m.node_tree.nodes.new("ShaderNodeTexImage")
    t.image = bpy.data.images.load(os.path.join(craft.ROOT, "assets", "textures", "belt.png"))
    t.interpolation = "Closest"
    m.node_tree.links.new(t.outputs["Color"], m.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    me.materials.append(m)
    belt = bpy.data.objects.new("Belt", me)
    bpy.context.scene.collection.objects.link(belt)


@build("conveyor", 512, post=conveyor_belt)
def conveyor():
    """Conveyor 5.0 m along +Y, belt top z 0.92, width 1.1 (Belt quad added after the bake)."""
    L, W, top = 5.0, 1.1, 0.92
    iron = IRON()
    gold = BRASS()
    wd = WOOD("6f4528")
    for s in (-1, 1):
        x = s * (W / 2 + 0.07)
        rbox((0.04, L, 0.3), (x + s * 0.05, L / 2, top - 0.1), iron, long=1)
        rbox((0.12, L, 0.035), (x, L / 2, top + 0.04), iron, long=1)
        rbox((0.12, L, 0.035), (x, L / 2, top - 0.24), iron, long=1)
        rbox((0.16, L + 0.02, 0.04), (x, L / 2, top + 0.075), gold, long=1, chip=0.5)
        for i in range(16):
            nail((x + s * 0.075, 0.15 + i * (L - 0.3) / 15, top + 0.0), (s, 0, 0), 0.016, gold)
        for i in range(7):
            y = 0.3 + i * (L - 0.6) / 6
            rcyl(0.14, 0.05, (x + s * 0.12, y, top - 0.1), gold, rot=(0, math.pi / 2, 0), seg=10)
            for k in range(8):
                a = 2 * math.pi * k / 8
                rbox((0.05, 0.05, 0.04), (x + s * 0.12, y + 0.16 * math.cos(a), top - 0.1 + 0.16 * math.sin(a)), gold,
                     rot=(a, 0, 0), bevel=0.006)
            rcyl(0.05, 0.08, (x + s * 0.16, y, top - 0.1), iron, rot=(0, math.pi / 2, 0), seg=6)
    # rollers under the belt edge (visible ends) and the underside
    for i in range(12):
        y = 0.15 + i * (L - 0.3) / 11
        rcyl(0.05, W, (0, y, top - 0.06), STEEL(), rot=(0, math.pi / 2, 0), seg=8)
    rbox((W, L, 0.05), (0, L / 2, top - 0.16), look("metal", "33283a", hi="72758a"), long=1)
    # legs: wooden trestles with diagonal braces and iron feet
    for y in (0.3, L / 2, L - 0.3):
        for s in (-1, 1):
            rbox((0.13, 0.13, top - 0.2), (s * (W / 2 + 0.05), y, (top - 0.2) / 2), wd, long=2, chip=0.8)
            rbox((0.2, 0.2, 0.05), (s * (W / 2 + 0.05), y, 0.025), iron)
        rbox((W + 0.1, 0.1, 0.1), (0, y, 0.25), wd, long=0)
        rbox((math.hypot(W, 0.45), 0.06, 0.08), (0, y, 0.48), wd, rot=(0, math.atan2(0.45, W), 0))
    # entry plate with brass rivets and a hazard of painted stripes
    rbox((W + 0.36, 0.35, 0.3), (0, -0.1, top - 0.12), look("candy", GOLD, "241c2b", stripe=0.14, twist=1.0, duty=0.5), chip=0.6)
    for x in (-0.7, -0.35, 0.0, 0.35, 0.7):
        nail((x, -0.28, top - 0.05), (0, -1, 0), 0.02, iron)



# ================================================================= town props

def CANDY(stripe=0.3, twist=0.0):
    return look("candy", CRIMSON, "f6e6cf", stripe=stripe, twist=twist, duty=0.5, edge_r=0.01, gloss=0.12)


def arc_pts(cx, cz, r, a0, a1, n, y=0.0):
    return [(cx + r * math.cos(a0 + (a1 - a0) * i / n), y, cz + r * math.sin(a0 + (a1 - a0) * i / n)) for i in range(n + 1)]


def hanging_lantern(c, scale=1.0):
    """Lantern whose glass centre is at c: brass frame, glowing panes with bars, pyramid roof, finial ring."""
    g = BRASS(edge_r=0.008)
    d = IRON(edge_r=0.006)
    k = scale
    def B(size, off, mat, **kw):
        return rbox(tuple(v * k for v in size), c + Vector(off) * k, mat, **kw)
    B((0.22, 0.22, 0.32), (0, 0, 0), look("glow", "ffb84d", "f0c85a"), bevel=0.0, jit=0.0)
    for sx in (-1, 1):
        for sy in (-1, 1):
            B((0.04, 0.04, 0.38), (sx * 0.125, sy * 0.125, 0), g, bevel=0.008)
    for s in (-1, 1):
        B((0.23, 0.012, 0.016), (0, s * 0.112, 0.0), d, bevel=0.003)
        B((0.012, 0.23, 0.016), (s * 0.112, 0, 0.0), d, bevel=0.003)
    B((0.32, 0.32, 0.05), (0, 0, 0.19), g)
    B((0.3, 0.3, 0.16), (0, 0, 0.29), g, taper=(0.25, 0.25))
    B((0.08, 0.08, 0.06), (0, 0, 0.39), d)
    B((0.3, 0.3, 0.05), (0, 0, -0.19), g)
    B((0.18, 0.18, 0.1), (0, 0, -0.26), g, taper=(1.6, 1.6))
    B((0.05, 0.05, 0.06), (0, 0, -0.33), d)
    pts = arc_pts(c.x, c.z + 0.47 * k, 0.05 * k, 0, 2 * math.pi, 8, c.y)
    tube(pts, 0.012 * k, g, seg=5, caps=False)


@build("lamp_post", 256)
def lamp_post():
    """Candy-cane lamp post 3.9 m. Lantern glass centre at (-0.64, 0, 2.95) (light offset in build_scenes)."""
    candy = CANDY(stripe=0.34, twist=0.9)
    g = BRASS()
    d = look("paint", "1d4a2c", "4d4f5c", wear=0.6)
    lathe([(0.26, 0.0), (0.27, 0.08), (0.23, 0.12), (0.2, 0.2), (0.21, 0.26), (0.15, 0.3)], d, seg=8)
    lathe([(0.16, 0.3), (0.17, 0.36), (0.12, 0.42), (0.13, 0.48), (0.1, 0.52)], g, seg=8)
    for i in range(4):  # scroll feet
        a = i * math.pi / 2 + math.pi / 4
        rbox((0.12, 0.06, 0.18), (0.22 * math.cos(a), 0.22 * math.sin(a), 0.12), d, rot=(0, 0, a), taper=(0.4, 1))
    path = [(0, 0, 0.45)] + [(0, 0, 0.45 + 2.85 * i / 12) for i in range(1, 13)]
    path += arc_pts(-0.32, 3.3, 0.32, 0, math.pi * 0.98, 10)[1:]
    tube(path, 0.105, candy, seg=10)
    rcyl(0.13, 0.06, (0, 0, 3.0), g, seg=10, base=True)
    rcyl(0.13, 0.06, (0, 0, 1.2), g, seg=10, base=True)
    # holly sprig at the bend
    for k, a in enumerate((0.3, 1.4, 2.6)):
        rbox((0.16, 0.05, 0.02), (0.05 * math.cos(a), 0.11, 3.08 + 0.05 * math.sin(a)), look("paint", GREEN, "1d4a2c"),
             rot=(math.pi / 2, a, 0), taper=(0.3, 1))
    for k in range(3):
        rcyl(0.025, 0.03, (0.02 * k - 0.02, 0.13, 3.06 + 0.02 * (k % 2)), look("paint", "cf4a44", "6e1620"),
             rot=(math.pi / 2, 0, 0), seg=6)
    lx = -0.64
    rod((lx, 0, 3.58), (lx, 0, 3.42), 0.02, IRON(), seg=5)
    hanging_lantern(Vector((lx, 0, 2.95)))


@build("bench", 256)
def bench():
    """Park bench 1.8 m: wooden slats, cast-iron scrolled ends with armrests; backrest top ~1.0 m."""
    w = WOOD("a87444")
    iron = look("paint", "241c2b", "4d4f5c", wear=0.5)
    gold = BRASS()
    for i in range(3):
        rbox((1.8, 0.14, 0.05), (0, -0.17 + i * 0.16, 0.45), w, long=0, chip=0.9)
    for i in range(3):
        rbox((1.8, 0.05, 0.12), (0, 0.24 + i * 0.012, 0.62 + i * 0.15), w, long=0, chip=0.9, rot=(-0.15, 0, 0))
    for x in (-0.78, 0.78):
        prism([(-0.22, 0.0), (-0.16, 0.0), (-0.12, 0.4), (0.16, 0.4), (0.2, 0.0), (0.26, 0.0), (0.24, 0.43),
               (0.3, 1.0), (0.24, 1.0), (0.19, 0.46), (-0.2, 0.46)], 0.06, iron, loc=(x, 0, 0), axis="x", bevel=0.01)
        rbox((0.08, 0.46, 0.05), (x, -0.06, 0.66), w, long=1)
        prism([(-0.22, 0.42), (-0.2, 0.66), (-0.15, 0.66), (-0.17, 0.42)], 0.05, iron, loc=(x, 0, 0), axis="x", bevel=0.008)
        for z in (0.45, 0.75, 0.9):
            nail((x + (0.035 if x > 0 else -0.035), 0.22, z), (1 if x > 0 else -1, 0, 0), 0.015, gold)
    rbox((1.5, 0.04, 0.04), (0, 0.0, 0.2), iron, long=0)


@build("fence", 256)
def fence():
    """2 m picket fence segment along X, origin middle bottom."""
    cream = PAINT(CREAM, "a87444", wear=0.6)
    red = PAINT(CRIMSON, "8c5a33", wear=0.6)
    g = BRASS()
    for i in range(6):
        x = -0.72 + i * 0.288
        h = 0.86 + R.uniform(-0.02, 0.02)
        prism([(-0.065, 0.0), (0.065, 0.0), (0.065, h), (0.0, h + 0.12), (-0.065, h)], 0.045, cream,
              loc=(x, 0, 0), axis="y", bevel=0.008)
    for s in (-1, 1):
        rbox((0.11, 0.11, 0.95), (s * 0.94, 0.02, 0.475), red, long=2, chip=0.8)
        lathe([(0.06, 0.95), (0.08, 0.99), (0.07, 1.03), (0.0, 1.06)], g, (s * 0.94, 0.02, 0), seg=8)
    for z in (0.25, 0.68):
        rbox((1.8, 0.05, 0.09), (0, 0.05, z), red, long=0, chip=0.7)
        for i in range(6):
            nail((-0.72 + i * 0.288, -0.03, z), (0, -1, 0), 0.01, IRON())


@build("candy_cane_big", 256)
def candy_cane_big():
    """Decorative 2.26 m candy cane, hook towards +X, with a green ribbon bow."""
    path = [(0, 0, 0.0)] + [(0, 0, 1.8 * i / 10) for i in range(1, 11)]
    path += arc_pts(0.34, 1.8, 0.34, math.pi, math.pi * 0.02, 10)[1:]
    tube(path, 0.135, CANDY(stripe=0.38, twist=1.0), seg=10)
    rib = RIB(GREEN)
    rcyl(0.145, 0.08, (0, 0, 1.25), rib, seg=10, base=True)
    bow(Matrix.Translation((0, -0.14, 1.29)) @ Matrix.Rotation(math.pi / 2, 4, "X"), 0.16, rib)


@build("lollipop", 256)
def lollipop():
    """Giant swirl lollipop 2.57 m: striped stick, swirl disc with a rim, ribbon bow at the neck."""
    rod((0, 0, 0), (0, 0, 1.62), 0.06, look("candy", CREAM, "edcfb0", stripe=0.2, twist=1.0, gloss=0.05), seg=8)
    sw = look("swirl", CRIMSON, CREAM, arms=4.0, curl=7.0, edge_r=0.01)
    rcyl(0.5, 0.14, (0, 0, 2.05), sw, rot=(math.pi / 2, 0, 0), seg=14)
    tube(arc_pts(0, 2.05, 0.5, 0, 2 * math.pi, 16), 0.04, look("paint", "cf4a44", "8f1f29"), seg=6, caps=False)
    rib = RIB(GREEN)
    rcyl(0.07, 0.06, (0, 0, 1.5), rib, seg=8, base=True)
    bow(Matrix.Translation((0, -0.07, 1.54)) @ Matrix.Rotation(math.pi / 2, 4, "X"), 0.12, rib)


@build("sled", 256)
def sled():
    """Wooden cargo sled 1.8 x 0.9, front -Y; tow point (0, -1.15, 0.35)."""
    w = WOOD("a87444")
    red = PAINT(CRIMSON, "8c5a33", wear=0.6)
    g = BRASS()
    for s in (-1, 1):
        x = s * 0.38
        path = [(x, 0.85, 0.03), (x, 0.4, 0.02), (x, -0.4, 0.02), (x, -0.72, 0.05)]
        path += [(x, -0.85 - 0.18 * math.sin(a), 0.2 - 0.18 * math.cos(a)) for a in [i * math.pi / 6 for i in range(1, 7)]]
        path += [(x, -0.92, 0.38), (x, -0.82, 0.32)]
        tube(path, 0.03, g, seg=6)
        for y in (-0.5, 0.0, 0.5):
            rbox((0.05, 0.07, 0.24), (x, y, 0.15), WOOD("6f4528"), long=2)
            nail((x, y - 0.04, 0.06), (0, -1, 0), 0.012, IRON())
    for i in range(6):
        rbox((0.92, 0.27, 0.05), (0, -0.7 + i * 0.28, 0.29), w, long=0, chip=0.8)
    for s in (-1, 1):
        rbox((0.06, 1.7, 0.28), (s * 0.45, 0, 0.47), red, long=1, chip=0.8)
        rbox((0.08, 1.72, 0.05), (s * 0.45, 0, 0.63), g, long=1)
        for y in (0.0,):
            snowflake(Matrix.Translation((s * 0.485, y, 0.47)) @ Matrix.Rotation(s * math.pi / 2, 4, "Y"), 0.11,
                      look("paint", CREAM, "8c5a33"), t=0.012)
    for y in (-0.84, 0.84):
        rbox((0.96, 0.06, 0.28), (0, y, 0.47), red, long=0, chip=0.8)
        rbox((1.0, 0.08, 0.05), (0, y, 0.63), g, long=0)
    for s in (-1, 1):
        for y in (-0.84, 0.84):
            rbox((0.1, 0.1, 0.36), (s * 0.45, y, 0.47), WOOD("6f4528"), chip=0.9)
    tube([(-0.2, -0.87, 0.42), (-0.1, -1.0, 0.38), (0.0, -1.15, 0.35), (0.1, -1.0, 0.38), (0.2, -0.87, 0.42)], 0.018,
         look("cloth", "c4935e", rows=60.0), seg=5)


@build("acorn", 256)
def acorn():
    body = look("wood", "c08a26", grain=0.5, wear=0.8)
    cap = look("brick", "6f4528", "3b2418", bh=0.045, bw=0.07)
    lathe([(0.0, 0.0), (0.06, 0.01), (0.14, 0.05), (0.2, 0.12), (0.225, 0.22), (0.23, 0.3), (0.22, 0.38)], body, seg=10)
    lathe([(0.2, 0.34), (0.26, 0.38), (0.27, 0.44), (0.23, 0.51), (0.15, 0.55), (0.05, 0.57), (0.0, 0.575)], cap, seg=10)
    tube([(0, 0, 0.55), (0.01, 0.0, 0.62), (0.04, 0.02, 0.68)], 0.025, WOOD("55331f"), seg=6)


def hopper(name, size):
    sx, sy, sz = size
    snow = look("snow", "eef1fb", ao_d=0.1)
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=6, y_segments=6, size=0.5)
    rbox((sx, sy, sz), (0, 0, sz / 2), snow, group=name, chip=0.6, bevel=0.03)
    for k in range(7):
        w = R.uniform(0.3, 0.55)
        rbox((sx * w, sy * w, sz * 0.5), (R.uniform(-0.25, 0.25) * sx, R.uniform(-0.25, 0.25) * sy, sz + sz * 0.12),
             snow, group=name, rot=(R.uniform(-0.2, 0.2), R.uniform(-0.2, 0.2), R.uniform(0, 3)), chip=1.0, bevel=0.06)
    rbox((sx * 0.55, sy * 0.55, sz * 0.4), (0, 0, sz * 1.15), snow, group=name, chip=1.0, bevel=0.05)
    bm.free()


@build("hopper_snowplow", 128)
def hopper_snowplow():
    hopper("hopper_snowplow", (1.0, 0.9, 0.45))


@build("hopper_bulldozer", 128)
def hopper_bulldozer():
    hopper("hopper_bulldozer", (1.4, 1.1, 0.6))


@build("hopper_sled", 128)
def hopper_sled():
    hopper("hopper_sled", (0.84, 1.6, 0.3))


# ================================================================= machine moving parts

def track_unit(name, length, height, width, loc):
    """Caterpillar track: cleated belt around a stadium path, road wheels, sprocket; origin at its centre."""
    pivot(name, loc)
    o = Vector(loc)
    r = height / 2
    iron = IRON()
    rubber = look("metal", "33283a", hi="72758a", dirt_col="17131c", spots=0.2)
    g = BRASS()
    path = []
    for i in range(9):
        a = math.pi / 2 + i * math.pi / 8
        path.append((-length / 2 + r + r * math.cos(a), r * math.sin(a)))
    for i in range(9):
        a = -math.pi / 2 + i * math.pi / 8
        path.append((length / 2 - r + r * math.cos(a), r * math.sin(a)))
    per = sum(math.dist(path[i], path[(i + 1) % len(path)]) for i in range(len(path)))
    n = int(per / 0.16)
    # walk the path, one cleat every per/n
    segs = [(path[i], path[(i + 1) % len(path)]) for i in range(len(path))]
    t = 0.0
    step = per / n
    acc = 0.0
    for a, b in segs:
        L = math.dist(a, b)
        while t <= acc + L:
            f = (t - acc) / L
            y, z = a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f
            ang = math.atan2(b[1] - a[1], b[0] - a[0])
            nrm = Vector((0, -math.sin(ang), math.cos(ang)))
            c = o + Vector((0, y, z)) - nrm * 0.0
            rbox((width, step * 0.86, 0.05), c, rubber, rot=(ang, 0, 0), group=name, chip=0.4, bevel=0.012)
            rbox((width * 0.9, 0.035, 0.035), c - Vector((0, -math.sin(ang), math.cos(ang))) * -0.035, iron,
                 rot=(ang, 0, 0), group=name, bevel=0.006)
            t += step
        acc += L
    nw = 4
    for i in range(nw):
        y = -length / 2 + r + i * (length - 2 * r) / (nw - 1)
        for s in (-1, 1):
            rcyl(r * 0.72, 0.06, o + Vector((s * (width / 2 + 0.035), y, 0)), g, rot=(0, math.pi / 2, 0), seg=10, group=name)
            rcyl(r * 0.3, 0.1, o + Vector((s * (width / 2 + 0.06), y, 0)), iron, rot=(0, math.pi / 2, 0), seg=6, group=name)
            for k in range(5):
                a = 2 * math.pi * k / 5
                nail(o + Vector((s * (width / 2 + 0.07), y + r * 0.5 * math.cos(a), r * 0.5 * math.sin(a))), (s, 0, 0), 0.018,
                     iron, group=name)
    rbox((width * 0.6, length - 2 * r, height * 0.5), o, iron, group=name)


def plow_blade(name, width, height, paint_col, loc, arms=0.6):
    """Curved blade in front (-Y) with ribs and a bolted cutting edge. Pivot (origin) at the hinge behind it."""
    pivot(name, loc)
    o = Vector(loc)
    h = height / 2
    pc = PAINT(paint_col, "4d4f5c", wear=0.7)
    iron = IRON()
    steel = STEEL()
    front = [(-arms - 0.12, -h), (-arms + 0.02, -h * 0.2), (-arms + 0.0, h * 0.45), (-arms - 0.16, h)]
    back = [(y + 0.08, z) for y, z in front][::-1]
    p = prism(front + back, width, pc, axis="x", bevel=0.015, group=name)
    p.data.transform(Matrix.Translation(o))
    for x in (-0.4, -0.15, 0.15, 0.4):
        rib = prism([(-arms + 0.08, -h * 0.85), (-arms + 0.2, -h * 0.6), (-arms + 0.2, h * 0.5), (-arms + 0.06, h * 0.85)],
                    0.05, iron, axis="x", bevel=0.008, group=name)
        rib.data.transform(Matrix.Translation(o + Vector((x * width, 0, 0))))
    rbox((width + 0.04, 0.12, 0.1), o + Vector((0, -arms - 0.1, -h + 0.05)), steel, group=name)
    for i in range(9):
        nail(o + Vector((-width / 2 + 0.1 + i * (width - 0.2) / 8, -arms - 0.165, -h + 0.05)), (0, -1, 0), 0.02, iron,
             group=name)
    rbox((width + 0.06, 0.1, 0.08), o + Vector((0, -arms - 0.13, h - 0.02)), pc, group=name)
    for s in (-1, 1):
        rbox((0.1, arms, 0.1), o + Vector((s * width * 0.3, -arms / 2, 0)), iron, group=name)
        rod(o + Vector((s * width * 0.3, -0.05, 0.12)), o + Vector((s * width * 0.3, -arms + 0.1, 0.25)), 0.035, steel,
            group=name, seg=6)
        rcyl(0.07, 0.14, o + Vector((s * width * 0.3, 0, 0)), steel, rot=(0, math.pi / 2, 0), group=name, seg=8)
        nail(o + Vector((s * width * 0.3, -arms - 0.0, 0.0)), (0, -1, 0), 0.04, look("metal", "c08a26"), group=name)


@build("snowplow_parts", 512)
def snowplow_parts():
    track_unit("TrackL", 2.2, 0.55, 0.36, (-0.99, 0, 0.275))
    track_unit("TrackR", 2.2, 0.55, 0.36, (0.99, 0, 0.275))
    plow_blade("Blade", 2.4, 0.8, CRIMSON, (0, -1.15, 0.45), arms=0.5)


@build("bulldozer_parts", 512)
def bulldozer_parts():
    track_unit("TrackL", 3.3, 0.8, 0.5, (-0.95, 0, 0.4))
    track_unit("TrackR", 3.3, 0.8, 0.5, (0.95, 0, 0.4))
    plow_blade("Blade", 2.8, 1.2, GOLD, (0, -1.75, 0.65), arms=0.65)


# ================================================================= market stall

def ico(r, loc, mat, sc=(1, 1, 1), rot=(0, 0, 0), group="Body", spiky=True):
    """Faceted ball (icosahedron), scaled per axis."""
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=1 if r > 0.2 else 0, radius=r)
    for v in bm.verts:
        k = R.uniform(0.7, 1.45) if spiky else 1.0
        v.co = Vector((v.co.x * sc[0] * k, v.co.y * sc[1] * k, v.co.z * sc[2] * k))
    craft._jitter(bm, r * 0.08)
    return craft.from_bm(bm, mat, loc, rot, group=group, name="ico")


def flat_flake(M, r, mat, t=0.02):
    """Cheap carved snowflake: three crossing bars with two pairs of twigs per arm, in local XY, normal local Z."""
    w = r * 0.18
    for i in range(3):
        o = rbox((2 * r, w, t), (0, 0, 0), mat, rot=(0, 0, i * math.pi / 3), bevel=0.003, chip=0.0, long=0)
        o.data.transform(M)
    for i in range(6):
        a = i * math.pi / 3
        for sgn in (-1, 1):
            b = a + sgn * math.radians(55)
            L = r * 0.36
            cx = math.cos(a) * r * 0.58 + math.cos(b) * L / 2
            cy = math.sin(a) * r * 0.58 + math.sin(b) * L / 2
            o = rbox((L, w * 0.8, t * 0.9), (cx, cy, 0), mat, rot=(0, 0, b), bevel=0.0, jit=0.0, long=0)
            o.data.transform(M)


def ginger_profile(h):
    half = [(0.0, 0.33), (0.07, 0.0), (0.26, 0.0), (0.22, 0.4), (0.24, 0.5), (0.44, 0.55), (0.46, 0.71), (0.21, 0.74),
            (0.12, 0.78), (0.17, 0.86), (0.15, 0.96), (0.07, 1.01)]
    right = [(x * h, z * h) for x, z in half]
    left = [(-x * h, z * h) for x, z in reversed(half[1:])]
    return right + [(0.0, 1.02 * h)] + left


def gingerbread_man(M, h, group="Body"):
    """Iced gingerbread man standing in the local XZ plane, face to local -Y, feet at the origin."""
    t = h * 0.12
    dough = look("paint", "a8642e", "6f4528", wear=0.4, edge_r=0.006, ao_d=0.04)
    icing = look("flat", "f6e6cf", wear=0.2, edge_r=0.003, ao_d=0.02)
    o = prism(ginger_profile(h), t, dough, axis="y", bevel=0.008 if h > 0.3 else 0.0, group=group, jit=0.0)
    o.data.transform(M)
    f = -t / 2 - 0.004
    bits = [((-0.05, 0.87), 0.022), ((0.05, 0.87), 0.022), ((0.0, 0.62), 0.03), ((0.0, 0.5), 0.03)]
    for (x, z), s in bits:
        o = rbox((s * h, 0.012, s * h), (x * h, f, z * h), icing, bevel=0.0, jit=0.0)
        o.data.transform(M)
    for x, z, a in ((0.0, 0.8, 0.0), (-0.36, 0.63, 1.45), (0.36, 0.63, 1.45), (-0.17, 0.08, 0.0), (0.17, 0.08, 0.0)):
        o = rbox((0.17 * h if a == 0 else 0.13 * h, 0.012, 0.025 * h), (x * h, f, z * h), icing, rot=(0, a, 0),
                 bevel=0.0, jit=0.0)
        o.data.transform(M)
    o = rbox((0.09 * h, 0.014, 0.045 * h), (0.0, f - 0.002, 0.73 * h), look("paint", "cf4a44", "8f1f29"), bevel=0.0, jit=0.0)
    o.data.transform(M)


def heart_profile(s):
    pts = []
    for i in range(14):
        tt = 2 * math.pi * (1 - i / 14)
        x = 16 * math.sin(tt) ** 3
        z = 13 * math.cos(tt) - 5 * math.cos(2 * tt) - 2 * math.cos(3 * tt) - math.cos(4 * tt)
        pts.append((x / 34 * s, (z + 17) / 26 * s))
    return pts


def gingerbread_heart(M, s):
    """Iced gingerbread heart (hangs on a ribbon), in the local XZ plane, tip at the origin."""
    dough = look("paint", "a8642e", "6f4528", wear=0.4, edge_r=0.006, ao_d=0.04)
    o = prism(heart_profile(s), 0.03, look("flat", "f6e6cf", wear=0.2, edge_r=0.003), axis="y", bevel=0.0, jit=0.0)
    o.data.transform(M)
    inner = [(x * 0.86, z * 0.86 + s * 0.05) for x, z in heart_profile(s)]
    o = prism(inner, 0.042, dough, axis="y", bevel=0.0, jit=0.0)
    o.data.transform(M)
    for dx, dz in ((-0.12, 0.5), (0.0, 0.38), (0.12, 0.5)):
        o = rbox((s * 0.07, 0.05, s * 0.07), (dx * s, 0, dz * s), look("paint", "cf4a44", "8f1f29", wear=0.3),
                 bevel=0.0, rot=(0, 0.785, 0))
        o.data.transform(M)


def small_bow(M, L, rib):
    """Flat ribbon bow (two loops, knot, two tails) in the local XZ plane, cheap: no bevels."""
    prof = [(0.0, 0.0), (0.5 * L, 0.3 * L), (0.9 * L, 0.42 * L), (0.95 * L, -0.1 * L), (0.6 * L, -0.25 * L)]
    for s in (-1, 1):
        pts = [(s * x, z) for x, z in prof]
        if s < 0:
            pts = pts[::-1]
        o = prism(pts, L * 0.18, rib, axis="y", bevel=0.0, jit=0.0)
        o.data.transform(M)
        o = rbox((L * 0.22, L * 0.12, L * 0.9), (s * L * 0.22, 0.0, -L * 0.45), rib, rot=(0, -s * 0.35, 0), bevel=0.0)
        o.data.transform(M)
    o = rbox((L * 0.3, L * 0.26, L * 0.3), (0, -0.01, 0), rib, bevel=0.0, chip=0.0)
    o.data.transform(M)


def bauble(c, r, col, cap=None):
    lathe([(0.0, -r), (r * 0.75, -r * 0.7), (r, 0.0), (r * 0.75, r * 0.7), (r * 0.3, r * 0.95)],
          look("metal", col, hi=craft.shade(col, 1.7), dirt_col="241c2b", spots=0.2, edge_r=0.01),
          c, seg=5, cap_bottom=False)
    rcyl(r * 0.3, r * 0.3, Vector(c) + Vector((0, 0, r * 0.9)), cap or BRASS(edge_r=0.004), seg=5, base=True, bevel=0.0)


def garland(pts, mat, rng, r=0.085, every=0.12):
    """Fir garland: faceted needle clumps along a polyline."""
    pts = [Vector(p) for p in pts]
    for a, b in zip(pts, pts[1:]):
        n = max(1, int((b - a).length / every))
        for k in range(n):
            p = a.lerp(b, (k + rng.random() * 0.5) / n)
            ico(r * rng.uniform(0.85, 1.15), p + Vector((0, rng.uniform(-0.02, 0.02), rng.uniform(-0.02, 0.02))), mat,
                sc=(1.3, 0.8, 0.85), rot=(rng.uniform(0, 3), rng.uniform(0, 3), rng.uniform(0, 3)))


def nutcracker_figure(x, y, z, h=0.46):
    """Little wooden nutcracker toy for the counter, facing -Y, feet at (x, y, z)."""
    k = h / 0.46
    red = PAINT(CRIMSON, "8c5a33", wear=0.5, edge_r=0.006, ao_d=0.04)
    black = look("paint", "241c2b", "6f4528", wear=0.5, edge_r=0.006, ao_d=0.04)
    white = look("paint", CREAM, "a87444", wear=0.3, edge_r=0.006, ao_d=0.04)
    skin = look("paint", "d9ae8e", "a87444", wear=0.3, edge_r=0.006, ao_d=0.04)
    gold = BRASS(edge_r=0.004, ao_d=0.03)
    def B(size, off, mat, **kw):
        kw.setdefault("bevel", 0.006 * k)
        return rbox(tuple(v * k for v in size), (x + off[0] * k, y + off[1] * k, z + off[2] * k), mat, **kw)
    B((0.14, 0.1, 0.03), (0, 0, 0.015), WOOD("6f4528"))
    for s in (-1, 1):
        B((0.045, 0.07, 0.05), (s * 0.03, -0.01, 0.055), black)
        B((0.045, 0.05, 0.08), (s * 0.03, 0, 0.12), white)
    B((0.12, 0.08, 0.13), (0, 0, 0.225), red)
    B((0.126, 0.086, 0.025), (0, 0, 0.18), black, bevel=0.003 * k)
    B((0.03, 0.09, 0.015), (0, 0, 0.18), gold, bevel=0.002 * k)
    for s in (-1, 1):
        B((0.035, 0.05, 0.12), (s * 0.08, 0, 0.23), red)
        B((0.05, 0.065, 0.02), (s * 0.08, 0, 0.29), gold, bevel=0.003 * k)
        B((0.03, 0.04, 0.03), (s * 0.08, -0.005, 0.16), skin)
    for zz in (0.2, 0.24, 0.27):
        B((0.012, 0.01, 0.012), (0, -0.044, zz), gold, bevel=0.0, jit=0.0)
    B((0.09, 0.075, 0.08), (0, 0, 0.33), skin)
    B((0.06, 0.02, 0.012), (0, -0.04, 0.315), white, bevel=0.002 * k)
    B((0.05, 0.02, 0.035), (0, -0.042, 0.295), white, bevel=0.003 * k)
    B((0.018, 0.02, 0.018), (0, -0.045, 0.335), look("paint", "cf4a44", "8f1f29"), bevel=0.003 * k)
    for s in (-1, 1):
        B((0.012, 0.01, 0.012), (s * 0.022, -0.04, 0.35), black, bevel=0.0, jit=0.0)
    rcyl(0.05 * k, 0.11 * k, (x, y, z + 0.37 * k), black, seg=8, r2=0.054 * k, base=True)
    rcyl(0.052 * k, 0.018 * k, (x, y, z + 0.38 * k), gold, seg=8, base=True, bevel=0.0)
    rcyl(0.012 * k, 0.05 * k, (x, y - 0.03 * k, z + 0.47 * k), look("paint", "cf4a44", "8f1f29"), seg=5, base=True)


def candy_cane_small(base, h, r, mat, ang=0.0, lean=(0.0, 0.0)):
    b = Vector(base)
    top = b + Vector((lean[0], lean[1], h))
    hook = [top + Vector((math.cos(ang) * (0.03 - 0.03 * math.cos(a)), math.sin(ang) * (0.03 - 0.03 * math.cos(a)),
                          0.03 * math.sin(a))) for a in (0.9, 1.8, 2.6, 3.1)]
    tube([b, b.lerp(top, 0.5), top] + hook, r, mat, seg=4)


@build("env_stall", 512)
def env_stall():
    """Christmas market stall 3.3 x ~2.45 x ~3.4 m, front -Y, base z=0, centred on X.
    Candy-cane posts, sagging striped awning with a scalloped valance and gold trim, fir garland with baubles and
    bows, carved crest with a gingerbread emblem, painted plank counter with a snowflake, plank walls with shelves,
    gingerbread men and houses, hanging gingerbread hearts, candy-cane jar, mugs, presents, a toy nutcracker,
    candles and a price slate. No snow (the snow shader adds it)."""
    rng = __import__("random").Random(7)
    global rbox, rcyl
    full_rbox, full_rcyl = rbox, rcyl

    def rbox(size, *a, **kw):  # noqa: F811
        if min(size) < 0.045 and "bevel" not in kw:
            kw["bevel"] = 0.0
        return full_rbox(size, *a, **kw)

    def rcyl(r, h, *a, **kw):  # noqa: F811
        if min(r, h) < 0.06 and "bevel" not in kw:
            kw["bevel"] = 0.0
        return full_rcyl(r, h, *a, **kw)
    try:
        _stall_body(rng)
    finally:
        rbox, rcyl = full_rbox, full_rcyl


def stud(loc, mat, s=0.022):
    """Nail head as a tiny square stud (12 tris), face to -Y."""
    rbox((s, 0.01, s), loc, mat, bevel=0.0, jit=0.0, rot=(0, R.uniform(0, 0.8), 0))


def cheap_present(M, size, pap, rib):
    sx, sy, sz = size
    for o in (rbox((sx, sy, sz), (0, 0, sz / 2), pap, bevel=0.008),
              rbox((sx + 0.01, 0.035, sz + 0.01), (0, 0, sz / 2), rib, bevel=0.0),
              rbox((0.035, sy + 0.01, sz + 0.01), (0, 0, sz / 2), rib, bevel=0.0)):
        o.data.transform(M)
    small_bow(M @ Matrix.Translation((0, 0, sz + 0.02)), min(sx, sy) * 0.4, rib)


def _stall_body(rng):
    wood = WOOD("8c5a33")
    woodl = WOOD("a87444")
    woodd = WOOD("6f4528")
    red = PAINT(CRIMSON, "8c5a33", wear=0.6)
    green = PAINT("2f6b3a", "8c5a33", wear=0.6)
    cream = PAINT(CREAM, "a87444", wear=0.5)
    gold = BRASS()
    iron = IRON(edge_r=0.004)
    candy = look("candy", CRIMSON, CREAM, stripe=0.22, twist=1.0, duty=0.5, edge_r=0.01, gloss=0.1)
    PX, FY, BY = 1.42, -0.88, 0.84          # post x, front post y, back post y
    AF, AB, ZF, ZB = -1.42, 0.98, 2.66, 3.02  # awning front/back y and z

    def az(y):
        return ZF + (y - AF) / (AB - AF) * (ZB - ZF)

    # ---------- posts
    for s in (-1, 1):
        x = s * PX
        rbox((0.2, 0.2, 0.6), (x, FY, 0.3), woodd, long=2, chip=0.8)
        rcyl(0.11, 0.05, (x, FY, 0.6), gold, seg=8, base=True)
        lathe([(0.1, 0.65), (0.07, 0.72), (0.075, 0.76), (0.065, 0.8)], woodl, (x, FY, 0), seg=8)
        rcyl(0.065, 1.5, (x, FY, 0.8), candy, seg=8, base=True, bevel=0.0)
        lathe([(0.065, 2.3), (0.085, 2.34), (0.075, 2.38), (0.1, 2.44), (0.1, 2.48)], gold, (x, FY, 0), seg=8)
        rbox((0.18, 0.18, 0.12), (x, FY, 2.54), woodd, chip=0.8)
        rbox((0.12, 0.12, az(BY) - 0.06), (x, BY, (az(BY) - 0.06) / 2), wood, long=2, chip=0.7)
        # knee braces under the front overhang
        rod((x, FY, 2.3), (x, FY - 0.42, az(FY - 0.42) - 0.08), 0.035, woodd, seg=6)
    # header beam with a carved scalloped apron and gold studs
    rbox((2 * PX + 0.2, 0.14, 0.16), (0, FY, 2.66), red, long=0, chip=0.8)
    n = 9
    for i in range(n):
        xx = -PX + 2 * PX * (i + 0.5) / n
        prism([(-PX / n, 0.0), (PX / n, 0.0), (0.6 * PX / n, -0.06), (0.0, -0.1), (-0.6 * PX / n, -0.06)], 0.04, red,
              loc=(xx, FY - 0.03, 2.58), axis="y", bevel=0.0)
        nail((xx, FY - 0.075, 2.66), (0, -1, 0), 0.018, gold)
    rbox((2 * PX + 0.2, 0.12, 0.1), (0, BY, az(BY) - 0.1), wood, long=0)
    # rafters and front bar under the fabric
    for x in (-PX, 0.0, PX):
        rbox((0.07, AB - AF, 0.07), (x, (AF + AB) / 2, (ZF + ZB) / 2 - 0.05), woodd, rot=(math.atan2(ZB - ZF, AB - AF), 0, 0), long=1)
    rbox((3.24, 0.07, 0.08), (0, AF + 0.03, ZF - 0.05), woodd, long=0)

    # ---------- awning: sagging striped fabric (stripes run front to back)
    P = 2 * 3.3 / 13
    nx, ny = 12, 5
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new("Grain")
    vs = []
    for j in range(ny + 1):
        t = j / ny
        y = AF + (AB - AF) * t
        row = []
        for i in range(nx + 1):
            x = -1.65 + 3.3 * i / nx
            sx = abs(math.sin(math.pi * (x + PX) / PX)) if abs(x) < PX else 0.0
            sag = 0.07 * sx * math.sin(math.pi * t) + 0.02 * math.sin(math.pi * t)
            row.append(bm.verts.new((x, y, az(y) - sag)))
        vs.append(row)
    for j in range(ny):
        for i in range(nx):
            bm.faces.new([vs[j][i], vs[j][i + 1], vs[j + 1][i + 1], vs[j + 1][i]])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    if bm.faces[0].normal.z < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
    bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=0.03)
    bm.normal_update()
    for f in bm.faces:
        for l in f.loops:
            l[uvl].uv = (l.vert.co.x + 0.75 * P, l.vert.co.y)
    fabric = look("candy", CRIMSON, CREAM, stripe=P, twist=0.0, duty=0.5, edge_r=0.008, gloss=0.04)
    craft._finish(bm, fabric, "Body", Matrix.Identity(4), "awning")

    # scalloped valance: one flap per stripe, front and both sides
    fr = look("cloth", "b02a31", rows=120.0)
    fc = look("cloth", "f6e6cf", rows=120.0)
    tass = BRASS(edge_r=0.004)
    def flap(w, d):
        pts = [(-w / 2, 0.0)]
        for k in range(5):
            a = math.pi + math.pi * k / 4
            pts.append((w / 2 * math.cos(a), -d + w / 2 * math.sin(a)))
        pts.append((w / 2, 0.0))
        return pts
    for i in range(13):
        x = -1.65 + P / 2 * (i + 0.5)
        o = prism(flap(P / 2 - 0.006, 0.15)[::-1], 0.02, fr if i % 2 == 0 else fc, loc=(x, AF - 0.01, ZF + 0.01),
                  axis="y", bevel=0.0, jit=0.0)
        if i % 2 == 0:
            lathe([(0.0, -0.08), (0.025, -0.06), (0.02, -0.02), (0.008, 0.0)], tass,
                  (x, AF - 0.02, ZF + 0.01 - 0.15 - P / 4 + 0.005), seg=5)
    nside = 7
    L = AB - AF
    for s in (-1, 1):
        for i in range(nside):
            y = AF + L * (i + 0.5) / nside
            w = L / nside
            o = prism(flap(w - 0.006, 0.1)[::-1], 0.02, fr if i % 2 == 0 else fc, loc=(s * 1.635, y, az(y) + 0.01),
                      rot=(math.atan2(ZB - ZF, L), 0, 0), axis="x", bevel=0.0, jit=0.0)
    trim = look("cloth", "dca93a", rows=200.0)
    tube([(-1.65, AF - 0.03, ZF + 0.005), (1.65, AF - 0.03, ZF + 0.005)], 0.025, trim, seg=5)
    for s in (-1, 1):
        tube([(s * 1.628, AF, ZF + 0.005), (s * 1.628, AB, ZB + 0.005)], 0.02, trim, seg=5)

    # ---------- carved crest board on the front edge: arched sign with a gingerbread man and candy canes
    cz, cy = ZF + 0.02, AF + 0.1
    prof = [(-0.72, 0.0), (0.72, 0.0), (0.72, 0.3)]
    for k in range(1, 8):
        a = math.pi * k / 8
        prof.append((0.72 * math.cos(a), 0.3 + 0.3 * math.sin(a)))
    prof.append((-0.72, 0.3))
    prism(prof, 0.06, red, loc=(0, cy, cz), axis="y", bevel=0.012)
    inner = [(x * 0.9, z * 0.86 + 0.03) for x, z in prof]
    prism(inner, 0.07, look("paint", "6e1620", "8c5a33", wear=0.3), loc=(0, cy, cz), axis="y", bevel=0.0)
    border = [(x * 0.95, cz + z * 0.93 + 0.015) for x, z in prof[2:]]
    tube([(x, cy - 0.04, z) for x, z in [(-0.69, cz + 0.02), (0.69, cz + 0.02)] + [(-x, z) for x, z in []]], 0.018, gold, seg=4)
    tube([(x, cy - 0.04, z) for x, z in reversed(border)], 0.018, gold, seg=4, caps=False)
    gingerbread_man(Matrix.Translation((0, cy - 0.06, cz + 0.08)), 0.42)
    for s in (-1, 1):
        candy_cane_small((s * 0.42, cy - 0.06, cz + 0.07), 0.3, 0.022, candy, ang=math.pi if s > 0 else 0.0)
        rcyl(0.035, 0.02, (s * 0.25, cy - 0.06, cz + 0.42), gold, rot=(math.pi / 2, 0, 0), seg=6)
        rbox((0.1, 0.1, 0.06), (s * 0.69, cy, cz + 0.62 - 0.32 + 0.03), gold)
    lathe([(0.04, 0.0), (0.06, 0.03), (0.03, 0.07), (0.0, 0.1)], gold, (0, cy, cz + 0.6), seg=6)
    for s in (-1, 1):
        rod((s * 0.55, cy + 0.04, ZF - 0.04), (s * 0.55, cy + 0.04, cz + 0.25), 0.025, woodd, seg=5)

    # ---------- fir garland along the valance: two swags, baubles, three bows
    fir = look("wood", "2f6b3a", grain=2.5, wear=0.5, dirt=0.6, dirt_col="12301f")
    rib = RIB(CRIMSON)
    for a, b in ((-1.48, 0.0), (0.0, 1.48)):
        pts = []
        for k in range(9):
            t = k / 8
            pts.append((a + (b - a) * t, AF - 0.08, ZF - 0.02 - 0.2 * math.sin(math.pi * t)))
        garland(pts, fir, rng, r=0.07, every=0.12)
        cols = [CRIMSON, GOLD, "2c3763", GOLD]
        for k, t in enumerate((0.25, 0.5, 0.75)):
            xb = a + (b - a) * t
            zb = ZF - 0.02 - 0.2 * math.sin(math.pi * t) - 0.1
            bauble((xb, AF - 0.13, zb), 0.05, cols[(k + int(a < 0)) % 4])
    for x in (-1.5, 0.0, 1.5):
        small_bow(Matrix.Translation((x, AF - 0.16, ZF - 0.02)) @ Matrix.Rotation(math.pi / 2 * 0, 4, "Z"), 0.14, rib)

    # ---------- walls
    plank_panel(2.72, az(BY) - 0.15, 0.04, (0, BY + 0.03, (az(BY) - 0.15) / 2), woodl, n=13)
    for i in range(13):
        stud((-1.36 + 2.72 * (i + 0.5) / 13, BY + 0.005, 2.45), iron)
    for z in (0.75, 2.2):
        rbox((2.72, 0.04, 0.12), (0, BY + 0.07, z), woodd, long=0, chip=0.8)
    rbox((0.1, 0.04, math.hypot(2.4, 1.45)), (0, BY + 0.075, 1.475), woodd, rot=(0, math.atan2(2.4, 1.45), 0), long=2)
    rbox((2.8, 0.05, 0.08), (0, BY + 0.07, az(BY) - 0.2), red, long=0)
    for s in (-1, 1):
        plank_panel(BY - FY - 0.1, 1.02, 0.04, (s * PX, (FY + BY) / 2, 0.51), wood, rot=(0, 0, s * math.pi / 2),
                    n=5, vertical=False)
        rbox((0.08, BY - FY - 0.1, 0.08), (s * PX, (FY + BY) / 2, 1.06), woodd, long=1)

    # ---------- counter: painted plank front with cream frame and a carved snowflake, plank top
    CY, CT = FY + 0.06, 1.08
    plank_panel(2 * PX - 0.12, 1.0, 0.04, (0, CY, 0.5), green, n=12)
    for i in range(12):
        stud((-(PX - 0.06) + 2 * (PX - 0.06) * (i + 0.5) / 12, CY - 0.025, 0.7), iron)
    for z in (0.62, 0.98):
        rbox((2 * PX - 0.1, 0.05, 0.07), (0, CY - 0.04, z), cream, long=0, chip=0.7)
    for x in (-0.95, 0.95, -0.32, 0.32):
        rbox((0.07, 0.05, 0.36), (x, CY - 0.04, 0.8), cream, long=2, chip=0.7)
    flat_flake(Matrix.Translation((0, CY - 0.07, 0.8)) @ Matrix.Rotation(math.pi / 2, 4, "X"), 0.14,
               look("paint", CREAM, "b98a70", wear=0.3, edge_r=0.004), t=0.02)
    for x in (-0.64, 0.64):  # gold diamond studs and little candy canes crossed
        rbox((0.09, 0.03, 0.09), (x, CY - 0.07, 0.8), gold, rot=(0, math.pi / 4, 0))
        for s in (-1, 1):
            candy_cane_small((x + s * 0.12, CY - 0.07, 0.68), 0.16, 0.012, candy, ang=0.0 if s < 0 else math.pi,
                             lean=(-s * 0.05, 0.0))
    for i, y in enumerate((-1.0, -0.78, -0.56)):
        rbox((2 * PX + 0.06, 0.21, 0.06), (0, y + 0.04, CT - 0.03), woodl, long=0, chip=0.8)
    rbox((2 * PX + 0.1, 0.06, 0.08), (0, -1.08, CT - 0.04), woodd, long=0, chip=0.8)

    # ---------- goods on the counter (top at z = CT)
    # toy nutcracker at the left end
    nutcracker_figure(-1.12, -0.72, CT, 0.46)
    # gingerbread men leaning on a little rack
    rbox((0.5, 0.2, 0.025), (-0.62, -0.74, CT + 0.012), woodd)
    rbox((0.5, 0.03, 0.18), (-0.62, -0.64, CT + 0.1), woodd, rot=(-0.25, 0, 0))
    for k, x in enumerate((-0.78, -0.62, -0.46)):
        gingerbread_man(Matrix.Translation((x, -0.7, CT + 0.03)) @ Matrix.Rotation(-0.25, 4, "X")
                        @ Matrix.Rotation(rng.uniform(-0.1, 0.1), 4, "Y"), 0.2 + 0.02 * (k == 1))
    # gingerbread house with icing roof
    hx, hy = -0.12, -0.7
    dough = look("paint", "a8642e", "6f4528", wear=0.4, edge_r=0.006)
    rbox((0.24, 0.2, 0.17), (hx, hy, CT + 0.085), dough)
    for s in (-1, 1):
        rbox((0.3, 0.15, 0.025), (hx, hy + s * 0.06, CT + 0.21), look("paint", CREAM, "a8642e", wear=0.4),
             rot=(s * 0.75, 0, 0))
    prism([(-0.12, 0.0), (0.12, 0.0), (0.0, 0.1)], 0.2, dough, loc=(hx, hy, CT + 0.17), axis="y", bevel=0.0)
    rbox((0.06, 0.012, 0.09), (hx, hy - 0.103, CT + 0.05), look("paint", "6e1620", "3b2418"), bevel=0.003)
    for s in (-1, 1):
        rbox((0.045, 0.012, 0.045), (hx + s * 0.075, hy - 0.103, CT + 0.11), look("glow", "ffb84d", "f0c85a"), bevel=0.0)
    rcyl(0.03, 0.08, (hx + 0.07, hy + 0.04, CT + 0.2), look("paint", CRIMSON, "6e1620"), seg=6, base=True)
    # glass jar of candy canes
    jx, jy = 0.3, -0.68
    crock = look("paint", CREAM, "8c5a33", wear=0.5, edge_r=0.008)
    lathe([(0.075, 0.0), (0.09, 0.02), (0.095, 0.08), (0.085, 0.14), (0.095, 0.16)], crock, (jx, jy, CT), seg=8,
          cap_top=False)
    rcyl(0.093, 0.035, (jx, jy, CT + 0.055), red, seg=8, base=True, bevel=0.0)
    for k in range(5):
        a = k * 2 * math.pi / 5
        candy_cane_small((jx + 0.04 * math.cos(a), jy + 0.04 * math.sin(a), CT + 0.03), 0.28, 0.013, candy,
                         ang=a, lean=(0.04 * math.cos(a), 0.04 * math.sin(a)))
    # mugs
    for k, (mx, my, col) in enumerate(((0.58, -0.82, CRIMSON), (0.72, -0.7, CREAM))):
        mug = look("paint", col, "8c5a33", wear=0.4, edge_r=0.006)
        rcyl(0.055, 0.11, (mx, my, CT), mug, seg=8, base=True)
        rcyl(0.057, 0.02, (mx, my, CT + 0.06), look("paint", "cf4a44" if col == CREAM else CREAM, "8c5a33"), seg=8,
             base=True, bevel=0.0)
        tube([(mx + 0.05, my, CT + 0.085), (mx + 0.09, my, CT + 0.08), (mx + 0.095, my, CT + 0.04),
              (mx + 0.05, my, CT + 0.03)], 0.01, mug, seg=4)
    # price slate on a little easel
    sx_, sy_ = 0.62, -0.45
    sm = Matrix.Translation((sx_, sy_, CT + 0.17)) @ Matrix.Rotation(-0.2, 4, "X")
    for o in (rbox((0.26, 0.02, 0.2), (0, 0, 0), look("slate", "12301f", dirt_col="17131c"), bevel=0.003),
              rbox((0.3, 0.03, 0.03), (0, 0.0, 0.115), woodd), rbox((0.3, 0.03, 0.03), (0, 0, -0.115), woodd),
              rbox((0.03, 0.03, 0.26), (-0.15, 0, 0), woodd), rbox((0.03, 0.03, 0.26), (0.15, 0, 0), woodd),
              rbox((0.1, 0.008, 0.016), (-0.05, -0.013, 0.04), look("flat", CREAM), bevel=0.0, rot=(0, 0.1, 0)),
              rbox((0.06, 0.008, 0.016), (0.07, -0.013, 0.045), look("flat", CREAM), bevel=0.0, rot=(0, -0.2, 0)),
              rbox((0.14, 0.008, 0.014), (-0.01, -0.013, -0.03), look("flat", "f0c85a"), bevel=0.0)):
        o.data.transform(sm)
    rod((sx_, sy_ + 0.12, CT), (sx_, sy_ + 0.02, CT + 0.2), 0.012, woodd, seg=4)
    # candles on a brass tray
    rcyl(0.12, 0.02, (1.0, -0.52, CT), gold, seg=8, base=True)
    for k, (dx, dy, hh) in enumerate(((-0.05, 0.0, 0.16), (0.05, 0.03, 0.11), (0.0, -0.06, 0.08))):
        rcyl(0.028, hh, (1.0 + dx, -0.52 + dy, CT + 0.02), look("flat", "f6e6cf", wear=0.3), seg=6, base=True)
        lathe([(0.0, 0.0), (0.014, 0.015), (0.0, 0.05)], look("glow", "ffb84d", "f8e09a"),
              (1.0 + dx, -0.52 + dy, CT + 0.02 + hh), seg=4)
    # two presents at the right end
    cheap_present(Matrix.Translation((1.2, -0.62, CT)) @ Matrix.Rotation(0.2, 4, "Z"), (0.22, 0.2, 0.16),
                  paper("dots", CRIMSON, CREAM), RIB(GOLD))
    cheap_present(Matrix.Translation((1.18, -0.6, CT + 0.17)) @ Matrix.Rotation(-0.3, 4, "Z"), (0.16, 0.15, 0.13),
                  paper("stripes", GREEN, "1d4a2c"), RIB(CRIMSON))

    # ---------- back shelves: jars of sweets, gingerbread houses, baskets of baubles
    for z in (1.5, 2.02):
        rbox((2 * PX - 0.16, 0.26, 0.04), (0, BY - 0.13, z), woodl, long=0, chip=0.8)
        rbox((2 * PX - 0.16, 0.03, 0.06), (0, BY - 0.26, z + 0.01), red, long=0)
        for x in (-1.0, 1.0):
            prism([(0.0, 0.0), (0.2, 0.0), (0.0, -0.16)], 0.04, woodd, loc=(x, BY - 0.02, z - 0.02), rot=(0, 0, math.pi / 2),
                  axis="x", bevel=0.0)
    jar_cols = [(CRIMSON, CREAM), ("2f6b3a", "f0c85a"), ("dca93a", CRIMSON), ("d98a8a", CREAM), ("2c3763", "f6e6cf")]
    for k, x in enumerate((-1.05, -0.78, 0.55, 0.82, 1.08)):
        z = 1.52
        c1, c2 = jar_cols[k]
        lathe([(0.075, 0.0), (0.085, 0.02), (0.085, 0.17), (0.06, 0.2)], look("dots", c1, c2, dot_scale=30.0, dot_r=0.3),
              (x, BY - 0.12, z), seg=7, cap_top=True)
        rcyl(0.065, 0.04, (x, BY - 0.12, z + 0.2), gold if k % 2 else red, seg=7, base=True)
    for k, x in enumerate((-0.35, 0.15)):
        z = 1.52
        rbox((0.2, 0.18, 0.15), (x, BY - 0.12, z + 0.075), dough)
        for s in (-1, 1):
            rbox((0.25, 0.13, 0.022), (x, BY - 0.12 + s * 0.055, z + 0.19), look("paint", CREAM, "a8642e", wear=0.4),
                 rot=(s * 0.75, 0, 0))
        prism([(-0.1, 0.0), (0.1, 0.0), (0.0, 0.085)], 0.18, dough, loc=(x, BY - 0.12, z + 0.15), axis="y", bevel=0.0)
        rbox((0.04, 0.012, 0.04), (x, BY - 0.215, z + 0.09), look("glow", "ffb84d", "f0c85a"), bevel=0.0)
    # top shelf: basket of baubles, a row of mugs, a present
    bx = -0.7
    lathe([(0.12, 0.0), (0.16, 0.02), (0.18, 0.12), (0.17, 0.14)], look("wood", "c4935e", grain=3.0), (bx, BY - 0.12, 2.04),
          seg=8, cap_top=False)
    for k in range(5):
        a = k * 2 * math.pi / 5
        bauble((bx + 0.08 * math.cos(a), BY - 0.12 + 0.07 * math.sin(a), 2.04 + 0.15), 0.05,
               [CRIMSON, GOLD, "2f6b3a", "f6e6cf", "2c3763", "cf4a44"][k])
    rod((bx - 0.16, BY - 0.12, 2.17), (bx + 0.16, BY - 0.12, 2.17), 0.012, woodd, seg=4)
    for k, x in enumerate((-0.25, -0.05, 0.15, 0.35)):
        col = [CRIMSON, "2f6b3a", CREAM, GOLD][k]
        mug = look("paint", col, "8c5a33", wear=0.4, edge_r=0.006)
        rcyl(0.05, 0.1, (x, BY - 0.12, 2.04), mug, seg=7, base=True)
        tube([(x + 0.045, BY - 0.12, 2.12), (x + 0.085, BY - 0.12, 2.1), (x + 0.085, BY - 0.12, 2.07),
              (x + 0.045, BY - 0.12, 2.06)], 0.009, mug, seg=4)
    cheap_present(Matrix.Translation((0.8, BY - 0.12, 2.04)) @ Matrix.Rotation(0.15, 4, "Z"), (0.24, 0.2, 0.2),
                  paper("stripes", CREAM, "cf4a44"), RIB(GREEN))
    # small wreath on the back wall above the shelves
    wr = 0.2
    for k in range(10):
        a = k / 10 * 2 * math.pi
        ico(0.07, (wr * math.cos(a), BY - 0.03, 2.58 + wr * math.sin(a)), fir, sc=(1.2, 0.7, 1.0),
            rot=(rng.uniform(0, 3), rng.uniform(0, 3), rng.uniform(0, 3)))
    for k in range(4):
        a = k / 4 * 2 * math.pi + 0.4
        bauble((wr * math.cos(a), BY - 0.1, 2.58 + wr * math.sin(a)), 0.035, [CRIMSON, GOLD][k % 2])
    small_bow(Matrix.Translation((0, BY - 0.1, 2.58 - wr)), 0.1, rib)

    # ---------- gingerbread hearts on ribbons hanging from the header beam
    for k, x in enumerate((-0.95, -0.32, 0.32, 0.95)):
        drop = 0.32 + 0.08 * (k % 2)
        s = 0.2 if k % 2 == 0 else 0.17
        top = 2.52 - drop
        rod((x, FY - 0.02, 2.58), (x, FY - 0.02, top + s * 0.9), 0.006, rib, seg=3)
        gingerbread_heart(Matrix.Translation((x, FY - 0.02, top)) @ Matrix.Rotation(rng.uniform(-0.15, 0.15), 4, "Z"), s)


if __name__ == "__main__":
    names = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if names == ["all"]:
        names = list(BUILDERS)
    for n in names:
        fn, size = BUILDERS[n]
        craft.reset(seed=sum(map(ord, n)))
        fn()
        craft.bake_model(n, size, scale=1 if size >= 1024 else 2, post=POST.get(n), glow_strength=GLOW.get(n, 3.0))
        print("SIZE", n, size)
