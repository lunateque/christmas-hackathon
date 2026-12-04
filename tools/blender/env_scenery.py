"""Scenery for the town (environment agent): snowy firs, mountain rings, far houses with lit windows,
snowman, market stall, wreath, tree star, sack, hanging shop sign.

    Blender -b -P tools/blender/env_scenery.py -- <name> [<name> ...]     (or: all)

Each model goes to art_work/<name>/raw.glb; then tools/postprocess.py <name> -> assets/models/<name>.glb.
Firs, mountains and far houses carry painted snow: they are scenery (never dug), and the gameplay snow-cover
overlay does not reach them (they are drawn as MultiMeshInstance3D). Blender Z up, -Y = front (Godot +Z).
"""
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit  # noqa: E402
from kit import box, cyl, mat, prism  # noqa: E402

C = dict(gold="dca93a", gold_d="96691c", gold_l="f0c85a", cream="f6e6cf", crimson="b02a31", crimson_d="6e1620",
         crimson_l="cf4a44", plum="33283a", plum_d="241c2b", dark="17131c", green="2f6b3a", green_d="1d4a2c",
         green_dd="12301f", green_l="4e8f4c", wood_d="55331f", wood="8c5a33", wood_l="c4935e", glow="ffb84d",
         snow="eef1fb", snow_s="cfd6f0", orange="c85a1e", steel_d="4d4f5c", burlap="a87444", ginger="a87444")


def M(key):
    return mat(key, color=C[key])


def T(tex):
    return mat(tex, tex=tex)


def glow(key="glow", strength=4.0):
    return mat("glow_" + key, color=C[key], emit=C[key], emit_strength=strength)


def finish(name):
    kit.apply_all()
    kit.export(name)
    print(f"MODEL {name}: tris {kit.count_tris()}")


def join_all(name):
    objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    o = kit.join(name, objs)
    return o


def mesh_from(name, verts, faces, face_mats, materials, tile=2.0):
    """One object from raw verts/faces with a material index per face (flat shaded, box UVs)."""
    bm = bmesh.new()
    vs = [bm.verts.new(v) for v in verts]
    for f, mi in zip(faces, face_mats):
        try:
            face = bm.faces.new([vs[i] for i in f])
            face.material_index = mi
        except ValueError:
            pass
    bm.normal_update()
    kit.box_uv(bm, tile)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = False
    for m in materials:
        me.materials.append(m)
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    return o


# ---------------------------------------------------------------- snowy fir trees

def fir(name, height, radius, tiers, seed, snow_amount=0.8, points=11):
    rnd = random.Random(seed)
    needles, snow, bark = T("tex_fir"), T("tex_snow"), M("wood_d")
    verts, faces, fm = [], [], []

    def v(p):
        verts.append(tuple(p))
        return len(verts) - 1

    base = 0.16 * height
    span = height - base
    step = span / (tiers + 0.6)
    for i in range(tiers):
        t = i / max(1, tiers - 1)
        r = radius * (1.0 - 0.78 * t) * rnd.uniform(0.92, 1.06)
        yb = base + i * step * rnd.uniform(0.96, 1.02)
        th = step * (1.75 if i < tiers - 1 else 2.0)
        apex = Vector((rnd.uniform(-0.04, 0.04) * r, rnd.uniform(-0.04, 0.04) * r, yb + th))
        rot = rnd.uniform(0, math.tau)
        rim = []
        for k in range(points * 2):
            a = rot + k * math.pi / points
            tip = k % 2 == 0
            rr = r * (rnd.uniform(0.95, 1.08) if tip else rnd.uniform(0.74, 0.84))
            z = yb - (0.2 * th if tip else 0.02 * th) + rnd.uniform(-0.03, 0.03) * th
            rim.append(Vector((math.cos(a) * rr, math.sin(a) * rr, z)))
        ia = v(apex)
        ir = [v(p) for p in rim]
        ic = v((0, 0, yb + 0.18 * th))
        n = len(rim)
        for k in range(n):
            faces.append([ia, ir[k], ir[(k + 1) % n]]); fm.append(0)
            faces.append([ic, ir[(k + 1) % n], ir[k]]); fm.append(0)
        # snow shell lying on the upper part of the tier, with a visible thick lip
        lift = 0.05 + 0.012 * height
        sa = v(apex + Vector((0, 0, lift * 1.4)))
        top_ring, low_ring = [], []
        for k, p in enumerate(rim):
            tip = k % 2 == 0
            f = (snow_amount * rnd.uniform(0.88, 1.0)) if tip else snow_amount * rnd.uniform(0.6, 0.78)
            q = apex + (p - apex) * f + Vector((0, 0, lift))
            top_ring.append(v(q))
            low_ring.append(v(q - Vector((0, 0, lift * 1.6 + 0.04 * th))))
        for k in range(n):
            j = (k + 1) % n
            faces.append([sa, top_ring[k], top_ring[j]]); fm.append(1)
            faces.append([top_ring[k], low_ring[k], low_ring[j], top_ring[j]]); fm.append(1)
    # trunk
    tr = 0.07 * radius + 0.05
    seg = 6
    bot = [v((math.cos(k * math.tau / seg) * tr, math.sin(k * math.tau / seg) * tr, -0.3)) for k in range(seg)]
    top = [v((math.cos(k * math.tau / seg) * tr * 0.8, math.sin(k * math.tau / seg) * tr * 0.8, base + step)) for k in range(seg)]
    for k in range(seg):
        j = (k + 1) % seg
        faces.append([bot[k], bot[j], top[j], top[k]]); fm.append(2)
    o = mesh_from(name, verts, faces, fm, [needles, snow, bark], tile=1.2)
    return o


def build_firs():
    specs = {
        "env_fir_a": dict(height=9.0, radius=2.9, tiers=7, seed=11, snow_amount=0.82),
        "env_fir_b": dict(height=6.5, radius=2.8, tiers=5, seed=23, snow_amount=0.9),
        "env_fir_c": dict(height=4.2, radius=1.7, tiers=4, seed=37, snow_amount=0.95, points=9),
        "env_fir_d": dict(height=8.0, radius=2.6, tiers=4, seed=51, snow_amount=0.9, points=6),   # cheap, far hills
    }
    for nm, s in specs.items():
        kit.reset()
        kit._mats.clear()
        fir(nm, **s)
        finish(nm)


# ---------------------------------------------------------------- mountain rings

def ridge_heights(n, seed, hmin, hmax, peaks, width=(0.3, 0.6), dips=()):
    """Height per angle step: broad massifs with shoulders on a rolling base and a few dominant peaks."""
    rnd = random.Random(seed)
    ph = [rnd.uniform(0, math.tau) for _ in range(3)]
    base = []
    for i in range(n):
        th = i / n * math.tau
        w = 0.5 + 0.22 * math.sin(2 * th + ph[0]) + 0.18 * math.sin(5 * th + ph[1]) + 0.1 * math.sin(9 * th + ph[2])
        base.append(hmin * (0.55 + 0.6 * w))
    hs = list(base)
    centres = []
    off = rnd.uniform(0, math.tau)
    for k in range(peaks):
        c = off + (k + rnd.uniform(-0.3, 0.3)) * math.tau / peaks   # spread evenly: no empty stretch
        dominant = k % 3 == 0
        w = rnd.uniform(*width) * (1.25 if dominant else 1.0)
        a = rnd.uniform(0.75, 1.0) * hmax if dominant else rnd.uniform(0.45, 0.7) * hmax
        centres.append((c, w, a))
    for i in range(n):
        th = i / n * math.tau
        tot = 0.0
        top = 0.0
        for c, w, a in centres:
            d = abs((th - c + math.pi) % math.tau - math.pi)
            if d < w:
                f = (0.5 + 0.5 * math.cos(math.pi * d / w)) ** 1.25    # broad, rounded shoulders
                f = 0.85 * f + 0.15 * max(0.0, 1 - d / (0.25 * w))       # a modest summit on top
                top = max(top, a * f)
                tot += a * f
        hs[i] = max(base[i], top + 0.25 * (tot - top)) * rnd.uniform(0.97, 1.03)
    for c, w, f in dips:   # lower the range in a window (keeps the moon and the clock tower clear)
        for i in range(n):
            th = i / n * math.tau
            d = abs((th - c + math.pi) % math.tau - math.pi)
            if d < w:
                hs[i] *= 1 - (1 - f) * (0.5 + 0.5 * math.cos(math.pi * d / w))
    return hs


def mountains(name, r_in, r_ridge, r_out, n, seed, hmin, hmax, peaks, snowline, dips=(), tile=24.0):
    rnd = random.Random(seed + 1)
    hs = ridge_heights(n, seed, hmin, hmax, peaks, dips=dips)
    # wide radial profile: buried base, long foot, shoulders, ridge, back slope
    prof = [(0.0, -8.0), (0.18, 0.06), (0.36, 0.2), (0.54, 0.42), (0.72, 0.66), (0.87, 0.86), (1.0, 1.0), (1.25, 0.72), (1.5, 0.35)]
    rows = len(prof)
    ph = rnd.uniform(0, math.tau)
    verts, faces, fm = [], [], []
    for i in range(n):
        th = i / n * math.tau
        rr = r_ridge * (1.0 + 0.05 * math.sin(3 * th + ph) + rnd.uniform(-0.015, 0.015))
        for j, (t, hf) in enumerate(prof):
            r = r_in + (rr - r_in) * t if t <= 1.0 else rr + (r_out - rr) * (t - 1.0) / 0.5
            r += rnd.uniform(-0.015, 0.015) * r_ridge * (0 if j == 0 else 1)
            h = hf if j == 0 else hs[i] * hf * rnd.uniform(0.96, 1.04)
            a = th + rnd.uniform(-0.25, 0.25) * math.tau / n * (0 if j == 0 else 1)
            # Blender: angle 0 along -Y (Godot +Z); x = sin, y = -cos
            verts.append((math.sin(a) * r, -math.cos(a) * r, h))
    snow_m, rock_m = T("tex_snow"), T("env_tex_rock3")
    for i in range(n):
        i2 = (i + 1) % n
        for j in range(rows - 1):
            a, b, c, d = i * rows + j, i2 * rows + j, i2 * rows + j + 1, i * rows + j + 1
            tris = [[a, b, c], [a, c, d]] if rnd.random() < 0.5 else [[a, b, d], [b, c, d]]
            for f in tris:
                p = [Vector(verts[k]) for k in f]
                nrm = (p[1] - p[0]).cross(p[2] - p[0]).normalized()
                nz = abs(nrm.z)
                zc = sum(q.z for q in p) / 3
                local = max(hs[i], hs[i2])
                line = snowline * local * rnd.uniform(0.85, 1.15)
                # snow follows the gentle slopes and the upper range; steep faces show rock
                is_snow = (nz > 0.8) or (zc > line and nz > 0.42) or j == 0
                if zc < 0.18 * local and nz > 0.6:
                    is_snow = True
                faces.append(f)
                fm.append(0 if is_snow else 1)
    o = mesh_from(name, verts, faces, fm, [snow_m, rock_m], tile=tile)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for f in bm.faces:
        if f.normal.z < 0:
            f.normal_flip()
    kit.box_uv(bm, tile)
    bm.to_mesh(o.data)
    bm.free()
    return o


def build_mountains():
    # moon azimuth ~ 30 degrees right of Godot -Z; clock tower straight behind the workshop (-Z)
    moon = math.pi + math.radians(-30)   # angle measured from Godot +Z (Blender -Y) towards +X
    tower = math.pi + math.radians(-6)
    kit.reset(); kit._mats.clear()
    mountains("env_mountains_mid", 150, 218, 250, 160, 5, 24, 82, 9, 0.42,
              dips=((tower, 0.3, 0.7),), tile=18.0)
    finish("env_mountains_mid")
    kit.reset(); kit._mats.clear()
    mountains("env_mountains_far", 262, 332, 368, 200, 9, 60, 160, 11, 0.36,
              dips=((moon, 0.4, 0.78),), tile=30.0)
    finish("env_mountains_far")


# ---------------------------------------------------------------- far houses with lit windows and snowy roofs

def far_house(name, w, d, h, rise, wall, seed, tower=False, floors=1):
    rnd = random.Random(seed)
    trim = M("cream")
    win = glow("glow", 5.0)
    snow = T("tex_snow")
    box("Body", (w, d, h), (0, 0, h / 2), wall, tile=2.0)
    prism("Gable", [(-w / 2, h), (w / 2, h), (0, h + rise)], d, wall, tile=2.0)
    L = math.hypot(w / 2 + 0.5, rise + 0.35)
    ang = math.atan2(rise, w / 2)
    for s in (-1, 1):
        r = box(f"Roof{s}", (L, d + 0.9, 0.25), (s * (w / 2 + 0.5) / 2, 0, h + rise / 2 + 0.05), M("crimson_d"), tile=2.0)
        r.rotation_euler = (0, s * ang, 0)
        sn = box(f"RoofSnow{s}", (L * 0.98, d + 0.95, 0.28), (s * (w / 2 + 0.5) / 2 - s * 0.02, 0, h + rise / 2 + 0.24), snow, tile=3.0)
        sn.rotation_euler = (0, s * ang, 0)
    # windows on the front (-Y) and back, and the sides
    for fl in range(floors):
        z = 1.5 + fl * 2.4
        if z + 0.6 > h:
            break
        cols = max(1, int(w / 2.0))
        for c in range(cols):
            x = (c - (cols - 1) / 2) * (w / cols)
            if fl == 0 and cols > 1 and c == cols // 2:
                continue  # door slot
            for s in (-1, 1):
                box(f"Win{fl}{c}{s}", (0.8, 0.12, 1.0), (x, s * (d / 2 + 0.02), z), win)
                box(f"Frame{fl}{c}{s}", (1.0, 0.08, 1.2), (x, s * (d / 2 - 0.0), z), trim)
        for s in (-1, 1):
            box(f"SideWin{fl}{s}", (0.12, 0.8, 1.0), (s * (w / 2 + 0.02), 0, z), win)
    box("Door", (1.0, 0.12, 1.9), (0, -(d / 2 + 0.03), 0.95), M("crimson"))
    box("GableWin", (0.7, 0.12, 0.7), (0, -(d / 2 + 0.02), h + rise * 0.38), win)
    cx = rnd.choice([-1, 1]) * w * 0.22
    box("Chimney", (0.6, 0.6, rise + 1.0), (cx, d * 0.15, h + rise * 0.5 + 0.4), M("crimson"))
    box("ChimneySnow", (0.7, 0.7, 0.18), (cx, d * 0.15, h + rise + 0.95), snow)
    if tower:
        tx = w / 2 + 0.2
        cyl("Tower", 1.1, h + 1.6, (tx, -d * 0.2, 0), wall, seg=8, base=True, tile=2.0)
        cyl("TowerRoof", 1.45, 2.6, (tx, -d * 0.2, h + 1.6), snow, seg=8, r2=0.0, base=True, tile=2.0)
        box("TowerWin", (0.6, 0.12, 0.9), (tx, -d * 0.2 - 1.12, h - 0.3), win)


def build_far_houses():
    specs = [
        ("env_far_house_a", dict(w=6.0, d=5.0, h=4.2, rise=3.0, wall="tex_gingerbread", seed=1)),
        ("env_far_house_b", dict(w=4.6, d=4.6, h=6.4, rise=3.4, wall="tex_wood_planks", seed=2, floors=2)),
        ("env_far_house_c", dict(w=6.4, d=5.4, h=5.0, rise=3.2, wall="tex_red_paint", seed=3, tower=True, floors=2)),
    ]
    for nm, s in specs:
        kit.reset(); kit._mats.clear()
        s = dict(s)
        s["wall"] = T(s["wall"])
        far_house(nm, **s)
        join_all(nm)
        finish(nm)


# ---------------------------------------------------------------- small festive props

def icosphere(name, r, loc, material, subdiv=1):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=r)
    bm.normal_update()
    o = kit.mesh_obj(name, bm, material, tile=0.8)
    o.location = loc
    return o


def snowman():
    s = T("tex_snow")
    icosphere("Base", 0.62, (0, 0, 0.55), s)
    icosphere("Mid", 0.45, (0, 0, 1.38), s)
    icosphere("Head", 0.32, (0, 0, 1.98), s)
    coal = M("dark")
    for x in (-0.11, 0.11):
        box(f"Eye{x}", (0.07, 0.06, 0.07), (x, -0.29, 2.05), coal)
    for z in (1.55, 1.38, 1.2):
        box(f"Button{z}", (0.08, 0.06, 0.08), (0, -0.44, z), coal)
    nose = cyl("Nose", 0.06, 0.34, (0, -0.3, 1.97), M("orange"), seg=5, r2=0.0, base=True)
    nose.rotation_euler = (math.pi / 2, 0, 0)
    cyl("Scarf", 0.36, 0.16, (0, 0, 1.72), M("crimson"), seg=8)
    sc = box("ScarfTail", (0.14, 0.06, 0.42), (0.16, -0.33, 1.52), M("crimson"))
    sc.rotation_euler = (0.15, 0, 0.2)
    cyl("HatBrim", 0.32, 0.05, (0, 0, 2.25), M("plum_d"), seg=8)
    cyl("Hat", 0.21, 0.38, (0, 0, 2.27), M("plum_d"), seg=8, base=True)
    cyl("HatBand", 0.215, 0.07, (0, 0, 2.33), M("crimson"), seg=8, base=True)
    for s_ in (-1, 1):
        a = Vector((s_ * 0.4, 0, 1.45))
        b = Vector((s_ * 0.95, -0.05, 1.85))
        d = b - a
        r = cyl(f"Arm{s_}", 0.035, d.length, a, M("wood_d"), seg=5, base=True)
        r.rotation_mode = "QUATERNION"
        r.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(d.normalized())
    join_all("env_snowman")
    finish("env_snowman")


def stall():
    wood, dark, cream, red = T("tex_wood_planks"), M("wood_d"), M("cream"), M("crimson")
    W, D = 3.0, 1.8
    box("Counter", (W, 0.7, 1.05), (0, -D / 2 + 0.35, 0.52), wood, tile=1.5)
    box("CounterTop", (W + 0.2, 0.85, 0.1), (0, -D / 2 + 0.35, 1.1), dark)
    box("Back", (W, 0.12, 2.6), (0, D / 2, 1.3), wood, tile=1.5)
    for x in (-1, 1):
        for y in (-1, 1):
            box(f"Post{x}{y}", (0.14, 0.14, 2.7 if y < 0 else 2.6), (x * (W / 2 - 0.07), y * (D / 2 - 0.07), 1.33), dark)
    # striped awning sloping to the front
    n = 8
    for i in range(n):
        x = -W / 2 - 0.15 + (i + 0.5) * (W + 0.3) / n
        st = box(f"Awn{i}", ((W + 0.3) / n, D + 0.7, 0.08), (x, -0.2, 2.95), red if i % 2 == 0 else cream)
        st.rotation_euler = (math.radians(14), 0, 0)
        fl = prism(f"Flap{i}", [(-(W + 0.3) / n / 2, 0), ((W + 0.3) / n / 2, 0), (0, -0.32)], 0.04,
                   red if i % 2 == 0 else cream, loc=(x, -D / 2 - 0.58, 2.62))
    box("SignBoard", (1.6, 0.08, 0.5), (0, -D / 2 - 0.2, 3.3), M("crimson_d"))
    box("SignFrame", (1.75, 0.06, 0.62), (0, -D / 2 - 0.16, 3.3), M("gold"))
    # goods: gift boxes, gingerbread stacks, cups
    rnd = random.Random(4)
    cols = ["crimson", "green", "gold", "cream", "crimson_l"]
    for i in range(7):
        x = -W / 2 + 0.3 + i * 0.4
        s = rnd.uniform(0.16, 0.3)
        box(f"Good{i}", (s, s, s), (x, -D / 2 + 0.35 + rnd.uniform(-0.15, 0.15), 1.15 + s / 2), M(rnd.choice(cols)))
    for i in range(4):
        box(f"Shelf{i}", (W - 0.3, 0.3, 0.06), (0, D / 2 - 0.2, 1.4 + i * 0.0 + 0.5 * (i % 2)), dark) if i < 2 else None
    for i in range(6):
        s = rnd.uniform(0.18, 0.28)
        box(f"ShelfGood{i}", (s, s, s), (-1.1 + i * 0.44, D / 2 - 0.2, 1.43 + s / 2 + 0.5 * (i % 2)), M(rnd.choice(cols)))
    join_all("env_stall")
    finish("env_stall")


def wreath():
    rnd = random.Random(6)
    greens = [M("green"), M("green_d"), M("green_l")]
    n = 14
    R = 0.36
    for i in range(n):
        a = i / n * math.tau
        o = icosphere(f"Leaf{i}", 0.15 * rnd.uniform(0.85, 1.1), (math.cos(a) * R, rnd.uniform(-0.02, 0.02), math.sin(a) * R),
                      rnd.choice(greens), subdiv=0)
        o.scale = (1.0, 0.6, 1.0)
        o.rotation_euler = (rnd.uniform(0, 3), rnd.uniform(0, 3), rnd.uniform(0, 3))
    for i in range(7):
        a = rnd.uniform(0, math.tau)
        box(f"Berry{i}", (0.07, 0.07, 0.07), (math.cos(a) * R * 1.05, -0.1, math.sin(a) * R * 1.05), M("crimson_l"))
    for i in range(5):
        a = i / 5 * math.tau + 0.3
        box(f"Ball{i}", (0.09, 0.09, 0.09), (math.cos(a) * R * 0.9, -0.12, math.sin(a) * R * 0.9), M("gold"))
    red = M("crimson")
    for s in (-1, 1):
        prism(f"Loop{s}", [(0, 0), (s * 0.24, 0.12), (s * 0.24, -0.1)], 0.06, red, loc=(0, -0.13, -R + 0.02))
        t = box(f"Tail{s}", (0.07, 0.04, 0.3), (s * 0.08, -0.13, -R - 0.17), red)
        t.rotation_euler = (0, s * 0.35, 0)
    box("Knot", (0.1, 0.08, 0.1), (0, -0.15, -R + 0.02), M("crimson_d"))
    join_all("env_wreath")
    finish("env_wreath")


def star():
    """Five-pointed tree topper, faceted (front and back pyramids), emissive gold. Base at z=0."""
    g = glow("gold_l", 6.0)
    verts = []
    R, r, t = 0.5, 0.22, 0.16
    for i in range(10):
        a = math.pi / 2 + i * math.pi / 5
        rr = R if i % 2 == 0 else r
        verts.append((math.cos(a) * rr, 0, math.sin(a) * rr + 0.55))
    verts.append((0, -t, 0.55))
    verts.append((0, t, 0.55))
    faces = []
    for i in range(10):
        j = (i + 1) % 10
        faces.append([10, j, i])
        faces.append([11, i, j])
    o = mesh_from("Star", verts, faces, [0] * len(faces), [g], tile=1.0)
    cyl("Stem", 0.05, 0.2, (0, 0, 0), M("gold_d"), seg=6, base=True)
    join_all("env_star")
    finish("env_star")


def sack():
    b = M("burlap")
    prof = [(0.0, 0.3), (0.08, 0.42), (0.35, 0.47), (0.62, 0.4), (0.8, 0.2), (0.86, 0.11)]
    seg = 7
    verts, faces = [], []
    for z, r in prof:
        for k in range(seg):
            a = k / seg * math.tau
            verts.append((math.cos(a) * r, math.sin(a) * r * 0.85, z))
    for j in range(len(prof) - 1):
        for k in range(seg):
            k2 = (k + 1) % seg
            faces.append([j * seg + k, j * seg + k2, (j + 1) * seg + k2, (j + 1) * seg + k])
    faces.append(list(range(seg))[::-1])
    mesh_from("Body", verts, faces, [0] * len(faces), [b], tile=0.5)
    cyl("Tie", 0.13, 0.07, (0, 0, 0.84), M("crimson"), seg=6, base=True)
    cyl("Top", 0.11, 0.2, (0, 0, 0.88), b, seg=6, r2=0.2, base=True)
    join_all("env_sack")
    finish("env_sack")


def hanging_sign():
    """Wall bracket sticking out along -Y from the wall at y=0; board hangs below. Origin = wall mount."""
    iron, gold = M("dark"), M("gold")
    box("Plate", (0.3, 0.06, 0.5), (0, -0.03, 0), iron)
    box("Arm", (0.08, 1.9, 0.08), (0, -0.95, 0.1), iron)
    st = box("Strut", (0.06, 1.0, 0.06), (0, -0.45, -0.25), iron)
    st.rotation_euler = (math.radians(-38), 0, 0)
    cyl("Curl", 0.16, 0.06, (0, -1.55, 0.27), iron, seg=8, rot=(0, math.pi / 2, 0))
    for y in (-0.55, -1.65):
        box(f"Chain{y}", (0.04, 0.04, 0.32), (0, y, -0.08), gold)
    box("Board", (0.08, 1.6, 0.8), (0, -1.1, -0.65), T("tex_red_paint"), tile=1.0)
    box("BoardFrame", (0.06, 1.76, 0.96), (0, -1.1, -0.65), gold)
    join_all("env_hanging_sign")
    finish("env_hanging_sign")


def build_small(names):
    table = {"env_snowman": snowman, "env_stall": stall, "env_wreath": wreath, "env_star": star,
             "env_sack": sack, "env_hanging_sign": hanging_sign}
    for nm in names:
        kit.reset(); kit._mats.clear()
        table[nm]()


ALL_SMALL = ["env_snowman", "env_stall", "env_wreath", "env_star", "env_sack", "env_hanging_sign"]

if __name__ == "__main__":
    names = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if not names or names == ["all"]:
        names = ["firs", "mountains", "far_houses"] + ALL_SMALL
    for nm in names:
        if nm == "firs":
            build_firs()
        elif nm == "mountains":
            build_mountains()
        elif nm == "far_houses":
            build_far_houses()
        else:
            build_small([nm])
