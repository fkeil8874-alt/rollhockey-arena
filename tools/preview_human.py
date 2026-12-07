# Vorschau einer Spielerfigur: Ganzkörper vorne, schräg, und Gesicht nah. Aufruf: python3 preview_human.py -- in.glb out_prefix
import bpy, sys, math
from mathutils import Vector
a = sys.argv[sys.argv.index("--") + 1:]
glb, out = a[0], a[1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=glb)
sc = bpy.context.scene
sc.render.engine = "CYCLES"; sc.cycles.samples = 40; sc.cycles.device = "CPU"
sc.render.resolution_x = 700; sc.render.resolution_y = 900
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.62, 0.64, 0.68, 1); w.node_tree.nodes["Background"].inputs[1].default_value = 0.7
bpy.ops.object.light_add(type="AREA", location=(1.2, -1.8, 2.6)); L = bpy.context.object; L.data.energy = 220; L.data.size = 1.5
L.rotation_euler = (math.radians(50), 0, math.radians(30))
bpy.ops.object.light_add(type="AREA", location=(-1.5, 1.2, 2.0)); L2 = bpy.context.object; L2.data.energy = 90; L2.data.size = 1.0
L2.rotation_euler = (math.radians(-50), 0, math.radians(200))
bpy.ops.mesh.primitive_plane_add(size=6)
m = bpy.data.materials.new("floor"); m.use_nodes = True
m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.6, 0.45, 0.28, 1); bpy.context.object.data.materials.append(m)
shots = [("front", Vector((0, -3.6, 1.0)), Vector((0, 0, 0.9)), 50), ("side", Vector((2.4, -2.6, 1.2)), Vector((0, 0, 0.9)), 50),
         ("face", Vector((0.25, -0.95, 1.74)), Vector((0, 0, 1.70)), 70)]
for name, pos, tgt, lens in shots:
    cd = bpy.data.cameras.new(name); cd.lens = lens
    cam = bpy.data.objects.new(name, cd); sc.collection.objects.link(cam)
    cam.location = pos; cam.rotation_euler = (tgt - pos).to_track_quat("-Z", "Y").to_euler()
    sc.camera = cam; sc.render.filepath = f"{out}_{name}.png"
    bpy.ops.render.render(write_still=True)
