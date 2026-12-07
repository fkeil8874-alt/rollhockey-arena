# Baut einen Rollhockey-Spieler mit MakeHuman (MPFB 2, Inhalte CC0) und exportiert ihn als GLB.
# Aufruf: python3 tools/build_human.py <ausgabe.glb> <variante 0..n>
# Voraussetzung: MPFB als Blender-Erweiterung "user_default/mpfb" + makehuman_system_assets im MPFB-Datenordner.
#
# Ergebnis: Mixamo-Skelett (Hips, Spine, LeftArm … – passt direkt zu player_model.gd),
# Körper (Material SKIN), Trikot (JERSEY) und kurze Hose (SHORTS) mit echten Stofffalten,
# Haare (HAIR), Augen (EYES), Augenbrauen (BROWS). Polygonzahl fürs Handy reduziert.
import sys, bpy, addon_utils, importlib, os, math
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
OUT = args[0]
VAR = int(args[1]) if len(args) > 1 else 0
LOWPOLY = "--high" not in args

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

def tris(o): return sum(len(p.vertices) - 2 for p in o.data.polygons)
if LOWPOLY:
    decimate(result["body"], 0.42)
    pass  # Trikot und Hose nicht reduzieren: sonst franst der Saum aus
    if tris(result["hair"]) > 1500: decimate(result["hair"], 1500 / tris(result["hair"]))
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
bpy.ops.export_scene.gltf(filepath=OUT, use_selection=True, export_format="GLB", export_yup=True,
                          export_apply=False, export_skins=True, export_animations=False, export_morph=False,
                          export_image_format="JPEG", export_jpeg_quality=88)
print("GESCHRIEBEN", OUT)
