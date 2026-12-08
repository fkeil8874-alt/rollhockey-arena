extends SceneTree
# Haltungs-Check eines Spielers: vorn, seitlich, von oben auf die Füße – im Stand und beim Laufen.
# Aufruf: Godot --path . -s tests/stance.gd -- <ordner> [--sparse]
var main
var f := 0
var n := 0
var dir := ""
var sparse := false
var SHOTS = {120: ["stand_vorn", 0.0, 2.3, 0.75], 124: ["stand_seite", PI / 2, 2.3, 0.75], 128: ["stand_oben", 0.0, 0.0, 2.2],
	260: ["lauf_vorn", 0.0, 2.6, 0.8], 264: ["lauf_seite", PI / 2, 2.6, 0.8], 268: ["lauf_oben", 0.0, 0.0, 2.4],
	132: ["fuss_stand_seite", PI / 2, 1.1, 0.3, 0.18], 136: ["fuss_stand_schraeg", 0.7, 1.1, 0.35, 0.18],
	272: ["fuss_lauf_seite", PI / 2, 1.2, 0.3, 0.2], 276: ["fuss_lauf_schraeg", -0.7, 1.2, 0.35, 0.2]}
func _initialize():
	var a = OS.get_cmdline_user_args(); dir = a[0] if a.size() > 0 else "/tmp"
	sparse = a.has("--sparse")
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
func _process(_dt):
	f += 1
	if f == 10: main.ui._start()
	if sparse:
		var near := f < 5
		for k in SHOTS:
			if f >= k - 2 and f <= k + 2: near = true
		RenderingServer.render_loop_enabled = near
	main.touch.move = Vector2.ZERO if f < 140 else Vector2(1, 0.15)
	for k in SHOTS:
		if f == k - 2:
			main.set_process(false)
			main.ui.visible = false; main.touch.visible = false
		if f == k + 1:
			var p = main.sim.controlled
			if p == null: p = main.sim.players[1]
			var s = SHOTS[k]
			var c: Camera3D = main.cam
			var yaw = atan2(p.fy, p.fx) + s[1]
			if s[2] > 0:
				c.position = Vector3(p.x + cos(yaw) * s[2], s[3], p.y + sin(yaw) * s[2]); c.look_at(Vector3(p.x, s[4] if s.size() > 4 else 0.62, p.y))
			else:
				c.position = Vector3(p.x + 0.001, s[3], p.y); c.look_at(Vector3(p.x, 0, p.y), Vector3(cos(yaw), 0, sin(yaw)))
			c.fov = 40
		if f == k + 2:
			root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, SHOTS[k][0]]); n += 1
			main.set_process(true)
	if f == 290: return true
	return false
