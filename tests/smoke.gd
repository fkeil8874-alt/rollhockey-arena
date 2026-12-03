extends SceneTree
var main
var t := 0.0
func _initialize():
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
func _process(dt):
	t += dt
	if t > 0.2 and main.sim.state == "menu":
		main.ui._start(); main.sim.ai_all = true
	if main.sim.state != "menu":
		for i in 3: main._process(1.0 / 60.0)
	if t > 25.0:
		print("ok state ", main.sim.state, " refs ", main.refs[0].pos, main.refs[1].pos, " score ", main.sim.score)
		quit()
	return false
