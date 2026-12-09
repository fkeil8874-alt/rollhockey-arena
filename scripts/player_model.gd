extends Node3D
## Spielerfigur: echter Avatar (Skelett) + prozedurale Rollhockey-Bewegung (aus der Web-Version portiert).
## Laufschritt mit seitlichem Abdruck, Übersetzen in Kurven, Hockey-Stopp, Schuss-/Schlenzhaltung,
## Stochern/Fegen, Torwart-Butterfly, Jubel, Kopf schaut zum Ball. Schläger mit beiden Händen gegriffen (IK).

const AVATAR = preload("res://models/player.glb")
const Jersey = preload("res://scripts/jersey.gd")
const GS = preload("res://scripts/gear_shaders.gd")
const Avatar = preload("res://scripts/avatar.gd")
const Stick = preload("res://scripts/stick.gd")
const FINGERS = ["Index", "Middle", "Ring", "Pinky"]
const BN = ["Hips","Spine","Spine1","Spine2","Neck","Head","LeftArm","LeftForeArm","LeftHand","RightArm","RightForeArm","RightHand","LeftUpLeg","LeftLeg","LeftFoot","LeftToeBase","RightUpLeg","RightLeg","RightFoot","RightToeBase","LeftShoulder","RightShoulder"]
const CHILD = {"LeftHand": "LeftHandMiddle1", "RightHand": "RightHandMiddle1", "Spine": "Spine1", "Spine1": "Spine2", "Spine2": "Neck", "Neck": "Head",
	"LeftArm": "LeftForeArm", "LeftForeArm": "LeftHand", "RightArm": "RightForeArm", "RightForeArm": "RightHand",
	"LeftUpLeg": "LeftLeg", "LeftLeg": "LeftFoot", "LeftFoot": "LeftToeBase", "RightUpLeg": "RightLeg", "RightLeg": "RightFoot", "RightFoot": "RightToeBase", "LeftShoulder": "LeftArm", "RightShoulder": "RightArm"}

static var mats := {}
static var USE_MH := true   # neue MakeHuman-Spieler (false = alte Rocketbox-Figuren)      # Material-Cache je Team

var sim
var p                      # sim.P
var model: Node3D
var sk: Skeleton3D
var B = {}                # Knochenname -> Index
var rq = {}               # Ruhe-Rotation (lokal)
var cdir = {}             # Richtung zum Kindknochen (lokal, Ruhelage)
var hips_rest = Vector3.ZERO
var rest_hip = 1.0
var len = {}
var scl = 1.0
var skates = []
var shaft: MeshInstance3D
var blade1: MeshInstance3D
var blade2: MeshInstance3D
var tape: MeshInstance3D
var stick_mi: MeshInstance3D
var stick_lie := 0.0
var stick_top := Vector3.ZERO
var MM := Transform3D()
var MMi := Transform3D()
var up_s := Vector3.UP
var head_up_l := Vector3.UP
var head_lat_l := Vector3.RIGHT
var lat_s := Vector3.RIGHT
var hips_m := Vector3.ZERO
var hip_scale := 1.0
var hip_off := 0.05       # Hüftknochen liegt so weit über den Hüftgelenken (skaliert)
var pads = []
var trapper: Node3D
var face = []             # Meshes mit Mund-Blendshapes
# Animationszustand
var ph = 0.0
var amp = 0.0
var yaw = null
var roll = 0.0
var vhead_prev = null      # Fahrtrichtung im letzten Bild (für die echte Fliehkraft in Kurven)
var a_cent := 0.0         # Querbeschleunigung aus der tatsächlichen Bahn (m/s², + = nach rechts)
var stop = 0.0
var stop_side = 1.0
var swing = 0.0
var shot_w := 0.0          # Gewicht der Schussbewegung (0 = normale Haltung, 1 = Schusskurve)
var shot_ph := 0.0         # Phase: 0 Grundhaltung -> 1 Ausholen oben -> 2 Treffpunkt -> 3 Ende Durchschwung
var shot_type := "slap"
var last_ds := 0
var ball_imp = null         # Ballposition (Körperraum) beim Treffen, für den Abschwung
var swing_type = "wrist"
var swing_side = 1.0
var last_swing = 0
var bf = 0.0
var glide_k := 0.0
var cloth := []
var cl_v := Vector3.ZERO
var cl_a := Vector3.ZERO
var half_p := 0.0
var pant := 0.0          # Torwart: Pantalla (Vorzeichen = Seite, Betrag = wie weit unten)
var fs = null
var hip_s = null
var lean_s = 0.0
var twist_s := 0.0
var prev_yaw := 0.0
var yaw_rate_s := 0.0     # geglättete Drehrate (rad/s) für die Kopf-vor-Rumpf-vor-Becken-Reihenfolge
var tw_pel := 0.0         # Schuss-Kette: Becken folgt dem Ziel am schnellsten ...
var tw_ch := 0.0          # ... der Brustkorb folgt dem Becken (von innen nach außen)
var chest_s := 0.0        # geglättete Brustdrehung relativ zum Becken
var cel = 0.0
var look = 0.0
var skv = null
var mo = 0.0
var ms = 0.0
var start_k = 0.0
var feint_t := 0.0          # Körpertäuschung (mit/ohne Ball): erst Gewicht zur Täuschseite, dann weg
var feint_side := 1.0
var last_lat := 0.0
var def_k := 0.0
var back_k := 0.0         # rückwärts fahren (Verteidiger vor dem Angreifer)
var cont_k := 0.0         # Abwehr mit Körperkontakt: freie Hand am Rücken/an der Hüfte des Ballführers
var cont_hp := Vector3.ZERO
var mark_k := 0.0         # Abwehr ohne Ball: Schläger einhändig flach in der Passlinie
var skvel = null          # Geschwindigkeit der Schläger-Feder (zweite Ordnung: schwingt leicht über und pendelt zurück)
var free_p = null; var free_v := Vector3.ZERO     # Feder für den freien Arm
var st_off = [0.0, 0.0, 0.0, 0.0, 0.0]   # geglättete Verschiebung (oben x,y,z / Kelle x,z) für bequeme Griffe
var st_sol = [0.0, 0.0, 0.0, 0.0, 0.0]
var reach_lean := 0.0      # zusätzliche Rumpfbeuge, damit die Hände den Schläger bequem erreichen
var rel_k := 0.0           # untere Hand losgelassen (aufrecht, Schaft außer bequemer Reichweite)
var low_s := 0.3           # geglättete Griffstelle der unteren Hand am Schaft
var one_k := 0.0           # weicher Übergang einhändig <-> beidhändig (vorher sprang die Hand in einem Bild)
var shield_k := 0.0       # Ballschutz: Gegner dicht am Ballführer -> breit, tief, Rumpf vor
var rec_k := 0.0          # Annahme: Schläger senkrecht zum Ball
var give_t := 0.0         # Annahme: kleines Nachgeben nach dem Ballkontakt
var had_ball := false
var relax := 0.0            # 1 = locker/aufrecht gleiten (ohne Ball, wenig Einsatz)            # Abwehrhaltung gegen den Ballführer
const TOE_SIGN := 1.0       # Vorzeichen der V-Stellung (falls die Füße nach innen zeigen: -1)
var F = Vector3.RIGHT
var R = Vector3.BACK
const U := Vector3.UP

func setup(s, pl) -> void:
	sim = s; p = pl

func _ready() -> void:
	var T = sim.team(p.team)
	var M = _team_mats(p.team, T)
	var c1 = _real(Color(T.c1)); var c2 = _real(Color(T.c2))
	var kk = float((p.num * 13 + p.team * 7) % 7) / 6.0
	var skin = Vector3(1.0, 0.97, 0.95).lerp(Vector3(0.9, 0.84, 0.8), kk * 0.6)
	var colors = {"jersey": c1.darkened(0.2) if p.is_goalie else c1, "shorts": Color("#14161c"), "socks": c1, "glove": c1.lightened(0.1) if p.is_goalie else c1.darkened(0.4), "skin": skin,
		"wheel": Color("#1b1c1f")}      # schwarze Rollen mit hellen Felgen wie beim Vorbild (Azemad Umbra/Eclipse)
	var variant = (p.num * 7 + p.team * 5 + p.name.length())
	var av = Avatar.create_mh(self, variant, colors, p.is_goalie) if USE_MH else Avatar.create(self, variant % 2, colors)
	model = av.model; sk = av.sk; MM = av.M; MMi = MM.affine_inverse()
	cloth = av.get("cloth", [])
	for c in cloth: c[1].set_shader_parameter("phase", float(p.num) * 1.7)
	up_s = (MMi.basis * Vector3.UP).normalized()
	for n in BN:
		var i = sk.find_bone(n)
		B[n] = i
		rq[n] = sk.get_bone_rest(i).basis.get_rotation_quaternion()
	for k in CHILD:
		cdir[k] = sk.get_bone_rest(sk.find_bone(CHILD[k])).origin.normalized()
	hips_rest = sk.get_bone_rest(B.Hips).origin
	hips_m = MM * sk.get_bone_global_rest(B.Hips).origin
	rest_hip = hips_m.y
	var hb = sk.get_bone_global_rest(B.Head).basis.orthonormalized().inverse()
	head_up_l = (hb * up_s).normalized()
	head_lat_l = (hb * (MMi.basis * Vector3.RIGHT)).normalized()
	lat_s = (MMi.basis * Vector3.RIGHT).normalized()
	len = {"leg1": _rest_dist("LeftUpLeg", "LeftLeg"), "leg2": _rest_dist("LeftLeg", "LeftFoot"), "arm1": _rest_dist("LeftArm", "LeftForeArm"), "arm2": _rest_dist("LeftForeArm", "LeftHand")}
	_init_hands()
	_init_feet()
	# Realistische Körpergrößen: die MakeHuman-Varianten sind 1,80–2,10 m groß. Rollhockeyspieler ~1,72–1,86 m,
	# Torwart ~1,80 m (ohne Rollschuhe). Scheitel ≈ Kopfknochen + 0,19 m.
	var head_y = (MM * sk.get_bone_global_rest(B.Head).origin).y
	var tall = 1.80 if p.is_goalie else 1.72 + 0.14 * float((p.num * 37 + p.team * 11) % 9) / 8.0
	scl = tall / (head_y + 0.19)
	model.scale = Vector3.ONE * scl
	for k in len: len[k] *= scl
	hip_scale = clamp((hips_m.y * scl + 0.09) / 1.02, 0.9, 1.3)
	hip_off = (hips_m.y - (MM * sk.get_bone_global_rest(sk.find_bone("LeftUpLeg")).origin).y) * scl
	_build_gear(T, M)
	ph = randf() * 6.0

func _rest_dist(a: String, b: String) -> float:
	return sk.get_bone_global_rest(sk.find_bone(a)).origin.distance_to(sk.get_bone_global_rest(sk.find_bone(b)).origin)

static func _std(c, rough := 0.6, metal := 0.0) -> StandardMaterial3D:
	var m = StandardMaterial3D.new()
	m.albedo_color = Color(c); m.roughness = rough; m.metallic = metal
	return m

func _team_mats(t: int, T) -> Dictionary:
	var key = T.id + str(t)
	if mats.has(key): return mats[key]
	var c1 = _real(Color(T.c1)); var c2 = _real(Color(T.c2))
	var M = {
		"jersey": _fabric(c1, 0.78), "gk_jersey": _fabric(c1.darkened(0.08), 0.8), "shorts": _fabric(Color("#16191f"), 0.85),
		"socks": _fabric(c1, 0.9, 0.5), "stripe": _fabric(c2, 0.9, 0.5),
		"boot": _std("#18191c", 0.38), "boot_trim": _std("#3a3d44", 0.5), "plate": _std("#a9b0ba", 0.28, 0.85),
		"wheel": _std(Color("#f2d16b") if T.c2 == "#ffffff" else c2, 0.42), "stopper": _std("#9b1c1c", 0.75),
		"knee": _fabric(Color("#202329"), 0.7, 0.6), "glove": _fabric(c1.darkened(0.1), 0.6, 0.7), "glove_c": _fabric(c1.darkened(0.35), 0.6, 0.7),
		"helmet": _std(c1, 0.22), "pad": _fabric(Color("#eef1f4"), 0.6, 0.6), "stick": _std("#262a33", 0.32), "blade": _std("#121212", 0.5),
		"collar": _fabric(c2, 0.8), "cage": _std("#9ca3af", 0.35, 0.8),
	}
	M.hair = []
	for hc in ["#1b1410", "#2b1d14", "#4a3121", "#6b4a2c", "#a07a4e", "#121212"]: M.hair.append(_hair(Color(hc)))
	mats[key] = M
	return M

## Trikotfarben wie echter Stoff: etwas weniger knallig
static func _real(c: Color) -> Color:
	var g = c.get_luminance()
	return c.lerp(Color(g, g, g), 0.12).darkened(0.06)

static var _fabric_nm = null
static var _hair_tex = null

## Stoff: feine Webstruktur als Normal-Map, matter Glanz am Rand (Sheen über Rim)
static func _fabric(c: Color, rough := 0.8, bump := 0.35) -> StandardMaterial3D:
	if _fabric_nm == null:
		var n := FastNoiseLite.new(); n.noise_type = FastNoiseLite.TYPE_CELLULAR; n.frequency = 0.18
		var tx := NoiseTexture2D.new(); tx.width = 256; tx.height = 256; tx.seamless = true; tx.as_normal_map = true; tx.bump_strength = 3.0; tx.noise = n
		_fabric_nm = tx
	var m := StandardMaterial3D.new()
	m.albedo_color = c; m.roughness = rough
	m.normal_enabled = true; m.normal_texture = _fabric_nm; m.normal_scale = bump
	m.uv1_triplanar = true; m.uv1_scale = Vector3(18, 18, 18)
	m.rim_enabled = true; m.rim = 0.25; m.rim_tint = 0.6
	return m

static func _hair(c: Color) -> StandardMaterial3D:
	if _hair_tex == null:
		var n := FastNoiseLite.new(); n.noise_type = FastNoiseLite.TYPE_PERLIN; n.frequency = 0.9
		var tx := NoiseTexture2D.new(); tx.width = 64; tx.height = 512; tx.seamless = true; tx.as_normal_map = true; tx.bump_strength = 6.0; tx.noise = n
		_hair_tex = tx
	var m := StandardMaterial3D.new()
	m.albedo_color = c; m.roughness = 0.62
	m.normal_enabled = true; m.normal_texture = _hair_tex; m.normal_scale = 0.8
	m.uv1_scale = Vector3(6, 1, 1)
	m.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX; m.metallic_specular = 0.6
	m.anisotropy_enabled = true; m.anisotropy = 0.6
	return m

# ---------- Ausrüstung ----------
func _mesh(kind: String, mat: Material, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m: Mesh
	match kind:
		"box": m = BoxMesh.new(); m.size = Vector3.ONE
		"sph": m = SphereMesh.new(); m.radius = 1.0; m.height = 2.0; m.radial_segments = 20; m.rings = 10
		"half": m = SphereMesh.new(); m.radius = 1.0; m.height = 1.0; m.is_hemisphere = true; m.radial_segments = 24; m.rings = 8
		"cyl": m = CylinderMesh.new(); m.top_radius = 1.0; m.bottom_radius = 1.0; m.height = 1.0; m.radial_segments = 14
		"cap": m = CapsuleMesh.new(); m.radius = 0.5; m.height = 2.0; m.radial_segments = 16; m.rings = 6
	mi.mesh = m
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

## Kegelstumpf (oben/unten unterschiedlich dick), echte Maße in Metern
func _cone(mat: Material, parent: Node3D, r_top: float, r_bot: float, h: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := CylinderMesh.new(); m.top_radius = r_top; m.bottom_radius = r_bot; m.height = h; m.radial_segments = 16
	mi.mesh = m; mi.material_override = mat; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

## Kapsel mit echten Maßen (Radius, Gesamtlänge)
func _capsule(mat: Material, parent: Node3D, r: float, h: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := CapsuleMesh.new(); m.radius = r; m.height = max(h, 2 * r + 0.001); m.radial_segments = 16; m.rings = 6
	mi.mesh = m; mi.material_override = mat; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func _att(bone: String, pos: Vector3) -> Node3D:
	var ba := BoneAttachment3D.new()
	ba.bone_name = bone
	sk.add_child(ba)
	var g := Node3D.new()
	g.position = pos
	ba.add_child(g)
	return g

## Anhängen an einen Knochen mit Versatz/Drehung im Modell-Raum (Y oben, Z vorn) – unabhängig von den Knochenachsen
func _att_m(bone: String, off: Vector3, rot := Basis()) -> Node3D:
	var ba := BoneAttachment3D.new()
	ba.bone_name = bone
	sk.add_child(ba)
	var g := Node3D.new()
	ba.add_child(g)
	var bm: Transform3D = MM * sk.get_bone_global_rest(sk.find_bone(bone))
	g.transform = bm.affine_inverse() * Transform3D(rot, bm.origin + off)
	return g

## Materialien eines importierten Modells nach Namen umfärben (z. B. "TEAM" -> Vereinsfarbe)
func _recolor(root: Node, cols: Dictionary) -> void:
	for c in root.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for si in mi.mesh.get_surface_count():
			var m: Material = mi.mesh.surface_get_material(si)
			if m == null: continue
			var nm := m.resource_name
			if nm == "MOBILE":
				var tc: Color = cols.get("TEAM", Color.WHITE); var wc: Color = cols.get("WHEEL", Color("#f2d16b"))
				var key2 = "M" + tc.to_html() + wc.to_html()
				if not _gear_mats.has(key2):
					if _mob_shader == null:
						_mob_shader = Shader.new(); _mob_shader.code = MOBILE_SHADER
					var sm := ShaderMaterial.new(); sm.shader = _mob_shader
					sm.set_shader_parameter("team", tc); sm.set_shader_parameter("wheel", wc)
					_gear_mats[key2] = sm
				mi.set_surface_override_material(si, _gear_mats[key2])
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				continue
			for k in cols:
				if nm.begins_with(k):
					var key = nm + Color(cols[k]).to_html()
					if not _gear_mats.has(key):
						var d: StandardMaterial3D = m.duplicate()
						d.albedo_color = Color(cols[k])
						_gear_mats[key] = d
					mi.set_surface_override_material(si, _gear_mats[key])

func _build_gear(T, M) -> void:
	if p.is_goalie:
		var hg := _att_m("Head", Vector3(0, 0.1, -0.005))
		var helm: Node3D = gear("goalie_helmet"); hg.add_child(helm)
		_recolor(helm, {"TEAM": Color(T.c1)})
	# Rückennummer + Name, Brustnummer
	var sg := _att_m("Spine2", Vector3(0, -0.06, -0.125), Basis(Vector3.UP, PI))
	var num := Label3D.new()
	num.text = str(p.num); num.font_size = 150; num.pixel_size = 0.0011; num.outline_size = 12
	num.modulate = Color(T.c2); num.outline_modulate = Color(T.c1).darkened(0.35); num.double_sided = false; num.shaded = true
	sg.add_child(num)
	var nm := Label3D.new()
	nm.text = p.name.get_slice(" ", p.name.get_slice_count(" ") - 1).to_upper(); nm.font_size = 44; nm.pixel_size = 0.0011; nm.outline_size = 6
	nm.modulate = Color(T.c2); nm.outline_modulate = Color(T.c1).darkened(0.35); nm.position.y = 0.115; nm.shaded = true; nm.double_sided = false
	sg.add_child(nm)
	var fg := _att_m("Spine2", Vector3(-0.07, 0.02, 0.135))
	var n2 := Label3D.new()
	n2.text = str(p.num); n2.font_size = 60; n2.pixel_size = 0.0011; n2.modulate = Color(T.c2); n2.outline_size = 5; n2.outline_modulate = Color(T.c1).darkened(0.35); n2.shaded = true; n2.double_sided = false
	fg.add_child(n2)
	# Rollschuhe: Blender-Modell (Lederschuh mit Schnürung und Polsterkragen, Alu-Platte, 2 Achsen, 4 Rollen, Stopper) – lokal +Z = vorn
	var wheel_col: Color = Color("#f2d16b") if T.c2 == "#ffffff" else Color(T.c2)
	for i in (0 if USE_MH else 2):          # MakeHuman-Figuren tragen die Rollschuhe als Teil des Modells
		var g: Node3D = gear("skate"); add_child(g)
		_recolor(g, {"TEAM": Color(T.c1), "WHEEL": wheel_col, "CUSHION": Color(T.c1).lightened(0.1)})
		skates.append(g)
	if not p.is_goalie and USE_MH:
		# Stutzen-Abschluss: hängt am Unterschenkel und reicht in den Schuh hinein. Vorher endete der Stutzen über dem
		# Schaft, und zwischen Bein und Rollschuh war ein dünner Knöchel bzw. ein Spalt zu sehen.
		for side in ["Left", "Right"]:
			var kn_r: Vector3 = (MM * sk.get_bone_global_rest(sk.find_bone(side + "Leg"))).origin
			var an_r: Vector3 = (MM * sk.get_bone_global_rest(sk.find_bone(side + "Foot"))).origin
			var ax = (kn_r - an_r).normalized()
			var yb = ax; var xb = yb.cross(Vector3.FORWARD).normalized(); var zb = xb.cross(yb).normalized()
			var cuff := _att_m(side + "Leg", an_r + ax * 0.055 - kn_r, Basis(xb, yb, zb))
			var ws: float = cuff.global_transform.basis.get_scale().x
			var cm := CylinderMesh.new(); cm.top_radius = 0.039 / ws; cm.bottom_radius = 0.047 / ws; cm.height = 0.16 / ws; cm.radial_segments = 14; cm.rings = 1
			var mi := MeshInstance3D.new(); mi.mesh = cm
			var mat := StandardMaterial3D.new(); mat.albedo_color = Color(T.c1); mat.roughness = 0.85
			mi.material_override = mat; cuff.add_child(mi)
	if not p.is_goalie and not USE_MH:
		for side in ["Left", "Right"]:
			var kg := _att_m(side + "Leg", Vector3(0, -0.01, 0.06))
			var kp: Node3D = gear("kneepad"); kg.add_child(kp)
			_recolor(kp, {"TEAM": Color(T.c1)})
	if p.is_goalie:
		pads = []
		for i in 2:
			var pd: Node3D = gear("goalie_pad"); add_child(pd)
			_recolor(pd, {"TEAM": Color(T.c1)})
			pads.append(pd)
		# Rollhockey-Torwarthandschuhe: flache Polsterplatte auf dem Handrücken, an beiden Händen
		for side in ["Left", "Right"]: _att_gkglove(side, Color(T.c1))
		if not USE_MH:      # MakeHuman-Torwart trägt Rollhockey-Torwarthandschuhe als Teil der Figur (kein Eishockey-Blocker)
			trapper = gear("goalie_blocker"); add_child(trapper)
			_recolor(trapper, {"TEAM": Color(T.c1)})
	# Handschuh-Stulpen am Handgelenk (Feldspieler und Torwart-Stockhand), Achse entlang des Unterarms
	for side in ["Left", "Right"]:
		if p.is_goalie and side == "Left": continue
		if USE_MH: continue        # MakeHuman-Figuren tragen die Handschuhe als Teil des Modells
		var hb := sk.find_bone(side + "Hand"); var fb := sk.find_bone(side + "ForeArm")
		var hpos: Vector3 = MM * sk.get_bone_global_rest(hb).origin
		var epos: Vector3 = MM * sk.get_bone_global_rest(fb).origin
		var zax := -(epos - hpos).normalized()
		var xax := Vector3.UP.cross(zax)
		if xax.length() < 0.1: xax = Vector3.FORWARD.cross(zax)
		xax = xax.normalized(); var yax := zax.cross(xax)
		var cg := _att_m(side + "ForeArm", hpos - epos, Basis(xax, yax, zax))
		var cf: Node3D = gear("glove_cuff"); cg.add_child(cf)
		var gcol: Color = Color(T.c1).darkened(0.35) if not p.is_goalie else Color(T.c1)
		_recolor(cf, {"TEAM": gcol})
		_build_glove(side, gcol)
	stick_mi = MeshInstance3D.new()
	stick_mi.mesh = Stick.mesh(Color(T.c1), p.is_goalie)
	stick_lie = Stick.lie(p.is_goalie); stick_top = Stick.top_local(p.is_goalie)
	stick_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(stick_mi)

## ---------- Füße / Rollschuhe ----------
## Der Rollschuh ist fest mit dem Fußknochen verbunden. Statt den Fuß nur grob "zu zielen" (dann erbt er die Schräglage
## des Unterschenkels und der Schuh kippt), wird die komplette Fußausrichtung gesetzt: Sohle waagerecht, Richtung = Laufrichtung
## + leichte V-Stellung, Kante nur beim Abdruck/in Kurven. Grundlage: Trainerunterlagen (Schulter-Knie-Zehe auf einer Linie).
const PANT_YAW := 0.9            # Becken-Drehung bei der Pantalla (Vorzeichen per Testbild geprüft)
const PANT_FOOT_ROLL := 1.35     # Rollschuh kippt auf die Seite, Sohle zeigt von der Wand weg
const GAME_FOOT_PITCH := 0.6025          # atan2(0.55, 0.8): so wurde der Rollschuh in build_human.py ausgerichtet
var foot_level := []                     # je Fuß: Modell-Raum-Basis, bei der der Rollschuh flach steht und nach +Z zeigt
var foot_parent := []

func _init_feet() -> void:
	foot_level = []; foot_parent = []
	for side in ["Left", "Right"]:
		var fb := sk.find_bone(side + "Foot"); var tb := sk.find_bone(side + "ToeBase")
		var Bm: Basis = (MM.basis * sk.get_bone_global_rest(fb).basis).orthonormalized()
		var d: Vector3 = MM * sk.get_bone_global_rest(tb).origin - MM * sk.get_bone_global_rest(fb).origin
		var dh := Vector3(d.x, 0, d.z).normalized()
		var rest_pitch := atan2(-d.y, Vector2(d.x, d.z).length())
		var a := Vector3.UP.cross(dh).normalized()
		var L0 := Basis(a, GAME_FOOT_PITCH - rest_pitch) * Bm          # Fuß so geneigt wie im Spiel -> Schuh flach
		L0 = Basis(Vector3.UP, -atan2(dh.x, dh.z)) * L0                 # Ruhe-Fußrichtung herausrechnen -> zeigt nach +Z
		foot_level.append(L0.orthonormalized())
		foot_parent.append(sk.get_bone_parent(fb))

## heading: Drehung um die Hochachse (Modell-Raum, + = nach links), pitch: Spitze runter (+), roll: Kippen nach außen (+ = links)
func _set_foot(i: int, heading: float, pitch: float, roll_: float) -> void:
	var fb: int = B["LeftFoot" if i == 0 else "RightFoot"]
	var fw := Vector3(sin(heading), 0, cos(heading))
	var lat := Vector3.UP.cross(fw).normalized()
	var D: Basis = Basis(fw, roll_) * Basis(lat, pitch) * Basis(Vector3.UP, heading) * foot_level[i]
	var Ds: Basis = (MMi.basis * D).orthonormalized()
	var pg: Basis = sk.get_bone_global_pose(foot_parent[i]).basis.orthonormalized()
	sk.set_bone_pose_rotation(fb, (pg.inverse() * Ds).get_rotation_quaternion())

## Handschuh: Polster auf dem Handrücken und auf jedem Fingerglied (bewegen sich mit den Fingerknochen)
func _rest_m(bone: String) -> Vector3:
	return MM * sk.get_bone_global_rest(sk.find_bone(bone)).origin

func _att_gkglove(side: String, col: Color) -> void:
	if sk.find_bone(side + "HandMiddle1") < 0: return
	var hp := _rest_m(side + "Hand")
	var i1 := _rest_m(side + "HandIndex1"); var p1 := _rest_m(side + "HandPinky1"); var m1 := _rest_m(side + "HandMiddle1")
	var zf := (m1 - hp).normalized()
	var xs := (p1 - i1); xs = (xs - zf * xs.dot(zf)).normalized()
	var t := _rest_m(side + "HandThumb2") - (i1 + p1) * 0.5
	t = t - zf * t.dot(zf) - xs * t.dot(xs)
	var yb := -t.normalized()
	xs = yb.cross(zf).normalized()
	var g := _att_m(side + "Hand", zf * -0.01, Basis(xs, yb, zf))
	var gl: Node3D = gear("goalie_glove"); g.add_child(gl)
	_recolor(gl, {"TEAM": col})

func _build_glove(side: String, col: Color) -> void:
	if sk.find_bone(side + "HandMiddle1") < 0: return
	var hp := _rest_m(side + "Hand")
	var i1 := _rest_m(side + "HandIndex1"); var p1 := _rest_m(side + "HandPinky1"); var m1 := _rest_m(side + "HandMiddle1")
	var zf := (m1 - hp).normalized()                         # Richtung Finger
	var xs := (p1 - i1); xs = (xs - zf * xs.dot(zf)).normalized()  # quer über die Knöchel
	var t := _rest_m(side + "HandThumb2") - (i1 + p1) * 0.5
	t = t - zf * t.dot(zf) - xs * t.dot(xs)
	var yb := -t.normalized()                                 # Handrücken (weg vom Daumen/der Handfläche)
	if t.length() < 0.002: yb = zf.cross(xs).normalized()
	xs = yb.cross(zf).normalized()
	var bk := _att_m(side + "Hand", (m1 - hp) * 0.08 + yb * 0.012, Basis(xs, yb, zf))
	var gb: Node3D = gear("glove_back"); bk.add_child(gb)
	_recolor(gb, {"TEAM": col})
	if mobile_gear: return                                    # Handy: Fingerpolster sparen (viele kleine Objekte)
	for f in ["Index", "Middle", "Ring", "Pinky", "Thumb"]:
		for k in [1, 2, 3]:
			var bn: String = side + "Hand" + f + str(k)
			if sk.find_bone(bn) < 0: continue
			var a := _rest_m(bn)
			var b: Vector3
			if k < 3: b = _rest_m(side + "Hand" + f + str(k + 1))
			else: b = a + (a - _rest_m(side + "Hand" + f + str(k - 1))) * 0.8
			var z := (b - a); var l := z.length(); z = z / max(l, 0.001)
			var y := yb - z * yb.dot(z); if y.length() < 0.05: y = xs.cross(z)
			y = y.normalized(); var x := y.cross(z).normalized()
			var sc := Vector3(1.0 if f != "Thumb" else 1.1, 1.0, l / 0.03 * 1.05)
			var fn := _att_m(bn, z * -0.002, Basis(x * sc.x, y * sc.y, z * sc.z))
			var fp: Node3D = gear("glove_finger"); fn.add_child(fp)
			_recolor(fp, {"TEAM": col})

# ---------- Mathe-Helfer ----------
## Web-Koordinaten (x vorn, y oben, z rechts) -> lokale Godot-Koordinaten dieses Nodes (+Z vorn, -X rechts)
const SKATE_SCN = preload("res://models/gear/skate.glb")
const KNEE_SCN = preload("res://models/gear/kneepad.glb")
const PAD_SCN = preload("res://models/gear/goalie_pad.glb")
const HELMET_SCN = preload("res://models/gear/goalie_helmet.glb")
const BLOCKER_SCN = preload("res://models/gear/goalie_blocker.glb")
const CUFF_SCN = preload("res://models/gear/glove_cuff.glb")
const GBACK_SCN = preload("res://models/gear/glove_back.glb")
const GFINGER_SCN = preload("res://models/gear/glove_finger.glb")
const GKGLOVE_SCN = preload("res://models/gear/goalie_glove.glb")
## Handy-Stufe: leichte Modelle (ein Material, Eckfarben; Magenta = Vereinsfarbe, Cyan = Rollenfarbe)
const MOBILE_SCN = {
	"skate": preload("res://models/gear/skate_m.glb"), "kneepad": preload("res://models/gear/kneepad_m.glb"),
	"goalie_pad": preload("res://models/gear/goalie_pad_m.glb"), "goalie_helmet": preload("res://models/gear/goalie_helmet_m.glb"),
	"goalie_blocker": preload("res://models/gear/goalie_blocker_m.glb"), "glove_cuff": preload("res://models/gear/glove_cuff_m.glb"),
	"glove_back": preload("res://models/gear/glove_back_m.glb"), "glove_finger": preload("res://models/gear/glove_finger_m.glb"),
	"goalie_glove": preload("res://models/gear/goalie_glove_m.glb")}
const MOBILE_SHADER = """
shader_type spatial;
uniform vec3 team : source_color = vec3(1.0);
uniform vec3 wheel : source_color = vec3(1.0, 0.85, 0.4);
varying vec3 vc;
void vertex() { vc = COLOR.rgb; }
void fragment() {
	vec3 c = vc;
	if (c.r > 0.9 && c.g < 0.1 && c.b > 0.9) c = team;
	else if (c.r < 0.1 && c.g > 0.9 && c.b > 0.9) c = wheel;
	ALBEDO = c; ROUGHNESS = 0.55; SPECULAR = 0.4;
}
"""
static var mobile_gear := false
static var _mob_shader: Shader = null

static func gear(name: String) -> Node3D:
	if mobile_gear: return MOBILE_SCN[name].instantiate()
	match name:
		"skate": return SKATE_SCN.instantiate()
		"kneepad": return KNEE_SCN.instantiate()
		"goalie_pad": return PAD_SCN.instantiate()
		"goalie_helmet": return HELMET_SCN.instantiate()
		"goalie_blocker": return BLOCKER_SCN.instantiate()
		"glove_back": return GBACK_SCN.instantiate()
		"goalie_glove": return GKGLOVE_SCN.instantiate()
		"glove_finger": return GFINGER_SCN.instantiate()
	return CUFF_SCN.instantiate()
static var _gear_mats := {}

static func w2l(x: float, y: float, z: float) -> Vector3: return Vector3(-z, y, x)
# Schläger-Rahmen wie in der Pose: Ferse, Schaftrichtung, Schlägerende (Web-Koordinaten)
func _stick_tt(tx: float, ty: float, tz: float, bx: float, by: float, bz: float) -> Array:
	var hx = bx - tx; var hz = bz - tz; var hl = max(sqrt(hx * hx + hz * hz), 0.001); hx /= hl; hz /= hl
	var heel = Vector3(bx - hx * 0.06, by, bz - hz * 0.06)
	var sdir = (Vector3(tx, ty, tz) - heel).normalized()
	var hd = Vector3(hx, 0, hz)
	var hperp = hd - sdir * hd.dot(sdir)
	hperp = hperp.normalized() if hperp.length() > 0.01 else Vector3(1, 0, 0)
	var e1 = sdir * cos(stick_lie) + hperp * sin(stick_lie)
	var e2 = sdir * sin(stick_lie) - hperp * cos(stick_lie)
	return [heel + e1 * stick_top.x + e2 * stick_top.y, sdir]

# Kosten einer Schlägerlage: Griffabstand jeder Hand zu ihrer Schulter außerhalb 0,30–0,40 m, Ende über Schulterhöhe,
# und wie weit verschoben wurde (Kelle verschieben ist teuer, sie soll beim Ball bleiben)
func _stick_cost(o: Array, base: Array, shT: Vector3, shL: Vector3, wl: float) -> float:
	var r = _stick_tt(base[0] + o[0], base[1] + o[1], base[2] + o[2], base[3] + o[3], base[4], base[5] + o[4])
	var TT: Vector3 = r[0]; var sd: Vector3 = r[1]
	var c = 0.0
	var dT = (TT - sd * 0.04 - shT).length()
	# Griff ~8 cm vor dem Handgelenk (Handfläche am Schaft) -> Griffabstand 0,30–0,40 m heißt Ellbogen ~90–140°
	c += pow(max(0.0, dT - 0.42), 2) * 60.0 + pow(max(0.0, 0.30 - dT), 2) * 60.0
	if wl > 0.0:
		# untere Hand: beste Stelle am Schaft zwischen 0,22 und 0,55 m unter dem Ende
		var a = TT - sd * 0.22; var b = TT - sd * 0.55; var ab = b - a
		var t = clamp((shL - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var dL = (a + ab * t - shL).length()
		c += wl * (pow(max(0.0, dL - 0.40), 2) * 60.0 + pow(max(0.0, 0.30 - dL), 2) * 60.0)
	c += pow(max(0.0, TT.y - (shT.y - 0.12)), 2) * 40.0
	# Schaft nicht steiler als ~55° (sonst hält der Spieler den Schläger wie einen Besenstiel)
	c += pow(max(0.0, asin(clamp(sd.y, -1.0, 1.0)) - 0.96), 2) * 40.0
	# Kelle bleibt vor dem Körper: zum Körper heranziehen kostet mehr als nach vorn schieben
	c += 0.4 * (o[0] * o[0] + o[1] * o[1] + o[2] * o[2]) + (8.0 if o[3] < 0.0 else 2.5) * o[3] * o[3] + 2.5 * o[4] * o[4]
	return c

func _stick_comfort(tx: float, ty: float, tz: float, bx: float, by: float, bz: float, h: float, dt: float) -> Array:
	var top_arm = "LeftArm" if int(h) == 1 else "RightArm"; var low_arm = "RightArm" if int(h) == 1 else "LeftArm"
	var a = to_local(_bone_world(top_arm)); var b = to_local(_bone_world(low_arm))
	var shT = Vector3(a.z, a.y, -a.x); var shL = Vector3(b.z, b.y, -b.x)
	var base = [tx, ty, tz, bx, by, bz]; var wl = 1.0 - one_k
	var o = st_sol.duplicate()
	# Rechenzeit sparen: jeder Spieler sucht nur jedes zweite Bild (versetzt), sonst gilt die letzte Lösung
	if (Engine.get_process_frames() + get_instance_id()) % 2 == 0 or p == sim.controlled:
		var c0 = _stick_cost(o, base, shT, shL, wl)
		var lim = [0.4, 0.4, 0.4, 0.5, 0.35]
		# ab der Lösung des letzten Bildes reichen kleine Schritte; die große Stufe nur, wenn die Lage schlecht ist
		var steps = [0.1, 0.04, 0.02] if c0 > 0.3 else [0.04, 0.015]
		for step in steps:
			for k in 5:
				var keep = o[k]
				for sg in [-1.0, 1.0]:
					o[k] = clamp(keep + sg * step, -lim[k], lim[k])
					var c2 = _stick_cost(o, base, shT, shL, wl)
					if c2 < c0: c0 = c2; keep = o[k]
				o[k] = keep
	st_sol = o
	# untere Hand kommt bei aufrechtem Stand gar nicht bequem an den Schaft -> loslassen, Arm hängt locker (rel_k)
	var r_ = _stick_tt(tx + o[0], ty + o[1], tz + o[2], bx + o[3], by, bz + o[4])
	var pa = r_[0] - r_[1] * 0.22; var pb = r_[0] - r_[1] * 0.55; var pab = pb - pa
	var dmin = (pa + pab * clamp((shL - pa).dot(pab) / pab.length_squared(), 0.0, 1.0) - shL).length()
	var rel_t = clamp((dmin - 0.47) / 0.08, 0.0, 1.0)
	rel_k += (rel_t - rel_k) * min(1.0, dt * 6.0)
	# Kopplung Hand -> Rumpf: Reicht die obere (oder die greifende untere) Hand nicht bequem an den Schläger, beugt
	# sich der Oberkörper im nächsten Bild etwas weiter vor, statt den Arm durchzustrecken
	var dT_ = (r_[0] - r_[1] * 0.04 - shT).length()
	var ex = max(0.0, dT_ - 0.42) + max(0.0, dmin - 0.42) * wl * (1.0 - rel_k)
	reach_lean += (clamp(ex * 2.5, 0.0, 0.28) - reach_lean) * min(1.0, dt * 4.0)
	for k in 5: st_off[k] += (o[k] - st_off[k]) * min(1.0, dt * 12.0)
	return st_off

# ---- Schuss-Zeitkurven aus der Videoanalyse (Zeitlupe Rollhockey-Schlagschuss 200–800 fps, Gaby Cairo „Remates“,
# „Escup o tiro de muñeca“). Je Schlüsselbild: Phase, Kelle x/y/z, Schlägerende-Ziel relativ zur Schulter x/y/z,
# (Schlägerende so, dass es eine Schlägerlänge ~1 m von der Kelle liegt), Rumpfbeuge (+), Rumpfdrehung (+ = weg vom Ziel), Gewicht vor/zur Seite, Hüfte tiefer (-), hinteres Bein hoch.
# z positiv = Schlägerseite. Phase 0 Grundhaltung, 1 höchster Punkt beim Ausholen, 2 Treffpunkt, 3 Ende.
const SHOT_KEYS = {
	"slap": [
		[0.00, 0.80, 0.02, 0.20, -0.20, -0.15, 0.05, 0.15, 0.00, 0.00, 0.00, -0.02, 0.00],
		[0.45, -0.45, 0.80, 0.85, -0.15, -0.15, 0.30, 0.25, 0.35, -0.06, 0.06, -0.04, 0.00],
		[1.00, -0.10, 1.93, 0.60, -0.10, 0.05, 0.35, 0.32, 0.55, -0.10, 0.10, -0.05, 0.00],
		[1.50, -0.05, 0.45, 0.95, -0.05, -0.20, 0.25, 0.55, 0.30, -0.02, 0.04, -0.08, 0.00],
		[2.00, 0.90, 0.02, 0.15, -0.10, -0.20, 0.00, 0.72, 0.00, 0.12, -0.05, -0.11, 0.05],
		[2.30, 0.85, 1.80, -0.80, 0.10, 0.05, -0.25, 0.35, -0.45, 0.16, -0.08, -0.07, 0.35],
		[2.65, 0.35, 2.03, -0.82, 0.00, 0.15, -0.30, 0.22, -0.55, 0.14, -0.08, -0.05, 0.30],
		[3.00, 0.85, 0.90, -0.75, -0.05, -0.05, -0.15, 0.15, -0.30, 0.08, -0.04, -0.03, 0.05]],
	"wrist": [
		[0.00, 0.80, 0.02, 0.20, -0.20, -0.15, 0.05, 0.15, 0.00, 0.00, 0.00, -0.02, 0.00],
		[0.50, 0.00, 0.02, 0.45, 0.00, -0.15, 0.15, 0.35, 0.30, -0.05, 0.06, -0.05, 0.00],
		[1.00, -0.45, 0.02, 0.45, -0.25, -0.25, 0.20, 0.45, 0.45, -0.10, 0.10, -0.08, 0.00],
		[1.50, 0.25, 0.02, 0.32, 0.15, -0.18, 0.10, 0.45, 0.20, 0.00, 0.04, -0.09, 0.00],
		[2.00, 0.90, 0.02, 0.12, 0.10, -0.15, 0.00, 0.42, -0.10, 0.10, -0.03, -0.08, 0.00],
		[2.35, 1.35, 0.45, -0.20, 0.15, 0.00, -0.05, 0.32, -0.35, 0.14, -0.05, -0.06, 0.12],
		[3.00, 1.10, 0.25, -0.15, 0.00, -0.05, -0.05, 0.22, -0.20, 0.08, -0.02, -0.03, 0.00]],
	"pass": [
		[0.00, 0.80, 0.02, 0.20, -0.20, -0.15, 0.05, 0.15, 0.00, 0.00, 0.00, -0.02, 0.00],
		[1.00, 0.15, 0.02, 0.60, -0.05, -0.15, 0.15, 0.25, 0.30, -0.04, 0.06, -0.04, 0.00],
		[2.00, 0.90, 0.02, 0.12, -0.05, -0.18, 0.00, 0.30, 0.00, 0.08, -0.02, -0.06, 0.00],
		[2.40, 1.20, 0.15, -0.10, 0.10, -0.12, -0.05, 0.25, -0.20, 0.10, -0.03, -0.05, 0.00],
		[3.00, 1.05, 0.05, 0.00, 0.00, -0.15, 0.00, 0.20, -0.10, 0.06, -0.02, -0.03, 0.00]]}

# Catmull-Rom zwischen den Schlüsselbildern: glatte Bögen (Kelle fliegt im Bogen, nicht auf geraden Linien)
func _shot_key(type: String, ph: float) -> Array:
	var K: Array = SHOT_KEYS.get(type, SHOT_KEYS["slap"])
	ph = clamp(ph, 0.0, 3.0)
	var j = 0
	while j < K.size() - 2 and ph > K[j + 1][0]: j += 1
	var k0 = K[max(j - 1, 0)]; var k1 = K[j]; var k2 = K[j + 1]; var k3 = K[min(j + 2, K.size() - 1)]
	var u = clamp((ph - k1[0]) / max(0.001, k2[0] - k1[0]), 0.0, 1.0)
	var u2 = u * u; var u3 = u2 * u
	var out = []
	for c in range(1, 13):
		var p0 = k0[c]; var p1 = k1[c]; var p2 = k2[c]; var p3 = k3[c]
		out.append(0.5 * (2.0 * p1 + (p2 - p0) * u + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * u2 + (3.0 * p1 - p0 - 3.0 * p2 + p3) * u3))
	return out

func dir_w(x: float, y: float, z: float) -> Vector3: return F * x + U * y + R * z
func l2w(x: float, y: float, z: float) -> Vector3: return global_position + F * x + U * y + R * z

func _bone_world(n: String) -> Vector3:
	return (sk.global_transform * sk.get_bone_global_pose(B[n])).origin

## Knochen so drehen, dass er (Richtung zum Kindknochen) in die Weltrichtung wdir zeigt
func aim_bone(n: String, wdir: Vector3) -> void:
	var i = B[n]
	var par = sk.get_bone_parent(i)
	var pq: Quaternion = (sk.global_transform.basis * sk.get_bone_global_pose(par).basis).get_rotation_quaternion()
	var a: Vector3 = (pq.inverse() * wdir).normalized()
	var b: Vector3 = (rq[n] * cdir[n]).normalized()
	var q2 = _from_to(b, a)
	sk.set_bone_pose_rotation(i, q2 * rq[n])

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
	var E = A + d * dist
	aim_bone(bl, E - J)
	return J

## Beinschoner (Modell 0,62 m hoch, Vorderseite +Z) zwischen Knöchel (unten) und Knie (oben) einpassen; Punkte in Web-Lokalkoordinaten
func _place_pad(n: Node3D, top: Vector3, bot: Vector3) -> void:
	var la = w2l(bot.x, bot.y, bot.z); var lb = w2l(top.x, top.y, top.z)
	var v: Vector3 = lb - la; var l := v.length()
	if l < 1e-4: return
	var yv := v / l
	var fw := Vector3(0, 0, 1); fw = (fw - yv * fw.dot(yv)).normalized()
	var xv := yv.cross(fw)
	n.transform = Transform3D(Basis(xv, yv * (l / 0.62), fw), la)

func _rod(m: MeshInstance3D, a: Vector3, b: Vector3, r: float) -> void:
	# a, b in Web-Lokalkoordinaten
	var la = w2l(a.x, a.y, a.z); var lb = w2l(b.x, b.y, b.z)
	var v = lb - la; var l = v.length()
	if l < 1e-5: m.visible = false; return
	m.visible = true
	var y = v / l
	var x = y.cross(Vector3.FORWARD if abs(y.z) < 0.9 else Vector3.RIGHT).normalized()
	var z = x.cross(y)
	m.transform = Transform3D(Basis(x * r, y * l, z * r), (la + lb) * 0.5)

static func L3(a: float, b: float, t: float) -> float: return a + (b - a) * t
static func wrap_pi(a: float) -> float:
	while a > PI: a -= TAU
	while a < -PI: a += TAU
	return a

# ---------- Pose je Frame ----------
func update_pose(dt: float, now: float) -> void:
	# Stoff: Geschwindigkeit/Beschleunigung in den Modellraum der Kleidung geben (Saum schwingt nach)
	if not cloth.is_empty() and dt > 0.0:
		var vw := Vector3(p.vx, 0, p.vy)
		var aw := (vw - cl_v) / dt
		cl_v = vw; cl_a = cl_a.lerp(aw, min(1.0, dt * 6.0))
		var mi0: MeshInstance3D = cloth[0][0]
		var inv: Basis = mi0.global_transform.basis.orthonormalized().inverse()
		for c in cloth:
			c[1].set_shader_parameter("vel", inv * vw)
			c[1].set_shader_parameter("acc", inv * cl_a.limit_length(12.0))
	var ball = sim.ball
	var sp = sim.hyp(p.vx, p.vy); var kk = clamp(sp / 7.0, 0.0, 1.0)
	var eff = clamp(max(p.effort, kk * 0.45), 0.0, 1.0)
	var fk = sin((1 - p.fake_t / 0.42) * PI) if p.fake_t > 0 else 0.0
	# KI holt vor dem Schuss aus (sim: p.wind) – gleiche Ausholbewegung wie beim eigenen Aufladen
	var wind_on = p.wind != null and ball.owner == p
	# Direktabnahme (Text 252 Exercicis: Körperposition entscheidend): ausholen, bevor der Ball da ist
	var ot_on = p.ot != null and ball.owner != p
	if ot_on: wind_on = true
	var ctype = (p.ot.type if ot_on else p.wind.type) if wind_on else sim.charge_type
	var ctrl_charge = (p == sim.controlled and sim.charging and ball.owner == p) or fk > 0.05 or wind_on
	var cw = fk * 0.85 if fk > 0.05 else (min(1.0, sim.charge_t / sim.CHARGE_T[sim.charge_type]) if (ctrl_charge and not wind_on) else 0.0)
	if wind_on and not ot_on: cw = clamp(p.wind.t / max(0.01, p.wind.dur), 0.0, 1.0) * (1.0 if ctype == "slap" else 0.8)
	if ot_on: cw = clamp((1.4 - p.ot.t) / 0.35, 0.0, 1.0) * (0.75 if ctype == "slap" else 0.65)
	if p.swing_count != last_swing:
		last_swing = p.swing_count; swing = 1.0; swing_type = p.swing_type
		if p.ds_count == last_ds: swing_side = -1.0 if p.carry < -0.15 else 1.0
	# ---- Schussbewegung als Zeitkurve (Zeitlupe Rollhockey: Ausholen -> Abschwung -> Treffpunkt -> Durchschwung) ----
	if p.ds_count != last_ds:
		last_ds = p.ds_count; swing_side = -1.0 if p.carry < -0.15 else 1.0
	var ds_on = p.ds != null
	var sk_ph := -1.0; var sk_type = ctype
	if ds_on: sk_ph = 1.0 + clamp(p.ds.t / max(0.01, p.ds.dur), 0.0, 1.0); sk_type = p.ds.type
	elif swing > 0: sk_ph = 2.0 + (1.0 - swing); sk_type = swing_type
	elif ctrl_charge: sk_ph = cw; sk_type = ctype
	if sk_ph >= 0.0:
		if shot_w < 0.01 or sk_ph >= shot_ph - 0.05 or sk_ph < 1.0: shot_ph = sk_ph
		shot_type = sk_type; shot_w = min(1.0, shot_w + dt * (10.0 if sk_ph < 1.0 else 30.0))
	else: shot_w = max(0.0, shot_w - dt * 3.0)
	var shot_on = shot_w > 0.01 and not p.is_goalie
	var SK = _shot_key(shot_type, shot_ph) if shot_on else []
	var sws = ((-1.0 if p.carry < -0.15 else 1.0) if (ctrl_charge and not ds_on and swing <= 0) else swing_side)
	var sgn_side = sws * float(p.hand)
	var stopping = not p.is_goalie and p.brake > 0.45 and sp > 2.2
	if stopping and abs(p.lat_a) > 0.5: stop_side = sign(p.lat_a)
	if p.fb_t > 0: stop_side = p.fb_side
	stop = clamp(stop + (dt * 6 if stopping else -dt * 3), 0.0, 1.0)
	# Kurvenlage aus der echten Bahn: Querbeschleunigung = Tempo × Drehgeschwindigkeit der Fahrtrichtung.
	# Physik: Neigung = atan(a/g). Vorher kam die Neigung über einen langsamen Umweg und lag in der Kurve anfangs nur bei 7–14°.
	var vsp = sim.hyp(p.vx, p.vy)
	if vsp > 1.0:
		var vh = atan2(-p.vy, p.vx)
		if vhead_prev != null:
			var om = wrap_pi(vh - vhead_prev) / max(dt, 0.001)
			a_cent += (clamp(-vsp * om, -12.0, 12.0) - a_cent) * min(1.0, dt * 10.0)
		vhead_prev = vh
	else:
		vhead_prev = null; a_cent *= max(0.0, 1.0 - dt * 6.0)
	var roll_t = (-pant * 0.3) if p.is_goalie else clamp(atan2(a_cent, 9.81) * 0.95, -0.72, 0.72)
	if stop > 0.05 and sp > 0.3:
		# Seitbremsung: der ganze Körper lehnt sich gegen die Rutschrichtung (wie in eine enge Kurve), sonst kippt man
		var vr = (p.vx * R.x + p.vy * R.z) / sp
		roll_t = L3(roll_t, clamp(atan2(-vr * 8.5, 9.81) * 0.9, -0.5, 0.5), stop)
	roll += (roll_t - roll) * min(1.0, dt * 6)
	# Körpertäuschung: schneller Seitenwechsel (Zieher, Haken, Richtungswechsel ohne Ball) -> erst Schulter zur einen,
	# dann explosiv zur anderen Seite (Lehrunterlage: Finte zur Gegenseite des Verteidigers, mit Tempo-/Richtungswechsel)
	var la = p.lat_a
	if not p.is_goalie and feint_t <= 0 and abs(la) > 5.0 and last_lat * la < 0 and abs(last_lat) > 2.5:
		feint_t = 0.4; feint_side = sign(la)
	if abs(la) > 2.5: last_lat = la
	var f_off = 0.0
	if feint_t > 0:
		feint_t -= dt
		var fe = 1.0 - feint_t / 0.4
		f_off = -feint_side * 0.32 * sin(fe * TAU) * (1.0 - fe * 0.3)
	roll += f_off * min(1.0, dt * 30)
	position = Vector3(p.x, 0, p.y)
	var yaw_t = atan2(-p.fy, p.fx) + stop * 1.15 * stop_side
	# Beine und Becken folgen der Fahrbahn, nicht dem Stick: beim Vorwärtsfahren richtet sich der Körper nach der
	# Bewegungsrichtung aus (höchstens ~20° zur Blickrichtung hin). Kopf und Brust führen in die neue Richtung (R3).
	var spd = sim.hyp(p.vx, p.vy)
	if not p.is_goalie and spd > 1.5 and stop < 0.1 and swing <= 0 and not ctrl_charge and p.tk < 0 and p.spin_t <= 0:
		var fwdness = (F.x * p.vx + F.z * p.vy) / spd if yaw != null else 1.0      # vorwärts relativ zum Körper (nicht zum Blick)
		if fwdness > 0.2:
			var vy_ = atan2(-p.vy, p.vx); var fy_ = atan2(-p.fy, p.fx)
			var path_k = clamp((spd - 1.5) / 2.0, 0.0, 1.0) * clamp((fwdness - 0.2) / 0.4, 0.0, 1.0)
			yaw_t = L3(fy_, vy_ + clamp(wrap_pi(fy_ - vy_), -0.35, 0.35), path_k)
	if yaw == null: yaw = yaw_t
	yaw += wrap_pi(yaw_t - yaw) * min(1.0, dt * (18.0 if swing > 0 or p.tk >= 0 or p.spin_t > 0 else 9.0))
	F = Vector3(cos(yaw), 0, -sin(yaw)); R = Vector3(-F.z, 0, F.x)
	rotation = Vector3(0, atan2(F.x, F.z), 0)
	swing = max(0.0, swing - dt * 1.9)      # Durchschwung + Zurückkommen ~0,53 s
	for n in BN: sk.set_bone_pose_rotation(B[n], rq[n])
	for fi in finger_rest: sk.set_bone_pose_rotation(fi[0], fi[1])
	if p.is_goalie and GK_NEW and USE_MH:
		_gk_update(dt, now); return
	var glide = not p.is_goalie and eff < 0.2 and sp > 4.0
	glide_k += ((1.0 if glide and ball.owner != p else 0.0) - glide_k) * min(1.0, dt * 3.0)
	var amp_t = 0.0 if p.is_goalie else (0.12 if glide else clamp(eff * 1.15, 0.0, 1.0) * min(1.0, sp / 1.5 + 0.35))
	# Antritt aus dem Stand: Laufen auf den Stoppern (kurze, schnelle Schritte, Spitzen nach außen, Fersen hoch)
	var start_t = 0.0 if (p.is_goalie or stopping) else clamp((p.effort - 0.45) / 0.4, 0.0, 1.0) * clamp(1.0 - sp / 3.8, 0.0, 1.0)
	start_k += (start_t - start_k) * min(1.0, dt * (14 if start_t > start_k else 8))
	# der erste Schritt ist der kräftigste: Ausschlag beim Antritt sofort voll statt langsam anzulaufen
	amp += (max(amp_t, 0.85 * start_k) - amp) * min(1.0, dt * (14.0 if start_k > 0.3 else 5.0))
	var freq = 0.95 + 0.85 * eff + (0.25 if p.sprinting else 0.0) + 1.5 * start_k
	# Schritte passen zum Tempo: ein Schrittzyklus (beide Beine) ~4,3 m (Videos: bei ~6 m/s etwa alle 0,35 s ein Abdruck je Bein)
	if not p.is_goalie:
		if glide_k < 0.5: amp = max(amp, 0.38 * clamp((sp - 0.4) / 3.0, 0.0, 1.0))
		freq = max(freq, sp / 4.3)
		if back_k > 0.3: freq = max(freq, 0.9 + sp / 3.2); amp = max(amp, 0.5 * back_k * clamp(sp / 2.5, 0.3, 1.0))
	if amp > 0.04: ph += TAU * freq * dt
	var hip_y: float; var lean: float
	var feet = []
	var A = amp * (1 - stop) * (1 - cw)
	if not p.is_goalie:
		# Rollhockey-Grundhaltung: tiefe Knie, Oberkörper 45-55° vor, Schulter-Knie-Zehe auf einer Linie
		# Haltung je Situation (YouTube-Analyse echter Spiele): ohne Ball beim Gleiten deutlich aufrechter,
		# mit Ball tiefer, im Zweikampf am tiefsten; nie ganz gestreckt
		var has_ball = max(1.0 if ball.owner == p else 0.0, shot_w)     # im Schuss/Durchschwung Haltung wie mit Ball
		var relax_t = clamp(1.0 - eff * 1.7, 0.0, 1.0) * (1.0 - has_ball) * (1.0 - def_k)
		relax += (relax_t - relax) * min(1.0, dt * 2.5)
		# Höhe als Anteil der eigenen Beinlänge (Hüftgelenk über Knöchel), gemessen per Pose-Erkennung an echten Spielern
		# (Training Lloret in Zeitlupe, Barça–Liceo): aktive Haltung median 0,77, Kniewinkel ~120°/146°, Rumpf ~45° vor.
		# Vorher saßen unsere Spieler mit 0,65 / Knie 80° viel zu tief.
		var hr = 0.82 + 0.06 * relax - 0.03 * kk * (1.0 - relax) - 0.02 * eff - 0.05 * has_ball - 0.13 * stop
		lean = 0.62 + 0.08 * kk + 0.05 * eff + 0.14 * has_ball - 0.32 * relax + (0.05 if p.sprinting else 0.0)
		lean = lean * (1 - stop) + 0.5 * stop
		# Schuss: Rumpfbeuge aus der Zeitkurve (am tiefsten im Treffpunkt)
		if shot_on: lean += SK[6] * shot_w
		lean = min(lean, 1.3)
		# Abwehr gegen den Ballführer: tiefer, Gewicht vorn, Schläger flach am Boden vor dem Gegner
		var bo = sim.ball.owner
		var def_t = 0.0
		if bo != null and bo.team != p.team and sim.hyp(bo.x - p.x, bo.y - p.y) < 4.5: def_t = 1.0
		def_k += (def_t - def_k) * min(1.0, dt * 5)
		hr -= 0.07 * def_k; lean += 0.08 * def_k
		# Rückwärts: Blick zum Ball/Gegner, Bewegung nach hinten -> symmetrischer Abdruck (Acht), Knie tief, Rumpf aufrechter
		var vdot = p.vx * F.x + p.vy * F.z
		back_k += ((1.0 if (vdot < -0.6 and sp > 1.0) else 0.0) - back_k) * min(1.0, dt * 6)
		hr -= 0.06 * back_k; lean = L3(lean, 0.55, back_k * 0.6)
		# Körperkontakt-Abwehr (OK Academy, Eloi Mitjans): Ballführer schirmt mit dem Rücken ab -> freie Hand an Rücken/Hüfte,
		# Schläger einhändig tief zum Ball
		var ct = 0.0
		if bo != null and bo.team != p.team:
			var ox = bo.x - p.x; var oy = bo.y - p.y; var od = sim.hyp(ox, oy)
			if od < 1.45 and od > 0.2:
				var away = (bo.fx * -ox + bo.fy * -oy) / od     # schaut der Ballführer von mir weg?
				if away < 0.2:
					ct = 1.0
					var lx = ox * F.x + oy * F.z; var lz = ox * R.x + oy * R.z
					cont_hp = Vector3(clamp(lx - 0.18, 0.15, 0.7), 0.9 * hip_scale, clamp(lz, -0.5, 0.5))
		cont_k += (ct - cont_k) * min(1.0, dt * 7)
		# Abwehr ohne Ball: Gegner hat den Ball, ich bin nicht direkt am Mann -> Schläger einhändig flach in die Passlinie
		var mk = 1.0 if (bo != null and bo.team != p.team and def_k < 0.3 and cont_k < 0.3) else 0.0
		mark_k += (mk - mark_k) * min(1.0, dt * 3)
		if mark_k > 0.5: hr -= 0.03 * mark_k
		# Annahme: Pass kommt -> Schläger senkrecht aufsetzen, Rumpf leicht gebeugt, nah zum Ball
		var rt2 = 1.0 if (ball.owner == null and ball.pass_target == p and sim.hyp(ball.x - p.x, ball.y - p.y) < 5.0) else 0.0
		rec_k += (rt2 - rec_k) * min(1.0, dt * 8)
		if ball.owner == p and not had_ball and rec_k > 0.2: give_t = 0.2
		had_ball = ball.owner == p
		give_t = max(0.0, give_t - dt)
		lean += 0.3 * start_k; hr -= 0.05 * start_k      # Antritt: Oberkörper weit vor, tief, Gewicht über die Fußspitzen
		# Ballschutz (Coimbra-Lehrunterlage, Zbjd-tp1Ct8): Rumpf vor, Schuhe weit auseinander, Ball am äußeren Schuh
		var sh_t = 0.0
		if ball.owner == p:
			for o in sim.players:
				if o.team != p.team and not o.is_goalie and sim.hyp(o.x - p.x, o.y - p.y) < 1.7: sh_t = 1.0
		shield_k += (sh_t - shield_k) * min(1.0, dt * 6)
		hr -= 0.05 * shield_k; lean += 0.1 * shield_k
		# Carven: je stärker die Kurvenlage, desto tiefer in die Knie und weiter vor (Schwerpunkt tief, stabil auf der Kante)
		var carve = clamp(abs(roll) / 0.6, 0.0, 1.0)
		hr -= 0.045 * carve; lean += 0.03 * carve
		var tk_e = sin(min(1.0, p.tk / sim.TK[p.tk_kind].dur) * PI) if p.tk >= 0 else 0.0
		lean += 0.22 * tk_e; hr -= 0.07 * tk_e
		hip_y = 0.17 + hr * (len.leg1 + len.leg2) + hip_off
		for i in 2:
			var s = -1.0 if i == 0 else 1.0
			var fx: float; var fy: float; var fz: float
			var phase = fmod(ph / TAU + (0.0 if s > 0 else 0.5), 1.0)
			var spread = 0.5 * (1.0 - 0.5 * start_k)        # Antritt: Schritte unter dem Körper statt weit zur Seite
			if phase < 0.62:
				var u = phase / 0.62; var ue = u * u * (3.0 - 2.0 * u)      # Abdruck beschleunigt, Bein streckt erst am Ende durch
				fx = L3(0.12, -0.3, ue) * A; fz = s * (0.19 + spread * ue * A * (1.0 - 0.12 * max(0.0, u - 0.85) / 0.15)); fy = 0.0
			else:
				var u = (phase - 0.62) / 0.38; var e = u * u * (3 - 2 * u)
				fx = L3(-0.22, 0.12, e) * A; fz = s * (0.19 + spread * (1 - e) * A); fy = sin(u * PI) * (0.06 + 0.04 * start_k) * A      # Rückholen: Fuß kommt angehoben unter den Körper zurück (Knie beugt)
			var turn = clamp((abs(p.lat_a) - 3) / 5.0, 0.0, 1.0) * min(1.0, sp / 3.0)
			if turn > 0 and phase >= 0.62 and sign(p.lat_a) == -s:
				# äußeres Bein: über und vor den inneren Schuh setzen
				var u = (phase - 0.62) / 0.38; var cr = sin(u * PI)
				fz = L3(fz, -s * 0.2, cr * turn); fx += 0.14 * cr * turn; fy += 0.05 * cr * turn
			elif turn > 0 and phase < 0.62 and sign(p.lat_a) == s:
				# inneres Bein: zweiter Abdruck unter dem Körper hindurch nach außen
				var u = phase / 0.62
				fz = L3(fz, -s * 0.22, sin(u * PI * 0.5) * turn * 0.85); fx = L3(fx, -0.05, turn * 0.5)
			# Kurve (Profi-1v1 pjciMr3rMCo): beim Gleiten durch die Kurve liegt das Gewicht ganz auf dem äußeren Rollschuh,
			# der innere hebt leicht ab und zeigt in die Kurve
			if turn > 0.3 and sign(p.lat_a) == s and A < 0.45:
				var lf = (turn - 0.3) / 0.7 * (1.0 - A / 0.45)
				fy += 0.07 * lf; fx += 0.08 * lf; fz = L3(fz, s * 0.12, lf)
			if shield_k > 0.01: fz += s * 0.12 * shield_k; fx += (0.08 if s * float(p.hand) < 0 else -0.06) * shield_k
			# Seitbremsung (Lehrunterlage): Schuhe parallel, 10–15 cm auseinander, alle acht Rollen am Boden
			fx = L3(fx, 0.14 if s < 0 else -0.14, stop); fz = L3(fz, s * 0.2, stop); fy *= 1.0 - stop
			if back_k > 0.01:
				# Rückwärts (Coimbra-Lehrunterlage): beide Füße gleichzeitig nach außen und zurück, Acht, knapp über Schulterbreite
				# C-Schnitt: abwechselnd drückt ein Fuß im Bogen nach außen und vorn ab (Knie streckt), dann kommt er unter den Körper zurück
				var bp = fmod(ph / TAU + (0.0 if s > 0 else 0.5), 1.0)
				var cpush = 0.5 - 0.5 * cos(bp * TAU)      # durchgehend glatt: raus und wieder rein, ohne Sprung
				var bx2 = 0.02 + 0.24 * cpush; var bz2 = s * (0.17 + 0.28 * cpush)
				var by2 = 0.04 * max(0.0, -sin(bp * TAU))      # beim Zurückholen leicht angehoben
				fx = L3(fx, bx2, back_k); fz = L3(fz, bz2, back_k); fy = L3(fy, by2, back_k)
			if shot_on:
				# Schussstand: hinteres Bein auf der Schlägerseite, breit; im Durchschwung hebt das hintere Bein nach hinten ab
				var wide = 1.25 if shot_type == "wrist" else 1.0
				var is_back = (s > 0) == (sgn_side > 0)
				fx = L3(fx, (-0.24 if is_back else 0.3) * wide, shot_w); fz = L3(fz, s * 0.29 * wide, shot_w); fy *= 1 - shot_w
				if is_back: fy += SK[11] * shot_w; fx -= SK[11] * 0.7 * shot_w
			# Gleiten (Videoanalyse): ~90 % Gewicht auf dem vorderen Bein, das andere locker leicht dahinter
			if glide_k > 0.01:
				var lead = 1.0 if (s > 0) == (p.num % 2 == 0) else -1.0
				fx += glide_k * (0.1 if lead > 0 else -0.14); fz = L3(fz, s * 0.12, glide_k)
			feet.append([fx, 0.17 + fy, fz])
		if fs == null: fs = [feet[0].duplicate(), feet[1].duplicate()]
		var kf = min(1.0, dt * (26.0 if shot_on else 16.0))
		for i in 2:
			for j in 3: fs[i][j] += (feet[i][j] - fs[i][j]) * kf
			feet[i] = fs[i].duplicate()
		# Federn im Schrittrhythmus: beim Aufsetzen einsinken, beim Abdruck strecken (Knie nie starr)
		hip_y -= 0.065 * A * abs(sin(ph)) - 0.015 * A
		# Höhen oben wurden für die alte, kleinere Figur abgestimmt (Hüfte im Stand ~1,02 m); die MakeHuman-Spieler
		# sind größer (~1,24 m) -> sonst hocken sie viel zu tief, wie im Sitzen. Auf die eigene Beinlänge umrechnen.
		lean += 0.05 * A * abs(cos(ph))
	else:
		# Rollhockey-Torwart (Grundpositionen: Hocke, Knie am Boden, Pantalla – Trainer-Referenzrahmen IPDJ):
		# Hocke = Knie zueinander, Schienen bilden ein V, Oberkörper vor, Gewicht auf den Ballen, ständig kleine Gewichtswechsel.
		# Schuss mittig -> Knie am Boden; Schuss zur Seite -> Pantalla: beide Beine parallel zur Seite, Schienen als Wand.
		bf = p.bf
		var lat = p.bf_dx * sin(yaw) + p.bf_dy * cos(yaw)
		var pant_t = sign(lat) * bf if (bf > 0.05 and abs(lat) > 0.3) else 0.0
		pant += (pant_t - pant) * min(1.0, dt * 14.0)
		half_p += ((1.0 if abs(lat) < 0.65 else 0.0) - half_p) * min(1.0, dt * 10.0)
		var pk = abs(pant); var sd = sign(pant) if pk > 0.01 else 1.0
		var kn = bf * (1.0 - pk)
		var idle_g = sin(now * 1.7 + p.num) * 0.012
		hip_y = L3(L3(0.6 + idle_g, 0.42, kn), 0.27, pk); lean = L3(L3(0.62, 0.3, kn), 0.12, pk)
		for i in 2:
			var s = -1.0 if i == 0 else 1.0
			var st = [0.06, 0.17, s * 0.27]
			var kd = [-0.2, 0.15, s * 0.45]
			# Pantalla: beide Beine zur Seite gestapelt; "Pantalla mitja" (Schuss nicht ganz außen): hinteres Bein kniet unter dem Körper
			var pt = [0.12, 0.13, sd * 0.95] if s == sd else [0.02, 0.38, sd * 0.88]
			if s != sd: pt = [L3(pt[0], -0.22, half_p), L3(pt[1], 0.15, half_p), L3(pt[2], -sd * 0.18, half_p)]
			var f = []
			for j in 3: f.append(L3(L3(st[j], kd[j], kn), pt[j], pk))
			feet.append(f)
	var kS = min(1.0, dt * (22.0 if shot_on else 8.0))     # im Schuss schnell genug für den Abschwung (0,1 s)
	if hip_s == null: hip_s = hip_y; lean_s = lean
	hip_s += (hip_y - hip_s) * kS; lean_s += (lean - lean_s) * kS; hip_y = hip_s; lean = lean_s
	var cel_t = 0.0
	if sim.state == "goal" and not p.is_goalie: cel_t = 1.0 if p.team == sim.last_score_team else -1.0
	cel += (cel_t - cel) * min(1.0, dt * 4)
	if not face.is_empty():
		var ex = max(0.7 if p.sprinting else 0.0, p.effort * 0.5); var br = 0.5 + 0.5 * sin(now * 6.0 * (1 + ex) + p.num)
		var mo_t = ex * 0.35 * br + (0.45 if swing > 0.3 else 0.0) + (0.55 * cel * (0.6 + 0.4 * sin(now * 12.0)) if cel > 0 else 0.0)
		var ms_t = 0.9 * cel if cel > 0 else (0.0 if cel < 0 else 0.08)
		mo += (mo_t - mo) * min(1.0, dt * 10); ms += (ms_t - ms) * min(1.0, dt * 4)
		for f in face:
			var io = f.find_blend_shape_by_name("mouthOpen")
			if io >= 0: f.set_blend_shape_value(io, mo)
			var isn = f.find_blend_shape_by_name("mouthSmile")
			if isn >= 0: f.set_blend_shape_value(isn, ms)
	if cel > 0: hip_y += 0.06 * cel; lean *= 1 - 0.7 * cel
	elif cel < 0: lean += 0.25 * (-cel)
	# Gewichtsverlagerung beim Schuss: Ausholen = tief ins hintere Bein, Abschluss = nach vorn aufs vordere
	# Gewicht: beim Ausholen aufs hintere Bein, im Treffpunkt und Durchschwung aufs vordere; Knie tiefer im Treffpunkt
	var shift_x = SK[8] * shot_w if shot_on else 0.0; var shift_z = SK[9] * sgn_side * shot_w if shot_on else 0.0
	if p.is_goalie: shift_z = -pant * 0.14
	if shot_on: hip_y += SK[10] * shot_w
	var idle = clamp(1.0 - sp / 1.2, 0.0, 1.0)
	var sway = (sin(now * 1.3 + p.num) * 0.025 * idle if not p.is_goalie else 0.0) + (-feint_side * 0.12 * sin((1.0 - feint_t / 0.4) * TAU) if feint_t > 0 else 0.0)
	model.position = w2l(shift_x, 0, shift_z + roll * 0.3 + sway)
	var pel = Vector3.ZERO
	if not p.is_goalie:
		# Bei jedem Schritt wandert das Becken über das Gleitbein, weg vom Abdruckbein (rechtes Bein drückt in Phase 0..0,62)
		pel = w2l(0.0, 0.0, sin(ph + 0.3) * 0.13 * A * (1.0 - stop) * (1.0 - back_k) - sin(ph) * 0.07 * back_k)
	sk.set_bone_pose_position(B.Hips, MMi * Vector3(hips_m.x, hip_y / scl, hips_m.z) + MMi.basis * pel)
	# ---- Kopplungsschicht Oberkörper (Regelwerk: Projekt-Dokument bewegungs-kopplung.md) ----
	var pel_yaw = 0.0; var chest = 0.0; var head_x = 0.0
	if not p.is_goalie:
		var free_run = (1.0 - stop)
		# R1: Becken dreht mit dem Abdruckbein, Brustkorb dreht dagegen (leicht verzögert)
		pel_yaw = sin(ph) * 0.14 * A * free_run
		chest = -sin(ph + 0.4) * 0.19 * A * free_run * (1.0 - 0.6 * back_k)
		# R2: Rumpf beugt sich im Abdruck jedes Beins stärker (Studie: 39° beim Aufsetzen -> 63° beim Abdruck bei Vollgas)
		lean += 0.07 * A * abs(sin(ph)) * free_run * (1.0 - back_k)
		lean += reach_lean * (1.0 - clamp(cel, 0.0, 1.0))
		# R3: Drehen von oben nach unten: Kopf führt, Brust folgt, Becken hängt nach
		var turn_ahead = clamp(wrap_pi(atan2(-p.fy, p.fx) - yaw), -0.9, 0.9) * free_run
		yaw_rate_s += (wrap_pi(yaw - prev_yaw) / max(dt, 0.001) - yaw_rate_s) * min(1.0, dt * 8.0); prev_yaw = yaw
		var lead = clamp(turn_ahead * 0.8 + yaw_rate_s * 0.12, -0.8, 0.8)
		chest += lead * 0.35; head_x += lead * 0.45; pel_yaw -= lead * 0.1
		# R8: Bremsen: Beine und Becken quer, Oberkörper bleibt zur Fahrtrichtung, Kopf noch mehr
		chest += -1.15 * stop * stop_side * 0.45; head_x += -1.15 * stop * stop_side * 0.3
		# R4: mit Ball Brust zur Schlägerseite geöffnet; markieren ohne Ball: Brust teilweise zum Ball
		if ball.owner == p: chest += -0.16 * float(p.hand) * (1.0 - cw)
		chest += look * 0.3 * mark_k
		# R5: Schuss/Pass als Kette von innen nach außen: Becken reagiert zuerst, die Brust folgt dem Becken,
		# der Schläger folgt der Brust (Glättung der Schlägerziele)
		var wsx = ((-1.0 if p.carry < -0.15 else 1.0) if ctrl_charge else swing_side) * float(p.hand)
		var tw = SK[7] * sgn_side * shot_w if shot_on else 0.0
		tw_pel += (tw - tw_pel) * min(1.0, dt * (34.0 if shot_on else 22.0))
		tw_ch += (tw_pel - tw_ch) * min(1.0, dt * (26.0 if shot_on else 15.0))
		pel_yaw += tw_pel * 0.35; chest += tw_ch * 0.75
		chest_s += (chest - chest_s) * min(1.0, dt * 16.0)
	if not p.is_goalie:
		# Becken dreht mit dem Schritt mit (und kippt zum Standbein)
		# Rücken wie bei echten Spielern: die Vorlage kommt aus der Hüfte (Becken kippt nach vorn), der Rücken bleibt
		# lang und fast gerade, Brust offen, Kopf hoch. Vorher bog sich nur die Wirbelsäule -> Rundrücken/Buckel.
		var tilt = clamp(lean * 0.62, 0.0, 0.75)
		sk.set_bone_pose_rotation(B.Hips, Quaternion(lat_s, tilt) * Quaternion(up_s, pel_yaw) * rq.Hips)
	elif abs(pant) > 0.01:
		# Pantalla: Becken dreht zur Seite, auf die die Beine fallen; Oberkörper bleibt zum Schützen
		sk.set_bone_pose_rotation(B.Hips, Quaternion(up_s, PANT_YAW * pant) * rq.Hips)
	var sl = func(f): return dir_w(sin(lean * f), cos(lean * f), sin(roll) * f * 1.3)
	if p.is_goalie:
		aim_bone("Spine", sl.call(0.45)); aim_bone("Spine1", sl.call(0.8)); aim_bone("Spine2", sl.call(1.0)); aim_bone("Neck", sl.call(0.15))
	else:
		aim_bone("Spine", sl.call(0.82)); aim_bone("Spine1", sl.call(0.94)); aim_bone("Spine2", sl.call(1.04)); aim_bone("Neck", sl.call(0.62))
	var breathe = sin(now * 2.1 + p.num) * 0.02
	# Schultern gegen das Becken (Gegenrotation), dazu Atmen und kleine Gewichtswechsel im Stand
	if p.is_goalie:
		_post_rot("Spine1", cdir["Spine1"], -sin(ph) * 0.1 * A + breathe)
		_post_rot("Spine2", cdir["Spine2"], -sin(ph) * 0.06 * A)
	else:
		# Brustdrehung über die ganze Wirbelsäule verteilt (unten wenig, oben viel), wie ein echter Rumpf
		_post_rot("Spine", cdir["Spine"], chest_s * 0.25)
		_post_rot("Spine1", cdir["Spine1"], chest_s * 0.35 + breathe)
		_post_rot("Spine2", cdir["Spine2"], chest_s * 0.4)
	var bx2 = ball.x - p.x; var by2 = ball.y - p.y; var bd = sim.hyp(bx2, by2)
	var lk = 0.0
	if bd > 0.3: lk = wrap_pi(atan2(-by2, bx2) - yaw)
	lk = clamp(lk, -1.1, 1.1) * (0.3 if abs(cel) > 0.05 else 1.0)
	look += (lk - look) * min(1.0, dt * 6)
	var head_t = look * 0.95
	if not p.is_goalie: head_t = clamp(look * 0.95 + head_x - (pel_yaw + chest_s) * 0.85, -1.25, 1.25)      # R1/R3: Kopf hält den Blick
	_post_rot("Neck", cdir["Neck"], head_t * 0.3)
	_post_rot("Head", head_up_l, head_t * 0.7)
	if not p.is_goalie: _post_rot("Head", head_lat_l, -0.42 * lean)      # Blick nach vorn statt auf den Boden
	if cel < 0: _post_rot("Head", head_lat_l, 0.35 * (-cel))
	# Beine (IK)
	var legs = [["LeftUpLeg", "LeftLeg", "LeftFoot"], ["RightUpLeg", "RightLeg", "RightFoot"]]
	for i in 2:
		var s = -1.0 if i == 0 else 1.0; var f = feet[i]
		var T = l2w(f[0], f[1], f[2])
		var phase = fmod(ph / TAU + (0.0 if s > 0 else 0.5), 1.0)
		var snap = A * 0.5 if (not p.is_goalie and phase > 0.48 and phase < 0.66) else 0.0
		# Fußrichtung (Modell-Raum, + = links): leichte V-Stellung, beim Antritt weiter offen, beim Seitbremsen quer
		var toe_out = (0.18 + 0.5 * bf * (1.0 - abs(pant))) if p.is_goalie else (0.2 + 0.35 * start_k)
		var heading = -s * toe_out * TOE_SIGN + 0.42 * stop * stop_side
		var push = 1.0 if (not p.is_goalie and phase < 0.62) else 0.0
		var f_pitch = 0.16 * start_k + 0.22 * snap      # Ferse hebt sich nur leicht (vorher kippte der Rollschuh auf die Spitze)
		var f_roll = -s * 0.16 * A * push + roll * 0.85 + (stop * stop_side * 0.25)
		if p.is_goalie: f_roll = PANT_FOOT_ROLL * pant + s * 0.12 * (1.0 - abs(pant))
		# Knie zeigt über die Fußspitze (Schulter-Knie-Zehe auf einer Linie)
		var hw = Vector3(sin(heading) * 0.8, 0, cos(heading)).normalized()      # Modell-Raum; Knie zeigt über die Fußspitze (vorher nach außen gedrückt -> O-Beine)
		var pole = (global_transform.basis * (model.transform.basis * hw)).normalized()
		if p.is_goalie:
			var pk2 = abs(pant); var kn2 = bf * (1.0 - pk2)
			pole = (dir_w(1, 0, -s * 0.55) * (1.0 - kn2) * (1.0 - pk2) + dir_w(1, -0.35, -s * 0.35) * kn2 + dir_w(0.35, 1, 0) * pk2).normalized()
		var knee = ik2(legs[i][0], legs[i][1], T, pole, len.leg1, len.leg2)
		if foot_level.size() == 2: _set_foot(i, heading, f_pitch, f_roll)
		else: aim_bone(legs[i][2], dir_w(0.8, -0.55 - snap, s * 0.3 if p.is_goalie else s * 0.12))
		if i < skates.size():
			skates[i].position = w2l(f[0], f[1] - 0.17, f[2])
			skates[i].rotation = Vector3(0, s * (0.3 + 0.4 * bf) if p.is_goalie else s * 0.15 * A, 0)

		if p.is_goalie:
			var kl = to_local(knee)
			var kw = Vector3(kl.z, kl.y, -kl.x)   # lokal -> Web-Lokal
			_place_pad(pads[i], Vector3(kw.x + 0.02, kw.y + 0.1, kw.z), Vector3(f[0] + 0.03, f[1] - 0.12, f[2]))
	# Schläger
	var sh_x = 0.5 * sin(lean); var sh_y = hip_y + 0.5 * cos(lean)
	var h = 1.0 if p.is_goalie else float(p.hand)
	var cs = p.carry if ball.owner == p else 1.0
	var ws = (-1.0 if p.carry < -0.15 else 1.0) if ctrl_charge else swing_side
	var tx; var ty; var tz; var bx; var by; var bz; var one_hand = false
	if not p.is_goalie:
		one_hand = ball.owner != p and not ctrl_charge and swing < 0.05 and not (p.tk >= 0) and kk > 0.55 and bd > 4
		if ball.owner != p and not ctrl_charge and swing < 0.05 and not (p.tk >= 0) and (cont_k > 0.4 or mark_k > 0.6): one_hand = true
		if ball.owner != p and not ctrl_charge and swing < 0.05 and not (p.tk >= 0) and start_k > 0.35 and bd > 3: one_hand = true
		# Hände vor dem Körper auf Hüfthöhe, Schläger lang nach vorn (Videoanalyse Lloret/OK Liga)
		tx = sh_x + 0.24; ty = hip_y + 0.02; tz = -0.12; bx = 1.05; by = 0.02; bz = 0.3
		if ball.owner == p: bz = 0.06 + 0.26 * cs; bx = 0.97 + cos(now * 20.0) * 0.03; tz = -0.1 + 0.14 * min(0.0, cs)
		# aufrechter Oberkörper (rückwärts, locker) -> Schläger näher am Körper, damit der Arm gebeugt bleibt
		bx -= clamp((0.8 - lean) * 0.55, 0.0, 0.28)
		if one_k > 0.01: tx = L3(tx, sh_x * 0.4, one_k); ty = L3(ty, hip_y, one_k); tz = L3(tz, -0.3, one_k); bx = L3(bx, 1.05, one_k); bz = L3(bz, 0.12, one_k)
		if one_hand and mark_k > 0.5:
			# Passlinie zustellen: Arm locker vor, Kelle flach weit vorn am Boden Richtung Ball
			var bl2 = clamp(wrap_pi(atan2(-(ball.y - p.y), ball.x - p.x) - yaw), -0.7, 0.7)
			tx = sh_x * 0.6; ty = hip_y - 0.02; tz = -0.22; bx = 1.15 * cos(bl2); bz = -1.15 * sin(bl2) * h
		if one_hand and cont_k > 0.4:
			# einhändig tief zum Ball stochern
			var blx = (ball.x - p.x) * F.x + (ball.y - p.y) * F.z; var blz = (ball.x - p.x) * R.x + (ball.y - p.y) * R.z
			tx = sh_x + 0.25; ty = hip_y + 0.05; tz = 0.05 * h; bx = clamp(blx, 0.6, 1.3); bz = clamp(blz, -0.5, 0.6) * h
		if rec_k > 0.05 and ball.owner != p and not ctrl_charge:
			# Annahme: Schläger senkrecht aufgesetzt, beide Hände, Kelle zum ankommenden Ball
			tx = L3(tx, sh_x + 0.12, rec_k); ty = L3(ty, hip_y + 0.32, rec_k); tz = L3(tz, -0.05, rec_k); bx = L3(bx, 0.85, rec_k); bz = L3(bz, 0.18, rec_k)
		if give_t > 0: bx -= 0.2 * sin(give_t / 0.2 * PI)
		if def_k > 0.05 and ball.owner != p:
			one_hand = false
			bx = L3(bx, 1.28, def_k); by = L3(by, 0.0, def_k); bz = L3(bz, 0.08, def_k)
			tx = L3(tx, sh_x + 0.1, def_k); ty = L3(ty, hip_y + 0.08, def_k); tz = L3(tz, -0.08, def_k)
		one_k += ((1.0 if one_hand else 0.0) - one_k) * min(1.0, dt * 7.0)
		# Bremsen: Schläger und Arme nach vorn in Fahrtrichtung als Gegengewicht zum Zurücklehnen
		if stop > 0.05 and ball.owner != p:
			bx = L3(bx, 1.2, stop); tx = L3(tx, sh_x + 0.38, stop); ty = L3(ty, hip_y + 0.12, stop)
		if shot_on:
			# Schläger aus der Zeitkurve: Kelle (b) und Schlägerende-Ziel (t, relativ zur Schulter); z zur Schlägerseite
			bx = L3(bx, SK[0], shot_w); by = L3(by, SK[1], shot_w); bz = L3(bz, SK[2] * sws, shot_w)
			tx = L3(tx, sh_x + SK[3], shot_w); ty = L3(ty, sh_y + SK[4], shot_w); tz = L3(tz, SK[5] * sws, shot_w)
			# Abschwung bis kurz nach dem Treffen: Kelle läuft auf den echten Ball zu (Ball liegt je nach Führung unterschiedlich weit vorn)
			var bk = clamp(1.0 - abs(shot_ph - 2.0) / 0.55, 0.0, 1.0) if shot_ph >= 1.45 else 0.0
			if bk > 0.0 and (ball.owner == p or p.ds != null or shot_ph < 2.1):
				if shot_ph < 2.0 or ball_imp == null:
					var dbw = Vector3(ball.x, 0.0, ball.y) - global_position; ball_imp = Vector3(dbw.dot(F), 0.0, dbw.dot(R))
				bk = bk * bk * (3.0 - 2.0 * bk) * shot_w
				bx = L3(bx, ball_imp.x - 0.05, bk); bz = L3(bz, ball_imp.z * h, bk)
			if shot_ph < 1.4: ball_imp = null
		if p.tk >= 0:
			var u = min(1.0, p.tk / sim.TK[p.tk_kind].dur)
			if p.tk_kind == "poke":
				var e = sin(u * PI); bx = L3(bx, 1.55, e); by = 0.02; bz = L3(bz, 0.12, e); tx = L3(tx, sh_x + 0.6, e); ty = L3(ty, hip_y + 0.1, e); tz = L3(tz, 0.0, e)
			else:
				var a = L3(1.0, -1.0, u) * p.tkh * h; bx = cos(a) * 1.05; bz = sin(a) * 1.05; by = 0.02; tx = sh_x + 0.28; ty = hip_y + 0.14; tz = sin(a) * 0.25
		bz *= h; tz *= h
	else:
		# Torwart: Schläger in der rechten Hand seitlich auf Kniehöhe, Kelle flach quer vor den Schienen
		var kn3 = bf * (1.0 - abs(pant))
		tx = L3(0.42, 0.36, kn3); tz = L3(0.42, 0.46, kn3); bx = L3(0.5, 0.46, kn3); by = 0.02; bz = L3(-0.02, -0.06, kn3)
		if abs(pant) > 0.01: bx = L3(bx, 0.55, abs(pant)); bz = L3(bz, 0.05 * sign(pant), abs(pant))
		ty = by + tan(PI - stick_lie + 0.05) * Vector2(bx - tx, bz - tz).length()
	if not p.is_goalie and ball.owner != p and not ctrl_charge and swing < 0.05 and not (p.tk >= 0):
		bz += sin(ph) * 0.07 * A; bx += cos(ph) * 0.04 * A; tz += sin(ph) * 0.05 * A * (1.0 - one_k)
	# Kelle flach am Boden: Schaft steht dann 40° (= 180° - Lie 140°) über dem Boden, die Hände sitzen tief
	if not p.is_goalie and not (p.tk >= 0):
		var nw = 1.0 - shot_w
		if nw > 0.01:
			var hdist = Vector2(bx - tx, bz - tz).length()
			ty = L3(ty, by + tan(PI - stick_lie + 0.05) * max(hdist, 0.35), nw)
	if cel > 0.05:
		tx = L3(tx, sh_x + 0.15, cel); ty = L3(ty, sh_y + 0.75, cel); tz = L3(tz, -0.1 * h, cel); bx = L3(bx, 0.25, cel); by = L3(by, sh_y + 0.35, cel); bz = L3(bz, 0.45 * h, cel)
	var fast = shot_on or p.tk >= 0
	var tgt = [tx, ty, tz, bx, by, bz]
	if skv == null: skv = tgt.duplicate(); skvel = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	# Feder zweiter Ordnung statt reinem Nachziehen: beim Schuss leicht unterdämpft (Schläger schwingt über und
	# pendelt zurück, Durchschwung), sonst fast kritisch gedämpft (ruhig, ohne Zittern)
	# im Abschwung/Durchschwung sehr straff (Kelle pünktlich am Ball), danach leicht unterdämpft (Ausschwingen)
	var swing_k = shot_on and shot_ph >= 1.0
	var wn = (75.0 if swing_k else 40.0) if fast else 15.0; var zeta = 0.6 if swing_k else 0.85
	for i in 6:
		# implizit gerechnet: bei jeder Bildrate stabil (die einfache Rechnung schaukelte sich bei 30 fps auf)
		skvel[i] = (skvel[i] + dt * wn * wn * (tgt[i] - skv[i])) / (1.0 + 2.0 * zeta * wn * dt + wn * wn * dt * dt)
		skv[i] += skvel[i] * dt
	tx = skv[0]; ty = skv[1]; tz = skv[2]; bx = skv[3]; by = skv[4]; bz = skv[5]
	if not p.is_goalie and cel < 0.3 and not shot_on:
		# Aufrechter Spieler -> Schläger steiler halten, damit das Schlägerende in lockerer Armhöhe liegt (Schulter minus
		# ~0,40 m). Vorher lag es bis zu 57 cm unter der Schulter und der Arm hing gestreckt wie ein Stock.
		var top_arm0 = "LeftArm" if int(h) == 1 else "RightArm"
		var shl0 = to_local(_bone_world(top_arm0))
		var hd2 = max(Vector2(tx - bx, tz - bz).length(), 0.05)
		var elev = atan2(ty - by, hd2)
		var elev_need = asin(clamp((shl0.y - 0.40 - by) / stick_top.length(), -1.0, 1.0))
		if elev_need > elev: ty = by + tan(min(elev_need, deg_to_rad(55.0))) * hd2
		# beide Hände bequem in Reichweite: Schlägerlage so wählen, dass obere und untere Hand je 0,33–0,45 m von ihrer
		# Schulter entfernt sind (Ellbogen ~90–130°). Gesucht wird ab der Lösung des letzten Bildes, Ergebnis geglättet.
		if p.tk < 0:
			var t0_ = Time.get_ticks_usec()
			var o = _stick_comfort(tx, ty, tz, bx, by, bz, h, dt)
			if OS.has_environment("RH_PERF"): Engine.set_meta("sc_us", Engine.get_meta("sc_us", 0) + Time.get_ticks_usec() - t0_); Engine.set_meta("sc_n", Engine.get_meta("sc_n", 0) + 1)
			tx += o[0]; ty += o[1]; tz += o[2]; bx += o[3]; bz += o[4]
	elif not p.is_goalie:
		# beim Schuss usw. die Verschiebung weich auslaufen lassen (kein Sprung des Schlägers)
		for k_ in 5: st_off[k_] *= max(0.0, 1.0 - dt * 8.0); st_sol[k_] = st_off[k_]
		rel_k *= max(0.0, 1.0 - dt * 8.0)
		reach_lean *= max(0.0, 1.0 - dt * 4.0)
		tx += st_off[0]; ty += st_off[1]; tz += st_off[2]; bx += st_off[3]; bz += st_off[4]
	var hx = bx - tx; var hz = bz - tz; var hl = max(sqrt(hx * hx + hz * hz), 0.001); hx /= hl; hz /= hl
	# einteiliger Schläger: Ferse am Boden, Schaft zeigt zur oberen Hand, Kelle liegt in Richtung (hx, hz)
	var heel = Vector3(bx - hx * 0.06, by, bz - hz * 0.06)
	var sdir = (Vector3(tx, ty, tz) - heel).normalized()
	var hd = Vector3(hx, 0, hz)
	var hperp = hd - sdir * hd.dot(sdir)
	hperp = hperp.normalized() if hperp.length() > 0.01 else Vector3(1, 0, 0)
	var e1 = sdir * cos(stick_lie) + hperp * sin(stick_lie)
	var e2 = sdir * sin(stick_lie) - hperp * cos(stick_lie)
	var e3 = e1.cross(e2)
	var bas = Basis(w2l(e1.x, e1.y, e1.z), w2l(e2.x, e2.y, e2.z), w2l(e3.x, e3.y, e3.z))
	stick_mi.transform = Transform3D(bas, w2l(heel.x, heel.y, heel.z))
	var tl = stick_top
	var TT = heel + e1 * tl.x + e2 * tl.y
	# Griff (Lehrvideo „agarre con los dedos bien cerrados“): obere Hand umschließt das Schlägerende, untere Hand gut
	# ein Drittel tiefer; beim Schlenzer und bei der Annahme rutscht die untere Hand weiter nach unten
	var low_d = 0.29 + (0.14 if shot_type == "wrist" else 0.12) * shot_w + 0.06 * rec_k
	if p.is_goalie: low_d = 0.27
	var top = TT - sdir * 0.04; var low = TT - sdir * low_d
	var arms = [["LeftArm", "LeftForeArm", "LeftHand"], ["RightArm", "RightForeArm", "RightHand"]]
	for i in 2:
		var s = -1.0 if i == 0 else 1.0
		var is_top = ((i == 0) if h == 1 else (i == 1)) if not p.is_goalie else (i == 1)
		var hp = top if is_top else low
		var arm_shoulder = ["LeftShoulder", "RightShoulder"][i]
		# Ellbogen zeigen locker nach unten-hinten und bleiben am Körper (Torwart: wie bisher seitlich)
		var elbow_pole = dir_w(-0.3, -0.6, s * 0.7) if p.is_goalie else dir_w(-0.5, -0.85, s * 0.25)
		if not p.is_goalie and cel < 0.3:
			# Schulter (Schlüsselbein) zieht zur Hand vor und nach unten, wie bei echten Spielern, die mit gebeugtem Rumpf
			# den Schläger tief greifen
			var sw_ = _bone_world(arm_shoulder); var aw_ = _bone_world(arms[i][0])
			var want = l2w(hp.x, hp.y, hp.z)
			var dist_ = (want - aw_).length(); var reach_ = len.arm1 + len.arm2
			var kp = clamp((dist_ - reach_ * 0.8) / (reach_ * 0.5), 0.0, 1.0) * 0.3
			if kp > 0.0: aim_bone(arm_shoulder, ((aw_ - sw_).normalized() * (1.0 - kp) + (want - sw_).normalized() * kp).normalized())
			if not is_top and one_k < 0.99:
				# untere Hand rutscht am Schaft nach oben, bis sie greifbar ist (statt in der Luft zu hängen)
				# untere Hand sucht die bequemste Stelle am Schaft (rauf oder runter): Abstand zur Schulter ~0,42 m
				# (Ellbogen locker gebeugt), möglichst nah an der Technik-Griffhöhe low_d
				var aw2 = _bone_world(arms[i][0]); var best_d = low_d; var best_c = 1e9
				var dd_ = 0.22
				while dd_ <= 0.62:
					var dist2 = (l2w(TT.x - sdir.x * dd_, TT.y - sdir.y * dd_, TT.z - sdir.z * dd_) - aw2).length()
					var c_ = pow(max(0.0, dist2 - reach_ * 0.85), 2) * 40.0 + pow(max(0.0, 0.3 - dist2), 2) * 40.0 + pow(dd_ - low_d, 2)
					if c_ < best_c: best_c = c_; best_d = dd_
					dd_ += 0.02
				low_s += (best_d - low_s) * min(1.0, dt * 10.0)
				hp = TT - sdir * low_s
		if one_k > 0.01 and not is_top:
			# freier Arm schwingt gegengleich zum Bein (linkes Bein drückt -> linker Arm hinten); beim Antritt kräftiger
			var swa = (0.35 + 0.2 * start_k) * A; var sw = sin(ph + PI) * swa
			var sn = sw / max(swa, 0.01)
			# R6: schräg wie beim Eisschnelllauf/Hockey: nach vorn zur Körpermitte (vor die Gegenhüfte), nach hinten nach außen
			# locker hängend aus der Schulter (Ellbogen leicht gebeugt), vorher dicht vor der Brust -> verkrampft
			var free = Vector3(sh_x + 0.06 + sw * 0.85, sh_y - 0.46 + abs(sw) * 0.14, s * (0.3 - 0.22 * max(sn, 0.0) + 0.1 * max(-sn, 0.0)))
			# rückwärts: Arm seitlich raus zur Balance, kaum Schwung (Profi-1v1-Video)
			if back_k > 0.01: free = free.lerp(Vector3(sh_x + 0.2, hip_y + 0.28 + sin(ph) * 0.03, s * 0.58), back_k)
			# bremsen: freier Arm nach vorn-außen
			if stop > 0.01: free = free.lerp(Vector3(sh_x + 0.3, sh_y - 0.3, s * 0.42), stop)
			# lockerer Abstand zur Schulter: 0,30–0,44 m (Ellbogen ~90–140°), nie gestreckt und nie verkrampft vor der Brust
			var shf = to_local(_bone_world(arms[i][0])); var shfw = Vector3(shf.z, shf.y, -shf.x)
			var fv = free - shfw; var fl = fv.length()
			if fl > 0.001: free = shfw + fv / fl * clamp(fl, 0.34, (len.arm1 + len.arm2) * 0.83)
			# freier Arm hängt als Feder am Ziel: schwingt beim Richtungswechsel nach statt starr mitzugehen
			if free_p == null: free_p = free
			free_v = (free_v + dt * 140.0 * (free - free_p)) / (1.0 + 2.0 * 0.6 * 11.8 * dt + 140.0 * dt * dt)
			free_p += free_v * dt
			hp = hp.lerp(free_p, one_k)
			if cont_k > 0.3:
				var ch = Vector3(cont_hp.x, cont_hp.y, cont_hp.z)
				hp = hp.lerp(ch, cont_k)
		if rel_k > 0.01 and not is_top and one_k < 0.5:
			# losgelassene untere Hand hängt locker neben dem Oberschenkel, leicht vor dem Körper (Ellbogen ~150°)
			var shr = to_local(_bone_world(arms[i][0])); var shrw = Vector3(shr.z, shr.y, -shr.x)
			hp = hp.lerp(shrw + Vector3(0.14, -0.44, s * 0.06), rel_k)
		if cel > 0.3 and not is_top: hp = Vector3(L3(hp.x, sh_x + 0.1, cel), L3(hp.y, sh_y + 0.7, cel), L3(hp.z, s * 0.35, cel))
		if p.is_goalie and i == 0:
			# Fanghand offen neben dem Körper, Handfläche zum Schützen; bei der Pantalla hoch (obere Ecke)
			var kn4 = bf * (1.0 - abs(pant))
			hp = Vector3(sh_x + L3(0.3, 0.32, kn4), hip_y + L3(0.26, 0.34, kn4), L3(-0.42, -0.5, kn4))      # Fanghand auf Brusthöhe, Ellbogen ~90°
			if abs(pant) > 0.01: hp = hp.lerp(Vector3(sh_x + 0.3, sh_y + 0.02, -0.4), abs(pant))
		ik2(arms[i][0], arms[i][1], l2w(hp.x, hp.y, hp.z), elbow_pole, len.arm1, len.arm2)
		if not ((one_k > 0.5 or rel_k > 0.5) and not is_top) and not (cel > 0.3 and not is_top) and not (p.is_goalie and i == 0):
			var g = Vector3(0.6 if is_top else 0.85, -0.7, (-0.25 if is_top else 0.15) * h)
			g -= sdir * g.dot(sdir)
			aim_bone(arms[i][2], dir_w(g.x, g.y, g.z).normalized())
		elif p.is_goalie and i == 0:
			aim_bone(arms[i][2], dir_w(0.45, 0.85, -0.25).normalized())     # Finger nach oben, Handfläche nach vorn
		else:
			aim_bone(arms[i][2], dir_w(0.6, -0.8, s * 0.1).normalized())
		if p.is_goalie and i == 0:
			if trapper != null: trapper.position = w2l(hp.x + 0.05, hp.y, hp.z - 0.05)
			_curl(i, 0.28)
		elif not ((one_k > 0.5 or rel_k > 0.5) and not is_top) and not (cel > 0.3 and not is_top):
			var gw = l2w(hp.x, hp.y, hp.z); var sw2 = dir_w(sdir.x, sdir.y, sdir.z).normalized()
			_grip(i, gw, sw2)
			# zweiter Durchgang: Handgelenk so versetzen, dass die Handfläche (nicht das Gelenk) am Schaft liegt
			var info = hand_info[i]
			var hb := _bone_world_basis(info.hand)
			var off: Vector3 = (hb * info.f_l).normalized() * 0.075 + (hb * info.n_l).normalized() * 0.03
			for fi in finger_rest:
				if _is_side_finger(fi[0], i): sk.set_bone_pose_rotation(fi[0], fi[1])
			ik2(arms[i][0], arms[i][1], gw - off, elbow_pole, len.arm1, len.arm2)
			var g2 = Vector3(0.6 if is_top else 0.85, -0.7, (-0.25 if is_top else 0.15) * h)
			g2 -= sdir * g2.dot(sdir)
			aim_bone(arms[i][2], dir_w(g2.x, g2.y, g2.z).normalized())
			_grip(i, gw, sw2)
		else:
			_curl(i, 0.45)

func _post_rot(n: String, axis_local: Vector3, ang: float) -> void:
	var i = B[n]
	sk.set_bone_pose_rotation(i, sk.get_bone_pose_rotation(i) * Quaternion(axis_local, ang))


# ---------- Hände: echter Griff um den Schaft ----------
var finger_rest := []      # [Knochenindex, Ruhe-Rotation]
var hand_info := []        # je Seite: {hand, f_l, n_l, fingers:[[idx..]], thumb:[idx..]}

func _init_hands() -> void:
	for side in ["Left", "Right"]:
		var h = sk.find_bone(side + "Hand")
		var g = sk.get_bone_global_rest(h)
		var mid = sk.get_bone_global_rest(sk.find_bone(side + "HandMiddle1")).origin
		var th = sk.get_bone_global_rest(sk.find_bone(side + "HandThumb1")).origin
		var f = (mid - g.origin).normalized()
		var sd = th - g.origin; sd = (sd - f * sd.dot(f)).normalized()
		var n = f.cross(sd).normalized()
		var om = MM * g.origin
		var want = (MMi.basis * Vector3(-sign(om.x), -1, 0)).normalized()
		if n.dot(want) < 0: n = -n
		var inv = g.basis.orthonormalized().inverse()
		var info = {"hand": h, "f_l": inv * f, "n_l": inv * n, "fingers": [], "thumb": []}
		for fn in FINGERS:
			var chain = []
			for k in [1, 2, 3]:
				var bi = sk.find_bone(side + "Hand" + fn + str(k))
				if bi >= 0: chain.append(bi); finger_rest.append([bi, sk.get_bone_rest(bi).basis.get_rotation_quaternion()])
			info.fingers.append(chain)
		for k in [1, 2, 3]:
			var bi = sk.find_bone(side + "HandThumb" + str(k))
			if bi >= 0: info.thumb.append(bi); finger_rest.append([bi, sk.get_bone_rest(bi).basis.get_rotation_quaternion()])
		hand_info.append(info)

func _is_side_finger(bi: int, side: int) -> bool:
	var info = hand_info[side]
	if info.thumb.has(bi): return true
	for c in info.fingers:
		if c.has(bi): return true
	return false

func _bone_world_basis(i: int) -> Basis:
	return (sk.global_transform.basis * sk.get_bone_global_pose(i).basis).orthonormalized()

func _rot_world(i: int, axis: Vector3, ang: float) -> void:
	if axis.length_squared() < 1e-8: return
	var par = sk.get_bone_parent(i)
	var pq: Quaternion = (sk.global_transform.basis * sk.get_bone_global_pose(par).basis).get_rotation_quaternion()
	var cur: Quaternion = pq * sk.get_bone_pose_rotation(i)
	var nw: Quaternion = Quaternion(axis.normalized(), ang) * cur
	sk.set_bone_pose_rotation(i, (pq.inverse() * nw).normalized())

## Hand so drehen, dass die Handfläche am Schaft anliegt, dann Finger um den Schaft schließen
func _grip(side: int, hand_target: Vector3, shaft_dir: Vector3) -> void:
	var info = hand_info[side]
	var hb := _bone_world_basis(info.hand)
	var f: Vector3 = (hb * info.f_l).normalized()
	var n: Vector3 = (hb * info.n_l).normalized()
	var hp := _bone_world(BN[8] if side == 0 else BN[11])
	# Punkt auf der Schaftachse neben der Hand
	var to_axis := hand_target - hp
	to_axis -= shaft_dir * to_axis.dot(shaft_dir)
	var want := to_axis - f * to_axis.dot(f)
	if want.length() < 0.01:
		want = (shaft_dir.cross(f)).normalized() * (1.0 if side == 0 else -1.0)
	want = want.normalized()
	var nn := (n - f * n.dot(f)).normalized()
	var ang := atan2(f.dot(nn.cross(want)), nn.dot(want))
	_rot_world(info.hand, f, ang)
	_curl(side, 1.0)

func _curl(side: int, amount: float) -> void:
	var info = hand_info[side]
	var hb := _bone_world_basis(info.hand)
	var f: Vector3 = (hb * info.f_l).normalized()
	var n: Vector3 = (hb * info.n_l).normalized()
	var axis := f.cross(n).normalized()
	var angs = [1.05, 1.3, 0.9]
	for chain in info.fingers:
		for k in chain.size():
			_rot_world(chain[k], axis, angs[k] * amount)
	var t_ang = [0.25, 0.55, 0.45]
	for k in info.thumb.size():
		var tb := _bone_world_basis(info.thumb[k])
		var td := (tb * Vector3.UP).normalized()
		_rot_world(info.thumb[k], td.cross(n).normalized(), t_ang[k] * amount)

# ---------- Torwart: Keyframe-Posen nach Videoanalyse (Rollhockey / hóquei em patins) ----------
# Quellen: Trainingsvideos (Tavi Tarrés, Bola Parada 360 „Cambios de posiciones“, StickiPatins), Einzelbilder ausgewertet.
# Grundstellung: tiefe Hocke auf den Rollschuhen, Knie zusammen, Schienen als Wand, Schläger lang und flach vorn.
# Cuclillas: Knie am Boden, Unterschenkel zur Seite (W), Schienen liegen flach vor dem Körper.
# Media pantalla: ein Bein gestreckt zur Seite am Boden, das andere Knie unter dem Körper.
# Pantalla: sitzt auf dem Boden, beide Beine zur Seite, Schienen übereinander als Wand, Oberkörper aufrecht zum Schützen.
# Koordinaten: Web-Lokal (x = vorn zum Schützen, y = oben, z = rechts), Meter. Handschuh links (z < 0), Schläger rechts.
const GK_NEW := true
var gk_side := 0.0        # gemerkte Seite des Schusses (-1 links … +1 rechts, Betrag = wie weit außen)
var gk_hgt := 0.3         # gemerkte erwartete Ballhöhe am Torwart
var gk_sh := 0.0          # Seitschritt-Phase (Shuffle)
var gk_prev_bf := 0.0

func _gk_pose(kind: String, s: float, high: float) -> Dictionary:
	# s = Seite (+1 rechts / Schlägerseite, -1 links / Handschuhseite); high 0 = flach … 1 = hoch
	# fori je Fuß: (Richtung der Spitze um die Hochachse, Spitze runter, seitlich kippen)
	match kind:
		"base":
			# Profi-Grundstellung (OK Liga, Frontalbild beim Schlagschuss): tiefe Hocke, Oberschenkel fast waagerecht,
			# Knie auseinander, Schienen schräg als Wand; Fanghand seitlich auf Schulterhöhe, Handfläche zum Schützen;
			# Stockhand tief an der Schiene, Kelle flach quer vor den Rollschuhen (parallel zur Torlinie)
			return {"hip": Vector3(-0.1, 0.47, 0.0), "rot": Vector3(0.0, 0.0, 0.5), "chest": Vector2(0.55, 0.0),
				"knee": [Vector3(0.4, 0.42, -0.2), Vector3(0.4, 0.42, 0.2)],
				"foot": [Vector3(0.06, 0.17, -0.31), Vector3(0.06, 0.17, 0.31)],
				"fori": [Vector3(0.45, 0.0, 0.2), Vector3(-0.45, 0.0, -0.2)],
				"glove": Vector3(0.28, 0.68, -0.55), "gup": Vector3(0.1, 1.0, -0.15),
				"hand": Vector3(0.3, 0.42, 0.42), "heel": Vector3(0.62, 0.0, 0.0), "blade": Vector2(0.0, -1.0), "lift": 0.6}
		"knee":
			return {"hip": Vector3(-0.18, 0.25, 0.0), "rot": Vector3(0.0, 0.0, 0.3), "chest": Vector2(0.3, 0.0),
				"knee": [Vector3(0.22, 0.1, -0.09), Vector3(0.22, 0.1, 0.09)],
				"foot": [Vector3(-0.12, 0.12, -0.44), Vector3(-0.12, 0.12, 0.44)],
				"fori": [Vector3(2.3, 0.0, 1.4), Vector3(-2.3, 0.0, -1.4)],
				"glove": Vector3(0.32, 0.42 + 0.28 * high, -0.38 - 0.2 * high), "gup": Vector3(0.1, 1.0, -0.2),
				"hand": Vector3(0.25, 0.25, 0.28), "heel": Vector3(0.55, 0.0, -0.05), "blade": Vector2(0.0, -1.0), "lift": 0.35}
		"media":
			var lead = 0 if s < 0 else 1
			var kn = [Vector3(), Vector3()]; var ft = [Vector3(), Vector3()]; var fo = [Vector3(), Vector3()]
			kn[lead] = Vector3(0.06, 0.12, 0.44 * s); ft[lead] = Vector3(0.02, 0.12, 0.88 * s); fo[lead] = Vector3(0.0, 0.0, -s * 1.4)
			kn[1 - lead] = Vector3(0.18, 0.1, -0.08 * s); ft[1 - lead] = Vector3(-0.2, 0.12, -0.38 * s); fo[1 - lead] = Vector3(s * 2.3, 0.0, s * 1.4)
			var gl = Vector3(0.26, 0.48 + 0.3 * high, -0.52) if s < 0 else Vector3(0.32, 0.42 + 0.22 * high, -0.22)
			return {"hip": Vector3(-0.14, 0.24, 0.1 * s), "rot": Vector3(-0.3 * s, 0.1 * s, 0.15), "chest": Vector2(0.15, -0.08 * s),
				"knee": kn, "foot": ft, "fori": fo, "glove": gl, "gup": Vector3(0.1, 1.0, 0.25 * s),
				"hand": Vector3(0.24, 0.22, 0.3), "heel": Vector3(0.5, 0.0, -0.05 + 0.6 * max(s, 0.0)), "blade": Vector2(0.0, s if s > 0 else -1.0), "lift": 0.3}
		"stock":
			# Schlägerseite (Schläger in der rechten Hand): KEIN Block/Pantalla nach rechts (Keilo, Rollhockeyspieler).
			# Torwart bleibt auf den Knien, neigt sich zum Pfosten, legt den Schläger flach am Boden bis an den Pfosten;
			# hohe Bälle: Handschuhhand greift über den Körper hoch nach rechts.
			return {"hip": Vector3(-0.15, 0.27, 0.1), "rot": Vector3(-0.15, 0.12, 0.25), "chest": Vector2(0.25, 0.28),
				"knee": [Vector3(0.2, 0.1, -0.02), Vector3(0.2, 0.1, 0.2)],
				"foot": [Vector3(-0.15, 0.12, -0.36), Vector3(-0.08, 0.12, 0.55)],
				"fori": [Vector3(2.3, 0.0, 1.4), Vector3(-2.3, 0.0, -1.4)],
				"glove": Vector3(0.32, L3(0.36, 0.74, high), L3(-0.12, 0.38, high)), "gup": Vector3(0.1, 1.0, 0.3),
				"hand": Vector3(0.3, 0.2, 0.35), "heel": Vector3(0.42, 0.0, 0.32), "blade": Vector2(0.0, 1.0), "lift": 0.22}
		"pantalla":
			# Beine übereinander zur Seite s; unten liegt das Bein der Seite s, darüber das andere
			var lo = 0 if s < 0 else 1
			var kn = [Vector3(), Vector3()]; var ft = [Vector3(), Vector3()]; var fo = [Vector3(), Vector3()]
			var low = 1.0 - high
			kn[lo] = Vector3(0.06, 0.12, 0.44 * s); ft[lo] = Vector3(0.04, 0.12, 0.9 * s); fo[lo] = Vector3(0.0, 0.0, -s * 1.4)
			kn[1 - lo] = Vector3(0.06, 0.36, 0.42 * s); ft[1 - lo] = Vector3(0.04, 0.36, 0.88 * s); fo[1 - lo] = Vector3(0.0, 0.0, -s * 1.4)
			var gl: Vector3
			if s < 0: gl = Vector3(0.22, L3(0.28, 0.78, high), L3(-0.78, -0.62, high))
			else: gl = Vector3(0.3, L3(0.4, 0.7, high), L3(-0.05, 0.2, high))
			return {"hip": Vector3(-0.1, L3(0.1, 0.13, high), -0.08 * s), "rot": Vector3(-1.3 * s, 0.05 * s, 0.0),
				"chest": Vector2(0.1 + 0.25 * low, -0.1 * s * high + 0.4 * s * low),
				"knee": kn, "foot": ft, "fori": fo, "glove": gl, "gup": Vector3(0.1, 1.0, 0.3 * s),
				"hand": Vector3(0.26, 0.2, 0.3), "heel": Vector3(0.45, 0.0, -0.05 + 0.65 * max(s, 0.0)), "blade": Vector2(0.0, s if s > 0 else -1.0), "lift": 0.25}
	return {}

static func _mix_pose(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	if t <= 0.0: return a
	if t >= 1.0: return b
	var r = {}
	for k in a:
		var va = a[k]; var vb = b.get(k, va)
		if va is Array: r[k] = [va[0].lerp(vb[0], t), va[1].lerp(vb[1], t)]
		elif va is float: r[k] = lerpf(va, vb, t)
		else: r[k] = va.lerp(vb, t)
	return r

func _gk_target(now: float) -> Dictionary:
	var dir = sim.team_dir(p.team)
	# gemerkte Schussrichtung: seitlicher Versatz in Torwart-Sicht (+ = rechts vom Torwart)
	var lat = p.bf_dx * sin(yaw) + p.bf_dy * cos(yaw)
	if p.bf < 0.05: gk_side = 0.0
	elif abs(lat) > abs(gk_side) * 0.8 or gk_side == 0.0: gk_side = clamp(lat, -1.0, 1.0); gk_hgt = p.bf_h
	var base = _gk_pose("base", 1.0, 0.0)
	# kleine Seitschritte in der Grundstellung (Shuffle), Gewicht wandert
	var vlat = -(p.vx * F.x + p.vy * -F.z) if false else (p.vx * R.x + p.vy * R.z)
	if abs(vlat) > 0.25:
		gk_sh += abs(vlat) * 0.016 * 9.0
		var e = sin(gk_sh); var sd = sign(vlat)
		base.foot[0] += Vector3(0, max(0.0, e) * 0.03, sd * 0.04 * e)
		base.foot[1] += Vector3(0, max(0.0, -e) * 0.03, sd * 0.04 * -e)
	var idle = sin(now * 1.6 + p.num) * 0.01
	base.hip.y += idle
	if p.bf < 0.01: return base
	var a = abs(gk_side); var s = sign(gk_side) if a > 0.01 else 1.0
	var high = clamp((gk_hgt - 0.25) / 0.5, 0.0, 1.0)
	var down: Dictionary
	if s > 0 and a >= 0.3:
		# Schlägerseite: nur Knie + Schläger zum Pfosten (kein Block nach rechts)
		down = _mix_pose(_gk_pose("knee", s, high), _gk_pose("stock", s, high), clamp((a - 0.3) / 0.35, 0.0, 1.0))
	elif a < 0.3: down = _gk_pose("knee", s, high)
	elif a < 0.6: down = _mix_pose(_gk_pose("knee", s, high), _gk_pose("media", s, high), (a - 0.3) / 0.3)
	else: down = _mix_pose(_gk_pose("media", s, high), _gk_pose("pantalla", s, high), clamp((a - 0.6) / 0.25, 0.0, 1.0))
	# Runter = Fallen (beschleunigt, endet hart am Boden), hoch = kräftiger Abdruck, sanft auslaufend
	var t = p.bf
	if t >= gk_prev_bf: t = t * t * (1.6 - 0.6 * t)
	else: t = 1.0 - pow(1.0 - t, 2.0) * 0.0 + t * t * (3.0 - 2.0 * t) - t if false else t * t * (3.0 - 2.0 * t)
	gk_prev_bf = p.bf
	return _mix_pose(base, down, t)

func _gk_update(dt: float, now: float) -> void:
	var P = _gk_target(now)
	model.position = Vector3.ZERO
	# Becken
	var hp: Vector3 = P.hip
	var ml = w2l(hp.x, 0, hp.z) / scl
	sk.set_bone_pose_position(B.Hips, MMi * Vector3(hips_m.x + ml.x, hp.y / scl, hips_m.z + ml.z))
	var fwd_s = (MMi.basis * Vector3(0, 0, 1)).normalized()
	var rt: Vector3 = P.rot      # yaw (um oben, + = Beine zeigen nach rechts), roll (seitlich kippen), pitch (vor)
	sk.set_bone_pose_rotation(B.Hips, Quaternion(up_s, -rt.x) * Quaternion(fwd_s, rt.y) * Quaternion(lat_s, rt.z) * rq.Hips)
	# Wirbelsäule: Brust zum Schützen, Vorlage/Seitneigung aus "chest"
	var ch: Vector2 = P.chest
	var c = dir_w(sin(ch.x), cos(ch.x) * cos(ch.y), sin(ch.y)).normalized()
	var pu = dir_w(sin(rt.z), cos(rt.z), 0.0).normalized()
	aim_bone("Spine", pu.lerp(c, 0.55).normalized()); aim_bone("Spine1", pu.lerp(c, 0.85).normalized()); aim_bone("Spine2", c)
	aim_bone("Neck", dir_w(0.12, 1.0, ch.y * 0.3).normalized())
	# Oberkörper zum Schützen zurückdrehen, wenn das Becken zur Seite dreht
	_post_rot("Spine1", cdir["Spine1"], rt.x * 0.45)
	_post_rot("Spine2", cdir["Spine2"], rt.x * 0.4)
	# Blick zum Ball
	var ball = sim.ball
	var bx2 = ball.x - p.x; var by2 = ball.y - p.y
	var lk = clamp(wrap_pi(atan2(-by2, bx2) - yaw), -1.0, 1.0) if sim.hyp(bx2, by2) > 0.3 else 0.0
	look += (lk - look) * min(1.0, dt * 6)
	_post_rot("Head", head_up_l, look * 0.7)
	_post_rot("Head", head_lat_l, -ch.x * 0.6)
	# Beine: Knie-Ziel als Pol, Fuß als Ziel; Rollschuh-Ausrichtung je Pose
	var legs = [["LeftUpLeg", "LeftLeg", "LeftFoot"], ["RightUpLeg", "RightLeg", "RightFoot"]]
	for i in 2:
		var f: Vector3 = P.foot[i]; var kt: Vector3 = P.knee[i]
		var T = l2w(f.x, f.y, f.z)
		var hipw = _bone_world(legs[i][0])
		var K = l2w(kt.x, kt.y, kt.z)
		var pole = K - (hipw + T) * 0.5
		var knee = ik2(legs[i][0], legs[i][1], T, pole, len.leg1, len.leg2)
		var fo: Vector3 = P.fori[i]
		if foot_level.size() == 2: _set_foot(i, fo.x * TOE_SIGN, fo.y, fo.z)
		var kl = to_local(knee); var kw = Vector3(kl.z, kl.y, -kl.x)
		var fd = (kw - f); fd.y = 0.0
		# Schiene: oben übers Knie, unten bis auf den Rollschuh
		var lg = (kw - f).normalized()
		_place_pad(pads[i], kw + lg * 0.1 + Vector3(0.02, 0, 0), f - lg * 0.12 + Vector3(0.03, 0, 0))
	# Schläger: Rollhockey-Torwart legt ihn auf die flache Seite – der ganze Schläger liegt am Boden (Art. 30),
	# Spitze zeigt in Richtung "blade", der Bogen biegt zum Torwart hin, nur das Griffende hebt die Hand etwas an.
	var heel: Vector3 = P.heel; var bl: Vector2 = P.blade; bl = bl.normalized()
	var e1 = Vector3(bl.x, 0, bl.y)                       # Richtung Spitze (waagerecht)
	var back = Vector3(-bl.y, 0, bl.x)                    # waagerecht senkrecht zur Spitze …
	if back.x > 0: back = -back                           # … und zwar zum Torwart hin
	var lift: float = P.get("lift", 0.45)
	var e2 = (back + Vector3(0, lift, 0)).normalized()
	var e3 = e1.cross(e2).normalized()
	stick_mi.transform = Transform3D(Basis(w2l(e1.x, e1.y, e1.z), w2l(e2.x, e2.y, e2.z), w2l(e3.x, e3.y, e3.z)), w2l(heel.x, heel.y + 0.012, heel.z))
	var TT = heel + e1 * stick_top.x + e2 * stick_top.y
	var sdir = (TT - heel).normalized()
	var top = TT - sdir * 0.05
	# Arme: links Handschuh (Handfläche zum Schützen), rechts Schlägerhand
	var gl: Vector3 = P.glove
	ik2("LeftArm", "LeftForeArm", l2w(gl.x, gl.y, gl.z), dir_w(-0.4, -0.5, -0.7), len.arm1, len.arm2)
	var gu: Vector3 = P.gup
	aim_bone("LeftHand", dir_w(gu.x, gu.y, gu.z).normalized())
	# Polsterseite (Handrücken) zum Schützen: um die Fingerachse drehen
	var hb := _bone_world_basis(B.LeftHand)
	var info = hand_info[0]
	var fa: Vector3 = (hb * info.f_l).normalized()
	var bk: Vector3 = -(hb * info.n_l).normalized()
	var want = F - fa * F.dot(fa)
	if want.length() > 0.05:
		want = want.normalized()
		var bp = (bk - fa * bk.dot(fa)).normalized()
		_rot_world(B.LeftHand, fa, atan2(fa.dot(bp.cross(want)), bp.dot(want)))
	_curl(0, 0.15)
	var tw = l2w(top.x, top.y, top.z)
	ik2("RightArm", "RightForeArm", tw, dir_w(-0.3, -0.6, 0.7), len.arm1, len.arm2)
	_grip(1, tw, dir_w(sdir.x, sdir.y, sdir.z).normalized())
