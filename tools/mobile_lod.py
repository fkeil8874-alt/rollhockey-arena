"""Leichte Handy-Versionen der Ausrüstung: Materialfarben als Eckfarben, ein Material, weniger Dreiecke.
Vereinsfarbe = Magenta (1,0,1), Rollenfarbe = Cyan (0,1,1) als Platzhalter – der Spiel-Shader färbt sie um.
Aufruf: python3 mobile_lod.py -- <glb-ordner>
"""
import bpy, sys, os
D = sys.argv[sys.argv.index("--") + 1]
TARGET = {"goalie_glove": 900, "skate": 2600, "kneepad": 1300, "goalie_pad": 1500, "goalie_helmet": 1800, "goalie_blocker": 600, "glove_cuff": 400, "glove_back": 500, "glove_finger": 120}

for name, tris in TARGET.items():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if not os.path.exists(os.path.join(D, name + ".glb")): continue
    bpy.ops.import_scene.gltf(filepath=os.path.join(D, name + ".glb"))
    if not os.path.exists(os.path.join(D, name + ".glb")): continue
    obs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    ob = obs[0]
    me = ob.data
    # Farbe je Material
    cols = []
    for m in me.materials:
        n = m.name.upper()
        if n.startswith("TEAM"): c = (1.0, 0.0, 1.0, 1.0)
        elif n.startswith("WHEEL"): c = (0.0, 1.0, 1.0, 1.0)
        else:
            b = m.node_tree.nodes.get("Principled BSDF") if m.use_nodes else None
            c = tuple(b.inputs["Base Color"].default_value) if b else (0.5, 0.5, 0.5, 1.0)
            # Metall etwas heller, damit es ohne Spiegelung nicht stumpf wirkt
            if b and b.inputs["Metallic"].default_value > 0.5: c = tuple(min(1.0, x * 1.15) for x in c[:3]) + (1.0,)
        cols.append(c)
    attr = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    for p in me.polygons:
        c = cols[p.material_index] if p.material_index < len(cols) else (0.5, 0.5, 0.5, 1)
        for li in p.loop_indices: attr.data[li].color = c
    me.color_attributes.active_color = attr
    me.materials.clear()
    mm = bpy.data.materials.new("MOBILE"); me.materials.append(mm)
    cur = sum(len(p.vertices) - 2 for p in me.polygons)
    if cur > tris:
        bpy.context.view_layer.objects.active = ob
        md = ob.modifiers.new("dec", "DECIMATE"); md.ratio = tris / cur
        bpy.ops.object.modifier_apply(modifier="dec")
    for p in me.polygons: p.use_smooth = True
    bpy.ops.object.select_all(action="DESELECT"); ob.select_set(True)
    kw = dict(filepath=os.path.join(D, name + "_m.glb"), use_selection=True, export_format="GLB", export_yup=True, export_materials="EXPORT")
    try:
        bpy.ops.export_scene.gltf(export_vertex_color="ACTIVE", **kw)
    except TypeError:
        bpy.ops.export_scene.gltf(**kw)
    print(name, cur, "->", sum(len(p.vertices) - 2 for p in me.polygons))
