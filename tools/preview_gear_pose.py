# Vorschau: Figur in Hockey-Haltung (Knie gebeugt, Finger zur Faust) – prüft, ob Handschuh/Knieschoner mitgehen.
import bpy, sys, math
from mathutils import Vector, Euler
a = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=a[0])
arm = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]
pb = arm.pose.bones
def rot(n, x=0, y=0, z=0):
    for k in (n, "mixamorig_" + n, "mixamorig:" + n):
        if k in pb:
            pb[k].rotation_mode = "XYZ"; pb[k].rotation_euler = Euler((math.radians(x), math.radians(y), math.radians(z)))
            return
for s in ("Left", "Right"):
    rot(s + "UpLeg", -70, 0, 0); rot(s + "Leg", 95, 0, 0)
    for f in ("Index", "Middle", "Ring", "Pinky"):
        for k in (1, 2, 3): rot(s + "Hand" + f + str(k), 55 if s == "Left" else 55, 0, 0)
    rot(s + "HandThumb2", 0, 0, 30 if s == "Left" else -30)
sc = bpy.context.scene
sc.render.engine = "CYCLES"; sc.cycles.samples = 32; sc.cycles.device = "CPU"
sc.render.resolution_x = 800; sc.render.resolution_y = 800
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.62, 0.64, 0.68, 1); w.node_tree.nodes["Background"].inputs[1].default_value = 0.8
bpy.ops.object.light_add(type="AREA", location=(1.0, -1.6, 2.2)); L = bpy.context.object; L.data.energy = 200; L.data.size = 1.5
L.rotation_euler = (math.radians(45), 0, math.radians(30))
bpy.context.view_layer.update()
def bw(n):
    for k in ("mixamorig_" + n, "mixamorig:" + n, n):
        if k in pb: return arm.matrix_world @ pb[k].head
shots = [("knee", bw("LeftLeg"), Vector((0.25, -0.55, 0.15)), 60), ("hand", bw("RightHand"), Vector((-0.1, -0.35, 0.12)), 60),
         ("hand2", bw("LeftHand"), Vector((0.32, -0.12, 0.1)), 60), ("full", bw("Hips"), Vector((1.4, -2.2, 0.3)), 50)]
for name, tgt, d, lens in shots:
    cd = bpy.data.cameras.new(name); cd.lens = lens
    cam = bpy.data.objects.new(name, cd); sc.collection.objects.link(cam)
    cam.location = tgt + d; cam.rotation_euler = (tgt - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.camera = cam; sc.render.filepath = f"{a[1]}_{name}.png"
    bpy.ops.render.render(write_still=True)
