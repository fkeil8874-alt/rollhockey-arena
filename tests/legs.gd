extends SceneTree
# Bein-/Rollschuh-Prüfung: Kamera tief und seitlich/vorn am eigenen Spieler, mehrere Momente (Antritt, Lauf, Kurve, Bremsen).
var main
var f := 0
var n := 0
var dir := ""
func _initialize():
	var a = OS.get_cmdline_user_args(); dir = a[0] if a.size() > 0 else "/tmp"
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
func _shot(p, side_ang: float, dist: float, h: float):
	var yaw = atan2(p.fy, p.fx) + side_ang
	var c: Camera3D = main.cam
	main.set_process(false)
	c.position = Vector3(p.x + cos(yaw) * dist, h, p.y + sin(yaw) * dist)
	c.look_at(Vector3(p.x, 0.45, p.y)); c.fov = 45
	await process_frame
	await process_frame
	root.get_viewport().get_texture().get_image().save_png(dir + "/legs%d.png" % n); n += 1
	main.set_process(true)
func _process(_dt):
	f += 1
	# Ohne GPU (Cloud): nur rund um die Aufnahmen zeichnen
	if OS.get_cmdline_user_args().has("--sparse"):
		var near := false
		for k in [150, 185, 230, 300, 360, 425, 470, 520]:
			if f >= k - 2 and f <= k + 3: near = true
		RenderingServer.render_loop_enabled = near or f < 5
	if f == 10: main.ui._start()
	var times = {150: [PI / 2, 2.0, 0.55], 185: [0.4, 2.4, 0.8], 230: [0.35, 2.2, 0.6], 300: [PI / 2, 2.4, 0.7], 360: [PI * 0.75, 2.2, 0.6], 425: [-PI / 2, 2.2, 0.7], 470: [0.0, 2.6, 0.9], 520: [0.0, 2.6, 0.9]}
	if times.has(f):
		var p = main.sim.controlled
		if p == null: p = main.sim.players[1]
		var t = times[f]
		_shot(p, t[0], t[1], t[2])
	if f > 20 and f < 600:
		# eigener Spieler: abwechselnd Antritt, Sprint, Kurve, Bremsen
		var ph = (f / 70) % 4
		var mv = [Vector2(1, 0), Vector2(0.7, 0.7), Vector2(0.2, 1), Vector2(-1, 0)][ph]
		if f > 440: mv = Vector2(0.6, 1.0 if (f / 14) % 2 == 0 else -1.0)   # Zickzack = Täuschungen
		main.touch.move = mv
	if f == 620: return true
	return false
