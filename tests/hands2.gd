extends SceneTree
var main
var t := 0.0
var n := 0
var stage := 0
var p
func _initialize():
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
func _process(dt):
	t += dt
	if stage == 0 and t > 0.3:
		main.ui._start(); main.sim.ai_all = true; stage = 1
	elif stage == 1 and t > 6.0:
		main.set_process(false); stage = 2
		p = main.sim.ball.owner if main.sim.ball.owner != null else main.sim.players[1]
	elif stage == 2:
		for k in 20:
			main.sim.update(1.0 / 60)
		main._sync_models(); main._render(1.0 / 60)
		var ang = [0.45, -0.45, 0.9, -0.9][n]
		var yaw = atan2(p.fy, p.fx) + ang
		var c: Camera3D = main.cam
		c.position = Vector3(p.x + cos(yaw) * 1.25, 1.05, p.y + sin(yaw) * 1.25)
		c.look_at(Vector3(p.x + p.fx * 0.15, 0.6, p.y + p.fy * 0.15))
		stage = 3
	elif stage == 3:
		root.get_viewport().get_texture().get_image().save_png(OS.get_cmdline_user_args()[0] + "/h%d.png" % n); n += 1
		stage = 2 if n < 4 else 4
		if n >= 4: quit()
	return false
