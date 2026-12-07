extends SceneTree
# Torwart- und Schläger-Check: Grundstellung, Knie am Boden, Pantalla links/rechts (vorn + schräg), Feldspieler-Schläger nah.
# Aufruf: Godot --path . -s tests/goalie.gd -- <ausgabeordner>
var main
var t := 0.0
var out_dir := "/tmp"
var step := 0
var wait := -1
var gk = null
# [bf, bf_dy (seitlicher Schuss), Kamera: 0 vorn / 1 schräg / 2 Seite, Name]
var shots = [[0.0, 0.0, 0, "stand_vorn"], [0.0, 0.0, 1, "stand_schraeg"], [1.0, 0.0, 0, "knie_vorn"],
	[1.0, -0.8, 0, "pantalla_a_vorn"], [1.0, 0.8, 0, "pantalla_b_vorn"], [1.0, 0.8, 1, "pantalla_b_schraeg"], [0.0, 0.0, 3, "feld_schlaeger"],
	[0.0, 0.0, 4, "feld_schlaeger_seite"]]

func _initialize():
	var a = OS.get_cmdline_user_args()
	if a.size() > 0: out_dir = a[0]
	main = load("res://main.tscn").instantiate()
	root.add_child(main)

func _process(dt):
	t += dt
	if t > 0.3 and main.sim.state == "menu":
		main.ui._start(); main.sim.ai_all = true
		return false
	if t < 4.0 or main.sim.state != "play": return false
	if gk == null:
		for q in main.sim.players:
			if q.is_goalie: gk = q; break
		main.set_process(false); main.sim.set_process(false)
	if step >= shots.size(): return true
	var S = shots[step]
	var m = main.models[gk]
	var cur = gk
	if S[2] >= 3:
		for q in main.sim.players:
			if not q.is_goalie: cur = q; break
		m = main.models[cur]
	for q in main.models: main.models[q].visible = (q == cur)
	gk.bf = S[0]; gk.bf_dy = S[1]; gk.bf_dx = 0.0; gk.vx = 0; gk.vy = 0
	if wait < 0: wait = 40
	for k in 2: m.update_pose(1.0 / 60.0, t + k / 60.0)
	_aim(cur, m, S[2])
	wait -= 1
	if wait == 0:
		root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out_dir, S[3]])
		print("shot ", S[3])
		step += 1; wait = -1
	return false

func _aim(cur, m, mode) -> void:
	var F: Vector3 = m.F; var R: Vector3 = m.R
	var c: Camera3D = main.cam
	var dir = F
	if mode == 1: dir = (F * 0.75 - R * 0.65).normalized()
	if mode == 3: dir = (F * 0.6 + R * 0.8).normalized()
	if mode == 4: dir = R
	var dist = 2.9 if mode < 3 else 2.5
	var ty = 0.6 if mode < 3 else 0.45
	c.position = Vector3(cur.x, 0.75 if mode < 3 else 0.6, cur.y) + dir * dist
	c.look_at(Vector3(cur.x, ty, cur.y) + F * (0.25 if mode >= 3 else 0.1))
