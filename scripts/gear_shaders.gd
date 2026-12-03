extends RefCounted
## Shader für Trikot (Seiten- und Ärmelstreifen, feine Webstruktur) und Handschuhe (echte Avatar-Hände mit Fingern).

const JERSEY = """
shader_type spatial;
uniform vec4 base : source_color = vec4(0.8, 0.1, 0.1, 1.0);
uniform vec4 trim : source_color = vec4(1.0);
void fragment() {
	float u = UV.x; float v = UV.y;
	vec3 c = base.rgb;
	// Rumpf: u 0..0.5 (Umfang), Seitenstreifen bei u=0 und u=0.25 ; Ärmel: u 0.5..1, Streifen außen
	float su = (u < 0.5) ? min(min(abs(u), abs(u - 0.25)), abs(u - 0.5)) : 1.0;
	float side = (u < 0.5 && v < 0.72) ? smoothstep(0.016, 0.012, su) : 0.0;
	float sl = (u >= 0.5) ? smoothstep(0.02, 0.014, min(abs(fract((u - 0.5) * 2.0) - 0.25), abs(fract((u - 0.5) * 2.0) - 0.75) + 1.0)) : 0.0;
	float yoke = (u >= 0.5) ? smoothstep(0.86, 0.9, v) : 0.0;   // Ärmelbündchen
	c = mix(c, trim.rgb, max(max(side, sl * 0.9), yoke));
	// feine Webstruktur
	float weave = sin(UV.x * 1800.0) * sin(UV.y * 900.0);
	ALBEDO = c * (0.96 + 0.04 * weave);
	ROUGHNESS = 0.8;
	SPECULAR = 0.3;
	RIM = 0.25; RIM_TINT = 0.6;
	NORMAL_MAP = normalize(vec3(0.5 + 0.06 * weave, 0.5 + 0.06 * weave, 1.0));
}
"""

const GLOVE = """
shader_type spatial;
render_mode cull_back;
uniform vec4 base : source_color = vec4(0.1, 0.1, 0.1, 1.0);
uniform vec4 palm : source_color = vec4(0.12, 0.12, 0.13, 1.0);
void fragment() {
	if (COLOR.r < 0.5) { discard; }
	// Handfläche (zeigt grob nach innen) etwas dunkler, Nähte durch leichte Variation
	float f = clamp(dot(NORMAL, vec3(0.0, -1.0, 0.0)) * 0.5 + 0.5, 0.0, 1.0);
	ALBEDO = mix(base.rgb, palm.rgb, smoothstep(0.55, 0.8, f) * 0.6);
	ROUGHNESS = 0.55;
	SPECULAR = 0.4;
	RIM = 0.2;
}
"""

static var jersey_shader: Shader
static var glove_shader: Shader
static var glove_mesh_cache := {}

static func jersey_mat(c1: Color, c2: Color) -> ShaderMaterial:
	if jersey_shader == null:
		jersey_shader = Shader.new(); jersey_shader.code = JERSEY
	var m := ShaderMaterial.new(); m.shader = jersey_shader
	m.set_shader_parameter("base", c1); m.set_shader_parameter("trim", c2)
	return m

static func glove_mat(c: Color) -> ShaderMaterial:
	if glove_shader == null:
		glove_shader = Shader.new(); glove_shader.code = GLOVE
	var m := ShaderMaterial.new(); m.shader = glove_shader
	m.set_shader_parameter("base", c); m.set_shader_parameter("palm", c.darkened(0.45))
	return m

## Kopie des Körper-Meshes mit Maske in der Vertexfarbe: 1 = Hand/Finger (Handschuh), 0 = Rest (wird ausgeblendet)
static func hand_mesh(mi: MeshInstance3D, sk: Skeleton3D) -> Mesh:
	if glove_mesh_cache.has("m"): return glove_mesh_cache.m
	var src: Mesh = mi.mesh
	var out := ArrayMesh.new()
	for s in src.get_surface_count():
		var a = src.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var b: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var per := b.size() / v.size()
		var cols := PackedColorArray(); cols.resize(v.size())
		for i in v.size():
			var hw := 0.0
			for k in per:
				var bi := b[i * per + k]
				var nm := mi.skin.get_bind_name(bi)
				if nm == "": nm = sk.get_bone_name(mi.skin.get_bind_bone(bi))
				if "Hand" in nm: hw += w[i * per + k]
			cols[i] = Color(1, 1, 1) if hw > 0.5 else Color(0, 0, 0)
		a[Mesh.ARRAY_COLOR] = cols
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	glove_mesh_cache.m = out
	return out
