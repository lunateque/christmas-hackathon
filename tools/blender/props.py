"""OLD first pass (simple boxes), superseded by tools/blender/props2.py — do not run it, it overwrites the crafted models.

Simple props built from boxes and cylinders.

    Blender -b -P tools/blender/props.py -- <name> [<name> ...]     (or: all)

Each model is exported to art_work/<name>/raw.glb; run tools/postprocess.py <name> afterwards.
Blender axes: Z up, -Y is the model's front (becomes +Z in Godot). Viewmodels: camera at the origin
looking along Blender +Y (Godot -Z)."""
import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit  # noqa: E402
from kit import box, cyl, empty, mat, prism  # noqa: E402

C = dict(gold="dca93a", gold_d="96691c", cream="f6e6cf", crimson="b02a31", crimson_d="6e1620",
         plum="33283a", plum_d="241c2b", dark="17131c", steel="9a9db0", steel_l="c3c6d2", steel_d="4d4f5c",
         green="2f6b3a", green_d="1d4a2c", wood_d="55331f", wood="8c5a33", wood_l="c4935e", glow="ffb84d",
         hand="c4935e", hand_d="a87444", chalk="12301f", snow="eef1fb")


def M(key):
    return mat(key, color=C[key])


def T(tex, key=None):
    return mat(tex, tex=tex)


def glow():
    return mat("glow", color=C["glow"], emit=C["glow"], emit_strength=3.0)


def rod(name, a, b, r, material, seg=8, parent=None, tile=1.0):
    a, b = Vector(a), Vector(b)
    d = b - a
    o = cyl(name, r, d.length, loc=a, material=material, seg=seg, base=True, parent=parent, tile=tile)
    o.rotation_mode = "QUATERNION"
    o.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(d.normalized())
    return o


def finish(name, extra_note=""):
    kit.apply_all()
    kit.export(name)
    print(f"MODEL {name}: tris {kit.count_tris()} {extra_note}")


# ---------------------------------------------------------------- town props

def lamp_post():
    """Candy-cane lamp post, 3.6 m. Lantern glass centre at (-0.62, 0, 2.95) Blender = Godot (-0.62, 2.95, 0)."""
    candy = T("tex_candy")
    cyl("Base", 0.26, 0.25, (0, 0, 0), M("gold_d"), seg=8, base=True)
    cyl("BaseTop", 0.18, 0.12, (0, 0, 0.25), M("gold"), seg=8, base=True)
    p = cyl("Pole", 0.11, 3.2, (0, 0, 0.3), candy, seg=8, base=True, uv="cyl", tile=2.0, tile_v=0.5)
    # hook: arc over the top towards -X
    R, cx, cz = 0.32, -0.32, 3.5
    pts = [(cx + R * math.cos(a), 0, cz + R * math.sin(a)) for a in [i * math.pi / 5 for i in range(6)]]
    for i in range(5):
        rod(f"Hook{i}", pts[i], pts[i + 1], 0.105, candy, seg=8)
    # lantern hanging from the hook end
    lx, lz = -0.64, 3.12
    rod("Chain", (lx, 0, 3.5), (lx, 0, lz + 0.1), 0.02, M("dark"), seg=4)
    box("LanternCap", (0.34, 0.34, 0.08), (lx, 0, lz + 0.06), M("gold"))
    box("LanternRoof", (0.3, 0.3, 0.14), (lx, 0, lz + 0.16), M("gold_d"), taper=(0.3, 0.3))
    box("LanternGlass", (0.24, 0.24, 0.34), (lx, 0, lz - 0.17), glow())
    for sx in (-1, 1):
        for sy in (-1, 1):
            box(f"LanternBar{sx}{sy}", (0.04, 0.04, 0.38), (lx + sx * 0.13, sy * 0.13, lz - 0.17), M("gold_d"))
    box("LanternBottom", (0.3, 0.3, 0.06), (lx, 0, lz - 0.36), M("gold"))
    finish("lamp_post")


def crate():
    w = T("tex_wood_planks")
    d = M("wood")
    box("Core", (0.96, 0.96, 0.96), (0, 0, 0.48), w, tile=0.8)
    for x in (-1, 1):
        for y in (-1, 1):
            box(f"Post{x}{y}", (0.12, 0.12, 1.0), (x * 0.45, y * 0.45, 0.5), d)
    for z in (0.06, 0.94):
        for y in (-1, 1):
            box(f"RailX{z}{y}", (1.0, 0.12, 0.12), (0, y * 0.45, z), d)
        for x in (-1, 1):
            box(f"RailY{z}{x}", (0.12, 1.0, 0.12), (x * 0.45, 0, z), d)
    for y in (-1, 1):  # diagonal braces front/back
        b = box(f"Brace{y}", (1.15, 0.06, 0.12), (0, y * 0.49, 0.5), d)
        b.rotation_euler = (0, math.radians(45), 0)
    finish("crate")


def barrel():
    w = T("tex_wood_planks")
    cyl("Low", 0.36, 0.45, (0, 0, 0), w, seg=10, r2=0.42, base=True, uv="cyl", tile=2, tile_v=1)
    cyl("High", 0.42, 0.45, (0, 0, 0.45), w, seg=10, r2=0.36, base=True, uv="cyl", tile=2, tile_v=1)
    for z in (0.1, 0.4, 0.5, 0.8):
        r = 0.36 + 0.06 * (1 - abs(z - 0.45) / 0.45)
        cyl(f"Band{z}", r + 0.02, 0.06, (0, 0, z), M("steel_d"), seg=10, base=True)
    cyl("Lid", 0.35, 0.03, (0, 0, 0.88), M("wood_d"), seg=10, base=True)
    finish("barrel")


def present(name, body, ribbon, size):
    sx, sy, sz = size
    box("Box", (sx, sy, sz), (0, 0, sz / 2), mat(body, color=body))
    rib = mat(ribbon, color=ribbon)
    box("RibA", (sx + 0.02, 0.1 * sx, sz + 0.02), (0, 0, sz / 2), rib)
    box("RibB", (0.1 * sx, sy + 0.02, sz + 0.02), (0, 0, sz / 2), rib)
    for s in (-1, 1):
        b = box(f"Bow{s}", (0.28 * sx, 0.08 * sx, 0.18 * sx), (s * 0.13 * sx, 0, sz + 0.07 * sx), rib)
        b.rotation_euler = (0, math.radians(-30 * s), 0)
    finish(name)


def fence():
    """2 m picket fence segment, origin at the middle bottom, runs along X."""
    w = T("tex_wood_planks")
    for i in range(6):
        x = -0.85 + i * 0.34
        box(f"Picket{i}", (0.14, 0.06, 0.9), (x, 0, 0.45), w, tile=0.6)
        box(f"Tip{i}", (0.14, 0.06, 0.1), (x, 0, 0.95), w, taper=(0.1, 1.0))
    for z in (0.25, 0.7):
        box(f"Rail{z}", (2.0, 0.05, 0.1), (0, 0.06, z), M("wood"))
    finish("fence")


def candy_cane_big():
    """Decorative 2.2 m candy cane stuck in the ground."""
    candy = T("tex_candy")
    cyl("Stick", 0.14, 1.8, (0, 0, 0), candy, seg=8, base=True, uv="cyl", tile=2, tile_v=0.5)
    R, cx, cz = 0.34, 0.34, 1.8
    pts = [(cx - R * math.cos(a), 0, cz + R * math.sin(a)) for a in [i * math.pi / 5 for i in range(6)]]
    for i in range(5):
        rod(f"Hook{i}", pts[i], pts[i + 1], 0.135, candy)
    finish("candy_cane_big")


def lollipop():
    candy = T("tex_candy")
    cyl("Stick", 0.06, 1.6, (0, 0, 0), M("cream"), seg=6, base=True)
    d = cyl("Disc", 0.5, 0.14, (0, 0, 2.05), candy, seg=12, rot=(math.pi / 2, 0, 0), tile=0.5)
    cyl("Rim", 0.52, 0.1, (0, 0, 2.05), M("crimson"), seg=12, rot=(math.pi / 2, 0, 0))
    finish("lollipop")


def bench():
    w = T("tex_wood_planks")
    for i in range(3):
        box(f"Seat{i}", (1.8, 0.14, 0.06), (0, -0.16 + i * 0.16, 0.45), w)
    for i in range(2):
        b = box(f"Back{i}", (1.8, 0.06, 0.14), (0, 0.24, 0.65 + i * 0.2), w)
    for x in (-0.75, 0.75):
        box(f"Leg{x}", (0.08, 0.5, 0.45), (x, 0, 0.225), M("dark"))
        box(f"BackLeg{x}", (0.08, 0.06, 0.55), (x, 0.24, 0.72), M("dark"))
    finish("bench")


# ---------------------------------------------------------------- workshop building

WS_W, WS_D, WS_H, WS_T = 14.0, 12.0, 5.0, 0.35   # interior x -7..7, y -6..6 (front y=-6), walls 0.35
DOOR_W, DOOR_H = 3.0, 3.4


def workshop_shell():
    planks = T("tex_wood_planks")
    roof = T("tex_roof")
    trim = M("crimson")
    hw, hd = WS_W / 2, WS_D / 2
    ox, oy = hw + WS_T, hd + WS_T  # outer half sizes
    # side and back walls
    for s in (-1, 1):
        box(f"WallSide{s}", (WS_T, 2 * oy, WS_H), (s * (hw + WS_T / 2), 0, WS_H / 2), planks, tile=2.0)
    box("WallBack", (2 * ox, WS_T, WS_H), (0, hd + WS_T / 2, WS_H / 2), planks, tile=2.0)
    # front wall with a door opening
    side_w = (2 * ox - DOOR_W) / 2
    for s in (-1, 1):
        box(f"WallFront{s}", (side_w, WS_T, WS_H), (s * (DOOR_W / 2 + side_w / 2), -(hd + WS_T / 2), WS_H / 2), planks, tile=2.0)
    box("WallFrontTop", (DOOR_W, WS_T, WS_H - DOOR_H), (0, -(hd + WS_T / 2), DOOR_H + (WS_H - DOOR_H) / 2), planks, tile=2.0)
    # gables (front and back)
    rise = 3.6
    for s, nm in ((-1, "Front"), (1, "Back")):
        prism(f"Gable{nm}", [(-ox, WS_H), (ox, WS_H), (0, WS_H + rise)], WS_T, planks,
              loc=(0, s * (hd + WS_T / 2), 0), tile=2.0)
    # roof slabs
    L = math.hypot(ox + 0.8, rise + 0.55)
    ang = math.atan2(rise, ox)
    for s in (-1, 1):
        r = box(f"Roof{s}", (L, 2 * oy + 1.2, 0.3), (s * (ox + 0.8) / 2 - s * 0.05, 0, WS_H + rise / 2 + 0.05), roof, tile=1.5)
        r.rotation_euler = (0, s * ang, 0)
    box("Ridge", (0.5, 2 * oy + 1.3, 0.4), (0, 0, WS_H + rise + 0.18), M("crimson_d"))
    # trim: corner posts, base plinth, eave beams
    for x in (-1, 1):
        for y in (-1, 1):
            box(f"Corner{x}{y}", (0.5, 0.5, WS_H), (x * ox, y * oy, WS_H / 2), trim)
    cob = T("tex_cobble")  # stone plinth ring outside the walls (the interior floor stays at z=0)
    for s in (-1, 1):
        box(f"PlinthX{s}", (0.5, 2 * oy + 1.0, 0.4), (s * (ox + 0.25), 0, 0.2), cob, tile=1.0)
        if s > 0:
            box("PlinthBack", (2 * ox, 0.5, 0.4), (0, oy + 0.25, 0.2), cob, tile=1.0)
        seg = ox - DOOR_W / 2 - 0.2   # front: leave the doorway free (no step)
        box(f"PlinthFront{s}", (seg, 0.5, 0.4), (s * (ox - seg / 2), -(oy + 0.25), 0.2), cob, tile=1.0)
    for s in (-1, 1):
        box(f"Eave{s}", (0.3, 2 * oy + 0.2, 0.3), (s * ox, 0, WS_H - 0.1), trim)
    box("BeamFront", (2 * ox, 0.3, 0.3), (0, -oy, WS_H - 0.1), trim)
    # door frame (brass), door leaves are separate (pivot at hinges), swung open outwards
    g = M("gold")
    for s in (-1, 1):
        box(f"DoorJamb{s}", (0.2, WS_T + 0.12, DOOR_H), (s * (DOOR_W / 2 + 0.1), -(hd + WS_T / 2), DOOR_H / 2), g)
    box("DoorLintel", (DOOR_W + 0.4, WS_T + 0.12, 0.25), (0, -(hd + WS_T / 2), DOOR_H + 0.12), g)
    for s, nm in ((-1, "DoorL"), (1, "DoorR")):
        hinge = (s * DOOR_W / 2, -(oy + 0.05), 0)
        leaf = box(nm, (DOOR_W / 2 - 0.05, 0.12, DOOR_H - 0.1), (-s * (DOOR_W / 4), 0, (DOOR_H - 0.1) / 2), T("tex_red_paint"), tile=1.0)
        for z in (0.6, 2.6):
            box(f"{nm}Band{z}", (DOOR_W / 2 - 0.1, 0.16, 0.12), (-s * (DOOR_W / 4), 0, z), M("gold_d"), parent=leaf)
        leaf.location = Vector(hinge)
        leaf.data.transform(__import__("mathutils").Matrix.Identity(4))
        leaf.rotation_euler = (0, 0, s * math.radians(-105))
    # sign board above the door
    box("Sign", (4.2, 0.16, 1.0), (0, -(oy + 0.12), WS_H + 0.75), T("tex_wood_planks"), tile=1.0)
    box("SignFrame", (4.5, 0.12, 1.25), (0, -(oy + 0.05), WS_H + 0.75), g)
    cyl("SignGear", 0.36, 0.1, (0, -(oy + 0.22), WS_H + 0.75), g, seg=8, rot=(math.pi / 2, 0, 0))
    for i in range(8):
        a = i * math.pi / 4
        box(f"Tooth{i}", (0.14, 0.1, 0.14), (0.42 * math.cos(a), -(oy + 0.22), WS_H + 0.75 + 0.42 * math.sin(a)), g,
            rot=(0, -a, 0))
    # windows: glowing panes with wooden crosses (front and sides)
    def window(nm, loc, rot_z):
        o = empty(nm, loc, rot=(0, 0, rot_z))
        box(nm + "Glass", (1.4, 0.1, 1.5), (0, 0, 0), glow(), parent=o)
        box(nm + "Frame", (1.7, 0.08, 1.8), (0, 0.04, 0), M("wood_d"), parent=o)
        box(nm + "CrossV", (0.12, 0.16, 1.5), (0, -0.03, 0), M("wood_d"), parent=o)
        box(nm + "CrossH", (1.4, 0.16, 0.12), (0, -0.03, 0), M("wood_d"), parent=o)
        box(nm + "Sill", (1.9, 0.3, 0.12), (0, -0.1, -0.95), trim, parent=o)
    window("WinFL", (-4.4, -(oy + 0.02), 2.4), 0)
    window("WinFR", (4.4, -(oy + 0.02), 2.4), 0)
    window("WinW", (-(ox + 0.02), -2.0, 2.6), -math.pi / 2)
    window("WinBack", (-3.5, oy + 0.02, 2.6), math.pi)
    # chimney
    box("Chimney", (1.0, 1.0, 3.0), (-3.2, 2.5, WS_H + 2.6), T("tex_red_paint"), tile=1.0)
    box("ChimneyCap", (1.25, 1.25, 0.25), (-3.2, 2.5, WS_H + 4.2), M("dark"))
    # intake hatch on the east wall (+X) at y = 2 (Godot z = -2): brass frame, dark mouth, lid pivots at its top
    hx = ox + 0.3
    box("HatchFrame", (0.6, 1.8, 1.5), (hx, 2.0, 1.25), M("gold"))
    box("HatchMouth", (0.08, 1.4, 1.0), (hx + 0.3, 2.0, 1.25), M("dark"))
    chute = box("HatchChute", (1.0, 1.9, 0.18), (hx + 0.6, 2.0, 0.62), T("tex_iron"), tile=1.0)
    chute.rotation_euler = (0, math.radians(-20), 0)
    lid = box("HatchLid", (0.1, 1.5, 1.1), (0.05, 0, -0.55), T("tex_red_paint"))
    lid.location = (hx + 0.32, 2.0, 2.0)
    lid.rotation_euler = (0, math.radians(-60), 0)
    cyl("HatchGauge", 0.22, 0.1, (hx + 0.32, 3.1, 2.2), M("cream"), seg=8, rot=(0, math.pi / 2, 0))
    # apply rotations on everything except the moving parts
    keep = {"DoorL", "DoorR", "HatchLid"}
    bpy.ops.object.select_all(action="DESELECT")
    for o in bpy.context.scene.objects:
        if o.name not in keep and o.parent is None:
            o.select_set(True)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    kit.export("workshop_shell")
    print("MODEL workshop_shell tris", kit.count_tris())


# ---------------------------------------------------------------- workshop interior props

def counter():
    """Shop counter 3.4 x 0.9 x 1.05, front -Y (towards the player)."""
    planks = T("tex_wood_planks")
    box("Body", (3.4, 0.8, 0.95), (0, 0, 0.475), planks, tile=1.2)
    box("Top", (3.6, 1.0, 0.1), (0, 0, 1.0), M("wood_d"))
    for x in (-1.65, 0, 1.65):
        box(f"Pillar{x}", (0.16, 0.86, 0.95), (x, 0, 0.475), M("crimson"))
    box("Runner", (0.9, 1.04, 0.02), (0.6, 0, 1.06), M("crimson"))
    box("RunnerFront", (0.9, 0.02, 0.7), (0.6, -0.51, 0.7), M("crimson"))
    box("RunnerTrim", (0.92, 0.03, 0.06), (0.6, -0.52, 0.36), M("gold"))
    # snowflake on the runner: three crossed bars
    for i in range(3):
        box(f"Flake{i}", (0.42, 0.03, 0.05), (0.6, -0.53, 0.75), M("cream"), rot=(0, math.radians(60 * i), 0))
    # brass bell on the counter
    cyl("Bell", 0.1, 0.12, (-1.2, -0.1, 1.05), M("gold"), seg=8, base=True, r2=0.05)
    finish("counter")


def table_lantern():
    """Lantern on a table, 0.5 m. Glass centre at z=0.26."""
    box("Base", (0.3, 0.3, 0.06), (0, 0, 0.03), M("gold_d"))
    box("Glass", (0.22, 0.22, 0.3), (0, 0, 0.21), glow())
    for sx in (-1, 1):
        for sy in (-1, 1):
            box(f"Bar{sx}{sy}", (0.04, 0.04, 0.32), (sx * 0.12, sy * 0.12, 0.21), M("gold"))
    box("Cap", (0.3, 0.3, 0.12), (0, 0, 0.42), M("gold"), taper=(0.35, 0.35))
    cyl("Ring", 0.06, 0.03, (0, 0, 0.53), M("gold_d"), seg=6, rot=(math.pi / 2, 0, 0))
    finish("table_lantern")


def chalkboard():
    """2.4 x 1.5 board, front -Y, origin at the board centre."""
    box("Board", (2.2, 0.05, 1.3), (0, 0, 0), M("chalk"))
    for s in (-1, 1):
        box(f"FrameV{s}", (0.12, 0.1, 1.5), (s * 1.16, 0.02, 0), M("wood"))
        box(f"FrameH{s}", (2.44, 0.1, 0.12), (0, 0.02, s * 0.71), M("wood"))
    box("Ledge", (2.2, 0.16, 0.05), (0, -0.07, -0.68), M("wood_d"))
    box("Chalk", (0.14, 0.03, 0.03), (0.6, -0.1, -0.64), M("cream"))
    finish("chalkboard")


def conveyor():
    """Conveyor 5.0 m long along +Y (towards the furnace), belt top at z=0.92, width 1.1.
    'Belt' is a separate object: its UV v runs along the length (1 texture tile = 2.2 m)."""
    L, W, top = 5.0, 1.1, 0.92
    iron = T("tex_iron")
    for s in (-1, 1):
        box(f"Rail{s}", (0.14, L, 0.32), (s * (W / 2 + 0.07), L / 2, top - 0.1), iron, tile=1.0)
        box(f"RailCap{s}", (0.18, L, 0.05), (s * (W / 2 + 0.07), L / 2, top + 0.08), M("gold"))
        for i in range(7):
            y = 0.3 + i * (L - 0.6) / 6
            cyl(f"Roller{s}{i}", 0.13, 0.06, (s * (W / 2 + 0.17), y, top - 0.1), M("gold"), seg=8, rot=(0, math.pi / 2, 0))
            cyl(f"Hub{s}{i}", 0.05, 0.08, (s * (W / 2 + 0.2), y, top - 0.1), M("dark"), seg=6, rot=(0, math.pi / 2, 0))
    for y in (0.3, L / 2, L - 0.3):
        for s in (-1, 1):
            box(f"Leg{y}{s}", (0.12, 0.12, top - 0.2), (s * (W / 2 + 0.05), y, (top - 0.2) / 2), M("wood_d"))
        box(f"Cross{y}", (W + 0.1, 0.1, 0.1), (0, y, 0.25), M("wood_d"))
    box("Under", (W, L, 0.1), (0, L / 2, top - 0.2), M("plum_d"))
    # entry plate with a dashed drop zone border at the start
    box("StartPlate", (W + 0.36, 0.35, 0.3), (0, -0.1, top - 0.12), M("gold_d"))
    # the belt: a single quad strip with hand-made UVs
    import bmesh
    bm = bmesh.new()
    uv = bm.loops.layers.uv.verify()
    v = [bm.verts.new(p) for p in [(-W / 2, 0, top), (W / 2, 0, top), (W / 2, L, top), (-W / 2, L, top)]]
    f = bm.faces.new(v)
    for l, (a, b) in zip(f.loops, [(0, 0), (1, 0), (1, L / 2.2), (0, L / 2.2)]):
        l[uv].uv = (a, b)
    bm.normal_update()
    me = bpy.data.meshes.new("Belt")
    bm.to_mesh(me)
    me.materials.append(T("tex_belt"))
    belt = bpy.data.objects.new("Belt", me)
    bpy.context.scene.collection.objects.link(belt)
    finish("conveyor")


def gear(name="gear", r=0.8, teeth=10):
    g = M("gold")
    cyl("Disc", r, 0.16, (0, 0, 0), g, seg=teeth, rot=(math.pi / 2, 0, 0))
    cyl("Hub", r * 0.3, 0.26, (0, 0, 0), M("gold_d"), seg=6, rot=(math.pi / 2, 0, 0))
    for i in range(teeth):
        a = i * 2 * math.pi / teeth
        box(f"T{i}", (r * 0.28, 0.16, r * 0.22), ((r + r * 0.08) * math.cos(a), 0, (r + r * 0.08) * math.sin(a)), g,
            rot=(0, -a, 0))
    for i in range(4):
        box(f"Spoke{i}", (r * 1.6, 0.18, r * 0.14), (0, 0, 0), M("gold_d"), rot=(0, i * math.pi / 4, 0))
    finish(name)


def banner():
    """Hanging crimson banner 1.2 x 2.4 with a cream snowflake and a swallowtail; origin at the top rod."""
    red = T("tex_red_knit")
    prism("Cloth", [(-0.6, 0), (-0.6, -2.0), (-0.6, -2.4), (0, -1.95), (0.6, -2.4), (0.6, -2.0), (0.6, 0)][::-1], 0.04, red)
    box("Trim", (1.2, 0.06, 0.08), (0, -0.03, -0.12), M("gold"))
    rod("Rod", (-0.8, 0, 0.05), (0.8, 0, 0.05), 0.04, M("gold_d"), seg=6)
    for i in range(3):
        box(f"Flake{i}", (0.8, 0.06, 0.09), (0, -0.04, -1.0), M("cream"), rot=(0, math.radians(60 * i), 0))
    finish("banner")


def shelf():
    """Wall shelf 2.4 x 0.5 x 2.2 with presents and boxes."""
    w = T("tex_wood_planks")
    for x in (-1.15, 1.15):
        box(f"Side{x}", (0.1, 0.5, 2.2), (x, 0, 1.1), w)
    for z in (0.1, 0.8, 1.5, 2.15):
        box(f"Board{z}", (2.4, 0.5, 0.06), (0, 0, z), w)
    box("Back", (2.3, 0.04, 2.2), (0, 0.24, 1.1), M("wood_d"))
    cols = [("crimson", "gold"), ("green", "crimson"), ("cream", "crimson"), ("plum", "gold"), ("gold", "crimson_d")]
    import random
    random.seed(7)
    for zi, z in enumerate((0.13, 0.83, 1.53)):
        x = -0.95
        while x < 0.9:
            s = random.choice((0.3, 0.38, 0.45))
            c, r = random.choice(cols)
            h = s * random.choice((0.7, 1.0))
            box(f"P{zi}{x:.2f}", (s, 0.34, h), (x + s / 2, 0, z + h / 2), M(c))
            box(f"PR{zi}{x:.2f}", (0.06, 0.36, h + 0.01), (x + s / 2, 0, z + h / 2), M(r))
            x += s + 0.08
    finish("shelf")


def workbench():
    w = T("tex_wood_planks")
    box("Top", (2.4, 0.9, 0.12), (0, 0, 0.9), M("wood"))
    for x in (-1.1, 1.1):
        for y in (-0.38, 0.38):
            box(f"Leg{x}{y}", (0.12, 0.12, 0.84), (x, y, 0.42), M("wood_d"))
    box("Shelf", (2.2, 0.8, 0.06), (0, 0, 0.25), w)
    # tools and toy parts lying on it
    box("Plank", (0.8, 0.2, 0.05), (-0.6, 0.1, 0.985), M("wood_l"))
    cyl("Wheel1", 0.14, 0.06, (0.4, -0.1, 0.99), M("crimson"), seg=8, base=True)
    cyl("Wheel2", 0.1, 0.06, (0.7, 0.2, 0.99), M("gold"), seg=8, base=True)
    rod("Hammer", (-0.1, -0.25, 0.99), (0.25, -0.15, 0.99), 0.025, M("wood_d"), seg=6)
    box("HammerHead", (0.08, 0.2, 0.08), (0.27, -0.15, 0.99), M("steel_d"))
    finish("workbench")


def pipe_set():
    """Copper pipe going up from the furnace to the roof with brass joints (decor)."""
    p = M("crimson_d")
    rod("Up", (0, 0, 0), (0, 0, 4.0), 0.16, mat("copper", color="c85a1e"), seg=8)
    for z in (1.0, 2.5, 3.8):
        cyl(f"Joint{z}", 0.22, 0.16, (0, 0, z), M("gold"), seg=8, base=True)
    finish("pipe_set")


def window_interior():
    """Arched night window seen from inside: dark blue glass with frame; 1.6 x 2.0."""
    box("Glass", (1.4, 0.05, 1.8), (0, 0, 0), mat("night", color="2c3763", emit="1e2749", emit_strength=0.6))
    for x in (-0.75, 0, 0.75):
        box(f"V{x}", (0.12, 0.12, 2.0), (x, -0.03, 0), M("wood_d"))
    for z in (-0.95, 0, 0.95):
        box(f"H{z}", (1.62, 0.12, 0.12), (0, -0.03, z), M("wood_d"))
    finish("window_interior")


# ---------------------------------------------------------------- bucket, tools, hands

def bucket_parts(prefix="", loc=(0, 0, 0), parent=None):
    """Wooden bucket, height 0.42, origin at the bottom centre. Returns (body objects, snow fill object)."""
    import bmesh
    wood = T("tex_wood_planks")
    o = Vector(loc)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=12, radius1=0.17, radius2=0.22, depth=0.42)
    for v in bm.verts:
        v.co.z += 0.21
    top = [f for f in bm.faces if all(v.co.z > 0.41 for v in f.verts)]
    bmesh.ops.delete(bm, geom=top, context="FACES_ONLY")
    # inner wall: duplicate shrunk and flipped, joined by a rim
    ret = bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=-0.025)
    bm.normal_update()
    body = kit.mesh_obj(prefix + "Bucket", bm, wood, parent, uv="cyl", tile=3, tile_v=0.6)
    body.location = o
    parts = [body]
    for z, r in ((0.06, 0.18), (0.33, 0.213)):
        parts.append(cyl(prefix + f"Band{z}", r + 0.012, 0.05, o + Vector((0, 0, z)), M("steel_d"), seg=12, base=True, parent=parent))
    # handle: arc over the top along X
    pts = [Vector((0.235 * math.cos(a), 0, 0.42 + 0.2 * math.sin(a))) for a in [i * math.pi / 6 for i in range(7)]]
    for i in range(6):
        parts.append(rod(prefix + f"Handle{i}", o + pts[i], o + pts[i + 1], 0.012, M("steel_d"), seg=4, parent=parent))
    # snow fill: from the bottom (z=0.03) to a mound at 0.47; origin at its bottom so scale Y 0..1 works
    snow = mat("snowfill", tex="tex_snow")
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=12, radius1=0.15, radius2=0.2, depth=0.36)
    for v in bm.verts:
        v.co.z += 0.18
    topf = [f for f in bm.faces if all(v.co.z > 0.35 for v in f.verts)][0]
    r = bmesh.ops.extrude_face_region(bm, geom=[topf])
    nv = [e for e in r["geom"] if isinstance(e, bmesh.types.BMVert)]
    for v in nv:
        v.co.z += 0.06
        v.co.x *= 0.7
        v.co.y *= 0.7
    r = bmesh.ops.extrude_face_region(bm, geom=[topf])
    nv = [e for e in r["geom"] if isinstance(e, bmesh.types.BMVert)]
    for v in nv:
        v.co.z += 0.05
        v.co.x *= 0.45
        v.co.y *= 0.45
    bm.normal_update()
    fill = kit.mesh_obj(prefix + "SnowFill", bm, snow, parent, tile=0.4)
    fill.location = o + Vector((0, 0, 0.03))
    return parts, fill


def bucket():
    bucket_parts()
    finish("bucket")


def wood_hand(name, loc, rot, parent=None, grip=True):
    """Blocky wooden hand ~0.1 m, palm facing +X locally; returns the root empty."""
    root = empty(name, loc, parent=parent, rot=rot)
    root.scale = (1.15, 1.15, 1.15)
    hm, hd = M("hand"), M("hand_d")
    box(name + "Palm", (0.05, 0.1, 0.11), (0, 0, 0), hm, parent=root)
    if grip:  # fingers curled around a handle along local Y... curled block in front of the palm
        box(name + "Fingers", (0.06, 0.1, 0.05), (0.045, 0, 0.045), hm, parent=root)
        box(name + "Tips", (0.04, 0.1, 0.04), (0.07, 0, 0.0), hd, parent=root)
    else:
        box(name + "Fingers", (0.05, 0.1, 0.1), (0, 0, 0.1), hm, parent=root)
    box(name + "Thumb", (0.04, 0.04, 0.07), (0.04, -0.06, 0.0), hd, parent=root)
    return root


def arm(name, shoulder, wrist, parent=None):
    """Red knitted sleeve from shoulder to wrist with a gold cuff at the wrist."""
    a, b = Vector(shoulder), Vector(wrist)
    d = (b - a).normalized()
    rod(name + "Sleeve", a, b - d * 0.07, 0.085, T("tex_red_knit"), seg=8, parent=parent, tile=0.3)
    rod(name + "Cuff", b - d * 0.11, b - d * 0.005, 0.094, M("gold"), seg=8, parent=parent)
    rod(name + "CuffBand", b - d * 0.12, b - d * 0.1, 0.099, M("gold_d"), seg=8, parent=parent)


def look_rot(direction, up=(0, 0, 1)):
    d = Vector(direction).normalized()
    return d.to_track_quat("Z", "Y").to_euler()


def shovel_parts(a, b, wide=False):
    """Tool shaft from a (grip end) to b (blade end). wide=True: scraper."""
    a, b = Vector(a), Vector(b)
    d = (b - a).normalized()
    wood = M("wood")
    rod("Shaft", a, b, 0.022, wood, seg=6)
    # D-grip at the grip end
    side = d.cross(Vector((0, 0, 1))).normalized()
    g0 = a - d * 0.02
    rod("GripL", g0, g0 - d * 0.12 + side * 0.06, 0.015, M("wood_d"), seg=4)
    rod("GripR", g0, g0 - d * 0.12 - side * 0.06, 0.015, M("wood_d"), seg=4)
    rod("GripBar", g0 - d * 0.12 + side * 0.07, g0 - d * 0.12 - side * 0.07, 0.02, M("wood_d"), seg=6)
    rod("Collar", b - d * 0.06, b + d * 0.02, 0.03, M("steel_d"), seg=6)
    # blade: plate perpendicular-ish, slightly scooped
    db = (d + Vector((0, 0, -1.3))).normalized()   # blade pitched down so the camera sees its face
    up = db.cross(side).normalized()
    if wide:
        w, l = 0.62, 0.22
        blade = box("Blade", (w, 0.025, l), (0, 0, 0), M("steel"))
        lip = box("Lip", (w, 0.05, 0.04), (0, 0, 0), M("steel_d"))
    else:
        w, l = 0.4, 0.45
        blade = box("Blade", (w, 0.02, l), (0, 0, 0), M("steel"), taper=(0.85, 1))
        lip = box("Lip", (w * 0.9, 0.04, 0.035), (0, 0, 0), M("steel_d"))
    # orient: blade plane spans side (x) and d (z) for a shovel; scraper stands across the shaft
    from mathutils import Matrix
    if wide:
        basis = Matrix((side, -db, up)).transposed()  # plate across the shaft: a pusher
        centre = b + db * 0.01 - up * 0.08
        lip_c = centre - up * l / 2
    else:
        basis = Matrix((side, up, db)).transposed()
        centre = b + db * (l / 2)
        lip_c = b + db * l
    for o, c in ((blade, centre), (lip, lip_c)):
        o.rotation_mode = "QUATERNION"
        o.rotation_quaternion = basis.to_quaternion()
        o.location = c
    for s in (-1, 1):
        rod(f"Strap{s}", b - d * 0.04, centre + side * s * 0.05 + (d * 0.0 if not wide else Vector()), 0.012, M("steel_d"), seg=4)


def hands_tool(name, wide):
    # shaft from the right hand (near the camera, right, below) forward-left and down
    a = (0.27, 0.45, -0.17)
    b = (0.08, 0.95, -0.3) if not wide else (0.08, 1.0, -0.36)
    shovel_parts(a, b, wide)
    A, B = Vector(a), Vector(b)
    d = (B - A).normalized()
    rh = A + d * 0.06
    lh = Vector((-0.3, 0.5, -0.24))  # free left hand low on the left, like References/04
    wood_hand("HandR", rh, look_rot(d).to_quaternion().to_euler())
    wood_hand("HandL", lh, (math.radians(-60), 0, math.radians(15)))
    arm("ArmR", (0.75, 0.22, -0.38), rh + Vector((0.03, -0.07, -0.03)))
    arm("ArmL", (-0.75, 0.25, -0.42), lh + Vector((0, -0.06, -0.04)))
    finish(name)


def hands_bucket():
    """Both hands holding the bucket in front (like References/02). Bucket at (0, 0.55, -0.62) Blender."""
    loc = Vector((0, 0.62, -0.56))
    parts, fill = bucket_parts("", loc)
    for s, nm in ((1, "R"), (-1, "L")):
        h = loc + Vector((s * 0.235, -0.02, 0.27))
        wood_hand("Hand" + nm, h, (0, s * math.radians(-90), 0), grip=False)
        arm("Arm" + nm, (s * 0.75, 0.3, -0.45), h + Vector((s * 0.05, -0.05, -0.06)))
    finish("hands_bucket")


def hands_empty():
    for s, nm in ((1, "R"), (-1, "L")):
        h = Vector((s * 0.3, 0.5, -0.24))
        wood_hand("Hand" + nm, h, (math.radians(-60), 0, 0), grip=True)
        arm("Arm" + nm, (s * 0.75, 0.25, -0.42), h + Vector((0, -0.06, -0.04)))
    finish("hands_empty")


# ---------------------------------------------------------------- machine parts and sled

def track_unit(name, length, height, width, loc, parent=None):
    """Caterpillar track: stadium prism along Y with wheels on the outer side. Origin at its centre."""
    o = empty(name, loc, parent=parent)
    r = height / 2
    prof = []
    for i in range(7):
        a = math.pi / 2 + i * math.pi / 6
        prof.append((-length / 2 + r + r * math.cos(a), r * math.sin(a)))
    for i in range(7):
        a = -math.pi / 2 + i * math.pi / 6
        prof.append((length / 2 - r + r * math.cos(a), r * math.sin(a)))
    t = prism(name + "Belt", [(p[0], p[1]) for p in prof], width, T("tex_iron"), axis="x", tile=0.5)
    t.parent = o
    n = 4
    for i in range(n):
        y = -length / 2 + r + i * (length - 2 * r) / (n - 1)
        for s in (-1, 1):
            cyl(f"{name}Wheel{i}{s}", r * 0.7, 0.05, (s * (width / 2 + 0.02), y, 0), M("gold"), seg=8,
                rot=(0, math.pi / 2, 0), parent=o)
            cyl(f"{name}Hub{i}{s}", r * 0.25, 0.08, (s * (width / 2 + 0.04), y, 0), M("dark"), seg=6,
                rot=(0, math.pi / 2, 0), parent=o)
    return o


def plow_blade(name, width, height, color_key, loc, parent=None, arms=0.6):
    """Curved blade in front (-Y). Pivot (origin) at the hinge behind it; moving part."""
    o = empty(name, loc, parent=parent)
    h = height / 2
    front = [(-arms - 0.12, -h), (-arms + 0.02, -h * 0.2), (-arms + 0.0, h * 0.45), (-arms - 0.16, h)]
    back = [(y + 0.08, z) for y, z in front][::-1]
    p = prism(name + "Plate", front + back, width, M(color_key), axis="x", tile=1.0)
    p.parent = o
    box(name + "Edge", (width + 0.04, 0.12, 0.08), (0, -arms - 0.1, -height / 2 + 0.04), M("steel_d"), parent=o)
    for s in (-1, 1):
        box(name + f"Arm{s}", (0.1, arms, 0.1), (s * width * 0.3, -arms / 2, 0), M("dark"), parent=o)
        box(name + f"Rivet{s}", (0.12, 0.05, 0.12), (s * width * 0.3, -arms - 0.02, 0.0), M("gold"), parent=o)
    return o


def snowplow_parts():
    """Moving parts for the Tripo snowplow body (scaled to 2.4 m long, 1.66 wide, raised 0.3 m)."""
    track_unit("TrackL", 2.2, 0.55, 0.36, (-0.99, 0, 0.275))
    track_unit("TrackR", 2.2, 0.55, 0.36, (0.99, 0, 0.275))
    plow_blade("Blade", 2.4, 0.8, "crimson", (0, -1.15, 0.45), arms=0.5)
    finish("snowplow_parts")


def bulldozer_parts():
    """Moving parts for the Tripo bulldozer body (scaled to 3.6 m long, 1.37 wide, raised 0.45 m)."""
    track_unit("TrackL", 3.3, 0.8, 0.5, (-0.95, 0, 0.4))
    track_unit("TrackR", 3.3, 0.8, 0.5, (0.95, 0, 0.4))
    plow_blade("Blade", 2.8, 1.2, "gold", (0, -1.75, 0.65), arms=0.65)
    finish("bulldozer_parts")


def hopper_fill(name, size):
    """Snow fill block for machine hoppers; origin at its bottom centre (scale Y 0..1)."""
    import bmesh
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co.x *= size[0]
        v.co.y *= size[1]
        v.co.z = (v.co.z + 0.5) * size[2]
    top = [f for f in bm.faces if f.normal.z > 0.9][0]
    r = bmesh.ops.extrude_face_region(bm, geom=[top])
    for v in [e for e in r["geom"] if isinstance(e, bmesh.types.BMVert)]:
        v.co.z += size[2] * 0.35
        v.co.x *= 0.6
        v.co.y *= 0.6
    bm.normal_update()
    kit.mesh_obj(name, bm, mat("snowfill", tex="tex_snow"), tile=0.6)
    finish(name)


def sled():
    """Wooden cargo sled 1.8 x 0.9, front -Y. Tow point at (0, -1.15, 0.35)."""
    w = T("tex_wood_planks")
    for s in (-1, 1):
        prof = [(0.85, 0.0), (-0.75, 0.0), (-0.95, 0.12), (-1.05, 0.35), (-0.98, 0.38), (-0.88, 0.16), (-0.72, 0.06), (0.85, 0.06)]
        r = prism(f"Runner{s}", [(-p[0], p[1]) for p in prof][::-1], 0.05, M("gold"), axis="x")
        r.location = (s * 0.38, 0, 0)
        for y in (-0.5, 0.0, 0.5):
            box(f"Strut{s}{y}", (0.05, 0.06, 0.22), (s * 0.38, y, 0.15), M("wood_d"))
    box("Deck", (0.92, 1.7, 0.07), (0, 0, 0.29), w)
    for s in (-1, 1):
        box(f"SideBoard{s}", (0.06, 1.7, 0.3), (s * 0.45, 0, 0.47), M("crimson"))
    box("BackBoard", (0.96, 0.06, 0.3), (0, 0.84, 0.47), M("crimson"))
    box("FrontBoard", (0.96, 0.06, 0.3), (0, -0.84, 0.47), M("crimson"))
    for y in (-0.84, 0.84):
        box(f"Trim{y}", (1.0, 0.08, 0.05), (0, y, 0.63), M("gold"))
    rod("Rope", (0, -0.87, 0.4), (0, -1.15, 0.35), 0.02, M("wood_l"), seg=4)
    finish("sled")



def tool_item(name, wide):
    shovel_parts((0, -0.2, 0.8), (0, 0.0, 0.0), wide)
    finish(name)


def bucket_big():
    """Bigger bucket (upgrade icon): wider, brass bands."""
    parts, fill = bucket_parts()
    for o in parts:
        if o.name.startswith("Band") or o.name.startswith("Handle"):
            o.data.materials[0] = M("gold")
        if o.name == "Bucket":
            o.data.materials[0] = T("tex_red_paint")
    print("BUCKET_BIG parts", [o.name for o in parts])
    root = empty("Root")
    for o in list(parts) + [fill]:
        o.parent = root
    root.scale = (1.25, 1.25, 1.12)
    finish("bucket_big")


def acorn():
    cap, body = mat("acorn_cap", color=C["wood_d"]), mat("acorn_body", color="c08a26")
    prof = [(0.0, 0.0), (0.12, 0.03), (0.2, 0.12), (0.23, 0.26), (0.22, 0.38)]
    for i in range(len(prof) - 1):
        r1, z1 = prof[i]
        r2, z2 = prof[i + 1]
        cyl(f"Body{i}", max(r1, 0.01), z2 - z1, (0, 0, z1), body, seg=10, r2=r2, base=True)
    cyl("CapLow", 0.25, 0.08, (0, 0, 0.36), cap, seg=10, r2=0.27, base=True)
    cyl("CapHigh", 0.27, 0.1, (0, 0, 0.44), cap, seg=10, r2=0.16, base=True)
    cyl("CapTop", 0.16, 0.04, (0, 0, 0.54), cap, seg=10, r2=0.05, base=True)
    rod("Stem", (0, 0, 0.56), (0.03, 0.02, 0.68), 0.025, M("wood"), seg=5)
    box("Shine", (0.05, 0.02, 0.1), (-0.12, -0.19, 0.2), M("gold"))
    finish("acorn")

BUILDERS = {
    "lamp_post": lamp_post, "crate": crate, "barrel": barrel, "fence": fence,
    "present_red": lambda: present("present_red", C["crimson"], C["gold"], (0.6, 0.6, 0.5)),
    "present_green": lambda: present("present_green", C["green"], C["crimson"], (0.8, 0.7, 0.6)),
    "present_cream": lambda: present("present_cream", C["cream"], C["crimson"], (0.45, 0.45, 0.65)),
    "candy_cane_big": candy_cane_big, "lollipop": lollipop, "bench": bench,
    "workshop_shell": workshop_shell, "counter": counter, "table_lantern": table_lantern,
    "chalkboard": chalkboard, "conveyor": conveyor, "gear": gear, "banner": banner, "shelf": shelf,
    "workbench": workbench, "pipe_set": pipe_set, "window_interior": window_interior,
    "bucket": bucket,
    "hands_shovel": lambda: hands_tool("hands_shovel", False),
    "hands_scraper": lambda: hands_tool("hands_scraper", True),
    "hands_bucket": hands_bucket, "hands_empty": hands_empty,
    "snowplow_parts": snowplow_parts, "bulldozer_parts": bulldozer_parts,
    "hopper_snowplow": lambda: hopper_fill("hopper_snowplow", (1.0, 0.9, 0.45)),
    "hopper_bulldozer": lambda: hopper_fill("hopper_bulldozer", (1.4, 1.1, 0.6)),
    "hopper_sled": lambda: hopper_fill("hopper_sled", (0.84, 1.6, 0.3)),
    "sled": sled,
    "shovel": lambda: tool_item("shovel", False), "scraper": lambda: tool_item("scraper", True),
    "bucket_big": bucket_big, "acorn": acorn,
}

if __name__ == "__main__":
    names = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if names == ["all"]:
        names = list(BUILDERS)
    for n in names:
        kit.reset()
        kit._mats.clear()
        BUILDERS[n]()
