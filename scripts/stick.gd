extends RefCounted
## Rollhockeyschläger (World Skate, Reglamento Técnico Art. 9.6): Holz/Kunststoff, 90–115 cm entlang der Außenkurve,
## max. 500 g, muss durch einen Ring von 5 cm passen, unten flach. Anders als beim Eishockey keine abgeknickte Kelle:
## gerader Schaft, der untere Teil biegt sich in einem weichen Bogen ("cullera"), beide Seiten flach und bespielbar.
## Torwart darf ein eigenes Modell nehmen: hier kürzer, unten breiter.
## Lokale Achsen: x = Richtung Spitze, y = in der Schlägerebene nach oben, z = Dicke. Ursprung = Ferse (wo der Bogen beginnt) am Boden.

const TIP := 0.10        # flaches Endstück am Boden (m)
const CURVE_R := 0.32    # Radius des Bogens
const CURVE_DEG := 50.0  # so weit dreht der Bogen bis in den Schaft
const LEN := 1.08        # Gesamtlänge entlang der Außenkurve (Feldspieler); Regel 90–115 cm. Vorher 1,0 m -> Arme mussten sich ganz durchstrecken
const GK_LEN := 0.92

static var cache := {}
static var shader: Shader = null
static var LIE := 0.0     # Winkel Ferse->Griff zur Spitzenrichtung (Feldspieler); wird beim Laden berechnet

static func _static_init() -> void:
	LIE = lie(false)

static func _shaft_len(gk: bool) -> float:
	return (GK_LEN if gk else LEN) - TIP - CURVE_R * deg_to_rad(CURVE_DEG)

## Mittellinie von der Spitze zum Griff: Liste [Punkt (x, y), Tangente, Bogenlänge ab Spitze]
static func centerline(gk: bool) -> Array:
	var out := []
	var n_tip := 8
	for i in n_tip + 1:
		var u := float(i) / n_tip
		var x := TIP * (1.0 - u)
		var lift := 0.008 * pow(1.0 - u, 2.5)          # Spitze minimal aufgebogen
		out.append([Vector2(x, lift), Vector2(-1, 0), TIP * u])
	var turn := deg_to_rad(CURVE_DEG)
	var c := Vector2(0, CURVE_R)                        # Kreismittelpunkt über der Ferse
	var n_arc := 18
	for i in range(1, n_arc + 1):
		var u := float(i) / n_arc
		var a := turn * u
		var p := c + CURVE_R * Vector2(-sin(a), -cos(a))
		var t := Vector2(-cos(a), sin(a))
		out.append([p, t, TIP + CURVE_R * a])
	var p0: Vector2 = out[out.size() - 1][0]
	var sd := Vector2(-cos(turn), sin(turn))
	var sl := _shaft_len(gk)
	var n_sh := 26
	for i in range(1, n_sh + 1):
		var d := sl * float(i) / n_sh
		out.append([p0 + sd * d, sd, TIP + CURVE_R * turn + d])
	return out

static func top_local(gk := false) -> Vector3:
	var cl := centerline(gk)
	var t: Vector2 = cl[cl.size() - 1][0]
	return Vector3(t.x, t.y, 0)

static func lie(gk := false) -> float:
	var t := top_local(gk)
	return atan2(t.y, t.x)

const SHADER = """
shader_type spatial;
render_mode cull_disabled;
varying vec4 vc;
void vertex() { vc = COLOR; }
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void fragment() {
	float u = UV.x; float v = UV.y;
	vec3 c = vc.rgb; float rough = 0.35; float cc = 0.5;
	if (vc.a < 0.4) {
		// Tape: Wicklung ca. 2,5 cm, Kante dunkler, Stoffstruktur
		float w = fract(u * 40.0 + v * 1.0);
		float edge = smoothstep(0.0, 0.06, w) * smoothstep(1.0, 0.9, w);
		c *= 0.78 + 0.22 * edge;
		c *= 0.93 + 0.07 * n(vec2(u * 900.0, v * 60.0));
		rough = 0.85; cc = 0.0;
	} else {
		// Holz: lange Fasern entlang des Schafts
		float g = n(vec2(u * 7.0, v * 9.0)) * 4.0 + v * 22.0;
		float ring = smoothstep(0.35, 0.65, abs(fract(g) - 0.5) * 2.0);
		vec3 wood = mix(vec3(0.62, 0.40, 0.20), vec3(0.78, 0.56, 0.32), ring);
		wood *= 0.92 + 0.08 * n(vec2(u * 300.0, v * 40.0));
		if (vc.a < 0.8) {
			// Grafik: Vereinsfarbe mit weißen Schrägstreifen und schwarzer Kontur
			// lackierter Abschnitt in Vereinsfarbe, je ein weißer und schwarzer Zierstreifen an den Enden
			float a = (u - 0.56) / 0.28;   // 0..1 über den Grafikbereich
			vec3 g2 = vc.rgb * (0.9 + 0.1 * n(vec2(u * 200.0, v * 30.0)));
			if (abs(a - 0.06) < 0.025 || abs(a - 0.94) < 0.025) g2 = vec3(0.93);
			if (abs(a - 0.12) < 0.012 || abs(a - 0.88) < 0.012) g2 = vec3(0.04);
			c = g2;
		} else {
			c = wood;
		}
		rough = 0.3; cc = 0.6;
	}
	ALBEDO = c; ROUGHNESS = rough; CLEARCOAT = cc; CLEARCOAT_ROUGHNESS = 0.2;
}
"""


static func mesh(team_col: Color, gk := false) -> Mesh:
	var key = team_col.to_html() + ("gk" if gk else "")
	if cache.has(key): return cache[key]
	var cl := centerline(gk)
	var tape := Color(0.07, 0.07, 0.075, 0.2); var wood := Color("#c99558")
	var total: float = cl[cl.size() - 1][2]
	var curve_end := TIP + CURVE_R * deg_to_rad(CURVE_DEG)
	var bw := 0.03 if gk else 0.0215        # halbe Höhe der flachen Kelle (in der Schlägerebene)
	var pts := []
	for P in cl:
		var s: float = P[2]
		var k := clampf((s - curve_end + 0.06) / 0.16, 0.0, 1.0)     # 0 = flache Kelle, 1 = runder Schaft
		k = k * k * (3.0 - 2.0 * k)
		var hw := lerpf(bw, 0.0152, k)
		var ht := lerpf(0.0085, 0.0122, k)
		if s < 0.025: hw *= sqrt(max(0.0, 1.0 - pow((0.025 - s) / 0.025, 2.0))) * 0.6 + 0.4   # runde Spitze
		var d := total - s
		var col := wood
		if s < curve_end + 0.02: col = tape                                # Kelle und Bogen mit Stoffband umwickelt
		elif d < 0.2: col = tape                                           # Griffband
		elif s > curve_end + 0.15 and s < curve_end + 0.43: col = Color(team_col.r, team_col.g, team_col.b, 0.6)
		var knob := 1.22 if d < 0.022 else 1.0                             # Tape-Knauf am Griffende
		pts.append([P[0], P[1], hw * knob, ht * knob, col])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var SEG := 14
	var rings := []
	var arc := 0.0
	var prev = null
	for P in pts:
		if prev != null: arc += (P[0] - prev).length()
		prev = P[0]
		var c: Vector2 = P[0]; var t: Vector2 = P[1]
		var nrm := Vector2(-t.y, t.x)
		var ring := []
		for kk in SEG:
			var a := TAU * kk / SEG
			var ca := cos(a); var sa := sin(a)
			var x: float = sign(ca) * pow(abs(ca), 0.45) * P[2]
			var z: float = sign(sa) * pow(abs(sa), 0.45) * P[3]
			ring.append([Vector3(c.x + nrm.x * x, c.y + nrm.y * x, z), P[4], Vector2(arc, float(kk) / SEG)])
		rings.append(ring)
	for r in rings.size() - 1:
		for kk in SEG:
			var a = rings[r][kk]; var b = rings[r][(kk + 1) % SEG]; var c2 = rings[r + 1][kk]; var d = rings[r + 1][(kk + 1) % SEG]
			for v in [a, b, c2, b, d, c2]:
				var uv: Vector2 = v[2]
				if v == b or v == d: uv.y = float(kk + 1) / SEG
				st.set_color(v[1]); st.set_uv(uv); st.add_vertex(v[0])
	for e in [0, rings.size() - 1]:
		var cen := Vector3.ZERO
		for v in rings[e]: cen += v[0]
		cen /= SEG
		for kk in SEG:
			var a = rings[e][kk]; var b = rings[e][(kk + 1) % SEG]
			var tri = [a[0], b[0], cen] if e == 0 else [b[0], a[0], cen]
			for v in tri:
				st.set_color(a[1]); st.set_uv(a[2]); st.add_vertex(v)
	st.generate_normals()
	var m := st.commit()
	if shader == null:
		shader = Shader.new(); shader.code = SHADER
	var mat := ShaderMaterial.new(); mat.shader = shader
	m.surface_set_material(0, mat)
	cache[key] = m
	return m
