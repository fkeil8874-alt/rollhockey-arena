extends SceneTree
# Torwart-Bewegungsablauf: Grundstellung -> Parade -> halten -> aufstehen, 30 Bilder/s, feste Kamera
# Aufruf: Godot --path . -s tests/gk_seq.gd -- <ordner> name:bf_dy:bf_h:cam ...
var main
var t := 0.0
var out_dir := "/tmp"
var seqs := []
var si := 0
var fi := -1
var gk = null
const N := 54

func _initialize():
	var a = OS.get_cmdline_user_args()
	out_dir = a[0]
	for i in range(1, a.size()):
		var q = a[i].split(":")
		seqs.append([q[0], float(q[1]), float(q[2]), q[3]])
	main = load("res://main.tscn").instantiate()
	root.add_child(main)

func _process(dt):
	t += dt
	if t > 0.3 and main.sim.state == "menu":
		main.ui._start(); main.sim.ai_all = true
		return false
	if t < 3.0 or main.sim.state != "play": return false
	var s = main.sim
	if gk == null:
		for q in s.players:
			if q.is_goalie and q.team == 0: gk = q; break
		main.set_process(false); s.set_process(false)
		main.ui.visible = false; main.touch.visible = false
		for q in main.models: main.models[q].visible = (q == gk)
		main.ball_mesh.visible = false
	if si >= seqs.size(): return true
	var S = seqs[si]
	fi += 1
	var ft = fi / 30.0
	# Schuss bei 0,3 s: runter mit 4,5/s, 0,8 s halten, dann hoch mit 2,6/s
	var down = ft > 0.3 and ft < 1.3
	gk.bf = move_toward(gk.bf, 1.0 if down else 0.0, (4.5 if down else 2.6) / 30.0)
	gk.bf_dy = S[1]; gk.bf_dx = 0.0; gk.bf_h = S[2]
	var dir = s.team_dir(gk.team); var gx = s.own_goal_x(gk.team)
	gk.x = gx + dir * 0.45; gk.y = s.H / 2; gk.fx = dir; gk.fy = 0; gk.vx = 0; gk.vy = 0
	s.ball.x = gx + dir * 6; s.ball.y = s.H / 2
	var m = main.models[gk]
	m.update_pose(1.0 / 30.0, t)
	var c: Camera3D = main.cam
	match S[3]:
		"f":
			c.position = Vector3(gx + dir * 5.1, 0.57, s.H / 2); c.look_at(Vector3(gx, 0.57, s.H / 2)); c.fov = 14.7
		"s":
			c.position = Vector3(gx + dir * 3.2, 1.1, s.H / 2 + 2.4); c.look_at(Vector3(gx + dir * 0.4, 0.35, s.H / 2)); c.fov = 30
		"tv":
			c.position = Vector3(gx + dir * 6.0, 8.6, s.H + 9.5); c.look_at(Vector3(gx + dir * 0.8, 0.4, s.H / 2)); c.fov = 9
	if fi >= 1:
		root.get_viewport().get_texture().get_image().save_png("%s/%s_%03d.png" % [out_dir, S[0], fi - 1])
	if fi >= N:
		si += 1; fi = -1; gk.bf = 0.0
	return false
