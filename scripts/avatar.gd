extends RefCounted
## Realistische Spielerfiguren (Microsoft Rocketbox, MIT-Lizenz): Sportler mit echten Gesichtern, Haut- und Stofftexturen.
## Lädt das Modell, benennt das Biped-Skelett in Standardnamen um (Hips, Spine, LeftArm …) und färbt die Kleidung per Shader
## in Vereinsfarben um (Trikot, Hose, Stutzen, Handschuhe). Füße werden ausgeblendet, darüber sitzen die Rollschuhe.

const VARIANTS = [
	{"glb": "res://models/rb/Sports_Male_02.glb", "id": "m301", "alpha": false},
	{"glb": "res://models/rb/Sports_Male_04.glb", "id": "m026", "alpha": false},
	{"glb": "res://models/rb/Sports_Male_01.glb", "id": "m021", "alpha": false},
]

const BODY_SHADER = """
shader_type spatial;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform vec4 jersey : source_color = vec4(0.8, 0.1, 0.1, 1.0);
uniform vec4 shorts : source_color = vec4(0.07, 0.08, 0.1, 1.0);
uniform vec4 socks : source_color = vec4(0.8, 0.1, 0.1, 1.0);
uniform vec4 glove : source_color = vec4(0.15, 0.15, 0.17, 1.0);
uniform vec3 skin_tint = vec3(1.0);
uniform float keep_feet = 0.0;      // Schiedsrichter: echte Schuhe statt Rollschuhe
uniform vec4 shoe : source_color = vec4(0.05, 0.05, 0.06, 1.0);
uniform float bare_hands = 0.0;     // keine Handschuhe
uniform float legs_cloth = 0.0;     // lange Hose: Beine komplett Stoff
varying vec4 mask;
varying vec2 slv;
uniform float hem = 0.55;           // Ärmelsaum: Anteil der Oberarmlänge
void vertex() { mask = COLOR; slv = UV2; }
float skinness(vec3 c) {
	float mx = max(c.r, max(c.g, c.b)); float mn = min(c.r, min(c.g, c.b));
	float s = (mx - mn) / max(mx, 0.001);
	float hue_ok = step(c.b + 0.03, c.r) * step(c.g - 0.02, c.r);
	return hue_ok * smoothstep(0.1, 0.18, s) * (1.0 - smoothstep(0.72, 0.85, s)) * smoothstep(0.12, 0.2, mx);
}
void fragment() {
	if (mask.b > 0.5 && keep_feet < 0.5) { discard; }
	vec3 t = texture(albedo_tex, UV).rgb;
	float lum = dot(t, vec3(0.3, 0.59, 0.11));
	float sk = smoothstep(0.3, 0.55, skinness(t));
	if (legs_cloth > 0.5 && mask.a < 0.5 && mask.r < 0.5) { sk = 0.0; }
	// Trikot mit sauberer, gerader Ärmelkante: alles bis zum Saum ist Stoff
	if (slv.y > 0.5) {
		float w = max(fwidth(slv.x), 0.002);
		float cloth_m = 1.0 - smoothstep(hem - w, hem + w, slv.x);
		sk = mix(sk, 0.0, cloth_m);
		// Saum leicht abgesetzt
		lum *= 1.0 - 0.25 * (1.0 - smoothstep(0.0, 0.03, abs(slv.x - hem + 0.02))) * cloth_m;
	}
	vec3 cloth;
	if (mask.a > 0.5) { cloth = jersey.rgb * (0.92 + 0.16 * lum); }
	else if (mask.g > 0.5) { cloth = socks.rgb * (0.9 + 0.2 * lum); }
	else { cloth = shorts.rgb * (0.85 + 0.3 * lum); }
	vec3 c = mix(cloth, t * skin_tint, sk);
	if (mask.r > 0.5 && bare_hands < 0.5) { c = glove.rgb * (0.8 + 0.4 * lum); sk = 0.0; }
	if (mask.b > 0.5) { c = shoe.rgb * (0.7 + 0.6 * lum); sk = 0.0; }
	ALBEDO = c;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = 1.0;
	ROUGHNESS = mix(0.82, 0.5, sk);
	SPECULAR = mix(0.3, 0.45, sk);
	SSS_STRENGTH = 0.25 * sk;
	RIM = 0.15; RIM_TINT = 0.5;
}
"""

const MAP = {
	"Bip01 Pelvis": "Hips", "Bip01 Spine": "Spine", "Bip01 Spine1": "Spine1", "Bip01 Spine2": "Spine2", "Bip01 Neck": "Neck", "Bip01 Head": "Head",
	"Bip01 L Clavicle": "LeftShoulder", "Bip01 L UpperArm": "LeftArm", "Bip01 L Forearm": "LeftForeArm", "Bip01 L Hand": "LeftHand",
	"Bip01 R Clavicle": "RightShoulder", "Bip01 R UpperArm": "RightArm", "Bip01 R Forearm": "RightForeArm", "Bip01 R Hand": "RightHand",
	"Bip01 L Thigh": "LeftUpLeg", "Bip01 L Calf": "LeftLeg", "Bip01 L Foot": "LeftFoot", "Bip01 L Toe0": "LeftToeBase",
	"Bip01 R Thigh": "RightUpLeg", "Bip01 R Calf": "RightLeg", "Bip01 R Foot": "RightFoot", "Bip01 R Toe0": "RightToeBase",
}
const FMAP = {"0": "Thumb", "1": "Index", "2": "Middle", "3": "Ring", "4": "Pinky"}

static var shader: Shader
static var cache := {}   # je Variante: {mesh, skin_renamed}

static func std_name(n: String) -> String:
	if MAP.has(n): return MAP[n]
	if n.begins_with("mixamorig_"): return n.substr(10)
	if n.begins_with("mixamorig:"): return n.substr(10)
	# Finger: "Bip01 L Finger21" -> LeftHandMiddle2
	var re := RegEx.new(); re.compile("^Bip01 ([LR]) Finger(\\d)(\\d?)$")
	var m := re.search(n)
	if m:
		var side = "Left" if m.get_string(1) == "L" else "Right"
		var seg = 1 if m.get_string(3) == "" else int(m.get_string(3)) + 1
		return side + "Hand" + FMAP[m.get_string(2)] + str(seg)
	return n

## Erzeugt die Figur. Rückgabe: {model, sk, M (Skelett-Raum -> Modell-Raum), mi, mat_body}
static func create(parent: Node3D, variant: int, colors: Dictionary) -> Dictionary:
	var V = VARIANTS[variant % VARIANTS.size()]
	var model: Node3D = load(V.glb).instantiate()
	var sk: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	for i in sk.get_bone_count():
		var nn = std_name(sk.get_bone_name(i))
		if nn != sk.get_bone_name(i): sk.set_bone_name(i, nn)
	var mi: MeshInstance3D = null
	for c in sk.get_children():
		if c is MeshInstance3D: mi = c
	# Skin-Bindungen umbenennen (vor dem Einhängen, damit das Skelett sie gleich richtig zuordnet)
	var skin: Skin = mi.skin
	for b in skin.get_bind_count():
		var nb = std_name(skin.get_bind_name(b))
		if nb != skin.get_bind_name(b): skin.set_bind_name(b, nb)
	parent.add_child(model)
	var key = V.id
	if not cache.has(key):
		cache[key] = {"mesh": _masked_mesh(mi, sk, model), "skin": skin}
	mi.skin = cache[key].skin
	mi.mesh = cache[key].mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if shader == null:
		shader = Shader.new(); shader.code = BODY_SHADER
	var body := ShaderMaterial.new(); body.shader = shader
	body.set_shader_parameter("albedo_tex", load("res://models/rb/%s_body_color.jpg" % V.id))
	body.set_shader_parameter("normal_tex", load("res://models/rb/%s_body_normal.jpg" % V.id))
	body.set_shader_parameter("jersey", colors.jersey); body.set_shader_parameter("shorts", colors.shorts)
	body.set_shader_parameter("socks", colors.socks); body.set_shader_parameter("glove", colors.glove)
	body.set_shader_parameter("skin_tint", colors.get("skin", Vector3.ONE))
	if colors.has("shoe"):
		body.set_shader_parameter("keep_feet", 1.0); body.set_shader_parameter("shoe", colors.shoe)
	if colors.get("bare_hands", false): body.set_shader_parameter("bare_hands", 1.0)
	if colors.get("legs_cloth", false): body.set_shader_parameter("legs_cloth", 1.0)
	var head := StandardMaterial3D.new()
	head.albedo_texture = load("res://models/rb/%s_head_color%s" % [V.id, "_a.png" if V.alpha else ".jpg"])
	head.normal_enabled = true; head.normal_texture = load("res://models/rb/%s_head_normal.jpg" % V.id)
	head.roughness = 0.5; head.subsurf_scatter_enabled = true; head.subsurf_scatter_strength = 0.25
	head.albedo_color = Color(colors.get("skin", Vector3.ONE).x, colors.get("skin", Vector3.ONE).y, colors.get("skin", Vector3.ONE).z)
	if V.alpha:
		head.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR; head.alpha_scissor_threshold = 0.4
		head.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.set_surface_override_material(0, body)
	if mi.mesh.get_surface_count() > 1: mi.set_surface_override_material(1, head)
	var M: Transform3D = model.global_transform.affine_inverse() * sk.global_transform
	return {"model": model, "sk": sk, "M": M, "mi": mi, "body": body}

## Kopie des Körper-Meshes mit Maske je Vertex (COLOR): r = Hand (Handschuh), g = Unterschenkel (Stutzen),
## b = Fuß (ausblenden), a = Oberkörper/Arme (Trikot). Rest = Hose.
static func _masked_mesh(mi: MeshInstance3D, sk: Skeleton3D, model: Node3D) -> Mesh:
	var src: Mesh = mi.mesh
	var out := ArrayMesh.new()
	var M: Transform3D = model.global_transform.affine_inverse() * sk.global_transform
	# Mesh-Raum -> Modell-Raum über die Skin-Bindung (Mesh-Transform zählt bei Skinning nicht)
	var b0 := sk.find_bone(std_name(mi.skin.get_bind_name(0)))
	var mesh_to_model: Transform3D = M * sk.get_bone_global_rest(b0) * mi.skin.get_bind_pose(0)
	# Schulter- und Ellbogenpunkte (Modell-Raum) für eine saubere, gerade Ärmelkante
	var arm_seg := {}
	for side in ["Left", "Right"]:
		var ia := sk.find_bone(side + "Arm"); var ib := sk.find_bone(side + "ForeArm")
		if ia >= 0 and ib >= 0:
			arm_seg[side] = [M * sk.get_bone_global_rest(ia).origin, M * sk.get_bone_global_rest(ib).origin]
	for s in src.get_surface_count():
		var a = src.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var b: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var per: int = b.size() / maxi(1, v.size())
		var cols := PackedColorArray(); cols.resize(v.size())
		var uv2 := PackedVector2Array(); uv2.resize(v.size())
		for i in v.size():
			var acc := {"hand": 0.0, "calf": 0.0, "foot": 0.0, "upper": 0.0, "low": 0.0, "torso": 0.0, "neck": 0.0, "fore": 0.0}
			for k in per:
				var nm := std_name(mi.skin.get_bind_name(b[i * per + k]))
				var ww := w[i * per + k]
				# Trikot mit Ärmeln erzwingen: Rumpf, Schulter, Oberarm sind Stoff (auch bei Vorlagen mit Trägershirt)
				if nm.begins_with("Spine") or nm.ends_with("Shoulder") or nm == "LeftArm" or nm == "RightArm": acc.torso += ww
				if nm == "Neck" or nm == "Head": acc.neck += ww
				if nm.ends_with("ForeArm"): acc.fore += ww
				if "Hand" in nm: acc.hand += ww
				elif nm.ends_with("Foot") or nm.ends_with("ToeBase"): acc.foot += ww
				elif nm.ends_with("Leg") and not nm.ends_with("UpLeg"): acc.calf += ww
				elif nm.begins_with("Spine") or nm == "Neck" or nm.ends_with("Shoulder") or nm.ends_with("Arm"): acc.upper += ww
				else: acc.low += ww
			var y := (mesh_to_model * v[i]).y
			var r := 1.0 if acc.hand > 0.5 else 0.0
			var bb := 1.0 if ((acc.foot > 0.3 and y < 0.2) or (acc.calf + acc.foot > 0.5 and y < 0.175)) else 0.0      # alles im Rollschuh-Schaft unsichtbar
			var g := 1.0 if acc.calf + acc.foot > 0.5 else 0.0
			var up := 1.0 if (acc.upper > acc.low or (y > 0.98 and acc.low < 0.9 and s == 0) or (y > 1.0 and s == 0)) else 0.0
			if g > 0.5: up = 0.0
			# Ärmel: t = Position entlang des Oberarms (0 = Schulter, 1 = Ellbogen)
			var t := 0.0; var garment := 0.0
			if s == 0 and up > 0.5 and acc.neck < 0.15 and r < 0.5:
				garment = 1.0
				var pm := mesh_to_model * v[i]
				var sd := "Left" if pm.x * (arm_seg["Left"][0].x if arm_seg.has("Left") else 1.0) > 0 else "Right"
				if arm_seg.has(sd):
					var A: Vector3 = arm_seg[sd][0]; var Bv: Vector3 = arm_seg[sd][1]
					t = clamp((pm - A).dot(Bv - A) / (Bv - A).length_squared(), -1.0, 3.0)
			uv2[i] = Vector2(t, garment)
			cols[i] = Color(r, g, bb, up)
		a[Mesh.ARRAY_COLOR] = cols
		a[Mesh.ARRAY_TEX_UV2] = uv2
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return out


# ---------- Neue Spieler aus MakeHuman (tools/build_human.py, CC0) ----------
# Getrennte Meshes: BODY (Haut), JERSEY + SHORTS (echte Kleidung mit Falten, weiß -> Vereinsfarbe), HAIR, EYES, BROWS
const MH_COUNT := 6
const MH_BODY_SHADER = """
shader_type spatial;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 skin_tint = vec3(1.0);
uniform vec4 socks : source_color = vec4(0.8, 0.1, 0.1, 1.0);
uniform vec4 glove : source_color = vec4(0.15, 0.15, 0.17, 1.0);
uniform float bare_hands = 0.0;
varying vec4 mask;
void vertex() { mask = COLOR; }
void fragment() {
	if (mask.b > 0.5) { discard; }               // Füße: darüber sitzen die Rollschuhe
	vec3 t = texture(albedo_tex, UV).rgb;
	vec3 c = t * skin_tint; float sk = 1.0;
	float lum = dot(t, vec3(0.3, 0.59, 0.11));
	if (mask.g > 0.5) { c = socks.rgb * (0.85 + 0.3 * lum); sk = 0.0; }        // Stutzen
	if (mask.r > 0.5 && bare_hands < 0.5) { c = glove.rgb * (0.75 + 0.5 * lum); sk = 0.0; }  // Handschuhe
	ALBEDO = c;
	ROUGHNESS = mix(0.85, 0.55, sk);
	SPECULAR = mix(0.25, 0.4, sk);
	SSS_STRENGTH = 0.3 * sk;
	RIM = 0.12; RIM_TINT = 0.5;
}
"""
static var mh_shader: Shader
static var cloth_shader: Shader
## Stoff: Polyester-Trikot. Vertex-Farbe R = wie frei der Stoff ist (0 am Körper, 1 am Saum, aus build_human.py).
## vel = Geschwindigkeit im Modellraum (vom Spiel gesetzt): Saum bleibt hinter der Bewegung zurück und hebt sich etwas,
## dazu feines Flattern, das mit dem Tempo zunimmt; acc = Beschleunigung (Trägheit beim Antritt/Bremsen).
const CLOTH_SHADER = """
shader_type spatial;
render_mode cull_disabled;
uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D normal_tex : hint_normal;
uniform float use_normal = 0.0;
uniform vec3 vel = vec3(0.0);
uniform vec3 acc = vec3(0.0);
uniform float amount = 1.0;
uniform float phase = 0.0;
void vertex() {
	float w = COLOR.r * amount;
	float sp = length(vel);
	vec3 drag = -vel * 0.010 - acc * 0.004;
	drag.y += sp * 0.0035;
	float t = TIME * (7.0 + sp * 1.2) + phase;
	vec3 flut = vec3(sin(t + VERTEX.x * 23.0 + VERTEX.z * 17.0), 0.35 * sin(t * 1.3 + VERTEX.x * 31.0), cos(t * 0.9 + VERTEX.z * 21.0 + VERTEX.y * 9.0));
	VERTEX += (clamp(drag, vec3(-0.06), vec3(0.06)) + flut * (0.0015 + 0.0016 * min(sp, 8.0))) * w;
}
void fragment() {
	ALBEDO = albedo.rgb;
	ROUGHNESS = 0.8;
	SPECULAR = 0.3;
	if (use_normal > 0.5) { NORMAL_MAP = texture(normal_tex, UV).rgb; NORMAL_MAP_DEPTH = 1.0; }
	BACKLIGHT = vec3(0.05);
}
"""

const MH_GK_COUNT := 2
static func create_mh(parent: Node3D, variant: int, colors: Dictionary, goalie := false) -> Dictionary:
	var v := variant % (MH_GK_COUNT if goalie else MH_COUNT)
	var model: Node3D = load(("res://models/mh/g%d.glb" if goalie else "res://models/mh/p%d.glb") % v).instantiate()
	var sk: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	for i in sk.get_bone_count():
		var nn = std_name(sk.get_bone_name(i))
		if nn != sk.get_bone_name(i): sk.set_bone_name(i, nn)
	var parts := {}
	for c in sk.get_children():
		if c is MeshInstance3D:
			parts[String(c.name)] = c
			var skin: Skin = c.skin
			if skin != null and not skin.has_meta("renamed"):
				for b in skin.get_bind_count():
					var nb = std_name(skin.get_bind_name(b))
					if nb != skin.get_bind_name(b): skin.set_bind_name(b, nb)
				skin.set_meta("renamed", true)
	parent.add_child(model)
	var body: MeshInstance3D = parts["BODY"]
	var key = ("gk%d" if goalie else "mh%d") % v
	var src_mat: Material = body.mesh.surface_get_material(0)
	if not cache.has(key):
		cache[key] = {"mesh": _masked_mesh(body, sk, model), "tex": src_mat.albedo_texture if src_mat is BaseMaterial3D else null}
	body.mesh = cache[key].mesh
	if mh_shader == null:
		mh_shader = Shader.new(); mh_shader.code = MH_BODY_SHADER
	var bm := ShaderMaterial.new(); bm.shader = mh_shader
	bm.set_shader_parameter("albedo_tex", cache[key].tex)
	bm.set_shader_parameter("skin_tint", colors.get("skin", Vector3.ONE))
	bm.set_shader_parameter("socks", colors.socks); bm.set_shader_parameter("glove", colors.glove)
	if colors.get("bare_hands", false): bm.set_shader_parameter("bare_hands", 1.0)
	body.set_surface_override_material(0, bm)
	# Trikot und Hose: Stoff mit Falten (Normal-/AO-Map aus MakeHuman), Farbe vom Verein.
	# Feldspieler: Stoff-Shader – Saum und Hosenbeine schwingen nach (Fahrtwind, Trägheit), oben bleibt der Stoff am Körper.
	var cloth := []
	for pn in ["JERSEY", "SHORTS"]:
		var mi: MeshInstance3D = parts.get(pn)
		if mi == null: continue
		var m0 = mi.mesh.surface_get_material(0)
		var col: Color = colors.jersey if pn == "JERSEY" else colors.shorts
		if not goalie:
			if cloth_shader == null:
				cloth_shader = Shader.new(); cloth_shader.code = CLOTH_SHADER
			var cm := ShaderMaterial.new(); cm.shader = cloth_shader
			cm.set_shader_parameter("albedo", col)
			if m0 is StandardMaterial3D and m0.normal_texture != null:
				cm.set_shader_parameter("normal_tex", m0.normal_texture); cm.set_shader_parameter("use_normal", 1.0)
			cm.set_shader_parameter("amount", 1.0 if pn == "JERSEY" else 0.7)
			mi.set_surface_override_material(0, cm)
			cloth.append([mi, cm])
			continue
		var m: StandardMaterial3D = (m0.duplicate() if m0 is StandardMaterial3D else StandardMaterial3D.new())
		m.albedo_texture = null
		m.albedo_color = col
		m.roughness = 0.78; m.metallic = 0.0
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.set_surface_override_material(0, m)
	# Rollschuhe sind Teil der Figur (Stiefel am Fuß, Schaft folgt dem Schienbein): Panel, Rollen, Dämpfer einfärben
	for pn in ["SKATE_L", "SKATE_R"]:
		var si_: MeshInstance3D = parts.get(pn)
		if si_ == null: continue
		for si in si_.mesh.get_surface_count():
			var sm = si_.mesh.surface_get_material(si)
			if not (sm is StandardMaterial3D): continue
			var nm := String(sm.resource_name); var c = null
			if nm.begins_with("TEAM"): c = colors.socks
			elif nm.begins_with("WHEEL"): c = colors.get("wheel", Color("#f2d16b"))
			elif nm.begins_with("CUSHION"): c = Color(colors.socks).lightened(0.1)
			if c != null:
				var d: StandardMaterial3D = sm.duplicate(); d.albedo_color = c
				si_.set_surface_override_material(si, d)
	# Handschuhe und Knieschoner sind Teil der Figur (verformen sich mit Fingern/Knie): nur einfärben
	for pn in ["GLOVE_L", "GLOVE_R", "KNEE_L", "KNEE_R"]:
		var gi: MeshInstance3D = parts.get(pn)
		if gi == null: continue
		for si in gi.mesh.get_surface_count():
			var sm = gi.mesh.surface_get_material(si)
			if sm is StandardMaterial3D and String(sm.resource_name).begins_with("TEAM"):
				var d: StandardMaterial3D = sm.duplicate()
				d.albedo_color = colors.glove if pn.begins_with("GLOVE") else colors.socks
				gi.set_surface_override_material(si, d)
		if pn.begins_with("GLOVE") and colors.get("bare_hands", false): gi.visible = false
	var M: Transform3D = model.global_transform.affine_inverse() * sk.global_transform
	return {"model": model, "sk": sk, "M": M, "mi": body, "body": bm, "parts": parts, "cloth": cloth}
