extends SceneTree
# Schiri-Zeichen aus der Nähe fotografieren: /tmp/ref_<zeichen>.png und TV-Bild /tmp/ref_tv.png
var main
var t := 0.0
var step := 0
var frames := 0
var shots = ["tv", "walk", "tf", "ifh", "card", "adv", "warn45", "corner", "penalty", "table"]
var out_dir = "/tmp"

func _initialize():
	var args = OS.get_cmdline_user_args()
	if args.size() > 0: out_dir = args[0]
	main = load("res://main.tscn").instantiate()
	root.add_child(main)

func _process(dt):
	t += dt
	var sim = main.sim
	if t > 0.3 and sim.state == "menu":
		main.ui._start(); sim.ai_all = true
		return false
	if t < 4.0 or step >= shots.size():
		if step >= shots.size(): quit()
		return false
	var k = shots[step]
	var r = main.refs[1]
	frames += 1
	if frames == 1:
		match k:
			"tv": pass
			"walk": pass
			"table": pass
			"tf": r.give_signal("tf", {"x": r.pos.x + 3, "y": r.pos.y - 3, "team": 1})
			"ifh": r.give_signal("ifh", {"x": r.pos.x + 3, "y": r.pos.y - 2, "team": 0, "off": 1, "dir": 1})
			"card": r.give_signal("card", {"x": r.pos.x + 1, "y": r.pos.y - 2.5, "card": "blue", "team": 1, "num": 7})
			"adv": r.give_signal("adv", {"x": r.pos.x, "y": r.pos.y, "team": 0})
			"warn45": sim.warn45 = true; r.give_signal("warn45", {"x": 0, "y": 0, "team": 0})
			"corner": r.give_signal("corner", {"x": r.pos.x, "y": r.pos.y - 3, "team": 0})
			"penalty": r.give_signal("penalty", {"x": r.pos.x + 4, "y": 10, "gx": r.pos.x + 9.4, "dir": 1, "team": 0})
	if k != "tv" and k != "walk": main.set_process(false)
	else: main.set_process(true)
	if k != "tv" and k != "walk":
		var now = Time.get_ticks_msec() / 1000.0
		for m in main.models.values(): m.update_pose(1.0 / 60.0, now)
		r.hold = null
		r.update_ref(1.0 / 60.0, now)
		main.aux.update_ref(1.0 / 60.0, now)
	var c: Camera3D = main.cam
	if k == "table":
		var a = main.aux
		c.position = Vector3(a.pos.x + 2.2, 1.6, a.pos.y + 3.0); c.look_at(Vector3(a.pos.x, 0.9, a.pos.y))
	elif k == "walk":
		c.position = Vector3(r.pos.x - 3.2, 1.5, r.pos.y + 2.6); c.look_at(Vector3(r.pos.x, 0.95, r.pos.y))
	elif k != "tv":
		var fwd = r.F
		var p = r.global_position + fwd * 3.4 + Vector3(0, 1.45, 0) + r.R * 0.8
		c.position = p + Vector3(0, 0.3, 0); c.look_at(r.global_position + Vector3(0, 1.3, 0))
	var need = 45 if k != "tv" else 120
	if frames >= need + 2:
		root.get_viewport().get_texture().get_image().save_png("%s/ref_%s.png" % [out_dir, k])
		print("bild ", k)
		step += 1; frames = 0
	return false
