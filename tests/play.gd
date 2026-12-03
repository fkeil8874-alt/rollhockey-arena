extends SceneTree
# Startet ein Spiel (KI steuert alles), macht Screenshots aus verschiedenen Momenten.
var main
var t := 0.0
var shots_taken := 0
func _initialize():
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
func _process(dt):
	t += dt
	if t > 0.3 and main.sim.state == "menu":
		main.ui._start(); main.sim.ai_all = true
	var marks = [2.0, 5.0, 9.0, 14.0, 20.0]
	for i in marks.size():
		if t - dt < marks[i] and t >= marks[i]:
			root.get_viewport().get_texture().get_image().save_png("/tmp/p%d.png" % i)
			print("Screenshot ", i, " Zustand ", main.sim.state, " Stand ", main.sim.score, " fps ", Engine.get_frames_per_second())
	if t > 21:
		quit()
	return false
