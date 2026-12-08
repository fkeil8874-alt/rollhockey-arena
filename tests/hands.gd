extends SceneTree
# Nahaufnahme der Hände am Schläger (Griff prüfen). Aufruf: Godot --path . --fixed-fps 30 -s tests/hands.gd -- <ordner>
var main
var f := 0
var out := "/tmp"
var p
var view := 0
class Cam extends Node:
	var tree
	func _process(_dt): tree._cam()
func _cam() -> void:
	if p == null: return
	var c: Camera3D = main.cam
	var fw = Vector3(p.fx, 0, p.fy); var side = Vector3(-p.fy, 0, p.fx)
	var base = Vector3(p.x, 0, p.y) + fw * 0.45 + Vector3(0, 0.75, 0)
	var dirs = [side * 1.0 + fw * 0.6, -side * 1.0 + fw * 0.6, fw * 1.2 + Vector3(0, 0.4, 0)]
	c.position = base + dirs[view] * 1.1; c.look_at(base); c.fov = 32
func _initialize():
	out = OS.get_cmdline_user_args()[0]
	main = load("res://main.tscn").instantiate(); root.add_child(main)
	var cn = Cam.new(); cn.tree = self; cn.process_priority = 1000; root.add_child(cn)
func _process(_dt):
	f += 1
	var s = main.sim
	if f == 10: main.ui._start()
	if f < 60: return false
	if f == 60:
		p = s.controlled; p.x = s.W / 2 - 6; p.y = s.H / 2; p.fx = 1; p.fy = 0; p.vx = 0; p.vy = 0; s.take(p)
		for m in s.players:
			if m != p and not m.is_goalie: m.x = 3; m.y = 1.5
		main.ui.visible = false; main.touch.visible = false
	main.touch.move = Vector2.ZERO
	p.vx = 0; p.vy = 0
	for k in 3:
		if f == 80 + k * 5: view = k
		if f == 83 + k * 5: root.get_viewport().get_texture().get_image().save_png("%s/hand_%d.png" % [out, k])
	if f == 100: return true
	return false
