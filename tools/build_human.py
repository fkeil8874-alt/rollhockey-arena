# Baut einen Rollhockey-Spieler mit MakeHuman (MPFB 2, Inhalte CC0) und exportiert ihn als GLB.
# Aufruf: python3 tools/build_human.py <ausgabe.glb> <variante 0..n>
# Voraussetzung: MPFB als Blender-Erweiterung "user_default/mpfb" + makehuman_system_assets im MPFB-Datenordner.
#
# Ergebnis: Mixamo-Skelett (Hips, Spine, LeftArm … – passt direkt zu player_model.gd),
# Körper (Material SKIN), Trikot (JERSEY) und kurze Hose (SHORTS) mit echten Stofffalten,
# Haare (HAIR), Augen (EYES), Augenbrauen (BROWS). Polygonzahl fürs Handy reduziert.
import sys, bpy, addon_utils, importlib, os, math
from mathutils import Vector, Matrix

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
OUT = args[0]
VAR = int(args[1]) if len(args) > 1 else 0
LOWPOLY = "--high" not in args
GOALIE = "--goalie" in args     # Torwart: gepolstertes Langarm-Trikot (Peto darunter), lange Polsterhose, dicke Torwarthandschuhe

addon_utils.enable("bl_ext.user_default.mpfb", default_set=True)
def imp(n, k):
    for m in list(sys.modules):
        if m.endswith(n): return getattr(importlib.import_module(m), k)
HumanService = imp("mpfb.services.humanservice", "HumanService")
AssetService = imp("mpfb.services.assetservice", "AssetService")
TargetService = imp("mpfb.services.targetservice", "TargetService")
Props = imp("mpfb.entities.objectproperties", "HumanObjectProperties")
ExportService = imp("mpfb.services.exportservice", "ExportService")
ObjectService = imp("mpfb.services.objectservice", "ObjectService")

# Spieler-Typen: Herkunft, Haut, Frisur, Körperbau (Rollhockey: athletisch, eher kompakt)
VARIANTS = [
    {"eth": (0, 0, 1), "skin": "young_caucasian_male.mhmat", "hair": "short02.mhclo", "brow": "eyebrow001.mhclo", "muscle": 0.72, "weight": 0.48, "height": 0.55, "age": 0.5},
    {"eth": (0.15, 0, 0.85), "skin": "young_caucasian_male2.mhmat", "hair": "short04.mhclo", "brow": "eyebrow006.mhclo", "muscle": 0.65, "weight": 0.55, "height": 0.62, "age": 0.53},
    {"eth": (0, 0, 1), "skin": "middleage_caucasian_male.mhmat", "hair": "short03.mhclo", "brow": "eyebrow009.mhclo", "muscle": 0.7, "weight": 0.52, "height": 0.5, "age": 0.6},
    {"eth": (0.9, 0, 0.1), "skin": "young_african_male.mhmat", "hair": "short04.mhclo", "brow": "eyebrow002.mhclo", "muscle": 0.78, "weight": 0.45, "height": 0.6, "age": 0.5},
    {"eth": (0, 0.2, 0.8), "skin": "young_caucasian_male.mhmat", "hair": "short01.mhclo", "brow": "eyebrow004.mhclo", "muscle": 0.68, "weight": 0.5, "height": 0.48, "age": 0.47},
    {"eth": (0.35, 0, 0.65), "skin": "young_caucasian_male2.mhmat", "hair": "afro01.mhclo", "brow": "eyebrow010.mhclo", "muscle": 0.74, "weight": 0.47, "height": 0.58, "age": 0.5},
]
V = VARIANTS[VAR % len(VARIANTS)]

bpy.ops.wm.read_factory_settings(use_empty=True)
addon_utils.enable("bl_ext.user_default.mpfb", default_set=True)
h = HumanService.create_human()
for k, v in [("gender", 1.0), ("age", V["age"]), ("muscle", V["muscle"]), ("weight", V["weight"]), ("height", V["height"] + 0.15), ("proportions", 0.9),
             ("african", V["eth"][0]), ("asian", V["eth"][1]), ("caucasian", V["eth"][2])]:
    Props.set_value(k, v, entity_reference=h)
TargetService.reapply_macro_details(h)

def asset(sub, name):
    p = AssetService.find_asset_absolute_path(name, asset_subdir=sub)
    if p is None: raise RuntimeError("fehlt: " + sub + "/" + name)
    return p

HumanService.set_character_skin(asset("skins", V["skin"]), h, skin_type="GAMEENGINE")
rig = HumanService.add_builtin_rig(h, "mixamo")
parts = {}
for sub, name, typ in [("eyes", "low-poly.mhclo", "Eyes"), ("eyebrows", V["brow"], "Eyebrows"), ("hair", V["hair"], "Hair"),
                       ("clothes", "male_casualsuit06.mhclo", "Clothes")]:
    parts[typ] = HumanService.add_mhclo_asset(asset(sub, name), h, asset_type=typ, material_type="GAMEENGINE", subdiv_levels=0)

# Kurze Hose statt Jeans: Beine unterhalb des Knies dürfen nicht ausgeblendet werden.
# Die Kleidung legt eine Maske (Modifier) auf den Körper – deren Vertex-Gruppe unterhalb der Schnitthöhe leeren.
mw = h.matrix_world
zs = [ (mw @ v.co).z for v in h.data.vertices ]
zmin, zmax = min(zs), max(zs)
H = zmax - zmin
KNEE_CUT = zmin + H * 0.37      # Hosenbein endet knapp über dem Knie
for mod in h.modifiers:
    if mod.type == "MASK" and mod.vertex_group and mod.invert_vertex_group and mod.vertex_group != "body":
        vg = h.vertex_groups.get(mod.vertex_group)
        if vg:
            low = [v.index for v in h.data.vertices if (mw @ v.co).z < KNEE_CUT + H * 0.02]
            vg.remove(low)

# Torwart: Körper komplett lassen (Trikot und Hose werden später aus der Hautoberfläche abgeleitet)
if GOALIE:
    for mod in list(h.modifiers):
        if mod.type == "MASK": h.modifiers.remove(mod)

# Export-Kopie: Modifier backen, Helfer-Geometrie entfernen
root = ExportService.create_character_copy(h, name_suffix="_x")
body = ObjectService.find_object_of_type_amongst_nearest_relatives(root, "Basemesh")
ExportService.bake_modifiers_remove_helpers(body, bake_masks=True, bake_subdiv=True, remove_helpers=True, also_proxy=True)

objs = [o for o in bpy.data.objects if o.type == "MESH" and (o.parent == root or o.parent is not None and o.parent.parent == root or o == body)]
# Originale (nicht-Export) löschen
keep = set(objs) | {root}
for o in list(bpy.data.objects):
    if o not in keep: bpy.data.objects.remove(o, do_unlink=True)

def kind(o):
    n = o.name.lower()
    if o == body: return "body"
    if "casualsuit" in n: return "clothes"
    if "eyebrow" in n: return "brows"
    if "eye" in n or "low-poly" in n or "high-poly" in n: return "eyes"
    return "hair"

import bmesh
def sample_tex(mat):
    for n in mat.node_tree.nodes:
        if n.type == "TEX_IMAGE" and n.image and "diffuse" in n.image.name.lower(): return n.image
    for n in mat.node_tree.nodes:
        if n.type == "TEX_IMAGE" and n.image: return n.image
    return None

def split_clothes(o):
    """Trikot (weißes T-Shirt) und Hose (Jeans) trennen – über die Farbe der Textur je Fläche. Hose auf Shorts kürzen."""
    img = sample_tex(o.active_material)
    W, Hh = img.size; px = img.pixels[:]
    me = o.data; bm = bmesh.new(); bm.from_mesh(me)
    uvl = bm.loops.layers.uv.active
    mwo = o.matrix_world
    shirt, cut = [], []
    for f in bm.faces:
        u = sum(l[uvl].uv.x for l in f.loops) / len(f.loops); v = sum(l[uvl].uv.y for l in f.loops) / len(f.loops)
        x = min(W - 1, max(0, int(u % 1.0 * W))); y = min(Hh - 1, max(0, int(v % 1.0 * Hh)))
        i = (y * W + x) * 4
        r, g, b = px[i], px[i + 1], px[i + 2]
        zc = sum((mwo @ vv.co).z for vv in f.verts) / len(f.verts)
        white = min(r, g, b) > 0.5 and (b - r) < 0.07 and zc > zmin + H * 0.5
        if white: shirt.append(f)
        elif zc < KNEE_CUT: cut.append(f)
    bmesh.ops.delete(bm, geom=cut, context="FACES")
    for f in bm.faces: f.material_index = 0
    bm.faces.ensure_lookup_table()
    shirt_set = set(f.index for f in bm.faces if f in set(shirt))
    bm.to_mesh(me); bm.free()
    # Trikot als eigenes Objekt abtrennen
    bpy.ops.object.select_all(action="DESELECT"); o.select_set(True); bpy.context.view_layer.objects.active = o
    bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="DESELECT"); bpy.ops.object.mode_set(mode="OBJECT")
    for p in o.data.polygons: p.select = p.index in shirt_set
    bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.separate(type="SELECTED"); bpy.ops.object.mode_set(mode="OBJECT")
    shirt_o = [x for x in bpy.context.selected_objects if x != o][0]
    return shirt_o, o

print("OBJEKTE", [(o.name, o.parent.name if o.parent else None) for o in objs])
result = {}
for o in objs:
    k = kind(o)
    if k == "clothes":
        sh, pa = split_clothes(o)
        result["jersey"] = sh; result["shorts"] = pa
    else:
        result[k] = o

def rename_mat(o, name):
    m = o.active_material.copy(); m.name = name
    o.data.materials.clear(); o.data.materials.append(m)
rename_mat(result["body"], "SKIN"); rename_mat(result["jersey"], "JERSEY"); rename_mat(result["shorts"], "SHORTS")
rename_mat(result["hair"], "HAIR"); rename_mat(result["eyes"], "EYES"); rename_mat(result["brows"], "BROWS")
for k, o in result.items(): o.name = k.upper(); o.data.name = k.upper()

# Trikot und Hose: Original-Farbbild (Logo, Jeans) durch einfarbige Fläche ersetzen –
# Falten bleiben über Normal- und AO-Map erhalten, die Vereinsfarbe kommt im Spiel dazu.
def plain_diffuse(o, col):
    m = o.active_material
    for n in m.node_tree.nodes:
        if n.type == "TEX_IMAGE" and n.image and "diffuse" in n.image.name.lower():
            img = bpy.data.images.new(o.name + "_base", 16, 16); img.pixels = list(col) * 256
            n.image = img
plain_diffuse(result["jersey"], (1, 1, 1, 1))
plain_diffuse(result["shorts"], (0.85, 0.85, 0.85, 1))

def decimate(o, ratio):
    if ratio >= 0.999: return
    bpy.ops.object.select_all(action="DESELECT"); o.select_set(True)
    bpy.context.view_layer.objects.active = o
    if o.data.shape_keys: bpy.ops.object.shape_key_remove(all=True, apply_mix=True)
    m = o.modifiers.new("dec", "DECIMATE"); m.ratio = ratio
    # Armature-Modifier muss nach dem Decimate kommen
    while o.modifiers[0].name != "dec": bpy.ops.object.modifier_move_up(modifier="dec")
    bpy.ops.object.modifier_apply(modifier="dec")

# Durchstechen verhindern: Trikot/Hose 7 mm nach außen, Haut unter dem Stoff 6 mm nach innen
from mathutils.bvhtree import BVHTree
def push_apart(cloth, body, out=0.007, inward=0.006, reach=0.03):
    cw = cloth.matrix_world; bw = body.matrix_world; bwi = bw.inverted()
    cloth.data.calc_normals_split() if hasattr(cloth.data, "calc_normals_split") else None
    for v in cloth.data.vertices:
        v.co = v.co + v.normal * (out / max(cw.to_scale().x, 1e-6))
    import bmesh as _bm
    bm = _bm.new(); bm.from_mesh(cloth.data); bm.transform(cw)
    tree = BVHTree.FromBMesh(bm); bm.free()
    kb = body.data.shape_keys
    for v in body.data.vertices:
        pw = bw @ v.co
        hit = tree.find_nearest(pw, reach)
        if hit[0] is not None:
            nw = (bw.to_3x3() @ v.normal).normalized()
            v.co = bwi @ (pw - nw * inward)
for c in ("jersey", "shorts"):
    if result["body"].data.shape_keys:
        bpy.ops.object.select_all(action="DESELECT"); result["body"].select_set(True); bpy.context.view_layer.objects.active = result["body"]
        bpy.ops.object.shape_key_remove(all=True, apply_mix=True)
    o = result[c]
    if o.data.shape_keys:
        bpy.ops.object.select_all(action="DESELECT"); o.select_set(True); bpy.context.view_layer.objects.active = o
        bpy.ops.object.shape_key_remove(all=True, apply_mix=True)
    push_apart(o, result["body"])

# ---------------------------------------------------------------------------------------------
# Stofffall: Trikot und Hose sitzen sonst wie aufgemalt. Etwas weiter machen und mit Blenders Stoffsimulation
# (Polyester: leicht, wenig Biegesteifigkeit) über den Körper fallen lassen; oben (Schultern/Bund) festgehalten.
# Die Knochengewichte bleiben erhalten (gleiche Punkte), die Kleidung bewegt sich danach weiter mit dem Körper.
def drape(o, pin_fn, loose_fn, frames=28, mass=0.12, bend=0.15):
    bpy.ops.object.select_all(action="DESELECT"); o.select_set(True); bpy.context.view_layer.objects.active = o
    mw_ = o.matrix_world; mwi_ = mw_.inverted()
    o.data.calc_normals_split() if hasattr(o.data, "calc_normals_split") else None
    for v in o.data.vertices:
        pw = mw_ @ v.co; nw = (mw_.to_3x3() @ v.normal).normalized()
        v.co = mwi_ @ (pw + nw * loose_fn(pw))
    pin = o.vertex_groups.new(name="PIN_DRAPE")
    for v in o.data.vertices:
        w = pin_fn(mw_ @ v.co)
        if w > 0: pin.add([v.index], w, "REPLACE")
    arm_mods = [m for m in o.modifiers if m.type == "ARMATURE"]
    for m in arm_mods: m.show_viewport = False
    cl = o.modifiers.new("drape", "CLOTH")
    st = cl.settings
    st.quality = 6; st.mass = mass; st.tension_stiffness = 12; st.compression_stiffness = 12
    st.bending_stiffness = bend; st.vertex_group_mass = "PIN_DRAPE"; st.pin_stiffness = 1.0
    cl.collision_settings.use_collision = True; cl.collision_settings.distance_min = 0.004
    cl.collision_settings.use_self_collision = False
    sc = bpy.context.scene; sc.frame_start = 1; sc.frame_end = frames
    cl.point_cache.frame_start = 1; cl.point_cache.frame_end = frames
    for f in range(1, frames + 1): sc.frame_set(f)
    while o.modifiers[0].name != "drape": bpy.ops.object.modifier_move_up(modifier="drape")
    bpy.ops.object.modifier_apply(modifier="drape")
    for m in arm_mods: m.show_viewport = True
    g_ = o.vertex_groups.get("PIN_DRAPE")
    if g_ is not None: o.vertex_groups.remove(g_)
    sc.frame_set(1)

if not GOALIE:
    bdy = result["body"]
    bpy.ops.object.select_all(action="DESELECT"); bpy.context.view_layer.objects.active = bdy
    colm = bdy.modifiers.new("coll", "COLLISION"); colm.settings.thickness_outer = 0.006
    arm_b = root
    def bh(n):
        b = arm_b.data.bones.get("mixamorig:" + n) or arm_b.data.bones.get(n)
        return arm_b.matrix_world @ b.head_local
    sh_z = (bh("LeftArm").z + bh("RightArm").z) / 2; hip_z = bh("Hips").z; knee_z = (bh("LeftLeg").z + bh("RightLeg").z) / 2
    # Trikot: Schulterpartie fest, darunter locker; unten 1–2 cm weiter (fällt über die Hose)
    drape(result["jersey"], lambda pw: 1.0 if pw.z > sh_z - 0.04 else max(0.0, (pw.z - (sh_z - 0.12)) / 0.08),
          lambda pw: 0.006 + 0.014 * max(0.0, min(1.0, (sh_z - 0.1 - pw.z) / 0.35)))
    # Hose: Bund fest, Beine weiter (Hosenbein flattert frei)
    drape(result["shorts"], lambda pw: 1.0 if pw.z > hip_z - 0.02 else max(0.0, (pw.z - (hip_z - 0.1)) / 0.08),
          lambda pw: 0.005 + 0.012 * max(0.0, min(1.0, (hip_z - 0.08 - pw.z) / 0.3)), mass=0.15, bend=0.25)
    bdy.modifiers.remove(colm)
    # Gewicht fürs Flattern im Spiel (Shader): 0 oben (fest am Körper), 1 am Saum bzw. Hosenbein
    def hem_color(o, top_z, bot_z):
        me = o.data; mwh = o.matrix_world
        ca = me.color_attributes.new("HEM", "FLOAT_COLOR", "POINT")
        for v in me.vertices:
            z = (mwh @ v.co).z
            w = max(0.0, min(1.0, (top_z - z) / max(0.01, top_z - bot_z))) ** 1.5
            ca.data[v.index].color = (w, w, w, 1.0)
        me.color_attributes.active_color = ca
    hem_color(result["jersey"], sh_z - 0.16, hip_z - 0.14)
    hem_color(result["shorts"], hip_z - 0.1, knee_z + 0.04)

# ---------------------------------------------------------------------------------------------
# Handschuhe und Knieschoner als Teil der Figur: aus der Körperoberfläche abgeleitet und mit den
# gleichen Knochengewichten gebunden -> verformen sich exakt mit Fingern und Knie (wie Kleidung).
import bmesh as _bm
TEXD = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "models", "gear_tex")
def _tex(name):
    img = bpy.data.images.get(name + ".png") or bpy.data.images.load(os.path.join(TEXD, name + ".png"))
    img.colorspace_settings.name = "Non-Color"
    return img
def gmat(name, col, rough, nrm=None, nstr=0.8):
    m = bpy.data.materials.new(name); m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (*col, 1.0); b.inputs["Roughness"].default_value = rough
    if nrm and os.path.exists(os.path.join(TEXD, nrm + ".png")):
        ti = m.node_tree.nodes.new("ShaderNodeTexImage"); ti.image = _tex(nrm)
        uvn = m.node_tree.nodes.new("ShaderNodeUVMap")
        mp = m.node_tree.nodes.new("ShaderNodeMapping"); mp.inputs["Scale"].default_value = (6, 6, 6)
        m.node_tree.links.new(uvn.outputs["UV"], mp.inputs["Vector"]); m.node_tree.links.new(mp.outputs["Vector"], ti.inputs["Vector"])
        nm = m.node_tree.nodes.new("ShaderNodeNormalMap"); nm.inputs["Strength"].default_value = nstr
        m.node_tree.links.new(ti.outputs["Color"], nm.inputs["Color"]); m.node_tree.links.new(nm.outputs["Normal"], b.inputs["Normal"])
    return m

body = result["body"]
bw = body.matrix_world
arm = root
def bone_head(n):
    b = arm.data.bones.get("mixamorig:" + n) or arm.data.bones.get(n)
    return arm.matrix_world @ b.head_local
gidx = {g.name.replace("mixamorig:", ""): g.index for g in body.vertex_groups}
def wsum(v, pred):
    return sum(g.weight for g in v.groups if pred(body.vertex_groups[g.group].name.replace("mixamorig:", "")))

def derive(name, keep_vert, offset_fn, mats, mat_fn, thickness=0.0018, planes=(), cuts=0, smooth=0):
    """planes: [(punkt, normale)] – sauberer, gerader Schnitt; behalten wird die Seite, in die die Normale zeigt."""
    o = body.copy(); o.data = body.data.copy(); o.name = name; o.data.name = name
    bpy.context.collection.objects.link(o)
    me = o.data
    keep = [keep_vert(v) for v in me.vertices]
    bm = _bm.new(); bm.from_mesh(me); bm.verts.ensure_lookup_table()
    # grobe Auswahl (Körperteil) großzügig: Fläche bleibt, wenn eine ihrer Ecken passt
    dead = [f for f in bm.faces if not any(keep[v.index] for v in f.verts)]
    _bm.ops.delete(bm, geom=dead, context="FACES")
    bwi = bw.inverted()
    for (pt, nrm) in planes:
        pl = bwi @ pt; nl = (bwi.to_3x3() @ nrm).normalized()
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        _bm.ops.bisect_plane(bm, geom=geom, plane_co=pl, plane_no=nl, clear_inner=True, dist=1e-5)
    if cuts:
        _bm.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=cuts, use_grid_fill=True, smooth=1.0)
    print("DERIVE", name, len(bm.faces), "Flächen")
    loose = [v for v in bm.verts if not v.link_faces]
    _bm.ops.delete(bm, geom=loose, context="VERTS")
    bm.normal_update()
    for v in bm.verts:
        pw = bw @ v.co; nw = (bw.to_3x3() @ v.normal).normalized()
        v.co = bw.inverted() @ (pw + nw * offset_fn(pw, nw))
    if smooth:
        inner = [v for v in bm.verts if not v.is_boundary]
        for _ in range(smooth):
            _bm.ops.smooth_vert(bm, verts=inner, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    bm.normal_update()
    me2 = me; bm.to_mesh(me2); bm.free()
    me2.materials.clear()
    for m in mats: me2.materials.append(m)
    for p in me2.polygons:
        c = bw @ p.center; n = (bw.to_3x3() @ p.normal).normalized()
        p.material_index = mat_fn(c, n)
        p.use_smooth = True
    bpy.ops.object.select_all(action="DESELECT"); bpy.context.view_layer.objects.active = o; o.select_set(True)
    sm = o.modifiers.new("solid", "SOLIDIFY"); sm.thickness = thickness; sm.offset = -1
    while o.modifiers[0].name != "solid": bpy.ops.object.modifier_move_up(modifier="solid")
    bpy.ops.object.modifier_apply(modifier="solid")
    return o

FWD = Vector((0, -1, 0))
# --- Handschuhe
glove_team = gmat("TEAM_GLOVE", (1, 1, 1), 0.62, "nylon_n", 0.7)
glove_palm = gmat("GLOVE_PALM", (0.06, 0.06, 0.065), 0.8, "leather_n", 0.5)
glove_trim = gmat("GLOVE_TRIM", (0.03, 0.03, 0.035), 0.75, "knit_n", 0.6)
for side in ("Left", "Right"):
    hp = bone_head(side + "Hand"); i1 = bone_head(side + "HandIndex1"); p1 = bone_head(side + "HandPinky1")
    m1 = bone_head(side + "HandMiddle1"); t2 = bone_head(side + "HandThumb2")
    zf = (m1 - hp).normalized()
    xs = (p1 - i1); xs = (xs - zf * xs.dot(zf)).normalized()
    t = t2 - (i1 + p1) / 2; t = t - zf * t.dot(zf) - xs * t.dot(xs)
    back = -t.normalized()
    elbow = bone_head(side + "ForeArm"); fdir = (hp - elbow).normalized()
    CUFF = 0.15 if GOALIE else 0.075
    # Torwart (World Skate Art. 10.4): max. 40 cm hoch, 5 cm dick; Fanghand (links) steifer und flacher gepolstert
    GBACK = (0.03 if side == "Left" else 0.02) if GOALIE else 0.0045
    def is_hand(n, s=side): return n.startswith(s + "Hand")
    def keep(v, s=side):
        pw = bw @ v.co
        if wsum(v, lambda n: is_hand(n, s)) > 0.25: return True
        a = (pw - hp).dot(fdir)
        return -CUFF < a < 0.02 and wsum(v, lambda n: n == s + "ForeArm" or is_hand(n, s)) > 0.5
    def off(pw, nw, hp=hp, fdir=fdir, back=back, CUFF=CUFF, GBACK=GBACK):
        a = (pw - hp).dot(fdir)
        if a < 0.005:                                  # Stulpe: weiter, leicht ausgestellt
            if GOALIE: return 0.014 + 0.016 * min(1.0, -a / CUFF)
            return 0.007 + 0.006 * min(1.0, -a / CUFF)
        bk = max(0.0, nw.dot(back))
        # Handrücken/Fingerrücken gepolstert, Handfläche dünn
        return (0.006 if GOALIE else 0.0025) + GBACK * bk ** (0.8 if GOALIE else 1.2)
    def mfn(c, n, hp=hp, fdir=fdir, back=back, CUFF=CUFF):
        a = (c - hp).dot(fdir)
        if a < -CUFF + 0.01: return 2                  # Abschlusskante
        if a >= 0.0 and n.dot(back) < -0.35: return 1  # Handfläche
        return 0
    def keep2(v, s=side):
        return wsum(v, lambda n: is_hand(n, s) or n == s + "ForeArm") > 0.5
    derive("GLOVE_" + side[0], keep2, off, [glove_team, glove_palm, glove_trim], mfn, planes=[(hp - fdir * CUFF, fdir)])

# --- Knieschoner
knee_cap = gmat("KNEE_CAP", (0.05, 0.052, 0.058), 0.55, "nylon_n", 0.35)
knee_fab = gmat("KNEE_FABRIC", (0.025, 0.026, 0.03), 0.9, "knit_n", 0.8)
knee_team = gmat("TEAM_KNEE", (1, 1, 1), 0.5, "nylon_n", 0.35)
for side in (() if GOALIE else ("Left", "Right")):
    kh = bone_head(side + "Leg"); hh = bone_head(side + "UpLeg"); fh = bone_head(side + "Foot")
    up = ((hh - kh).normalized() + (kh - fh).normalized()).normalized()
    LO, HI = -0.125, 0.10
    def keep(v, s=side, kh=kh, up=up):
        pw = bw @ v.co; a = (pw - kh).dot(up)
        return LO < a < HI and wsum(v, lambda n: n in (s + "Leg", s + "UpLeg")) > 0.6
    def front(nw, up=up):
        f = (nw - up * nw.dot(up)); 
        return 0.0 if f.length < 1e-6 else f.normalized().dot(FWD)
    def off(pw, nw, kh=kh, up=up):
        a = (pw - kh).dot(up); f = max(0.0, front(nw))
        edge = min(1.0, (a - LO) / 0.015, (HI - a) / 0.015)
        seg = 0.5 + 0.5 * math.cos(2 * math.pi * (a - LO) / ((HI - LO) / 3))   # 3 Polstersegmente
        pad = (0.016 + 0.007 * (1 - seg) ** 2) * f ** 1.1 + 0.02 * math.exp(-(a / 0.045) ** 2) * f ** 1.6
        return 0.004 + pad * max(0.0, edge) ** 0.7
    def mfn(c, n, kh=kh, up=up):
        a = (c - kh).dot(up); f = front(n)
        if f > 0.35:
            return 2 if 0.055 < a < 0.075 else 0
        return 1
    def keep2(v, s=side):
        return wsum(v, lambda n: n in (s + "Leg", s + "UpLeg")) > 0.5
    derive("KNEE_" + side[0], keep2, off, [knee_cap, knee_fab, knee_team], mfn, 0.002, planes=[(kh + up * LO, up), (kh + up * HI, -up)], cuts=2)


# --- Rollschuhe: Stiefel fest am Fuß, Schaftrand weich zum Schienbein (folgt dem Bein beim Vorbeugen)
SKATE_GLB = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "models", "gear", "skate.glb")
GAME_FOOT_PITCH = math.atan2(0.55, 0.8)       # so richtet player_model.gd den Fuß aus (Knöchel -> Zehen, nach unten)
for side in ("Left", "Right"):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=SKATE_GLB)
    new = [o for o in bpy.data.objects if o not in before]
    sko = [o for o in new if o.type == "MESH"][0]
    for o in new:
        if o != sko: bpy.data.objects.remove(o, do_unlink=True)
    sko.parent = None
    bpy.ops.object.select_all(action="DESELECT"); bpy.context.view_layer.objects.active = sko; sko.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    me = sko.data
    zloc = [v.co.z for v in me.vertices]            # Skate-Höhe: Boden 0, Knöchel 0.17
    fh = bone_head(side + "Foot"); th = bone_head(side + "ToeBase")
    d = th - fh; horiz = Vector((d.x, d.y, 0)).normalized()
    rest_pitch = math.atan2(-d.z, Vector((d.x, d.y)).length)
    yaw = math.atan2(horiz.x, -horiz.y)             # Skate schaut nach -Y
    # Im Spiel steht der Fuß um GAME_FOOT_PITCH geneigt; die Ruhelage hat rest_pitch -> Unterschied ausgleichen,
    # damit die Rollen flach am Boden stehen, wenn das Spiel den Fuß ausrichtet.
    tilt = rest_pitch - GAME_FOOT_PITCH
    M = Matrix.Translation(fh) @ Matrix.Rotation(-yaw, 4, "Z") @ Matrix.Rotation(tilt, 4, "X") @ Matrix.Translation((0, 0, -0.17))
    me.transform(M)
    sko.name = "SKATE_" + side[0]; me.name = sko.name
    # Schaft steif wie echtes Leder: nur der oberste Rand folgt ein wenig dem Schienbein (sonst verzieht sich der Stiefel wie Gummi)
    # Unterer Schuh fest am Fuß; der Schaft (Manschette über dem Knöchel) folgt als Ganzes dem Schienbein –
    # kurzer Übergang am Knöchel, damit nichts verzieht und das Bein nicht durch den Schaft sticht
    for gname, wfn in ((("mixamorig:" + side + "Foot"), lambda z: 1.0 - max(0.0, min(1.0, (z - 0.185) / 0.025))),
                       (("mixamorig:" + side + "Leg"), lambda z: max(0.0, min(1.0, (z - 0.185) / 0.025)))):
        vg = sko.vertex_groups.new(name=gname)
        for i, z in enumerate(zloc):
            w = wfn(z)
            if w > 0.001: vg.add([i], w, "REPLACE")
    sko.parent = root
    am = sko.modifiers.new("Armature", "ARMATURE"); am.object = root
    result["skate_" + side[0].lower()] = sko

for k in ("GLOVE_L", "GLOVE_R") + (() if GOALIE else ("KNEE_L", "KNEE_R")):
    o = bpy.data.objects[k]; result[k.lower()] = o

# --- Torwart: Trikot über dem Brustpanzer (Peto, World Skate Art. 10: deckt Schultern und Arme, max. 1,5 cm),
#     lange gepolsterte Hose. Beides aus der Körperoberfläche abgeleitet -> bewegt sich mit wie Kleidung.
if GOALIE:
    UP = Vector((0, 0, 1))
    hips = bone_head("Hips"); neck = bone_head("Neck")
    TORSO = ("Spine", "Spine1", "Spine2", "LeftShoulder", "RightShoulder")
    ARMS = ("LeftArm", "RightArm", "LeftForeArm", "RightForeArm")
    LEGS = ("LeftUpLeg", "RightUpLeg", "LeftLeg", "RightLeg")
    wr = {}
    for sd in ("Left", "Right"):
        hp_ = bone_head(sd + "Hand"); el = bone_head(sd + "ForeArm")
        wr[sd] = (hp_, (hp_ - el).normalized(), el, bone_head(sd + "Arm"))
    def jkeep(v):
        pw = bw @ v.co
        if wsum(v, lambda n: n.startswith("Head") or n == "Neck") > 0.45: return False
        if wsum(v, lambda n: n in LEGS) > 0.45: return False
        for sd in ("Left", "Right"):
            hp_, fd, el, sh = wr[sd]
            if wsum(v, lambda n, sd=sd: n.startswith(sd + "Hand")) > 0.2: return False
            if wsum(v, lambda n, sd=sd: n == sd + "ForeArm") > 0.3 and (pw - hp_).dot(fd) > -0.09: return False
        if wsum(v, lambda n: n == "Hips") > 0.5 and pw.z < hips.z - 0.05: return False
        return wsum(v, lambda n: n in TORSO or n in ARMS or n == "Hips" or n == "Neck") > 0.5
    def joff(pw, nw):
        o = 0.013
        tz = (pw.z - hips.z) / max(0.01, neck.z - hips.z)
        side_x = abs(pw.x - hips.x)
        torso = max(0.0, min(1.0, (0.2 - side_x) / 0.06 + 1.0)) * max(0.0, min(1.0, tz * 4.0 + 0.6))
        o += 0.026 * torso                                                  # Brust-/Rückenpanzer
        for sd in ("Left", "Right"):
            hp_, fd, el, sh = wr[sd]
            o += 0.022 * math.exp(-((pw - sh).length / 0.1) ** 2)           # Schulterkappen
            o += 0.012 * math.exp(-((pw - el).length / 0.06) ** 2)          # Ellbogenschutz
        return o
    jmat = gmat("JERSEY", (1, 1, 1), 0.8)
    old_j = result["jersey"]; old_s = result["shorts"]
    for ob in (old_j, old_s):
        md = ob.data; bpy.data.objects.remove(ob, do_unlink=True); bpy.data.meshes.remove(md)
    jo = derive("JERSEY", jkeep, joff, [jmat], lambda c, n: 0, 0.002, planes=[(neck + UP * 0.012, -UP)], cuts=1, smooth=6)
    kh_z = (bone_head("LeftLeg").z + bone_head("RightLeg").z) / 2
    def pkeep(v):
        pw = bw @ v.co
        if wsum(v, lambda n: n in TORSO) > 0.5 and pw.z > hips.z: return False
        if kh_z < pw.z < hips.z + 0.1 and abs(pw.x - hips.x) < 0.14: return True
        return wsum(v, lambda n: n in LEGS or n == "Hips") > 0.5 and pw.z > kh_z - 0.12
    def poff(pw, nw):
        f = max(0.0, nw.dot(FWD)); sdw = abs(nw.x)
        t = max(0.0, min(1.0, (pw.z - kh_z) / 0.12))
        return 0.012 + (0.012 * f + 0.008 * sdw) * t                           # Oberschenkel-/Hüftpolster
    pmat = gmat("SHORTS", (1, 1, 1), 0.7, "nylon_n", 0.45)
    po = derive("SHORTS", pkeep, poff, [pmat], lambda c, n: 0, 0.002, planes=[(hips + UP * 0.1, -UP), (Vector((0, 0, kh_z - 0.08)), UP)], cuts=1, smooth=4)
    for o in (jo, po):
        o.data.name = o.name
    result["jersey"] = jo; result["shorts"] = po
    # Haut, die ganz unter Trikot/Hose liegt, entfernen (spart Dreiecke, nichts kann durchstechen)
    bmb = _bm.new(); bmb.from_mesh(body.data); bmb.verts.ensure_lookup_table()
    dv = body.data.vertices
    def hidden(i):
        v = dv[i]; pw = bw @ v.co
        if wsum(v, lambda n: n in ("Spine", "Spine1", "Spine2")) > 0.85 and pw.z < neck.z - 0.08: return True
        if wsum(v, lambda n: n in ("LeftUpLeg", "RightUpLeg")) > 0.85 and pw.z > kh_z + 0.08: return True
        if wsum(v, lambda n: n in ("LeftArm", "RightArm")) > 0.85: return True
        return False
    hid = [hidden(i) for i in range(len(dv))]
    dead = [f for f in bmb.faces if all(hid[v.index] for v in f.verts)]
    _bm.ops.delete(bmb, geom=dead, context="FACES")
    bmb.to_mesh(body.data); bmb.free()

def tris(o): return sum(len(p.vertices) - 2 for p in o.data.polygons)
if LOWPOLY:
    decimate(result["body"], 0.42)
    pass  # Trikot und Hose nicht reduzieren: sonst franst der Saum aus
    if tris(result["hair"]) > 1500: decimate(result["hair"], 1500 / tris(result["hair"]))
    for k in ("glove_l", "glove_r"):
        if tris(result[k]) > 1800: decimate(result[k], 1800 / tris(result[k]))
    for k in ("skate_l", "skate_r"):
        if tris(result[k]) > 7500: decimate(result[k], 7500 / tris(result[k]))
    for k in ("jersey", "shorts"):
        if GOALIE and tris(result[k]) > 4500: decimate(result[k], 4500 / tris(result[k]))
    for k in ("knee_l", "knee_r"):
        if k in result and tris(result[k]) > 2400: decimate(result[k], 2400 / tris(result[k]))
for k, o in result.items(): print("TRIS", k, tris(o))
print("HOEHE", H)

# Hilfsobjekte (z. B. Knochen-Form "Icosphere" des Skeletts) entfernen, damit sie nicht mit exportiert werden
for o in list(bpy.data.objects):
    if o.type == "MESH" and o not in result.values():
        bpy.data.objects.remove(o, do_unlink=True)
for b in root.pose.bones: b.custom_shape = None

# Texturen fürs Handy verkleinern (Haut 1024, Rest 512)
used = set()
for o in result.values():
    for m in o.data.materials:
        for n in m.node_tree.nodes:
            if n.type == "TEX_IMAGE" and n.image: used.add((n.image, o.name))
for img, on in used:
    lim = 1024 if on == "BODY" else 512
    if img.size[0] > lim:
        img.scale(lim, lim)

bpy.ops.object.select_all(action="DESELECT")
root.select_set(True)
for o in result.values(): o.select_set(True)
os.makedirs(os.path.dirname(os.path.abspath(OUT)), exist_ok=True)
_gl = dict(filepath=OUT, use_selection=True, export_format="GLB", export_yup=True,
           export_apply=False, export_skins=True, export_animations=False, export_morph=False,
           export_image_format="JPEG", export_jpeg_quality=88)
try:
    bpy.ops.export_scene.gltf(**_gl, export_vertex_color="ACTIVE")      # Saum-Gewicht (HEM) für den Stoff-Shader mitnehmen
except TypeError:
    bpy.ops.export_scene.gltf(**_gl, export_colors=True)
print("GESCHRIEBEN", OUT)
