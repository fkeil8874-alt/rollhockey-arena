extends SceneTree
var main
var f := 0
var last := 0
func _initialize():
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
func _process(_dt):
	f += 1
	var now = Time.get_ticks_usec()
	var d = (now - last) / 1000.0
	last = now
	if f == 10: main.ui._start(); main.sim.ai_all = true
	if f > 12 and d > 4.0: print("Bild %d: %.1f ms state=%s" % [f, d, main.sim.state])
	return f > 900
