extends SceneTree
# Schusshaltung: Ausholen (halb/voll) und Durchschwung, Kamera seitlich vom Schützen
# Aufruf: Godot --path . --fixed-fps 30 -s tests/shot_pose.gd -- <ordner> <slap|wrist>
var main
var f := 0
var out := "/tmp"
var typ := "slap"
var cside := 1.0
var bh := false
var p
class Cam extends Node:
	var tree
	func _process(_dt): tree._cam()
func _cam() -> void:
	if p == null: return
	var c: Camera3D = main.cam
	var side = Vector3(-p.fy, 0, p.fx)
	var base = Vector3(p.x, 0, p.y)
	c.position = base + side * 3.4 * cside + Vector3(p.fx, 0, p.fy) * 0.6 + Vector3(0, 1.0, 0)
	c.look_at(base + Vector3(p.fx, 0, p.fy) * 0.3 + Vector3(0, 0.75, 0)); c.fov = 42
func _initialize():
	var a = OS.get_cmdline_user_args(); out = a[0]; typ = a[1]
	if a.size() > 2: cside = float(a[2])
	if a.size() > 3: bh = a[3] == "bh"
	main = load("res://main.tscn").instantiate(); root.add_child(main)
	var cn = Cam.new(); cn.tree = self; cn.process_priority = 1000; root.add_child(cn)
func _shot(n): root.get_viewport().get_texture().get_image().save_png("%s/%s%s_%s.png" % [out, typ, "_bh" if bh else "", n])
func _process(_dt):
	f += 1
	var s = main.sim
	if f == 10: main.ui._start()
	if f < 60: return false
	if f == 60:
		p = s.controlled; var d = s.team_dir(p.team)
		p.x = s.opp_goal_x(p.team) - d * 8.0; p.y = s.H / 2 - 2.0; p.fx = d; p.fy = 0.25; p.vx = 0; p.vy = 0
		s.take(p)
		for m in s.players:
			if m.team != p.team: m.x = s.W / 2; m.y = 1.5
		main.ui.visible = false; main.touch.visible = false
	main.touch.move = Vector2.ZERO
	if bh and p != null: p.carry = -1.0; s.backhand_key = true
	if f == 66:
		if typ == "pass": s.on_pass_down()
		else: s.on_shoot_down(typ)
	if f == 75: _shot("1_halb")
	if f == 92: _shot("2_voll")
	if f == 93:
		if typ == "pass": s.on_pass_up()
		else: s.on_shoot_up(typ)
	if f >= 95 and f <= 104: _shot("3_durch_%d" % (f - 93))
	if f == 106: return true
	return false
