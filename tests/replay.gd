extends SceneTree
# Wartet (im Zeitraffer) auf das erste Tor und fotografiert die Wiederholung: <ordner>/rp0..rp3.png
var main
var t := 0.0
var out_dir := "/tmp"
var shots := 0
var rt := 0.0

func _initialize():
	var a = OS.get_cmdline_user_args()
	if a.size() > 0: out_dir = a[0]
	main = load("res://main.tscn").instantiate()
	root.add_child(main)

func _process(dt):
	t += dt
	if t > 0.3 and main.sim.state == "menu":
		main.ui._start(); main.sim.ai_all = true
		Engine.time_scale = 4.0
		return false
	if main.replay != null:
		Engine.time_scale = 1.0
		rt += dt
		if rt > 0.6 + shots * 1.6 and shots < 4:
			root.get_viewport().get_texture().get_image().save_png("%s/rp%d.png" % [out_dir, shots])
			print("replay shot ", shots, " frame ", int(main.replay.t), "/", main.replay.frames.size())
			shots += 1
	elif shots > 0:
		print("replay ended")
		return true
	if t > 400.0:
		print("kein Tor")
		return true
	return false
