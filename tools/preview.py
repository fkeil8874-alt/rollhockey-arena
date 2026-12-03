import bpy, sys, math
from mathutils import Vector
args = sys.argv[sys.argv.index("--") + 1:]
glb, out = args[0], args[1]
dist = float(args[2]) if len(args) > 2 else 0.6
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=glb)
obs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
mn = Vector((1e9,) * 3); mx = Vector((-1e9,) * 3)
for o in obs:
    for c in o.bound_box:
        w = o.matrix_world @ Vector(c); mn = Vector(map(min, mn, w)); mx = Vector(map(max, mx, w))
ctr = (mn + mx) / 2
sc = bpy.context.scene
sc.render.engine = "CYCLES"; sc.cycles.samples = 48; sc.cycles.device = "CPU"
sc.render.resolution_x = 900; sc.render.resolution_y = 600
world = bpy.data.worlds.new("w"); sc.world = world; world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.75, 0.72, 0.68, 1); world.node_tree.nodes["Background"].inputs[1].default_value = 0.6
bpy.ops.object.light_add(type="AREA", location=(ctr.x + 0.5, ctr.y - 0.6, ctr.z + 0.9)); L = bpy.context.object; L.data.energy = 60; L.data.size = 0.8
L.rotation_euler = (math.radians(40), 0, math.radians(30))
bpy.ops.mesh.primitive_plane_add(size=4, location=(ctr.x, ctr.y, mn.z))
fl = bpy.context.object; m = bpy.data.materials.new("floor"); m.use_nodes = True
m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.55, 0.38, 0.2, 1); fl.data.materials.append(m)
views = [(1, -0.35, 0.35), (-0.6, -1, 0.5), (0.05, 1, 0.3)]
for i, (dx, dy, dz) in enumerate(views):
    cam_d = bpy.data.cameras.new("c"); cam_d.lens = 50
    cam = bpy.data.objects.new("cam", cam_d); sc.collection.objects.link(cam)
    d = Vector((dx, dy, dz)).normalized() * dist
    cam.location = ctr + d
    cam.rotation_euler = (ctr - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.camera = cam
    sc.render.filepath = f"{out}_{i}.png"
    bpy.ops.render.render(write_still=True)
