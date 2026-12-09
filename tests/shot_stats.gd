extends SceneTree
func _initialize():
	var s = load("res://scripts/sim.gd").new()
	root.add_child(s)
	s.ai_all = true
	var res = {"goal": 0, "save": 0, "block": 0, "wide": 0, "over": 0, "other": 0}
	var track = null
	s.event.connect(func(k, d):
		if k == "goal" and track != null: res.goal += 1; track = null)
	s.start_match()
	var prev_shots = 0
	var goals_total = 0
	for i in 60 * 60 * 12:
		s.update(1.0 / 60.0)
		var tot = s.shots[0] + s.shots[1]
		if tot > prev_shots:
			prev_shots = tot
			if track != null: res.other += 1
			var sh_ = s.ball.owner if s.ball.owner != null else s.ball.last_touch
			track = {"t": 0.0, "shooter": sh_, "team": sh_.team}
		if track != null and not (s.ball.owner == track.shooter and track.shooter.ds != null):
			track.t += 1.0 / 60.0
			var b = s.ball
			if b.last_touch != track.shooter and b.last_touch != null:
				if b.last_touch.is_goalie and b.last_touch.team != track.team: res.save += 1
				else: res.block += 1
				track = null
			elif b.owner != null and b.owner != track.shooter: res.block += 1; track = null
			else:
				var gl = s.opp_goal_x(track.team)
				if abs(b.x - gl) < 0.1 and abs(b.y - 10) > s.GW / 2: res.wide += 1; track = null
				elif abs(b.x - gl) < 0.1 and b.h > s.GH: res.over += 1; track = null
				elif track.t > 2.5: res.other += 1; track = null
		if s.state == "end": goals_total += s.score[0] + s.score[1]; s.start_match()
	print(res, " Tore gesamt: ", goals_total + s.score[0] + s.score[1])
	quit()
