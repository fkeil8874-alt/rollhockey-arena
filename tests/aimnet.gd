extends SceneTree
# Prüft Zielpfeil, Kopfpfeil, Kraftbalken und das Stoffnetz.
# Aufruf: Godot --path . -s tests/aimnet.gd -- <ordner>
var main
var f := 0
var dir := ""
var cam2: Camera3D
var p
var gx := 0.0

func _initialize():
	var a = OS.get_cmdline_user_args(); dir = a[0] if a.size() > 0 else "/tmp"
	main = load("res://main.tscn").instantiate()
	root.add_child(main)

func _shot(name: String) -> void:
	root.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, name])

func _place(x: float, y: float) -> void:
	var s = main.sim
	p = s.controlled
	gx = s.opp_goal_x(p.team)
	p.x = x; p.y = y; p.vx = 0; p.vy = 0
	var d = sign(gx - x); p.fx = d; p.fy = 0
	s.take(p)
	# Torwart und Gegner aus dem Weg, damit der Schuss sicher ins Netz geht
	for m in s.players:
		if m.team != p.team:
			m.x = s.W / 2; m.y = 2.0 + m.idx * 0.1 if "idx" in m else 2.0; m.vx = 0; m.vy = 0

func _process(_dt):
	f += 1
	var s = main.sim
	if f == 10: main.ui._start()
	if f < 60: return false
	if f == 60:
		var d = sign(s.opp_goal_x(s.controlled.team) - s.W / 2)
		_place(s.opp_goal_x(s.controlled.team) - d * 7.0, s.H / 2 + 1.2)
	main.touch.move = Vector2(sign(gx - p.x), -0.12) if f >= 60 and f < 100 else Vector2.ZERO
	if f == 70: _shot("01_mit_ball")
	if f == 72: s.on_shoot_down("slap")
	if f == 82: _shot("02_schuss_laden")
	if f == 92: _shot("03_schuss_voll")
	if f == 95:
		cam2 = Camera3D.new(); root.add_child(cam2)
		var back = sign(gx - s.W / 2)
		cam2.position = Vector3(gx + back * 1.9, 1.1, s.H / 2 - 2.4)
		cam2.look_at(Vector3(gx + back * 0.5, 0.45, s.H / 2)); cam2.fov = 45; cam2.make_current()
		main.ui.visible = false; main.touch.visible = false
	if f == 96: s.on_shoot_up("slap")
	if f >= 97 and f <= 125 and (f - 97) % 2 == 0: _shot("netz_%02d" % (f - 97))
	if f == 140:
		main.cam.make_current(); main.ui.visible = true; main.touch.visible = true
		var d = sign(s.opp_goal_x(s.controlled.team) - s.W / 2)
		s.state = "play"
		_place(s.W / 2 - d * 2.0, s.H / 2)
	if f == 150: s.on_pass_down()
	if f == 160: _shot("04_pass_laden")
	if f == 162: s.on_pass_up()
	if f == 175: return true
	return false
