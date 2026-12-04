"""Shop icons from the real 3D models (no AI images): three-quarter view, warm light, transparent background.
    Blender -b -P tools/blender/render_icons.py -- <out_dir> [id ...]
Writes <out_dir>/<id>.png (512 px); then: tools/postprocess.py --in <png> --out assets/ui/icons/<id>.png --size 128"""
import math, os, sys
import bpy
from mathutils import Vector, Matrix

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
MD = os.path.join(ROOT, "assets", "models")
# id: list of (model, fit) where fit = None (metres as is) or (axis, size, lift): uniform scale so the bbox size
# along axis equals size, centred in x/y, bottom at lift
ICONS = {
    "shovel": [("shovel", None)],
    "scraper": [("scraper", None)],
    "snowplow": [("snowplow_body", (1, 2.4, 0.3)), ("snowplow_parts", None)],
    "bulldozer": [("bulldozer_body", (1, 3.6, 0.45)), ("bulldozer_parts", None)],
    "sled": [("sled", None), ("hopper_sled", "sled_hopper")],
    "bucket_1": [("bucket_big", None)],
    "bucket_2": [("bucket_huge", None)],
    "acorn": [("acorn", None)],
}
ROT = {"shovel": -35, "scraper": -70, "acorn": 0}


def load(model, fit):
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(MD, model + ".glb"))
    new = [o for o in bpy.context.scene.objects if o not in before]
    tops = [o for o in new if o.parent is None or o.parent not in new]
    root = bpy.data.objects.new(model + "_root", None)
    bpy.context.scene.collection.objects.link(root)
    for o in tops:
        o.parent = root
    bpy.context.view_layer.update()
    if fit == "sled_hopper":
        root.location = (0, 0, 0.33)
    elif fit:
        axis, size, lift = fit
        mn, mx = bbox(new)
        s = size / (mx - mn)[axis]
        c = (mn + mx) / 2
        root.scale = (s, s, s)
        root.location = (-c.x * s, -c.y * s, lift - mn.z * s)
    return new


def bbox(objs):
    mn = Vector((1e9,) * 3); mx = Vector((-1e9,) * 3)
    for o in objs:
        if o.type == "MESH":
            for v in o.data.vertices:
                w = o.matrix_world @ v.co
                mn = Vector(map(min, mn, w)); mx = Vector(map(max, mx, w))
    return mn, mx


def render(icon, out):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    objs = []
    for model, fit in ICONS[icon]:
        objs += load(model, fit)
    bpy.context.view_layer.update()
    if icon in ROT:  # lay long tools diagonally like the shop concept
        piv = bpy.data.objects.new("piv", None); bpy.context.scene.collection.objects.link(piv)
        for o in [o for o in bpy.context.scene.objects if o.parent is None and o is not piv]:
            o.parent = piv
        piv.rotation_euler = (math.radians(ROT[icon]), 0, math.radians(20)) if icon != "acorn" else (0, 0, 0)
        bpy.context.view_layer.update()
    mn, mx = bbox(objs)
    ctr = (mn + mx) / 2
    rad = (mx - mn).length / 2
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.film_transparent = True
    sc.render.resolution_x = sc.render.resolution_y = 512
    sc.view_settings.view_transform = "Standard"
    w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
    w.node_tree.nodes["Background"].inputs["Color"].default_value = (0.32, 0.28, 0.42, 1)
    w.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.9
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.2; sun.data.color = (1.0, 0.86, 0.66); sun.data.angle = math.radians(5)
    sun.rotation_euler = (math.radians(50), 0, math.radians(-35))
    sc.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam)
    cam.data.type = "ORTHO"; cam.data.ortho_scale = rad * 2.05
    az, el = math.radians(-38), math.radians(24)
    cam.location = ctr + Vector((math.sin(az) * math.cos(el), -math.cos(az) * math.cos(el), math.sin(el))) * (rad * 4)
    cam.rotation_euler = (ctr - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.camera = cam
    for m in bpy.data.materials:
        if m.use_nodes:
            for n in m.node_tree.nodes:
                if n.type == "TEX_IMAGE":
                    n.interpolation = "Closest"
    sc.render.filepath = os.path.join(out, icon + ".png")
    bpy.ops.render.render(write_still=True)
    print("ICON", icon)


args = sys.argv[sys.argv.index("--") + 1:]
out = args[0]
os.makedirs(out, exist_ok=True)
for icon in (args[1:] or list(ICONS)):
    render(icon, out)
