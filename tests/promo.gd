extends SceneTree
# Werbevideo-Aufnahme: KI gegen KI, ohne HUD, mit Regie-Kamera. Gleicher Zufalls-Startwert -> in jedem Lauf
# dasselbe Spiel, nur aus anderer Kamera (Mehrkamera-Schnitt). Aufruf mit Godots Movie Maker:
#   Godot --path . --resolution 720x1280 --fixed-fps 30 --write-movie out.avi -s tests/promo.gd -- <modus> <log.json> <sekunden>
# Modi: tv (TV-Kamera, Anfang Kranfahrt über die Halle), low (flach neben dem Ballführer), gk (vor dem Torwart),
#       goalcam (hinter dem Tor durchs Netz)
var main
var mode := "tv"
var log_path := "/tmp/promo_log.json"
var dur := 70.0
var frame := 0
var started := false
var events := []
var dir_node: Node
var cpos := Vector3.ZERO
var clook := Vector3.ZERO
var first := true
var SEED := 4711
var windows := []
var out_dir := ""
func _in_win(t: float) -> bool:
	for w in windows:
		if t >= w[0] - 0.2 and t <= w[1]: return true
	return false
func _grab() -> void:
	if not started or windows.is_empty(): return
	var t = _t()
	if t >= 0 and _in_win(t):
		var img = root.get_viewport().get_texture().get_image()
		img.save_jpg("%s/f%05d.jpg" % [out_dir, frame - t0], 0.92)

class Director extends Node:
	var tree
	func _process(dt):
		tree._direct(dt)

func _initialize():
	var a = OS.get_cmdline_user_args()
	if a.size() > 0: mode = a[0]
	if a.size() > 1: log_path = a[1]
	if a.size() > 2: dur = float(a[2])
	if a.size() > 3: SEED = int(a[3])
	if a.size() > 4:
		# Zeitfenster (Spielsekunden) "a-b,c-d": nur dort wird gerendert und als JPEG gespeichert -> schnell auch ohne GPU
		for w in a[4].split(","):
			var ab = w.split("-"); windows.append([float(ab[0]), float(ab[1])])
		out_dir = a[5] if a.size() > 5 else "/tmp/promo_frames"
		DirAccess.make_dir_recursive_absolute(out_dir)
		RenderingServer.frame_post_draw.connect(_grab)
	seed(SEED)
	# Hochformat und immer im Vordergrund (verdeckte Fenster zeichnet macOS nicht -> eingefrorene Bilder)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	DisplayServer.window_set_size(Vector2i(720, 1280))
	DisplayServer.window_set_position(Vector2i(40, 40))
	DisplayServer.window_move_to_foreground()
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	dir_node = Director.new(); dir_node.tree = self; dir_node.process_priority = 1000
	root.add_child(dir_node)

func _process(dt):
	frame += 1
	if frame % 30 == 0: DisplayServer.window_move_to_foreground()
	if not windows.is_empty():
		RenderingServer.render_loop_enabled = (not started) or _in_win(_t() + 1.0 / 30.0)
	if not started and frame > 3 and main.sim.state == "menu":
		seed(SEED)
		main.ui._start(); main.sim.ai_all = true
		main.sim.event.connect(func(k, d): if k in ["goal", "whistle", "banner", "setpiece", "end"] or (k == "sfx" and d.get("name", "") in ["hit", "save", "post"]): events.append({"t": snapped(_t(), 0.01), "k": k, "n": d.get("name", ""), "v": d.get("v", 0), "team": d.get("team", -1)}))
		started = true
		t0 = frame
	if started and _t() > dur:
		var f = FileAccess.open(log_path, FileAccess.WRITE)
		f.store_string(JSON.stringify(events)); f.close()
		return true
	return false

var t0 := 0
func _t() -> float: return float(frame - t0) / 30.0

func _sm(v: Vector3, w: Vector3, k: float) -> Vector3: return v.lerp(w, k)

func _direct(dt: float) -> void:
	if not started: return
	main.ui.visible = false; main.touch.visible = false; main.ring.visible = false
	if main.replay_wait > 0: main.replay_wait = 0.0
	var sim = main.sim; var b = sim.ball; var cam: Camera3D = main.cam
	var t = _t()
	var carrier = b.owner
	var bp = Vector3(b.x, 0, b.y)
	var want_pos: Vector3; var want_look: Vector3; var fov := 40.0
	var k = 1.0 - exp(-dt * 4.0)
	if mode == "tv":
		if t < 5.0:
			# Kranfahrt: hoch über der Tribüne hinunter zum Anstoßkreis
			var u = smoothstep(0.0, 5.0, t)
			cam.fov = lerpf(55.0, 34.0, u)
			cam.position = Vector3(sim.W / 2 - 14.0 + 12.0 * u, lerpf(13.0, 4.5, u), sim.H / 2 + 16.0 - 6.0 * u)
			cam.look_at(Vector3(sim.W / 2, 0.5, sim.H / 2))
		return
	if mode == "low":
		var tgt = carrier if carrier != null else null
		var c = bp if tgt == null else Vector3(tgt.x, 0, tgt.y)
		var v = Vector3(b.vx, 0, b.vy) if tgt == null else Vector3(tgt.vx, 0, tgt.vy)
		var fw = v.normalized() if v.length() > 0.5 else Vector3(1, 0, 0)
		var side = fw.cross(Vector3.UP).normalized()
		want_pos = c + side * 3.2 - fw * 1.2 + Vector3(0, 0.55, 0)
		want_look = c + fw * 1.0 + Vector3(0, 0.55, 0)
		fov = 52.0; k = 1.0 - exp(-dt * 3.0)
	elif mode == "gk" or mode == "goalcam":
		# Tor, auf das gerade gespielt wird (das dem Ball nähere)
		var gx = sim.GL if b.x < sim.W / 2 else sim.W - sim.GL
		var gk = null
		for q in sim.players:
			if q.is_goalie and abs(q.x - gx) < 6: gk = q
		var g = Vector3(gx, 0, sim.H / 2)
		var to_ball = (bp - g); to_ball.y = 0
		var dirb = to_ball.normalized() if to_ball.length() > 0.3 else Vector3(sign(sim.W / 2 - gx), 0, 0)
		if mode == "gk" and gk != null:
			var gp = Vector3(gk.x, 0, gk.y)
			var d2 = (dirb + Vector3(sign(sim.W / 2 - gx), 0, 0) * 0.6).normalized()
			want_pos = gp + d2 * 3.6 + Vector3(0, 0.75, 0)
			want_look = gp + Vector3(0, 0.55, 0)
			fov = 46.0
		else:
			var back = Vector3(-sign(sim.W / 2 - gx), 0, 0)
			want_pos = g + back * 1.4 + Vector3(0, 1.05, 0)
			want_look = bp.lerp(g, 0.25) + Vector3(0, 0.4, 0)
			fov = 50.0
		k = 1.0 - exp(-dt * 3.5)
	if first: cpos = want_pos; clook = want_look; first = false
	cpos = _sm(cpos, want_pos, k); clook = _sm(clook, want_look, 1.0 - exp(-dt * 6.0))
	cam.fov = fov
	cam.position = cpos
	cam.look_at(clook)
