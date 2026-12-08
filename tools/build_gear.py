"""Baut Rollhockey-Ausrüstung in Blender (bpy) und exportiert glb.
Achsen in Blender: X rechts, -Y vorn, Z oben (wird beim glTF-Export zu Godot: +Z vorn, Y oben).
Materialnamen mit "TEAM" werden in Godot in Vereinsfarbe umgefärbt, "WHEEL" in Rollenfarbe.
"""
import bpy, bmesh, math, sys
from mathutils import Vector, Matrix

OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "/tmp"

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)

def mat(name, col, rough=0.5, metal=0.0, clearcoat=0.0):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (*col, 1.0)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if clearcoat and "Coat Weight" in b.inputs: b.inputs["Coat Weight"].default_value = clearcoat
    return m

def srgb(h):
    h = h.lstrip("#"); c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c)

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

def cylinder(name, r, depth, segs, loc, rot, material, bevel=0.0):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=segs, radius1=r, radius2=r, depth=depth)
    ob = obj_from_bm(bm, name, material)
    ob.location = loc; ob.rotation_euler = rot
    if bevel > 0:
        add_mod(ob, "BEVEL", width=bevel, segments=3, limit_method="ANGLE")
        apply_all(ob)
    smooth(ob, 0.6)
    return ob

def join(obs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs: o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    bpy.ops.object.join()
    obs[0].name = name
    return obs[0]

def export(ob_list, path):
    bpy.ops.object.select_all(action="DESELECT")
    for o in ob_list: o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format="GLB", export_apply=True,
                              export_yup=True, export_normals=True, export_materials="EXPORT")

# ---------------------------------------------------------------- Rollschuh
def build_skate():
    reset()
    M = {
        "leather": mat("BOOT_LEATHER", srgb("#141518"), 0.4, 0.0, 0.3),
        "collar": mat("BOOT_COLLAR", srgb("#1d1e22"), 0.55, 0.0, 0.2),
        "panel": mat("BOOT_PANEL", srgb("#2c2e33"), 0.5, 0.0, 0.2),
        "team": mat("TEAM", srgb("#ffffff"), 0.45),
        "sole": mat("SOLE", srgb("#0c0c0d"), 0.85),
        "lace": mat("LACE", srgb("#1f2023"), 0.9),
        "seam": mat("SEAM", srgb("#3a3c42"), 0.8),
        "eyelet": mat("EYELET", srgb("#b9bec6"), 0.3, 1.0),
        "plate": mat("PLATE_ALU", srgb("#b8bec7"), 0.28, 1.0),
        "truck": mat("TRUCK", srgb("#2e3136"), 0.35, 0.8),
        "cushion": mat("CUSHION", srgb("#2a9fd6"), 0.5),
        "wheel": mat("WHEEL", srgb("#17181b"), 0.5),
        "hub": mat("HUB", srgb("#ebe7dc"), 0.45),
        "stop": mat("TOESTOP", srgb("#eeebe3"), 0.7),
    }
    # Leisten: (y, halbe Breite, Oberkante) – Ferse hinten (+Y) bis Spitze (-Y)
    # Knöchel liegt bei y = 0 (Gruppenursprung), 17 cm über dem Boden. Ferse 7 cm dahinter, Spitze 20 cm davor.
    # Schaft endet knapp über dem Knöchel (Knöchel = 0,17): hinten ~8 cm darüber, vorn tiefer zur Schnürung
    st = [(0.074, 0.020, 0.226), (0.067, 0.036, 0.244), (0.050, 0.042, 0.250), (0.020, 0.044, 0.247),
          (-0.010, 0.045, 0.236), (-0.040, 0.046, 0.218), (-0.070, 0.048, 0.196), (-0.100, 0.050, 0.166),
          (-0.130, 0.050, 0.146), (-0.160, 0.046, 0.130), (-0.185, 0.036, 0.119), (-0.200, 0.020, 0.112)]
    z0 = 0.088
    RING = 28
    bm = bmesh.new()
    rings = []
    for (y, w, top) in st:
        h = top - z0
        ring = []
        for k in range(RING):
            a = 2 * math.pi * k / RING
            ca, sa = math.cos(a), math.sin(a)
            x = math.copysign(abs(ca) ** 0.6, ca) * w
            # unten flach, oben rund
            zz = (math.copysign(abs(sa) ** (0.35 if sa < 0 else 0.9), sa) * 0.5 + 0.5) * h + z0
            ring.append(bm.verts.new((x, y, zz)))
        rings.append(ring)
    for i in range(len(rings) - 1):
        for k in range(RING):
            bm.faces.new((rings[i][k], rings[i][(k + 1) % RING], rings[i + 1][(k + 1) % RING], rings[i + 1][k]))
    for i, rev in ((0, True), (len(rings) - 1, False)):
        r = rings[i] if not rev else list(reversed(rings[i]))
        bm.faces.new(r)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    boot = obj_from_bm(bm, "boot", M["leather"])
    for m in (M["collar"], M["team"]): boot.data.materials.append(m)
    add_mod(boot, "SUBSURF", levels=2, render_levels=2)
    apply_all(boot)
    # Schaftöffnung oben aufschneiden (das Bein steckt im Schuh), Rand als gepolsterter Kragen
    bm = bmesh.new(); bm.from_mesh(boot.data)
    kill = [f for f in bm.faces if f.calc_center_median().z > 0.214 and f.calc_center_median().y > -0.045 and f.normal.z > 0.3]
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    bnd = [e for e in bm.edges if e.is_boundary]
    # Randschleife ordnen
    loop = []
    if bnd:
        e0 = bnd[0]; v = e0.verts[0]; loop = [v]; used = {e0}; cur = e0.other_vert(v)
        while cur != v and len(loop) < 500:
            loop.append(cur)
            nxt = [e for e in cur.link_edges if e.is_boundary and e not in used]
            if not nxt: break
            used.add(nxt[0]); cur = nxt[0].other_vert(cur)
    rim = [Vector(x.co) for x in loop]
    for _ in range(6):
        n_ = len(rim)
        if n_ < 5: break
        rim = [(rim[i - 1] + rim[i] * 2 + rim[(i + 1) % n_]) / 4 for i in range(n_)]
    rim = rim[::2] if len(rim) > 60 else rim
    bm.to_mesh(boot.data); bm.free()
    add_mod(boot, "SOLIDIFY", thickness=0.004, offset=-1, use_rim=True)
    apply_all(boot); smooth(boot, 1.2)
    parts = [boot]
    if len(rim) > 4:
        cd = bpy.data.curves.new("collar", "CURVE"); cd.dimensions = "3D"; cd.bevel_depth = 0.0065; cd.bevel_resolution = 3
        sp = cd.splines.new("POLY"); sp.points.add(len(rim) - 1)
        for i, c in enumerate(rim): sp.points[i].co = (c.x, c.y, c.z - 0.002, 1)
        sp.use_cyclic_u = True
        co = bpy.data.objects.new("collar", cd); bpy.context.collection.objects.link(co)
        co.data.materials.append(M["collar"])
        bpy.context.view_layer.objects.active = co; co.select_set(True)
        bpy.ops.object.convert(target="MESH"); co.select_set(False)
        smooth(co, 1.2); parts.append(co)
    # Raycast-Helfer auf die echte Schuhoberfläche
    from mathutils.bvhtree import BVHTree
    deps = bpy.context.evaluated_depsgraph_get()
    tree = BVHTree.FromObject(boot, deps)
    def hit(o, d):
        r = tree.ray_cast(Vector(o), Vector(d).normalized(), 1.0)
        return (r[0], r[1]) if r[0] is not None else (None, None)
    def ribbon(name, pts, widths, material, off=0.0007):
        # Band auf der Oberfläche: pts = Liste (Punkt, Normale)
        bm = bmesh.new(); L = []; R = []
        for i, (p, n) in enumerate(pts):
            t = (pts[min(i + 1, len(pts) - 1)][0] - pts[max(i - 1, 0)][0]).normalized()
            side = n.cross(t).normalized()
            w = widths[i]
            L.append(bm.verts.new(p + n * off + side * w)); R.append(bm.verts.new(p + n * off - side * w))
        for i in range(len(pts) - 1):
            bm.faces.new((L[i], L[i + 1], R[i + 1], R[i]))
        ob = obj_from_bm(bm, name, material)
        add_mod(ob, "SOLIDIFY", thickness=0.0006)
        apply_all(ob); smooth(ob, 1.0)
        return ob
    # Seitenteile wie beim Vorbild (Azemad Umbra/Eclipse): drei schräge Bänder von der Schnürung nach hinten unten,
    # tonal abgesetzt; oben am Schaft ein Feld in Vereinsfarbe (beim Original der Schriftzug)
    for s in (-1, 1):
        for k in range(3):
            pts = []; wd = []
            N = 18
            y_top = -0.06 - 0.028 * k; z_top = 0.2 - 0.02 * k
            y_bot = 0.035 - 0.03 * k; z_bot = 0.104
            for i in range(N):
                u = i / (N - 1)
                p, n = hit((s * 0.2, y_top + (y_bot - y_top) * u, z_top + (z_bot - z_top) * u), (-s, 0, 0))
                if p is None: continue
                pts.append((p, n)); wd.append(0.0055)
            if len(pts) > 3: parts.append(ribbon("band", pts, wd, M["panel"]))
        pts = []
        for i in range(14):
            u = i / 13
            p, n = hit((s * 0.2, 0.05 - 0.07 * u, 0.222 - 0.025 * u), (-s, 0, 0))
            if p is not None: pts.append((p, n))
        if len(pts) > 3: parts.append(ribbon("logo", pts, [0.008] * len(pts), M["team"]))
        # dünne Ziernaht über der Sohle
        pts = []
        for i in range(40):
            y = 0.07 - 0.27 * i / 39
            p, n = hit((s * 0.2, y, 0.099), (-s, 0, 0))
            if p is not None: pts.append((p, n))
        if len(pts) > 3: parts.append(ribbon("seam", pts, [0.0012] * len(pts), M["seam"], 0.0005))
    # Schnürung: Ösen und Kreuzbänder auf der Oberfläche
    lace_parts = []
    ys = [-0.052 - i * 0.017 for i in range(6)]
    eyes = []
    for y in ys:
        row = []
        for s in (-1, 1):
            p, n = hit((s * 0.019, y - 0.2, 0.33 + 0.4), (0, 0.45, -1))
            row.append((p, n))
            if p is not None:
                e = cylinder("eye", 0.0032, 0.0025, 10, p + n * 0.0008, (0, 0, 0), M["eyelet"])
                e.rotation_mode = "QUATERNION"; e.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(n)
                lace_parts.append(e)
        eyes.append(row)
    def lace_curve(a, b):
        pts = []
        for k in range(7):
            u = k / 6
            q = a.lerp(b, u)
            p, n = hit((q.x, q.y - 0.2, q.z + 0.45), (0, 0.45, -1))
            if p is not None: pts.append(p + n * 0.0022)
        if len(pts) < 2: return None
        cd = bpy.data.curves.new("lace", "CURVE"); cd.dimensions = "3D"; cd.bevel_depth = 0.0016; cd.bevel_resolution = 2
        sp = cd.splines.new("POLY"); sp.points.add(len(pts) - 1)
        for i, c in enumerate(pts): sp.points[i].co = (c.x, c.y, c.z, 1)
        co = bpy.data.objects.new("lace", cd); bpy.context.collection.objects.link(co)
        co.data.materials.append(M["lace"])
        bpy.context.view_layer.objects.active = co; co.select_set(True)
        bpy.ops.object.convert(target="MESH"); co.select_set(False)
        return co
    for i in range(len(eyes) - 1):
        a0, a1 = eyes[i]; b0, b1 = eyes[i + 1]
        for (pa, _), (pb, _) in ((a0, b1), (a1, b0)):
            if pa is not None and pb is not None:
                c = lace_curve(pa, pb)
                if c: lace_parts.append(c)
    if eyes and eyes[0][0][0] is not None:
        p0 = eyes[0][0][0]; p1 = eyes[0][1][0]
        for s, pp in ((-1, p0), (1, p1)):
            c = cylinder("bow", 0.0015, 0.028, 6, pp + Vector((s * 0.008, 0.006, 0.006)), (0.3, s * 1.0, 0), M["lace"])
            lace_parts.append(c)
    parts += lace_parts
    # Lasche (Zunge): gepolstert, steht vorne aus der Öffnung, leicht nach vorn geneigt
    bm = bmesh.new(); rows = []
    for i in range(7):
        u = i / 6
        y = -0.048 - 0.02 * u * u + 0.01 * u; z = 0.195 + 0.075 * u          # Lasche steht nur wenig über den Schaft
        row = []
        for j in range(7):
            v = -1 + 2 * j / 6
            row.append(bm.verts.new((v * 0.04 * (1 - 0.1 * u), y + 0.012 * v * v, z)))
        rows.append(row)
    for i in range(6):
        for j in range(6):
            bm.faces.new((rows[i][j], rows[i][j + 1], rows[i + 1][j + 1], rows[i + 1][j]))
    tg = obj_from_bm(bm, "tongue", M["leather"])
    add_mod(tg, "SOLIDIFY", thickness=0.012, offset=0); add_mod(tg, "BEVEL", width=0.003, segments=3)
    apply_all(tg); smooth(tg, 1.2); parts.append(tg)
    # Sohle: Umriss der Leisten etwas größer, 1,2 cm dick
    bm = bmesh.new()
    outline = []
    for (y, w, top) in st:
        outline.append((w + 0.004, y))
    pts = [(x, y) for x, y in outline] + [(-x, y) for x, y in reversed(outline)]
    vb = [bm.verts.new((x, y, 0.076 - (0.01 if y > 0.0 else 0.0))) for x, y in pts]       # Absatz hinten
    vt = [bm.verts.new((x, y, z0 + 0.004)) for x, y in pts]
    n = len(pts)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((vb[i], vb[j], vt[j], vt[i]))
    bm.faces.new(list(reversed(vb))); bm.faces.new(vt)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    sole = obj_from_bm(bm, "sole", M["sole"])
    add_mod(sole, "BEVEL", width=0.003, segments=2)
    apply_all(sole); smooth(sole, 0.7)
    parts.append(sole)
    # Platte (Aluminium) mit Aussparungen angedeutet durch Fase
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    plate = obj_from_bm(bm, "plate", M["plate"])
    plate.scale = (0.062, 0.255, 0.007); plate.location = (0, -0.062, 0.072)
    bpy.context.view_layer.objects.active = plate; plate.select_set(True)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    add_mod(plate, "BEVEL", width=0.0025, segments=3)
    apply_all(plate); smooth(plate, 0.6)
    parts.append(plate)
    # Achsen (Trucks): Königsbolzen-Block, Gummis, Achse, Rollen
    WR = 0.0285; WW = 0.031
    for ty in (0.018, -0.138):
        blk = cylinder("truck", 0.013, 0.034, 12, (0, ty, 0.05), (0, 0, 0), M["truck"], 0.002)
        hanger = cylinder("hanger", 0.008, 0.085, 12, (0, ty, WR), (0, math.pi / 2, 0), M["truck"], 0.0015)
        cu1 = cylinder("cush", 0.011, 0.01, 14, (0, ty + 0.012, 0.056), (0.6, 0, 0), M["cushion"], 0.002)
        axle = cylinder("axle", 0.004, 0.135, 8, (0, ty, WR), (0, math.pi / 2, 0), M["hub"])
        parts += [blk, hanger, cu1, axle]
        for s in (-1, 1):
            x = s * (0.034 + WW / 2)
            # Rolle mit gerundeter Lauffläche
            bm = bmesh.new()
            prof = []
            for k in range(9):
                a = -math.pi / 2 + math.pi * k / 8
                prof.append((WR - 0.006 + 0.006 * math.cos(a), WW / 2 * math.sin(a) * 0.98))
            prof = [(0.0145, -WW / 2 * 0.9)] + prof + [(0.0145, WW / 2 * 0.9)]
            verts = []
            SEG = 28
            for i in range(SEG):
                ang = 2 * math.pi * i / SEG
                verts.append([bm.verts.new((px * math.cos(ang), px * math.sin(ang), pz)) for px, pz in prof])
            for i in range(SEG):
                for k in range(len(prof) - 1):
                    bm.faces.new((verts[i][k], verts[(i + 1) % SEG][k], verts[(i + 1) % SEG][k + 1], verts[i][k + 1]))
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            wh = obj_from_bm(bm, "wheel", M["wheel"])
            wh.rotation_euler = (0, math.pi / 2, 0); wh.location = (x, ty, WR)
            smooth(wh, 1.0)
            hub = cylinder("hub", 0.0145, WW * 0.92, 18, (x, ty, WR), (0, math.pi / 2, 0), M["hub"], 0.0015)
            bear = cylinder("bear", 0.006, WW * 0.96, 10, (x, ty, WR), (0, math.pi / 2, 0), M["truck"])
            parts += [wh, hub, bear]
    # Stopper vorne
    stp = cylinder("stop", 0.02, 0.048, 20, (0, -0.2, 0.038), (-0.5, 0, 0), M["stop"], 0.005)      # großer weißer Stopper
    parts.append(stp)
    for o in parts:
        bpy.context.view_layer.objects.active = o
        o.select_set(True)
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        o.select_set(False)
    sk = join(parts, "skate")
    export([sk], OUT + "/skate.glb")
    print("skate tris", sum(len(p.vertices) - 2 for p in sk.data.polygons))

# ---------------------------------------------------------------- Knieschoner
def build_kneepad():
    reset()
    M = {
        "cap": mat("KNEE_CAP", srgb("#23262c"), 0.62, 0.0, 0.1),
        "fabric": mat("KNEE_FABRIC", srgb("#141518"), 0.92),
        "strap": mat("STRAP", srgb("#0b0b0c"), 0.7),
        "velcro": mat("VELCRO", srgb("#55575c"), 1.0),
        "team": mat("TEAM", srgb("#ffffff"), 0.45),
        "piping": mat("PIPING", srgb("#7a8089"), 0.6),
        "stitch": mat("STITCH", srgb("#4d525a"), 0.8),
    }
    AX = Vector((0, 0.06, 0))     # Beinachse 6 cm hinter dem Ursprung (Blender +Y = hinten)
    def P(th, r, z): return Vector((AX.x + math.sin(th) * r, AX.y - math.cos(th) * r, z))
    parts = []
    # 1) Stoffärmel rundum
    bm = bmesh.new(); rows = []
    for i in range(13):
        z = -0.12 + 0.235 * i / 12
        r = 0.0585 - 0.003 * math.exp(-(z / 0.05) ** 2)
        rows.append([bm.verts.new(P(2 * math.pi * j / 28, r, z)) for j in range(28)])
    for i in range(12):
        for j in range(28):
            k = (j + 1) % 28
            bm.faces.new((rows[i][j], rows[i][k], rows[i + 1][k], rows[i + 1][j]))
    sl = obj_from_bm(bm, "sleeve", M["fabric"])
    add_mod(sl, "SOLIDIFY", thickness=0.0025, offset=1); apply_all(sl); smooth(sl, 1.2); parts.append(sl)
    # 2) Polsterkappe: dicke Schale vorne mit 5 Polsterwülsten
    TH = math.radians(78); ROWS = 50; COLS = 32
    z_lo, z_hi = -0.105, 0.1
    bm = bmesh.new(); grid = []
    border = []
    for i in range(ROWS + 1):
        z = z_lo + (z_hi - z_lo) * i / ROWS
        zn = z / 0.105
        row = []
        for j in range(COLS + 1):
            u = -1 + 2 * j / COLS
            # Kappe schmaler oben/unten (rundliche Form)
            wf = math.sqrt(max(0.0, 1 - (abs(zn) ** 2.4))) * 0.75 + 0.25
            th = u * TH * wf
            seg = (z - z_lo) / (z_hi - z_lo) * 5.0
            roll = math.sin(math.pi * (seg % 1.0)) ** 0.5
            bulge = 0.026 * math.exp(-(u / 0.8) ** 2) * (1 - zn ** 2) ** 0.7
            edge = (1 - abs(u) ** 6)
            r = 0.061 + (0.006 + bulge) * (0.75 + 0.25 * roll) * edge
            row.append(bm.verts.new(P(th, r, z)))
        grid.append(row)
    for i in range(ROWS):
        for j in range(COLS):
            bm.faces.new((grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i + 1][j]))
    for f in bm.faces:
        c = f.calc_center_median()
        if (Vector((c.x, c.y)) - Vector((AX.x, AX.y))).dot(f.normal.to_2d()) < 0: f.normal_flip()
    gco = [[v.co.copy() for v in row] for row in grid]
    cap = obj_from_bm(bm, "cap", M["cap"])
    cap.data.materials.append(M["team"])
    add_mod(cap, "SOLIDIFY", thickness=0.004, offset=-1, use_rim=True); apply_all(cap)
    for p in cap.data.polygons:
        c = p.center
        th = math.atan2(c.x - AX.x, -(c.y - AX.y)); rr = (Vector((c.x, c.y)) - Vector((AX.x, AX.y))).length
        if 0.058 < c.z < 0.08 and abs(th) < 0.42 and rr > 0.07: p.material_index = 1
    smooth(cap, 0.75); parts.append(cap)
    # Randpaspel um die Kappe
    loop = []
    for j in range(COLS + 1): loop.append(gco[0][j])
    for i in range(1, ROWS + 1): loop.append(gco[i][COLS])
    for j in range(COLS - 1, -1, -1): loop.append(gco[ROWS][j])
    for i in range(ROWS - 1, 0, -1): loop.append(gco[i][0])
    cd = bpy.data.curves.new("pip", "CURVE"); cd.dimensions = "3D"; cd.bevel_depth = 0.0018; cd.bevel_resolution = 2
    sp = cd.splines.new("POLY"); sp.points.add(len(loop) - 1)
    for i, v in enumerate(loop): sp.points[i].co = (v.x, v.y, v.z, 1)
    sp.use_cyclic_u = True
    po = bpy.data.objects.new("pip", cd); bpy.context.collection.objects.link(po); po.data.materials.append(M["piping"])
    bpy.context.view_layer.objects.active = po; po.select_set(True); bpy.ops.object.convert(target="MESH"); po.select_set(False)
    smooth(po, 1.2); parts.append(po)
    # Nähte in den Rillen zwischen den Wülsten
    for g in range(1, 5):
        zg = z_lo + (z_hi - z_lo) * g / 5
        i = round((zg - z_lo) / (z_hi - z_lo) * ROWS)
        pts = [gco[i][j].copy() for j in range(2, COLS - 1)]
        cd = bpy.data.curves.new("st", "CURVE"); cd.dimensions = "3D"; cd.bevel_depth = 0.0006
        sp = cd.splines.new("POLY"); sp.points.add(len(pts) - 1)
        for k, c in enumerate(pts):
            d = (c - Vector((AX.x, AX.y, c.z))).normalized()
            q = c + d * 0.0005
            sp.points[k].co = (q.x, q.y, q.z, 1)
        so = bpy.data.objects.new("st", cd); bpy.context.collection.objects.link(so); so.data.materials.append(M["stitch"])
        bpy.context.view_layer.objects.active = so; so.select_set(True); bpy.ops.object.convert(target="MESH"); so.select_set(False)
        parts.append(so)
    # 3) Klettbänder oben und unten (hinten herum), Lasche mit Klettfläche außen
    for zc, rad in ((0.098, 0.0625), (-0.106, 0.0605)):
        H = 0.024
        bm = bmesh.new(); lo = []; hi = []
        SEG = 44
        for j in range(SEG):
            th = 2 * math.pi * j / SEG
            lo.append(bm.verts.new(P(th, rad, zc - H / 2))); hi.append(bm.verts.new(P(th, rad, zc + H / 2)))
        for j in range(SEG):
            k = (j + 1) % SEG
            bm.faces.new((lo[j], lo[k], hi[k], hi[j]))
        stp = obj_from_bm(bm, "strap", M["strap"])
        add_mod(stp, "SOLIDIFY", thickness=0.003, offset=1); add_mod(stp, "BEVEL", width=0.001, segments=2)
        apply_all(stp); smooth(stp, 0.9); parts.append(stp)
        # Lasche: gebogenes Stück mit heller Klettfläche
        bm = bmesh.new(); lo = []; hi = []
        a0, a1 = math.radians(60), math.radians(118)
        for j in range(9):
            th = a0 + (a1 - a0) * j / 8
            lo.append(bm.verts.new(P(th, rad + 0.0035, zc - H * 0.46))); hi.append(bm.verts.new(P(th, rad + 0.0035, zc + H * 0.46)))
        for j in range(8):
            bm.faces.new((lo[j], lo[j + 1], hi[j + 1], hi[j]))
        tab = obj_from_bm(bm, "tab", M["velcro"])
        add_mod(tab, "SOLIDIFY", thickness=0.0025, offset=1); add_mod(tab, "BEVEL", width=0.0008, segments=2)
        apply_all(tab); smooth(tab, 0.9); parts.append(tab)
    for o in parts:
        bpy.context.view_layer.objects.active = o
        o.select_set(True)
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        o.select_set(False)
    kp = join(parts, "kneepad")
    export([kp], OUT + "/kneepad.glb")
    print("knee tris", sum(len(p.vertices) - 2 for p in kp.data.polygons))

build_skate()
build_kneepad()
