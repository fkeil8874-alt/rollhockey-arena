extends Node3D
## Halle: weißer Boden mit Linien, Banden mit runden Ecken, Regel-Tore mit Netz, Tribünen mit Publikum, Hallenlicht.

const W := 40.0
const H := 20.0
const CR := 3.0
const GL := 3.0
const GOAL_W := 1.70
const GOAL_H := 1.05
const GOAL_D := 0.92
const BOARD_H := 1.0

var low_quality := false

func build(lowq: bool) -> void:
	low_quality = lowq
	_environment()
	_floor()
	_boards()
	_goal(0)
	_goal(1)
	_stands()
	if low_quality: _merge_static()

## Handy: alle festen Hallenteile mit gleichem Material zu EINEM Mesh zusammenfassen.
## Aus ~200 einzelnen Draw-Calls werden so ein paar wenige. Schatten werfen sie dann nicht mehr
## (nur Spieler und Ball), das halbiert die Arbeit im Schatten-Durchgang zusätzlich.
func _merge_static() -> void:
	var groups := {}
	var victims := []
	var stack: Array = get_children()
	while stack.size() > 0:
		var n = stack.pop_back()
		stack.append_array(n.get_children())
		if not (n is MeshInstance3D) or n.mesh == null or not n.visible or n.skeleton != NodePath(""): continue
		if n.mesh is ArrayMesh and n.mesh.get_blend_shape_count() > 0: continue
		var xf: Transform3D = global_transform.affine_inverse() * n.global_transform
		var ok := true
		var parts := []
		for si in n.mesh.get_surface_count():
			var mat = n.material_override
			if mat == null: mat = n.get_surface_override_material(si)
			if mat == null: mat = n.mesh.surface_get_material(si)
			if n.mesh is ArrayMesh and n.mesh.surface_get_primitive_type(si) != Mesh.PRIMITIVE_TRIANGLES: ok = false; break
			var arr = n.mesh.surface_get_arrays(si)
			var fmt := ""
			for ai in [Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
				fmt += "1" if arr[ai] != null and arr[ai].size() > 0 else "0"
			parts.append(["%d|%d|%s" % [mat.get_instance_id() if mat else 0, n.layers, fmt], mat, si])
		if not ok: continue
		for pp in parts:
			if not groups.has(pp[0]): groups[pp[0]] = {"mat": pp[1], "layers": n.layers, "items": []}
			groups[pp[0]].items.append([n.mesh, pp[2], xf])
		victims.append(n)
	var before := victims.size()
	for k in groups:
		var g = groups[k]
		var am := ArrayMesh.new()
		var st := SurfaceTool.new()
		var count := 0
		for it in g.items:
			if count == 0: st.begin(Mesh.PRIMITIVE_TRIANGLES)
			st.append_from(it[0], it[1], it[2]); count += 1
			if count >= 400:   # nicht zu große Brocken, damit Kamera-Culling noch greift
				st.commit(am); st = SurfaceTool.new(); count = 0
		if count > 0: st.commit(am)
		var mi := MeshInstance3D.new()
		mi.mesh = am; mi.material_override = g.mat; mi.layers = g.layers
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	for v in victims:
		v.get_parent().remove_child(v); v.queue_free()
	print("Halle zusammengefasst: %d Teile -> %d Meshes" % [before, groups.size()])

func _mat(c, rough := 0.6, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(c); m.roughness = rough; m.metallic = metal
	return m

func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#07090f")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#d4dcef")
	env.ambient_light_energy = 0.32
	env.reflected_light_source = Environment.REFLECTION_SOURCE_BG
	# TV-Look: AgX-Tonemapping (weiche Lichter, satte Farben), leichtes Bloom an Lampen und Glanzlichtern
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 1.15
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.1
	env.adjustment_saturation = 1.06
	env.fog_enabled = true                       # leichter Dunst in der Halle (Tiefe)
	env.fog_light_color = Color("#232c40")
	env.fog_density = 0.0035
	if not low_quality:
		env.ssao_enabled = true
		env.ssao_radius = 0.7
		env.ssao_intensity = 1.6
		env.ssao_detail = 0.8
		env.ssr_enabled = true
		env.ssr_max_steps = 64
		env.ssr_fade_in = 0.1
		env.ssr_fade_out = 1.5
		env.ssr_depth_tolerance = 0.25
		env.ssil_enabled = true
		env.ssil_intensity = 0.8
		env.sdfgi_enabled = false
		env.sdfgi_use_occlusion = true
		env.sdfgi_cascades = 3
		env.sdfgi_min_cell_size = 0.25
		env.sdfgi_energy = 0.7
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	# Hauptlicht von oben (scharfer Schatten)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-74, 18, 0)
	sun.light_energy = 0.55
	sun.light_color = Color("#fff3e2")
	sun.shadow_enabled = true
	sun.shadow_blur = 1.2
	sun.shadow_opacity = 0.85
	sun.directional_shadow_max_distance = 60.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	add_child(sun)
	# Flutlicht-Reihen unter dem Dach: wie in echten Hallen kommt Licht aus vielen Richtungen,
	# jeder Spieler wirft mehrere schwache Schatten (typischer TV-Look)
	# Handy-Stufe: keine Strahler (jeder kostet auf dem ganzen Boden Rechenzeit) – dafür helleres Haupt- und Umgebungslicht
	if low_quality:
		sun.light_energy = 0.72
		env.ambient_light_energy = 0.42
		env.glow_enabled = false
		env.fog_enabled = false
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		sun.directional_shadow_max_distance = 35.0
	var nx := 0 if low_quality else 6
	var nz := 3
	for i in nx:
		for j in nz:
			var l := SpotLight3D.new()
			var lx := W * (0.5 + (i - (nx - 1) * 0.5) * 0.19)
			var lz := H * (0.5 + (j - 1) * 0.46)
			l.position = Vector3(lx, 14.0, lz)
			l.look_at_from_position(l.position, Vector3(lx + (W / 2 - lx) * 0.25, 0, lz + (H / 2 - lz) * 0.35))
			l.spot_range = 26.0
			l.spot_angle = 42.0
			l.spot_attenuation = 0.6
			l.light_energy = 1.1
			l.light_color = Color("#fff8ee")
			l.light_specular = 0.9 if j == 0 else 0.25    # Lampen über der Kameraseite spiegeln weniger (keine hellen Flecken unten im Bild)
			if not low_quality and j != 1 and (i == 1 or i == 4):
				l.shadow_enabled = true; l.shadow_opacity = 0.35; l.shadow_blur = 2.0
			add_child(l)
	# Reflexionssonde: Lampenreihen, Tribünen und Bande spiegeln sich im lackierten Parkett
	if not low_quality:
		var rp := ReflectionProbe.new()
		rp.size = Vector3(W + 40, 26, H + 40)
		rp.position = Vector3(W / 2, 1.2, H / 2)
		rp.origin_offset = Vector3(0, 2.0, 0)
		rp.box_projection = true
		rp.interior = true
		rp.update_mode = ReflectionProbe.UPDATE_ONCE
		rp.intensity = 0.9
		rp.max_distance = 80.0
		add_child(rp)

## Holzparkett (helle Ahorn-Dielen wie in Barcelona/Reus) + Linien als eigene Ebene darüber
func _floor() -> void:
	# Parkett-Kachel: 2 m x 2 m, Dielen 7 cm breit, versetzte Stöße, Farbschwankung je Diele
	var T := 512
	var img := Image.create(T, T, false, Image.FORMAT_RGB8)
	var plank_w := 0.07
	var rows := int(2.0 / plank_w)
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	for r in rows + 1:
		var y0 := int(r * plank_w / 2.0 * T)
		var y1 := int((r + 1) * plank_w / 2.0 * T)
		var off := rng.randf()
		var x := -int(off * T * 0.45)
		while x < T:
			var ln := int(rng.randf_range(0.35, 0.9) * T)
			var base := Color("#d9b27c").lerp(Color("#c99a5e"), rng.randf()).lerp(Color("#e6c38f"), rng.randf() * 0.5)
			img.fill_rect(Rect2i(maxi(0, x), y0, mini(T, x + ln) - maxi(0, x), maxi(1, y1 - y0)), base)
			# feine Maserung
			for k in 6:
				var gy := y0 + rng.randi_range(0, maxi(1, y1 - y0 - 1))
				img.fill_rect(Rect2i(maxi(0, x), gy, mini(T, x + ln) - maxi(0, x), 1), base.darkened(rng.randf_range(0.04, 0.1)))
			img.fill_rect(Rect2i(clampi(x, 0, T - 1), y0, 1, maxi(1, y1 - y0)), base.darkened(0.25))   # Stoßfuge
			x += ln
		img.fill_rect(Rect2i(0, clampi(y0, 0, T - 1), T, 1), Color("#a57a48"))                    # Längsfuge
	# Fugen als Höhenkarte -> Normalmap (nur volle Qualität)
	var hm: Image = null
	if not low_quality:
		hm = Image.create(T, T, false, Image.FORMAT_RGB8)
		for yy in T:
			for xx in T:
				var c0 := img.get_pixel(xx, yy)
				var lum := c0.get_luminance()
				hm.set_pixel(xx, yy, Color(lum, lum, lum))
		hm.bump_map_to_normal_map(2.5)
		hm.generate_mipmaps()
	img.generate_mipmaps()
	var wood := StandardMaterial3D.new()
	wood.albedo_texture = ImageTexture.create_from_image(img)
	wood.albedo_color = Color(0.86, 0.84, 0.82)
	wood.normal_enabled = not low_quality
	if hm: wood.normal_texture = ImageTexture.create_from_image(hm)
	wood.normal_scale = 0.35
	# Hallenlack: Holz darunter matt, Lackschicht spiegelt Lampen und Spieler
	wood.roughness = 0.45
	wood.metallic_specular = 0.6
	wood.clearcoat_enabled = not low_quality
	wood.clearcoat = 0.6
	wood.clearcoat_roughness = 0.13
	wood.uv1_scale = Vector3(W / 2.0, H / 2.0, 1)
	wood.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var mesh := PlaneMesh.new(); mesh.size = Vector2(W, H)
	var mi := MeshInstance3D.new(); mi.mesh = mesh; mi.material_override = wood
	mi.position = Vector3(W / 2, 0, H / 2)
	add_child(mi)
	# Linien-Ebene (transparent)
	var px := 40
	var li := Image.create(int(W * px), int(H * px), false, Image.FORMAT_RGBA8)
	li.fill(Color(0, 0, 0, 0))
	var red := Color("#c41e3a")
	var blue := Color("#1f4e9c")
	var lw := 0.08   # Linienbreite 8 cm (Techn. Regeln Art. 2.2a)
	_rect(li, px, W / 2 - lw / 2, 0, lw, H, red)
	_circle(li, px, Vector2(W / 2, H / 2), 3.0, lw, red)
	_disc(li, px, Vector2(W / 2, H / 2), 0.05, red)
	for side in 2:
		var gx := GL if side == 0 else W - GL
		var dir := 1.0 if side == 0 else -1.0
		# Strafraum: 9 m × 5,40 m, Grundlinie auf Höhe der Torlinie (Techn. Regeln Art. 2.3)
		var ax := gx if side == 0 else gx - 5.4
		li.fill_rect(Rect2i(int(ax * px), int((H / 2 - 4.5) * px), int(5.4 * px), int(9.0 * px)), Color(0.12, 0.3, 0.62, 0.13))
		_rect(li, px, ax, H / 2 - 4.5, 5.4, lw, blue)
		_rect(li, px, ax, H / 2 + 4.5 - lw, 5.4, lw, blue)
		_rect(li, px, gx + dir * 5.4 - lw / 2, H / 2 - 4.5, lw, 9.0, blue)
		_rect(li, px, gx - lw / 2, H / 2 - 4.5, lw, 9.0, blue)
		_rect(li, px, gx - lw / 2, H / 2 - 0.85, lw, 1.7, red)   # Torlinie zwischen den Pfosten
		# Torwartschutzraum: Halbkreis R = 0,85 m (Art. 2.5)
		_circle(li, px, Vector2(gx, H / 2), 0.85, lw, blue, side)
		# Penaltypunkt 5,40 m und Punkt für direkten Freistoß 7,40 m (Ø 10 cm)
		_disc(li, px, Vector2(gx + dir * 5.4, H / 2), 0.05, blue)
		_disc(li, px, Vector2(gx + dir * 7.4, H / 2), 0.05, blue)
	li.generate_mipmaps()
	var lm := StandardMaterial3D.new()
	lm.albedo_texture = ImageTexture.create_from_image(li)
	lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lm.roughness = 0.3
	var lmesh := PlaneMesh.new(); lmesh.size = Vector2(W, H)
	var lmi := MeshInstance3D.new(); lmi.mesh = lmesh; lmi.material_override = lm
	lmi.position = Vector3(W / 2, 0.002, H / 2)
	lmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lmi)
	# hellblauer Hallenboden um die Bande (wie im Palau)
	var apron := StandardMaterial3D.new(); apron.albedo_color = Color("#4f86c6"); apron.roughness = 0.45
	var outer := MeshInstance3D.new(); var om := PlaneMesh.new(); om.size = Vector2(W + 9, H + 9)
	outer.mesh = om; outer.position = Vector3(W / 2, -0.004, H / 2); outer.material_override = apron
	add_child(outer)
	var dark := MeshInstance3D.new(); var dm := PlaneMesh.new(); dm.size = Vector2(W + 80, H + 80)
	dark.mesh = dm; dark.position = Vector3(W / 2, -0.01, H / 2); dark.material_override = _mat("#151a26", 0.9)
	add_child(dark)

func _rect(img: Image, px: int, x: float, y: float, w: float, h: float, c: Color) -> void:
	img.fill_rect(Rect2i(int(x * px), int(y * px), maxi(1, int(w * px)), maxi(1, int(h * px))), c)

func _disc(img: Image, px: int, c: Vector2, r: float, col: Color) -> void:
	var rp := int(r * px)
	for dy in range(-rp, rp + 1):
		var dx := int(sqrt(maxf(0.0, rp * rp - dy * dy)))
		img.fill_rect(Rect2i(int(c.x * px) - dx, int(c.y * px) + dy, dx * 2 + 1, 1), col)

func _circle(img: Image, px: int, c: Vector2, r: float, lw: float, col: Color, side := -1) -> void:
	var n := int(TAU * r * px * 1.5)
	var t := maxi(1, int(lw * px))
	for i in n:
		var a := TAU * i / n
		var p := c + Vector2(cos(a), sin(a)) * r
		if side == 0 and p.x < c.x: continue
		if side == 1 and p.x > c.x: continue
		img.fill_rect(Rect2i(int(p.x * px) - t / 2, int(p.y * px) - t / 2, t, t), col)

func _boards() -> void:
	var pts: Array = []
	var corners := [Vector2(CR, CR), Vector2(W - CR, CR), Vector2(W - CR, H - CR), Vector2(CR, H - CR)]
	var starts := [PI, -PI / 2, 0.0, PI / 2]
	for k in 4:
		for s in 9:
			var a: float = starts[k] + (PI / 2) * s / 8.0
			pts.append(corners[k] + Vector2(cos(a), sin(a)) * CR)
	var wood := _mat("#d8b98a", 0.42)
	var cap := _mat("#b48a57", 0.4)
	var ad_cols = ["#1d4ed8", "#facc15", "#d62828", "#0f766e", "#7c3aed", "#f97316"]
	var ads = ["ROLLHOCKEY ARENA", "GOLDEN GOAL", "QUAD POWER", "RINK HOCKEY", "DRIV", "WUPPERTAL"]
	for i in pts.size():
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % pts.size()]
		var ln := a.distance_to(b)
		if ln < 0.01: continue
		var mid := (a + b) / 2
		var ang := atan2(b.y - a.y, b.x - a.x)
		var nrm := Vector2(-(b.y - a.y), b.x - a.x).normalized()
		if nrm.dot(mid - Vector2(W / 2, H / 2)) < 0: nrm = -nrm
		var center := mid + nrm * 0.06
		var mi := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(ln + 0.02, BOARD_H, 0.12)
		mi.mesh = bm; mi.material_override = wood
		mi.position = Vector3(center.x, BOARD_H / 2, center.y); mi.rotation.y = -ang
		add_child(mi)
		var cp := MeshInstance3D.new(); var cm := BoxMesh.new(); cm.size = Vector3(ln + 0.02, 0.05, 0.16)
		cp.mesh = cm; cp.material_override = cap
		cp.position = Vector3(center.x, BOARD_H + 0.025, center.y); cp.rotation.y = -ang
		add_child(cp)

func _goal(side: int) -> void:
	var gx := GL if side == 0 else W - GL
	var back := -1.0 if side == 0 else 1.0
	var post := _mat("#e11d48", 0.3)
	var net := ShaderMaterial.new()
	if _net_shader == null:
		_net_shader = Shader.new(); _net_shader.code = NET_SHADER_CODE
	net.shader = _net_shader
	net.set_shader_parameter("net_tex", _net_tex())
	net.set_shader_parameter("hit_pos", Vector3(gx + back * GOAL_D, 0.3, H / 2))
	net.set_shader_parameter("hit_t", 99.0)
	nets[side] = net
	var r := 0.04
	for zz in [H / 2 - GOAL_W / 2, H / 2 + GOAL_W / 2]:
		_cyl(Vector3(gx, GOAL_H / 2, zz), r, GOAL_H, Vector3.ZERO, post)
		_cyl(Vector3(gx + back * GOAL_D / 2, 0.02, zz), r * 0.7, GOAL_D, Vector3(0, 0, 90), post)
		_cyl(Vector3(gx + back * GOAL_D / 2, GOAL_H, zz), r * 0.6, GOAL_D, Vector3(0, 0, 90), post)
	_cyl(Vector3(gx, GOAL_H, H / 2), r, GOAL_W, Vector3(90, 0, 0), post)
	_cyl(Vector3(gx + back * GOAL_D, GOAL_H / 2, H / 2 - GOAL_W / 2), r * 0.6, GOAL_H, Vector3.ZERO, post)
	_cyl(Vector3(gx + back * GOAL_D, GOAL_H / 2, H / 2 + GOAL_W / 2), r * 0.6, GOAL_H, Vector3.ZERO, post)
	# Netz als fein unterteilte Flächen: der Shader beult es bei Treffern aus und lässt es nachschwingen (Stoffnetz)
	var parts := [
		[Vector3(gx + back * GOAL_D, GOAL_H / 2, H / 2), Vector2(GOAL_H, GOAL_W), Vector3(0, 0, 90), Vector2i(11, 18)],
		[Vector3(gx + back * GOAL_D / 2, GOAL_H / 2, H / 2 - GOAL_W / 2), Vector2(GOAL_D, GOAL_H), Vector3(90, 0, 0), Vector2i(10, 11)],
		[Vector3(gx + back * GOAL_D / 2, GOAL_H / 2, H / 2 + GOAL_W / 2), Vector2(GOAL_D, GOAL_H), Vector3(90, 0, 0), Vector2i(10, 11)],
		[Vector3(gx + back * GOAL_D / 2, GOAL_H, H / 2), Vector2(GOAL_D, GOAL_W), Vector3.ZERO, Vector2i(10, 18)],
	]
	for p in parts:
		var mi := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = p[1]
		pm.subdivide_width = p[3].x; pm.subdivide_depth = p[3].y
		mi.mesh = pm; mi.material_override = net; mi.position = p[0]; mi.rotation_degrees = p[2]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 0.6
		add_child(mi)

## Ball schlägt ins Netz ein: pos = Treffpunkt, dir = Flugrichtung, amp = Stärke (m)
func net_hit(side: int, pos: Vector3, dir: Vector3, amp: float) -> void:
	var m = nets.get(side)
	if m == null: return
	m.set_shader_parameter("hit_pos", pos); m.set_shader_parameter("hit_dir", dir.normalized())
	m.set_shader_parameter("hit_amp", amp); m.set_shader_parameter("hit_t", 0.0)
	net_t[side] = 0.0

func net_tick(dt: float) -> void:
	for side in net_t:
		net_t[side] += dt
		if net_t[side] < 4.0: nets[side].set_shader_parameter("hit_t", net_t[side])

const NET_SHADER_CODE := """
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
uniform sampler2D net_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 hit_pos = vec3(0.0);
uniform vec3 hit_dir = vec3(1.0, 0.0, 0.0);
uniform float hit_amp = 0.0;
uniform float hit_t = 99.0;
varying vec3 wp;
varying vec3 wn;
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	wp = w; wn = n;
	// Rand am Rahmen fest, Mitte frei
	float edge = sqrt(max(sin(3.14159 * UV.x) * sin(3.14159 * UV.y), 0.0));
	// leichtes Hängen und Atmen im Hallenzug
	float sway = sin(TIME * 1.3 + w.x * 2.1 + w.z * 1.7) * 0.006 + sin(TIME * 2.7 + w.y * 4.0) * 0.003;
	vec3 d = n * sway * edge;
	d.y -= 0.012 * edge;
	// Einschlag: Beule um den Treffpunkt, gedämpftes Nachschwingen, Welle läuft nach außen
	float r = distance(w, hit_pos);
	float env = exp(-hit_t * 3.2);
	float wave = cos(hit_t * 17.0 - r * 9.0);
	float fall = exp(-r * r / 0.12) + 0.4 * exp(-r * r / 0.6);
	float push = dot(hit_dir, n);
	d += n * push * hit_amp * env * wave * fall * edge;
	VERTEX += (inverse(MODEL_MATRIX) * vec4(d, 0.0)).xyz;
}
void fragment() {
	vec3 a = abs(wn);
	vec2 uv = a.x > a.y && a.x > a.z ? wp.zy : (a.y > a.z ? wp.xz : wp.xy);
	vec4 c = texture(net_tex, uv * 6.0);
	if (c.a < 0.5) discard;
	ALBEDO = c.rgb;
	ROUGHNESS = 0.9;
}
"""
static var _net_shader: Shader = null
var nets := {}
var net_t := {}

func _net_tex() -> ImageTexture:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	for i in 64:
		for k in 3:
			img.set_pixel(i, k, Color(0.95, 0.95, 0.95, 1)); img.set_pixel(k, i, Color(0.95, 0.95, 0.95, 1))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _cyl(pos: Vector3, r: float, h: float, rot: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new(); var m := CylinderMesh.new()
	m.top_radius = r; m.bottom_radius = r; m.height = h
	mi.mesh = m; mi.material_override = mat; mi.position = pos; mi.rotation_degrees = rot
	add_child(mi)

func _stands() -> void:
	# Steile Ränge rundherum mit blauen Sitzen, Zuschauern, Werbebanden an der Brüstung, dunkles Dach mit Videowürfel
	var concrete := _mat("#3a3f4a", 0.85)
	var seat_mat := _mat("#2747a8", 0.5)
	var rng := RandomNumberGenerator.new(); rng.seed = 11
	var rows := 16
	var row_d := 0.85
	var row_h := 0.42
	var sides = [
		{"len": W + 6.0, "o": Vector3(W / 2, 0, -2.6), "dir": Vector3(0, 0, -1)},
		{"len": W + 6.0, "o": Vector3(W / 2, 0, H + 2.6), "dir": Vector3(0, 0, 1)},
		{"len": H + 4.0, "o": Vector3(-2.6, 0, H / 2), "dir": Vector3(-1, 0, 0)},
		{"len": H + 4.0, "o": Vector3(W + 2.6, 0, H / 2), "dir": Vector3(1, 0, 0)},
	]
	var seat_mesh := BoxMesh.new(); seat_mesh.size = Vector3(0.46, 0.38, 0.42)
	var body_mesh := CapsuleMesh.new(); body_mesh.radius = 0.2; body_mesh.height = 0.75; body_mesh.radial_segments = 8; body_mesh.rings = 2
	var head_mesh := SphereMesh.new(); head_mesh.radius = 0.11; head_mesh.height = 0.22; head_mesh.radial_segments = 8; head_mesh.rings = 4
	var seats := []; var bodies := []; var heads := []
	var shirt_cols = ["#1d3f8f", "#8b1a2b", "#a52a2a", "#1f2937", "#f2f2f2", "#25458f", "#7f1d1d", "#374151", "#b45309", "#0f766e", "#5b21b6", "#c0c4cc"]
	var skins = ["#f1d3bc", "#e3b998", "#c89470", "#9a6a4a", "#6e4a33"]
	for sd in sides:
		var dir: Vector3 = sd.dir
		var along := Vector3(-dir.z, 0, dir.x)
		var n := int(sd.len / 0.55)
		for r in rows:
			var base: Vector3 = sd.o + dir * (1.4 + r * row_d) + Vector3(0, 1.3 + r * row_h, 0)
			# Stufe
			var st := MeshInstance3D.new(); var bm := BoxMesh.new()
			bm.size = Vector3(sd.len, row_h, row_d) if dir.x == 0 else Vector3(row_d, row_h, sd.len)
			st.mesh = bm; st.material_override = concrete; st.position = base - Vector3(0, row_h / 2, 0)
			st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(st)
			for k in n:
				if (r == 6 or r == 7) and k % 18 == 9: continue     # Treppenaufgang
				var pos: Vector3 = base + along * (-sd.len / 2 + 0.3 + k * 0.55)
				var yaw := atan2(-dir.x, -dir.z)
				seats.append(Transform3D(Basis(Vector3.UP, yaw), pos + Vector3(0, 0.19, 0)))
				var fill := 0.86 - r * 0.02
				if rng.randf() < fill:
					# Zuschauer-Bild (echte Figur, sitzend), schaut zum Spielfeld
					var face_yaw := atan2(-dir.x, -dir.z)
					var sx := rng.randf_range(0.93, 1.07)
					var ft := Transform3D(Basis(Vector3.UP, face_yaw).scaled(Vector3(sx, sx, sx)),
						pos + Vector3(0, -0.19 + 0.975 * sx, 0) - dir * 0.18 + along * rng.randf_range(-0.06, 0.06))
					var pick := rng.randf()
					var ccol: Color
					if pick < 0.55: ccol = Color(1, 1, 1, 0.2)                # Heimfans: Trikot in Heimfarbe
					elif pick < 0.72: ccol = Color(1, 1, 1, 0.5)              # Gästefans
					else: ccol = Color(shirt_cols[rng.randi() % shirt_cols.size()]); ccol.a = 1.0
					var shade := 1.0 - r * 0.028 + rng.randf_range(-0.05, 0.05)
					bodies.append([ft, ccol, Color(float(rng.randi() % 6) / 6.0, rng.randf(), shade, 0), dir.z > 0.5])
		# Brüstung mit (fiktiver) Werbung
		var wall := MeshInstance3D.new(); var wm := BoxMesh.new()
		wm.size = Vector3(sd.len, 1.3, 0.12) if dir.x == 0 else Vector3(0.12, 1.3, sd.len)
		wall.mesh = wm; wall.material_override = _mat("#1b2a55", 0.6); wall.position = sd.o + dir * 0.95 + Vector3(0, 0.65, 0)
		add_child(wall)
		var ads = ["RINK HOCKEY", "QUAD POWER", "HOQUEI PATINS", "ROLLHOCKEY ARENA", "PISTA BLAVA", "GOLDEN GOAL"]
		var cols = ["#fbbf24", "#ffffff", "#f87171", "#60a5fa", "#ffffff", "#34d399"]
		var cnt := int(sd.len / 8.0)
		for k in cnt:
			var lab := Label3D.new()
			var i2 = (k + int(sd.len)) % ads.size()
			lab.text = ads[i2]; lab.font_size = 72; lab.pixel_size = 0.0075; lab.modulate = Color(cols[i2]); lab.outline_size = 0
			lab.position = sd.o + dir * 0.88 + Vector3(0, 0.7, 0) + along * (-sd.len / 2 + 4.0 + k * 8.0)
			lab.rotation.y = atan2(-dir.x, -dir.z)
			lab.double_sided = false; lab.shaded = true
			add_child(lab)
	_multimesh(seat_mesh, seats.map(func(t): return [t, Color("#2747a8")]), seat_mat)
	_crowd(bodies.filter(func(b): return not b[3]), 1)
	_crowd(bodies.filter(func(b): return b[3]), 2)     # Tribüne auf der Kameraseite: eigene Ebene (Hauptkamera blendet sie aus)
	_benches()
	_roof()

## Zuschauer aus dem Bildblatt (6 Personen × 6 Posen). Shader wählt Pose (ruhig/klatschen/jubeln) und färbt das Shirt.
const CROWD_SHADER = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_prepass_alpha;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic;
uniform float excite = 0.0;
uniform float jump = 0.0;
uniform vec3 home_col : source_color = vec3(0.8, 0.1, 0.1);
uniform vec3 away_col : source_color = vec3(0.1, 0.2, 0.8);
varying flat float fidx;
varying flat float ridx;
varying vec3 shirt;
varying float shade;
void vertex() {
	float ph = INSTANCE_CUSTOM.g;
	float t = TIME + ph * 17.0;
	float f = step(0.6, fract(t * 0.11 + ph));
	float clap_on = step(0.15 + ph * 0.6, excite);
	f = mix(f, 2.0 + step(0.5, fract(t * 3.2)), clap_on);
	float cheer_on = step(0.45 + ph * 0.5, excite);
	f = mix(f, 4.0 + step(0.5, fract(t * 1.8 + ph)), cheer_on);
	fidx = f;
	ridx = floor(INSTANCE_CUSTOM.r * 6.0 + 0.5);
	shirt = COLOR.a < 0.35 ? home_col : (COLOR.a < 0.7 ? away_col : COLOR.rgb);
	shade = INSTANCE_CUSTOM.b;
	VERTEX.y += cheer_on * jump * abs(sin(t * 5.5)) * 0.16;
}
void fragment() {
	vec2 uv = (vec2(fidx, ridx) + UV) / 6.0;
	vec4 c = texture(atlas, uv);
	if (c.a < 0.5) discard;
	float mx = max(c.r, max(c.g, c.b)); float mn = min(c.r, min(c.g, c.b));
	float sat = (mx - mn) / max(mx, 0.001);
	float is_shirt = (1.0 - smoothstep(0.07, 0.15, sat)) * smoothstep(0.3, 0.5, mx);
	vec3 col = mix(c.rgb, shirt * (0.3 + 0.8 * mx), is_shirt);
	ALBEDO = col * shade * 0.92;
}
"""
var crowd_mat: ShaderMaterial

func _crowd(items: Array, layer := 1) -> void:
	if crowd_mat == null:
		var sh := Shader.new(); sh.code = CROWD_SHADER
		crowd_mat = ShaderMaterial.new(); crowd_mat.shader = sh
		crowd_mat.set_shader_parameter("atlas", load("res://models/crowd/crowd_atlas.png"))
	var q := QuadMesh.new(); q.size = Vector2(1.3, 1.95)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true; mm.use_custom_data = true
	mm.mesh = q
	mm.instance_count = items.size()
	for i in items.size():
		mm.set_instance_transform(i, items[i][0])
		mm.set_instance_color(i, items[i][1])
		mm.set_instance_custom_data(i, items[i][2])
	var mmi := MultiMeshInstance3D.new(); mmi.multimesh = mm
	mmi.material_override = crowd_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.layers = layer
	add_child(mmi)

## Spielerbänke neben dem Kampfgericht: je 6 Ersatzspieler in Vereinsfarbe (Heim links, Gast rechts)
func _benches() -> void:
	var items := []
	var rng := RandomNumberGenerator.new(); rng.seed = 5
	var frame := _mat("#20242d", 0.6)
	for t in 2:
		var x0 := W / 2 - 9.6 if t == 0 else W / 2 + 4.2
		var seat := MeshInstance3D.new(); var sm := BoxMesh.new(); sm.size = Vector3(5.4, 0.42, 0.5)
		seat.mesh = sm; seat.material_override = frame; seat.position = Vector3(x0 + 2.7, 0.21, -1.75); add_child(seat)
		var back := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(5.4, 1.1, 0.08)
		back.mesh = bm; back.material_override = _mat("#1b2a55", 0.6); back.position = Vector3(x0 + 2.7, 0.75, -2.05); add_child(back)
		for k in 6:
			var sx := rng.randf_range(0.95, 1.05)
			var tr := Transform3D(Basis().scaled(Vector3(sx, sx, sx)), Vector3(x0 + 0.45 + k * 0.9, 0.975 * sx - 0.02, -1.55))
			items.append([tr, Color(1, 1, 1, 0.2 if t == 0 else 0.5), Color(float(rng.randi() % 6) / 6.0, rng.randf(), 1.0, 0)])
	var q := QuadMesh.new(); q.size = Vector2(1.3, 1.95)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true; mm.use_custom_data = true
	mm.mesh = q; mm.instance_count = items.size()
	for i in items.size():
		mm.set_instance_transform(i, items[i][0]); mm.set_instance_color(i, items[i][1]); mm.set_instance_custom_data(i, items[i][2])
	var mmi := MultiMeshInstance3D.new(); mmi.multimesh = mm; mmi.material_override = crowd_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)

## Vereinsfarben der Fans setzen (Heim/Gast)
func set_crowd_teams(home: Color, away: Color) -> void:
	if crowd_mat == null: return
	crowd_mat.set_shader_parameter("home_col", home)
	crowd_mat.set_shader_parameter("away_col", away)

## Stimmung: 0 ruhig, 0.3 klatschen, 1 Jubel; jump = Aufspringen
func set_crowd_mood(excite: float, jump: float) -> void:
	if crowd_mat == null: return
	crowd_mat.set_shader_parameter("excite", excite)
	crowd_mat.set_shader_parameter("jump", jump)

func _multimesh(mesh: Mesh, items: Array, mat: Material) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = items.size()
	for i in items.size():
		mm.set_instance_transform(i, items[i][0])
		mm.set_instance_color(i, items[i][1])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)

var cube_labels := []

func _roof() -> void:
	# dunkles Hallendach mit Lichtreihen
	var roof := MeshInstance3D.new(); var rm := PlaneMesh.new(); rm.size = Vector2(W + 40, H + 40)
	roof.mesh = rm; roof.position = Vector3(W / 2, 16.0, H / 2); roof.rotation_degrees = Vector3(180, 0, 0)
	roof.material_override = _mat("#11151e", 0.9); roof.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(roof)
	var glow := StandardMaterial3D.new(); glow.emission_enabled = true; glow.emission = Color("#fff4e0"); glow.emission_energy_multiplier = 6.0; glow.albedo_color = Color.WHITE
	for i in 9:
		for j in 2:
			var lamp := MeshInstance3D.new(); var lb := BoxMesh.new(); lb.size = Vector3(1.4, 0.12, 0.5)
			lamp.mesh = lb; lamp.material_override = glow
			lamp.position = Vector3(W * (0.04 + 0.115 * i), 13.4, H * (0.12 + 0.76 * j))
			lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(lamp)
	# Videowürfel über dem Mittelkreis (zeigt den Spielstand)
	var cube := Node3D.new(); cube.position = Vector3(W / 2, 11.0, H / 2); add_child(cube)
	var body := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(4.2, 2.4, 4.2)
	body.mesh = bm; body.material_override = _mat("#0b0e14", 0.5); body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; cube.add_child(body)
	var scr := StandardMaterial3D.new(); scr.albedo_color = Color("#0d1b3d"); scr.emission_enabled = true; scr.emission = Color("#0d1b3d"); scr.emission_energy_multiplier = 1.5
	for k in 4:
		var a := k * PI / 2
		var face := MeshInstance3D.new(); var fm := QuadMesh.new(); fm.size = Vector2(3.9, 2.1)
		face.mesh = fm; face.material_override = scr; face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		face.position = Vector3(sin(a) * 2.11, 0, cos(a) * 2.11); face.rotation.y = a
		cube.add_child(face)
		var lab := Label3D.new(); lab.text = "0 : 0"; lab.font_size = 96; lab.pixel_size = 0.012
		lab.modulate = Color("#ffd166"); lab.outline_size = 0; lab.shaded = false; lab.double_sided = false
		lab.position = Vector3(sin(a) * 2.13, 0, cos(a) * 2.13); lab.rotation.y = a
		cube.add_child(lab)
		cube_labels.append(lab)
	var cab := MeshInstance3D.new(); var cbm := CylinderMesh.new(); cbm.top_radius = 0.03; cbm.bottom_radius = 0.03; cbm.height = 4.0
	cab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; cab.mesh = cbm; cab.material_override = _mat("#222222", 0.5); cab.position = Vector3(W / 2, 14.2, H / 2); add_child(cab)

func set_cube_text(t: String) -> void:
	for l in cube_labels: l.text = t
