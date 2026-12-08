extends SceneTree
# Gleiche Körpermaße wie tools/metrics.py (Videoanalyse), gemessen an unseren Feldspielern im laufenden KI-Spiel
var main
var f := 0
var rows := {"alle": [], "mit_ball": [], "schnell": []}

func _initialize():
	main = load("res://main.tscn").instantiate()
	root.add_child(main)

func _ang(a: Vector3, b: Vector3, c: Vector3) -> float:
	return rad_to_deg((a - b).angle_to(c - b))

func _process(_dt):
	f += 1
	var s = main.sim
	if f == 5: main.ui._start(); s.ai_all = true
	if f < 120 or (f % 4 != 0 and f <= 60 * 90) or (s.state != "play" and f <= 60 * 90): return false
	for p in (s.players if f <= 60 * 90 else []):
		if p.is_goalie: continue
		var m = main.models[p]
		var g = func(n): return m._bone_world(n)
		var hip = (g.call("LeftUpLeg") + g.call("RightUpLeg")) * 0.5
		var sh = (g.call("LeftArm") + g.call("RightArm")) * 0.5
		var lean = rad_to_deg((sh - hip).angle_to(Vector3.UP))
		var kl = _ang(g.call("LeftUpLeg"), g.call("LeftLeg"), g.call("LeftFoot"))
		var kr = _ang(g.call("RightUpLeg"), g.call("RightLeg"), g.call("RightFoot"))
		var leg = m.len.leg1 + m.len.leg2
		var fa = g.call("LeftFoot"); var fb = g.call("RightFoot")
		var width = Vector2(fa.x - fb.x, fa.z - fb.z).length() / leg
		var ank = (fa + fb) * 0.5
		var hh = (hip.y - ank.y) / leg
		var hands = ((g.call("LeftHand") + g.call("RightHand")) * 0.5).y - ank.y
		var r = [lean, min(kl, kr), max(kl, kr), width, hh, hands / leg]
		rows.alle.append(r)
		if s.ball.owner == p: rows.mit_ball.append(r)
		if s.hyp(p.vx, p.vy) > 4.5: rows.schnell.append(r)
	if f > 60 * 90:
		var names = ["Rumpfvorlage°", "Knie gebeugt (kleinerer Winkel)°", "Knie anderes°", "Fußabstand/Bein", "Hüfthöhe/Bein", "Hände über Knöchel/Bein"]
		for k in rows:
			var R = rows[k]
			print("== ", k, " n=", R.size())
			for i in names.size():
				var v = []
				for r in R: v.append(r[i])
				v.sort()
				var q = func(x): return v[int(clamp(x * (v.size() - 1), 0, v.size() - 1))]
				print("%-34s p10 %.2f  p25 %.2f  median %.2f  p75 %.2f  p90 %.2f" % [names[i], q.call(0.1), q.call(0.25), q.call(0.5), q.call(0.75), q.call(0.9)])
		return true
	return false
