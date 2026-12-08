"""Torwartausrüstung (Rollhockey) und Handschuh-Stulpen in Blender bauen.
Blender: X rechts, -Y vorn, Z oben  ->  Godot: +Z vorn, Y oben. Materialien "TEAM*" werden in Vereinsfarbe umgefärbt.
"""
import bpy, bmesh, math, sys
from mathutils import Vector
sys.path.insert(0, "/home/claude/gear_build")
OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "/tmp"
exec(open("/home/claude/gear_build/build_gear.py").read().split("# ---------------------------------------------------------------- Rollschuh")[0])

def finalize(parts, name):
    for o in parts:
        bpy.context.view_layer.objects.active = o
        o.select_set(True)
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        o.select_set(False)
    ob = join(parts, name)
    export([ob], OUT + "/" + name + ".glb")
    print(name, "tris", sum(len(p.vertices) - 2 for p in ob.data.polygons))

def tube_curve(pts, r, material, cyclic=False, res=3):
    cd = bpy.data.curves.new("c", "CURVE"); cd.dimensions = "3D"; cd.bevel_depth = r; cd.bevel_resolution = res
    sp = cd.splines.new("POLY"); sp.points.add(len(pts) - 1)
    for i, c in enumerate(pts): sp.points[i].co = (c[0], c[1], c[2], 1)
    sp.use_cyclic_u = cyclic
    co = bpy.data.objects.new("c", cd); bpy.context.collection.objects.link(co); co.data.materials.append(material)
    bpy.context.view_layer.objects.active = co; co.select_set(True); bpy.ops.object.convert(target="MESH"); co.select_set(False)
    smooth(co, 1.2)
    return co

# ---------------------------------------------------------------- Beinschoner (Rollhockey, Vorbild Azemad V-GUARD)
# World Skate Art. 10.5: oben max. 30 cm, unten 25 cm breit, max. 65 cm hoch inkl. Fußschutz, max. 5 cm dick.
# Glatte, leicht gewölbte schwarze Platte (Kunstleder) mit abgerundeten Ecken, unten eine runde Fußkappe
# über der Rollschuhspitze; hinten Riemen. Modell 0,62 m hoch (Spiel streckt es zwischen Knöchel und Knie),
# Vorderseite -Y (= Godot +Z). Paspel in Vereinsfarbe (TEAM).
def build_pad():
    reset()
    M = {"pad": mat("PAD_BASE", srgb("#17181b"), 0.42, 0.0, 0.25), "team": mat("TEAM_PAD", srgb("#ffffff"), 0.45),
         "cap": mat("PAD_CAP", srgb("#101113"), 0.35, 0.0, 0.4), "strap": mat("STRAP", srgb("#0c0c0d"), 0.75)}
    L = 0.62; Z0 = 0.05
    def half_w(z):                       # 25 cm unten -> 30 cm oben
        t = (z - Z0) / (L - Z0)
        return 0.125 + 0.025 * t
    ROWS, COLS = 20, 16
    bm = bmesh.new(); grid = []
    for i in range(ROWS + 1):
        z = Z0 + (L - Z0) * i / ROWS
        row = []
        for j in range(COLS + 1):
            u = -1 + 2 * j / COLS
            hw = half_w(z)
            # abgerundete Ecken oben (R 4 cm), unten schmaler zur Kappe
            rt = 0.04
            if z > L - rt:
                dz = (z - (L - rt)) / rt
                hw = hw - rt + rt * math.sqrt(max(0.0, 1 - dz * dz))
            x = u * hw
            y = -0.065 - 0.012 * (1 - u * u) + 0.03 * u * u      # vorn leicht gewölbt, Seiten ums Bein
            row.append(bm.verts.new((x, y, z)))
        grid.append(row)
    for i in range(ROWS):
        for j in range(COLS):
            bm.faces.new((grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i + 1][j]))
    gco = [[v.co.copy() for v in r] for r in grid]
    pad = obj_from_bm(bm, "pad", M["pad"])
    add_mod(pad, "SOLIDIFY", thickness=0.045, offset=1, use_rim=True)
    add_mod(pad, "BEVEL", width=0.012, segments=3, limit_method="ANGLE")
    apply_all(pad); smooth(pad, 0.9)
    parts = [pad]
    # Schriftzug-Feld oben vorn in Vereinsfarbe (beim Original sitzt dort das Markenlogo)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts: v.co = Vector((v.co.x * 0.17, v.co.y * 0.006, v.co.z * 0.034))
    logo = obj_from_bm(bm, "logo", M["team"])
    logo.location = (0, -0.121, L - 0.075)
    add_mod(logo, "BEVEL", width=0.0025, segments=2); apply_all(logo)
    parts.append(logo)
    # Fußkappe: runde Schale um die Rollschuhspitze (max. 25 cm breit, 11 cm hoch, 20 cm lang)
    bm = bmesh.new(); rings = []
    NS, NZ = 28, 8
    for k in range(NZ + 1):
        h = 0.105 * k / NZ
        sc = 1.0 - 0.18 * (k / NZ) ** 1.5
        ring = []
        for m in range(NS + 1):
            t = math.pi * m / NS
            x = 0.122 * math.cos(t) * sc
            y = -0.03 - 0.2 * math.sin(t) * sc
            ring.append(bm.verts.new((x, y, h - 0.04)))
        rings.append(ring)
    for k in range(NZ):
        for m in range(NS):
            bm.faces.new((rings[k][m], rings[k][m + 1], rings[k + 1][m + 1], rings[k + 1][m]))
    cap = obj_from_bm(bm, "cap", M["cap"])
    add_mod(cap, "SOLIDIFY", thickness=0.022, offset=1, use_rim=True)
    add_mod(cap, "BEVEL", width=0.008, segments=3, limit_method="ANGLE")
    apply_all(cap); smooth(cap, 1.0)
    parts.append(cap)
    # Riemen hinten um die Wade (3 Stück)
    for zc in (0.2, 0.36, 0.52):
        pts = []
        for k in range(25):
            a = math.pi * k / 24
            pts.append((math.cos(a) * 0.115, 0.01 + math.sin(a) * 0.065, zc))
        parts.append(tube_curve(pts, 0.009, M["strap"], False, 1))
    finalize(parts, "goalie_pad")

# ---------------------------------------------------------------- Torwarthelm mit Gitter
def build_helmet():
    reset()
    M = {"shell": mat("TEAM_HELMET", srgb("#ffffff"), 0.25, 0.0, 0.6), "cage": mat("CAGE", srgb("#c3c8cf"), 0.3, 1.0),
         "pad": mat("HELMET_PAD", srgb("#141518"), 0.8)}
    RX, RY, RZ = 0.112, 0.128, 0.125
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=40, v_segments=24, radius=1.0)
    for v in bm.verts: v.co = Vector((v.co.x * RX, v.co.y * RY, v.co.z * RZ))
    kill = []
    for f in bm.faces:
        c = f.calc_center_median()
        front = -c.y / RY
        if c.z < -0.075: kill.append(f)                         # unten offen
        elif front > 0.25 and c.z < 0.035: kill.append(f)       # Gesichtsöffnung
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    shell = obj_from_bm(bm, "shell", M["shell"])
    add_mod(shell, "SOLIDIFY", thickness=0.009, offset=-1, use_rim=True)
    add_mod(shell, "BEVEL", width=0.002, segments=2, limit_method="ANGLE")
    apply_all(shell); smooth(shell, 1.0)
    parts = [shell]
    # Gitter: waagerechte und senkrechte Stäbe vor dem Gesicht
    def cage_pt(a, z):
        r = 1.0 + 0.1
        return (math.sin(a) * RX * r, -math.cos(a) * RY * r * (1.0 - 0.15 * max(0, -z) / 0.14), z)
    for z in (0.03, -0.01, -0.05, -0.09, -0.125):
        span = 1.05 if z > -0.1 else 0.8
        parts.append(tube_curve([cage_pt(-span + 2 * span * k / 20, z) for k in range(21)], 0.0028, M["cage"]))
    for a in (-0.75, -0.42, -0.14, 0.14, 0.42, 0.75):
        zt = 0.035; zb = -0.125 if abs(a) < 0.6 else -0.09
        parts.append(tube_curve([cage_pt(a, zt + (zb - zt) * k / 10) for k in range(11)], 0.0028, M["cage"]))
    # Kinnschutz
    parts.append(tube_curve([cage_pt(-0.6 + 1.2 * k / 12, -0.135) for k in range(13)], 0.012, M["pad"]))
    finalize(parts, "goalie_helmet")

# ---------------------------------------------------------------- Torwart-Schlaghandschuh (flach, Rollhockey)
def build_blocker():
    reset()
    M = {"base": mat("TEAM_GLOVE", srgb("#ffffff"), 0.55, 0.0, 0.1), "palm": mat("GLOVE_PALM", srgb("#2a2c31"), 0.8),
         "edge": mat("PAD_EDGE", srgb("#16171a"), 0.6)}
    # flache Platte vor dem Handrücken, ~ 30 x 20 cm, gepolstert; Ursprung = Handgelenk
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    plate = obj_from_bm(bm, "plate", M["base"])
    plate.scale = (0.2, 0.045, 0.3); plate.location = (0, -0.02, 0.1)
    bpy.context.view_layer.objects.active = plate; plate.select_set(True)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    add_mod(plate, "BEVEL", width=0.015, segments=4)
    apply_all(plate); smooth(plate, 0.8)
    cuff = cylinder("cuff", 0.05, 0.09, 20, (0, 0.03, -0.06), (0, 0, 0), M["palm"], 0.01)
    parts = [plate, cuff]
    for z in (-0.01, 0.1, 0.21):
        parts.append(tube_curve([(-0.095 + 0.19 * k / 8, -0.044, z) for k in range(9)], 0.005, M["edge"]))
    finalize(parts, "goalie_blocker")

# ---------------------------------------------------------------- Handschuh-Stulpe der Feldspieler (Ring ums Handgelenk)
def build_cuff():
    reset()
    M = {"base": mat("TEAM_GLOVE", srgb("#ffffff"), 0.6), "roll": mat("GLOVE_ROLL", srgb("#1c1d21"), 0.7)}
    # Achse = Blender -Y (Godot +Z), wird im Spiel entlang des Unterarms ausgerichtet; Ursprung = Handgelenk
    parts = []
    bm = bmesh.new(); rows = []
    for i in range(9):
        t = i / 8
        y = 0.0 + 0.085 * t      # nach hinten Richtung Ellbogen (Godot -Z)
        r = 0.043 + 0.012 * t + 0.004 * math.sin(t * math.pi * 3) ** 2
        rows.append([bm.verts.new((math.cos(a) * r * 1.12, y, math.sin(a) * r)) for a in [2 * math.pi * k / 24 for k in range(24)]])
    for i in range(8):
        for k in range(24):
            n = (k + 1) % 24
            bm.faces.new((rows[i][k], rows[i][n], rows[i + 1][n], rows[i + 1][k]))
    cf = obj_from_bm(bm, "cuff", M["base"])
    add_mod(cf, "SOLIDIFY", thickness=0.006, offset=1); apply_all(cf); smooth(cf, 1.2)
    parts.append(cf)
    for y, r in ((0.005, 0.046), (0.083, 0.057)):
        pts = [(math.cos(a) * r * 1.12, y, math.sin(a) * r) for a in [2 * math.pi * k / 24 for k in range(24)]]
        parts.append(tube_curve(pts, 0.006, M["roll"], True))
    finalize(parts, "glove_cuff")

# ---------------------------------------------------------------- Rollhockey-Torwarthandschuh (beide Hände)
# Videoanalyse (OK Liga, Trainingsvideos): flacher, gepolsterter Handschuh ~30 x 20 cm, Polsterplatte auf dem Handrücken,
# quer laufende Fingerwülste, seitliches Daumenpolster, kurze Stulpe; Handfläche dünnes Leder (Stockhand greift den Schaft).
# Achsen (Godot): x quer über die Knöchel, y = Handrücken nach außen, z = Fingerrichtung; Ursprung = Handgelenk.
# Blender: x = x, Z = Godot y, -Y = Godot z.
def build_gkglove():
    reset()
    M = {"base": mat("TEAM_GLOVE", srgb("#ffffff"), 0.5, 0.0, 0.15), "trim": mat("GLOVE_TRIM", srgb("#f2f2f2"), 0.45),
         "palm": mat("GLOVE_PALM", srgb("#25272c"), 0.85), "dark": mat("PAD_EDGE", srgb("#16171a"), 0.6)}
    def rbox(name, sx, sy, sz, loc, m, bev):
        bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0)
        o = obj_from_bm(bm, name, m); o.scale = (sx, sy, sz); o.location = loc
        bpy.context.view_layer.objects.active = o; o.select_set(True)
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True); o.select_set(False)
        add_mod(o, "BEVEL", width=bev, segments=4); apply_all(o); smooth(o, 0.9)
        return o
    parts = []
    # Rückenplatte: vom Handgelenk bis über die Fingerspitzen, leicht über die Handbreite hinaus
    parts.append(rbox("plate", 0.19, 0.27, 0.042, (0.0, -0.115, 0.034), M["base"], 0.016))
    # Fingerwülste quer über dem vorderen Teil
    for k in range(4):
        y = -0.15 - k * 0.032
        parts.append(cylinder("roll%d" % k, 0.012, 0.17, 18, (0.0, y, 0.052), (0, math.pi / 2, 0), M["base"], 0.004))
    # Zierstreifen
    parts.append(rbox("trim", 0.192, 0.018, 0.044, (0.0, -0.105, 0.036), M["trim"], 0.006))
    # Daumenpolster (Daumen liegt auf der -x-Seite) und Kantenpolster auf der Kleinfingerseite
    parts.append(rbox("thumb", 0.05, 0.12, 0.06, (-0.105, -0.07, 0.012), M["base"], 0.014))
    parts.append(rbox("edge", 0.03, 0.22, 0.05, (0.1, -0.12, 0.02), M["dark"], 0.01))
    # Handfläche (dünnes Leder) und Stulpe ums Handgelenk
    parts.append(rbox("palm", 0.16, 0.2, 0.012, (0.0, -0.1, -0.03), M["palm"], 0.004))
    parts.append(rbox("cuff", 0.15, 0.11, 0.085, (0.0, 0.055, 0.008), M["dark"], 0.02))
    parts.append(rbox("cuffband", 0.152, 0.02, 0.087, (0.0, 0.015, 0.008), M["base"], 0.006))
    finalize(parts, "goalie_glove")

ONLY = sys.argv[sys.argv.index("--") + 2:] if "--" in sys.argv else []
for fn in (build_pad, build_helmet, build_blocker, build_cuff, build_gkglove):
    if not ONLY or fn.__name__.replace("build_", "") in ONLY: fn()
