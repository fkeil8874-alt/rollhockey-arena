extends SceneTree
# Simulierter Mensch: steuert den eigenen Spieler nur über Joystick + Knöpfe (wie am Handy)
func _initialize():
	var s = load("res://scripts/sim.gd").new()
	root.add_child(s)
	var errs = 0
	var stats = {"shots": 0, "passes": 0, "tackles": 0, "tricks": 0}
	for g in 3:
		s.settings.home = g; s.settings.away = g + 3
		s.start_match()
		var hold = 0.0; var holding = ""
		for i in 60 * 60 * 6:
			if s.state == "end": break
			var p = s.controlled
			if p != null and s.state == "play":
				var b = s.ball
				if b.owner == p:
					var gx = s.opp_goal_x(0); var to = Vector2(gx - 2.5 - p.x, 10 - p.y)
					s.move_vec = to.normalized()
					if holding == "" and to.length() < 9 and randf() < 0.05:
						holding = "slap" if randf() < 0.5 else "wrist"; hold = 0.0; s.on_shoot_down(holding); stats.shots += 1
					elif holding == "" and randf() < 0.006: s.on_pass(); stats.passes += 1
					elif holding == "" and randf() < 0.004: s.on_trick(); stats.tricks += 1
				else:
					s.move_vec = Vector2(b.x - p.x, b.y - p.y).normalized()
					if b.owner != null and b.owner.team == 1 and Vector2(b.x - p.x, b.y - p.y).length() < 1.5 and randf() < 0.05:
						s.on_shoot_down("slap" if randf() < 0.5 else "wrist"); s.on_shoot_up("slap"); s.on_shoot_up("wrist"); stats.tackles += 1
				if holding != "":
					hold += 1.0 / 60
					if hold > 0.5: s.on_shoot_up(holding); holding = ""
			s.update(1.0 / 60)
		print("Spiel ", g, " Stand ", s.score, " Schüsse ", s.shots, " Zustand ", s.state, " TF ", s.team_fouls)
	print(stats)
	quit()
