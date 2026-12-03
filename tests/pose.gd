extends SceneTree
# Haltungs-Check: Seitenansicht und Schrägansicht von Ballführendem und Mitspieler ohne Ball.
# Aufruf: Godot --path . -s tests/pose.gd -- <ausgabeordner>
var main
var t := 0.0
var n := 0
var out_dir := "/tmp"
var next_t := 3.0
var wait := -1
var cur = null

func _initialize():
	var a = OS.get_cmdline_user_args()
	if a.size() > 0: out_dir = a[0]
	main = load("res://main.tscn").instantiate()
	root.add_child(main)

func _pick(want_ball: bool):
	var b = main.sim.ball
	if want_ball and b.owner != null and not b.owner.is_goalie: return b.owner
	var best = null; var bs := -1.0
	for p in main.sim.players:
		if p.is_goalie or p == b.owner: continue
		var s = main.sim.hyp(p.vx, p.vy)
		if s > bs: bs = s; best = p
	return best

func _process(dt):
	t += dt
	if t > 0.3 and main.sim.state == "menu":
		main.ui._start(); main.sim.ai_all = true
		return false
	if wait > 0:
		wait -= 1; _aim(); return false
	if wait == 0:
		root.get_viewport().get_texture().get_image().save_png("%s/pose%d.png" % [out_dir, n])
		print("pose ", n, " ball=", main.sim.ball.owner == cur, " v=", snapped(main.sim.hyp(cur.vx, cur.vy), 0.1))
		n += 1; wait = -1; main.set_process(true); next_t = t + 1.7
		return n >= 8
	if t < next_t: return false
	cur = _pick(n % 2 == 0)
	if n >= 6:
		for q in main.sim.players:
			if q.is_goalie: cur = q; break
	if cur == null or main.sim.state != "play": next_t = t + 0.2; return false
	main.set_process(false); wait = 3; _aim()
	return false

func _aim() -> void:
	var m = main.models[cur]
	var F: Vector3 = m.F; var R: Vector3 = m.R
	var c: Camera3D = main.cam
	var side_view = (n / 2) % 2 == 0
	var dir = R if side_view else (F * 0.7 + R * 0.7).normalized()
	if n >= 6: dir = (F * 0.9 + R * (0.45 if n == 6 else -0.45)).normalized()
	c.position = Vector3(cur.x, 0.95, cur.y) + dir * 3.3
	c.look_at(Vector3(cur.x, 0.75, cur.y))
