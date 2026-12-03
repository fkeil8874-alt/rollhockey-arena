extends SceneTree
var main; var t := 0.0; var n := 0
func _initialize():
	main = load("res://main.tscn").instantiate(); root.add_child(main)
func _process(dt):
	t += dt
	if t > 0.2 and main.sim.state == "menu": main.ui._start()
	if t > 1.0 and n == 0:
		var r = main.refs[1]
		r.give_signal("card", {"x": r.pos.x + 1, "y": r.pos.y - 2.5, "card": "blue", "team": 1, "num": 7})
		n = 1
	if n >= 1:
		n += 1
		if n == 30:
			var r = main.refs[1]
			print("gest ", r.gest, " vis ", r.card_mi.visible, " card ", r.card_mi.global_position, " hand ", r._bone_world("RightHand"), " scale ", r.card_mi.global_transform.basis.get_scale())
			quit()
	return false
