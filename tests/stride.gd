extends SceneTree
# Ein Spieler fährt geradeaus (Steuerung), Kamera seitlich mitfahrend; misst je Bild Kniewinkel und Beckendrehung
# Aufruf: --fixed-fps 30 -s tests/stride.gd -- <ordner> [render 0/1]
var main
var f := 0
var out := "/tmp"
var rend := true
var p
var pm
class Cam extends Node:
	var tree
	func _process(_dt): tree._cam()
func _cam() -> void:
	if p == null: return
	var c: Camera3D = main.cam
	c.position = Vector3(p.x + 0.3, 0.95, p.y + 4.2); c.look_at(Vector3(p.x + 0.3, 0.75, p.y)); c.fov = 40
func _initialize():
	var a = OS.get_cmdline_user_args(); out = a[0]; if a.size() > 1: rend = a[1] == "1"
	main = load("res://main.tscn").instantiate(); root.add_child(main)
	var cn = Cam.new(); cn.tree = self; cn.process_priority = 1000; root.add_child(cn)
func _ang(sk, a, b, c) -> float:
	var A = sk.get_bone_global_pose(sk.find_bone(a)).origin; var Bp = sk.get_bone_global_pose(sk.find_bone(b)).origin; var C = sk.get_bone_global_pose(sk.find_bone(c)).origin
	return rad_to_deg((A - Bp).angle_to(C - Bp))
func _process(_dt):
	f += 1
	var s = main.sim
	if f == 10: main.ui._start()
	if f < 40: RenderingServer.render_loop_enabled = false; return false
	if f == 40:
		p = s.controlled; p.x = 6; p.y = s.H / 2 + 3; p.fx = 1; p.fy = 0
		for m in s.players:
			if m != p and not m.is_goalie: m.x = 3; m.y = 2
		for n in main.find_children("*", "", true, false):
			if n.get("p") == p and n.get("sk") != null: pm = n
		main.ui.visible = false; main.touch.visible = false
	main.touch.move = Vector2(1, 0)
	RenderingServer.render_loop_enabled = rend and f >= 100
	if f >= 100 and pm != null:
		var sk = pm.sk
		var kl = _ang(sk, "LeftUpLeg", "LeftLeg", "LeftFoot")
		var kr = _ang(sk, "RightUpLeg", "RightLeg", "RightFoot")
		var hy = rad_to_deg(sk.get_bone_pose_rotation(sk.find_bone("Hips")).get_euler().y)
		print("ST %d v=%.1f kneeL=%.0f kneeR=%.0f hipYaw=%.1f eff=%.2f" % [f, sqrt(p.vx * p.vx + p.vy * p.vy), kl, kr, hy, p.effort])
		if rend: root.get_viewport().get_texture().get_image().save_jpg("%s/s%03d.jpg" % [out, f - 100], 0.9)
	return f >= 160
