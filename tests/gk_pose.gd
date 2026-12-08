extends SceneTree
# Torwart-Posen aus fester Kamera (wie Referenzvideo „Cambios de posiciones“: 5,1 m vor dem Tor, 0,57 m hoch)
# Aufruf: Godot --path . -s tests/gk_pose.gd -- <ordner> [name:bf:bf_dy:bf_h:cam ...]   cam: f = vorn, s = schräg, l = Seite
var main
var t := 0.0
var out_dir := "/tmp"
var shots := []
var step := 0
var wait := -1
var gk = null

func _initialize():
	var a = OS.get_cmdline_user_args()
	out_dir = a[0]
	for i in range(1, a.size()):
		var q = a[i].split(":")
		shots.append([q[0], float(q[1]), float(q[2]), float(q[3]), q[4] if q.size() > 4 else "f"])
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
	if step >= shots.size(): return true
	var S = shots[step]
	var dir = s.team_dir(gk.team); var gx = s.own_goal_x(gk.team)
	gk.x = gx + dir * 0.45; gk.y = s.H / 2; gk.fx = dir; gk.fy = 0; gk.vx = 0; gk.vy = 0
	gk.bf = S[1]; gk.bf_dy = S[2]; gk.bf_dx = 0.0; gk.bf_h = S[3]
	s.ball.x = gx + dir * 6; s.ball.y = s.H / 2
	if wait < 0: wait = 4
	var m = main.models[gk]
	m.update_pose(1.0 / 60.0, t)
	var c: Camera3D = main.cam
	match S[4]:
		"f":
			c.position = Vector3(gx + dir * 5.1, 0.57, s.H / 2); c.look_at(Vector3(gx, 0.57, s.H / 2)); c.fov = 14.7
		"s":
			c.position = Vector3(gx + dir * 3.2, 1.1, s.H / 2 + 2.4); c.look_at(Vector3(gx + dir * 0.4, 0.35, s.H / 2)); c.fov = 30
		"l":
			c.position = Vector3(gx + dir * 0.5, 0.55, s.H / 2 + 3.6); c.look_at(Vector3(gx + dir * 0.5, 0.45, s.H / 2)); c.fov = 26
	wait -= 1
	if wait == 0:
		root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out_dir, S[0]])
		var hb = m._bone_world("Hips"); var nb = m._bone_world("Neck"); var d = nb - hb
		print(S[0], " neck-hips fwd=%.2f up=%.2f right=%.2f" % [d.dot(m.F), d.y, d.dot(m.R)], " hips y=%.2f" % hb.y)
		if step == 0:
			for zz in [-0.85, 0.85]:
				print("post z", zz, " floor ", c.unproject_position(Vector3(gx, 0, s.H / 2 + zz)), " bar ", c.unproject_position(Vector3(gx, 1.05, s.H / 2 + zz)))
		step += 1; wait = -1
	return false
