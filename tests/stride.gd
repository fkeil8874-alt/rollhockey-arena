extends SceneTree
# Ein Spieler fährt geradeaus (Steuerung), Kamera seitlich mitfahrend; misst je Bild Kniewinkel und Beckendrehung
# Aufruf: --fixed-fps 30 -s tests/stride.gd -- <ordner> [render 0/1]
var main
var f := 0
var out := "/tmp"
var rend := true
var p
var pm
var start_mode := false
var mode := ""
class Cam extends Node:
	var tree
	func _process(_dt): tree._cam()
func _cam() -> void:
	if p == null: return
	var c: Camera3D = main.cam
	if OS.has_environment("CAMARM"):
		c.position = Vector3(p.x + 2.3, 1.35, p.y + 1.7); c.look_at(Vector3(p.x + 0.2, 0.95, p.y)); c.fov = 38
	elif OS.has_environment("CAMFEET"):
		c.position = Vector3(p.x + 1.3, 0.45, p.y + 1.5); c.look_at(Vector3(p.x, 0.3, p.y)); c.fov = 40
	else:
		c.position = Vector3(p.x + 3.6, 1.1, p.y + 3.4); c.look_at(Vector3(p.x, 0.7, p.y)); c.fov = 42
func _initialize():
	var a = OS.get_cmdline_user_args(); out = a[0]; if a.size() > 1: rend = a[1] == "1"
	if a.size() > 2: start_mode = a[2] == "start"; mode = a[2]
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
		p = s.controlled; p.x = (30.0 if mode == "back" else 6.0); p.y = s.H / 2 + 3; p.fx = 1; p.fy = 0
		for m in s.players:
			if m != p and not m.is_goalie: m.x = 3; m.y = 2
		for n in main.find_children("*", "", true, false):
			if n.get("p") == p and n.get("sk") != null: pm = n
		main.ui.visible = false; main.touch.visible = false
	if s.controlled != p: s.set_controlled(p)
	main.touch.move = Vector2(1, 0)
	if start_mode and f < 100: main.touch.move = Vector2.ZERO; p.vx = 0; p.vy = 0
	if mode == "brake" and f >= 112: main.touch.move = Vector2(-1, 0)
	if mode == "turn":
		if f >= 112: main.touch.move = Vector2(0, 1)
		s.ball.owner = null; s.ball.vx = 0; s.ball.vy = 0
		if f < 112: s.ball.x = p.x + 9; s.ball.y = p.y
		elif f == 112: s.ball.x = p.x + 3; s.ball.y = p.y + 9
	if mode == "back" and f >= 60:
		# Rückwärts: Verteidiger schaut nach vorn (+x), fährt nach hinten (-x)
		main.touch.move = Vector2.ZERO; p.vx = -4.0; p.vy = 0.6 * sin(f * 0.05); p.fx = 1; p.fy = 0; p.watch = true; s.ball.owner = null; s.ball.x = p.x + 7; s.ball.y = p.y; s.ball.vx = 0; s.ball.vy = 0
	RenderingServer.render_loop_enabled = rend and f >= 100
	if f >= 100 and pm != null:
		var sk = pm.sk
		var kl = _ang(sk, "LeftUpLeg", "LeftLeg", "LeftFoot")
		var kr = _ang(sk, "RightUpLeg", "RightLeg", "RightFoot")
		var hy = rad_to_deg(sk.get_bone_pose_rotation(sk.find_bone("Hips")).get_euler().y)
		var gp = func(n): return pm.sk.global_transform * sk.get_bone_global_pose(sk.find_bone(n)).origin
		var hip = gp.call("Hips")
		var fw = Vector3(1, 0, 0); var rt = Vector3(0, 0, 1)
		var rel = func(n): var d = gp.call(n) - hip; return Vector2(d.dot(fw), d.dot(rt))
		var sl = gp.call("RightArm") - gp.call("LeftArm"); var hl = gp.call("RightUpLeg") - gp.call("LeftUpLeg")
		var syaw = rad_to_deg(atan2(-sl.x, sl.z)); var hyaw = rad_to_deg(atan2(-hl.x, hl.z))
		var tor = gp.call("Neck") - hip
		var hb = (pm.sk.global_transform.basis * sk.get_bone_global_pose(sk.find_bone("Head")).basis)
		var hz = hb.z; var head_yaw = rad_to_deg(atan2(-hz.x, hz.z))
		var cb = (pm.sk.global_transform.basis * sk.get_bone_global_pose(sk.find_bone("Spine2")).basis)
		var cz = cb.z; var ch_yaw = rad_to_deg(atan2(-cz.x, cz.z))
		print("YW %d pel=%.1f sho=%.1f chest=%.1f head=%.1f roll=%.1f lat=%.2f v=%.2f hy=%.3f" % [f, hyaw, syaw, ch_yaw, head_yaw, rad_to_deg(pm.roll), p.lat_a, sqrt(p.vx*p.vx+p.vy*p.vy), hip.y])
		print("CO %d fL=%.2f,%.2f fR=%.2f,%.2f hL=%.2f,%.2f hR=%.2f,%.2f sho=%.1f pel=%.1f torZ=%.2f" % [f, rel.call("LeftFoot").x, rel.call("LeftFoot").y, rel.call("RightFoot").x, rel.call("RightFoot").y, rel.call("LeftHand").x, rel.call("LeftHand").y, rel.call("RightHand").x, rel.call("RightHand").y, syaw, hyaw, tor.dot(rt)])
		var eL = _ang(sk, "LeftArm", "LeftForeArm", "LeftHand"); var eR = _ang(sk, "RightArm", "RightForeArm", "RightHand")
		var flare = func(side): var sh_ = gp.call(side + "Arm"); var el_ = gp.call(side + "ForeArm"); var ax = (gp.call("Neck") - hip).normalized(); var d_ = el_ - sh_; var lat_ = d_ - ax * d_.dot(ax); return lat_.dot(rt) * (1.0 if side == "Right" else -1.0)
		var shoUp = func(side): var nk = gp.call("Neck"); var sh_ = gp.call(side + "Arm"); return (sh_ - nk).dot((gp.call("Neck") - hip).normalized())
		print("AR %d elbL=%.0f elbR=%.0f flareL=%.2f flareR=%.2f shoUpL=%.3f shoUpR=%.3f" % [f, eL, eR, flare.call("Left"), flare.call("Right"), shoUp.call("Left"), shoUp.call("Right")])
		print("ST %d v=%.1f kneeL=%.0f kneeR=%.0f hipYaw=%.1f eff=%.2f start=%.2f stop=%.2f back=%.2f" % [f, sqrt(p.vx * p.vx + p.vy * p.vy), kl, kr, hy, p.effort, pm.start_k, pm.stop, pm.back_k])
		if rend: root.get_viewport().get_texture().get_image().save_jpg("%s/s%03d.jpg" % [out, f - 100], 0.9)
	return f >= 160
