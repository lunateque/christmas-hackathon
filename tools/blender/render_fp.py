"""First-person check: Blender -b -P tools/blender/render_fp.py -- out.png model.glb
Camera at the origin looking along Blender +Y (Godot -Z), vertical FOV 75 deg like Godot's default camera."""
import bpy, sys, math
a = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=a[1])
sc = bpy.context.scene
cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); sc.collection.objects.link(cam)
cam.data.sensor_fit = "VERTICAL"; cam.data.angle_y = math.radians(75); cam.data.clip_start = 0.01
cam.rotation_euler = (math.pi / 2, 0, 0)
sc.camera = cam; sc.render.engine = "BLENDER_WORKBENCH"
sh = sc.display.shading; sh.color_type = "TEXTURE"; sh.background_type = "VIEWPORT"; sh.background_color = (0.25, 0.27, 0.42)
for m in bpy.data.materials:
    if m.use_nodes:
        for n in m.node_tree.nodes:
            if n.type == "TEX_IMAGE": n.interpolation = "Closest"
sc.render.resolution_x, sc.render.resolution_y = 640, 360
sc.render.filepath = a[0]
bpy.ops.render.render(write_still=True)
