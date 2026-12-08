extends Node3D
## Rollhockey Arena – Hauptszene: verbindet Simulation (sim.gd), Halle (rink.gd), Figuren (player_model.gd),
## Kamera, HUD, Touch-/Tastatursteuerung und Menüs.

const Sim = preload("res://scripts/sim.gd")
const Rink = preload("res://scripts/rink.gd")
const PlayerModel = preload("res://scripts/player_model.gd")
const Touch = preload("res://scripts/touch_controls.gd")
const Ui = preload("res://scripts/ui.gd")
const Audio = preload("res://scripts/audio.gd")
const Referee = preload("res://scripts/referee.gd")

var sim
var rink
var models = {}            # sim.P -> PlayerModel
var ball_mesh: MeshInstance3D
var ball_shadow: MeshInstance3D
var ring: MeshInstance3D
var head_arrow: MeshInstance3D     # Pfeil über dem gesteuerten Spieler
var aim_arrow: MeshInstance3D      # Zielpfeil am Boden (Schuss- bzw. Passrichtung)
var aim_mat: StandardMaterial3D
var net_prev := Vector3.ZERO
const PK_CELL_SHADER_CODE = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, blend_mix, shadows_disabled;
uniform vec4 fill : source_color = vec4(1.0, 1.0, 1.0, 0.0);
uniform vec4 edge : source_color = vec4(1.0, 1.0, 1.0, 0.7);
void fragment() {
	vec2 d = min(UV, 1.0 - UV);
	float e = 1.0 - smoothstep(0.035, 0.06, min(d.x * 1.6, d.y));
	vec4 c = mix(fill, edge, e);
	ALBEDO = c.rgb; ALPHA = c.a;
}
"""
var PK_CELL_SHADER: Shader
var pk_cells := []          # 9 Felder auf der Torlinie beim Strafstoß
var pk_cam_k := 0.0
var pk_flash := 0.0
var pk_slow_armed := false
var slowmo := 0.0
var net_pv := Vector3.ZERO
var cam: Camera3D
var touch
var ui
var audio
var refs = []              # zwei Hauptschiedsrichter
var aux                    # Hilfsschiedsrichter am Kampfgericht
var cam_focus = Vector3(20, 0, 10)
var shake = 0.0
var hitstop = 0.0     # kurzer Zeitlupen-Moment bei eigenem harten Schuss (Treffer-Gefühl)
var low_quality = false
var acc = 0.0
const STEP := 1.0 / 60.0

func _ready() -> void:
	low_quality = OS.has_feature("mobile") or OS.has_feature("web") or RenderingServer.get_current_rendering_method() != "forward_plus" or OS.get_cmdline_user_args().has("--low")
	sim = Sim.new()
	add_child(sim)
	sim.event.connect(_on_sim_event)
	audio = Audio.new()
	add_child(audio)
	rink = Rink.new()
	add_child(rink)
	PlayerModel.mobile_gear = low_quality
	rink.build(low_quality)
	_build_ball()
	for sd in 2:
		var r = Referee.new(); r.setup(sim, sd); add_child(r); refs.append(r)
	aux = Referee.new(); aux.setup(sim, 0, "table"); add_child(aux)
	cam = Camera3D.new()
	cam.fov = 29
	cam.far = 200
	cam.cull_mask = 0xFFFFF & ~2       # Tribüne auf der Kameraseite nicht im TV-Bild
	add_child(cam)
	cam.position = Vector3(20, 10, 27); cam.look_at(Vector3(20, 0, 10))
	var layer = CanvasLayer.new()
	add_child(layer)
	touch = Touch.new()
	touch.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(touch)
	touch.pressed.connect(_on_button)
	ui = Ui.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(ui)
	ui.setup(self, sim)
	ui.show_menu()
	_ensure_inputs()

func start_game() -> void:
	for m in models.values(): m.queue_free()
	models.clear()
	sim.start_match()
	for p in sim.players: _make_model(p)
	ui.show_hud()

func _make_model(p) -> void:
	var m = PlayerModel.new()
	m.setup(sim, p)
	add_child(m)
	models[p] = m

func _build_ball() -> void:
	ball_mesh = MeshInstance3D.new()
	var sm = SphereMesh.new(); sm.radius = 0.0365; sm.height = 0.073
	ball_mesh.mesh = sm
	var bm = StandardMaterial3D.new(); bm.albedo_color = Color("#101010"); bm.roughness = 0.35
	ball_mesh.material_override = bm
	add_child(ball_mesh)
	ball_shadow = MeshInstance3D.new()
	var pm = PlaneMesh.new(); pm.size = Vector2(0.12, 0.12)
	ball_shadow.mesh = pm
	var shm = StandardMaterial3D.new(); shm.albedo_color = Color(0, 0, 0, 0.35); shm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ball_shadow.material_override = shm
	add_child(ball_shadow)
	ring = MeshInstance3D.new()
	var tm = TorusMesh.new(); tm.inner_radius = 0.62; tm.outer_radius = 0.72; tm.rings = 32
	ring.mesh = tm
	var rm = StandardMaterial3D.new(); rm.albedo_color = Color("#f59e0b"); rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; rm.albedo_color.a = 0.85
	ring.material_override = rm
	ring.scale = Vector3(1, 0.05, 1)
	add_child(ring)
	# Pfeil über dem Kopf: Neon-Gelb, zeigt nach unten, wippt leicht
	head_arrow = MeshInstance3D.new()
	var cm = CylinderMesh.new(); cm.top_radius = 0.3; cm.bottom_radius = 0.0; cm.height = 0.5; cm.radial_segments = 4; cm.rings = 1
	head_arrow.mesh = cm
	var hm = StandardMaterial3D.new(); hm.albedo_color = Color("#d4ff00"); hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hm.no_depth_test = true; hm.render_priority = 2
	head_arrow.material_override = hm
	head_arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(head_arrow)
	# Zielpfeil: flacher Pfeil am Boden, Länge 1 m in +X, wird gedreht und gestreckt
	aim_arrow = MeshInstance3D.new()
	var st = SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts = [Vector2(0.0, -0.09), Vector2(0.8, -0.09), Vector2(0.8, -0.26), Vector2(1.0, 0.0), Vector2(0.8, 0.26), Vector2(0.8, 0.09), Vector2(0.0, 0.09)]
	var tris = [[0, 1, 5], [0, 5, 6], [2, 3, 4]]
	for t in tris:
		for i in t:
			st.set_uv(Vector2(pts[i].x, 0)); st.add_vertex(Vector3(pts[i].x, 0, pts[i].y))
	aim_arrow.mesh = st.commit()
	aim_mat = StandardMaterial3D.new(); aim_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	aim_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; aim_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	aim_mat.albedo_color = Color(1, 1, 1, 0.7); aim_mat.no_depth_test = true; aim_mat.render_priority = 1
	aim_arrow.material_override = aim_mat
	aim_arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(aim_arrow)
	PK_CELL_SHADER = Shader.new(); PK_CELL_SHADER.code = PK_CELL_SHADER_CODE
	# Strafstoß: Tor in 9 Felder geteilt (Quads auf der Torlinie, Lücken = Rahmenlinien)
	for i in 9:
		var q = MeshInstance3D.new(); var qm = QuadMesh.new(); qm.size = Vector2(sim.GW / 3.0 * 0.98 - 0.035, 0.35 - 0.035)
		q.mesh = qm
		var m = ShaderMaterial.new(); m.shader = PK_CELL_SHADER; m.render_priority = 3
		q.material_override = m; q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; q.visible = false
		add_child(q); pk_cells.append(q)

# ---------- Eingabe ----------
static func _ensure_inputs() -> void:
	var map = {"left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT], "up": [KEY_W, KEY_UP], "down": [KEY_S, KEY_DOWN],
		"slap": [KEY_J, KEY_SPACE], "wrist": [KEY_K], "pass": [KEY_L], "trick": [KEY_U], "sprint": [KEY_SHIFT], "backhand": [KEY_R], "pause": [KEY_ESCAPE, KEY_P]}
	for a in map:
		if InputMap.has_action(a): continue
		InputMap.add_action(a)
		for k in map[a]:
			var e = InputEventKey.new(); e.physical_keycode = k; InputMap.action_add_event(a, e)

func _unhandled_input(e: InputEvent) -> void:
	if e.is_echo(): return
	for a in ["slap", "wrist"]:
		if e.is_action_pressed(a): sim.on_shoot_down(a)
		elif e.is_action_released(a): sim.on_shoot_up(a)
	if e.is_action_pressed("pass"): sim.on_pass_down()
	elif e.is_action_released("pass"): sim.on_pass_up()
	if e.is_action_pressed("trick"): sim.on_trick()
	# Ziffernblock 1–9 = Torfelder (7 8 9 oben, 1 2 3 unten)
	if e is InputEventKey and e.pressed and sim.pkd != null:
		var n = -1
		if e.keycode >= KEY_KP_1 and e.keycode <= KEY_KP_9: n = e.keycode - KEY_KP_1
		elif e.keycode >= KEY_1 and e.keycode <= KEY_9: n = e.keycode - KEY_1
		if n >= 0:
			var cell = (n / 3) * 3 + (n % 3 if sim.pkd.role == "shoot" else 2 - n % 3)
			sim.on_cell(cell)
	# Maus: Feld anklicken
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and sim.pkd != null:
		var c = touch._cell_at(e.position)
		if c >= 0: sim.on_cell(c)
	if e.is_action_pressed("pause") and sim.state != "menu": ui.toggle_pause()

func _on_button(name: String, down: bool) -> void:
	if replay != null:
		if down: _end_replay()
		return
	match name:
		"slap", "wrist":
			if down: sim.on_shoot_down(name)
			else: sim.on_shoot_up(name)
		"pass":
			if down: sim.on_pass_down()
			else: sim.on_pass_up()
		"trick":
			if down: sim.on_trick()
		_:
			if name.begins_with("cell_") and down: sim.on_cell(int(name.substr(5)))

# ---------- Spielschleife ----------
var crowd_hype := 0.1
var crowd_jump := 0.0
var crowd_teams := ""

# ---------- Wiederholung (nach Toren, Zeitlupe, andere Kameras) ----------
const REC_F = ["x", "y", "vx", "vy", "fx", "fy", "effort", "brake", "lat_a", "bf", "carry", "tk", "tk_kind", "tkh", "sprinting", "fake_t", "spin_t", "swing_count", "swing_type"]
const REC_LERP = 10   # die ersten 10 Felder werden in der Zeitlupe weich interpoliert
var rec: Array = []
var replay = null
var replay_wait := -1.0
var replay_post := 0
var replay_lbl: Label

func _snap() -> Dictionary:
	var pl = {}
	for p in sim.players:
		var v = []
		for f in REC_F: v.append(p.get(f))
		pl[p] = v
	var b = sim.ball
	return {"pl": pl, "b": [b.x, b.y, b.h, b.owner], "c": sim.controlled, "ch": sim.charging, "ct": sim.charge_t, "cty": sim.charge_type, "st": sim.state}

func _apply_snap(a: Dictionary, bsn = null, u := 0.0) -> void:
	for p in a.pl:
		if not models.has(p): continue
		var va = a.pl[p]
		var vb = bsn.pl.get(p, va) if bsn != null else va
		for i in REC_F.size():
			var v = va[i]
			if i < REC_LERP and bsn != null: v = lerpf(va[i], vb[i], u)
			p.set(REC_F[i], v)
	var b = sim.ball
	b.x = a.b[0] if bsn == null else lerpf(a.b[0], bsn.b[0], u)
	b.y = a.b[1] if bsn == null else lerpf(a.b[1], bsn.b[1], u)
	b.h = a.b[2]; b.owner = a.b[3]
	sim.controlled = a.c; sim.charging = a.ch; sim.charge_t = a.ct; sim.charge_type = a.cty; sim.state = a.st

func _start_replay() -> void:
	var n = rec.size()
	if n < 60: return
	var frames = rec.slice(max(0, n - 230))
	replay = {"frames": frames, "t": 0.0, "live": _snap(), "team": sim.last_score_team, "focus": cam_focus}
	if replay_lbl == null:
		replay_lbl = Label.new(); replay_lbl.text = "●  WIEDERHOLUNG"
		replay_lbl.add_theme_font_size_override("font_size", 30)
		replay_lbl.add_theme_color_override("font_color", Color("#ffffff"))
		replay_lbl.add_theme_color_override("font_outline_color", Color("#b91c1c")); replay_lbl.add_theme_constant_override("outline_size", 8)
		replay_lbl.position = Vector2(28, 24)
		var cl := CanvasLayer.new(); cl.layer = 5; add_child(cl); cl.add_child(replay_lbl)
	replay_lbl.visible = true
	ui.visible = false; touch.visible = false
	cam.cull_mask = 0xFFFFF

func _end_replay() -> void:
	if replay == null: return
	_apply_snap(replay.live)
	cam_focus = replay.focus
	replay = null
	rec.clear()
	if replay_lbl: replay_lbl.visible = false
	ui.visible = true; touch.visible = true
	cam.cull_mask = 0xFFFFF & ~2

func _replay_step(dt: float) -> void:
	var fr: Array = replay.frames
	var speed := 0.55
	replay.t += dt * speed * 60.0
	var i := int(replay.t)
	if i >= fr.size() - 1: _end_replay(); return
	_apply_snap(fr[i], fr[i + 1], replay.t - i)
	var now = Time.get_ticks_msec() / 1000.0
	for p in models:
		var m = models[p]
		if m.visible: m.update_pose(dt * speed, now)
	var b = sim.ball
	ball_mesh.position = Vector3(b.x, (b.h if b.owner == null else 0.0) + 0.0365, b.y)
	ball_shadow.position = Vector3(b.x + 0.04, 0.003, b.y + 0.03)
	ring.visible = false
	# Kamera: erst eng seitlich am Ball, dann hinter dem Tor
	var prog := float(i) / fr.size()
	var gx = sim.opp_goal_x(replay.team)
	var side = 1.0 if gx > sim.W / 2 else -1.0
	var goal_c = Vector3(gx, 0.5, sim.H / 2)
	var tgt = Vector3(b.x, 0.4, b.y).lerp(goal_c, 0.25)
	if prog < 0.6:
		# schräg hinter dem Angriff, leicht erhöht: Schütze, Ball und Tor im Bild
		var want = Vector3(b.x - side * 5.5, 3.4, b.y + 6.5)
		cam.position = cam.position.lerp(want, 1.0 - exp(-dt * 2.5)) if replay.t > 2 else want
		cam.fov = 40.0
	else:
		# hinter dem Tor über der Bande, Blick ins Feld
		var want2 = Vector3(gx + side * 3.6, 3.1, sim.H / 2 - 1.0)
		cam.position = cam.position.lerp(want2, 1.0 - exp(-dt * 10.0))
		cam.fov = 44.0
		tgt = Vector3(b.x, 0.3, b.y).lerp(goal_c, 0.5)
	cam.look_at(tgt)

func _process(dt: float) -> void:
	dt = min(dt, 0.1)
	if replay != null:
		_replay_step(dt)
		return
	if replay_wait > 0:
		replay_wait -= dt
		if replay_wait <= 0: _start_replay()
	var kv = Input.get_vector("left", "right", "up", "down")
	sim.move_vec = touch.move if touch.move.length() > 0.05 else kv
	sim.sprint_key = Input.is_action_pressed("sprint")
	sim.backhand_key = Input.is_action_pressed("backhand")
	touch.has_ball = sim.controlled != null and sim.ball.owner == sim.controlled
	touch.set_charge(min(1.0, sim.charge_t / sim.CHARGE_T[sim.charge_type]) if sim.charging and sim.CHARGE_T.has(sim.charge_type) else -1.0, sim.charge_type)
	if not ui.paused and sim.state != "menu" and sim.state != "end":
		if hitstop > 0:
			hitstop -= dt; dt *= 0.2
		elif slowmo > 0:
			slowmo -= dt; dt *= 0.35      # Zeitlupe, wenn der Strafstoß aufs Tor fliegt
		acc += dt
		var n = 0
		while acc >= STEP and n < 6:
			sim.update(STEP); acc -= STEP; n += 1
		if n == 6: acc = 0.0
	_sync_models()
	_render(dt)
	# Aufnahme für die Wiederholung (Spiel läuft, und noch ca. 1 s nach dem Tor)
	if sim.state == "play" or (sim.state == "goal" and replay_post > 0):
		if sim.state == "goal": replay_post -= 1
		rec.append(_snap())
		if rec.size() > 420: rec.pop_front()
	var gx = min(sim.ball.x, sim.W - sim.ball.x)
	audio.set_excitement(1.0 - clamp((gx - 3.0) / 12.0, 0.0, 1.0) if sim.state == "play" else 0.3)
	ui.update_hud(dt)
	if sim.state != "menu":
		rink.set_cube_text("%s  %d : %d  %s" % [sim.team(0).id, sim.score[0], sim.score[1], sim.team(1).id])
		# Zuschauer: Vereinsfarben und Stimmung (Angriff aufs Tor -> klatschen, Tor -> Jubel und Aufspringen)
		var tk = sim.team(0).id + sim.team(1).id
		if tk != crowd_teams:
			crowd_teams = tk; rink.set_crowd_teams(Color(sim.team(0).c1), Color(sim.team(1).c1))
		var want = 0.08
		if sim.state == "play": want = 0.08 + 0.4 * (1.0 - clamp((gx - 3.0) / 10.0, 0.0, 1.0))
		crowd_hype = max(want, crowd_hype - dt * 0.12)
		crowd_jump = max(0.0, crowd_jump - dt * 0.18)
		rink.set_crowd_mood(crowd_hype, crowd_jump)
		audio.set_hype(crowd_hype)

func _sync_models() -> void:
	# Spieler, die neu sind (Wechsel/Strafbank zurück) bekommen eine Figur, entfernte werden versteckt
	var active = {}
	for p in sim.players:
		active[p] = true
		if not models.has(p): _make_model(p)
	for p in models.keys():
		models[p].visible = active.has(p)
		if not active.has(p) and not sim.slots.has(p) and not _in_sin_bin(p):
			models[p].queue_free(); models.erase(p)

func _in_sin_bin(p) -> bool:
	for e in sim.sin_bin:
		if e.p == p: return true
	return false

func _render(dt: float) -> void:
	var now = Time.get_ticks_msec() / 1000.0
	for p in models:
		var m = models[p]
		if m.visible: m.update_pose(dt, now)
	for r in refs: r.update_ref(dt, now)
	aux.update_ref(dt, now)
	var b = sim.ball
	var bpos = Vector3(b.x, b.h + 0.0365, b.y)
	if b.owner != null and models.has(b.owner):
		# Ball sitzt an der Kelle
		bpos.y = 0.0365
	ball_mesh.position = bpos
	ball_shadow.position = Vector3(b.x + 0.04, 0.003, b.y + 0.03)
	var c = sim.controlled
	ring.visible = false
	head_arrow.visible = c != null and sim.state != "menu" and replay == null and sim.pkd == null
	if head_arrow.visible:
		head_arrow.position = Vector3(c.x, 2.55 + 0.08 * sin(Time.get_ticks_msec() * 0.006), c.y)
	_update_aim(c)
	_net_check(bpos, dt)
	# TV-Kamera
	var target = Vector3(b.x, 0, b.y)
	if b.owner != null: target = Vector3(b.owner.x + b.owner.vx * 0.3, 0, b.owner.y + b.owner.vy * 0.3)
	cam_focus = cam_focus.lerp(target, 1.0 - exp(-dt * 3.2))
	var fx = clamp(cam_focus.x, 8.0, sim.W - 8.0)
	var fz = clamp(cam_focus.z, 5.0, sim.H - 5.0)
	# Hauptkamera wie im TV: hoch auf der Tribüne gegenüber, längere Brennweite, ruhiger Schwenk mit leichtem Zoom
	var near_goal = 1.0 - clamp((min(cam_focus.x, sim.W - cam_focus.x) - 4.0) / 10.0, 0.0, 1.0)
	cam.fov = lerpf(cam.fov, 29.0 - 3.0 * near_goal, 1.0 - exp(-dt * 1.5))
	var want = Vector3(fx * 0.9 + sim.W / 2 * 0.1, 8.6, sim.H + 9.5 + (fz - sim.H / 2) * 0.25)
	cam.position = cam.position.lerp(want, 1.0 - exp(-dt * 2.6))
	var look_at = Vector3(lerpf(cam.position.x, fx, 0.25), 0, fz * 0.72 + sim.H / 2 * 0.28 - 0.6)
	shake = max(0.0, shake - dt)
	if shake > 0: cam.position += Vector3(randf() - 0.5, randf() - 0.5, 0) * shake * 0.25
	if sim.state == "menu":
		# Menü-Hintergrund: langsame Kamerafahrt durch die Halle (rechts im Bild sichtbar)
		var a = now * 0.06
		cam.fov = 40.0
		cam.position = Vector3(sim.W / 2 + cos(a) * 17.0, 5.5 + sin(a * 0.7) * 1.2, sim.H / 2 + sin(a) * 12.0)
		look_at = Vector3(sim.W / 2 + cos(a + 0.9) * 4.0, 0.6, sim.H / 2 + sin(a + 0.9) * 3.0)
	# Strafstoß-Kamera: hinter dem Schützen (eigener Schuss) bzw. hinter dem Tor über die Schulter des Torwarts
	var pk_on = sim.pkd != null and replay == null and sim.state in ["setpiece", "play", "so_wait"]
	pk_cam_k = move_toward(pk_cam_k, 1.0 if pk_on else 0.0, dt * 2.2)
	if pk_on:
		var pk = sim.pkd; var v = pk.shooter; var dr = pk.dir; var gx = pk.gx
		var cp: Vector3; var la: Vector3; var fv := 44.0
		if pk.role == "shoot":
			# über die linke Schulter (Stockseite rechts frei), leicht erhöht -> Tor und Torwart frei sichtbar
			cp = Vector3(v.x - dr * 2.6, 1.75, v.y - 0.95 * dr); la = Vector3(gx, 0.45, sim.H / 2 + 0.15 * dr); fv = 40.0
		else:
			cp = Vector3(gx + dr * 2.75, 1.6, sim.H / 2 - 0.3 * dr); la = Vector3(v.x, 0.5, v.y); fv = 40.0
		if pk.res != "": fv -= 4.0 * min(1.0, pk.res_t)
		var k = pk_cam_k * pk_cam_k * (3.0 - 2.0 * pk_cam_k)
		cam.position = cam.position.lerp(cp, k); look_at = look_at.lerp(la, k); cam.fov = lerpf(cam.fov, fv, k)
	_update_pk(pk_on)
	cam.cull_mask = 0xFFFFF if sim.state == "menu" else (0xFFFFF & ~2)
	cam.look_at(look_at)

## Zielpfeil: mit Ball am Schläger zeigt er, wohin Schuss (inkl. Zielhilfe) bzw. Pass geht; beim Aufladen wächst er
func _update_aim(c) -> void:
	var show = c != null and replay == null and sim.state == "play" and sim.ball.owner == c and sim.pkd == null
	aim_arrow.visible = show
	if not show: return
	var dir := Vector2.ZERO; var col := Color("#d4ff00"); var len := 2.6
	var k = clamp(sim.charge_t / sim.CHARGE_T.get(sim.charge_type, 1.0), 0.0, 1.0) if sim.charging else 0.0
	if sim.charging and sim.charge_type == "pass":
		var m = sim.pass_pick(c)
		if m == null: aim_arrow.visible = false; return
		var v = Vector2(m.x - c.x, m.y - c.y); len = clamp(v.length() * (0.45 + 0.55 * k), 1.2, v.length()); dir = v.normalized()
		col = Color("#5ad1ff")
	else:
		var a = sim.shot_aim(c); dir = Vector2(a.x, a.y).normalized()
		var g = Vector2(sim.opp_goal_x(c.team) - c.x, sim.H / 2 - c.y).length()
		if sim.charging and sim.charge_type == "wrist": col = Color("#ffffff")
		if a.z > 0.5:
			len = clamp(g * (0.45 + 0.55 * k), 2.4, g)    # aufs Tor: Pfeil reicht beim Aufladen bis ans Tor
			if not sim.charging: col = col.lerp(Color("#22c55e"), 0.45)
		else: len = 2.0 + 3.0 * k
	if dir.length() < 0.01: aim_arrow.visible = false; return
	aim_mat.albedo_color = Color(col.r, col.g, col.b, 0.55 + 0.35 * k)
	aim_arrow.position = Vector3(c.x + dir.x * 0.45, 0.015, c.y + dir.y * 0.45)
	aim_arrow.rotation = Vector3(0, -atan2(dir.y, dir.x), 0)
	aim_arrow.scale = Vector3(len, 1, 1 + 0.6 * k)

## Strafstoß-Anzeige: 9 Felder, Auswahl, Antippen, Knöpfe, Hinweise, 5-s-Uhr
func _update_pk(on: bool) -> void:
	var pk = sim.pkd
	var tm = Time.get_ticks_msec() * 0.001
	pk_flash = max(0.0, pk_flash - 0.016)
	if not on or pk_cam_k < 0.5:
		for q in pk_cells: q.visible = false
		touch.pk_mode = ""; touch.pk_rects = []; touch.pk_clock = -1.0; touch.pk_hint = ""
		return
	var rects = []
	var fired = pk.fired
	if pk_slow_armed and fired and sim.ball.owner == null:
		pk_slow_armed = false; slowmo = 0.55
	for i in 9:
		var q = pk_cells[i]
		var cp = sim.pk_cell_pos(i, pk.dir)
		q.position = Vector3(pk.gx - pk.dir * 0.02, cp.y + 0.005, cp.x)
		q.rotation = Vector3(0, PI / 2, 0)
		q.visible = true
		var fill = Color(1, 1, 1, 0.0); var edge = Color(1, 1, 1, 0.55)
		var hi = Color("#d4ff00") if pk.role == "shoot" else Color("#4cc9f0")
		if pk.role == "shoot":
			if i == pk.cell: fill = Color(hi.r, hi.g, hi.b, 0.32 + 0.1 * sin(tm * 8.0)); edge = hi
		else:
			if pk.commit_t >= 0 and pk.t >= pk.commit_t and i == pk.gk_cell: fill = Color(hi.r, hi.g, hi.b, 0.5); edge = hi
			elif pk.commit_t < 0 and i == pk.gk_sel: fill = Color(hi.r, hi.g, hi.b, 0.25 + 0.1 * sin(tm * 8.0)); edge = hi
		if fired:
			# nach dem Schuss: Ziel des Schützen rot aufleuchten lassen, Rest ausblenden
			var a = clamp(1.0 - (pk.t - pk.release_t) * 0.8, 0.0, 1.0)
			if i == pk.cell and pk.res != "": fill = Color(1.0, 0.25, 0.2, 0.45 * a); edge = Color(1.0, 0.3, 0.2, a)
			else: fill.a *= a; edge.a *= a
		q.material_override.set_shader_parameter("fill", fill)
		q.material_override.set_shader_parameter("edge", edge)
		# Bildschirm-Rechteck zum Antippen
		var hw = sim.GW / 6.0 * 0.98; var hh = 0.175
		var r := Rect2()
		var first = true
		for c in [Vector3(0, -hh, -hw), Vector3(0, -hh, hw), Vector3(0, hh, -hw), Vector3(0, hh, hw)]:
			var w = q.position + c
			if cam.is_position_behind(w): first = true; r = Rect2(); break
			var sp = cam.unproject_position(w)
			if first: r = Rect2(sp, Vector2.ZERO); first = false
			else: r = r.expand(sp)
		rects.append(r if r.size.x > 4 and not fired else null)
	touch.pk_rects = rects
	touch.pk_mode = pk.role
	touch.pk_clock = (5.0 - sim.so.t) if sim.so != null and sim.state == "play" and not fired else -1.0
	var hint := ""
	if sim.state == "setpiece": hint = "WARTEN AUF DEN PFIFF – " + ("Ziel schon wählen" if pk.role == "shoot" else "nicht bewegen, sonst Gelb")
	elif not fired:
		if pk.role == "shoot": hint = "ZIELEN: Joystick / Feld antippen · SCHUSS oder SCHLENZEN halten = Kraft · ANLAUF · FINTE"
		else: hint = "ECKE WÄHLEN: Joystick / Feld antippen · HECHTEN im richtigen Moment – zu früh liest dich der Schütze"
	touch.pk_hint = hint

## Ball prallt im Tor ab -> Netz beult aus (Richtungswechsel innerhalb des Torkastens)
func _net_check(bpos: Vector3, dt: float) -> void:
	rink.net_tick(dt)
	if dt <= 0: return
	var v = (bpos - net_prev) / dt
	var jumped = v.length() > 60.0    # Teleport (Anstoß, Replay-Schnitt)
	for side in [0, 1]:
		var gx = sim.GL if side == 0 else sim.W - sim.GL
		var back = -1.0 if side == 0 else 1.0
		var inside = (bpos.x - gx) * back > -0.15 and (bpos.x - gx) * back < sim.GD + 0.25 and abs(bpos.z - sim.H / 2) < sim.GW / 2 + 0.25 and bpos.y < sim.GH + 0.2
		if inside and not jumped and net_pv.length() > 2.5 and v.dot(net_pv) < net_pv.length_squared() * 0.4:
			rink.net_hit(side, bpos, net_pv, clamp(net_pv.length() * 0.014, 0.06, 0.3))
	net_prev = bpos
	net_pv = v if not jumped else Vector3.ZERO

func _nearest_ref(x: float, y: float):
	return refs[0] if Vector2(x, y).distance_to(refs[0].pos) <= Vector2(x, y).distance_to(refs[1].pos) else refs[1]

## Schiri-Zeichen verteilen: der nähere gibt das Zeichen, der andere übernimmt die zweite Aufgabe
func _on_ref(d: Dictionary) -> void:
	var k = d.kind
	if k == "whistle": return
	if k == "end":
		for r in refs: r.give_signal(k, d)
		return
	var x = d.get("x", sim.ball.x); var y = d.get("y", sim.ball.y)
	var lead = _nearest_ref(x, y)
	if k == "penalty" or k == "dfh":
		lead = _nearest_ref(d.gx, sim.H / 2)
	var other = refs[1] if lead == refs[0] else refs[0]
	lead.give_signal(k, d, "lead")
	other.give_signal(k, d, "other")
	if k == "goal":
		get_tree().create_timer(0.22).timeout.connect(func(): audio.play("whistle", -6.0))

## Vibration (Android-Browser + App; iPhone-Browser kann das nicht)
func _buzz(ms: int) -> void:
	if not ui.vibration: return
	Input.vibrate_handheld(ms)

func _on_sim_event(kind: String, d: Dictionary) -> void:
	match kind:
		"pk_shot":
			pk_slow_armed = true
		"pk_result":
			if d.res == "save":
				audio.cheer(0.7); shake = 0.25; _buzz(60)
				if sim.so == null: ui.big("GEHALTEN!", "")
			elif d.res == "miss" and sim.so == null: ui.big("DANEBEN!", "")
		"goal_so":
			audio.play("horn", -4.0); audio.cheer(0.8)
		"goal":
			shake = 0.6
			crowd_hype = 1.0; crowd_jump = 1.0
			replay_post = 50; replay_wait = 1.3
			ui.goal(d.team, d.scorer)
			_buzz(220 if d.team == 0 else 60)
			audio.play("horn", -2.0); audio.cheer(1.0)
		"popup": ui.popup(Vector3(d.x, 2.2, d.y), d.text, d.col)
		"setpiece": ui.big(d.text, d.sub)
		"banner": ui.big(d.text, d.sub)
		"end": ui.show_end(d)
		"whistle":
			audio.play("whistle", -4.0)
			_nearest_ref(sim.ball.x, sim.ball.y).whistle()
		"ref": _on_ref(d)
		"sfx":
			var v = d.v
			match d.name:
				"hit":
					if v > 19: shake = max(shake, 0.15)
					var c = sim.controlled
					if c != null and Vector2(c.x - sim.ball.x, c.y - sim.ball.y).length() < 1.6:
						_buzz(18 if v < 17 else 35)
						if v > 19: hitstop = 0.07
					audio.play("slap" if v > 17 else "hit", lerpf(-14.0, 0.0, clampf(v / 28.0, 0.0, 1.0)), randf_range(0.9, 1.1))
				"bounce": audio.play("bounce", lerpf(-22.0, -6.0, clampf(v / 15.0, 0.0, 1.0)), randf_range(0.85, 1.15))
				"post": audio.play("post", -3.0); _buzz(40)
				"tick", "steal", "swoosh": audio.play("tick", -16.0, randf_range(0.8, 1.3))
				"save": audio.cheer(0.45)
