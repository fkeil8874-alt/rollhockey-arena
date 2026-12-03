extends Node3D
## Schiedsrichter nach World-Skate-Regeln: zwei Hauptschiedsrichter auf dem Feld (Diagonalsystem, je einer pro
## Längsseite) und ein Hilfsschiedsrichter am Kampfgericht. Kleidung laut Schiri-Regeln Art. 6: Hemd mit
## Abzeichen links auf der Brust, Hose, Turnschuhe mit Gummisohle; Pfeife und gelbe, blaue, rote Karte.
## Zeichen laut Schiri-Regeln Art. 9: Vorteil, 5-Sekunden-Warnung, Ecke, indirekter Freistoß, Teamfoul,
## Karte, Tor, Penalty/Direkter.

const Avatar = preload("res://scripts/avatar.gd")
const BN = ["Hips","Spine","Spine1","Spine2","Neck","Head","LeftArm","LeftForeArm","LeftHand","RightArm","RightForeArm","RightHand","LeftUpLeg","LeftLeg","LeftFoot","LeftToeBase","RightUpLeg","RightLeg","RightFoot","RightToeBase"]
const CHILD = {"LeftHand": "LeftHandMiddle1", "RightHand": "RightHandMiddle1", "Spine": "Spine1", "Spine1": "Spine2", "Spine2": "Neck", "Neck": "Head",
	"LeftArm": "LeftForeArm", "LeftForeArm": "LeftHand", "RightArm": "RightForeArm", "RightForeArm": "RightHand",
	"LeftUpLeg": "LeftLeg", "LeftLeg": "LeftFoot", "LeftFoot": "LeftToeBase", "RightUpLeg": "RightLeg", "RightLeg": "RightFoot", "RightFoot": "RightToeBase"}
const CARD_COL = {"yellow": Color("#facc15"), "blue": Color("#2563eb"), "red": Color("#dc2626")}

var sim
var side := 0              # 0 = hintere Bande (gegenüber der Kamera), 1 = vordere Bande
var mode := "main"         # "main" = Hauptschiedsrichter, "table" = Hilfsschiedsrichter am Kampfgericht
var model: Node3D
var sk: Skeleton3D
var B = {}
var rq = {}
var cdir = {}
var len = {}
var MM := Transform3D()
var MMi := Transform3D()
var up_s := Vector3.UP
var head_up_l := Vector3.UP
var hips_m := Vector3.ZERO
var scl := 1.0
var pos := Vector2(20, 0.8)
var vel := Vector2.ZERO
var yaw := 0.0
var ph := 0.0
var amp := 0.0
var look := 0.0
var F := Vector3.RIGHT
var R := Vector3.BACK
const U := Vector3.UP
# Zeichen
var gest := ""
var gest_t := 0.0
var gd := {}
var whistle_t := 0.0
var hold = null            # Zielposition bei Standards (Vector2) oder null
var hold_t := 0.0
var face_pt = null         # Blickpunkt bei Zeichen
var arm_s = [null, null]   # geglättete Handziele
var card_mi: MeshInstance3D
var whistle_mi: MeshInstance3D

func setup(s, sd: int, md := "main") -> void:
	sim = s; side = sd; mode = md

func _ready() -> void:
	var skin := Vector3(1.0, 0.96, 0.93) if side == 0 else Vector3(0.88, 0.8, 0.74)
	if mode == "table": skin = Vector3(0.97, 0.92, 0.88)
	var colors = {"jersey": Color("#7d848e"), "shorts": Color("#121317"), "socks": Color("#121317"), "glove": Color("#15161a"),
		"skin": skin, "shoe": Color("#1a1b1f"), "bare_hands": true, "legs_cloth": true}
	if mode == "table": colors.jersey = Color("#2a3346")
	var av = Avatar.create(self, 1 if side == 0 else 0, colors)
	model = av.model; sk = av.sk; MM = av.M; MMi = MM.affine_inverse()
	up_s = (MMi.basis * Vector3.UP).normalized()
	for n in BN:
		var i = sk.find_bone(n)
		B[n] = i
		rq[n] = sk.get_bone_rest(i).basis.get_rotation_quaternion()
	for k in CHILD:
		if k == CHILD[k]: continue
		cdir[k] = sk.get_bone_rest(sk.find_bone(CHILD[k])).origin.normalized()
	hips_m = MM * sk.get_bone_global_rest(B.Hips).origin
	var hb = sk.get_bone_global_rest(B.Head).basis.orthonormalized().inverse()
	head_up_l = (hb * up_s).normalized()
	len = {"leg1": _rest_dist("LeftUpLeg", "LeftLeg"), "leg2": _rest_dist("LeftLeg", "LeftFoot"), "arm1": _rest_dist("LeftArm", "LeftForeArm"), "arm2": _rest_dist("LeftForeArm", "LeftHand")}
	scl = 1.0 if side == 0 else 0.985
	model.scale = Vector3.ONE * scl
	for k in len: len[k] *= scl
	_build_gear()
	pos = Vector2(sim.W / 2 + (-1.5 if side == 0 else 1.5), 0.8 if side == 0 else sim.H - 0.8)
	if mode == "table": pos = Vector2(sim.W / 2 - 0.9, -1.45); _build_table()
	yaw = PI / 2 if side == 0 else -PI / 2

func _rest_dist(a: String, b: String) -> float:
	return sk.get_bone_global_rest(sk.find_bone(a)).origin.distance_to(sk.get_bone_global_rest(sk.find_bone(b)).origin)

func _std(c: Color, rough := 0.5, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.albedo_color = c; m.roughness = rough; m.metallic = metal
	return m

func _att_m(bone: String, off: Vector3) -> Node3D:
	var ba := BoneAttachment3D.new(); ba.bone_name = bone; sk.add_child(ba)
	var g := Node3D.new(); ba.add_child(g)
	var bm: Transform3D = MM * sk.get_bone_global_rest(sk.find_bone(bone))
	g.transform = bm.affine_inverse() * Transform3D(Basis(), bm.origin + off)
	return g

func _build_gear() -> void:
	# Abzeichen links auf der Brust (Art. 6.1a) und Rückenaufschrift
	var bg := _att_m("Spine2", Vector3(0.075, 0.03, 0.13))
	var badge := MeshInstance3D.new(); var bm := CylinderMesh.new(); bm.top_radius = 0.028; bm.bottom_radius = 0.028; bm.height = 0.004
	badge.mesh = bm; badge.material_override = _std(Color("#c9a227"), 0.35, 0.6); badge.rotation.x = PI / 2
	bg.add_child(badge)
	var back := _att_m("Spine2", Vector3(0, -0.02, -0.13))
	var lb := Label3D.new(); lb.text = "ÁRBITRO" if mode == "main" else "MESA"; lb.font_size = 40; lb.pixel_size = 0.0011
	lb.modulate = Color("#d9dde3"); lb.outline_size = 0; lb.rotation.y = PI; lb.shaded = true; lb.double_sided = false
	back.add_child(lb)
	# Karte (gelb/blau/rot) und Pfeife – werden bei Zeichen eingeblendet
	card_mi = MeshInstance3D.new(); var cm := BoxMesh.new(); cm.size = Vector3(0.075, 0.105, 0.003)
	card_mi.mesh = cm; card_mi.material_override = _std(CARD_COL.blue, 0.4); card_mi.visible = false
	add_child(card_mi)
	whistle_mi = MeshInstance3D.new(); var wm := CapsuleMesh.new(); wm.radius = 0.011; wm.height = 0.05
	whistle_mi.mesh = wm; whistle_mi.material_override = _std(Color("#0c0c0d"), 0.3, 0.4); whistle_mi.visible = false
	add_child(whistle_mi)

## Kampfgericht: Tisch und Stuhl hinter der Bande in der Mitte (Regeln Art. 1.4)
func _build_table() -> void:
	var root := Node3D.new(); get_parent().add_child.call_deferred(root)
	var wood := _std(Color("#2b2f38"), 0.6)
	var top := MeshInstance3D.new(); var tm := BoxMesh.new(); tm.size = Vector3(3.2, 0.05, 0.7)
	top.mesh = tm; top.material_override = wood; top.position = Vector3(sim.W / 2, 0.76, -1.0); root.add_child(top)
	var front := MeshInstance3D.new(); var fm := BoxMesh.new(); fm.size = Vector3(3.2, 0.72, 0.03)
	front.mesh = fm; front.material_override = _std(Color("#1b2a55"), 0.7); front.position = Vector3(sim.W / 2, 0.38, -0.66); root.add_child(front)
	var lbl := Label3D.new(); lbl.text = "MESA OFICIAL · KAMPFGERICHT"; lbl.font_size = 64; lbl.pixel_size = 0.003
	lbl.position = Vector3(sim.W / 2, 0.42, -0.64); lbl.modulate = Color("#e5e7eb"); root.add_child(lbl)
	for i in 2:
		var ch := MeshInstance3D.new(); var cb := BoxMesh.new(); cb.size = Vector3(0.45, 0.05, 0.45)
		ch.mesh = cb; ch.material_override = wood; ch.position = Vector3(sim.W / 2 - 0.9 + i * 1.8, 0.46, -1.5); root.add_child(ch)
		var rest := MeshInstance3D.new(); var rb := BoxMesh.new(); rb.size = Vector3(0.45, 0.5, 0.04)
		rest.mesh = rb; rest.material_override = wood; rest.position = Vector3(sim.W / 2 - 0.9 + i * 1.8, 0.72, -1.73); root.add_child(rest)
	# Uhr/Anzeige auf dem Tisch
	var scr := MeshInstance3D.new(); var sm := BoxMesh.new(); sm.size = Vector3(0.5, 0.3, 0.04)
	scr.mesh = sm; var em := _std(Color("#101418"), 0.3); em.emission_enabled = true; em.emission = Color("#ff3b30"); em.emission_energy_multiplier = 0.4
	scr.material_override = em; scr.position = Vector3(sim.W / 2 + 0.4, 0.95, -0.95); root.add_child(scr)

# ---------- Mathe (wie bei den Spielern) ----------
func dir_w(x: float, y: float, z: float) -> Vector3: return F * x + U * y + R * z
func l2w(x: float, y: float, z: float) -> Vector3: return global_position + F * x + U * y + R * z
func _bone_world(n: String) -> Vector3: return (sk.global_transform * sk.get_bone_global_pose(B[n])).origin

func aim_bone(n: String, wdir: Vector3) -> void:
	var i = B[n]
	var par = sk.get_bone_parent(i)
	var pq: Quaternion = (sk.global_transform.basis * sk.get_bone_global_pose(par).basis).get_rotation_quaternion()
	var a: Vector3 = (pq.inverse() * wdir).normalized()
	var b: Vector3 = (rq[n] * cdir[n]).normalized()
	sk.set_bone_pose_rotation(i, _from_to(b, a) * rq[n])

static func _from_to(a: Vector3, b: Vector3) -> Quaternion:
	var d = a.dot(b)
	if d > 0.99999: return Quaternion.IDENTITY
	if d < -0.99999:
		var ax = a.cross(Vector3.RIGHT)
		if ax.length() < 0.01: ax = a.cross(Vector3.UP)
		return Quaternion(ax.normalized(), PI)
	return Quaternion(a.cross(b).normalized(), acos(clamp(d, -1.0, 1.0)))

func ik2(bu: String, bl: String, target: Vector3, pole: Vector3, l1: float, l2: float) -> Vector3:
	var A = _bone_world(bu)
	var d = target - A
	var dist = d.length(); d = d.normalized()
	dist = clamp(dist, abs(l1 - l2) + 0.02, l1 + l2 - 0.002)
	var n = pole - d * pole.dot(d)
	if n.length_squared() < 1e-6: n = Vector3.UP
	n = n.normalized()
	var cos_a = clamp((l1 * l1 + dist * dist - l2 * l2) / (2 * l1 * dist), -1.0, 1.0)
	var sin_a = sqrt(1 - cos_a * cos_a)
	var J = A + d * (l1 * cos_a) + n * (l1 * sin_a)
	aim_bone(bu, J - A)
	aim_bone(bl, A + d * dist - J)
	return J

func _post_rot(n: String, axis_local: Vector3, ang: float) -> void:
	var i = B[n]
	sk.set_bone_pose_rotation(i, sk.get_bone_pose_rotation(i) * Quaternion(axis_local, ang))

static func wrap_pi(a: float) -> float:
	while a > PI: a -= TAU
	while a < -PI: a += TAU
	return a

# ---------- Zeichen ----------
func whistle() -> void: whistle_t = 0.55

## Zeichen geben (kind laut sim.ref-Ereignis). role: "lead" = gibt das Zeichen, "other" = zweiter Schiri
func give_signal(kind: String, d: Dictionary, role := "lead") -> void:
	if mode != "main": return
	var gx = d.get("gx", 0.0); var dir = d.get("dir", 1.0)
	var my_y = 1.3 if side == 0 else sim.H - 1.7
	match kind:
		"penalty", "dfh":
			# Art. 9.11: zum Punkt gehen; der andere kontrolliert die Spieler im anderen Strafraum
			var spot = Vector2(d.x, d.y)
			if role == "lead":
				hold = Vector2(gx - dir * 3.2, sim.H / 2 + (-5.3 if side == 0 else 5.3)); _gesture("point", 2.6, {"pt": spot, "down": true})
				face_pt = spot
			else:
				var fg = sim.W - gx
				hold = Vector2(fg + dir * 4.0, sim.H / 2 + (-5.6 if side == 0 else 5.6)); face_pt = Vector2(fg + dir * 3.0, sim.H / 2)
			hold_t = 99.0
		"card":
			# Art. 9.9: ca. 2 m vor dem Spieler, Karte senkrecht nach oben
			if role != "lead": return
			var off = Vector2(d.x, d.y); var to = pos - off
			if to.length() < 0.1: to = Vector2(0, -1 if side == 0 else 1)
			hold = off + to.normalized() * 2.0; hold_t = 99.0; face_pt = off
			card_mi.material_override = _std(CARD_COL.get(d.card, CARD_COL.blue), 0.4)
			_gesture("card", 3.0, {})
		"tf":
			if role != "lead": return
			# Art. 9.8: ein Arm senkrecht hoch, der andere zeigt zur Abwehrhälfte des foulenden Teams
			var og = sim.own_goal_x(d.team)
			_gesture("tf", 2.2, {"pt": Vector2(og, pos.y)})
			if not d.get("adv", false): face_pt = Vector2(d.x, d.y)
		"ifh":
			if role != "lead": return
			# Art. 9.7: beide Arme waagrecht im 90°-Winkel – einer zum Ort, einer zum foulenden Team
			var spot2 = Vector2(d.x, d.y)
			hold = spot2 + Vector2(0, -3.2 if side == 0 else 3.2); hold.y = clamp(hold.y, 0.7, sim.H - 0.7); hold_t = 99.0
			_gesture("ifh", 2.4, {"pt": spot2, "off": Vector2(sim.own_goal_x(d.off), pos.y)}); face_pt = spot2
		"corner":
			if role != "lead": return
			# Art. 9.6: Arme über dem Kopf, Fingerspitzen berühren sich – Ecke
			var spot3 = Vector2(d.x, d.y)
			hold = spot3 + Vector2(0, -2.5 if side == 0 else 2.5); hold.y = clamp(hold.y, 0.7, sim.H - 0.7); hold_t = 99.0
			_gesture("corner", 2.4, {}); face_pt = spot3
		"adv":
			if role != "lead": return
			# Art. 9.4: beide Arme parallel, ca. 60° vom Körper, Handflächen nach oben
			_gesture("adv", 1.8, {"dir": sim.team_dir(d.team)})
		"warn45":
			if role != "lead": return
			_gesture("warn45", 6.0, {})
		"goal":
			# Art. 9.10: zweimal kurz pfeifen, zur Mitte gehen, Torschützen anzeigen
			if role != "lead": return
			whistle_t = 0.9
			hold = Vector2(sim.W / 2 + (-1.2 if side == 0 else 1.2), sim.H / 2 + (-2.6 if side == 0 else 2.6)); hold_t = 3.0
			_gesture("point", 2.2, {"pt": Vector2(sim.W / 2, my_y), "down": false})
		"end":
			whistle_t = 0.9
		"no_goal":
			if role != "lead": return
			whistle_t = 0.6; _gesture("nogoal", 1.6, {})

func _gesture(g: String, t: float, d: Dictionary) -> void:
	gest = g; gest_t = t; gd = d

# ---------- Position je Frame ----------
func _target() -> Vector2:
	var b = Vector2(sim.ball.x, sim.ball.y)
	var my_y = 1.3 if side == 0 else sim.H - 1.7
	if sim.so != null:
		# Art. 32.18/32.19: einer an der unteren Strafraumecke, der andere gegenüber hinter der Torlinie
		var gx = sim.W - sim.GL
		return Vector2(gx - 0.2, sim.H / 2 - 5.0) if side == 0 else Vector2(gx + 0.6, sim.H / 2 + 4.9)
	if hold != null: return hold
	if sim.state == "kickoff" or sim.state == "break" or sim.state == "menu":
		return Vector2(sim.W / 2 + (-1.2 if side == 0 else 1.2), my_y)
	# Diagonalsystem: jeder deckt vor allem eine Hälfte und bleibt seitlich vom Spielgeschehen
	var tx: float
	if side == 0: tx = clamp(b.x - 3.0, 3.6, sim.W * 0.64)
	else: tx = clamp(b.x + 3.0, sim.W * 0.36, sim.W - 3.6)
	# Seitlich vom Spiel bleiben, aber ein paar Meter ins Feld rücken, um die Szene zu sehen
	var ty: float
	if side == 0: ty = clamp(b.y - 6.5, 1.3, sim.H * 0.36)
	else: ty = clamp(b.y + 6.0, sim.H * 0.64, sim.H - 1.7)
	return Vector2(tx, ty)

func update_ref(dt: float, now: float) -> void:
	if mode == "table": _pose_table(dt, now); return
	if hold != null and sim.state == "play":
		hold_t = min(hold_t, 1.2); hold_t -= dt
		if hold_t <= 0: hold = null; face_pt = null
	gest_t -= dt
	if gest_t <= 0 and gest != "": gest = ""; face_pt = null if hold == null else face_pt
	if gest == "warn45" and not sim.warn45: gest = ""
	whistle_t -= dt
	# Laufen (Schiris gehen/laufen in Turnschuhen auf dem Feld)
	var tg := _target()
	tg.x = clamp(tg.x, 0.6, sim.W - 0.6); tg.y = clamp(tg.y, 0.6, sim.H - 0.6)
	for p in sim.players:
		var d = Vector2(p.x, p.y) - tg
		if d.length() < 1.0:
			tg.x += (-1.0 if d.x > 0 else 1.0) * (1.0 - d.length()) * 1.2
	var to = tg - pos; var dist = to.length()
	var want = Vector2.ZERO
	if dist > 0.15: want = to / dist * (min(5.2, 0.9 + dist * 1.3) if dist > 0.6 else dist * 1.5)
	vel = vel.move_toward(want, dt * 7.0)
	if sim.state == "goal" or sim.state == "setpiece" or sim.state == "so_wait" or sim.state == "break" or sim.state == "kickoff" or sim.state == "play":
		pos += vel * dt
	# Körper in der Ecke halten (Radius 3 m)
	for c in [Vector2(sim.CR, sim.CR), Vector2(sim.W - sim.CR, sim.CR), Vector2(sim.W - sim.CR, sim.H - sim.CR), Vector2(sim.CR, sim.H - sim.CR)]:
		if (pos.x < sim.CR or pos.x > sim.W - sim.CR) and (pos.y < sim.CR or pos.y > sim.H - sim.CR) and (pos - c).length() < 4.3:
			var v = pos - c
			if v.length() > sim.CR - 0.45: pos = c + v.normalized() * (sim.CR - 0.45)
	_pose(dt, now)

func _pose(dt: float, now: float) -> void:
	position = Vector3(pos.x, 0, pos.y)
	var ball = sim.ball
	var fp = face_pt if face_pt != null else Vector2(ball.x, ball.y)
	if gest == "adv": fp = pos + Vector2(gd.dir * 4.0, 0)
	var fdx = fp.x - pos.x; var fdy = fp.y - pos.y
	var yaw_t = atan2(-fdy, fdx) if Vector2(fdx, fdy).length() > 0.2 else yaw
	# Körper höchstens ~70° gegen die Laufrichtung drehen (seitlich/rückwärts laufen ist ok)
	yaw += wrap_pi(yaw_t - yaw) * min(1.0, dt * 5.0)
	F = Vector3(cos(yaw), 0, -sin(yaw)); R = Vector3(-F.z, 0, F.x)
	rotation = Vector3(0, atan2(F.x, F.z), 0)
	for n in BN:
		if rq.has(n): sk.set_bone_pose_rotation(B[n], rq[n])
	var sp = vel.length()
	var amp_t = clamp(sp / 3.5, 0.0, 1.0)
	amp += (amp_t - amp) * min(1.0, dt * 6)
	var stride = 0.16 + 0.34 * amp
	if sp > 0.05: ph += TAU * dt * clamp(sp / (4.0 * stride), 0.6, 3.2)
	# Laufrichtung im Körper-Raum
	var mv = Vector2.ZERO
	if sp > 0.05:
		var vw = Vector3(vel.x, 0, vel.y) / sp
		mv = Vector2(vw.dot(F), vw.dot(R))
	var run = clamp((sp - 2.2) / 2.0, 0.0, 1.0)
	var hip_y = hips_m.y * scl - 0.02 - 0.05 * amp - 0.02 * abs(cos(ph)) * amp - 0.04 * run
	sk.set_bone_pose_position(B.Hips, MMi * Vector3(hips_m.x, hip_y / scl, hips_m.z))
	sk.set_bone_pose_rotation(B.Hips, Quaternion(up_s, sin(ph) * 0.12 * amp * mv.x) * rq.Hips)
	var lean = 0.04 + 0.16 * amp * max(mv.x, 0.0) + 0.1 * run
	var sl = func(f): return dir_w(sin(lean * f), cos(lean * f), 0.0)
	aim_bone("Spine", sl.call(0.5)); aim_bone("Spine1", sl.call(0.8)); aim_bone("Spine2", sl.call(1.0)); aim_bone("Neck", sl.call(0.3))
	_post_rot("Spine1", cdir["Spine1"], sin(ph) * 0.12 * amp + sin(now * 1.9 + side) * 0.015)
	var bx2 = ball.x - pos.x; var by2 = ball.y - pos.y
	var lk = clamp(wrap_pi(atan2(-by2, bx2) - yaw), -1.0, 1.0) if Vector2(bx2, by2).length() > 0.3 else 0.0
	if gest == "card": lk = 0.0
	look += (lk - look) * min(1.0, dt * 6)
	_post_rot("Neck", cdir["Neck"], look * 0.2)
	_post_rot("Head", head_up_l, look * 0.75)
	# Beine
	var legs = [["LeftUpLeg", "LeftLeg", "LeftFoot"], ["RightUpLeg", "RightLeg", "RightFoot"]]
	for i in 2:
		var s = -1.0 if i == 0 else 1.0
		var phase = ph + (0.0 if s > 0 else PI)
		var st = sin(phase) * stride * amp
		var lift = max(0.0, cos(phase)) * (0.09 + 0.1 * run) * amp
		var fx = mv.x * st; var fz = s * 0.12 + mv.y * st
		var T = l2w(fx, 0.085 + lift, fz)
		ik2(legs[i][0], legs[i][1], T, dir_w(1, 0.15, s * 0.1), len.leg1, len.leg2)
		aim_bone(legs[i][2], dir_w(0.9, -0.35 + lift * 2.0, s * 0.08))
	# Arme
	var sh_y = hip_y + 0.48
	var reach = (len.arm1 + len.arm2) * 0.97
	var arms = [["LeftArm", "LeftForeArm", "LeftHand"], ["RightArm", "RightForeArm", "RightHand"]]
	var targets = []
	for i in 2:
		var s = -1.0 if i == 0 else 1.0
		var sw = -sin(ph + (0.0 if s > 0 else PI)) * (0.18 + 0.25 * run) * amp
		targets.append(l2w(0.04 + sw, hip_y - 0.04 + abs(sw) * 0.3 + 0.12 * run, s * (0.26 + 0.03 * run)))
	var g = gest
	var S0 = _bone_world("LeftArm"); var S1 = _bone_world("RightArm")
	var S = [S0, S1]
	match g:
		"warn45":
			for i in 2: targets[i] = S[i] + (U + R * (-0.12 if i == 0 else 0.12)).normalized() * reach
		"card":
			targets[1] = S1 + (U + F * 0.1).normalized() * reach
		"tf":
			targets[0] = S0 + (U - R * 0.05).normalized() * reach
			targets[1] = S1 + _hdir(gd.pt) * reach
		"ifh":
			# L-Form: ein Arm zum Ausführungsort, der andere waagrecht im 90°-Winkel auf der anderen Körperseite
			var a = _hdir(gd.pt)
			if a.dot(F) < -0.2: a = (a + F * 0.8).normalized()
			var right_first = a.dot(R) >= 0
			var b = a.cross(U).normalized()
			if (b.dot(R) >= 0) == right_first: b = -b
			if b.dot(F) < -0.1: b = (b + F * 0.5).normalized()
			targets[1 if right_first else 0] = S[1 if right_first else 0] + a * reach
			targets[0 if right_first else 1] = S[0 if right_first else 1] + b * reach
		"corner":
			var hd = _bone_world("Head")
			for i in 2: targets[i] = hd + U * 0.36 + F * 0.07 + R * (-0.035 if i == 0 else 0.035)
		"adv":
			for i in 2: targets[i] = S[i] + (F * 0.85 - U * 0.5 + R * (-0.06 if i == 0 else 0.06)).normalized() * reach
		"point":
			var dv = _hdir(gd.pt)
			if gd.get("down", false): dv = (dv - U * 0.45).normalized()
			var use = 1 if dv.dot(R) >= -0.2 else 0
			targets[use] = S[use] + dv * reach
		"nogoal":
			for i in 2: targets[i] = S[i] + (R * (-1.0 if i == 0 else 1.0) * 0.9 - U * 0.25 + F * 0.3).normalized() * reach
	if whistle_t > 0 and g != "card" and g != "warn45" and g != "corner":
		var hd2 = _bone_world("Head")
		var wi = 0 if g == "tf" or g == "point" else 1
		if g == "point": wi = 0 if targets[1].distance_to(S1) > reach * 0.8 else 1
		targets[wi] = hd2 + F * 0.1 - U * 0.1 + R * (0.02 if wi == 1 else -0.02)
	var k = min(1.0, dt * 12.0)
	for i in 2:
		if arm_s[i] == null: arm_s[i] = targets[i]
		arm_s[i] = arm_s[i].lerp(targets[i], k)
		var s = -1.0 if i == 0 else 1.0
		ik2(arms[i][0], arms[i][1], arm_s[i], dir_w(-0.4, -0.7, s * 0.6), len.arm1, len.arm2)
		var hand_dir = (arm_s[i] - _bone_world(arms[i][1])).normalized()
		aim_bone(arms[i][2], hand_dir)
	# Karte in der rechten Hand, Pfeife am Mund
	card_mi.visible = g == "card"
	if card_mi.visible:
		var hw = _bone_world("RightHand"); var fm = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("RightHandMiddle1"))).origin
		card_mi.global_transform = Transform3D(Basis.looking_at(-F, U), hw + (fm - hw).normalized() * 0.15 + F * 0.045 + U * 0.02)
	whistle_mi.visible = whistle_t > 0
	if whistle_mi.visible:
		var hd3 = _bone_world("Head")
		whistle_mi.global_transform = Transform3D(Basis.looking_at(U, F), hd3 + F * 0.11 - U * 0.075)

func _hdir(pt: Vector2) -> Vector3:
	var v = Vector3(pt.x - pos.x, 0, pt.y - pos.y)
	if v.length() < 0.05: return F
	return v.normalized()

## Hilfsschiedsrichter am Kampfgericht: sitzt, schaut aufs Spiel, notiert
func _pose_table(dt: float, now: float) -> void:
	position = Vector3(pos.x, 0, pos.y)
	yaw = -PI / 2
	F = Vector3(cos(yaw), 0, -sin(yaw)); R = Vector3(-F.z, 0, F.x)
	rotation = Vector3(0, atan2(F.x, F.z), 0)
	for n in BN:
		if rq.has(n): sk.set_bone_pose_rotation(B[n], rq[n])
	var hip_y = 0.53
	sk.set_bone_pose_position(B.Hips, MMi * Vector3(hips_m.x, hip_y / scl, hips_m.z + 0.0))
	var sl = func(f): return dir_w(sin(0.08 * f), cos(0.08 * f), 0.0)
	aim_bone("Spine", sl.call(0.5)); aim_bone("Spine1", sl.call(0.8)); aim_bone("Spine2", sl.call(1.0)); aim_bone("Neck", sl.call(0.3))
	var ball = sim.ball
	var bx2 = ball.x - pos.x; var by2 = ball.y - pos.y
	var lk = clamp(wrap_pi(atan2(-by2, bx2) - yaw), -1.1, 1.1)
	look += (lk - look) * min(1.0, dt * 3)
	_post_rot("Neck", cdir["Neck"], look * 0.25)
	_post_rot("Head", head_up_l, look * 0.7)
	var legs = [["LeftUpLeg", "LeftLeg", "LeftFoot"], ["RightUpLeg", "RightLeg", "RightFoot"]]
	for i in 2:
		var s = -1.0 if i == 0 else 1.0
		ik2(legs[i][0], legs[i][1], l2w(0.46, 0.085, s * 0.14), dir_w(1, 0.9, 0), len.leg1, len.leg2)
		aim_bone(legs[i][2], dir_w(0.9, -0.3, 0))
	var arms = [["LeftArm", "LeftForeArm", "LeftHand"], ["RightArm", "RightForeArm", "RightHand"]]
	for i in 2:
		var s = -1.0 if i == 0 else 1.0
		var wr = sin(now * 3.0) * 0.02 if i == 1 else 0.0
		var t = l2w(0.36 + wr, 0.8, s * 0.17)
		ik2(arms[i][0], arms[i][1], t, dir_w(-0.3, -0.8, s * 0.6), len.arm1, len.arm2)
		aim_bone(arms[i][2], dir_w(0.8, -0.3, -s * 0.2).normalized())
