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

# ---------------------------------------------------------------- Beinschoner
def build_pad():
    reset()
    M = {"pad": mat("PAD_BASE", srgb("#f1f2f4"), 0.55, 0.0, 0.15), "team": mat("TEAM_PAD", srgb("#ffffff"), 0.5),
         "edge": mat("PAD_EDGE", srgb("#16171a"), 0.6), "strap": mat("STRAP", srgb("#101112"), 0.7)}
    L = 0.62; HW = 0.135
    # Körper: gewölbte Platte vor dem Bein mit 4 senkrechten Polsterwülsten, oben Kniewulst, unten Fußkappe
    ROWS, COLS = 40, 36
    bm = bmesh.new(); grid = []
    for i in range(ROWS + 1):
        z = L * i / ROWS
        row = []
        for j in range(COLS + 1):
            u = -1 + 2 * j / COLS
            x = u * HW
            roll = abs(math.sin(math.pi * (u + 1) * 2.0)) ** 0.6       # 4 Wülste
            wrap = 0.05 * (u ** 2)                                       # Seiten nach hinten gebogen
            knee = 0.035 * math.exp(-((z - 0.53) / 0.05) ** 2)          # Kniewulst
            y = -0.07 - 0.018 * roll * (1 - 0.6 * abs(u) ** 4) - knee + wrap
            # Fußkappe: unten nach vorn
            if z < 0.07: y -= 0.06 * (1 - z / 0.07) ** 2
            row.append(bm.verts.new((x, y, z)))
        grid.append(row)
    for i in range(ROWS):
        for j in range(COLS):
            bm.faces.new((grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i + 1][j]))
    gco = [[v.co.copy() for v in r] for r in grid]
    pad = obj_from_bm(bm, "pad", M["pad"])
    pad.data.materials.append(M["team"])
    add_mod(pad, "SOLIDIFY", thickness=0.045, offset=1, use_rim=True)
    add_mod(pad, "BEVEL", width=0.004, segments=2, limit_method="ANGLE")
    apply_all(pad)
    for p in pad.data.polygons:
        c = p.center
        if abs(c.x) > HW * 0.72 and 0.12 < c.z < 0.5 and c.y < -0.06: p.material_index = 1    # Seitenstreifen in Vereinsfarbe
        if 0.5 < c.z < 0.56 and c.y < -0.08: p.material_index = 1                           # Band unter dem Knie
    smooth(pad, 0.8)
    parts = [pad]
    # dunkle Randpaspel
    loop = [gco[0][j] for j in range(COLS + 1)] + [gco[i][COLS] for i in range(1, ROWS + 1)] + \
           [gco[ROWS][j] for j in range(COLS - 1, -1, -1)] + [gco[i][0] for i in range(ROWS - 1, 0, -1)]
    parts.append(tube_curve([(c.x, c.y - 0.004, c.z) for c in loop], 0.006, M["edge"], True))
    # Riemen hinten um die Wade (2 Stück)
    for zc in (0.2, 0.42):
        pts = []
        for k in range(25):
            a = math.pi * k / 24
            pts.append((math.cos(a) * HW * 0.95, 0.02 + math.sin(a) * 0.07, zc))
        parts.append(tube_curve(pts, 0.008, M["strap"], False, 1))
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

build_pad(); build_helmet(); build_blocker(); build_cuff()
