extends SceneTree
var main
var t := 0.0
var step := 0
func _initialize():
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
func _process(dt):
	t += dt
	if step == 0 and t > 1.0:
		root.get_viewport().get_texture().get_image().save_png("/tmp/m_menu.png"); step = 1
		main.ui._start()
	elif step == 1 and t > 2.5:
		var s = main.sim
		s.state = "play"
		var f = s.players.filter(func(q): return q.team == 1 and not q.is_goalie)[0]
		var v = s.players.filter(func(q): return q.team == 0 and not q.is_goalie)[0]
		v.x = 34; v.y = 10
		s.call_foul(f, v, "minor")
		step = 2
	elif step == 2 and t > 4.0:
		root.get_viewport().get_texture().get_image().save_png("/tmp/m_pk.png"); step = 3
	elif step == 3 and t > 9.0:
		root.get_viewport().get_texture().get_image().save_png("/tmp/m_after.png"); print("ok ", main.sim.score); quit()
	return false
