extends SceneTree
# Ganzer Schuss in Zeitlupe (halbe Geschwindigkeit), Kamera wie im Referenzvideo (schräg von vorn) oder seitlich.
# Aufruf: Godot --path . --fixed-fps 30 -s tests/shot_seq.gd -- <ordner> <slap|wrist|pass> <0|1 render> [front|side]
var main
var f := 0
var out := "/tmp"
var typ := "slap"
var rend := false
var view := "front"
var p
var t_rel := -1
var cfw = null
class Cam extends Node:
	var tree
	func _process(_dt): tree._cam()
func _cam() -> void:
	if p == null: return
	var c: Camera3D = main.cam
	if cfw == null: cfw = [Vector3(p.fx, 0, p.fy).normalized(), Vector3(p.x, 0, p.y)]
	var fw = cfw[0]; var side = Vector3(-fw.z, 0, fw.x)
	var base = cfw[1]
	if view == "front": c.position = base + fw * 2.5 - side * 0.7 + Vector3(0, 0.75, 0)
	else: c.position = base + side * 3.8 + fw * 0.4 + Vector3(0, 1.0, 0)
	c.look_at(base + fw * 0.3 + Vector3(0, 0.8, 0)); c.fov = 52
func _initialize():
	var a = OS.get_cmdline_user_args(); out = a[0]; typ = a[1]; rend = a[2] == "1"
	if a.size() > 3: view = a[3]
	main = load("res://main.tscn").instantiate(); root.add_child(main)
	var cn = Cam.new(); cn.tree = self; cn.process_priority = 1000; root.add_child(cn)
func _process(_dt):
	f += 1
	var s = main.sim
	if f == 10: main.ui._start()
	if f < 40: RenderingServer.render_loop_enabled = false; return false
	if f == 60:
		cfw = null
		p = s.controlled; var d = s.team_dir(p.team)
		p.x = s.opp_goal_x(p.team) - d * 9.0; p.y = s.H / 2 - 1.0; p.fx = d * 0.8; p.fy = 0.6; p.vx = 0; p.vy = 0   # schräg neben das Tor (kein Jubel)
		s.take(p)
		for m in s.players:
			if m.team != p.team: m.x = s.W / 2; m.y = 1.5
		main.ui.visible = false; main.touch.visible = false
	main.touch.move = Vector2.ZERO
	if p != null and s.controlled != p: s.set_controlled(p)
	if f == 66:
		Engine.time_scale = 0.5
		if typ == "pass": s.on_pass_down()
		else: s.on_shoot_down(typ)
	if f == 66 + 60:
		if typ == "pass": s.on_pass_up()
		else: s.on_shoot_up(typ)
	var want = OS.get_environment("QF").split(",") if OS.has_environment("QF") else []
	var on = rend and f >= 62 and (want.is_empty() or str(f - 62) in want or str(f - 61) in want)
	RenderingServer.render_loop_enabled = on
	if f >= 62 and p != null:
		var pm = null
		for n in main.find_children("*", "", true, false):
			if n.get("p") == p and n.get("sk") != null: pm = n
		if pm != null: print("SQ %d ph=%.2f w=%.2f type=%s ds=%s ball=%s" % [f, pm.shot_ph, pm.shot_w, pm.shot_type, str(p.ds != null), "own" if s.ball.owner == p else "free"])
		if on and (want.is_empty() or str(f - 62) in want): root.get_viewport().get_texture().get_image().save_jpg("%s/q%03d.jpg" % [out, f - 62], 0.9)
	return f >= 66 + 60 + 44
