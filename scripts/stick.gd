extends RefCounted
## Rollhockeyschläger als ein durchgehendes, gebogenes Stück (Regelwerk World Skate: Holz/Faser, max. 115 cm,
## muss durch einen 5-cm-Ring passen, 450–550 g). Form: gerader Schaft, enge Biegung an der Ferse, flache Kelle.
## Lokale Achsen: x = Richtung Kelle (Ferse -> Spitze), y = in der Schlägerebene, z = Dicke. Ursprung = Ferse am Boden.

const LIE := deg_to_rad(140.0)      # Winkel zwischen Schaft und Kelle
const BLADE := 0.2                   # Kellenlänge (m)
const ARC_R := 0.1                   # Biegeradius an der Ferse
const SHAFT := 0.8                   # gerader Schaft
const GRIP := 0.22                   # Griffband oben

static var cache := {}
static var shader: Shader = null

## Holzmaserung entlang des Schafts, gewickeltes Tape mit Überlappungskanten, Grafik in Vereinsfarbe (COLOR.a = Typ)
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
			float a = (u - 0.47) / 0.3;   // 0..1 über den Grafikbereich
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

static func shaft_dir() -> Vector2: return Vector2(cos(LIE), sin(LIE))
static func top_local() -> Vector3:
	var arc_end := Vector2(0, ARC_R) + ARC_R * Vector2(cos(-PI / 2 - (PI - LIE)), sin(-PI / 2 - (PI - LIE)))
	var t := arc_end + shaft_dir() * SHAFT
	return Vector3(t.x, t.y, 0)

static func mesh(team_col: Color) -> Mesh:
	var key = team_col.to_html()
	if cache.has(key): return cache[key]
	# Mittellinie von der Spitze bis zum Griff: [Punkt, Tangente, halbe Breite (in Ebene), halbe Dicke, Farbe]
	var pts := []
	var wood := Color("#c99558"); var tape := Color(0.08, 0.08, 0.08, 0.2); var tape2 := Color(0.9, 0.9, 0.9, 0.2)
	var n_blade := 10
	for i in n_blade + 1:
		var u := float(i) / n_blade
		var x := BLADE * (1.0 - u)
		var lift := 0.012 * pow(1.0 - u, 3.0)         # Spitze leicht aufgebogen
		var col := tape if int(u * 9.0) % 3 != 2 else tape2
		pts.append([Vector2(x, lift), Vector2(-1, 0), lerpf(0.022, 0.026, u), 0.0085, col])
	var arc_ang := PI - LIE
	var n_arc := 8
	for i in range(1, n_arc + 1):
		var u := float(i) / n_arc
		var phi := -PI / 2 - arc_ang * u
		var p := Vector2(0, ARC_R) + ARC_R * Vector2(cos(phi), sin(phi))
		var t := Vector2(sin(phi), -cos(phi))
		pts.append([p, t, lerpf(0.026, 0.0165, u), lerpf(0.0085, 0.0125, u), wood if u > 0.4 else tape])
	var start: Vector2 = pts[pts.size() - 1][0]
	var sd := shaft_dir()
	var n_sh := 32
	for i in range(1, n_sh + 1):
		var u := float(i) / n_sh
		var d := SHAFT * u
		var col := wood
		var knob := 1.0
		if d > SHAFT - GRIP: col = tape
		if d > SHAFT - 0.025: knob = 1.22                              # Tape-Knauf am Griffende
		elif d > 0.2 and d < 0.5: col = Color(team_col.r, team_col.g, team_col.b, 0.6)   # Grafik in Vereinsfarbe
		pts.append([start + sd * d, sd, 0.0165 * knob, 0.0128 * knob, col])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var SEG := 16
	var rings := []
	var arc := 0.0
	var prev = null
	for P in pts:
		if prev != null: arc += (P[0] - prev).length()
		prev = P[0]
		var c: Vector2 = P[0]; var t: Vector2 = P[1]
		var nrm := Vector2(-t.y, t.x)
		var ring := []
		for k in SEG:
			var a := TAU * k / SEG
			var ca := cos(a); var sa := sin(a)
			# abgerundetes Rechteck
			var x: float = sign(ca) * pow(abs(ca), 0.55) * P[2]
			var z: float = sign(sa) * pow(abs(sa), 0.55) * P[3]
			var pos := Vector3(c.x + nrm.x * x, c.y + nrm.y * x, z)
			ring.append([pos, P[4], Vector2(arc, float(k) / SEG)])
		rings.append(ring)
	for r in rings.size() - 1:
		for k in SEG:
			var a = rings[r][k]; var b = rings[r][(k + 1) % SEG]; var c2 = rings[r + 1][k]; var d = rings[r + 1][(k + 1) % SEG]
			for v in [a, b, c2, b, d, c2]:
				var uv: Vector2 = v[2]
				if v == b or v == d: uv.y = float(k + 1) / SEG
				st.set_color(v[1]); st.set_uv(uv); st.add_vertex(v[0])
	# Enden schließen
	for e in [0, rings.size() - 1]:
		var cen := Vector3.ZERO
		for v in rings[e]: cen += v[0]
		cen /= SEG
		for k in SEG:
			var a = rings[e][k]; var b = rings[e][(k + 1) % SEG]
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
