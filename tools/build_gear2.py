"""Ausrüstung V2 – nach Vorbildern echter Rollhockey-Ausrüstung (Reno-/Azemad-Stil), mit Oberflächen-Texturen.
Aufruf: python3 tools/build_gear2.py -- <ausgabeordner> <texturordner>
  skate.glb        Rollschuh: Lederstiefel mit Kappe, Fersenkappe, Seitenpanel (Vereinsfarbe), Ziernähten, gepolstertem
                   Kragen, Zunge, Ösen + Schnürung; Gummisohle mit Absatz; Alu-Platte mit Aussparungen; 2 Achsen
                   (Königsbolzen 45°, Dämpfergummis oben/unten); 4 Rollen 57 mm mit Nabe; Stopper mit Gewindestange
  kneepad.glb      Knieschoner (Bauweise aus build_gear.py, jetzt mit Strick-/Nylon-Oberfläche)
  glove_back.glb   Handrücken-Polster des Handschuhs (3 Wülste, Seitenwulst)   – Godot hängt es an die Hand
  glove_finger.glb Fingerpolster (2 Wülste), 3 cm lang, Achse +Z              – je Fingerglied skaliert
  glove_cuff.glb   kurze Stulpe mit Klettband
Achsen in Blender: X rechts, -Y vorn, Z oben (glTF -> Godot: +Z vorn, Y oben). Materialnamen "TEAM*" -> Vereinsfarbe,
"WHEEL" -> Rollenfarbe, "CUSHION" -> Dämpferfarbe.
"""
import bpy, bmesh, math, sys, os
_img_cache = {}
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

args = sys.argv[sys.argv.index("--") + 1:]
OUT = args[0]; TEX = args[1]
os.makedirs(OUT, exist_ok=True)

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _img_cache.clear()

def srgb(h):
    h = h.lstrip("#"); c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c)

def tex(name):
    if name not in _img_cache:
        _img_cache[name] = bpy.data.images.load(os.path.join(TEX, name + ".png"))
        _img_cache[name].colorspace_settings.name = "Non-Color"
    return _img_cache[name]

def mat(name, col, rough=0.5, metal=0.0, clearcoat=0.0, normal=None, nstrength=1.0):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (*col, 1.0)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if clearcoat and "Coat Weight" in b.inputs: b.inputs["Coat Weight"].default_value = clearcoat
    if normal:
        ti = nt.nodes.new("ShaderNodeTexImage"); ti.image = tex(normal)
        nm = nt.nodes.new("ShaderNodeNormalMap"); nm.inputs["Strength"].default_value = nstrength
        nt.links.new(ti.outputs["Color"], nm.inputs["Color"]); nt.links.new(nm.outputs["Normal"], b.inputs["Normal"])
    return m

# Alte Bauteile (Knieschoner) aus build_gear.py: deren mat()-Aufrufe bekommen hier passende Oberflächen
NORMAL_FOR = {"KNEE_CAP": ("leather_n", 0.15), "KNEE_FABRIC": ("knit_n", 0.7), "STRAP": ("nylon_n", 0.3), "VELCRO": ("knit_n", 1.2),
              "TEAM": ("leather_n", 0.15)}
def mat_compat(name, col, rough=0.5, metal=0.0, clearcoat=0.0):
    n = NORMAL_FOR.get(name)
    return mat(name, col, rough, metal, clearcoat, n[0] if n else None, n[1] if n else 1.0)

def obj_from_bm(bm, name, material=None):
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    ob = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(ob)
    if material: me.materials.append(material)
    return ob

def add_mod(ob, kind, **kw):
    m = ob.modifiers.new(kind, kind)
    for k, v in kw.items(): setattr(m, k, v)
    return m

def apply_all(ob):
    bpy.context.view_layer.objects.active = ob
    for m in list(ob.modifiers):
        bpy.ops.object.modifier_apply(modifier=m.name)

def smooth(ob, angle=0.9):
    for p in ob.data.polygons: p.use_smooth = True
    try:
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.shade_auto_smooth(angle=angle)
    except Exception:
        pass

def cylinder(name, r, depth, segs, loc, rot, material, bevel=0.0, r2=None):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=segs, radius1=r, radius2=r if r2 is None else r2, depth=depth)
    ob = obj_from_bm(bm, name, material)
    ob.location = loc; ob.rotation_euler = rot
    if bevel > 0:
        add_mod(ob, "BEVEL", width=bevel, segments=2, limit_method="ANGLE")
        apply_all(ob)
    smooth(ob, 0.6)
    return ob

def tube(name, pts, radius, material, res=6, cyclic=False):
    cd = bpy.data.curves.new(name, "CURVE"); cd.dimensions = "3D"; cd.bevel_depth = radius; cd.bevel_resolution = max(1, res // 4)
    cd.resolution_u = 2
    sp = cd.splines.new("POLY"); sp.points.add(len(pts) - 1)
    for i, v in enumerate(pts): sp.points[i].co = (v.x, v.y, v.z, 1)
    sp.use_cyclic_u = cyclic
    ob = bpy.data.objects.new(name, cd); bpy.context.collection.objects.link(ob); cd.materials.append(material)
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = ob; ob.select_set(True); bpy.ops.object.convert(target="MESH"); ob.select_set(False)
    smooth(ob, 1.2)
    return ob

def stitches(name, pts, material, dash=0.004, gap=0.0025, r=0.00045):
    """Ziernaht: kurze Stiche entlang eines Pfades."""
    segs = []; acc = 0.0; on = True; cur = [pts[0]]
    for a, b in zip(pts, pts[1:]):
        d = (b - a).length; t = 0.0
        while t < d:
            lim = (dash if on else gap) - acc
            step = min(lim, d - t)
            t += step; acc += step
            p = a.lerp(b, t / d)
            if on: cur.append(p)
            if acc >= (dash if on else gap) - 1e-9:
                if on and len(cur) >= 2: segs.append(cur)
                on = not on; acc = 0.0; cur = [p]
    cd = bpy.data.curves.new(name, "CURVE"); cd.dimensions = "3D"; cd.bevel_depth = r; cd.bevel_resolution = 0
    for s in segs:
        sp = cd.splines.new("POLY"); sp.points.add(len(s) - 1)
        for i, v in enumerate(s): sp.points[i].co = (v.x, v.y, v.z, 1)
    ob = bpy.data.objects.new(name, cd); bpy.context.collection.objects.link(ob); cd.materials.append(material)
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = ob; ob.select_set(True); bpy.ops.object.convert(target="MESH"); ob.select_set(False)
    return ob

def join(obs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs: o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    bpy.ops.object.join()
    obs[0].name = name
    return obs[0]

def bake_transforms(parts):
    for o in parts:
        bpy.ops.object.select_all(action="DESELECT")
        bpy.context.view_layer.objects.active = o; o.select_set(True)
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.object.select_all(action="DESELECT")

def reduce(ob, target):
    """Auf ein Dreiecks-Budget reduzieren (Spiel: viele Spieler gleichzeitig im Bild)."""
    cur = tris(ob)
    if cur <= target: return
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = ob; ob.select_set(True)
    m = ob.modifiers.new("dec", "DECIMATE"); m.ratio = target / cur; m.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier="dec")

def cube_uv(ob, size):
    """Würfelprojektion in Metern: eine Texturkachel je `size` Meter (für die kachelbaren Normal-Maps)."""
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = ob; ob.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.cube_project(cube_size=size, scale_to_bounds=False, correct_aspect=False)
    bpy.ops.object.mode_set(mode="OBJECT")

def to_game_axes(ob):
    """Bauteile, die mit Achse +Z (Blender) gebaut sind, so drehen, dass diese Achse im Spiel +Z (vorn) wird:
    Blender -Y = Godot +Z, Blender +Z = Godot +Y  ->  +90° um X."""
    ob.rotation_euler = (math.pi / 2, 0, 0)
    bake_transforms([ob])

def export(ob_list, path):
    bpy.ops.object.select_all(action="DESELECT")
    for o in ob_list: o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format="GLB", export_apply=True,
                              export_yup=True, export_normals=True, export_materials="EXPORT", export_tangents=True)

def tris(o): return sum(len(p.vertices) - 2 for p in o.data.polygons)

# ================================================================ Rollschuh
def build_skate():
    reset()
    M = {
        "leather": mat("BOOT_LEATHER", srgb("#151618"), 0.5, 0.0, 0.15, "leather_n", 0.28),
        "toecap": mat("BOOT_TOE", srgb("#0f1012"), 0.42, 0.0, 0.25, "leather_n", 0.2),
        "heel": mat("BOOT_HEEL", srgb("#1b1c1f"), 0.5, 0.0, 0.15, "leather_n", 0.25),
        "team": mat("TEAM_PANEL", srgb("#ffffff"), 0.45, 0.0, 0.2, "leather_n", 0.2),
        "collar": mat("BOOT_COLLAR", srgb("#202226"), 0.9, 0.0, 0.0, "knit_n", 0.8),
        "tongue": mat("BOOT_TONGUE", srgb("#1c1d21"), 0.75, 0.0, 0.0, "nylon_n", 0.5),
        "stitch": mat("STITCH", srgb("#9ea3aa"), 0.8),
        "sole": mat("SOLE", srgb("#0b0b0c"), 0.9, 0.0, 0.0, "rubber_n", 0.7),
        "lace": mat("LACE", srgb("#d8d8d4"), 0.95, 0.0, 0.0, "knit_n", 1.0),
        "eyelet": mat("EYELET", srgb("#a9aeb6"), 0.3, 1.0),
        "plate": mat("PLATE_ALU", srgb("#aeb4bd"), 0.32, 1.0),
        "hole": mat("PLATE_DARK", srgb("#1a1c20"), 0.5, 0.6),
        "truck": mat("TRUCK", srgb("#2b2e33"), 0.35, 0.85),
        "cushion": mat("CUSHION", srgb("#d6262e"), 0.65),
        "wheel": mat("WHEEL", srgb("#f1d46a"), 0.55, 0.0, 0.0, "rubber_n", 0.25),
        "hub": mat("HUB", srgb("#e9ebee"), 0.35),
        "bolt": mat("BOLT", srgb("#c8ccd3"), 0.25, 1.0),
        "stop": mat("TOESTOP", srgb("#7d1a1a"), 0.85, 0.0, 0.0, "rubber_n", 0.6),
    }
    parts = []
    # --- Stiefel: Querschnitte entlang der Fußlänge (y: Ferse +0.075 … Spitze -0.205)
    # (y, halbe Breite unten, halbe Breite oben, Unterkante, Oberkante)
    st = [(0.075, 0.022, 0.018, 0.090, 0.236), (0.070, 0.034, 0.030, 0.088, 0.252), (0.058, 0.040, 0.035, 0.088, 0.258),
          (0.035, 0.043, 0.037, 0.088, 0.258), (0.008, 0.044, 0.038, 0.088, 0.252), (-0.020, 0.045, 0.036, 0.088, 0.232),
          (-0.050, 0.046, 0.034, 0.088, 0.200), (-0.080, 0.048, 0.033, 0.088, 0.170), (-0.110, 0.050, 0.034, 0.088, 0.150),
          (-0.140, 0.050, 0.034, 0.088, 0.136), (-0.165, 0.046, 0.032, 0.088, 0.126), (-0.185, 0.038, 0.026, 0.088, 0.118),
          (-0.198, 0.026, 0.016, 0.088, 0.110), (-0.205, 0.010, 0.006, 0.090, 0.102)]
    RING = 36
    bm = bmesh.new(); rings = []
    for (y, wb, wt, zb, zt) in st:
        ring = []
        for k in range(RING):
            a = 2 * math.pi * k / RING
            ca, sa = math.cos(a), math.sin(a)
            t = sa * 0.5 + 0.5                       # 0 = Sohle, 1 = Oberkante
            w = wb + (wt - wb) * t ** 1.4
            x = math.copysign(abs(ca) ** 0.55, ca) * w
            z = zb + (zt - zb) * (math.copysign(abs(sa) ** (0.25 if sa < 0 else 1.0), sa) * 0.5 + 0.5)
            ring.append(bm.verts.new((x, y, z)))
        rings.append(ring)
    for i in range(len(rings) - 1):
        for k in range(RING):
            bm.faces.new((rings[i][k], rings[i][(k + 1) % RING], rings[i + 1][(k + 1) % RING], rings[i + 1][k]))
    bm.faces.new(list(reversed(rings[0]))); bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    boot = obj_from_bm(bm, "boot", M["leather"])
    for k in ("toecap", "heel", "team"): boot.data.materials.append(M[k])
    add_mod(boot, "SUBSURF", levels=1, render_levels=1); apply_all(boot)
    # Zonen: Zehenkappe, Fersenkappe, Seitenpanel in Vereinsfarbe (schräges Band über dem Knöchel wie bei Reno)
    for p in boot.data.polygons:
        c = p.center
        side = abs(c.x) > 0.028 and abs(p.normal.x) > 0.45
        if c.y < -0.138 and c.z < 0.15: p.material_index = 1
        elif c.y > 0.035 and c.z < 0.2: p.material_index = 2

    smooth(boot, 1.0); parts.append(boot)
    # Oberfläche für Nähte/Ösen
    bvh_bm = bmesh.new(); bvh_bm.from_mesh(boot.data); tree = BVHTree.FromBMesh(bvh_bm)
    def on_surface(x, y, z_hint=0.4, lift=0.0008):
        hit = tree.ray_cast(Vector((x * 1.0, y, z_hint)), Vector((0, 0, -1)))
        if hit[0] is None: return None
        return hit[0] + hit[1] * lift
    def side_pt(y, z, s, lift=0.0008):
        hit = tree.ray_cast(Vector((s * 0.2, y, z)), Vector((-s, 0, 0)))
        if hit[0] is None: return None
        return hit[0] + hit[1] * lift
    # Ziernähte: Zehenkappe, Fersenkappe, Panelränder, Sohlennaht
    for s in (-1, 1):
        for path in ([(y, 0.15) for y in [-0.138] * 1] + [],):
            pass
        toe = [side_pt(-0.136, z, s) for z in [0.092 + 0.004 * i for i in range(14)]]
        toe = [p for p in toe if p is not None]
        if len(toe) > 1: parts.append(stitches("st_toe", toe, M["stitch"]))
        heel = [side_pt(0.036, z, s) for z in [0.093 + 0.005 * i for i in range(22)]]
        heel = [p for p in heel if p is not None]
        if len(heel) > 1: parts.append(stitches("st_heel", heel, M["stitch"]))
        # Seitenpanel in Vereinsfarbe: geschwungenes Band von der Spitze schräg hoch zur Ferse (aufgenähtes Leder)
        NU, NV = 30, 5
        def band(u, v):
            y = -0.125 + 0.165 * u
            mid = 0.112 + 0.085 * u ** 1.3
            half = 0.006 + 0.013 * math.sin(math.pi * min(1.0, u * 1.15)) ** 0.8
            return y, mid + (v - 0.5) * 2 * half
        bm = bmesh.new(); grid = []
        for i in range(NU + 1):
            row = []
            for j in range(NV + 1):
                y, z = band(i / NU, j / NV)
                q = side_pt(y, z, s, 0.0013)
                row.append(bm.verts.new(q if q is not None else Vector((s * 0.045, y, z))))
            grid.append(row)
        for i in range(NU):
            for j in range(NV):
                f = (grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i + 1][j])
                bm.faces.new(f if s > 0 else tuple(reversed(f)))
        pn = obj_from_bm(bm, "panel", M["team"])
        add_mod(pn, "SOLIDIFY", thickness=0.0012, offset=-1); apply_all(pn); smooth(pn, 1.0); parts.append(pn)
        for v in (0.1, 0.9):
            edge = []
            for i in range(NU + 1):
                y, z = band(i / NU, v)
                q = side_pt(y, z, s, 0.0026)
                if q is not None: edge.append(q)
            if len(edge) > 1: parts.append(stitches("st_pan", edge, M["stitch"]))
        low = [side_pt(y, 0.096, s) for y in [0.07 - 0.27 * i / 40 for i in range(41)]]
        low = [p for p in low if p is not None]
        if len(low) > 1: parts.append(stitches("st_low", low, M["stitch"], 0.005, 0.003))
    # Zunge: gepolsterte Platte unter der Schnürung, oben über den Kragen hinaus
    bm = bmesh.new()
    rows = []
    for i in range(12):
        y = -0.12 + 0.125 * i / 11
        q = on_surface(0, y)
        ztop = (q.z if q else 0.15) + 0.002 + (0.018 if y > -0.01 else 0.0) * ((y + 0.01) / 0.115)
        w = 0.024 if y < -0.01 else 0.024 + 0.006 * (y + 0.01) / 0.115
        row = []
        for j in range(7):
            x = -w + 2 * w * j / 6
            zz = ztop - 7 * (x * x)
            row.append(bm.verts.new((x, y, zz)))
        rows.append(row)
    # oberes Ende steil nach oben (über den Kragen)
    row = []
    for j in range(7):
        x = -0.03 + 0.06 * j / 6
        row.append(bm.verts.new((x, 0.006, 0.266 - 7 * x * x)))
    rows.append(row)
    for i in range(len(rows) - 1):
        for j in range(6):
            bm.faces.new((rows[i][j], rows[i][j + 1], rows[i + 1][j + 1], rows[i + 1][j]))
    tg = obj_from_bm(bm, "tongue", M["tongue"])
    add_mod(tg, "SOLIDIFY", thickness=0.007, offset=-1); add_mod(tg, "SUBSURF", levels=1); apply_all(tg); smooth(tg, 1.2)
    parts.append(tg)
    # Ösen + Schnürung (7 Paare) über den Spann
    eyes = []
    for i in range(7):
        y = -0.105 + 0.105 * i / 6
        row = []
        for s in (-1, 1):
            x = s * (0.017 + 0.004 * i / 6)
            q = on_surface(x, y)
            if q is None: continue
            e = cylinder("eye", 0.0032, 0.003, 10, q, (0, 0, 0), M["eyelet"])
            e.rotation_euler = Vector((0, 0, 1)).rotation_difference(Vector((s * 0.6, 0, 1)).normalized()).to_euler()
            parts.append(e); row.append(q)
        eyes.append(row)
    for i in range(len(eyes) - 1):
        if len(eyes[i]) < 2 or len(eyes[i + 1]) < 2: continue
        for a, b in ((eyes[i][0], eyes[i + 1][1]), (eyes[i][1], eyes[i + 1][0])):
            mid = (a + b) / 2 + Vector((0, 0, 0.0035))
            parts.append(tube("lace", [a + Vector((0, 0, 0.001)), mid, b + Vector((0, 0, 0.001))], 0.0016, M["lace"], 4))
    # Schleife oben
    if len(eyes[-1]) == 2:
        top = (eyes[-1][0] + eyes[-1][1]) / 2 + Vector((0, 0.004, 0.004))
        for s in (-1, 1):
            loop = [top, top + Vector((s * 0.012, -0.006, 0.005)), top + Vector((s * 0.02, 0.002, 0.003)), top + Vector((s * 0.008, 0.006, 0.0)), top]
            parts.append(tube("bow", loop, 0.0015, M["lace"], 4))
            parts.append(tube("end", [top, top + Vector((s * 0.01, 0.012, -0.02)), top + Vector((s * 0.014, 0.016, -0.034))], 0.0015, M["lace"], 4))
    # Gepolsterter Kragen oben rund um den Schaft
    ring = []
    for k in range(40):
        a = 2 * math.pi * k / 40
        # Schaftöffnung: oval um den Knöchel, vorn offen für die Zunge
        x = math.cos(a) * 0.04; y = 0.032 + math.sin(a) * 0.045
        z = 0.256 - 0.012 * max(0.0, -math.sin(a)) ** 2
        if math.sin(a) < -0.75: continue        # vorn: Zunge
        ring.append(Vector((x, y, z)))
    parts.append(tube("collar", ring, 0.009, M["collar"], 8))
    # Sohle mit Absatz
    bm = bmesh.new()
    outline = [(st[i][1] + 0.003, st[i][0]) for i in range(len(st))]
    pts = [(x, y) for x, y in outline] + [(-x, y) for x, y in reversed(outline)]
    vb = [bm.verts.new((x, y, 0.078)) for x, y in pts]
    vt = [bm.verts.new((x, y, 0.091)) for x, y in pts]
    n = len(pts)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((vb[i], vb[j], vt[j], vt[i]))
    bm.faces.new(list(reversed(vb))); bm.faces.new(vt)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    sole = obj_from_bm(bm, "sole", M["sole"])
    add_mod(sole, "BEVEL", width=0.0025, segments=2); apply_all(sole); smooth(sole, 0.7)
    parts.append(sole)
    # --- Alu-Platte (wie Roll-Line/Elyo): schmale Platte mit Aussparungen, Schrauben
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0)
    plate = obj_from_bm(bm, "plate", M["plate"])
    plate.scale = (0.056, 0.25, 0.008); plate.location = (0, -0.064, 0.072)
    bake_transforms([plate])
    add_mod(plate, "BEVEL", width=0.003, segments=3); apply_all(plate); smooth(plate, 0.6)
    parts.append(plate)
    for yh in (-0.025, -0.075, -0.115):
        h = cylinder("hole", 0.009, 0.0082, 18, (0, yh, 0.072), (0, 0, 0), M["hole"])
        h.scale = (1.0, 1.6, 1.0); parts.append(h)
    for (xb, yb) in ((0.018, 0.04), (-0.018, 0.04), (0.018, -0.165), (-0.018, -0.165), (0.0, -0.095)):
        parts.append(cylinder("bolt", 0.0035, 0.002, 8, (xb, yb, 0.0768), (0, 0, 0), M["bolt"]))
    # --- Achsen: Königsbolzen schräg (45°), Dämpfergummis oben/unten, Hängerarm, Achse
    WR = 0.0285; WW = 0.031
    for ty, tilt in ((0.016, 1), (-0.142, -1)):
        base = cylinder("tbase", 0.014, 0.012, 14, (0, ty, 0.062), (0, 0, 0), M["truck"], 0.0015)
        kp = cylinder("king", 0.0035, 0.045, 8, (0, ty + tilt * 0.006, 0.05), (tilt * math.radians(45), 0, 0), M["bolt"])
        c1 = cylinder("cush", 0.0105, 0.009, 14, (0, ty + tilt * 0.004, 0.054), (tilt * math.radians(45), 0, 0), M["cushion"], 0.002)
        c2 = cylinder("cush", 0.0095, 0.008, 14, (0, ty + tilt * 0.012, 0.042), (tilt * math.radians(45), 0, 0), M["cushion"], 0.002)
        hanger = cylinder("hanger", 0.0085, 0.078, 14, (0, ty, WR), (0, math.pi / 2, 0), M["truck"], 0.0015)
        arm = cylinder("arm", 0.0075, 0.03, 10, (0, ty + tilt * 0.006, 0.04), (tilt * math.radians(30), 0, 0), M["truck"], 0.001)
        axle = cylinder("axle", 0.004, 0.13, 8, (0, ty, WR), (0, math.pi / 2, 0), M["bolt"])
        parts += [base, kp, c1, c2, hanger, arm, axle]
        for s in (-1, 1):
            x = s * (0.034 + WW / 2)
            # Rolle: flache Lauffläche mit gerundeten Kanten, Nabe mit Speichen-Andeutung
            bm = bmesh.new(); prof = []
            for k in range(11):
                a = -math.pi / 2 + math.pi * k / 10
                rr = WR - 0.004 + 0.004 * (math.cos(a) ** 0.35)
                prof.append((rr, WW / 2 * math.sin(a)))
            prof = [(0.0168, -WW / 2 * 0.92)] + prof + [(0.0168, WW / 2 * 0.92)]
            SEG = 36; verts = []
            for i in range(SEG):
                ang = 2 * math.pi * i / SEG
                verts.append([bm.verts.new((px * math.cos(ang), px * math.sin(ang), pz)) for px, pz in prof])
            for i in range(SEG):
                for k in range(len(prof) - 1):
                    bm.faces.new((verts[i][k], verts[(i + 1) % SEG][k], verts[(i + 1) % SEG][k + 1], verts[i][k + 1]))
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            wh = obj_from_bm(bm, "wheel", M["wheel"])
            wh.rotation_euler = (0, math.pi / 2, 0); wh.location = (x, ty, WR); smooth(wh, 1.0)
            hub = cylinder("hub", 0.0168, WW * 0.9, 20, (x, ty, WR), (0, math.pi / 2, 0), M["hub"], 0.0015)
            rec = cylinder("rec", 0.011, WW * 0.94, 16, (x, ty, WR), (0, math.pi / 2, 0), M["truck"])
            nut = cylinder("nut", 0.0048, WW * 1.02, 6, (x, ty, WR), (0, math.pi / 2, 0), M["bolt"])
            parts += [wh, hub, rec, nut]
    # --- Stopper: Gummi-Kegel an Gewindestange, schräg nach vorn unten
    stem = cylinder("stem", 0.004, 0.03, 8, (0, -0.192, 0.062), (-0.5, 0, 0), M["bolt"])
    stp = cylinder("stop", 0.0155, 0.032, 18, (0, -0.205, 0.04), (-0.5, 0, 0), M["stop"], 0.003, r2=0.0135)
    nutp = cylinder("nutp", 0.0075, 0.006, 6, (0, -0.186, 0.07), (-0.5, 0, 0), M["bolt"])
    parts += [stem, stp, nutp]
    bake_transforms(parts)
    sk = join(parts, "skate")
    reduce(sk, 7500)
    cube_uv(sk, 0.035)
    export([sk], OUT + "/skate.glb")
    print("skate tris", tris(sk))

# ================================================================ Handschuh-Teile
def build_glove_parts():
    # Handrücken-Polster: lokal X = Breite (Daumen -> kleiner Finger), +Z = Richtung Finger, +Y = vom Handrücken weg
    reset()
    team = mat("TEAM_GLOVE", srgb("#ffffff"), 0.6, 0.0, 0.0, "nylon_n", 0.9)
    trim = mat("GLOVE_TRIM", srgb("#18191c"), 0.75, 0.0, 0.0, "nylon_n", 0.6)
    bm = bmesh.new(); grid = []
    NX, NZ = 14, 22
    W, L = 0.088, 0.085
    for i in range(NZ + 1):
        z = -0.01 + L * i / NZ
        row = []
        for j in range(NX + 1):
            u = -1 + 2 * j / NX
            x = u * W / 2
            seg = (z + 0.01) / L * 3.0
            roll = math.sin(math.pi * (seg % 1.0)) ** 0.6
            edge = (1 - abs(u) ** 4)
            y = 0.006 + 0.012 * edge * (0.65 + 0.35 * roll) - 0.01 * u * u
            row.append(bm.verts.new((x, y, z)))
        grid.append(row)
    for i in range(NZ):
        for j in range(NX):
            bm.faces.new((grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i + 1][j]))
    back = obj_from_bm(bm, "glove_back", team)
    back.data.materials.append(trim)
    add_mod(back, "SOLIDIFY", thickness=0.006, offset=-1, use_rim=True); apply_all(back)
    for p in back.data.polygons:
        if p.normal.y < -0.5: p.material_index = 1
    smooth(back, 1.0)
    # seitlicher Wulst (Daumenseite) und Randpaspel
    border = [g[0].co.copy() for g in grid] if False else None
    pts = [Vector((-W / 2, 0.004, -0.01 + L * i / 10)) for i in range(11)]
    side = tube("bolster", pts, 0.008, trim, 8)
    pts2 = [Vector((W / 2 - 0.002, 0.003, -0.01 + L * i / 10)) for i in range(11)]
    side2 = tube("bolster2", pts2, 0.006, trim, 8)
    bake_transforms([back, side, side2])
    gb = join([back, side, side2], "glove_back")
    reduce(gb, 900)
    cube_uv(gb, 0.04)
    to_game_axes(gb)
    export([gb], OUT + "/glove_back.glb"); print("glove_back tris", tris(gb))
    # Fingerpolster: Röhre entlang +Z (0 … 0.03 m), Rückseite (+Y) dicker gepolstert, 2 Wülste
    reset()
    team = mat("TEAM_GLOVE", srgb("#ffffff"), 0.6, 0.0, 0.0, "nylon_n", 0.9)
    trim = mat("GLOVE_TRIM", srgb("#18191c"), 0.75, 0.0, 0.0, "nylon_n", 0.6)
    bm = bmesh.new(); rings = []
    NZ, NA = 10, 16
    for i in range(NZ + 1):
        z = 0.03 * i / NZ
        roll = math.sin(math.pi * ((z / 0.03 * 2.0) % 1.0)) ** 0.7
        endc = math.sin(math.pi * i / NZ) ** 0.25
        ring = []
        for k in range(NA):
            a = 2 * math.pi * k / NA
            back_side = max(0.0, math.sin(a))
            r = (0.0095 + 0.004 * back_side * (0.6 + 0.4 * roll)) * (0.7 + 0.3 * endc)
            ring.append(bm.verts.new((math.cos(a) * r * 0.95, math.sin(a) * r, z)))
        rings.append(ring)
    for i in range(NZ):
        for k in range(NA):
            bm.faces.new((rings[i][k], rings[i][(k + 1) % NA], rings[i + 1][(k + 1) % NA], rings[i + 1][k]))
    bm.faces.new(list(reversed(rings[0]))); bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    fg = obj_from_bm(bm, "glove_finger", team)
    fg.data.materials.append(trim)
    for p in fg.data.polygons:
        if p.normal.y < -0.3: p.material_index = 1          # Handfläche dunkel
    smooth(fg, 1.2)
    cube_uv(fg, 0.03)
    to_game_axes(fg)
    export([fg], OUT + "/glove_finger.glb"); print("glove_finger tris", tris(fg))
    # Stulpe: kurzes, leicht konisches Rohr um das Handgelenk (Achse +Z = Richtung Hand), mit Klettband
    reset()
    team = mat("TEAM_CUFF", srgb("#ffffff"), 0.6, 0.0, 0.0, "nylon_n", 0.9)
    trim = mat("GLOVE_TRIM", srgb("#18191c"), 0.75, 0.0, 0.0, "nylon_n", 0.6)
    velcro = mat("VELCRO", srgb("#3a3c41"), 1.0, 0.0, 0.0, "knit_n", 1.2)
    bm = bmesh.new(); rings = []
    NZ, NA = 8, 28
    for i in range(NZ + 1):
        z = -0.075 + 0.075 * i / NZ
        r = 0.041 + 0.008 * (1 - i / NZ) ** 1.5
        ring = []
        for k in range(NA):
            a = 2 * math.pi * k / NA
            ring.append(bm.verts.new((math.cos(a) * r, math.sin(a) * r * 0.82, z)))
        rings.append(ring)
    for i in range(NZ):
        for k in range(NA):
            bm.faces.new((rings[i][k], rings[i][(k + 1) % NA], rings[i + 1][(k + 1) % NA], rings[i + 1][k]))
    cf = obj_from_bm(bm, "cuff", team)
    add_mod(cf, "SOLIDIFY", thickness=0.007, offset=1); add_mod(cf, "BEVEL", width=0.002, segments=2); apply_all(cf); smooth(cf, 1.0)
    rim = tube("rim", [Vector((math.cos(2 * math.pi * k / 40) * 0.0505, math.sin(2 * math.pi * k / 40) * 0.0505 * 0.82, -0.075)) for k in range(40)],
               0.0045, trim, 8, cyclic=True)
    strap = []
    for k in range(17):
        a = -0.9 + 1.8 * k / 16
        strap.append(Vector((math.cos(a) * 0.05, math.sin(a) * 0.05 * 0.82, -0.03)))
    st_o = tube("strap", strap, 0.009, velcro, 6)
    st_o.scale = (1, 1, 0.55); bake_transforms([cf, rim, st_o])
    cu = join([cf, rim, st_o], "glove_cuff")
    reduce(cu, 900)
    cube_uv(cu, 0.04)
    to_game_axes(cu)
    export([cu], OUT + "/glove_cuff.glb"); print("glove_cuff tris", tris(cu))

# ================================================================ Knieschoner (bewährte Form, neue Oberflächen)
def build_kneepad_v2():
    src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "build_gear.py")).read()
    a = src.index("def build_kneepad():"); b = src.index("build_skate()\nbuild_kneepad()")
    code = src[a:b].replace('export([kp], OUT + "/kneepad.glb")', 'reduce(kp, 5000); cube_uv(kp, 0.05); export([kp], OUT + "/kneepad.glb")')
    # 3 Segmente (oben, Kniekuppel, unten) statt 5 Wülste; Kuppel deutlich gewölbt
    code = code.replace("seg = (z - z_lo) / (z_hi - z_lo) * 5.0", "seg = (z - z_lo) / (z_hi - z_lo) * 3.0")
    code = code.replace("bulge = 0.026 * math.exp(-(u / 0.8) ** 2) * (1 - zn ** 2) ** 0.7", "bulge = 0.038 * math.exp(-(u / 0.75) ** 2) * (1 - zn ** 2) ** 0.6 + 0.012 * math.exp(-((z - 0.0) / 0.035) ** 2) * math.exp(-(u / 0.5) ** 2)")
    code = code.replace("for g in range(1, 5):\n        zg = z_lo + (z_hi - z_lo) * g / 5", "for g in range(1, 3):\n        zg = z_lo + (z_hi - z_lo) * g / 3")
    g = dict(globals()); g["mat"] = mat_compat
    exec(code, g)
    g["build_kneepad"]()

build_skate()
build_glove_parts()
build_kneepad_v2()
